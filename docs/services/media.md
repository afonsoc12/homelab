# Media & Entertainment

Media server, download automation, request management, and music streaming.

All services run on **hoarder** as Docker Compose stacks deployed via Ansible (`docker/hoarder/`, see the `docker_compose` role and `unraid-docker` skill) — still editable in the Unraid UI, but Git is the source of truth. Download apps and Seerr/Plex/decide/Kometa/Tautulli/Tdarr all live in one `media-stack` compose project so Seerr can reach the \*arr apps through PrivoxyVPN's shared network stack without a separate Docker network.

---

## Media Server

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/plex.png" class="svc-icon"> Plex

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Media server. Streams movies, TV shows, and music to all devices on the network and remotely.

[:octicons-book-16: Documentation](https://support.plex.tv/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/plex/values.yaml)

#### plex-relay

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-oci-m3 · `ingress`</em>

nginx pod running on the OCI node that SSL-proxies port 32400 from the internet to Plex on hoarder via Tailscale. Required because Plex direct play needs port 32400 which cannot go through the Cloudflare tunnel. It is hardened as the only publicly reachable part of the cluster: country allow-list, rate limiting, verified upstream TLS, a restricted pod and network policy, and fail2ban on the host.

[:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/ingress/plex-relay/values.yaml)

**TLS is encrypted on both hops**

| Hop | Certificate | Who manages it |
|---|---|---|
| Client → relay | `plex.<domain>` (Let's Encrypt) | cert-manager (`plex` Certificate in `addons`, reflected into `ingress` as `plex-cert`), terminated by nginx |
| Relay → Plex | `*.<id>.plex.direct` (Let's Encrypt, issued to the Plex server) | Plex renews it itself; nginx verifies it against the system CA bundle |

`plex_direct_id` (global secret in `kubernetes/apps/values.sops.yaml`) is the `<id>` hash in that second certificate. nginx connects to Plex by IP but checks the certificate against `relay.<id>.plex.direct`. Read it from the Plex host with `openssl s_client -connect <hoarder>:32400 </dev/null | openssl x509 -noout -ext subjectAltName`.

The relay also refuses any request without an `X-Plex-Token` (header or query) except `/`, `/identity`, `/web` and CORS preflights, so scanners never reach Plex and their 401s feed fail2ban.

!!! warning "Plex server settings the relay depends on (Settings → Network)"
    - **Secure connections: Required**, so Plex never answers over plain HTTP.
    - **List of IP addresses and networks that are allowed without auth: empty.** Plex sees every relay request as coming from the relay's Tailscale address; if that range is listed here, the token check is skipped for everyone who passes the geo allow-list.

!!! bug "Real client IP not propagated to Tautulli"
    The relay correctly sets `X-Real-IP` and `X-Forwarded-For` headers, but Tautulli still shows the Tailscale IP of `k3s-oci-m3` because it reads IPs from Plex's sessions API — Plex reports the relay IP, not the original client.

    **Attempted (both failed):** Trusting the relay IP in Plex Network settings · Plex "List of IP addresses allowed without auth".

    Root cause: Plex ignores `X-Forwarded-For` for private/Tailscale (`100.x.x.x`) source IPs. References: [Tautulli-Issues#28](https://github.com/Tautulli/Tautulli-Issues/issues/28) · [Plex Forum — X-Forwarded-For ignored for Tailscale IPs](https://forums.plex.tv/t/x-forwarded-for-and-x-real-ip-not-used-when-request-is-coming-from-tailscale-ip-100-x-x-x/898294)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/tautulli.png" class="svc-icon"> Tautulli

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Plex monitoring and analytics. Tracks play history, sends notifications, and provides usage statistics.

[:octicons-book-16: Documentation](https://tautulli.com/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/tautulli/values.yaml)

!!! bug "Client IPs show as relay Tailscale IP"
    See the known issue documented under [plex-relay](#plex-relay) above.

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/kometa.png" class="svc-icon"> Kometa

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Plex metadata and collection automation tool (formerly Plex Meta Manager).

[:octicons-book-16: Documentation](https://kometa.wiki/)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/seerr.png" class="svc-icon"> Seerr

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Media request management. Lets users browse and request movies and TV shows, which are then routed to Radarr/Sonarr.

[:octicons-book-16: Documentation](https://docs.seerr.dev/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/seerr/values.yaml)

---

### <img src="https://raw.githubusercontent.com/hk21x/decide/main/frontend/public/decide-icon-512.png" class="svc-icon"> decide

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Self-hosted swipe-to-match film picker for Plex. Two to four people swipe through the same small deck; a unanimous match crowns tonight's film.

[:octicons-book-16: Documentation](https://github.com/hk21x/decide#readme) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/decide/values.yaml)

---

## Download Automation

All \*arr apps and download clients run inside the PrivoxyVPN network stack.

### PrivoxyVPN

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

VPN gateway and shared network namespace for all downloader and \*arr containers. All traffic from these containers is routed through the VPN.

[:octicons-book-16: Documentation](https://github.com/binhex/arch-privoxyvpn)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/qbittorrent.png" class="svc-icon"> qBittorrent

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker · via PrivoxyVPN</em>

BitTorrent client. Receives download tasks from the \*arr stack and saves completed files to the media library.

[:octicons-book-16: Documentation](https://github.com/qbittorrent/qBittorrent/wiki) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/qbittorrent/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/prowlarr.png" class="svc-icon"> Prowlarr

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker · via PrivoxyVPN</em>

Indexer manager. Centralises and syncs indexer configuration across Sonarr, Radarr, Lidarr, and other \*arr apps.

[:octicons-book-16: Documentation](https://wiki.servarr.com/prowlarr) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/prowlarr/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/sonarr.png" class="svc-icon"> Sonarr

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker · via PrivoxyVPN</em>

TV series collection manager. Monitors RSS feeds, grabs releases automatically, and sends them to qBittorrent.

[:octicons-book-16: Documentation](https://wiki.servarr.com/sonarr) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/sonarr/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/radarr.png" class="svc-icon"> Radarr

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker · via PrivoxyVPN</em>

Movie collection manager.

[:octicons-book-16: Documentation](https://wiki.servarr.com/radarr) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/radarr/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/radarr-4k.png" class="svc-icon"> Radarr 4K

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker · via PrivoxyVPN</em>

Separate Radarr instance dedicated to 4K/UHD movie quality profiles.

[:octicons-book-16: Documentation](https://wiki.servarr.com/radarr) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/radarr-4k/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/lidarr.png" class="svc-icon"> Lidarr

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker · via PrivoxyVPN</em>

Music collection manager. Monitors and automatically grabs music releases.

[:octicons-book-16: Documentation](https://wiki.servarr.com/lidarr) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/lidarr/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/bazarr.png" class="svc-icon"> Bazarr

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker · via PrivoxyVPN</em>

Subtitle manager. Automatically downloads subtitles for movies and TV shows managed by Sonarr/Radarr.

[:octicons-book-16: Documentation](https://wiki.bazarr.media/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/bazarr/values.yaml)

---

## Music

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/navidrome.png" class="svc-icon"> Navidrome

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Personal music streaming server. Subsonic-compatible API, works with DSub, Symfonium, and other mobile clients.

[:octicons-book-16: Documentation](https://www.navidrome.org/docs/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/navidrome/values.yaml)

---

## Transcoding

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/tdarr.png" class="svc-icon"> Tdarr

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Distributed media transcoding and health-check automation. Converts video files to efficient codecs and validates library integrity.

[:octicons-book-16: Documentation](https://docs.tdarr.io/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/tdarr/values.yaml)
