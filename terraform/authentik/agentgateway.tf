# OAuth client for the LAN-only agentgateway. Admins only (see access.tf). MCP
# clients are public PKCE clients that redirect to a random loopback port, so
# redirect URIs are matched by regex. Open-source Authentik has no dynamic client
# registration; the gateway advertises this pre-registered client instead.

locals {
  agentgateway_client_id = "agentgateway"
}

resource "authentik_provider_oauth2" "agentgateway" {
  name                       = "Agentgateway OIDC"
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

resource "authentik_application" "agentgateway" {
  name               = "Agentgateway"
  slug               = "agentgateway"
  group              = "ingress"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/model-context-protocol.png"
  protocol_provider  = authentik_provider_oauth2.agentgateway.id
  policy_engine_mode = "any"
}

# Browser login for the agentgateway admin portal. The client secret lives in
# the gateway's own values file so both sides read the same value.
data "sops_file" "agentgateway" {
  source_file = "../../kubernetes/apps/homelab/agentgateway/values.sops.yaml"
  input_type  = "yaml"
}

locals {
  agentgateway_ui_oidc = yamldecode(
    yamldecode(data.sops_file.agentgateway.raw).extraSecrets[0].stringData["config.yaml"]
  ).ui.policies.oidc
}

resource "authentik_provider_oauth2" "agentgateway_ui" {
  name                       = "Agentgateway UI OIDC"
  authentication_flow        = authentik_flow.login_choice.uuid
  depends_on                 = [authentik_flow_stage_binding.login_choice]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = "agentgateway-ui"
  client_secret              = local.agentgateway_ui_oidc.clientSecret
  client_type                = "confidential"
  grant_types                = ["authorization_code"]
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

resource "authentik_application" "agentgateway_ui" {
  name               = "Agentgateway UI"
  slug               = "agentgateway-ui"
  group              = "ingress"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/model-context-protocol.png"
  meta_launch_url    = "https://mcp.local.${local.apps_domain}/ui/"
  protocol_provider  = authentik_provider_oauth2.agentgateway_ui.id
  policy_engine_mode = "any"
}
