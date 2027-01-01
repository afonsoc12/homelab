# Tailnet access policy: default deny, keyed on tags and login accounts. It never mentions a device name or address, so
# renaming a device or re-enrolling it with a different address changes nothing, and no host name appears in Git or in
# the Terraform state keys. Servers get their tag when they enrol (see the OAuth client below) and Terraform re-applies it by
# device ID, which survives renames.
#
#   tag:k3s-cluster  the cluster nodes (home, offsite and public-facing)
#   tag:dns          the DNS server (every DNS protocol, and later its metrics)
#   tag:iot          the LED controller
#   tag:nas          the storage and media hosts
#   tag:probe        the Tailscale reachability probe (kubernetes/charts/blackbox-probe)
#
# Who can reach what:
#   owner account    -> everything, SSH to every tagged host, and every exit node a node advertises
#   cluster nodes    -> each other, the DNS server (every port), the IoT and NAS hosts (every port: ingress, metrics)
#                       and the LAN addresses the home node advertises
#   DNS, IoT, NAS    -> DNS only: the resolvers on the DNS server and the fallback resolvers on the nodes
#   probe            -> DNS on the same resolvers, and port 443 of the ingress address
# Anything else is denied: Tailscale only allows what a rule names, and there is no catch-all rule. The `tests` block is
# checked by Tailscale on every save.
#
# The other user (a separate login, which can share a device with the owner) has narrower access.
locals {
  acl_ids            = jsondecode(data.sops_file.secrets.data["acl_device_ids"])
  acl_routes         = jsondecode(data.sops_file.secrets.data["acl_subnet_routes"])
  acl_ingress_routes = jsondecode(data.sops_file.secrets.data["acl_ingress_routes"]) # the ingress address, also advertised by the second node
  acl_owner          = jsondecode(data.sops_file.secrets.data["acl_owner_users"])
  acl_other          = jsondecode(data.sops_file.secrets.data["acl_other_users"]) # login name of the other user
  acl_roles          = ["k3s-cluster", "dns", "iot", "nas"]
  acl_tags           = [for r in local.acl_roles : "tag:${r}"]
  acl_dns_ports      = ["53", "443", "853", "5443"] # plain DNS, DoH, DoT/DoQ, DNSCrypt

  acl_tag_for = merge([for r in local.acl_roles : { for i, id in local.acl_ids[r] : "${r}-${i}" => { id = id, tag = "tag:${r}" } }]...)
}

# The policy is written as HuJSON (JSON with comments) so the comments stay in the tailnet's policy editor. Terraform
# fills in the lists that come from the encrypted secrets.
resource "tailscale_acl" "this" {
  acl = templatefile("${path.module}/policy.hujson.tftpl", {
    owner     = jsonencode(local.acl_owner)
    owner_one = jsonencode(local.acl_owner[0])
    other     = jsonencode(local.acl_other)
    other_one = jsonencode(local.acl_other[0])
    other_dst = jsonencode(concat(
      [for r in local.acl_routes : "${r}:80"],
      [for r in local.acl_routes : "${r}:443"],
      ["tag:dns:53", "tag:dns:443", "tag:dns:853", "tag:k3s-cluster:53"],
      [for p in ["80", "139", "443", "445", "32400"] : "tag:nas:${p}"],
    ))
    tags      = jsonencode(local.acl_tags)
    probe_dst = jsonencode(concat(["tag:dns:53", "tag:k3s-cluster:53"], [for r in local.acl_ingress_routes : "${r}:443"]))
    # The tests take addresses, not ranges: the ingress, and another advertised LAN address the probe must not reach.
    probe_accept = jsonencode(concat(["tag:dns:53", "tag:k3s-cluster:53"], [for r in local.acl_ingress_routes : "${split("/", r)[0]}:443"]))
    probe_deny = jsonencode(concat(
      ["tag:k3s-cluster:22", "tag:k3s-cluster:6443", "tag:k3s-cluster:443", "tag:dns:443", "tag:dns:3000", "tag:nas:443", "tag:iot:8090"],
      [for r in local.acl_ingress_routes : "${split("/", r)[0]}:80"],
      [for r in local.acl_routes : "${split("/", r)[0]}:443" if !contains(local.acl_ingress_routes, r)],
    ))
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

# The Tailscale reachability probe joins with its own client, which can only create keys for its tag. The policy lets
# tag:k3s-cluster own tag:probe, so the Terraform client (which has that tag) may create it without changing its own.
resource "tailscale_oauth_client" "probe" {
  description = "reachability probe"
  scopes      = ["auth_keys"]
  tags        = ["tag:probe"]
  depends_on  = [tailscale_acl.this]
}

# Copy into kubernetes/apps/monitoring/probe-tailscale/values.sops.yaml as TS_CLIENT_SECRET.
output "probe_client_secret" {
  value     = tailscale_oauth_client.probe.key
  sensitive = true
}

output "enrol_client_id" {
  value = tailscale_oauth_client.enrol.id
}

output "enrol_client_secret" {
  value     = tailscale_oauth_client.enrol.key
  sensitive = true
}
