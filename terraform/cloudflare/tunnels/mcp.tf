# Remote MCP access. Cloudflare Access acts as the OAuth authorization server
# for MCP clients (managed OAuth) and signs users in through Authentik, so the
# gateway only ever sees requests Access has already authenticated. The LAN
# path skips Cloudflare and uses Authentik OAuth directly.

resource "cloudflare_zero_trust_access_policy" "mcp" {
  account_id       = var.account_id
  name             = "Allow owner to MCP gateway through Authentik"
  decision         = "allow"
  session_duration = "8h"
  include          = [{ email = { email = var.owner_access_email } }]
  require          = [{ login_method = { id = var.authentik_idp_id } }]
}

resource "cloudflare_zero_trust_access_application" "mcp" {
  account_id                 = var.account_id
  name                       = "MCP Gateway"
  domain                     = "mcp.${var.domain}"
  type                       = "self_hosted"
  session_duration           = "8h"
  allowed_idps               = [var.authentik_idp_id]
  auto_redirect_to_identity  = true
  http_only_cookie_attribute = true
  policies = [{
    id         = cloudflare_zero_trust_access_policy.mcp.id
    precedence = 1
  }]
  oauth_configuration = {
    enabled = true
    dynamic_client_registration = {
      enabled                = true
      allow_any_on_localhost = true
      allow_any_on_loopback  = true
      allowed_uris           = ["https://claude.ai/api/mcp/auth_callback"]
    }
    grant = {
      access_token_lifetime = "1h"
      session_duration      = "8h"
    }
  }
}
