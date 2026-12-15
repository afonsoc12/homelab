# Playbook Reference

All playbooks live in `ansible/playbooks/`. Run them with:

```bash
uv run ansible-playbook ansible/playbooks/<playbook>.yml [--tags <tag>]
```

---

## `k3s-cluster.yml` — Main Cluster Playbook

The primary playbook for managing the k3s-cluster. Runs in plays:

| Play | Hosts | Tags | Description |
|------|-------|------|-------------|
| Update packages | `k3s_cluster` | `update` | `apt upgrade` on all servers |
| Connect to Tailscale | `k3s_cluster` | *(always)* | Enroll / re-enroll servers in Tailscale |
| K3s prerequisites | `k3s_cluster` | *(always)* | System prereqs: inotify, multipath, sysctl |
| Configure multipath | `k3s_cluster` | *(always)* | Longhorn multipath blacklist in `/etc/multipath.conf` |
| Setup K3s nodes | `nodes` | *(always)* | Install K3s agent on worker nodes |
| Bootstrap ArgoCD | `localhost` | `bootstrap` | Runs Helmfile — installs age secret, repo key, ArgoCD, root app |
| Reset cluster | `k3s_cluster` | `reset` | Full uninstall of K3s (destructive — never tagged) |
| Prune unused container images | `k3s_cluster` | `prune` | `k3s crictl rmi --prune -all` — reclaim node disk space |
| Reboot masters | `masters` | `reboot` | Rolling reboot of masters (serial: 1) |
| Reboot nodes | `nodes` | `reboot` | Reboot all agent nodes |
| Upgrade K3s masters | `masters` | `upgrade` | Rolling upgrade (serial: 1) |
| Upgrade K3s nodes | `nodes` | `upgrade` | Upgrade all agent nodes |

### Common invocations

```bash
# Full cluster run (prereqs + tailscale)
uv run ansible-playbook ansible/playbooks/k3s-cluster.yml

# Bootstrap ArgoCD on fresh cluster (see runbook/bootstrap.md)
uv run ansible-playbook ansible/playbooks/k3s-cluster.yml --tags bootstrap

# Update packages only
uv run ansible-playbook ansible/playbooks/k3s-cluster.yml --tags update

# Rolling k3s upgrade (see runbook for full procedure)
uv run ansible-playbook ansible/playbooks/k3s-cluster.yml --tags upgrade

# Rolling reboot of masters only
uv run ansible-playbook ansible/playbooks/k3s-cluster.yml --tags reboot --limit masters

# Prune unused container images to reclaim node disk space
uv run ansible-playbook ansible/playbooks/k3s-cluster.yml --tags prune
```

!!! danger "`--tags reset`"
    The `reset` tag **completely uninstalls K3s** from all servers. It is tagged `never` — it will not run unless explicitly passed with `--tags reset`. Use only for full cluster teardown.

---

## `provision.yml` — Server Provisioning

General-purpose provisioning: package updates and Tailscale for all server types.

| Play | Hosts | Tags |
|------|-------|------|
| Update packages | `all:!unraid` | `update` |
| Connect to Tailscale | `all` | `tailscale` |

```bash
# Provision all servers
uv run ansible-playbook ansible/playbooks/provision.yml

# Tailscale only
uv run ansible-playbook ansible/playbooks/provision.yml --tags tailscale

# Update packages, skip Unraid
uv run ansible-playbook ansible/playbooks/provision.yml --tags update
```

---

## `docker.yml` — Docker Host Management

Manages Docker-based services on `rpi-4b` (which also runs Docker alongside K3s).

```bash
uv run ansible-playbook ansible/playbooks/docker.yml
```

---

## `unraid.yml` — Unraid Docker Host

Deploys Docker Compose stacks and DockerMan XML templates to `hoarder` (targets the host directly, no `--limit` needed). See [`docker_compose` role](overview.md#docker_compose-role) for the stack layout and Unraid template metadata format.

```bash
uv run ansible-playbook ansible/playbooks/unraid.yml
```

## `hyperion.yml` — LED Controller

Manages the Hyperion LED controller on `rpi-z2w-hyperion`.

```bash
uv run ansible-playbook ansible/playbooks/hyperion.yml
```

---

## Ad-hoc Commands

```bash
# Ping all hosts
uv run ansible -m ping all

# Run a command on all k3s servers
uv run ansible k3s_cluster -m command -a "kubectl get nodes"

# Check disk usage on all masters
uv run ansible masters -m command -a "df -h"

# Gather facts from a single host
uv run ansible k3s-m1 -m setup
```

## `firewall.yml` — Host Firewall

Applies the `host_firewall` role: a default-deny inbound firewall (nftables) on every managed host except the NAS. Networks and per-host behaviour come from the inventory (`group_vars/host_firewall*.yml`); changes are rolled out one host at a time and are rolled back automatically if the host stops answering. The packages it needs (nftables, and fail2ban and curl on the Plex relay node) are installed by the `maintenance` role, so run the `update` tag first; the playbook stops before changing anything if one is missing.

```bash
uv run ansible-playbook ansible/playbooks/firewall.yml --limit <host> --check --diff
```
