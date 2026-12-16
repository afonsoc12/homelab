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
locals {
  acl_ids       = jsondecode(data.sops_file.secrets.data["acl_device_ids"])
  acl_routes    = jsondecode(data.sops_file.secrets.data["acl_subnet_routes"])
  acl_owner     = jsondecode(data.sops_file.secrets.data["acl_owner_users"])
  acl_roles     = ["k3s-cluster", "dns", "iot", "nas"]
  acl_tags      = [for r in local.acl_roles : "tag:${r}"]
  acl_dns_ports = ["53", "443", "853", "5443"] # plain DNS, DoH, DoT/DoQ, DNSCrypt

  acl_tag_for = merge([for r in local.acl_roles : { for i, id in local.acl_ids[r] : "${r}-${i}" => { id = id, tag = "tag:${r}" } }]...)
}

# The policy is written as HuJSON (JSON with comments) so the comments stay in the tailnet's policy editor. Terraform
# fills in the lists that come from the encrypted secrets.
resource "tailscale_acl" "this" {
  acl = templatefile("${path.module}/policy.hujson.tftpl", {
    owner     = jsonencode(local.acl_owner)
    owner_one = jsonencode(local.acl_owner[0])
    tags      = jsonencode(local.acl_tags)
    routes    = jsonencode([for r in local.acl_routes : "${r}:*"])
    dns_ports = jsonencode([for p in local.acl_dns_ports : "tag:dns:${p}"])
  })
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
