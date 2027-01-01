# Cloudflare Access sessions are deliberately short (1h): each hour Access sends
# the user back to Authentik, which signs them in silently from its own 8h
# session (no passkey prompt) and issues a fresh groups claim. Removing a user
# from an app group therefore takes effect within an hour. The passkey is only
# asked when the Authentik session itself ends.
resource "cloudflare_zero_trust_access_policy" "firefly" {
  account_id       = var.account_id
  name             = "Allow Firefly users"
  decision         = "allow"
  session_duration = "1h"
  # Membership of the Authentik groups is managed in Authentik, not here.
  include = local.group_includes["firefly"]
  require = [{
    login_method = { id = var.authentik_idp_id }
  }]
}

resource "cloudflare_zero_trust_access_application" "firefly" {
  account_id                 = var.account_id
  name                       = "Firefly III"
  domain                     = "firefly.${var.domain}"
  type                       = "self_hosted"
  session_duration           = "1h"
  allowed_idps               = [var.authentik_idp_id]
  auto_redirect_to_identity  = false
  http_only_cookie_attribute = true
  same_site_cookie_attribute = "lax"
  app_launcher_visible       = false
  policies = [{
    id         = cloudflare_zero_trust_access_policy.firefly.id
    precedence = 1
    }, {
    id         = cloudflare_zero_trust_access_policy.probe.id
    precedence = 2
  }]
}
