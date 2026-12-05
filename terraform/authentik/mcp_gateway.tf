# OAuth client for the LAN MCP gateway. MCP clients (Claude Code, desktop apps)
# are public PKCE clients that redirect to a random loopback port, so redirect
# URIs are matched by regex. Open-source Authentik has no dynamic client
# registration; the gateway advertises this pre-registered client instead.

locals {
  mcp_gateway_client_id = "mcp-gateway"
}

resource "authentik_provider_oauth2" "mcp_gateway" {
  name                       = "MCP Gateway OIDC"
  authentication_flow        = authentik_flow.login_choice.uuid
  depends_on                 = [authentik_flow_stage_binding.login_choice]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = local.mcp_gateway_client_id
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
      url               = "^http://(localhost|127\\.0\\.0\\.1):[0-9]+/(callback|oauth/callback)$"
    },
    {
      matching_mode     = "strict"
      redirect_uri_type = "authorization"
      url               = "https://claude.ai/api/mcp/auth_callback"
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

resource "authentik_application" "mcp_gateway" {
  name               = "MCP Gateway"
  slug               = "mcp-gateway"
  group              = "ingress"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/model-context-protocol.png"
  protocol_provider  = authentik_provider_oauth2.mcp_gateway.id
  policy_engine_mode = "any"
}

# MCP tools can change the house and the dashboards, so admins only.
resource "authentik_policy_binding" "mcp_gateway_admins" {
  target         = authentik_application.mcp_gateway.uuid
  group          = authentik_group.access["g1"].id
  order          = 0
  failure_result = false
}
