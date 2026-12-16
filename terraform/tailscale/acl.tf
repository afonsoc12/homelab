# Tailnet access policy: default deny. Servers are tagged, the owner's own devices (laptop, phones) reach everything,
# and the servers reach only what they need. Device names, addresses and the subnet routes come from
# secrets.sops.yaml and the Tailscale API, so nothing is stored in Git.
#
#   tag:node     home and offsite cluster nodes        tag:edge     the public-facing cluster node
#   tag:dns      the DNS server                        tag:backend  hosts the cluster reaches (LED controller, media)
#
# Who can reach what:
#   owner's devices   -> everything, and SSH to every tagged host
#   nodes and edge    -> each other, every port (cluster traffic)
#   nodes and edge    -> the DNS server, port 53 only
#   nodes             -> backends, every port (ingress and apps)
#   edge              -> backends, the media port only
#   nodes and edge    -> the LAN addresses the home node advertises
# Anything else is denied. The `tests` block is checked by Tailscale on every save.
locals {
  acl_node_devices    = toset(nonsensitive(jsondecode(data.sops_file.secrets.data["acl_node_devices"])))
  acl_backend_devices = toset(nonsensitive(jsondecode(data.sops_file.secrets.data["acl_backend_devices"])))
  acl_subnet_routes   = jsondecode(data.sops_file.secrets.data["acl_subnet_routes"])
  acl_media_port      = 32400

  acl_all_tagged = ["tag:node", "tag:edge", "tag:dns", "tag:backend"]

  acl = {
    tagOwners = { for t in local.acl_all_tagged : t => ["autogroup:admin"] }

    acls = [
      { action = "accept", src = ["autogroup:member"], dst = ["*:*"] },
      { action = "accept", src = ["tag:node", "tag:edge"], dst = ["tag:node:*", "tag:edge:*"] },
      { action = "accept", src = ["tag:node", "tag:edge"], dst = ["tag:dns:53"] },
      { action = "accept", src = ["tag:node"], dst = ["tag:backend:*"] },
      { action = "accept", src = ["tag:edge"], dst = ["tag:backend:${local.acl_media_port}"] },
      { action = "accept", src = ["tag:node", "tag:edge"], dst = [for r in local.acl_subnet_routes : "${r}:*"] },
    ]

    ssh = [
      { action = "accept", src = ["autogroup:member"], dst = ["autogroup:self"], users = ["autogroup:nonroot", "root"] },
      { action = "accept", src = ["autogroup:member"], dst = local.acl_all_tagged, users = ["autogroup:nonroot", "root"] },
    ]

    tests = [
      { src = "tag:node", accept = ["tag:node:6443", "tag:dns:53", "tag:backend:8090"], deny = ["tag:dns:22", "tag:dns:80"] },
      { src = "tag:edge", accept = ["tag:node:6443", "tag:dns:53", "tag:backend:${local.acl_media_port}"], deny = ["tag:backend:22", "tag:backend:8090", "tag:dns:22"] },
      { src = "tag:dns", deny = ["tag:node:22", "tag:node:6443", "tag:backend:22"] },
      { src = "tag:backend", deny = ["tag:node:22", "tag:node:6443", "tag:dns:22"] },
    ]
  }
}

data "tailscale_device" "node" {
  for_each = local.acl_node_devices
  hostname = each.key
}

data "tailscale_device" "edge" {
  hostname = data.sops_file.secrets.data["acl_edge_device"]
}

data "tailscale_device" "backend" {
  for_each = local.acl_backend_devices
  hostname = each.key
}

resource "tailscale_acl" "this" {
  acl                        = jsonencode(local.acl)
  overwrite_existing_content = true
}

# Tags are applied after the policy that defines them.
resource "tailscale_device_tags" "node" {
  for_each   = data.tailscale_device.node
  device_id  = each.value.id
  tags       = ["tag:node"]
  depends_on = [tailscale_acl.this]
}

resource "tailscale_device_tags" "edge" {
  device_id  = data.tailscale_device.edge.id
  tags       = ["tag:edge"]
  depends_on = [tailscale_acl.this]
}

resource "tailscale_device_tags" "dns" {
  device_id  = data.tailscale_device.dns["adguard"].id
  tags       = ["tag:dns"]
  depends_on = [tailscale_acl.this]
}

resource "tailscale_device_tags" "backend" {
  for_each   = data.tailscale_device.backend
  device_id  = each.value.id
  tags       = ["tag:backend"]
  depends_on = [tailscale_acl.this]
}
