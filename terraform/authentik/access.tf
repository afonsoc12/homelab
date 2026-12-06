# ACCESS TABLE: the single place that says who may use which application.
#
# - Administrators are admitted everywhere by the existing admin bindings.
# - "house" (the g2 group) is admitted to every application in
#   local.access_apps except local.admin_only_apps.
# - Internet-facing apps are also gated by their app-<host> group; the house
#   group is a child of all of them, so house members inherit them.
# - Bundles (e.g. media) are groups whose parents are app groups: a member of
#   the bundle is a member of every parent.
# Terraform defines the groups; membership is managed by hand in the UI.
locals {
  # Every application the table controls (key = short name, value = application id).
  access_apps = merge(
    { for k, v in authentik_application.lan : k => v.uuid },
    { for k, v in authentik_application.automation : k => v.uuid },
    {
      "oidc-node-red"  = authentik_application.node_red.uuid
      "oidc-paperless" = authentik_application.paperless_oidc.uuid
      "oidc-wireguard" = authentik_application.native_oidc["wireguard"].uuid
      "oidc-forgejo"   = authentik_application.native_oidc["forgejo"].uuid
      "oidc-airflow"   = authentik_application.airflow_oidc.uuid
      "uptime-kuma"    = authentik_application.uptime_kuma.uuid
      "firefly"        = authentik_application.firefly.uuid
      "argo_cd"        = authentik_application.argo_cd.uuid
      "grafana"        = authentik_application.grafana.uuid
      "mealie"         = authentik_application.mealie.uuid
      "home_assistant" = authentik_application.home_assistant.uuid
      "unifi"          = authentik_application.unifi.uuid
      # Special (see local.special_apps)
      "cloudflare-access" = authentik_application.cloudflare_access.uuid
      "oidc-bambuddy"     = authentik_application.bambuddy_oidc.uuid
      "oidc-booklore"     = authentik_application.booklore_oidc.uuid
      "oidc-freshrss"     = authentik_application.freshrss_oidc.uuid
    },
  )

  # Infrastructure the house group is NOT admitted to.
  admin_only_apps = toset([
    "longhorn", "adguard", "airflow", "oidc-airflow", "oidc-forgejo", "unifi", "argo_cd",
    "tdarr", "n8n", "node-red", "oidc-node-red", "hyperion", "krusader",
    "prometheus", "alertmanager", "esphome", "zigbee2mqtt",
  ])

  # Applications with their own rule. They are still classified here so nothing is left out.
  special_apps = {
    "cloudflare-access" = "any enrolled person; per-app access is decided at Cloudflare by the app groups"
    "oidc-bambuddy"     = "admin-or-house policy plus verified email"
    "oidc-freshrss"     = "admin-or-house AND an existing FreshRSS account mapping"
    "oidc-booklore"     = "admin-or-house AND an existing BookLore account mapping"
  }

  house_apps = toset([
    for k in keys(local.access_apps) : k
    if !contains(tolist(local.admin_only_apps), k) && !contains(keys(local.special_apps), k)
  ])
}

resource "authentik_policy_binding" "house_access" {
  for_each       = local.house_apps
  target         = local.access_apps[each.key]
  group          = authentik_group.access["g2"].id
  order          = 5
  failure_result = false
}

# Bundle: one membership grants every parent app group. Add parents as bundles grow.
resource "authentik_group" "media" {
  name         = "media"
  is_superuser = false
  roles        = []
  parents      = [authentik_group.cloudflare_app["seerr"].id]

  lifecycle {
    ignore_changes = [users]
  }
}

# Administrators are admitted everywhere. Most apps already have an admin binding;
# Home Assistant relied on admins also being in the house group, so make it explicit.
resource "authentik_policy_binding" "admin_access" {
  for_each       = toset(["home_assistant"])
  target         = local.access_apps[each.key]
  group          = authentik_group.access["g1"].id
  order          = 0
  failure_result = false
}

# FreshRSS and BookLore additionally require a hard-coded account mapping (an
# existing app account per person). Give them the same admin-or-house audience
# gate as Bambuddy so every application has a group-based audience.
resource "authentik_policy_binding" "special_audience" {
  for_each       = toset(["oidc-freshrss", "oidc-booklore"])
  target         = local.access_apps[each.key]
  policy         = authentik_policy_expression.group_access.id
  order          = 2
  failure_result = false
}
