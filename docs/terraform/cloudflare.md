# Cloudflare Module

Manages Cloudflare DNS, tunnels, and zone-level security settings.

```
terraform/cloudflare/
├── terraform.tf       # Provider config + S3 backend
├── main.tf            # Module composition
├── site-mirror.tf     # Apex Worker serving the personal website
├── workers/           # Worker scripts
├── dns/               # DNS records (per zone)
├── tunnels/           # Cloudflare Tunnel config
└── zone/              # Zone-level settings (SSL, WAF, geo)
```

## `dns` — DNS Records

Manages A/CNAME/MX/TXT records per zone. Records are stored in SOPS-encrypted YAML files (`zone-homelab.sops.yaml`, `zone-personal.sops.yaml`) so hostnames and IPs are not exposed in plaintext.

## `zone` — Zone Settings

Applies per-zone security and performance settings:

```hcl
module "zone_homelab" {
  ssl_mode         = "strict"
  min_tls_version  = "1.2"
  always_use_https = true
  block_bots        = true
  geo_block_enabled = true
  geo_allowlist     = ["PT", "GB"]   # Portugal + UK only
}
```

## `tunnels` — Cloudflare Tunnel

Creates and configures the Cloudflared tunnel that connects the k3s-cluster to the Cloudflare edge. The tunnel secret is read from SOPS. Cloudflare Access adds identity-based protection to supported applications.

## Site mirror

The homelab zone's apex serves the personal website. The site is on GitHub Pages, which accepts one custom domain per site, so a CNAME would return a 404 with a certificate error. `site-mirror.tf` attaches the Worker `workers/site-mirror.js` to the apex instead. The custom domain owns the apex DNS record and certificate, so do not add the apex to the zone's records file. `www` is a second custom domain on the same Worker, which redirects it to the apex.

The personal zone's `www` is attached to the same Worker for the same redirect, because GitHub Pages had not added it to the site's certificate. Do not add either `www` to the records files.

## API tokens

Tokens are created by hand in the Cloudflare dashboard, all with an expiry date, so that Terraform's own token does not need permission to create tokens.

| Token | Used by | Permissions |
|-------|---------|-------------|
| `terraform-homelab` | this module | Zone: read, DNS, settings, WAF, config rules, Workers routes. Account: settings read, Workers scripts, tunnels, Access |
| `ddns-homelab` | DDNS job | DNS write and zone read on the homelab zone |
| `cert-manager-homelab` | cert-manager DNS-01 | DNS write and zone read on the homelab zone |

`acsystems-dev/infra` has its own, narrower token. After rotating a token, put the new value in the matching SOPS file.

## Public access restrictions

The apex and `www` of both zones are public websites, all served from GitHub Pages (`public_hosts`). They accept every country except those in `geo_blocklist`, and verified bots. Only exact hostnames that serve GitHub Pages belong in that list. The personal apex records are proxied so that these rules apply; GitHub may fail to renew its certificate behind the proxy, so a Configuration Rule (`site-mirror.tf`) sets SSL to `full` for the personal apex only; every other hostname stays Full (strict). DNS-only records are not covered by any of these rules.

The homelab zone allows Portugal and the UK. AWS traffic receives an exception only for `POST /` on the Alexa skill callback subdomain; other AWS traffic is subject to the same country and bot rules. Application request verification remains required on that callback.

Forgejo has no public tunnel, DNS record or webhook ingress. Its LAN ingress remains available; GitHub cannot use the former public mirror-sync endpoint.

## Hardening summary

The zone module also enables HSTS, DNSSEC, a longer challenge lifetime and disabled 0-RTT, and blocks admin-only API areas of the identity provider at the edge for browsers (machine clients using bearer tokens are unaffected). Machine endpoints accept only the expected method and content type, and token requests are rate limited. Plan limits (five custom rules, one rate limit rule) apply, so related checks share rules. Access applications use SameSite cookies and stay hidden from the app launcher.
