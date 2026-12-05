# Parity guard. Every OAuth and proxy provider authorizes through one of the two
# provider flows below. Binding the requirements to the flows enforces them for
# every application, including ones added later, without per-app copies.
#
# 1. The account must have a verified sign-in email.
# 2. Administrators must authenticate with a passkey (phishing-resistant).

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

resource "authentik_stage_deny" "admin_passkey_required" {
  name = "Homelab - Administrators Must Use A Passkey"
}

# Passes (so the Deny stage runs) only for administrators reaching this point in
# a password or Plex flow. The passkey flow never contains this stage.
resource "authentik_policy_expression" "admin_requires_passkey" {
  name              = "Homelab - Administrator Requires Passkey"
  execution_logging = false
  expression        = <<-PY
    user = context.get("pending_user")
    if not user or not user.pk:
        return False
    return ak_is_group_member(user, pk="${authentik_group.access["g1"].id}")
  PY
}

resource "authentik_flow_stage_binding" "admin_passkey_required" {
  for_each = {
    login = { flow = authentik_flow.login.uuid, order = 25 }
    plex  = { flow = authentik_flow.plex_auth.uuid, order = 18 }
  }
  target                  = each.value.flow
  stage                   = authentik_stage_deny.admin_passkey_required.id
  order                   = each.value.order
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "admin_passkey_required" {
  for_each       = authentik_flow_stage_binding.admin_passkey_required
  target         = each.value.id
  policy         = authentik_policy_expression.admin_requires_passkey.id
  order          = 0
  enabled        = true
  failure_result = false
}
