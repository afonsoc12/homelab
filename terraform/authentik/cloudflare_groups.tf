# Per-app access for Cloudflare-fronted hostnames is managed in Authentik only.
# Any enrolled user can obtain a Cloudflare Access login; Cloudflare then lets
# them through to a hostname only if their token carries that app's group.
# To grant access: add the user to "app-<host>" in the Authentik UI.
# Keep this list in sync with the hostnames in cloudflare/tunnels.
locals {
  cloudflare_apps = toset([
    "calibre",
    "firefly",
    "home",
    "music-assistant-alexa-skill",
    "music-assistant-stream",
    "rss",
    "seerr",
    "split",
    "status",
    "wallabag",
  ])
}

locals {
  cloudflare_hosts = tolist(local.cloudflare_apps)
}

resource "authentik_group" "cloudflare_app" {
  for_each     = local.cloudflare_apps
  name         = "app-${each.key}"
  is_superuser = false
  parents      = []
  roles        = []

  lifecycle {
    ignore_changes = [users]
  }
}

# Emits only the app-* group names (plus app-admin for administrators) so the
# token never carries unrelated group names.
resource "authentik_property_mapping_provider_scope" "cloudflare_groups" {
  name        = "Homelab - Cloudflare App Groups"
  scope_name  = "groups"
  description = "App access groups for Cloudflare Access"
  expression  = <<-PY
    # "app-admin" is computed below from the administrators group; a real group
    # with that name must never grant it.
    names = [g.name for g in request.user.ak_groups.all() if g.name.startswith("app-") and g.name != "app-admin"]
    if ak_is_group_member(request.user, pk="${authentik_group.access["g1"].id}"):
        names.append("app-admin")
    return {"groups": sorted(set(names))}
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

# Uptime Kuma (public host "status") and Home Assistant (public host "home") have
# their own Authentik applications; both already use "any" mode.
resource "authentik_policy_binding" "status_app_group" {
  target         = authentik_application.uptime_kuma.uuid
  group          = authentik_group.cloudflare_app["status"].id
  order          = 1
  failure_result = false
}

resource "authentik_policy_binding" "home_app_group" {
  target         = authentik_application.home_assistant.uuid
  group          = authentik_group.cloudflare_app["home"].id
  order          = 1
  failure_result = false
}
