variable "zone_id" {
  description = "Cloudflare zone ID"
  type        = string
  sensitive   = true
}

# ── SSL / TLS ─────────────────────────────────────────────────────────────────

variable "ssl_mode" {
  description = "SSL mode: off, flexible, full, strict"
  type        = string
  default     = "strict"
}

variable "min_tls_version" {
  description = "Minimum TLS version: 1.0, 1.1, 1.2, 1.3"
  type        = string
  default     = "1.2"
}

variable "always_use_https" {
  description = "Redirect all HTTP requests to HTTPS"
  type        = bool
  default     = true
}

# ── WAF ───────────────────────────────────────────────────────────────────────

variable "block_bots" {
  description = "Block requests identified as bots by Cloudflare"
  type        = bool
  default     = true
}

variable "aws_callback_endpoints" {
  description = "Exact subdomain/path pairs whose POST endpoints accept AWS callbacks without custom geo/bot filtering"
  type        = map(set(string))
  default     = {}

  validation {
    condition = alltrue([
      for host, paths in var.aws_callback_endpoints :
      can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", host)) &&
      length(paths) > 0 &&
      alltrue([for path in paths : can(regex("^/[A-Za-z0-9/_-]*$", path))])
    ])
    error_message = "AWS callbacks require individual subdomain labels and nonempty exact paths, without wildcards, queries or encoded characters."
  }

  validation {
    condition     = length(var.aws_callback_endpoints) == 0 || length(trimspace(var.domain)) > 0
    error_message = "A base domain is required when AWS callbacks are configured."
  }
}

variable "geo_block_enabled" {
  description = "Block all countries not in geo_allowlist"
  type        = bool
  default     = false
}

variable "geo_allowlist" {
  description = "Country codes allowed when geo_block_enabled = true"
  type        = list(string)
  default     = ["PT", "GB"]
}

variable "public_hosts" {
  description = "Exact hostnames of static public websites (GitHub Pages only): open worldwide except geo_blocklist, and to verified bots"
  type        = set(string)
  default     = []

  validation {
    condition     = alltrue([for host in var.public_hosts : can(regex("^[a-z0-9.-]+$", host))])
    error_message = "Public hosts must be exact hostnames, without wildcards."
  }
}

variable "geo_blocklist" {
  description = "Country codes blocked on public_hosts"
  type        = list(string)
  default     = ["AE", "BH", "BY", "CN", "EG", "IL", "IQ", "IR", "JO", "KP", "KW", "LB", "OM", "PS", "QA", "RU", "SA", "SY", "TR", "UA", "YE"]
}

variable "domain" {
  description = "Base domain — required when AWS callback exceptions are configured"
  type        = string
  default     = ""
}

variable "blocked_paths" {
  description = "Hostname label => path prefixes that are blocked at the edge (reachable only from the LAN/VPN)"
  type        = map(set(string))
  default     = {}
}

variable "machine_endpoints" {
  description = "Exact POST-only machine paths; other paths keep their existing routing"
  type        = map(set(string))
  default     = {}
}

variable "forwarding_header_block_hosts" {
  description = "Hostname labels whose requests are blocked when the visitor sends X-Forwarded-For, X-Real-IP or Forwarded"
  type        = set(string)
  default     = []
}

variable "token_only_paths" {
  description = "Hostname label => path prefixes blocked at the edge unless the request carries an Authorization header (machine clients). Browsers sign in with cookies and never need them"
  type        = map(set(string))
  default     = {}
}

variable "machine_endpoint_content_types" {
  description = "Hostname label => exact machine path => required Content-Type prefix; other content types are blocked"
  type        = map(map(string))
  default     = {}
}

variable "dnssec_enabled" {
  description = "Sign the zone with DNSSEC (the DS record must also be published at the registrar)"
  type        = bool
  default     = false
}

variable "hsts_max_age" {
  description = "Strict-Transport-Security max-age in seconds served by Cloudflare (0 disables HSTS)"
  type        = number
  default     = 15552000
}
