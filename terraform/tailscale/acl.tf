# Tailnet access policy: default deny, keyed on tags only. The policy never mentions a device name or address, so renaming
# a device or re-enrolling it with a different address changes nothing; only its tag matters. Servers get their tag when
# they enrol (see the auth key below) and Terraform re-applies it by device ID, which survives renames.
#
#   tag:node     the cluster nodes (home, offsite and public-facing)
#   tag:dns      the DNS server (every DNS protocol, and later its metrics)
#   tag:backend  hosts the cluster reaches: LED controller, media hosts
#
# Who can reach what:
#   owner's devices  -> everything, and SSH to every tagged host
#   nodes            -> nodes (cluster traffic), the DNS server (every port), backends (every port: ingress, metrics)
#                       and the LAN addresses the home node advertises
#   backends and the DNS server -> DNS only: the resolvers on the DNS server and the fallback resolvers on the nodes
# Anything else is denied: Tailscale only allows what a rule names, and there is no catch-all rule. The `tests` block is
# checked by Tailscale on every save.
#
# Every device on the owner's account (laptop, tablet, phones, family devices) counts as "member" and reaches everything.
# Splitting a family device off into a narrower tag is a later option.
locals {
  acl_ids       = jsondecode(data.sops_file.secrets.data["acl_device_ids"])
  acl_routes    = jsondecode(data.sops_file.secrets.data["acl_subnet_routes"])
  acl_roles     = ["node", "dns", "backend"]
  acl_tags      = [for r in local.acl_roles : "tag:${r}"]
  acl_dns_ports = ["53", "443", "853", "5443"] # plain DNS, DoH, DoT/DoQ, DNSCrypt

  acl = {
    tagOwners = { for t in local.acl_tags : t => ["autogroup:admin"] }

    acls = [
      { action = "accept", src = ["autogroup:member"], dst = ["*:*"] },
      { action = "accept", src = ["tag:node"], dst = ["tag:node:*", "tag:dns:*", "tag:backend:*"] },
      { action = "accept", src = ["tag:node"], dst = [for r in local.acl_routes : "${r}:*"] },
      { action = "accept", src = ["tag:backend", "tag:dns"], dst = [for p in local.acl_dns_ports : "tag:dns:${p}"] },
      { action = "accept", src = ["tag:backend", "tag:dns"], dst = ["tag:node:53"] },
    ]

    ssh = [
      { action = "accept", src = ["autogroup:member"], dst = ["autogroup:self"], users = ["autogroup:nonroot", "root"] },
      { action = "accept", src = ["autogroup:member"], dst = local.acl_tags, users = ["autogroup:nonroot", "root"] },
    ]

    tests = [
      { src = "tag:node", accept = ["tag:node:6443", "tag:node:10250", "tag:dns:53", "tag:dns:853", "tag:dns:9100", "tag:backend:8090", "tag:backend:32400"] },
      { src = "tag:dns", accept = ["tag:node:53", "tag:dns:53"], deny = ["tag:node:22", "tag:node:6443", "tag:backend:22"] },
      { src = "tag:backend", accept = ["tag:node:53", "tag:dns:53", "tag:dns:853"], deny = ["tag:node:22", "tag:node:6443", "tag:dns:22", "tag:dns:9100", "tag:backend:22"] },
    ]
  }

  acl_tag_for = merge([for r in local.acl_roles : { for h, id in local.acl_ids[r] : h => { id = id, tag = "tag:${r}" } }]...)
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
# three server tags, so a joining server is tagged by construction, and it does not expire. Ansible keeps doing the
# install and the join; the secret is copied once into the Ansible inventory secrets (see docs/terraform/overview.md).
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
