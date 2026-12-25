# Sure signs people in through Authentik with native OIDC, for administrators and the house group
# (see "oidc-sure" in access.tf).
# The client credentials live with the app's other secrets (kubernetes/apps/homelab/sure).
data "sops_file" "sure_oidc" {
  source_file = "../../kubernetes/apps/homelab/sure/values.sops.yaml"
  input_type  = "yaml"
}

locals {
  sure_oidc = yamldecode(data.sops_file.sure_oidc.raw).secret.stringData
}

resource "authentik_provider_oauth2" "sure" {
  name                       = "Sure OIDC"
  authentication_flow        = authentik_flow.login_choice.uuid
  depends_on                 = [authentik_flow_stage_binding.login_choice]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = local.sure_oidc.OIDC_CLIENT_ID
  client_secret              = local.sure_oidc.OIDC_CLIENT_SECRET
  client_type                = "confidential"
  grant_types                = ["authorization_code"]
  access_code_validity       = "minutes=1"
  access_token_validity      = "minutes=5"
  include_claims_in_id_token = true
  allowed_redirect_uris = [{
    matching_mode     = "strict"
    redirect_uri_type = "authorization"
    url               = "https://sure.${local.apps_domain}/auth/openid_connect/callback"
  }]
  signing_key = authentik_certificate_key_pair.signing.id
  issuer_mode = "per_provider"
  sub_mode    = "hashed_user_id"
  property_mappings = [
    authentik_property_mapping_provider_scope.oidc_openid.id,
    authentik_property_mapping_provider_scope.native_oidc_email.id,
    authentik_property_mapping_provider_scope.oidc_profile.id,
  ]
}

resource "authentik_application" "sure" {
  name               = "Sure"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/sure.png"
  meta_launch_url    = "https://sure.${local.apps_domain}"
  slug               = "sure"
  group              = "homelab"
  protocol_provider  = authentik_provider_oauth2.sure.id
  policy_engine_mode = "any"
}
