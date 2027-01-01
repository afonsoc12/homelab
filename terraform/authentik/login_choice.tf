# Native Authentik prompt and identification stages provide the login choice.
# This flow only selects a provider; it never creates an authenticated session.
locals {
  # Card buttons shared by the owner and client sign-in pages.
  login_choice_style = <<-CSS
    .pf-c-form:has(#hl-login-options) > .pf-m-action { display: none !important; }
    #hl-login-options { display: grid; gap: 12px; width: 100%; margin: 0; }
    #hl-login-options .hl-lead { margin: 0 0 4px; color: #b4bccb; font-size: 15px; line-height: 1.5; }
    #hl-login-options .hl-method {
      display: flex; align-items: center; gap: 14px; min-height: 60px; padding: 12px 16px;
      border: 1px solid #2a303c; border-radius: 12px; background: #1a1f2a;
      color: #f7f8fa !important; text-decoration: none !important;
      transition: border-color .15s ease, background .15s ease;
    }
    #hl-login-options .hl-method:hover { border-color: #4b5566; background: #202633; }
    #hl-login-options .hl-method:focus-visible { outline: 2px solid #6ff0cd; outline-offset: 3px; }
    #hl-login-options .hl-primary { border-color: #2fe3b5; background: #2fe3b5; color: #03130f !important; }
    #hl-login-options .hl-primary:hover { border-color: #6ff0cd; background: #6ff0cd; }
    #hl-login-options .hl-icon { display: grid; place-items: center; flex: 0 0 36px; width: 36px; height: 36px; }
    #hl-login-options .hl-icon svg { width: 26px; height: 26px; display: block; }
    #hl-login-options .hl-text { display: grid; gap: 2px; min-width: 0; }
    #hl-login-options .hl-name { font-size: 16px; line-height: 1.3; font-weight: 600; }
    #hl-login-options .hl-hint { font-size: 13px; line-height: 1.4; color: #b4bccb; }
    #hl-login-options .hl-primary .hl-hint { color: #0b3d30; }
    #hl-login-options .hl-divider { display: flex; align-items: center; gap: 12px; margin: 6px 0 2px; color: #7f8b9b; font-size: 12px; text-transform: uppercase; letter-spacing: .08em; }
    #hl-login-options .hl-divider::before, #hl-login-options .hl-divider::after { content: ""; flex: 1; height: 1px; background: #2a303c; }
    #hl-login-options .hl-foot { display: flex; flex-wrap: wrap; justify-content: space-between; gap: 8px 16px; margin: 8px 0 0; font-size: 13px; color: #b4bccb; }
    #hl-login-options .hl-foot a { color: #6ff0cd; text-decoration: none; }
    @media (prefers-reduced-motion: reduce) { #hl-login-options .hl-method { transition: none; } }
  CSS

  login_choice_markup = <<-HTML
    <style>
    ${local.login_choice_style}
    </style>
    <div id="hl-login-options">
      <p class="hl-lead">Choose how to sign in. Two-factor authentication is always required.</p>
      <a class="hl-method hl-primary" href="__PASSKEY_URL__">
        <span class="hl-icon" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="8" cy="15" r="4"/><path d="M10.8 12.2 20 3m-3 3 3 3m-6-0 2 2"/></svg></span>
        <span class="hl-text"><span class="hl-name">Sign in with a passkey</span><span class="hl-hint">Fastest. Uses your device or security key.</span></span>
      </a>
      <div class="hl-divider" aria-hidden="true">or</div>
      <a class="hl-method" href="__AUTHENTIK_URL__">
        <span class="hl-icon" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/></svg></span>
        <span class="hl-text"><span class="hl-name">Password</span><span class="hl-hint">Then a passkey or authenticator code.</span></span>
      </a>
      <p class="hl-foot"><a href="/if/flow/${authentik_flow.recovery.slug}/">Forgot your password?</a><a href="__CLIENT_URL__">Client? Sign in with an email code</a></p>
    </div>
  HTML
}

resource "authentik_flow" "login_choice" {
  name               = "Homelab - Login Choice"
  slug               = "homelab-login-choice"
  title              = "Login"
  designation        = "authentication"
  authentication     = "require_unauthenticated"
  policy_engine_mode = "all"
  denied_action      = "message_continue"
  layout             = "stacked"
}

resource "authentik_stage_prompt_field" "login_choice" {
  depends_on               = [authentik_flow_stage_binding.passkey_login_session]
  name                     = "Homelab - Login Methods"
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
    markup = ${jsonencode(local.login_choice_markup)}
    authentik_url = "/if/flow/${authentik_flow.login.slug}/?" + query
    passkey_url = "/if/flow/${authentik_flow.passkey_login.slug}/?" + query
    client_url = "/if/flow/${authentik_flow.client_choice.slug}/?" + query
    return markup.replace("__AUTHENTIK_URL__", escape(authentik_url, quote=True)).replace("__PASSKEY_URL__", escape(passkey_url, quote=True)).replace("__CLIENT_URL__", escape(client_url, quote=True))
  PY
}

resource "authentik_stage_prompt" "login_choice" {
  name   = "Homelab - Login Choice"
  fields = [authentik_stage_prompt_field.login_choice.id]
}

resource "authentik_flow_stage_binding" "login_choice" {
  depends_on              = [authentik_flow_stage_binding.login_choice_deny]
  target                  = authentik_flow.login_choice.uuid
  stage                   = authentik_stage_prompt.login_choice.id
  order                   = 10
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  invalid_response_action = "retry"
}

# Older browsers (Chrome below 123, for example) get authentik's Simplified Flow
# Executor, which cannot render the chooser above. Send only those to the
# password flow, which it can render and which still requires MFA.
resource "authentik_stage_redirect" "login_choice_simplified" {
  name         = "Homelab - Simplified Executor Sign In"
  mode         = "flow"
  target_flow  = authentik_flow.login.uuid
  keep_context = true
}

# Ask authentik itself which executor it serves, so the two cannot drift apart.
# "?sfe" forces the simplified executor, for testing from a modern browser.
resource "authentik_policy_expression" "login_choice_simplified" {
  name              = "Homelab - Uses Simplified Executor"
  execution_logging = false
  expression        = <<-PY
    from authentik.flows.views.interface import FlowInterfaceView

    http = request.http_request
    if not http:
        return False
    view = FlowInterfaceView()
    view.request = http
    return view.compat_needs_sfe() or "sfe" in http.session.get("authentik/flows/get", {})
  PY
}

resource "authentik_flow_stage_binding" "login_choice_simplified" {
  target                  = authentik_flow.login_choice.uuid
  stage                   = authentik_stage_redirect.login_choice_simplified.id
  order                   = 5
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  invalid_response_action = "retry"
}

resource "authentik_policy_binding" "login_choice_simplified" {
  target         = authentik_flow_stage_binding.login_choice_simplified.id
  policy         = authentik_policy_expression.login_choice_simplified.id
  order          = 0
  enabled        = true
  failure_result = false # an error keeps the normal chooser
}

# Submitting the chooser or proceeding past source selection without actually
# authenticating must not complete an authentication flow.
resource "authentik_stage_deny" "login_choice" {
  name = "Homelab - Login Method Required"
}

resource "authentik_flow_stage_binding" "login_choice_deny" {
  for_each = {
    choice = authentik_flow.login_choice.uuid
  }
  target                  = each.value
  stage                   = authentik_stage_deny.login_choice.id
  order                   = 100
  evaluate_on_plan        = false
  re_evaluate_policies    = true
  invalid_response_action = "retry"
}
