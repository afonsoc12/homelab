---
name: k8s-app
description: Add a new application or service to the homelab cluster. Trigger when the user wants to deploy a new app, add a new service, set up an ingress for an external device, or wire up a new tool to ArgoCD. Covers both k3s apps (full ArgoCD Application) and external services (bare metal, Docker, Unraid) via the external-ingress ApplicationSet.
---

# Adding an App

## k3s app (runs in cluster)

Every app values file must configure: `livenessProbe`/`readinessProbe`/`startupProbe`, and `resources.limits`/`resources.requests` (cpu + memory). If a PVC is needed, size it to the app's actual data footprint (e.g. 50Mi for a SQLite DB + light uploads) — don't default to large sizes; Longhorn volumes can be grown later if needed.

Logging: the app must write its logs to stdout/stderr only, never to files. Alloy collects pod logs into Loki (7-day retention) and only sees what a container prints. If the image logs to a file by default, turn that off with its setting or env var, or point the file at `/dev/stdout`. Check `kubectl logs` shows the app's output before pushing. Last resort only, when an app can log nowhere but a file: enable the chart's `logSidecar` (`logSidecar.enabled: true`, `logSidecar.files: [<path or glob>]`); the files must be on a mounted volume (use an `emptyDir` over its log directory if needed).

1. Create exactly one values file — never both:
   ```
   kubernetes/apps/<namespace>/<app>/values.yaml       # no secrets needed
   kubernetes/apps/<namespace>/<app>/values.sops.yaml  # secrets needed — holds ALL values (config + secrets), not just the secret keys
   ```

2. Create ArgoCD Application:
   ```
   kubernetes/apps/addons/argocd-apps/templates/<namespace>/<app>.yaml
   ```
   Follow the multi-source pattern in existing templates — upstream chart as source 1, this repo as `ref: values` source 2.
   `valueFiles` always includes the global `secrets://../../apps/values.sops.yaml`, plus exactly one per-app file (`../../apps/<namespace>/<app>/values.yaml` or `secrets://../../apps/<namespace>/<app>/values.sops.yaml`) — never both for the same app.
   Version pinning: pin the chart with an exact `targetRevision` (Renovate bumps it) and let the chart's default image follow it. Don't also override `image.repository`/`image.tag` unless the chart's default image is unsuitable; if you must, pin an exact tag (never `latest`) and say why in a comment.

3. Add a bookmark link to `kubernetes/apps/homelab/glance/values.yaml` (`configmap.data."home.yml"` → Homelab page → the relevant bookmarks group). Use `icon: di:<slug>` (dashboard-icons, matches the slug used in `docs/services/*.md`) and the app's actual ingress host as `url`.

4. Add a `### <App>` section to the matching `docs/services/<namespace>.md` (e.g. `docs/services/homelab.md`) — icon, `k3s-cluster · <code><namespace></code>` byline, one-line description, and Documentation + values file links. Match the format of existing entries.

5. Push — ArgoCD auto-syncs within ~3 min.

## External service (bare metal, Docker, Unraid)

1. Add IP to `@kubernetes/apps/values.sops.yaml`:
   - LAN devices → `ips` map
   - Tailscale devices → `ips_tailscale` map
   - Keys use dashes: `rpi-4b`, `wled-kitchen`
   - Dashed keys need `index` syntax in templates: `{{ index .Values.ips "rpi-z2w" }}`

2. Create values file:
   ```
   kubernetes/apps/homelab/external-ingress/<app>/values.yaml
   ```
   Reference existing files (e.g. `@kubernetes/apps/homelab/external-ingress/adguard/values.yaml`) for the shape. Labels use dashes.

3. Add to ApplicationSet generators list in `@kubernetes/apps/addons/argocd-apps/templates/homelab/external-ingress.yaml` — append `- app: <app-name>` to `elements`.

4. Add a bookmark link to `kubernetes/apps/homelab/glance/values.yaml` (same as step 3 for k3s apps above).

## Runbook

Full details: `@docs/runbooks/adding-app.md`

## Sign-in

Follow `.agents/rules/sso-signin.md`: use native OIDC, OAuth or SAML when the app supports it (no proxy in front), then LDAP, then header sign-in behind the proxy, and keep the proxy as the only gate only for apps with no SSO. Local sign-in off and no default admin in every case.
