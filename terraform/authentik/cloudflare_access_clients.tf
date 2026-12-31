# A second Cloudflare Access connection, for client applications. Same claims as the main one,
# but it signs people in with the client flow and only admits the client group.
resource "authentik_provider_oauth2" "cloudflare_access_clients" {
  name                       = "Cloudflare Access Clients OIDC"
  authentication_flow        = authentik_flow.client_choice.uuid
  depends_on                 = [authentik_flow_stage_binding.step["identify"]]
  authorization_flow         = authentik_flow.provider_authorization.uuid
  invalidation_flow          = authentik_flow.provider_logout.uuid
  client_id                  = "cloudflare-access-clients"
  client_secret              = data.sops_file.secrets.data["cloudflare_access_clients.client_secret"]
  client_type                = "confidential"
  grant_types                = ["authorization_code"]
  access_code_validity       = "minutes=1"
  access_token_validity      = "hours=1"
  include_claims_in_id_token = true
  allowed_redirect_uris = [{
    matching_mode     = "strict"
    redirect_uri_type = "authorization"
    url               = "https://${data.sops_file.secrets.data["cloudflare_access.team_domain"]}/cdn-cgi/access/callback"
  }]
  signing_key = authentik_certificate_key_pair.signing.id
  issuer_mode = "per_provider"
  sub_mode    = "hashed_user_id"
  property_mappings = [
    authentik_property_mapping_provider_scope.oidc_openid.id,
    authentik_property_mapping_provider_scope.oidc_email.id,
    # Deliberately no profile mapping: it emits every group name, which would be
    # merged into (and duplicate) the app-group claim and leak other group names.
    authentik_property_mapping_provider_scope.cloudflare_groups.id,
  ]
}

resource "authentik_application" "cloudflare_access_clients" {
  group              = "ingress"
  meta_icon          = "https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/cloudflare.png"
  name               = "Cloudflare Access Clients"
  slug               = "cloudflare-access-clients"
  protocol_provider  = authentik_provider_oauth2.cloudflare_access_clients.id
  policy_engine_mode = "all"
}

resource "authentik_policy_binding" "cloudflare_access_clients_group" {
  target         = authentik_application.cloudflare_access_clients.uuid
  group          = authentik_group.access["g4"].id
  order          = 0
  failure_result = false
}

resource "authentik_policy_binding" "cloudflare_access_clients_enrolled" {
  target         = authentik_application.cloudflare_access_clients.uuid
  policy         = authentik_policy_expression.enrolled_client.id
  order          = 1
  failure_result = false
}

# Unlike the main connection, external accounts are welcome here; service accounts are not.
resource "authentik_policy_expression" "enrolled_client" {
  name              = "Homelab - Enrolled Client"
  execution_logging = false
  expression        = <<-PY
    user = request.user
    return bool(user and user.is_active and user.type in ("internal", "external"))
  PY
}
