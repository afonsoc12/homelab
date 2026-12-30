locals {
  org      = data.sops_file.secrets.data["org_name"]
  org_slug = data.sops_file.secrets.data["org_slug"]

  # Authentik only accepts a path or URL here, so these are served from the repository.
  brand_assets = "https://cdn.jsdelivr.net/gh/afonsoc12/homelab@master/terraform/authentik/brand"
}

resource "authentik_brand" "homelab" {
  domain           = data.sops_file.secrets.data["value_001"]
  default          = true
  branding_title   = local.org
  branding_logo    = "${local.brand_assets}/favicon.svg" # the theme swaps in the full lockup
  branding_favicon = "${local.brand_assets}/favicon.svg"
  attributes = jsonencode({
    settings = {
      locale = "en"
      theme  = { base = "dark" }
    }
  })

  flow_authentication = authentik_flow.login_choice.uuid
  depends_on          = [authentik_flow_stage_binding.login_choice]
  flow_invalidation   = authentik_flow.logout.uuid
  flow_recovery       = authentik_flow.recovery.uuid
  flow_user_settings  = authentik_flow.account_settings.uuid

  # authentik is built on PatternFly; the theme restyles the flow pages (login, recovery,
  # client sign-in) without touching the admin UI. Images are inlined so nothing is external.
  branding_custom_css = templatefile("${path.module}/theme.css.tftpl", {
    lockup    = base64encode(data.sops_file.secrets.data["brand_logo_svg"])
    pattern   = filebase64("${path.module}/brand/pattern.svg")
    font_sans = filebase64("${path.module}/brand/SpaceGrotesk-Variable.woff2")
    font_mono = filebase64("${path.module}/brand/IBMPlexMono-Medium.woff2")
  })
}
