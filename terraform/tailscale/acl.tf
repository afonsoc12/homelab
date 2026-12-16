# Tailnet access policy: default deny, keyed on tags and login accounts. It never mentions a device name or address, so
# renaming a device or re-enrolling it with a different address changes nothing, and no host name appears in Git or in
# the Terraform state keys. Servers get their tag when they enrol (see the OAuth client below) and Terraform re-applies it by
# device ID, which survives renames.
#
#   tag:k3s-cluster  the cluster nodes (home, offsite and public-facing)
#   tag:dns          the DNS server (every DNS protocol, and later its metrics)
#   tag:iot          the LED controller
#   tag:nas          the storage and media hosts
#
# Who can reach what:
#   owner account    -> everything, SSH to every tagged host, and every exit node a node advertises
#   cluster nodes    -> each other, the DNS server (every port), the IoT and NAS hosts (every port: ingress, metrics)
#                       and the LAN addresses the home node advertises
#   DNS, IoT, NAS    -> DNS only: the resolvers on the DNS server and the fallback resolvers on the nodes
# Anything else is denied: Tailscale only allows what a rule names, and there is no catch-all rule. The `tests` block is
# checked by Tailscale on every save.
#
# Another user (a separate login, which can share a device with the owner) can be given narrower access: see the
# commented-out blocks below. They stay disabled until that account exists.
variable "acl_legacy_node_tag" {
  description = "Transition only: also accept the old node tag while devices are being retagged"
  type        = bool
  default     = false
}

locals {
  acl_ids    = jsondecode(data.sops_file.secrets.data["acl_device_ids"])
  acl_routes = jsondecode(data.sops_file.secrets.data["acl_subnet_routes"])
  acl_owner  = jsondecode(data.sops_file.secrets.data["acl_owner_users"])
  # acl_other     = jsondecode(data.sops_file.secrets.data["acl_other_users"]) # login names of the other user
  acl_roles     = ["k3s-cluster", "dns", "iot", "nas"]
  acl_tags      = [for r in local.acl_roles : "tag:${r}"]
  acl_dns_ports = ["53", "443", "853", "5443"] # plain DNS, DoH, DoT/DoQ, DNSCrypt

  acl_cluster       = concat(["tag:k3s-cluster"], var.acl_legacy_node_tag ? ["tag:node"] : [])
  acl_cluster_to    = [for t in local.acl_cluster : "${t}:*"]
  acl_cluster_dns   = [for t in local.acl_cluster : "${t}:53"]
  acl_legacy_owners = var.acl_legacy_node_tag ? { "tag:node" = ["autogroup:admin"] } : {}

  acl = {
    groups = {
      "group:owner" = local.acl_owner
      # "group:other" = local.acl_other
    }

    tagOwners = merge({ for t in local.acl_tags : t => ["autogroup:admin"] }, local.acl_legacy_owners)

    # A node that advertises itself as an exit node can be used straight away; nothing forces anyone to use it.
    autoApprovers = { exitNode = ["tag:k3s-cluster"] }

    acls = [
      { action = "accept", src = ["group:owner"], dst = ["*:*", "autogroup:internet:*"] },
      { action = "accept", src = local.acl_cluster, dst = concat(local.acl_cluster_to, ["tag:dns:*", "tag:iot:*", "tag:nas:*"]) },
      { action = "accept", src = local.acl_cluster, dst = [for r in local.acl_routes : "${r}:*"] },
      { action = "accept", src = ["tag:dns", "tag:iot", "tag:nas"], dst = [for p in local.acl_dns_ports : "tag:dns:${p}"] },
      { action = "accept", src = ["tag:dns", "tag:iot", "tag:nas"], dst = local.acl_cluster_dns },
      # Narrower access for another user: the web ports of the advertised LAN addresses (apps and portal), DNS, and the
      # file sharing and media ports of the NAS hosts.
      # {
      #   action = "accept"
      #   src    = ["group:other"]
      #   dst = concat(
      #     [for r in local.acl_routes : "${r}:80"],
      #     [for r in local.acl_routes : "${r}:443"],
      #     ["tag:dns:53", "tag:dns:443", "tag:dns:853", "tag:k3s-cluster:53"],
      #     [for p in ["80", "139", "443", "445", "32400"] : "tag:nas:${p}"],
      #   )
      # },
    ]

    ssh = [
      { action = "accept", src = ["autogroup:member"], dst = ["autogroup:self"], users = ["autogroup:nonroot", "root"] },
      { action = "accept", src = ["group:owner"], dst = local.acl_tags, users = ["autogroup:nonroot", "root"] },
    ]

    tests = [
      { src = "tag:k3s-cluster", accept = ["tag:k3s-cluster:6443", "tag:k3s-cluster:10250", "tag:dns:53", "tag:dns:853", "tag:dns:9100", "tag:iot:8090", "tag:nas:32400", "tag:nas:9100"] },
      { src = "tag:dns", accept = ["tag:k3s-cluster:53", "tag:dns:53"], deny = ["tag:k3s-cluster:22", "tag:k3s-cluster:6443", "tag:nas:22", "tag:iot:22"] },
      { src = "tag:iot", accept = ["tag:k3s-cluster:53", "tag:dns:53", "tag:dns:853"], deny = ["tag:k3s-cluster:22", "tag:k3s-cluster:6443", "tag:dns:22", "tag:dns:9100", "tag:nas:22"] },
      { src = "tag:nas", accept = ["tag:k3s-cluster:53", "tag:dns:53", "tag:dns:853"], deny = ["tag:k3s-cluster:22", "tag:k3s-cluster:6443", "tag:dns:22", "tag:dns:9100", "tag:iot:22"] },
      { src = local.acl_owner[0], accept = ["tag:k3s-cluster:22", "tag:k3s-cluster:6443", "tag:dns:3000", "tag:nas:445", "tag:iot:8090"] },
    ]
  }

  acl_tag_for = merge([for r in local.acl_roles : { for i, id in local.acl_ids[r] : "${r}-${i}" => { id = id, tag = "tag:${r}" } }]...)
}

resource "tailscale_acl" "this" {
  acl                        = jsonencode(local.acl)
  overwrite_existing_content = true
}

# Tags are applied after the policy that defines them. Devices are addressed by ID, which survives renames and address changes.
resource "tailscale_device_tags" "this" {
  for_each   = nonsensitive(local.acl_tag_for)
  device_id  = each.value.id
  tags       = [each.value.tag]
  depends_on = [tailscale_acl.this]
}

# Enrolment. New servers join with this OAuth client instead of a hand-made auth key: it can only mint keys for the
# server tags, so a joining server is tagged by construction, and it does not expire. Ansible keeps doing the install and
# the join; the secret is copied into the Ansible inventory secrets (see docs/terraform/overview.md).
resource "tailscale_oauth_client" "enrol" {
  description = "server enrolment"
  scopes      = ["auth_keys"]
  tags        = local.acl_tags
  depends_on  = [tailscale_acl.this]
}

output "enrol_client_id" {
  value = tailscale_oauth_client.enrol.id
}

output "enrol_client_secret" {
  value     = tailscale_oauth_client.enrol.key
  sensitive = true
}
