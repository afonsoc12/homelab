# Sign-in for AC Systems clients: a passkey, or a code sent to their email. No passwords.
# It is only for accounts whose sole group is the client group and that have no app granted to
# them directly. Anyone with any other access is refused, so an emailed code can never stand in
# for their stronger sign-in. The other way round, those client accounts are refused by the
# normal password, passkey and recovery flows.
#
# To add a client: create the user with their email address in the Authentik UI and add it
# to the client group. Flow slugs start with "acsystems-", which the theme uses for branding.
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
  name               = "AC Systems - Sign In"
  slug               = "acsystems-client-login"
  title              = "Login"
  designation        = "authentication"
  authentication     = "require_unauthenticated"
  policy_engine_mode = "all"
  denied_action      = "message_continue"
  layout             = "stacked"
}

resource "authentik_flow" "client_sign_in" {
  name               = "AC Systems - Email Sign In"
  slug               = "acsystems-email"
  title              = "Login"
  designation        = "authentication"
  authentication     = "require_unauthenticated"
  policy_engine_mode = "all"
  denied_action      = "message_continue"
  layout             = "stacked"
}

resource "authentik_flow" "client_passkey" {
  name               = "AC Systems - Passkey Sign In"
  slug               = "acsystems-passkey"
  title              = "Login"
  designation        = "authentication"
  authentication     = "require_unauthenticated"
  policy_engine_mode = "all"
  denied_action      = "message_continue"
  layout             = "stacked"
}

resource "authentik_stage_identification" "client" {
  name                      = "AC Systems - Email"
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
  name              = "AC Systems - Not A Client"
  execution_logging = false
  expression        = <<-PY
    from authentik.stages.authenticator_email.models import EmailDevice
    ${local.client_only_python}
    user = context.get("pending_user")
    if not user or not user.pk:
        return True
    current = ak_user_by(pk=user.pk)
    if not current or not current.is_active or not current.email or not client_only(current):
        return True
    # Codes must go to the current address: forget a mailbox the account no longer uses.
    EmailDevice.objects.filter(user=current).exclude(email__iexact=current.email).delete()
    return False
  PY
}

resource "authentik_stage_deny" "client_refused" {
  name         = "AC Systems - Sign In Refused"
  deny_message = "We could not sign you in. Check the email address, or contact AC Systems."
}

resource "authentik_stage_authenticator_email" "client_code_setup" {
  name                = "AC Systems - Email Code Setup"
  friendly_name       = "Email code"
  use_global_settings = true
  subject             = "Your AC Systems sign-in code"
  template            = "email/email_otp.html"
  token_expiry        = "minutes=15"
  configure_flow      = null
}

resource "authentik_stage_authenticator_validate" "client_code" {
  name                        = "AC Systems - Email Code"
  device_classes              = ["email"]
  configuration_stages        = [authentik_stage_authenticator_email.client_code_setup.id]
  not_configured_action       = "configure"
  last_auth_threshold         = "seconds=0"
  email_otp_throttling_factor = 1
}

# Receiving the code proves the mailbox; the authorisation flows require this record.
resource "authentik_policy_expression" "client_email_verified" {
  name              = "AC Systems - Record Verified Email"
  execution_logging = false
  expression        = <<-PY
    user = context.get("pending_user")
    current = ak_user_by(pk=user.pk) if user and user.pk else None
    if not current or not current.email:
        return True
    if current.attributes.get("email_verified_address") != current.email:
        current.attributes["email_verified_address"] = current.email
        current.save(update_fields=["attributes"])
    return False
  PY
}

resource "authentik_stage_user_login" "client" {
  name             = "AC Systems - Client Session"
  session_duration = local.client_session
}

# ----- Onboarding: an optional passkey, offered after signing in with a code -----

resource "authentik_flow" "client_onboarding" {
  name               = "AC Systems - Onboarding"
  slug               = "acsystems-onboarding"
  title              = "Onboarding"
  designation        = "stage_configuration"
  authentication     = "require_authenticated"
  policy_engine_mode = "all"
  denied_action      = "message_continue"
  layout             = "stacked"
}

resource "authentik_stage_redirect" "client_onboarding" {
  name         = "AC Systems - To Onboarding"
  mode         = "flow"
  target_flow  = authentik_flow.client_onboarding.uuid
  keep_context = true
}

resource "authentik_policy_expression" "client_has_no_passkey" {
  name              = "AC Systems - No Passkey Yet"
  execution_logging = false
  expression        = <<-PY
    from authentik.stages.authenticator_webauthn.models import WebAuthnDevice

    user = context.get("pending_user")
    return bool(user and user.pk) and not WebAuthnDevice.objects.filter(user_id=user.pk, confirmed=True).exists()
  PY
}

resource "authentik_stage_prompt_field" "client_passkey_offer" {
  name                     = "AC Systems - Passkey Offer"
  field_key                = "passkey_choice"
  label                    = "Add a passkey to sign in faster next time?"
  type                     = "radio-button-group"
  required                 = true
  order                    = 0
  placeholder              = "return ['Set up a passkey', 'Not now']"
  placeholder_expression   = true
  initial_value            = "Set up a passkey"
  initial_value_expression = false
}

resource "authentik_stage_prompt" "client_passkey_offer" {
  name   = "AC Systems - Passkey Offer"
  fields = [authentik_stage_prompt_field.client_passkey_offer.id]
}

resource "authentik_policy_expression" "client_wants_passkey" {
  name              = "AC Systems - Wants Passkey"
  execution_logging = false
  expression        = <<-PY
    data = context["flow_plan"].context.get("prompt_data", {})
    return data.get("passkey_choice") == "Set up a passkey"
  PY
}

resource "authentik_stage_authenticator_webauthn" "client_passkey" {
  name                     = "AC Systems - Passkey Setup"
  friendly_name            = "Passkey"
  user_verification        = "required"
  resident_key_requirement = "required"
}

resource "authentik_stage_authenticator_validate" "client_passkey" {
  name                       = "AC Systems - Passkey"
  device_classes             = ["webauthn"]
  configuration_stages       = []
  not_configured_action      = "deny"
  last_auth_threshold        = "seconds=0"
  webauthn_user_verification = "required"
}

# ----- Client accounts stay out of the other sign-in flows -----

resource "authentik_policy_expression" "client_account" {
  name              = "AC Systems - Client Only Account"
  execution_logging = false
  expression        = <<-PY
    ${local.client_only_python}
    user = context.get("pending_user")
    current = ak_user_by(pk=user.pk) if user and user.pk else None
    return bool(current) and client_only(current)
  PY
}

resource "authentik_stage_deny" "client_account" {
  name         = "AC Systems - Use The Client Page"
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
    email_identify = { flow = "code", order = 10, stage = authentik_stage_identification.client.id, policy = null }
    email_refuse   = { flow = "code", order = 20, stage = authentik_stage_deny.client_refused.id, policy = "refused" }
    email_code     = { flow = "code", order = 30, stage = authentik_stage_authenticator_validate.client_code.id, policy = null }
    email_verified = { flow = "code", order = 35, stage = authentik_stage_deny.client_refused.id, policy = "email_verified" }
    email_session  = { flow = "code", order = 40, stage = authentik_stage_user_login.client.id, policy = null }
    email_onboard  = { flow = "code", order = 50, stage = authentik_stage_redirect.client_onboarding.id, policy = "has_no_passkey" }
    setup_offer    = { flow = "onboarding", order = 10, stage = authentik_stage_prompt.client_passkey_offer.id, policy = null }
    setup_passkey  = { flow = "onboarding", order = 20, stage = authentik_stage_authenticator_webauthn.client_passkey.id, policy = "wants_passkey" }
    key_validate   = { flow = "key", order = 10, stage = authentik_stage_authenticator_validate.client_passkey.id, policy = null }
    key_refuse     = { flow = "key", order = 20, stage = authentik_stage_deny.client_refused.id, policy = "refused" }
    key_session    = { flow = "key", order = 40, stage = authentik_stage_user_login.client.id, policy = null }
  }
  # Stage ids are unknown before the first apply, so bindings name their policy by key.
  client_policies = {
    refused        = authentik_policy_expression.client_refused.id
    email_verified = authentik_policy_expression.client_email_verified.id
    has_no_passkey = authentik_policy_expression.client_has_no_passkey.id
    wants_passkey  = authentik_policy_expression.client_wants_passkey.id
  }
  client_flows = {
    code       = authentik_flow.client_sign_in.uuid
    key        = authentik_flow.client_passkey.uuid
    onboarding = authentik_flow.client_onboarding.uuid
  }
}

# The gates come first so no session can be issued while Terraform is still creating them.
resource "authentik_flow_stage_binding" "client" {
  for_each                = { for k, v in local.client_bindings : k => v if !endswith(k, "_session") }
  target                  = local.client_flows[each.value.flow]
  stage                   = each.value.stage
  order                   = each.value.order
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "client" {
  for_each       = { for k, v in local.client_bindings : k => v if v.policy != null }
  target         = authentik_flow_stage_binding.client[each.key].id
  policy         = local.client_policies[each.value.policy]
  order          = 0
  enabled        = true
  failure_result = !contains(["email_onboard", "setup_passkey"], each.key) # errors refuse; they never skip a gate
  timeout        = 0
}

resource "authentik_flow_stage_binding" "client_session" {
  for_each                = { for k, v in local.client_bindings : k => v if endswith(k, "_session") }
  depends_on              = [authentik_policy_binding.client]
  target                  = local.client_flows[each.value.flow]
  stage                   = each.value.stage
  order                   = each.value.order
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  policy_engine_mode      = "all"
  invalid_response_action = "retry"
}

# ----- Entry page -----

locals {
  client_choice_markup = <<-HTML
    <style>
    ${local.login_choice_style}
    </style>
    <div id="hl-login-options">
      <a class="hl-method hl-primary" href="__PASSKEY_URL__">
        <span class="hl-icon" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="8" cy="15" r="4"/><path d="M10.8 12.2 20 3m-3 3 3 3m-6-0 2 2"/></svg></span>
        <span class="hl-text"><span class="hl-name">Sign in with a passkey</span><span class="hl-hint">Uses your device or security key.</span></span>
      </a>
      <div class="hl-divider" aria-hidden="true">or</div>
      <a class="hl-method" href="__EMAIL_URL__">
        <span class="hl-icon" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3.5 7 8.5 6 8.5-6"/></svg></span>
        <span class="hl-text"><span class="hl-name">Email me a code</span><span class="hl-hint">Also for your first visit.</span></span>
      </a>
    </div>
  HTML
}

resource "authentik_stage_prompt_field" "client_choice" {
  name                     = "AC Systems - Login Methods"
  field_key                = "login_methods"
  label                    = "Sign-in methods"
  type                     = "static"
  order                    = 0
  required                 = false
  placeholder              = ""
  placeholder_expression   = false
  initial_value_expression = true
  initial_value            = <<-PY
    from html import escape
    from urllib.parse import urlencode

    query = urlencode(dict(http_request.session.get("authentik/flows/get", {}).items()))
    markup = ${jsonencode(local.client_choice_markup)}
    email_url = "/if/flow/${authentik_flow.client_sign_in.slug}/?" + query
    passkey_url = "/if/flow/${authentik_flow.client_passkey.slug}/?" + query
    return markup.replace("__EMAIL_URL__", escape(email_url, quote=True)).replace("__PASSKEY_URL__", escape(passkey_url, quote=True))
  PY
}

resource "authentik_stage_prompt" "client_choice" {
  name   = "AC Systems - Login Choice"
  fields = [authentik_stage_prompt_field.client_choice.id]
}

# Submitting the chooser without authenticating must not complete the flow.
resource "authentik_flow_stage_binding" "client_choice_deny" {
  target                  = authentik_flow.client_choice.uuid
  stage                   = authentik_stage_deny.client_refused.id
  order                   = 100
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  invalid_response_action = "retry"
}

resource "authentik_flow_stage_binding" "client_choice" {
  depends_on              = [authentik_flow_stage_binding.client_choice_deny, authentik_flow_stage_binding.client_session]
  target                  = authentik_flow.client_choice.uuid
  stage                   = authentik_stage_prompt.client_choice.id
  order                   = 10
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  invalid_response_action = "retry"
}
