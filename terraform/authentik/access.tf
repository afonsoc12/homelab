# ACCESS TABLE: the single place that says who may use which application.
#
# - Administrators are admitted everywhere by the existing admin bindings.
# - "household" (the home group) is admitted to every application in
#   local.access_apps except local.admin_only_apps.
# - Internet-facing apps are also gated by their app-<host> group; the household
#   group is a child of all of them, so household members inherit them.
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
      "uptime-kuma"    = authentik_application.uptime_kuma.uuid
      "firefly"        = authentik_application.firefly.uuid
    },
  )

  # Infrastructure the household group is NOT admitted to.
  admin_only_apps = toset(["longhorn", "unraid", "wireguard", "adguard", "airflow"])

  # These already have their own household binding (kept as is).
  household_already = toset(["argo_cd", "grafana", "mealie", "home_assistant"])

  household_apps = toset([
    for k in keys(local.access_apps) : k
    if !contains(tolist(local.admin_only_apps), k) && !contains(tolist(local.household_already), k)
  ])
}

resource "authentik_policy_binding" "household_access" {
  for_each       = local.household_apps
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
