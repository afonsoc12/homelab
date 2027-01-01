# DevOps

Self-hosted Git forge, CI/CD automation and remote development environments.

---

## Git Forge & CI/CD

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/forgejo.png" class="svc-icon"> Forgejo

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>devops</code></em>

Self-hosted lightweight Git forge with built-in CI/CD (Forgejo Actions). Supports native OpenID Connect single sign-on. Mirrors the public GitHub-hosted repo and backs Terraform/Ansible pipeline automation, kept isolated from untrusted GitHub PR contributors.

[:octicons-book-16: Documentation](https://forgejo.org/docs/latest/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/devops/forgejo/values.sops.yaml)

---

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/forgejo.png" class="svc-icon"> Forgejo Runner

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>devops</code></em>

Forgejo Actions runners (2 replicas), docker-exec mode via a bundled Docker-in-Docker sidecar. Executes CI workflows for the mirrored repo.

[:octicons-book-16: Documentation](https://forgejo.org/docs/latest/admin/actions/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/devops/forgejo-runners/values.sops.yaml)

---

## Development Environments

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/coder.png" class="svc-icon"> Coder

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>devops</code></em>

Self-hosted remote development environments for AI-assisted coding. Admins only, with single sign-on through Authentik. Each workspace is its own pod. See the [Coder runbook](../runbooks/coder.md).

[:octicons-book-16: Documentation](https://coder.com/docs) &nbsp;·&nbsp; [:octicons-file-code-16: values.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/devops/coder/values.yaml)

---

## Backups

### <img src="https://cdn.jsdelivr.net/gh/homarr-labs/dashboard-icons/png/rclone.png" class="svc-icon"> Terraform State Copy

<em><img src="https://cdn.simpleicons.org/k3s" style="height:1em;vertical-align:middle;margin-right:4px"> k3s-cluster · <code>devops</code></em>

Daily job that copies the Terraform state into an encrypted copy on a cluster volume, which the storage layer then backs up off-site. Replaced files are kept for 30 days. It reports to Healthchecks.io.

[:octicons-book-16: Documentation](https://rclone.org/crypt/) &nbsp;·&nbsp; [:octicons-file-code-16: values.sops.yaml](https://github.com/afonsoc12/homelab/blob/master/kubernetes/apps/devops/tfstate-backup/values.sops.yaml)
