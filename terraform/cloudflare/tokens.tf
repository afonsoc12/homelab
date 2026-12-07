# Account-owned API tokens for in-cluster automation, each limited to the one
# zone it works on. Values are Terraform outputs (sensitive); copy them into the
# matching SOPS files, never into Git in plaintext.
locals {
  token_zone = "com.cloudflare.api.account.zone.${data.sops_file.secrets.data["zones.0.zone_id"]}"

  # Permission group IDs (Cloudflare-wide constants).
  perm_dns_write = "4755a26eedb94da69e1066d98aa820be"
  perm_zone_read = "c8fed203ed3043cba015a93ad1616f1f"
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
    resources = jsonencode({ (local.token_zone) = "*" })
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
    resources = jsonencode({ (local.token_zone) = "*" })
  }]
}
