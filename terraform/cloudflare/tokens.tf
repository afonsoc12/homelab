# Account-owned API tokens for in-cluster automation, each limited to the
# zones it works on (two while the previous homelab zone still exists). Values are Terraform outputs (sensitive); copy them into the
# matching SOPS files, never into Git in plaintext.
data "cloudflare_account_api_token_permission_groups_list" "all" {
  account_id = data.sops_file.secrets.data["account_id"]
}

locals {
  # Look permissions up by name instead of hard-coding IDs.
  perm_ids = {
    for g in data.cloudflare_account_api_token_permission_groups_list.all.result : g.name => g.id
    if contains(g.scopes, "com.cloudflare.api.account.zone")
  }
  # Dashboard equivalents (Create Token > Custom token > Permissions):
  perm_dns_write = local.perm_ids["DNS Write"] # Zone / DNS / Edit
  perm_zone_read = local.perm_ids["Zone Read"] # Zone / Zone / Read

  token_zones = {
    for i in [0, 2] : "com.cloudflare.api.account.zone.${data.sops_file.secrets.data["zones.${i}.zone_id"]}" => "*"
  }
}

# cert-manager: DNS-01 challenges.
resource "cloudflare_account_token" "cert_manager" {
  account_id = data.sops_file.secrets.data["account_id"]
  name       = "k3s cert-manager"

  policies = [{
    effect = "allow"
    permission_groups = [
      { id = local.perm_dns_write },
      { id = local.perm_zone_read },
    ]
    # Dashboard: Zone Resources > Include > Specific zone > <each homelab zone>
    resources = jsonencode(local.token_zones)
  }]
}

# DDNS jobs (both locations): keep A records current.
resource "cloudflare_account_token" "ddns" {
  account_id = data.sops_file.secrets.data["account_id"]
  name       = "cloudflare-ddns"

  policies = [{
    effect = "allow"
    permission_groups = [
      { id = local.perm_dns_write },
      { id = local.perm_zone_read },
    ]
    # Dashboard: Zone Resources > Include > Specific zone > <each homelab zone>
    resources = jsonencode(local.token_zones)
  }]
}
