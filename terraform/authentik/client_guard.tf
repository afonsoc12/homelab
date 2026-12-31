# An emailed code is weaker than the other sign-in methods, so a session made with one may only
# authorise applications bound to the client group. Every provider authorises through these two
# flows (see access_parity.tf), so the rule also covers applications added later.
resource "authentik_policy_expression" "client_guard" {
  name              = "${local.org} - Email Session Guard"
  execution_logging = false
  expression        = <<-PY
    from authentik.policies.models import PolicyBinding

    http = request.http_request
    if not http or not http.session.get("client_email_session"):
        return False
    plan = context.get("flow_plan")
    app = context.get("application") or (plan.context.get("application") if plan else None)
    return not (app and PolicyBinding.objects.filter(
        target=app, group__pk="${authentik_group.access["g4"].id}", enabled=True).exists())
  PY
}

resource "authentik_stage_deny" "client_guard" {
  name         = "${local.org} - Sign In Again"
  deny_message = "This app needs your normal sign-in. Sign out first, then sign in again."
}

resource "authentik_flow_stage_binding" "client_guard" {
  for_each = {
    authorization = authentik_flow.provider_authorization.uuid
    consent       = authentik_flow.provider_consent.uuid
  }
  target                  = each.value
  stage                   = authentik_stage_deny.client_guard.id
  order                   = -10
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "client_guard" {
  for_each       = authentik_flow_stage_binding.client_guard
  target         = each.value.id
  policy         = authentik_policy_expression.client_guard.id
  order          = 0
  enabled        = true
  failure_result = true # an error refuses
  timeout        = 0
}
