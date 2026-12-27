# Productivity & Finance

Self-hosted apps for personal, household, and financial use.

---

## Productivity

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/bambu-lab.png" class="svc-icon"> Bambuddy

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Bambu Lab 3D printer management. Monitors print jobs, camera feed, and printer status over the local network.

[:octicons-book-16: Documentation](https://wiki.bambuddy.cool/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/bambuddy/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/paperless-ngx.png" class="svc-icon"> Paperless-ngx

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Document management system. OCRs, tags, and indexes scanned documents. Supports linking existing accounts to an OpenID Connect sign-in.

[:octicons-book-16: Documentation](https://docs.paperless-ngx.com/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/paperless/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/sure.png" class="svc-icon"> Sure

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Personal finance and net worth tracker.

[:octicons-book-16: Documentation](https://sure.am/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/sure/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/mealie.png" class="svc-icon"> Mealie

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Recipe manager and meal planner. Supports import from any URL, nutritional data, and shopping list generation.

[:octicons-book-16: Documentation](https://docs.mealie.io/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/mealie/values.sops.yaml)

---

### <img src="https://raw.githubusercontent.com/afonsoc12/cookistash/master/cookistash/cookidoo/static/cookidoo/img/icon.png" class="svc-icon"> Cookistash

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

🥘 Stash your Cookidoo recipes and sync them to Mealie

[:octicons-book-16: Documentation](https://github.com/afonsoc12/cookistash) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/cookistash/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/freshrss.png" class="svc-icon"> FreshRSS

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Self-hosted RSS aggregator. Consolidates feeds from blogs, news sites, and podcasts into a single interface.

[:octicons-book-16: Documentation](https://freshrss.github.io/FreshRSS/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/freshrss/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/glance.png" class="svc-icon"> Glance

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Personalised dashboard. Shows RSS feeds, weather, stocks, server stats, and other widgets in a single-page layout.

[:octicons-book-16: Documentation](https://github.com/glanceapp/glance) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/glance/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/wallabag.png" class="svc-icon"> Wallabag

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Read-it-later service. Saves articles for offline reading, strips ads, and syncs with mobile apps.

[:octicons-book-16: Documentation](https://doc.wallabag.org/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/wallabag/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/bentopdf.png" class="svc-icon"> BentoPDF

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Self-hosted PDF toolbox. Merge, split, compress, convert, rotate, and watermark PDFs without sending files to third-party services.

[:octicons-book-16: Documentation](https://github.com/Alamino/BentoPDF) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/bentopdf/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/changedetection.png" class="svc-icon"> ChangeDetection

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Monitors web pages for changes and sends notifications. Used for tracking price changes, availability alerts, and content updates.

[:octicons-book-16: Documentation](https://changedetection.io/docs/) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/changedetection/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/docuseal.png" class="svc-icon"> Docuseal

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Self-hosted document signing platform. Creates, distributes, and collects signatures on PDF forms.

[:octicons-book-16: Documentation](https://www.docuseal.co/docs) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/docuseal/values.yaml)

---

### <img src="https://raw.githubusercontent.com/javedh-dev/tracktor/main/static/logo.svg" class="svc-icon"> Tracktor

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Vehicle tracking and maintenance management. Tracks fuel-ups, service history, and vehicle documents.

[:octicons-book-16: Documentation](https://tracktor.bytedge.in) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/tracktor/values.sops.yaml)

---

## Finance

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/firefly-iii.png" class="svc-icon"> Firefly III

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Personal finance manager. Tracks income, expenses, and budgets with full double-entry bookkeeping.

Supports an additional access layer with [Cloudflare Access](https://developers.cloudflare.com/cloudflare-one/access-controls/) and [Authentik SSO](https://integrations.goauthentik.io/security/cloudflare-access/).

[:octicons-book-16: Documentation](https://docs.firefly-iii.org/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/firefly/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/selfhst/icons/png/spliit.png" class="svc-icon"> Spliit

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Bill-splitting app for shared expenses among friends and groups. No login required to use a group.

[:octicons-book-16: Documentation](https://spliit.app/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/spliit/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/wordpress.png" class="svc-icon"> Wedding Site

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Personal wedding website. Self-hosted static site for RSVP and event information with wordpress.

[:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/wedding-site/values.yaml)

---

## Books & Reading

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/calibre-web.png" class="svc-icon"> Calibre Web

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Web interface for a Calibre e-book library. Browse, read, and download books from any browser or e-reader.

[:octicons-book-16: Documentation](https://github.com/janeczku/calibre-web) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/calibre-web/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/calibre.png" class="svc-icon"> Calibre

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Desktop e-book management server (library editing, format conversion). Manual/on-demand only — not set to auto-start, use alongside Calibre Web for browsing.

[:octicons-book-16: Documentation](https://calibre-ebook.com/)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/bookstack.png" class="svc-icon"> BookLore

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Self-hosted e-book and reading library service.

[:octicons-book-16: Documentation](https://github.com/adityachandelgit/booklore) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/booklore/values.yaml)

---

## NAS & Files

Tools for storage management and filesystem operations on `hoarder`.

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" class="svc-icon"> Unraid

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Unraid</em>

Operating system and management UI for the `hoarder` NAS. Manages storage arrays, Docker containers, VMs, and user shares.

[:octicons-book-16: Documentation](https://docs.unraid.net/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/unraid/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/portainer.png" class="svc-icon"> Portainer

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Docker management UI — container/image/volume inspection alongside the Unraid GUI's own Docker tab.

[:octicons-book-16: Documentation](https://docs.portainer.io/)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/kopia.png" class="svc-icon"> Kopia

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Backup and snapshot tool. Creates encrypted, deduplicated backups to Backblaze B2 and local repositories. Manual/on-demand only — not set to auto-start.

[:octicons-book-16: Documentation](https://kopia.io/docs/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/kopia/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/krusader.png" class="svc-icon"> Krusader

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Dual-pane file manager used for direct filesystem operations on the NAS.

[:octicons-book-16: Documentation](https://krusader.org/) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/krusader/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/scrutiny.png" class="svc-icon"> Scrutiny

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Disk S.M.A.R.T. monitoring dashboard with historical metrics and alerts.

[:octicons-book-16: Documentation](https://github.com/AnalogJ/scrutiny) &nbsp;·&nbsp; [:octicons-file-code-16: ingress](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/external-ingress/scrutiny/values.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/vaultwarden.png" class="svc-icon"> Vaultwarden

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/k3s.png" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>homelab</code></em>

Password manager compatible with the Bitwarden apps, reachable on the LAN and VPN only. Sign-in is through Authentik only; each person's master password decrypts their own vault. The admin panel is off. Data is in the shared Postgres; attachments and the signing key are on a volume.

[:octicons-book-16: Documentation](https://github.com/dani-garcia/vaultwarden/wiki) &nbsp;·&nbsp; [:octicons-file-code-16: values](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/homelab/vaultwarden/values.sops.yaml)

---

### <img src="https://cdn.simpleicons.org/git" class="svc-icon"> Ghorg

<em><img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/unraid.png" style="height:1em;vertical-align:middle;margin-right:4px"> hoarder · Docker</em>

Bulk Git repository cloning and synchronization tool. Mirrors GitHub organisations to the NAS.

[:octicons-book-16: Documentation](https://github.com/gabrie30/ghorg)
