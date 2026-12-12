# OAuth client for MCP clients of the LAN-only agentgateway (agentgateway-mcp). Admins
# only (see access.tf). MCP clients are public PKCE clients that redirect to a random loopback port, so
# redirect URIs are matched by regex. Open-source Authentik has no dynamic client
# registration; the gateway advertises this pre-registered client instead.

locals {
  agentgateway_client_id = "agentgateway-mcp"
}

resource "authentik_provider_oauth2" "agentgateway_mcp" {
  name                       = "Agentgateway MCP OIDC"
  authentication_flow        = authentik_flow.login_choice.uuid
  depends_on                 = [authentik_flow_stage_binding.login_choice]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = local.agentgateway_client_id
  client_type                = "public"
  grant_types                = ["authorization_code", "refresh_token"]
  access_code_validity       = "minutes=1"
  access_token_validity      = "minutes=15"
  refresh_token_validity     = "days=7"
  include_claims_in_id_token = true
  allowed_redirect_uris = [
    {
      matching_mode     = "regex"
      redirect_uri_type = "authorization"
      url               = "^http://(localhost|127\\.0\\.0\\.1):[0-9]+/(callback(/[A-Za-z0-9_-]+)?|oauth/callback)$"
    },
  ]
  signing_key = authentik_certificate_key_pair.signing.id
  issuer_mode = "per_provider"
  sub_mode    = "hashed_user_id"
  property_mappings = [
    authentik_property_mapping_provider_scope.oidc_openid.id,
    authentik_property_mapping_provider_scope.oidc_email.id,
    authentik_property_mapping_provider_scope.oidc_profile.id,
    authentik_property_mapping_provider_scope.oidc_offline_access.id,
  ]
}

resource "authentik_application" "agentgateway_mcp" {
  name               = "Agentgateway MCP"
  slug               = "agentgateway-mcp"
  group              = "ingress"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/model-context-protocol.png"
  protocol_provider  = authentik_provider_oauth2.agentgateway_mcp.id
  policy_engine_mode = "any"
}

# Admin portal login (client `agentgateway`). A separate confidential client from the MCP one: the
# portal API accepts bearer tokens for its own client id, so MCP tokens must never carry it.
# Browser login for the agentgateway admin portal. The client secret lives in
# the gateway's own values file so both sides read the same value.
data "sops_file" "agentgateway" {
  source_file = "../../kubernetes/apps/homelab/agentgateway/values.sops.yaml"
  input_type  = "yaml"
}


resource "authentik_provider_oauth2" "agentgateway" {
  name                = "Agentgateway OIDC"
  authentication_flow = authentik_flow.login_choice.uuid
  # After the MCP client: the two swapped names must not clash while renaming
  depends_on                 = [authentik_flow_stage_binding.login_choice, authentik_provider_oauth2.agentgateway_mcp]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = "agentgateway"
  client_secret              = yamldecode(data.sops_file.agentgateway.raw).secret.stringData["UI_CLIENT_SECRET"]
  client_type                = "confidential"
  grant_types                = ["authorization_code", "client_credentials"]
  access_code_validity       = "minutes=1"
  access_token_validity      = "minutes=5"
  include_claims_in_id_token = true
  allowed_redirect_uris = [{
    matching_mode     = "strict"
    redirect_uri_type = "authorization"
    url               = "https://mcp.local.${local.apps_domain}/oauth/callback"
  }]
  signing_key = authentik_certificate_key_pair.signing.id
  issuer_mode = "per_provider"
  sub_mode    = "hashed_user_id"
  property_mappings = [
    authentik_property_mapping_provider_scope.oidc_openid.id,
    authentik_property_mapping_provider_scope.oidc_email.id,
    authentik_property_mapping_provider_scope.oidc_profile.id,
  ]
}

resource "authentik_application" "agentgateway" {
  name               = "Agentgateway"
  slug               = "agentgateway"
  group              = "ingress"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/model-context-protocol.png"
  meta_launch_url    = "https://mcp.local.${local.apps_domain}/ui/"
  protocol_provider  = authentik_provider_oauth2.agentgateway.id
  depends_on         = [authentik_application.agentgateway_mcp]
  policy_engine_mode = "any"
}

# Machine identity for terraform/agentgateway. It signs in to the portal client with the
# client credentials grant and may open only the portal application (no group, so it gets
# nothing else). The app password is read from the outputs and stored in that module's SOPS file.
resource "authentik_user" "agentgateway_terraform" {
  username  = "agentgateway-terraform"
  name      = "agentgateway - terraform"
  type      = "service_account"
  path      = "goauthentik.io/service-accounts"
  is_active = true

  lifecycle {
    ignore_changes = [groups, attributes, password]
  }
}

resource "authentik_token" "agentgateway_terraform" {
  identifier   = "service-account-agentgateway-terraform-password"
  user         = authentik_user.agentgateway_terraform.id
  intent       = "app_password"
  expiring     = false
  retrieve_key = true
}

resource "authentik_policy_binding" "agentgateway_terraform" {
  target         = authentik_application.agentgateway.uuid
  user           = authentik_user.agentgateway_terraform.id
  order          = 0
  failure_result = false
}

output "agentgateway_terraform_token" {
  description = "App password of the agentgateway-terraform service account (copy into terraform/agentgateway/secrets.sops.yaml)"
  value       = authentik_token.agentgateway_terraform.key
  sensitive   = true
}
