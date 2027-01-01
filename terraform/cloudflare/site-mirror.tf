# The homelab zone's apex serves the same website as the personal domain. GitHub Pages accepts one custom domain per
# site, so a CNAME would get a 404 and a certificate error: a Worker fetches the site instead. The custom domain
# creates and owns the apex DNS record and its certificate, so the apex must not be listed in the zone's records file.
# The zone's WAF rules (countries, bots) apply here, unlike on the personal domain.
resource "cloudflare_workers_script" "site_mirror" {
  account_id         = data.sops_file.secrets.data["account_id"]
  script_name        = "site-mirror"
  content            = file("${path.module}/workers/site-mirror.js")
  main_module        = "site-mirror.js"
  compatibility_date = "2026-12-01"

  bindings = [{
    name = "ORIGIN"
    type = "plain_text"
    text = data.sops_file.secrets.data["zones.1.domain"]
  }]
}

resource "cloudflare_workers_custom_domain" "site_mirror" {
  account_id = data.sops_file.secrets.data["account_id"]
  zone_id    = data.sops_file.secrets.data["zones.0.zone_id"]
  hostname   = data.sops_file.secrets.data["zones.0.domain"]
  service    = cloudflare_workers_script.site_mirror.script_name
}

# The Worker answers www with a redirect to the apex.
resource "cloudflare_workers_custom_domain" "site_mirror_www" {
  # The records module must release the name first.
  depends_on = [module.dns_zone_homelab]

  account_id = data.sops_file.secrets.data["account_id"]
  zone_id    = data.sops_file.secrets.data["zones.0.zone_id"]
  hostname   = "www.${data.sops_file.secrets.data["zones.0.domain"]}"
  service    = cloudflare_workers_script.site_mirror.script_name
}

# The personal zone's www redirects the same way. Cloudflare issues its certificate; the apex stays on GitHub Pages.
resource "cloudflare_workers_custom_domain" "personal_www" {
  # The records module must release the name first.
  depends_on = [module.dns_zone_personal]

  account_id = data.sops_file.secrets.data["account_id"]
  zone_id    = data.sops_file.secrets.data["zones.1.zone_id"]
  hostname   = "www.${data.sops_file.secrets.data["zones.1.domain"]}"
  service    = cloudflare_workers_script.site_mirror.script_name
}

# The personal apex is proxied GitHub Pages. GitHub may fail to renew its certificate behind the proxy, which Full
# (strict) would turn into an outage. Skip the certificate check for that one hostname; everything else stays strict.
resource "cloudflare_ruleset" "pages_ssl" {
  zone_id = data.sops_file.secrets.data["zones.1.zone_id"]
  name    = "SSL mode for the GitHub Pages apex"
  kind    = "zone"
  phase   = "http_config_settings"

  rules = [{
    description       = "Do not verify the GitHub Pages certificate on the apex"
    expression        = "(http.host eq ${jsonencode(data.sops_file.secrets.data["zones.1.domain"])})"
    action            = "set_config"
    action_parameters = { ssl = "full" }
    enabled           = true
  }]
}
