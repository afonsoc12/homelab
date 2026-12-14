# homelab

GitOps-driven homelab managed with ArgoCD (Kubernetes), Ansible, and Terraform.

## Repository Rules

Read and follow `.agents/rules/privacy.md` and `.agents/rules/worktrees.md` for every task.
Read the following additional rules when working on matching paths:

| Paths | Rules |
|-------|-------|
| `ansible/**` | `.agents/rules/ansible.md` |
| `kubernetes/**` | `.agents/rules/argocd-apps.md` |
| `terraform/authentik/**`, `terraform/cloudflare/**` | `.agents/rules/authentik-access.md` |
| `kubernetes/**`, `terraform/authentik/**` | `.agents/rules/sso-signin.md` |
| `docs/**` | `.agents/rules/docs.md` |
| `**/*.yaml`, `**/*.yml` | `.agents/rules/yaml-extension.md` |

Reusable workflows live in `.agents/skills/`. `AGENTS.md` and `.agents/` are the
canonical sources; `CLAUDE.md` and `.claude` are relative compatibility symlinks.

## Repo Layout

```
kubernetes/       # Kubernetes manifests (GitOps via ArgoCD)
  apps/
    addons/argocd-apps/templates/<ns>/  # ArgoCD Application CRDs (one .yaml per app)
    <namespace>/<app>/                  # App Helm values (values.yaml / values.sops.yaml)
  charts/         # Ad-hoc Kubernetes resource charts
ansible/          # k3s cluster provisioning and server management
terraform/        # Cloudflare, OCI, Backblaze B2
docs/             # Full documentation (see below)
```

## Secrets

All secrets are SOPS-encrypted. **Never commit plaintext secrets.** Use skill `/sops` to manage secrets (files that end with `*.sops.ext`)

- Ansible: `community.sops.sops` vars plugin — `inventory/hosts_secrets.sops.yaml`
- Terraform: `carlpett/sops` provider — `secrets.sops.yaml` per module; `backend.sops.tfbackend`
- Kubernetes: ArgoCD references `values.sops.yaml` alongside plain `values.yaml`

See @docs/secrets.md for full details.

## Documentation

Detailed docs live under `docs/`. Keep them up to date when changing the areas they cover. Also, use the following files if you need further context.

| Topic | Doc |
|-------|-----|
| Architecture & servers | @docs/architecture/overview.md, @docs/architecture/servers.md, @docs/architecture/networking.md |
| Kubernetes namespaces | @docs/kubernetes/namespaces.md |
| ArgoCD setup | @docs/kubernetes/argocd.md |
| Ansible setup & commands | @docs/ansible/overview.md |
| Ansible playbooks | @docs/ansible/playbooks.md |
| Terraform modules & commands | @docs/terraform/overview.md |
| All services | @docs/services/ |
| Runbooks (adding app, adding server, k3s upgrade) | @docs/runbooks/ |

## Quick Commands

### Ansible
**Must run from `ansible/` directory.**
```bash
cd ansible
uv sync                                              # install deps
uv run ansible-playbook playbooks/k3s-cluster.yml
uv run ansible-lint

# Install galaxy roles (go to ~/.ansible/roles, not the repo)
uv run ansible-galaxy role install -r requirements.yml
```
→ Full details: @docs/ansible/overview.md

### Terraform
**Must run from `terraform/<module>` directory.**
```bash
cd terraform/<module>
sops -d ../backend.sops.tfbackend > ../.decrypted~backend.sops.tfbackend
terraform init -backend-config=../.decrypted~backend.sops.tfbackend
terraform plan && terraform apply
```
→ Full details: @docs/terraform/overview.md

### Kubernetes / ArgoCD
Use skill `/k8s-app` to add new services.

Push to `master` — ArgoCD auto-syncs. To force:
```bash
# Render a chart locally with decrypted SOPS values
helm secrets template <release> <chart> \
  -f kubernetes/apps/values.sops.yaml \
  -f kubernetes/apps/<namespace>/<app>/values.sops.yaml
```
→ Adding a new app: @docs/runbooks/adding-app.md
