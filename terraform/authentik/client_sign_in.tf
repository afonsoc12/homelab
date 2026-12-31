# Sign-in for clients: a code sent to their email, or a passkey if the account already has one.
# No passwords, and no new passkeys are offered.
# Members of the client group get through, never administrators. An emailed code only opens
# applications bound to the client group (client_guard.tf), whatever else the account may use.
# Accounts whose sole group is the client group are refused by the normal flows.
locals {
  client_session = "hours=24"

  # The one definition of a client-only account, shared by both sides of the rule.
  client_only_python = <<-PY
    from authentik.policies.models import PolicyBinding

    def client_only(user):
        if user.is_superuser or PolicyBinding.objects.filter(user=user).exists():
            return False
        return {str(group.pk) for group in user.all_groups()} == {"${authentik_group.access["g4"].id}"}
  PY
}

resource "authentik_flow" "client_choice" {
  name               = "${local.org} - Sign In"
  slug               = "${local.org_slug}-client-login"
  title              = "Client Login"
  designation        = "authentication"
  authentication     = "require_unauthenticated"
  policy_engine_mode = "all"
  denied_action      = "message_continue"
  layout             = "stacked"
}

resource "authentik_stage_identification" "client" {
  name                      = "${local.org} - Email"
  user_fields               = ["email"]
  case_insensitive_matching = true
  pretend_user_exists       = true
  show_matched_user         = false
  show_source_labels        = false
  enable_remember_me        = false
  sources                   = []
}

# True means "refuse". Unknown addresses and non-clients get the same answer,
# so the page does not reveal who has an account.
resource "authentik_policy_expression" "client_refused" {
  name              = "${local.org} - Not A Client"
  execution_logging = false
  expression        = <<-PY
    from authentik.stages.authenticator_email.models import EmailDevice
    ${local.client_only_python}
    user = context.get("pending_user")
    if not user or not user.pk:
        return True
    current = ak_user_by(pk=user.pk)
    if not current or not current.is_active or not current.email:
        return True
    if current.is_superuser or ak_is_group_member(current, pk="${authentik_group.access["g1"].id}"):
        return True
    if not ak_is_group_member(current, pk="${authentik_group.access["g4"].id}"):
        return True
    # Client-only accounts are external users, which Authentik keeps out of its own pages
    # (dashboard and admin): they can sign in to their apps and nothing else.
    if client_only(current) and current.type == "internal":
        current.type = "external"
        current.save(update_fields=["type"])
    # Codes must go to the current address: forget a mailbox the account no longer uses.
    EmailDevice.objects.filter(user=current).exclude(email__iexact=current.email).delete()
    return False
  PY
}

resource "authentik_stage_deny" "client_refused" {
  name         = "${local.org} - Sign In Refused"
  deny_message = "We could not sign you in. Check the email address, or contact ${local.org}."
}

resource "authentik_stage_authenticator_email" "client_code_setup" {
  name                = "${local.org} - Email Code Setup"
  friendly_name       = "Email code"
  use_global_settings = true
  subject             = "Your ${local.org} sign-in code"
  template            = "email/email_otp.html"
  token_expiry        = "minutes=15"
  configure_flow      = null
}

resource "authentik_stage_authenticator_validate" "client_code" {
  name                        = "${local.org} - Email Code"
  device_classes              = ["email"]
  configuration_stages        = [authentik_stage_authenticator_email.client_code_setup.id]
  not_configured_action       = "configure"
  last_auth_threshold         = "seconds=0"
  email_otp_throttling_factor = 1
}

# Receiving the code proves the mailbox; the authorisation flows require this record.
resource "authentik_policy_expression" "client_email_verified" {
  name              = "${local.org} - Record Verified Email"
  execution_logging = false
  expression        = <<-PY
    user = context.get("pending_user")
    current = ak_user_by(pk=user.pk) if user and user.pk else None
    if not current or not current.email:
        return True
    if context["flow_plan"].context.get("prompt_data", {}).get("sign_in_method") == "Use my passkey":
        return False
    request.http_request.session["client_email_session"] = True
    if current.attributes.get("email_verified_address") != current.email:
        current.attributes["email_verified_address"] = current.email
        current.save(update_fields=["attributes"])
    return False
  PY
}

# Accounts that can also use other apps get a session just long enough to finish signing in.
resource "authentik_stage_user_login" "client_short" {
  name             = "${local.org} - Short Client Session"
  session_duration = "minutes=5"
}

resource "authentik_policy_expression" "client_session_long" {
  name              = "${local.org} - Client Only Session"
  execution_logging = false
  expression        = <<-PY
    ${local.client_only_python}
    user = context.get("pending_user")
    current = ak_user_by(pk=user.pk) if user and user.pk else None
    return bool(current) and client_only(current)
  PY
}

resource "authentik_policy_expression" "client_session_short" {
  name              = "${local.org} - Mixed Account Session"
  execution_logging = false
  expression        = <<-PY
    ${local.client_only_python}
    user = context.get("pending_user")
    current = ak_user_by(pk=user.pk) if user and user.pk else None
    return bool(current) and not client_only(current)
  PY
}

resource "authentik_stage_user_login" "client" {
  name             = "${local.org} - Client Session"
  session_duration = local.client_session
}

resource "authentik_stage_authenticator_validate" "client_passkey" {
  name                       = "${local.org} - Passkey"
  device_classes             = ["webauthn"]
  configuration_stages       = []
  not_configured_action      = "deny"
  last_auth_threshold        = "seconds=0"
  webauthn_user_verification = "required"
}

# ----- Passkey holders choose; everyone else goes straight to the code -----

resource "authentik_stage_prompt_field" "client_method" {
  name                     = "${local.org} - Sign In Method"
  field_key                = "sign_in_method"
  label                    = "How do you want to sign in?"
  type                     = "radio-button-group"
  required                 = true
  order                    = 0
  placeholder              = "return ['Use my passkey', 'Email me a code']"
  placeholder_expression   = true
  initial_value            = "Use my passkey"
  initial_value_expression = false
}

resource "authentik_stage_prompt" "client_method" {
  name   = "${local.org} - Sign In Method"
  fields = [authentik_stage_prompt_field.client_method.id]
}

resource "authentik_policy_expression" "client_has_passkey" {
  name              = "${local.org} - Has Passkey"
  execution_logging = false
  expression        = <<-PY
    from authentik.stages.authenticator_webauthn.models import WebAuthnDevice

    user = context.get("pending_user")
    return bool(user and user.pk) and WebAuthnDevice.objects.filter(user_id=user.pk, confirmed=True).exists()
  PY
}

# The passkey and code stages are exact complements, so one of them always runs.
resource "authentik_policy_expression" "client_uses_passkey" {
  name              = "${local.org} - Uses Passkey"
  execution_logging = false
  expression        = <<-PY
    data = context["flow_plan"].context.get("prompt_data", {})
    return data.get("sign_in_method") == "Use my passkey"
  PY
}

resource "authentik_policy_expression" "client_uses_code" {
  name              = "${local.org} - Uses Email Code"
  execution_logging = false
  expression        = <<-PY
    data = context["flow_plan"].context.get("prompt_data", {})
    return data.get("sign_in_method") != "Use my passkey"
  PY
}

# ----- Client accounts stay out of the other sign-in flows -----

resource "authentik_policy_expression" "client_account" {
  name              = "${local.org} - Client Only Account"
  execution_logging = false
  expression        = <<-PY
    ${local.client_only_python}
    user = context.get("pending_user")
    current = ak_user_by(pk=user.pk) if user and user.pk else None
    return bool(current) and client_only(current)
  PY
}

resource "authentik_stage_deny" "client_account" {
  name         = "${local.org} - Use The Client Page"
  deny_message = "This account signs in with a passkey or an emailed code on the client sign-in page."
}

# Each sits after the person has proved something (password, passkey or the recovery
# email), so it reveals nothing about which accounts exist.
resource "authentik_flow_stage_binding" "client_account" {
  for_each = {
    login    = { flow = authentik_flow.login.uuid, order = 18 }
    passkey  = { flow = authentik_flow.passkey_login.uuid, order = 13 }
    recovery = { flow = authentik_flow.recovery.uuid, order = 16 }
  }
  target                  = each.value.flow
  stage                   = authentik_stage_deny.client_account.id
  order                   = each.value.order
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "client_account" {
  for_each       = authentik_flow_stage_binding.client_account
  target         = each.value.id
  policy         = authentik_policy_expression.client_account.id
  order          = 0
  enabled        = true
  failure_result = true # An error must refuse, never skip the gate.
  timeout        = 0
}

# ----- Stage order -----

locals {
  client_bindings = {
    identify       = { order = 10, stage = authentik_stage_identification.client.id, policy = null }
    refuse         = { order = 20, stage = authentik_stage_deny.client_refused.id, policy = "refused" }
    method         = { order = 25, stage = authentik_stage_prompt.client_method.id, policy = "has_passkey" }
    passkey        = { order = 30, stage = authentik_stage_authenticator_validate.client_passkey.id, policy = "uses_passkey" }
    code           = { order = 31, stage = authentik_stage_authenticator_validate.client_code.id, policy = "uses_code" }
    email_verified = { order = 35, stage = authentik_stage_deny.client_refused.id, policy = "email_verified" }
    long_session   = { order = 40, stage = authentik_stage_user_login.client.id, policy = "session_long" }
    short_session  = { order = 41, stage = authentik_stage_user_login.client_short.id, policy = "session_short" }
  }
  # Stage ids are unknown before the first apply, so bindings name their policy by key.
  client_policies = {
    refused        = authentik_policy_expression.client_refused.id
    has_passkey    = authentik_policy_expression.client_has_passkey.id
    uses_passkey   = authentik_policy_expression.client_uses_passkey.id
    uses_code      = authentik_policy_expression.client_uses_code.id
    email_verified = authentik_policy_expression.client_email_verified.id
    session_long   = authentik_policy_expression.client_session_long.id
    session_short  = authentik_policy_expression.client_session_short.id
  }
}

# The gates come first so no session can be issued while Terraform is still creating them.
resource "authentik_flow_stage_binding" "step" {
  for_each                = { for k, v in local.client_bindings : k => v if !endswith(k, "_session") }
  target                  = authentik_flow.client_choice.uuid
  stage                   = each.value.stage
  order                   = each.value.order
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "step" {
  for_each       = { for k, v in local.client_bindings : k => v if v.policy != null && !endswith(k, "_session") }
  target         = authentik_flow_stage_binding.step[each.key].id
  policy         = local.client_policies[each.value.policy]
  order          = 0
  enabled        = true
  failure_result = each.key != "method" # errors refuse or demand proof; they never skip it
  timeout        = 0
}

resource "authentik_flow_stage_binding" "finish" {
  for_each                = { for k, v in local.client_bindings : k => v if endswith(k, "_session") }
  depends_on              = [authentik_policy_binding.step, authentik_flow_stage_binding.client_guard]
  target                  = authentik_flow.client_choice.uuid
  stage                   = each.value.stage
  order                   = each.value.order
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "finish" {
  for_each       = { for k, v in local.client_bindings : k => v if v.policy != null && endswith(k, "_session") }
  target         = authentik_flow_stage_binding.finish[each.key].id
  policy         = local.client_policies[each.value.policy]
  order          = 0
  enabled        = true
  failure_result = false # an error issues no session
  timeout        = 0
}
