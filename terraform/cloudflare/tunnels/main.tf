# ── k3s-cluster ──────────────────────────────────────────────────────────────

resource "cloudflare_zero_trust_tunnel_cloudflared" "k3s_cluster" {
  account_id    = var.account_id
  name          = "k3s-cluster"
  tunnel_secret = var.k3s_cluster_secret
  # "cloudflare" means the tunnel config is managed remotely via
  # cloudflare_zero_trust_tunnel_cloudflared_config (not embedded locally).
  config_src = "cloudflare"

  lifecycle {
    # tunnel_secret: API never returns it on read, so import leaves it null.
    ignore_changes = [tunnel_secret]
  }
}

resource "cloudflare_zero_trust_tunnel_cloudflared_config" "k3s_cluster" {
  account_id = var.account_id
  tunnel_id  = cloudflare_zero_trust_tunnel_cloudflared.k3s_cluster.id

  config = {
    # Order matches Cloudflare state (first match wins)
    ingress = [
      # Alexa account linking exchanges OAuth credentials with Home Assistant.
      # The native token endpoint authenticates the request; Alexa cannot send
      # Cloudflare Access service-token headers for this exchange.
      {
        hostname = "home.${var.domain}"
        path     = "^/auth/token$"
        service  = "https://contour-envoy"
        origin_request = {
          origin_server_name = "home.${var.domain}"
          no_tls_verify      = false
          connect_timeout    = 10
          tls_timeout        = 10
        }
      },

      # Shared hostname: authenticate the exact command route separately.
      {
        hostname = "home.${var.domain}"
        path     = "^/api/alexa/smart_home$"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.home_assistant_alexa.aud]
          }
          origin_server_name = "home.${var.domain}"
          no_tls_verify      = false
          connect_timeout    = 10
          tls_timeout        = 10
        }
      },

      {
        hostname = "firefly.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.firefly.aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "firefly.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "home.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["home"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "home.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "mcp.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.mcp.aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "mcp.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "seerr.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["seerr"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "seerr.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "calibre.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["calibre"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "calibre.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "rss.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["rss"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "rss.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "status.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["status"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "status.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "wallabag.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["wallabag"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "wallabag.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "sso.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          no_tls_verify      = false
          origin_server_name = "sso.${var.domain}"
        }
      },
      {
        hostname = "split.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.spliit.aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "split.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "music-assistant-stream.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["music-assistant-stream"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "music-assistant-stream.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        hostname = "music-assistant-alexa-skill.${var.domain}"
        service  = "https://contour-envoy"
        origin_request = {
          access = {
            required  = true
            team_name = var.access_team_name
            aud_tag   = [cloudflare_zero_trust_access_application.interactive["music-assistant-alexa-skill"].aud]
          }
          connect_timeout          = 30
          disable_chunked_encoding = false
          http2_origin             = false
          keep_alive_connections   = 100
          keep_alive_timeout       = 90
          no_happy_eyeballs        = false
          no_tls_verify            = false
          origin_server_name       = "music-assistant-alexa-skill.${var.domain}"
          tcp_keep_alive           = 30
          tls_timeout              = 10
        }
      },
      {
        service = "http_status:404"
      },
    ]
  }
}

locals {
  k3s_cluster_subdomains = toset(["calibre", "firefly", "home", "mcp", "music-assistant-alexa-skill", "music-assistant-stream", "rss", "seerr", "split", "sso", "status", "wallabag"])
}

# Additional public access policy for Spliit's hostname.
resource "cloudflare_zero_trust_access_policy" "spliit" {
  account_id       = var.account_id
  name             = "Allow Spliit friends"
  decision         = "allow"
  session_duration = "8h"
  require          = [{ login_method = { id = var.authentik_idp_id } }]
  include = [
    for e in var.spliit_access_emails : {
      email = {
        email = e
      }
    }
  ]
}

resource "cloudflare_zero_trust_access_application" "spliit" {
  account_id                 = var.account_id
  name                       = "Spliit"
  domain                     = "split.${var.domain}"
  type                       = "self_hosted"
  session_duration           = "8h"
  allowed_idps               = [var.authentik_idp_id]
  http_only_cookie_attribute = true
  policies = [
    {
      id         = cloudflare_zero_trust_access_policy.spliit.id
      precedence = 1
    }
  ]
}

# Keys use "subdomain|CNAME" format to match import addresses
resource "cloudflare_dns_record" "k3s_cluster" {
  for_each = { for s in local.k3s_cluster_subdomains : "${s}|CNAME" => s }

  zone_id = var.zone_id
  name    = each.value
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.k3s_cluster.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
}
