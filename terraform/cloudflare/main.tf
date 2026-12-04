data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

provider "cloudflare" {
  api_token = data.sops_file.secrets.data["api_token"]
}

module "dns_zone_homelab" {
  source       = "./dns"
  zone_id      = data.sops_file.secrets.data["zones.0.zone_id"]
  records_file = "${path.module}/dns/zone-homelab.sops.yaml"
}

module "dns_zone_personal" {
  source       = "./dns"
  zone_id      = data.sops_file.secrets.data["zones.1.zone_id"]
  records_file = "${path.module}/dns/zone-personal.sops.yaml"
}

module "zone_homelab" {
  source  = "./zone"
  zone_id = data.sops_file.secrets.data["zones.0.zone_id"]

  ssl_mode         = "strict"
  min_tls_version  = "1.2"
  always_use_https = true

  block_bots = true
  aws_callback_endpoints = {
    music-assistant-alexa-skill = ["/"]
    home                        = ["/api/alexa/smart_home", "/auth/token"]
  }
  machine_endpoints = {
    home = ["/api/alexa/smart_home", "/auth/token"]
  }
  geo_block_enabled = true
  geo_allowlist     = ["PT", "GB"]

  domain = data.sops_file.secrets.data["zones.0.domain"]
}

module "zone_personal" {
  source  = "./zone"
  zone_id = data.sops_file.secrets.data["zones.1.zone_id"]

  ssl_mode         = "strict"
  min_tls_version  = "1.2"
  always_use_https = true

  block_bots        = true
  geo_block_enabled = false
}

module "tunnels" {
  depends_on         = [module.zone_homelab]
  source             = "./tunnels"
  account_id         = data.sops_file.secrets.data["account_id"]
  zone_id            = data.sops_file.secrets.data["zones.0.zone_id"]
  domain             = data.sops_file.secrets.data["zones.0.domain"]
  k3s_cluster_secret = data.sops_file.secrets.data["tunnels.k3s_cluster.secret"]
  authentik_idp_id   = cloudflare_zero_trust_access_identity_provider.authentik.id
  firefly_access_emails = [
    data.sops_file.authentik.data["cloudflare_access.email"],
    data.sops_file.authentik.data["firefly.additional_user_email"],
    data.sops_file.authentik.data["firefly.extra_user_email"],
  ]
  owner_access_email = data.sops_file.authentik.data["cloudflare_access.email"]
  access_team_name   = trimsuffix(data.sops_file.authentik.data["cloudflare_access.team_domain"], ".cloudflareaccess.com")
  # sops_file flattens lists to dot-indexed keys — add an index here for each
  # email added to access.spliit_emails in secrets.sops.yaml
  spliit_access_emails = [data.sops_file.secrets.data["access.spliit_emails.0"], data.sops_file.secrets.data["access.spliit_emails.1"]]
}
