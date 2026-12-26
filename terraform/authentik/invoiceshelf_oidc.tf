# InvoiceShelf signs people in through Authentik with native OIDC, for administrators only
# (see "oidc-invoiceshelf" in access.tf). The client credentials live with the app's other secrets.
data "sops_file" "invoiceshelf_oidc" {
  source_file = "../../kubernetes/apps/freelance/invoiceshelf/values.sops.yaml"
  input_type  = "yaml"
}

locals {
  invoiceshelf_oidc = yamldecode(data.sops_file.invoiceshelf_oidc.raw).secret.stringData
}

resource "authentik_provider_oauth2" "invoiceshelf" {
  name                       = "InvoiceShelf OIDC"
  authentication_flow        = authentik_flow.login_choice.uuid
  depends_on                 = [authentik_flow_stage_binding.login_choice]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = local.invoiceshelf_oidc.OIDC_CLIENT_ID
  client_secret              = local.invoiceshelf_oidc.OIDC_CLIENT_SECRET
  client_type                = "confidential"
  grant_types                = ["authorization_code"]
  access_code_validity       = "minutes=1"
  access_token_validity      = "minutes=5"
  include_claims_in_id_token = true
  allowed_redirect_uris = [{
    matching_mode     = "strict"
    redirect_uri_type = "authorization"
    url               = "https://invoices.local.${local.apps_domain}/auth/oidc/callback"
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

resource "authentik_application" "invoiceshelf" {
  name               = "InvoiceShelf"
  meta_icon          = "https://cdn.jsdelivr.net/gh/selfhst/icons/png/invoiceshelf.png"
  meta_launch_url    = "https://invoices.local.${local.apps_domain}"
  slug               = "invoiceshelf"
  group              = "freelance"
  protocol_provider  = authentik_provider_oauth2.invoiceshelf.id
  policy_engine_mode = "any"
}
