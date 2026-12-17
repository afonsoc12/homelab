# Every other tailnet setting that the provider can manage. Each resource was imported from the live tailnet, so the
# values below are what the tailnet already had.
#
# Not managed, because the provider has no resource for them: users and their roles, device names and addresses,
# invitations, and device approval (switched off, so every enrolled device is authorised). The tailnet has no webhooks,
# posture integrations, services, extra auth keys or federated identities, and log streaming is not on this plan.

resource "tailscale_tailnet_settings" "this" {
  acls_externally_managed_on                  = false
  devices_approval_on                         = true
  devices_auto_updates_on                     = false
  devices_key_duration_days                   = 180
  users_approval_on                           = true
  users_role_allowed_to_join_external_tailnet = "admin"
  network_flow_logging_on                     = false
  posture_identity_collection_on              = false
  https_enabled                               = false
  route_selection                             = "active-passive-failover"
}

resource "tailscale_contacts" "this" {
  account {
    email = data.sops_file.secrets.data["contact_email"]
  }
  support {
    email = data.sops_file.secrets.data["contact_email"]
  }
  security {
    email = data.sops_file.secrets.data["contact_email"]
  }
}

# Servers never need to sign in again: their keys do not expire.
resource "tailscale_device_key" "this" {
  for_each            = nonsensitive(local.acl_tag_for)
  device_id           = each.value.id
  key_expiry_disabled = true
}

# Subnet routes the nodes advertise (approved here instead of in the admin console). The first node advertises the LAN
# addresses (kept in the secrets); the second is an exit node, and also advertises the ingress address (kept in the
# secrets), so the apps stay reachable over the VPN when the first node is off.
resource "tailscale_device_subnet_routes" "lan" {
  device_id = local.acl_tag_for["k3s-cluster-0"].id
  routes    = local.acl_routes
}

resource "tailscale_device_subnet_routes" "exit" {
  device_id = local.acl_tag_for["k3s-cluster-1"].id
  routes    = concat(["0.0.0.0/0", "::/0"], local.acl_ingress_routes)
}

# The client Terraform itself signs in with. Only the scopes this module needs, so a leaked secret cannot do more than
# manage these resources. It is protected from destruction because replacing it would lock Terraform out.
resource "tailscale_oauth_client" "terraform" {
  description = "terraform"
  scopes      = ["policy_file", "dns", "devices:core", "devices:routes", "auth_keys", "oauth_keys", "feature_settings", "account_settings"]
  tags        = local.acl_tags

  lifecycle {
    prevent_destroy = true
  }
}
