data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

provider "cloudflare" {
  api_token = data.sops_file.secrets.data["api_token"]
}

# The Mailjet module outputs what Mailjet expects in the domain's DNS; the records are created here. Same bucket and
# credentials as this module's own state, read from the encrypted backend file. Apply `mailjet` first when they change.
data "sops_file" "backend" {
  source_file = "${path.module}/../backend.sops.tfbackend"
  input_type  = "raw"
}

locals {
  # The backend file is `key = "value"` lines.
  backend = {
    for line in split("\n", data.sops_file.backend.raw) :
    regex("^\\s*(\\w+)", line)[0] => regex("=\\s*\"(.*)\"", line)[0]
    if can(regex("^\\s*\\w+\\s*=\\s*\".*\"", line))
  }
}

data "terraform_remote_state" "mailjet" {
  backend = "s3"
  config = {
    bucket                      = local.backend.bucket
    key                         = "homelab/mailjet"
    region                      = local.backend.region
    endpoints                   = { s3 = local.backend.endpoint }
    access_key                  = local.backend.access_key
    secret_key                  = local.backend.secret_key
    encrypt                     = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
    skip_metadata_api_check     = true
    use_path_style              = true
  }
}

# Same for Zoho Mail: the zoho module works out the records, they are created here. Apply `zoho` first when they change.
data "terraform_remote_state" "zoho" {
  backend = "s3"
  config = {
    bucket                      = local.backend.bucket
    key                         = "homelab/zoho"
    region                      = local.backend.region
    endpoints                   = { s3 = local.backend.endpoint }
    access_key                  = local.backend.access_key
    secret_key                  = local.backend.secret_key
    encrypt                     = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
    skip_metadata_api_check     = true
    use_path_style              = true
  }
}

locals {
  mailjet = nonsensitive(data.terraform_remote_state.mailjet.outputs.dns)

  # As Cloudflare returns TXT content: quoted, in pieces of at most 255 characters.
  mailjet_records = [for record in [
    { name = local.mailjet.ownership_name, value = local.mailjet.ownership_value },
    { name = local.mailjet.dkim_name, value = local.mailjet.dkim_value },
    # Mailjet recommends "?all" (neutral). Soft-fail anything else, so mail that pretends to be the domain is marked.
    { name = data.sops_file.secrets.data["zones.2.domain"], value = replace(local.mailjet.spf_value, "?all", "~all") },
    ] : {
    name    = record.name
    type    = "TXT"
    proxied = false
    content = join(" ", [for piece in regexall(".{1,255}", record.value) : "\"${piece}\""])
  }]
}

locals {
  # The mailbox domain is the personal zone. TXT values are quoted and split as Cloudflare returns them (see above).
  zoho_dns = nonsensitive(data.terraform_remote_state.zoho.outputs.dns)
  zoho_records = [for i, record in local.zoho_dns : {
    # Cloudflare wants the apex spelled out.
    name = record.name == "@" ? data.sops_file.secrets.data["zones.1.domain"] : record.name
    # Records of one name and type (the MX set, the apex TXTs) need their own index. Counted from 100 so that none can
    # clash with an index in the zone's own records file.
    index    = 100 + length([for earlier in slice(local.zoho_dns, 0, i) : earlier if earlier.name == record.name && earlier.type == record.type])
    type     = record.type
    proxied  = false
    priority = record.priority
    content  = record.type == "TXT" ? join(" ", [for piece in regexall(".{1,255}", record.content) : "\"${piece}\""]) : record.content
  }]
}

# zones.2 is the homelab zone: public hostnames, tunnel, tokens and mail point at it. zones.0 is the previous homelab
# zone, left as it was until it is decommissioned (docs/runbooks/domain-migration.md).
module "dns_zone_primary" {
  source        = "./dns"
  zone_id       = data.sops_file.secrets.data["zones.2.zone_id"]
  records_file  = "${path.module}/dns/zone-primary.sops.yaml"
  extra_records = local.mailjet_records
}

module "dns_zone_homelab" {
  source       = "./dns"
  zone_id      = data.sops_file.secrets.data["zones.0.zone_id"]
  records_file = "${path.module}/dns/zone-homelab.sops.yaml"
}

module "dns_zone_personal" {
  source        = "./dns"
  zone_id       = data.sops_file.secrets.data["zones.1.zone_id"]
  records_file  = "${path.module}/dns/zone-personal.sops.yaml"
  extra_records = local.zoho_records
}

module "zone_primary" {
  source  = "./zone"
  zone_id = data.sops_file.secrets.data["zones.2.zone_id"]

  ssl_mode         = "strict"
  min_tls_version  = "1.2"
  always_use_https = true

  block_bots = true
  aws_callback_endpoints = {
    home = ["/api/alexa/smart_home", "/auth/token"]
  }
  machine_endpoints = {
    home = ["/api/alexa/smart_home", "/auth/token"]
  }
  # The identity provider's admin UI is only for the LAN/VPN.
  blocked_paths = {
    sso = ["/if/admin", "/-/metrics"]
  }
  # Admin-only API areas browsers never call (end users need flows, applications,
  # the current user and brand, authenticators and the OIDC endpoints). Machine
  # clients (outposts, Terraform) send a bearer token and are not affected.
  token_only_paths = {
    sso = [
      "/api/v3/schema",
      "/api/v3/admin/",
      "/api/v3/outposts/",
      "/api/v3/policies/",
      "/api/v3/propertymappings/",
      "/api/v3/providers/",
      "/api/v3/rbac/",
      "/api/v3/crypto/",
      "/api/v3/managed/",
      "/api/v3/core/groups/",
    ]
  }
  # The OAuth token exchange is always a form post.
  machine_endpoint_content_types = {
    home = { "/auth/token" = "application/x-www-form-urlencoded" }
  }
  dnssec_enabled                = true
  forwarding_header_block_hosts = ["sso"]
  geo_block_enabled             = true
  geo_allowlist                 = ["PT", "GB"]

  domain = data.sops_file.secrets.data["zones.2.domain"]
}

module "zone_homelab" {
  source  = "./zone"
  zone_id = data.sops_file.secrets.data["zones.0.zone_id"]

  ssl_mode         = "strict"
  min_tls_version  = "1.2"
  always_use_https = true

  block_bots = true
  aws_callback_endpoints = {
    home = ["/api/alexa/smart_home", "/auth/token"]
  }
  machine_endpoints = {
    home = ["/api/alexa/smart_home", "/auth/token"]
  }
  # The identity provider's admin UI is only for the LAN/VPN.
  blocked_paths = {
    sso = ["/if/admin", "/-/metrics"]
  }
  # Admin-only API areas browsers never call (end users need flows, applications,
  # the current user and brand, authenticators and the OIDC endpoints). Machine
  # clients (outposts, Terraform) send a bearer token and are not affected.
  token_only_paths = {
    sso = [
      "/api/v3/schema",
      "/api/v3/admin/",
      "/api/v3/outposts/",
      "/api/v3/policies/",
      "/api/v3/propertymappings/",
      "/api/v3/providers/",
      "/api/v3/rbac/",
      "/api/v3/crypto/",
      "/api/v3/managed/",
      "/api/v3/core/groups/",
    ]
  }
  # The OAuth token exchange is always a form post.
  machine_endpoint_content_types = {
    home = { "/auth/token" = "application/x-www-form-urlencoded" }
  }
  dnssec_enabled                = true
  forwarding_header_block_hosts = ["sso"]
  geo_block_enabled             = true
  geo_allowlist                 = ["PT", "GB"]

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
  dnssec_enabled    = true
}

module "tunnels" {
  depends_on         = [module.zone_primary]
  source             = "./tunnels"
  account_id         = data.sops_file.secrets.data["account_id"]
  zone_id            = data.sops_file.secrets.data["zones.2.zone_id"]
  domain             = data.sops_file.secrets.data["zones.2.domain"]
  k3s_cluster_secret = data.sops_file.secrets.data["tunnels.k3s_cluster.secret"]
  authentik_idp_id   = cloudflare_zero_trust_access_identity_provider.authentik.id
  access_team_name   = trimsuffix(data.sops_file.authentik.data["cloudflare_access.team_domain"], ".cloudflareaccess.com")
}
