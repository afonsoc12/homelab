# Service token of the external reachability probe (kubernetes/charts/blackbox-probe), used by nothing else. It passes
# Access so the probe reaches the app itself; the app's own sign-in still applies.
resource "cloudflare_zero_trust_access_service_token" "probe" {
  account_id = var.account_id
  name       = "External reachability probe"
  duration   = "8760h"
}

resource "cloudflare_zero_trust_access_policy" "probe" {
  account_id = var.account_id
  name       = "External reachability probe"
  decision   = "non_identity"
  include = [{ service_token = {
    token_id = cloudflare_zero_trust_access_service_token.probe.id
  } }]
}

output "probe_access_client_id" {
  value     = cloudflare_zero_trust_access_service_token.probe.client_id
  sensitive = true
}

output "probe_access_client_secret" {
  value     = cloudflare_zero_trust_access_service_token.probe.client_secret
  sensitive = true
}
