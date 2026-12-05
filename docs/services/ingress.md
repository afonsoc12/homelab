# Networking & Access

Traffic routing, VPN, DNS filtering, identity, and authentication.

---

## Identity & Authentication

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/authentik.png" class="svc-icon"> Authentik

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>ingress</code></em>

Identity provider for single sign-on and multi-factor authentication, with administrator-issued [invitations](https://docs.goauthentik.io/users-sources/user/invitations/). Supports native application integrations and [proxy protection](https://docs.goauthentik.io/add-secure-apps/providers/proxy/) for applications without built-in login. Supports [machine-to-machine authentication](https://docs.goauthentik.io/add-secure-apps/providers/oauth2/machine_to_machine/) for automation. Provides an [application dashboard](https://docs.goauthentik.io/add-secure-apps/applications/manage_apps/) with visual categories and separate user/group access bindings.

Security reference: [Authentik hardening](https://docs.goauthentik.io/security/security-hardening/) and [OAuth 2.0 Security Best Current Practice](https://www.rfc-editor.org/rfc/rfc9700.html).

Invitation enrollment asks invitees to enter their own full name during sign-up. Sign-in is deliberately strict:

- MFA is mandatory for everyone: a passkey, authenticator app or Duo. Static recovery codes work only in the recovery and sensitive-action flows, never at sign-in.
- Administrators must sign in with a passkey. The password path denies administrator accounts.
- The passkey path asks for the password again every 30 days. Passwords need 15 or more characters with mixed character types and are rotated yearly; breached and predictable passwords are rejected.
- Every application authorizes through the two provider flows, which require a verified sign-in email. Access is granted to groups, never to individual users: administrators, the home group, and one `app-<host>` group per Cloudflare-protected hostname.
- Every enrolled (non-service) user can obtain a Cloudflare Access login, but Cloudflare only lets them through to a hostname when their Authentik token carries that app's group (or `app-admin`). To give someone access to an app, add them to its `app-<host>` group in the Authentik UI; no Terraform change is needed. Adding a new hostname needs the app group and the Cloudflare app/policy added in Terraform once.
- Recovery codes work only in the recovery and sensitive-action flows (password, profile and MFA-device changes, which all require a fresh second factor), never at sign-in.
- Authentik is in front of every web hostname: either its proxy outpost, or native OIDC with the local login turned off (Argo CD, Grafana and Mealie). Documented exceptions:
    - **Plex** keeps its own account login, because TV and phone clients cannot follow an SSO redirect.
    - **Kopia** is TLS passthrough so backup clients keep native authentication; a proxy would break them.
    - **Home Assistant** keeps its local login as a break-glass path beside Authentik OIDC.
    - **Forgejo** keeps its local sign-in form until the administrator has linked their Authentik account once; then set `service.ENABLE_PASSWORD_SIGNIN_FORM` to `false`.
    - **MQTT, MariaDB, PostgreSQL, Redis and the VPN port** are not HTTP, so they rely on network restriction and their own credentials.
- Authentik's admin UI is blocked at the Cloudflare edge and is reachable only from the LAN or VPN. Cloudflare blocks bots and countries outside the allowlist on the homelab zone, and rate-limits the Home Assistant token and the SSO login and token endpoints. Authentik adds its own IP reputation limit, a five-attempt password cutoff and exponential back-off on one-time codes. Sign-in screens provide accessible dark styling and guidance for email confirmation and authenticator setup.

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

## Network Hardware

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unifi.png" class="svc-icon"> UniFi Controller

*UniFi Cloud Gateway Ultra**

Network management controller for UniFi access points, switches, and the Cloud Gateway Ultra itself. Handles VLAN configuration, client monitoring, and firmware updates.

[:octicons-book-16: Documentation](https://help.ui.com/hc/en-us/categories/200320654)
