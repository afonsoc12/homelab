# These browser-facing hosts require both an explicitly allowed identity and
# the Authentik login method. Machine clients must authenticate to Access too.
locals {
  # Cloudflare allows an identity when its Authentik token carries the app's
  # group or the administrator group (see authentik/cloudflare_groups.tf).
  group_includes = {
    for host in concat(keys(local.interactive_apps), ["firefly", "split"]) : host => [
      for group in ["app-${host}", "app-admin"] : {
        oidc = {
          claim_name           = "groups"
          claim_value          = group
          identity_provider_id = var.authentik_idp_id
        }
      }
    ]
  }

  interactive_apps = {
    home                        = "Home Assistant"
    seerr                       = "Seerr"
    calibre                     = "Calibre-Web"
    rss                         = "FreshRSS"
    status                      = "Uptime Kuma"
    wallabag                    = "Wallabag"
    music-assistant-stream      = "Music Assistant stream"
    music-assistant-alexa-skill = "Music Assistant Alexa skill"
  }
}

# Access follows Authentik group membership: "app-<host>" for the app, or
# "app-admin" for administrators. No per-user Terraform is needed.
resource "cloudflare_zero_trust_access_policy" "interactive" {
  for_each         = local.interactive_apps
  account_id       = var.account_id
  name             = "Allow app-${each.key} group through Authentik"
  decision         = "allow"
  session_duration = "1h"
  include          = local.group_includes[each.key]
  require          = [{ login_method = { id = var.authentik_idp_id } }]
}

resource "cloudflare_zero_trust_access_application" "interactive" {
  for_each                   = local.interactive_apps
  account_id                 = var.account_id
  name                       = each.value
  domain                     = "${each.key}.${var.domain}"
  type                       = "self_hosted"
  session_duration           = "1h"
  allowed_idps               = [var.authentik_idp_id]
  http_only_cookie_attribute = true
  policies = [{
    id         = cloudflare_zero_trust_access_policy.interactive[each.key].id
    precedence = 1
  }]
}

# The former shared policy becomes the Home Assistant policy in place, so no
# policy has to be deleted while applications still reference it.
moved {
  from = cloudflare_zero_trust_access_policy.interactive
  to   = cloudflare_zero_trust_access_policy.interactive["home"]
}
