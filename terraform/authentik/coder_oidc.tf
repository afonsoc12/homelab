# Coder signs people in through Authentik with native OIDC, administrators only
# (bound below; "oidc-coder" is in admin_only_apps in access.tf).
# The client secret lives with the app's other secrets (kubernetes/apps/devops/coder), like the
# other native OIDC apps; the client ID is the fixed name `coder`. The Secret must stay first in extraTemplates.
data "sops_file" "coder_oidc" {
  source_file = "../../kubernetes/apps/devops/coder/values.sops.yaml"
  input_type  = "yaml"
}

locals {
  coder_oidc_secret = yamldecode(data.sops_file.coder_oidc.raw).extraTemplates[0].stringData["CODER_OIDC_CLIENT_SECRET"]
}

resource "authentik_provider_oauth2" "coder" {
  name                       = "Coder OIDC"
  authentication_flow        = authentik_flow.login_choice.uuid
  depends_on                 = [authentik_flow_stage_binding.login_choice]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = "coder"
  client_secret              = local.coder_oidc_secret
  client_type                = "confidential"
  grant_types                = ["authorization_code", "refresh_token"]
  access_code_validity       = "minutes=1"
  access_token_validity      = "minutes=5"
  refresh_token_validity     = "hours=8"
  include_claims_in_id_token = true
  allowed_redirect_uris = [{
    matching_mode     = "strict"
    redirect_uri_type = "authorization"
    url               = "https://coder.local.${local.apps_domain}/api/v2/users/oidc/callback"
  }]
  signing_key = authentik_certificate_key_pair.signing.id
  issuer_mode = "per_provider"
  sub_mode    = "hashed_user_id"
  property_mappings = [
    authentik_property_mapping_provider_scope.oidc_openid.id,
    authentik_property_mapping_provider_scope.native_oidc_email.id,
    authentik_property_mapping_provider_scope.oidc_profile.id,
    authentik_property_mapping_provider_scope.oidc_offline_access.id,
  ]
}

resource "authentik_application" "coder" {
  name               = "Coder"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/coder.png"
  meta_launch_url    = "https://coder.local.${local.apps_domain}"
  slug               = "coder"
  group              = "devops"
  protocol_provider  = authentik_provider_oauth2.coder.id
  policy_engine_mode = "any"
}

resource "authentik_policy_binding" "coder_admins" {
  target         = authentik_application.coder.uuid
  group          = authentik_group.access["g1"].id
  order          = 0
  enabled        = true
  failure_result = false
}
