mock_provider "cloudflare" {}

variables {
  zone_id           = "00000000000000000000000000000000"
  domain            = "example.invalid"
  geo_block_enabled = true
}

run "no_aws_exception_by_default" {
  command = plan

  assert {
    condition     = length(cloudflare_ruleset.waf[0].rules) == 2
    error_message = "Without configured callbacks, only the bot and country rules should exist."
  }
}

run "exact_callback_contract" {
  command = plan

  variables {
    aws_callback_endpoints = {
      home     = ["/auth/token", "/api/alexa/smart_home"]
      callback = ["/"]
    }
  }

  # This exact policy admits only POST from the existing AWS ASN. Host/path
  # pairs must stay separate: it must not allow POST / on home or the Home
  # Assistant APIs on the other callback hostname, unrelated hosts, or GET.
  assert {
    condition = local.aws_callback_expr == join("", [
      "(ip.src.asnum eq 16509 and ssl and http.request.method eq \"POST\" and (",
      "(http.host eq \"callback.example.invalid\" and http.request.uri.path in {\"/\"})",
      " or (http.host eq \"home.example.invalid\" and http.request.uri.path in {\"/api/alexa/smart_home\" \"/auth/token\"})))",
    ])
    error_message = "AWS callbacks must match the exact source, method, hostname and documented endpoint pairs."
  }

  assert {
    condition = (
      length(cloudflare_ruleset.waf[0].rules) == 2 &&
      cloudflare_ruleset.waf[0].rules[0].action == "block" &&
      cloudflare_ruleset.waf[0].rules[1].action == "block" &&
      cloudflare_ruleset.waf[0].rules[0].expression == "(cf.client.bot and not ${local.aws_callback_expr})" &&
      cloudflare_ruleset.waf[0].rules[1].expression == "(${local.geo_expr} and not ${local.aws_callback_expr})" &&
      alltrue([for rule in cloudflare_ruleset.waf[0].rules : rule.action != "skip"])
    )
    error_message = "AWS callbacks must only amend bot/geo predicates; no skip action may bypass present or future rules."
  }
}

run "reject_wildcard_hostname" {
  command = plan
  variables {
    aws_callback_endpoints = { "*" = ["/auth/token"] }
  }
  expect_failures = [var.aws_callback_endpoints]
}

run "reject_wildcard_path" {
  command = plan
  variables {
    aws_callback_endpoints = { home = ["/api/*"] }
  }
  expect_failures = [var.aws_callback_endpoints]
}

run "reject_empty_path_list" {
  command = plan
  variables {
    aws_callback_endpoints = { home = [] }
  }
  expect_failures = [var.aws_callback_endpoints]
}

run "reject_missing_domain" {
  command = plan
  variables {
    domain                 = ""
    aws_callback_endpoints = { home = ["/auth/token"] }
  }
  expect_failures = [var.aws_callback_endpoints]
}

run "admin_paths_blocked_at_the_edge" {
  command = plan

  variables {
    blocked_paths = {
      sso = ["/if/admin"]
    }
  }

  assert {
    condition     = length(cloudflare_ruleset.waf[0].rules) == 3
    error_message = "The blocked admin path rule should be added to the bot and country rules."
  }

  assert {
    condition     = strcontains(local.waf_rules[0].expression, "http.host eq \"sso.example.invalid\" and ((starts_with(lower(http.request.uri.path), \"/if/admin\") or starts_with(lower(url_decode(raw.http.request.uri.path)), \"/if/admin\"))")
    error_message = "Only the exact host and path prefix may be blocked, on both the normalised and the decoded raw path."
  }

  assert {
    condition     = strcontains(local.waf_rules[0].expression, "contains \"//\"") && strcontains(local.waf_rules[0].expression, "contains \"%2f\"") && strcontains(local.waf_rules[0].expression, "contains \"%5c\"")
    error_message = "Doubled slashes and encoded slashes must be blocked on the host."
  }

  assert {
    condition     = local.waf_rules[0].action == "block"
    error_message = "Admin paths must be blocked, never skipped."
  }
}

run "visitor_forwarding_headers_blocked" {
  command = plan

  variables {
    forwarding_header_block_hosts = ["sso"]
  }

  assert {
    condition     = local.waf_rules[0].expression == "(http.host eq \"sso.example.invalid\" and any(http.request.headers.names[*] in {\"x-forwarded-for\" \"x-real-ip\" \"forwarded\"}))"
    error_message = "Only the named host may be matched, on the forwarding header names."
  }

  assert {
    condition     = local.waf_rules[0].action == "block"
    error_message = "Forged forwarding headers must be blocked, never skipped."
  }

  assert {
    condition     = length(cloudflare_ruleset.waf[0].rules) == 3
    error_message = "The forwarding header rule should be added to the bot and country rules."
  }
}

run "token_only_paths_need_authorization_header" {
  command = plan

  variables {
    token_only_paths = {
      sso = ["/api/v3/admin/"]
    }
  }

  assert {
    condition     = strcontains(local.waf_rules[0].expression, "starts_with(lower(http.request.uri.path), \"/api/v3/admin/\")") && strcontains(local.waf_rules[0].expression, "not any(http.request.headers.names[*] eq \"authorization\")")
    error_message = "Token-only prefixes are blocked only when no Authorization header is present."
  }

  assert {
    condition     = length(cloudflare_ruleset.waf[0].rules) == 3
    error_message = "Blocked and token-only paths for one host share a single rule."
  }
}

run "machine_endpoint_content_type" {
  command = plan

  variables {
    machine_endpoints              = { home = ["/auth/token", "/api/alexa/smart_home"] }
    machine_endpoint_content_types = { home = { "/auth/token" = "application/x-www-form-urlencoded" } }
  }

  assert {
    condition     = strcontains(local.waf_rules[0].expression, "(raw.http.request.uri.path eq \"/auth/token\" and not starts_with(lower(http.request.headers[\"content-type\"][0]), \"application/x-www-form-urlencoded\"))")
    error_message = "Only the token path may require the form content type."
  }

  assert {
    condition     = !strcontains(local.waf_rules[0].expression, "smart_home\" and not any")
    error_message = "The smart home path must not get a content type requirement."
  }
}

run "dnssec_and_hsts" {
  command = plan

  variables {
    dnssec_enabled = true
  }

  assert {
    condition     = length(cloudflare_zone_dnssec.this) == 1 && contains(keys(cloudflare_zone_setting.this), "security_header")
    error_message = "DNSSEC and HSTS must be configured."
  }
}

run "public_hosts_are_the_only_exception" {
  command = plan

  variables {
    public_hosts = ["www.example.invalid", "example.invalid"]
  }

  assert {
    condition     = cloudflare_ruleset.waf[0].rules[0].expression == "((cf.client.bot) and not (http.host in {\"example.invalid\" \"www.example.invalid\"}))"
    error_message = "Verified bots must be let through on the public hosts only."
  }

  assert {
    condition = cloudflare_ruleset.waf[0].rules[1].expression == join("", [
      "(((http.host in {\"example.invalid\" \"www.example.invalid\"}) and (ip.geoip.country in {\"AE\" \"BH\" \"BY\" \"CN\" \"EG\" \"IL\" \"IQ\" \"IR\" \"JO\" \"KP\" \"KW\" \"LB\" \"OM\" \"PS\" \"QA\" \"RU\" \"SA\" \"SY\" \"TR\" \"UA\" \"YE\"}))",
      " or (not (http.host in {\"example.invalid\" \"www.example.invalid\"}) and (not ip.geoip.country in {\"PT\" \"GB\"})))",
    ])
    error_message = "Public hosts block only the blocklist; every other host keeps the allowlist."
  }

  assert {
    condition     = length(cloudflare_ruleset.waf[0].rules) == 2
    error_message = "The exception must not use another of the five rules."
  }
}

run "reject_wildcard_public_host" {
  command = plan
  variables {
    public_hosts = ["*.example.invalid"]
  }
  expect_failures = [var.public_hosts]
}
