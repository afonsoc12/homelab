# Cloudflare Access gets a simple "groups" claim: admin, house, external, media, and
# the fourth managed group under its own name (kept in secrets.sops.yaml). Which hostnames each label may reach is decided
# in cloudflare/tunnels; Authentik's own application bindings (access.tf) decide
# the rest. Membership of these groups is managed by hand.
resource "authentik_property_mapping_provider_scope" "cloudflare_groups" {
  name        = "Homelab - Cloudflare App Groups"
  scope_name  = "groups"
  description = "Group labels for Cloudflare Access"
  expression  = <<-PY
    labels = {
        "admin": "${authentik_group.access["g1"].id}",
        "house": "${authentik_group.access["g2"].id}",
        "external": "${authentik_group.access["g3"].id}",
        "media": "${authentik_group.media.id}",
        "${data.sops_file.secrets.data["group_4_claim"]}": "${authentik_group.access["g4"].id}",
    }
    return {"groups": sorted(k for k, pk in labels.items() if ak_is_group_member(request.user, pk=pk))}
  PY
}

# Only real, enrolled people can sign in to Cloudflare Access (not service
# accounts). Verified email is enforced on the provider flows.
resource "authentik_policy_expression" "enrolled_user" {
  name              = "Homelab - Enrolled User"
  execution_logging = false
  expression        = <<-PY
    user = request.user
    return bool(user and user.is_active and user.type == "internal")
  PY
}
