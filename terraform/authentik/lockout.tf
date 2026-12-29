# Lockout for every credential that can be guessed (password, authenticator
# codes, recovery codes). Passkeys cannot be guessed and are deliberately NOT
# locked: an attacker who only knows a username must never be able to lock the
# real owner out of their own account.
#
# Failures come from Authentik's own login-failed events for the account,
# counted since the last successful sign-in (or the admin reset below):
#   - Every 3rd wrong password/code starts a wait counted from that failure:
#     1 minute, then 5, 15 and 60 minutes (60 for every later round). So three
#     attempts, the first included, before the first wait.
#   - 2 wrong recovery codes: wait 1 hour after the last
#   - 15 failures in 24 hours: HARD lock. The account records homelab_locked_at
#     and stays locked, however much time passes, until an administrator unlocks it.
# A wrong code restarts the sign-in, so this check runs before every new try.
#
# Administrator unlock: set the user attribute homelab_lock_reset_at to the
# current UTC time (ISO 8601) in the Authentik admin UI. Failures before that
# moment no longer count and the hard lock is lifted.
resource "authentik_stage_deny" "account_locked" {
  name         = "Homelab - Account Locked"
  deny_message = "Too many attempts. Try again later, or contact the administrator."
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

    current_time = now()
    since = current_time - timedelta(hours=24)
    reset = parse_datetime(current.attributes.get("homelab_lock_reset_at", "") or "")
    if reset and reset.tzinfo is not None and reset > since:
        since = reset

    last_ok = Event.objects.filter(user__pk=current.pk, action=EventAction.LOGIN).order_by("-created").first()
    if last_ok and last_ok.created > since:
        since = last_ok.created

    who = Q(context__username=current.username)
    if current.email:
        who |= Q(context__username=current.email)
    failures = Event.objects.filter(who, action=EventAction.LOGIN_FAILED, created__gte=since)
    # Split in Python: excluding on JSON keys in SQL silently drops rows where the
    # key is missing (NULL logic), which would make the wait rule never fire.
    events = list(failures.order_by("-created").values("created", "context"))

    def is_recovery(ctx):
        ctx = ctx or {}
        return ctx.get("device_class") == "static" or (ctx.get("auth_method_args") or {}).get("device_class") == "static"

    recovery = [e for e in events if is_recovery(e["context"])]
    others = [e for e in events if not is_recovery(e["context"])]

    # True runs the Deny stage: the account is locked or must wait.
    # Hard lock: persists until an administrator resets it.
    locked_at = parse_datetime(current.attributes.get("homelab_locked_at", "") or "")
    reset_at = parse_datetime(current.attributes.get("homelab_lock_reset_at", "") or "")
    if locked_at and not (reset_at and reset_at > locked_at):
        return True
    if len(events) >= 15:
        current.attributes["homelab_locked_at"] = current_time.isoformat()
        current.save(update_fields=["attributes"])
        return True
    if len(recovery) >= 2 and current_time - recovery[0]["created"] < timedelta(hours=1):
        return True
    # Escalating wait: every 3rd failure starts a longer wait, counted from the
    # last failure. 3 attempts (the first included), then 1 min, 5 min, 15 min, 1 h
    # (and 1 h for every further round).
    count = len(others)
    if count and count % 3 == 0:
        waits = [1, 5, 15, 60]
        minutes = waits[min(count // 3, len(waits)) - 1]
        if current_time - others[0]["created"] < timedelta(minutes=minutes):
            return True
    return False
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
