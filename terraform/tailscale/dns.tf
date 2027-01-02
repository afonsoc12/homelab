# Tailnet DNS. This one resource owns all DNS settings; do not mix it with the separate
# tailscale_dns_nameservers / split_nameservers / search_paths / preferences resources.
#
# Split DNS: only names under local.<domain> are sent to these resolvers, so devices away from home
# get the same answers as on the LAN. Public names are not sent there, so they keep working if every
# resolver is down. Resolvers, in order: AdGuard, then the two coredns-tailscale fallback pods
# (kubernetes/apps/kube-system/coredns-tailscale). Their device names are in secrets.sops.yaml and their
# addresses are read from the device records, so nothing is stored in Git.
locals {
  local_domain = "local.${data.sops_file.secrets.data["domain"]}"
  sso_domain   = "sso.${data.sops_file.secrets.data["domain"]}"
  nas_domain   = "hoarder.srv.${data.sops_file.secrets.data["domain"]}"
  dns_servers  = toset(["adguard", "fallback_1", "fallback_2"])
}

data "tailscale_device" "dns" {
  for_each = local.dns_servers
  hostname = data.sops_file.secrets.data["dns_${each.key}_device"]
}

locals {
  dns_ipv4 = { for k, d in data.tailscale_device.dns : k => [for a in d.addresses : a if !strcontains(a, ":")][0] }
}

resource "tailscale_dns_configuration" "this" {
  magic_dns          = true
  override_local_dns = false
  search_paths       = []

  split_dns {
    domain = local.local_domain
    dynamic "nameservers" {
      for_each = ["adguard", "fallback_1", "fallback_2"]
      content {
        address = local.dns_ipv4[nameservers.value]
      }
    }
  }

  # The identity provider's public name. On the LAN AdGuard answers it with the internal address, which
  # is the only path where the admin interface is reachable (the internet edge blocks it). Only this one
  # name is sent to the resolvers, not the whole domain, so every other public name keeps working
  # if they are down.
  # The NAS web interface: an internal name that only these resolvers know.
  split_dns {
    domain = local.nas_domain
    dynamic "nameservers" {
      for_each = ["adguard", "fallback_1", "fallback_2"]
      content {
        address = local.dns_ipv4[nameservers.value]
      }
    }
  }

  split_dns {
    domain = local.sso_domain
    dynamic "nameservers" {
      for_each = ["adguard", "fallback_1", "fallback_2"]
      content {
        address = local.dns_ipv4[nameservers.value]
      }
    }
  }
}
