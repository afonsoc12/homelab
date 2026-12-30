# Networking & Access

Traffic routing, VPN, DNS filtering, identity, and authentication.

---

## Identity & Authentication

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/authentik.png" class="svc-icon"> Authentik

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ingress</code></em>

Identity provider for single sign-on and multi-factor authentication, with administrator-issued [invitations](https://docs.goauthentik.io/users-sources/user/invitations/). Supports native application integrations and [proxy protection](https://docs.goauthentik.io/add-secure-apps/providers/proxy/) for applications without built-in login. Supports [machine-to-machine authentication](https://docs.goauthentik.io/add-secure-apps/providers/oauth2/machine_to_machine/) for automation. Provides an [application dashboard](https://docs.goauthentik.io/add-secure-apps/applications/manage_apps/) with visual categories and separate user/group access bindings.

Security reference: [Authentik hardening](https://docs.goauthentik.io/security/security-hardening/) and [OAuth 2.0 Security Best Current Practice](https://www.rfc-editor.org/rfc/rfc9700.html).

Invitation enrollment asks invitees to enter their own full name during sign-up.

Clients of AC Systems have their own sign-in page (flow `acsystems-client-login`): a passkey, or a code emailed to them, with a 24-hour session and an optional passkey setup on an onboarding screen afterwards. It admits only accounts whose sole group is the client group and that have no app granted to them directly; those accounts are in turn refused by the password, passkey and recovery flows. To add a client, create the user with their email address and add it to that group.

Every sign-in page and email carries the AC Systems brand. The page theme and assets live in `terraform/authentik/theme.css.tftpl` and `terraform/authentik/brand/`. The email templates and logo live in `kubernetes/apps/ingress/authentik/customizations/email/`; Authentik mounts them from the base64 `binaryData` in its values file, so update that and the `customization-revision` annotations when a file changes. Both the server and the worker need them.

Sign-in follows a defence-in-depth approach: multi-factor authentication is required, privileged accounts use phishing-resistant credentials, access is granted through group membership rather than to individual users, and sessions are short-lived and re-verified regularly. Authentik sits in front of web services wherever practical; the few services that cannot are protected by their own authentication and network restrictions. Perimeter controls at the edge add further layers. Specific settings live in the Terraform code and are intentionally not described here.

[:octicons-book-16: Documentation](https://docs.goauthentik.io/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ingress/authentik/values.sops.yaml)

---



## Ingress & Tunnels

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/contour.png" class="svc-icon"> [Contour](https://projectcontour.io/)

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ingress</code></em>

Standard Kubernetes ingress controller, using [Envoy](https://www.envoyproxy.io/) for HTTP/HTTPS routing and TLS termination.

[:octicons-book-16: Documentation](../kubernetes/contour.md) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ingress/contour/values.sops.yaml)

---


### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/cloudflare.png" class="svc-icon"> Cloudflared

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ingress</code></em>

Cloudflare Tunnel daemon. Establishes an outbound-only connection from the cluster to the Cloudflare edge, exposing services publicly without opening inbound firewall ports.

[:octicons-book-16: Documentation](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ingress/cloudflared/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/wireguard.png" class="svc-icon"> Wireguard

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ingress</code></em>

VPN server. Provides direct, encrypted network-level access to the cluster for trusted devices. Its management interface supports native OpenID Connect single sign-on.

[:octicons-book-16: Documentation](https://www.wireguard.com/quickstart/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ingress/wireguard/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/cloudflare.png" class="svc-icon"> Cloudflare DDNS

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ingress</code></em>

Dynamic DNS updater for Cloudflare. Two instances run in parallel — one for the PT zone, one for the UK zone — keeping DNS records in sync with the current public IP.

[:octicons-file-code-16: values-pt.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ingress/cloudflare-ddns-pt/values.yaml) &nbsp;·&nbsp; [:octicons-file-code-16: values-uk.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ingress/cloudflare-ddns-uk/values.yaml)

---

## DNS Filtering

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/adguard-home.png" class="svc-icon"> AdGuard Home

*rpi-4b · Docker**

Network-wide DNS ad blocker. Acts as the local DNS resolver for the LAN, blocking ads and trackers at the DNS level for all devices.

[:octicons-book-16: Documentation](https://adguard.com/en/adguard-home/overview.html)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/coredns.png" class="svc-icon"> Tailnet DNS

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ingress</code></em>

Fallback DNS for devices on the Tailscale network. It answers the internal app hostnames, so they keep resolving when AdGuard Home is unavailable. Tailscale split DNS lists it alongside AdGuard Home.

[:octicons-book-16: Documentation](https://coredns.io/manual/toc/)

---

## Network Hardware

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unifi.png" class="svc-icon"> UniFi Controller

*UniFi Cloud Gateway Ultra**

Network management controller for UniFi access points, switches, and the Cloud Gateway Ultra itself. Handles VLAN configuration, client monitoring, and firmware updates.

[:octicons-book-16: Documentation](https://help.ui.com/hc/en-us/categories/200320654)
