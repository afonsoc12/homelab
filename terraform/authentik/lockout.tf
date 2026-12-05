# Hard account lockout for every credential that can be guessed (password,
# authenticator codes, recovery codes). Passkeys cannot be guessed and are
# deliberately NOT locked: an attacker who only knows a username must never be
# able to lock the real owner out of their own account.
#
# Failures are read from Authentik's own login-failed events for the account in
# the last 24 hours. 5 failures lock the password/code path; 2 recovery-code
# failures lock it too. Because each wrong code restarts the sign-in, the check
# below runs again before the next code can be tried.
#
# Administrator unlock: set the user attribute homelab_lock_reset_at to the
# current UTC time (ISO 8601). Only failures after that moment are counted.
resource "authentik_stage_deny" "account_locked" {
  name         = "Homelab - Account Locked"
  deny_message = "Sign-in is unavailable for this account. Contact the administrator."
}

resource "authentik_policy_expression" "account_lockout" {
  name              = "Homelab - Account Lockout"
  execution_logging = true
  expression        = <<-PY
    from datetime import timedelta

    from django.db.models import Q
    from django.utils.dateparse import parse_datetime
    from django.utils.timezone import now

    from authentik.events.models import Event, EventAction

    user = context.get("pending_user")
    if not user or not user.pk:
        user = request.user
    if not user or not user.pk:
        return False
    current = ak_user_by(pk=user.pk)
    if not current:
        return False

    since = now() - timedelta(hours=24)
    reset = parse_datetime(current.attributes.get("homelab_lock_reset_at", "") or "")
    if reset and reset.tzinfo is not None and reset > since:
        since = reset

    who = Q(context__username=current.username)
    if current.email:
        who |= Q(context__username=current.email)
    failures = Event.objects.filter(who, action=EventAction.LOGIN_FAILED, created__gte=since)
    recovery = failures.filter(
        Q(context__device_class="static") | Q(context__auth_method_args__device_class="static")
    ).count()
    # True runs the Deny stage: the account is locked.
    return failures.count() >= 5 or recovery >= 2
  PY
}

resource "authentik_flow_stage_binding" "account_lockout" {
  for_each = {
    login    = { flow = authentik_flow.login.uuid, order = 22 }
    recovery = { flow = authentik_flow.recovery.uuid, order = 14 }
    password = { flow = authentik_flow.password_change.uuid, order = -11 }
    settings = { flow = authentik_flow.account_settings.uuid, order = 9 }
    codes    = { flow = authentik_flow.mfa_static_setup.uuid, order = -11 }
    totp     = { flow = authentik_flow.mfa_totp_setup.uuid, order = -11 }
    webauthn = { flow = authentik_flow.mfa_webauthn_setup.uuid, order = -11 }
    duo      = { flow = authentik_flow.mfa_duo_setup.uuid, order = -11 }
  }
  target                  = each.value.flow
  stage                   = authentik_stage_deny.account_locked.id
  order                   = each.value.order
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "account_lockout" {
  for_each       = authentik_flow_stage_binding.account_lockout
  target         = each.value.id
  policy         = authentik_policy_expression.account_lockout.id
  order          = 0
  enabled        = true
  failure_result = true # An evaluation error must lock, never skip the check.
}
