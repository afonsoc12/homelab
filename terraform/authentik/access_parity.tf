# Parity guard. Every OAuth and proxy provider authorizes through one of the two
# provider flows below. Binding the requirements to the flows enforces them for
# every application, including ones added later, without per-app copies.
#
# The account must have a verified sign-in email.
# Administrators sign in like everyone else: password plus a mandatory second
# factor (TOTP). A passkey is optional and never required.

resource "authentik_policy_binding" "provider_flow_verified_email" {
  for_each = {
    authorization = authentik_flow.provider_authorization.uuid
    consent       = authentik_flow.provider_consent.uuid
  }
  target         = each.value
  policy         = authentik_policy_expression.native_oidc_verified_email.id
  order          = 0
  enabled        = true
  failure_result = false
}
