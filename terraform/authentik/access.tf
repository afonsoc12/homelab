# ACCESS TABLE: the single place that says who may use which application.
#
# - Administrators are admitted everywhere by the existing admin bindings.
# - "house" (the g2 group) is admitted to every application in
#   local.access_apps except local.admin_only_apps.
# - "media" is admitted to the media apps (Seerr); "external" gets Cloudflare
#   login only. Anything else for an external person is a hand-made binding.
# Terraform defines the groups; membership is managed by hand in the UI.
locals {
  # Every application the table controls (key = short name, value = application id).
  access_apps = merge(
    { for k, v in authentik_application.lan : k => v.uuid },
    { for k, v in authentik_application.automation : k => v.uuid },
    {
      "oidc-node-red"     = authentik_application.node_red.uuid
      "oidc-paperless"    = authentik_application.paperless_oidc.uuid
      "oidc-wireguard"    = authentik_application.native_oidc["wireguard"].uuid
      "oidc-forgejo"      = authentik_application.native_oidc["forgejo"].uuid
      "oidc-coder"        = authentik_application.coder.uuid
      "oidc-sure"         = authentik_application.sure.uuid
      "oidc-invoiceshelf" = authentik_application.invoiceshelf.uuid
      "oidc-vaultwarden"  = authentik_application.vaultwarden.uuid
      "oidc-freshrss"     = authentik_application.native_oidc["freshrss"].uuid
      "oidc-airflow"      = authentik_application.airflow_oidc.uuid
      "uptime-kuma"       = authentik_application.uptime_kuma.uuid
      "firefly"           = authentik_application.firefly.uuid
      "argo_cd"           = authentik_application.argo_cd.uuid
      "grafana"           = authentik_application.grafana.uuid
      "mealie"            = authentik_application.mealie.uuid
      "home_assistant"    = authentik_application.home_assistant.uuid
      "unifi"             = authentik_application.unifi.uuid
      "agentgateway_mcp"  = authentik_application.agentgateway_mcp.uuid
      "agentgateway_ui"   = authentik_application.agentgateway_ui.uuid
      # Special (see local.special_apps)
      "cloudflare-access" = authentik_application.cloudflare_access.uuid
      "oidc-bambuddy"     = authentik_application.bambuddy_oidc.uuid
      "oidc-booklore"     = authentik_application.booklore_oidc.uuid
    },
  )

  # Infrastructure the house group is NOT admitted to.
  admin_only_apps = toset([
    "longhorn", "adguard", "oidc-airflow", "oidc-forgejo", "unifi", "argo_cd",
    "tdarr", "n8n", "oidc-node-red", "hyperion", "krusader", "scrutiny",
    "prometheus", "alertmanager", "esphome", "zigbee2mqtt", "agentgateway_ui", "llama-swap", "oidc-coder", "oidc-invoiceshelf",
  ])

  # Applications with their own rule. They are still classified here so nothing is left out.
  special_apps = {
    "cloudflare-access" = "any enrolled person; per-app access is decided at Cloudflare by the app groups"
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

# Media bundle: admitted to the media apps below.
resource "authentik_group" "media" {
  name         = "media"
  is_superuser = false
  roles        = []
  parents      = []

  lifecycle {
    ignore_changes = [users]
  }
}

resource "authentik_policy_binding" "media_access" {
  for_each       = toset(["seerr", "decide"])
  target         = local.access_apps[each.key]
  group          = authentik_group.media.id
  order          = 6
  failure_result = false
}

# Administrators are admitted everywhere. Most apps already have an admin binding;
# Home Assistant relied on admins also being in the house group, so make it explicit.
resource "authentik_policy_binding" "admin_access" {
  for_each       = toset(["home_assistant", "oidc-bambuddy", "oidc-sure", "oidc-invoiceshelf", "oidc-vaultwarden", "agentgateway_mcp", "agentgateway_ui"])
  target         = local.access_apps[each.key]
  group          = authentik_group.access["g1"].id
  order          = 0
  failure_result = false
}

# BookLore additionally requires a hard-coded account mapping (an existing app
# account per person); it is classified special until its app-side OIDC is
# reworked. It gets the same admin-or-house audience gate as every other app.
resource "authentik_policy_binding" "special_audience" {
  for_each       = toset(["oidc-booklore"])
  target         = local.access_apps[each.key]
  policy         = authentik_policy_expression.group_access.id
  order          = 2
  failure_result = false
}
