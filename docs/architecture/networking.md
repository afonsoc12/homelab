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

Two Contour instances serve the same Ingress objects. Each rewrites `X-Forwarded-For` completely, so a
client-supplied value never reaches an application, whatever path the request took.

| Instance | Reached by | Client address comes from | `X-Forwarded-For` at the app |
|----------|-----------|---------------------------|------------------------------|
| `contour` (load balancer) | LAN VLANs, guest VLAN, VPN, or anything that connects to the load balancer directly | the TCP peer | the peer (one address) |
| `contour-cloudflare` (namespace `ingress-cloudflare`, ClusterIP only) | `cloudflared` | `CF-Connecting-IP`, which Cloudflare always overwrites | the visitor (one address) |

- Wireguard clients are masqueraded by the Wireguard pod, so they appear as that pod.
- Forwarding headers other than `X-Forwarded-For` (`Forwarded`, `X-Real-IP`, `True-Client-IP`, `X-Client-IP`)
  are removed on both instances. The load balancer instance also removes `CF-Connecting-IP`.
- Cloudflare blocks visitor-supplied `X-Forwarded-For`, `X-Real-IP` and `Forwarded` on the SSO host as well.
- Apps that trust proxy headers trust only the pod network (`10.42.0.0/16`), never `**` or `10.0.0.0/8`.
- `contour-cloudflare` has no external address. Do not add one: it trusts `CF-Connecting-IP` from any caller.

### Audit trail

Both instances write a JSON access log (collected by Alloy into Loki): `direct_remote_address` (the connecting
peer), `downstream_remote_address`, `x_forwarded_for` (after rewriting), `cf_connecting_ip` (tunnel instance
only), `cf_ray`, `authority`, `path`, `response_code`, `request_id`. Query Loki for the Envoy containers of
`contour` and `contour-cloudflare`; group by `authority` and `x_forwarded_for` to see who used a host and from where.
`original_xff` keeps what the client sent before the rewrite. A forged attempt shows up as an extra entry
(more than one on `contour`, more than two on `contour-cloudflare`, where Cloudflare and Envoy each add one):

```
{namespace=~"ingress|ingress-cloudflare"} | json | original_xff =~ ".*,.*,.*"
```

`peer_with_port` includes the source port. VPN clients are masqueraded by the Wireguard pod, so to name the
client behind a request, match that port against `conntrack -L` inside the Wireguard pod (entries are short-lived).
A request on `contour-cloudflare` whose `direct_remote_address` is not a cloudflared pod did not come through the tunnel.

### Apps without Authentik in front

Everything is behind an Authentik proxy outpost or uses Authentik OIDC, except the following, which keep their own login:

| App | Why |
|-----|-----|
| Plex | Plex accounts; public by design |
| Kopia | TLS passthrough to its own server and password |
| FreshRSS `/api/greader.php`, Firefly `/api/v1` and `/oauth/token` | Bearer-token APIs for clients that cannot do an interactive login (Firefly is also behind Cloudflare Access) |
| Authentik itself | the identity provider |
| ESPHome, Music Assistant, Bambuddy, Home Assistant | `hostNetwork`: reachable on the node address, bypassing the outposts. Home Assistant uses OIDC; see the table of open items in the PR |

## Wireguard

A Wireguard pod runs in the `ingress` namespace for direct VPN access to the cluster network, used for devices that need full network-level access (e.g. IoT devices, internal tooling).
