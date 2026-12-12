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

Two Cloudflare zones are managed:

- **homelab zone** — self-hosted services, geo-restricted, bot blocking enabled
- **personal zone** — personal site/domain, no geo restriction

## Internal Ingress

[Contour](https://projectcontour.io/) is the standard ingress controller, using [Envoy](https://www.envoyproxy.io/) for routing and TLS termination. [MetalLB](https://metallb.universe.tf/) provides `LoadBalancer` services on bare-metal by announcing IPs via ARP on the LAN.

All apps get their TLS certificates from **cert-manager** using Let's Encrypt (via Cloudflare DNS-01 challenge).

## Tailscale Mesh

Tailscale is used for:

- **Cluster inter-server communication** — especially between home servers and the OCI master
- **Admin access** — direct `kubectl` / SSH access from trusted devices

All K3s servers are enrolled in the Tailscale network. The `artis3n.tailscale` Ansible role manages installation and auth.

## Client Addresses and Audit

Every request enters through one Envoy (Contour), either from Cloudflare (via `cloudflared`) or
directly from a LAN VLAN, the guest VLAN or the Wireguard pod. Envoy keeps the real client address
(`externalTrafficPolicy: Local`) and appends the connecting peer to `X-Forwarded-For`.

| Path | Peer Envoy sees | `X-Forwarded-For` at the app | Real client |
|------|-----------------|------------------------------|-------------|
| LAN VLANs (all four) | the client | `client` | the client |
| Public via Cloudflare | `cloudflared` pod | `[visitor-supplied,] client, cloudflared pod` | `cf_connecting_ip`, or the right-most address that is not a pod |
| Wireguard | Wireguard pod (masquerade) | `wireguard pod` | not visible; VPN clients appear as a pod |

Rules for apps that trust proxy headers:

- Trust only the pod network, never `**` or all of `10.0.0.0/8`. LAN clients must not be trusted proxies.
- Prefer apps that take the right-most untrusted address (Home Assistant, Firefly with a CIDR list).
  Authentik takes the left-most, so Cloudflare rejects a visitor-supplied `X-Forwarded-For` on its host
  (`forwarding_header_block_hosts`). LAN clients can still forge it there; the Envoy log is the record.

### Audit trail

Envoy writes a JSON access log (collected by Alloy into Loki) with these fields: `direct_remote_address`
(the connecting peer), `downstream_remote_address`, `x_forwarded_for`, `cf_connecting_ip` (set by Cloudflare,
cannot be forged by a visitor), `cf_ray`, `authority`, `path`, `response_code` and `request_id`.
To find who used a host and from where, query Loki for the Envoy container and group by `authority` and
`cf_connecting_ip` (public) or `direct_remote_address` (LAN). A LAN client has no `cf_connecting_ip`.
The `request_id` matches application and Authentik logs for the same request.

## Wireguard

A Wireguard pod runs in the `ingress` namespace for direct VPN access to the cluster network, used for devices that need full network-level access (e.g. IoT devices, internal tooling).
