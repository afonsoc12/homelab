# Zoho Mail only: works out the DNS records the mailbox domain needs and publishes them as an output. The records
# themselves are created by the cloudflare module, which reads them from here. Zoho has no provider that can add a
# domain or read its codes, so the values Zoho shows in its admin console are kept in secrets.sops.yaml.
#
# Apply order for a new domain:
#   1. Add the domain in the Zoho admin console (Domains), pick the data centre in `region`.
#   2. Apply this module, then `cloudflare`: MX, SPF and DMARC go live.
#   3. Put the console's verification code in `verification_code`, apply both again, verify the domain in Zoho.
#   4. Put the console's DKIM selector and public key in `dkim_selector` and `dkim_value`, apply both again.
data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

locals {
  # Zoho's data centres: com, eu, in, com.au, jp, ca, sa, com.cn. The account lives in one, and its mail servers follow.
  region = data.sops_file.secrets.data["region"]

  verification_code = trimspace(data.sops_file.secrets.data["verification_code"])
  dkim_selector     = trimspace(data.sops_file.secrets.data["dkim_selector"])
  dkim_value        = trimspace(data.sops_file.secrets.data["dkim_value"])

  # Names are relative to the zone, "@" being the domain itself.
  records = concat(
    [for i, host in ["mx", "mx2", "mx3"] : {
      name     = "@"
      type     = "MX"
      content  = "${host}.zoho.${local.region}"
      priority = [10, 20, 50][i]
    }],
    [
      { name = "@", type = "TXT", content = "v=spf1 include:zoho.${local.region} ~all", priority = null },
      # Report only for now. Tighten to quarantine or reject once the mail passes SPF and DKIM.
      { name = "_dmarc", type = "TXT", content = "v=DMARC1; p=none", priority = null },
    ],
    local.verification_code == "" ? [] : [
      { name = "@", type = "TXT", content = "zoho-verification=${local.verification_code}.zmverify.zoho.${local.region}", priority = null },
    ],
    local.dkim_selector == "" || local.dkim_value == "" ? [] : [
      { name = "${local.dkim_selector}._domainkey", type = "TXT", content = local.dkim_value, priority = null },
    ],
  )
}
