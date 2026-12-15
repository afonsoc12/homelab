locals {
  settings = {
    # SSL / TLS
    ssl                      = var.ssl_mode
    min_tls_version          = var.min_tls_version
    always_use_https         = var.always_use_https ? "on" : "off"
    tls_1_3                  = "on"
    opportunistic_encryption = "on"
    automatic_https_rewrites = "on"

    # Performance (skip http2, http3, early_hints - not editable on free plan)
    brotli = "on"

    # Security. security_level stays "medium": "high" would challenge more of
    # the AWS addresses Alexa calls from, which cannot solve a challenge.
    security_level = "medium"
    browser_check  = "on"
    challenge_ttl  = 1800
    # No 0-RTT: early data can be replayed.
    "0rtt" = "off"
    # Skip visitor_ip - not editable

    # Network
    ipv6 = "on"
  }

  # HSTS for the proxied hostnames. Subdomains are not included and the zone is
  # not preloaded: LAN-only names under the same domain are not affected.
  hsts = var.hsts_max_age > 0 ? {
    security_header = {
      strict_transport_security = {
        enabled            = true
        max_age            = var.hsts_max_age
        include_subdomains = false
        preload            = false
        nosniff            = true
      }
    }
  } : {}
}

resource "cloudflare_zone_setting" "this" {
  for_each = merge(local.settings, local.hsts)

  zone_id    = var.zone_id
  setting_id = each.key
  value      = each.value
}

resource "cloudflare_zone_dnssec" "this" {
  count   = var.dnssec_enabled ? 1 : 0
  zone_id = var.zone_id
  status  = "active"
}
