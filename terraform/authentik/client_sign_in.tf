# Sign-in for AC Systems clients: a passkey, or a code sent to their email. No passwords.
# Only members of the client group get through. Administrator and house accounts are refused
# even if added to it, so an emailed code can never stand in for their stronger sign-in.
#
# To add a client: create the user with their email address in the Authentik UI and add it
# to the client group. Flow slugs start with "acsystems-", which the theme uses for branding.
locals {
  client_session = "hours=24"
}

resource "authentik_flow" "client_sign_in" {
  name               = "AC Systems - Sign In"
  slug               = "acsystems-sign-in"
  title              = "AC Systems"
  designation        = "authentication"
  authentication     = "require_unauthenticated"
  policy_engine_mode = "all"
  denied_action      = "message_continue"
  layout             = "stacked"
}

resource "authentik_flow" "client_passkey" {
  name               = "AC Systems - Passkey Sign In"
  slug               = "acsystems-passkey"
  title              = "AC Systems"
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
  passwordless_flow         = authentik_flow.client_passkey.uuid
}

# True means "refuse". Unknown addresses and non-clients get the same answer,
# so the page does not reveal who has an account.
resource "authentik_policy_expression" "client_refused" {
  name              = "AC Systems - Not A Client"
  execution_logging = false
  expression        = <<-PY
    from authentik.stages.authenticator_email.models import EmailDevice

    user = context.get("pending_user")
    if not user or not user.pk:
        return True
    current = ak_user_by(pk=user.pk)
    if not current or not current.is_active or not current.email:
        return True
    if current.is_superuser or ak_is_group_member(current, pk="${authentik_group.access["g1"].id}"):
        return True
    if ak_is_group_member(current, pk="${authentik_group.access["g2"].id}"):
        return True
    if not ak_is_group_member(current, pk="${authentik_group.access["g4"].id}"):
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

# ----- Optional passkey, offered after signing in with a code -----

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

# ----- Stage order -----

locals {
  client_bindings = {
    email_identify = { flow = "code", order = 10, stage = authentik_stage_identification.client.id, policy = null }
    email_refuse   = { flow = "code", order = 20, stage = authentik_stage_deny.client_refused.id, policy = "refused" }
    email_code     = { flow = "code", order = 30, stage = authentik_stage_authenticator_validate.client_code.id, policy = null }
    email_verified = { flow = "code", order = 35, stage = authentik_stage_deny.client_refused.id, policy = "email_verified" }
    email_session  = { flow = "code", order = 40, stage = authentik_stage_user_login.client.id, policy = null }
    email_offer    = { flow = "code", order = 50, stage = authentik_stage_prompt.client_passkey_offer.id, policy = "has_no_passkey" }
    email_passkey  = { flow = "code", order = 60, stage = authentik_stage_authenticator_webauthn.client_passkey.id, policy = "wants_passkey" }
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
    code = authentik_flow.client_sign_in.uuid
    key  = authentik_flow.client_passkey.uuid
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
  failure_result = !contains(["email_offer", "email_passkey"], each.key) # errors refuse; they never skip a gate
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
