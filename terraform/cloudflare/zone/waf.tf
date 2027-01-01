locals {
  geo_expr = "(not ip.geoip.country in {${join(" ", [for c in var.geo_allowlist : format("\"%s\"", c)])}})"

  aws_callback_paths_expr = join(" or ", [
    for host, paths in var.aws_callback_endpoints :
    "(http.host eq ${jsonencode("${host}.${var.domain}")} and http.request.uri.path in {${join(" ", [for path in sort(tolist(paths)) : jsonencode(path)])}})"
  ])

  # These are exceptions to the bot/country predicates, never a skip action.
  # AWS ownership remains only a network filter; endpoints must authenticate.
  aws_callback_expr = length(var.aws_callback_endpoints) > 0 ? "(ip.src.asnum eq 16509 and ssl and http.request.method eq \"POST\" and (${local.aws_callback_paths_expr}))" : "false"

  # Public websites: open to every country not in geo_blocklist, and to verified bots. Exact hostnames only, so
  # every other name in the zone keeps the allowlist. Both rules are amended in place (no skip action, and no extra
  # rule: the Free plan allows five).
  public_expr = "(http.host in {${join(" ", [for host in sort(tolist(var.public_hosts)) : jsonencode(host)])}})"

  bot_base = length(var.aws_callback_endpoints) > 0 ? "(cf.client.bot and not ${local.aws_callback_expr})" : "(cf.client.bot)"
  bot_expr = length(var.public_hosts) > 0 ? "(${local.bot_base} and not ${local.public_expr})" : local.bot_base

  geo_base      = length(var.aws_callback_endpoints) > 0 ? "(${local.geo_expr} and not ${local.aws_callback_expr})" : local.geo_expr
  geo_deny_expr = "(ip.geoip.country in {${join(" ", [for c in var.geo_blocklist : format("\"%s\"", c)])}})"
  geo_rule_expr = length(var.public_hosts) > 0 ? "((${local.public_expr} and ${local.geo_deny_expr}) or (not ${local.public_expr} and ${local.geo_base}))" : local.geo_base

  waf_rules = concat(
    # Forwarding headers are not expected from visitors on these hosts.
    [for host in sort(tolist(var.forwarding_header_block_hosts)) : {
      action      = "block"
      description = "Block visitor-supplied forwarding headers on ${host}"
      expression  = "(http.host eq ${jsonencode("${host}.${var.domain}")} and any(http.request.headers.names[*] in {\"x-forwarded-for\" \"x-real-ip\" \"forwarded\"}))"
      enabled     = true
    }],
    # One rule per host (the Free plan allows five custom rules): admin prefixes
    # are blocked outright, token-only prefixes are blocked unless the request
    # carries an Authorization header (machine clients such as the outposts and
    # Terraform), and encoded or doubled slashes are never legitimate here.
    [for host in sort(tolist(setunion(keys(var.blocked_paths), keys(var.token_only_paths)))) : {
      action      = "block"
      description = "Block ${host} admin paths from the internet"
      expression = "(http.host eq ${jsonencode("${host}.${var.domain}")} and (${join(" or ", concat(
        [for path in sort(tolist(lookup(var.blocked_paths, host, []))) : "(starts_with(lower(http.request.uri.path), ${jsonencode(path)}) or starts_with(lower(url_decode(raw.http.request.uri.path)), ${jsonencode(path)}))"],
        [for path in sort(tolist(lookup(var.token_only_paths, host, []))) : "((starts_with(lower(http.request.uri.path), ${jsonencode(path)}) or starts_with(lower(url_decode(raw.http.request.uri.path)), ${jsonencode(path)})) and not any(http.request.headers.names[*] eq \"authorization\"))"],
        ["lower(raw.http.request.uri.path) contains \"//\"", "lower(raw.http.request.uri.path) contains \"%2f\"", "lower(raw.http.request.uri.path) contains \"%5c\""],
      ))}))"
      enabled = true
    }],
    [for host, paths in var.machine_endpoints : {
      action      = "block"
      description = "Restrict machine endpoint methods and raw paths"
      expression  = "(http.host eq ${jsonencode("${host}.${var.domain}")} and (${join(" or ", [for path in sort(tolist(paths)) : "starts_with(http.request.uri.path, ${jsonencode(path)})"])}) and (not ssl or http.request.method ne \"POST\" or not raw.http.request.uri.path in {${join(" ", [for path in sort(tolist(paths)) : jsonencode(path)])}}${join("", [for path in sort(keys(lookup(var.machine_endpoint_content_types, host, {}))) : " or (raw.http.request.uri.path eq ${jsonencode(path)} and not starts_with(lower(http.request.headers[\"content-type\"][0]), ${jsonencode(var.machine_endpoint_content_types[host][path])}))"])}))"
      enabled     = true
    }],
    var.block_bots ? [{
      action      = "block"
      description = "Block bots"
      expression  = local.bot_expr
      enabled     = true
    }] : [],

    var.geo_block_enabled ? [{
      action      = "block"
      description = "Block all except ${join(", ", var.geo_allowlist)}${length(var.public_hosts) > 0 ? "; public sites block only ${join(", ", var.geo_blocklist)}" : ""}"
      expression  = local.geo_rule_expr
      enabled     = true
    }] : [],
  )
}

resource "cloudflare_ruleset" "waf" {
  count = length(local.waf_rules) > 0 ? 1 : 0

  zone_id     = var.zone_id
  name        = "Custom WAF rules"
  description = "Managed by Terraform"
  kind        = "zone"
  phase       = "http_request_firewall_custom"

  rules = [
    for r in local.waf_rules : {
      action            = r.action
      description       = r.description
      expression        = r.expression
      enabled           = r.enabled
      logging           = try(r.logging, null)
      action_parameters = can(r.action_parameters) ? r.action_parameters : null
    }
  ]
}

resource "cloudflare_ruleset" "oauth_rate_limit" {
  count   = length(var.machine_endpoints) > 0 ? 1 : 0
  zone_id = var.zone_id
  name    = "OAuth token rate limit"
  kind    = "zone"
  phase   = "http_ratelimit"
  rules = [{
    description = "Limit Home Assistant token and SSO login/token requests"
    expression  = "((http.host eq ${jsonencode("home.${var.domain}")} and http.request.uri.path eq \"/auth/token\") or (http.host eq ${jsonencode("sso.${var.domain}")} and (starts_with(http.request.uri.path, \"/api/v3/flows/executor/\") or http.request.uri.path eq \"/application/o/token/\")))"
    action      = "block"
    # Free plan limits: one rule, 10 s period, 10 s mitigation, IP + colo only.
    # Raise mitigation_timeout and drop cf.colo.id on a paid plan.
    ratelimit = {
      characteristics     = ["cf.colo.id", "ip.src"]
      period              = 10
      requests_per_period = 20
      mitigation_timeout  = 10
    }
  }]
}
