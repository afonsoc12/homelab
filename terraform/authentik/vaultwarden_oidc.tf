# Vaultwarden signs people in through Authentik with native OIDC, for administrators and the house group
# (see "oidc-vaultwarden" in access.tf).
# The client credentials live with the app's other secrets (kubernetes/apps/homelab/vaultwarden).
data "sops_file" "vaultwarden_oidc" {
  source_file = "../../kubernetes/apps/homelab/vaultwarden/values.sops.yaml"
  input_type  = "yaml"
}

locals {
  vaultwarden_oidc = yamldecode(data.sops_file.vaultwarden_oidc.raw).secret.stringData
}

resource "authentik_provider_oauth2" "vaultwarden" {
  name                 = "Vaultwarden OIDC"
  authentication_flow  = authentik_flow.login_choice.uuid
  depends_on           = [authentik_flow_stage_binding.login_choice]
  authorization_flow   = authentik_flow.provider_authorization.uuid
  invalidation_flow    = authentik_flow.provider_logout.uuid
  client_id            = local.vaultwarden_oidc.SSO_CLIENT_ID
  client_secret        = local.vaultwarden_oidc.SSO_CLIENT_SECRET
  client_type          = "confidential"
  grant_types          = ["authorization_code", "refresh_token"]
  access_code_validity = "minutes=1"
  # Bitwarden clients refresh a token with under 5 minutes left, so it has to live longer than that
  access_token_validity      = "minutes=10"
  refresh_token_validity     = "days=7"
  include_claims_in_id_token = true
  allowed_redirect_uris = [{
    matching_mode     = "strict"
    redirect_uri_type = "authorization"
    url               = "https://pass.local.${local.apps_domain}/identity/connect/oidc-signin"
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

resource "authentik_application" "vaultwarden" {
  name               = "Vaultwarden"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/vaultwarden.png"
  meta_launch_url    = "https://pass.local.${local.apps_domain}"
  slug               = "vaultwarden"
  group              = "homelab"
  protocol_provider  = authentik_provider_oauth2.vaultwarden.id
  policy_engine_mode = "any"
}
