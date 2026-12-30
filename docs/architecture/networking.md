# Networking

## Traffic Flow

External requests reach self-hosted apps through two paths:

```
Internet
    │
    ├─── Cloudflare Tunnel (cloudflared) ──► ingress ──► app
    │         └─ Zero-trust, no open ports
    │
    └─── Wireguard VPN ──► direct cluster access
              └─ For admin / trusted devices only
```

## Cloudflare

All public-facing services are routed through Cloudflare. The Terraform `cloudflare` module manages:

| Component | Description |
|-----------|-------------|
| DNS records | A/CNAME records per zone, encrypted in `dns/zone-*.sops.yaml` |
| Tunnel | Cloudflared tunnel from k3s-cluster → Cloudflare edge |
| WAF / Zone settings | SSL strict mode, TLS 1.2+, bot blocking, geo-allowlist |

### Zones

Three Cloudflare zones are managed while the homelab [moves domain](../runbooks/domain-migration.md):

- **homelab zone** — self-hosted services, geo-restricted, bot blocking enabled, DNSSEC
- **previous homelab zone** — same settings, kept until decommissioned
- **personal zone** — personal site/domain, no geo restriction

## Internal Ingress

[Contour](https://projectcontour.io/) is the standard ingress controller, using [Envoy](https://www.envoyproxy.io/) for routing and TLS termination. [MetalLB](https://metallb.universe.tf/) provides `LoadBalancer` services on bare-metal by announcing IPs via ARP on the LAN.

Ingress access logs are collected in Loki.

All apps get their TLS certificates from **cert-manager** using Let's Encrypt (via Cloudflare DNS-01 challenge).

## Tailscale Mesh

Tailscale is used for:

- **Cluster inter-server communication** — especially between home servers and the OCI master
- **Admin access** — direct `kubectl` / SSH access from trusted devices
- **LAN access from every node** — the home server advertises a short list of LAN addresses to the mesh (not the whole network) and the other nodes accept them, so apps on any node can reach those devices

All K3s servers are enrolled in the Tailscale network. The `artis3n.tailscale` Ansible role manages installation and auth.

## Wireguard

A Wireguard pod runs in the `ingress` namespace for direct VPN access to the cluster network, used for devices that need full network-level access (e.g. IoT devices, internal tooling).

## Host Firewalls

Managed hosts run a default-deny inbound firewall (nftables) deployed by the `host_firewall` Ansible role. Management access is limited to the local network and Tailscale.
