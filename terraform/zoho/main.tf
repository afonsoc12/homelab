# Zoho Mail: adds the mailbox domain, verifies it and sets up DKIM through Zoho's Mail API, then publishes the DNS records
# the domain needs as an output. The records themselves are created by the cloudflare module, which reads them from here.
# No provider exists for Zoho Mail that is fit to depend on, so this talks to the API with the restful provider.
#
# The API cannot verify what is not yet in DNS, so a domain is set up in stages (var.stage). After each one, apply
# `cloudflare` to publish the records, then raise the stage and apply this module again:
#   1. Add the domain. Outputs MX, SPF, DMARC and the verification record.
#   2. Verify the domain, enable mail hosting and create the DKIM key. Outputs the DKIM record as well.
#   3. Verify DKIM, MX and SPF.
# Always apply `zoho` first, then `cloudflare`.
data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

variable "stage" {
  description = "How far to take the domain: 1 add it, 2 also verify it and create DKIM, 3 also verify DKIM"
  type        = number
  default     = 3 # the domain is set up; a lower stage would destroy the later steps

  validation {
    condition     = contains([1, 2, 3], var.stage)
    error_message = "stage must be 1, 2 or 3."
  }
}

locals {
  # Zoho's data centres: com, eu, uk, in, com.au, jp, ca, sa, ae, sg. The account lives in one, and its servers follow.
  region = data.sops_file.secrets.data["region"]
  domain = data.sops_file.secrets.data["domain"]
  zoid   = data.sops_file.secrets.data["zoid"]

  # What the SPF record includes, as Zoho's admin console gives it. Elsewhere it follows the region.
  spf_include   = lookup({ uk = "zohomailcloud.co.uk" }, local.region, "zohomail.${local.region}")
  dkim_selector = "zmail"
  api           = "/api/organization/${local.zoid}/domains"
  domain_path   = "${local.api}/${local.domain}"
}

# A short-lived access token from the refresh token that Zoho's Self Client gave out. Zoho takes it as `Zoho-oauthtoken`
# rather than `Bearer`.
data "http" "token" {
  url    = "https://accounts.zoho.${local.region}/oauth/v2/token"
  method = "POST"
  request_headers = {
    Content-Type = "application/x-www-form-urlencoded"
  }
  request_body = join("&", [for k, v in {
    grant_type    = "refresh_token"
    client_id     = data.sops_file.secrets.data["client_id"]
    client_secret = data.sops_file.secrets.data["client_secret"]
    refresh_token = data.sops_file.secrets.data["refresh_token"]
  } : "${k}=${urlencode(v)}"])

  lifecycle {
    postcondition {
      condition     = self.status_code == 200 && can(jsondecode(self.response_body).access_token)
      error_message = "Zoho did not issue an access token. Check region, client_id, client_secret and refresh_token."
    }
  }
}

locals {
  access_token = sensitive(jsondecode(data.http.token.response_body).access_token)
}

provider "restful" {
  base_url = "https://mail.zoho.${local.region}"

  security = {
    apikey = [{
      in    = "header"
      name  = "Authorization"
      value = "Zoho-oauthtoken ${local.access_token}"
    }]
  }
}

resource "restful_resource" "domain" {
  path          = local.api
  create_method = "POST"
  body          = { domainName = local.domain }

  read_path     = local.domain_path
  read_selector = "data"

  delete_method = "DELETE"
  delete_path   = local.domain_path

  # Removing the domain from Zoho takes its mail down with it.
  lifecycle {
    prevent_destroy = true
  }
}

# What Zoho shows for the domain: the verification codes and the DKIM keys.
data "restful_resource" "domain" {
  id              = local.domain_path
  allow_not_exist = true
  selector        = "data"

  depends_on = [restful_resource.domain, restful_operation.verify_domain, restful_operation.enable_hosting, restful_operation.dkim]
}

# The same, read again once DKIM has been verified, for the checks at the end.
data "restful_resource" "final" {
  id              = local.domain_path
  allow_not_exist = true
  selector        = "data"

  depends_on = [data.restful_resource.domain, restful_operation.verify_dkim, restful_operation.verify_mx, restful_operation.verify_spf]
}

resource "restful_operation" "verify_domain" {
  count = var.stage >= 2 ? 1 : 0

  path   = local.domain_path
  method = "PUT"
  body   = { mode = "verifyDomainByTXT" }

  depends_on = [restful_resource.domain]
}

# Zoho hosts no mail for a domain until this is switched on, and refuses DKIM before then.
resource "restful_operation" "enable_hosting" {
  count = var.stage >= 2 ? 1 : 0

  path   = local.domain_path
  method = "PUT"
  body   = { mode = "enableMailHosting" }

  depends_on = [restful_operation.verify_domain]
}

resource "restful_operation" "dkim" {
  count = var.stage >= 2 ? 1 : 0

  path   = local.domain_path
  method = "PUT"
  body = {
    mode      = "addDkimDetail"
    selector  = local.dkim_selector
    keySize   = 2048
    isDefault = true
  }

  depends_on = [restful_operation.enable_hosting]
}

resource "restful_operation" "verify_dkim" {
  count = var.stage >= 3 ? 1 : 0

  path   = local.domain_path
  method = "PUT"
  body = {
    mode   = "verifyDkimKey"
    dkimId = tonumber(local.dkim.dkimId)
  }

  depends_on = [restful_operation.dkim]
}

# Zoho checks the MX and SPF records only when asked. (The SPF mode is capitalised in its docs.)
resource "restful_operation" "verify_mx" {
  count = var.stage >= 3 ? 1 : 0

  path   = local.domain_path
  method = "PUT"
  body   = { mode = "verifyMxRecord" }

  depends_on = [restful_operation.enable_hosting]
}

resource "restful_operation" "verify_spf" {
  count = var.stage >= 3 ? 1 : 0

  path   = local.domain_path
  method = "PUT"
  body   = { mode = "VerifySpfRecord" }

  depends_on = [restful_operation.enable_hosting]
}

locals {
  details = try(data.restful_resource.domain.output, {})
  # The selector is ours; the key is Zoho's.
  dkim = try([for k in local.details.dkimDetailList : k if k.selector == local.dkim_selector][0], null)

  verification_code = try(local.details.CNAMEVerificationCode, "")
  dkim_value        = try(local.dkim.publicKey, "")

  # Names are relative to the zone, "@" being the domain itself.
  records = concat(
    [for i, host in ["mx", "mx2", "mx3"] : {
      name     = "@"
      type     = "MX"
      content  = "${host}.zoho.${local.region}"
      priority = [10, 20, 50][i]
    }],
    [
      { name = "@", type = "TXT", content = "v=spf1 include:${local.spf_include} ~all", priority = null },
      # Mail that fails SPF and DKIM goes to spam. Zoho is the only sender of this domain, and its mail passes both.
      { name = "_dmarc", type = "TXT", content = "v=DMARC1; p=quarantine; pct=100", priority = null },
    ],
    local.verification_code == "" ? [] : [
      { name = "@", type = "TXT", content = "zoho-verification=${local.verification_code}.zmverify.zoho.${local.region}", priority = null },
    ],
    local.dkim_value == "" ? [] : [
      { name = "${local.dkim_selector}._domainkey", type = "TXT", content = local.dkim_value, priority = null },
    ],
  )
}

check "domain_verified" {
  assert {
    condition     = var.stage < 2 || try(data.restful_resource.final.output.verificationStatus, false)
    error_message = "Zoho has not verified the domain. Apply cloudflare so the verification record is published, then apply zoho again."
  }
}

check "dkim_verified" {
  assert {
    condition     = var.stage < 3 || try(data.restful_resource.final.output.dkimstatus, false)
    error_message = "Zoho has not verified DKIM. Apply cloudflare so the DKIM record is published, then apply zoho again."
  }
}
