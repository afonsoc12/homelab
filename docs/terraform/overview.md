# Terraform Overview

Terraform manages Authentik identity configuration, Cloudflare DNS/tunnels, Oracle Cloud compute, AWS services, Backblaze B2 storage, AdGuard Home configuration, database user/grant management, PagerDuty and Healthchecks.io alerting, the Mailjet email account and the Zoho Mail mailbox domain.

## Modules

```
terraform/
├── authentik/     # Identity configuration, flows, providers, policies, and branding
├── adguard/       # AdGuard Home DNS rewrites, filters, and config
├── agentgateway/  # MCP servers behind agentgateway
├── aws/           # AWS services and supporting identity resources
├── cloudflare/    # DNS records, tunnels, WAF, zone settings
├── coder/         # Coder workspace templates
├── healthchecks/  # Healthchecks.io checks
├── mailjet/       # Mailjet senders, the sending key and the DNS values it expects
├── mariadb/       # MariaDB databases, users, and grants
├── oci/           # Oracle Cloud instance (k3s-oci-m3) and networking
├── pagerduty/     # PagerDuty service, escalation policy and integration
├── postgres/      # PostgreSQL databases, users, and grants
├── tailscale/     # Tailnet access policy, DNS and settings
├── zoho/          # The DNS records Zoho Mail expects for the mailbox domain
└── backblaze/     # B2 buckets and scoped application keys
```

### `aws`

Manages AWS services and existing Alexa skill configuration with encrypted settings.
Uses the [AWS provider](https://registry.terraform.io/providers/hashicorp/aws/latest/docs),
and the [REST provider](https://registry.terraform.io/providers/magodo/restful/latest/docs).

### `authentik`

Manages static Authentik configuration using `goauthentik/authentik` (`~> 2026.0`).
Existing object IDs, OAuth client credentials, signing material, MFA setup flows,
account lifecycle flows, access policies, and memberships are retained.

| File | Purpose |
|------|---------|
| `applications.tf`, `mappings.tf` | OAuth2 providers, Uptime Kuma proxy, applications, and claims |
| `flows.tf`, `stages.tf`, `policies.tf`, `policy_bindings.tf` | Login, MFA, account lifecycle, and authorization |
| `notifications.tf`, `system.tf` | Event rules and certificate |
| `outposts.tf` | Proxy outpost configuration |
| `blueprints.tf` | Disable packaged reconciliation except system user attributes |
| `brand.tf` | Brand title, logo and sign-in CSS |
| `secrets.sops.yaml` | Encrypted provider credentials, access-binding IDs, and private configuration with opaque keys |

Terraform owns static administrative settings. Authentik owns groups, group
memberships, user accounts, their metadata, passwords, MFA devices,
sessions, tokens, OAuth grants, event history, its built-in source, generated
outpost accounts/permissions, and packaged system attribute definitions. User and group
resources were forgotten from Terraform state without deleting accounts or groups
or changing memberships. Existing user- and group-specific access bindings reference
encrypted IDs.
Tenant-level configuration is outside this module's ownership.

Use `terraform plan -parallelism=1 -out=change.tfplan` and review the saved plan
before applying. Keep plans, state snapshots, and API inventories outside Git;
they can contain credentials. Existing objects were imported directly into remote
state, and their Terraform addresses were renamed there. The module contains no
import blocks or one-time state-repair declarations.

The cleanup removes unused protocol mappings, obsolete setup/source configuration,
an unused email stage and test application, unreferenced groups, and the unused
Grafana OAuth integration. Retained flows, stages, policies, and mappings use
Homelab names; flow slugs use the `homelab-` prefix. Packaged blueprint controls
remain disabled, except the user-attribute schema, so
removed configuration is not recreated. The embedded outpost retains its
API-enforced system name.

ArgoCD, Mealie, Node-RED, and Uptime Kuma integrations remain. Node-RED uses its
existing OpenID strategy in persistent settings; its consumer configuration still
needs reconciliation with Git. Grafana has no configured OAuth consumer, so its
unused Authentik application/provider are removed.

### `agentgateway`

Manages the MCP servers, the OpenRouter provider and free models, the `free-best` failover model and the playground key behind agentgateway through the portal's API with the
[REST provider](https://registry.terraform.io/providers/magodo/restful/latest/docs). They are stored in the
gateway's Postgres database. No tunnel is needed: Terraform signs in to the portal's Authentik client with the
client credentials grant, using the `agentgateway-terraform` service account. The `authentik` module owns that
account, its app password and its access to the portal app only; the password is copied from its output into
this module's `secrets.sops.yaml`. Apply `authentik` first.

### `adguard`

Manages AdGuard Home running on `rpi-4b` via the [`gmichels/adguard`](https://registry.terraform.io/providers/gmichels/adguard/latest) provider.

| File | Purpose |
|------|---------|
| `config.tf` | Global AdGuard settings (DNS, filtering, stats, query log) |
| `dns_rewrites.tf` | Local DNS rewrites (LAN IPs + OCI public IP for Plex) |
| `filters_deny.tf` | Blocklists |
| `filters_allow.tf` | Allowlists |
| `user_rules.tf` | Custom user rules |
| `secrets.sops.yaml` | Encrypted: host, username, password, domain, OCI public IP |

!!! info "Access lists are managed in the UI"
    Allowed clients, disallowed clients and blocked hosts (Settings, DNS settings, Access settings) are edited in the AdGuard UI. `adguard_config` ignores them, so Terraform never reverts or reports them as drift. Filter lists declared in `filters_*.tf` stay managed here; lists added only in the UI are not in state and are left alone.

!!! note "Known provider bug"
    `gmichels/adguard` v1.7.0 returns unknown values for `tls.*` fields after apply, which taints `adguard_config`. A `lifecycle { ignore_changes = [tls] }` workaround is in place. If the resource becomes tainted, run `terraform untaint adguard_config.main` before applying.

### `mariadb`

Manages MariaDB databases, users, and grants via the [`petoju/mysql`](https://registry.terraform.io/providers/petoju/mysql/latest) provider.

| File | Purpose |
|------|---------|
| `service_databases.tf` | Service databases, users, and grants — add names to `local.service_databases` |
| `mysqld_exporter_user.tf` | Monitoring user (`mysqld_exporter`) with `PROCESS`, `BINLOG MONITOR`, `SELECT` |
| `providers.tf` | MySQL provider config (reads from SOPS) |
| `secrets.sops.yaml` | Encrypted: endpoint, terraform credentials, per-user passwords |

Add a new database by appending its name to `local.service_databases` in `service_databases.tf`.

!!! warning "MariaDB 13 and the provider"
    `petoju/mysql` crashes reading a database without a comment on MariaDB 13. After creating one, run
    ``ALTER DATABASE `<name>` COMMENT 'Managed by Terraform'`` before the next plan.

### `postgres`

Manages PostgreSQL databases, roles, and grants via the [`cyrilgdn/postgresql`](https://registry.terraform.io/providers/cyrilgdn/postgresql/latest) provider.

| File | Purpose |
|------|---------|
| `service_databases.tf` | Service roles, databases, and grants — add names to `local.service_databases` |
| `read_only_users.tf` | Read-only roles (e.g. `grafana`) granted `pg_read_all_data` |
| `providers.tf` | PostgreSQL provider config (reads host:port and credentials from SOPS) |
| `secrets.sops.yaml` | Encrypted: host:port, terraform credentials, per-user passwords |

Add a new service database by appending its name to `local.service_databases` in `service_databases.tf`. Read-only accounts go in `read_only_users.tf`.

### `coder`

Manages the workspace templates of the self-hosted [Coder](https://coder.com/docs) with the
[`coderd` provider](https://registry.terraform.io/providers/coder/coderd/latest/docs). The Coder server itself is
deployed by ArgoCD; this module only owns the templates, so workspaces are created from Coder.

| File | Purpose |
|------|---------|
| `template.tf` | The template resources |
| `template/` | The workspace template files |
| `secrets.sops.yaml` | Encrypted values |

### `tailscale`

Manages the tailnet DNS configuration (split DNS for the internal app names), the access policy and the device tags with the
[Tailscale provider](https://registry.terraform.io/providers/tailscale/tailscale/latest/docs) and an OAuth client.
The policy is default deny: servers are tagged by role (cluster, DNS, IoT, NAS), the owner's account reaches everything, and each
server role reaches only what it needs. It is keyed on tags and login accounts, so renaming a device or changing its address
changes nothing. Tailnet settings, contacts, key expiry and approved routes are managed too, and the client Terraform signs in
with has only the scopes this module needs and is protected from destruction. Tailscale checks the policy's `tests` on every save. Users, device names and addresses, and invitations have no provider resource. New devices need approval; a server enrolled by Ansible is approved in the admin console.

New servers join through Ansible with an OAuth client created here (`enrol_client_secret`). The client can only create keys for the server tags, so a server is tagged as it joins. The tag per host is set in the inventory (`tailscale_tags`), and the secret goes into the Ansible secrets as `tailscale_authkey`.

The internal app names resolve to the ingress (Envoy) LAN address, which the first cluster node advertises over Tailscale. The second node (the exit node) advertises that same address, so the apps stay reachable over the VPN when the first node is off: the second node runs an Envoy pod, and kube-proxy sends the traffic to it. The address is kept in the secrets (`acl_ingress_routes`) and approved for the second node in `settings.tf`; the node advertises it from `ansible/inventory/host_vars/<node>.sops.yml`. Apply Terraform first (approves the route), then run the Ansible `tailscale` tag on that node. Check with `tailscale status --json`: both nodes list the address in `PrimaryRoutes` or `AllowedIPs`.

| File | Purpose |
|------|---------|
| `dns.tf` | MagicDNS and split DNS |
| `acl.tf` | Access policy, SSH rules, policy tests, device tags and the enrolment client |
| `settings.tf` | Tailnet settings, contacts, key expiry, approved routes and the Terraform client |
| `secrets.sops.yaml` | Encrypted: tailnet name, OAuth client credentials, domain, device names per role and the advertised LAN routes |

### `pagerduty` and `healthchecks`

The cluster heartbeat pings a Healthchecks.io check, which notifies Discord,
email and PagerDuty when the pings stop. Each side is its own module.

| Module | Manages | `secrets.sops.yaml` |
|--------|---------|---------------------|
| `pagerduty` | Owner user, contact methods, notification rules, escalation policy, service, Healthchecks.io integration | `token` (REST API key with write access), `service_region`, `user.*`, `contact.*` |
| `healthchecks` | The check, using [`kristofferahl/healthchecksio`](https://registry.terraform.io/providers/kristofferahl/healthchecksio/latest/docs) | `api_key` (read-write key of the `Homelab` project, from its Settings, API Access) |

Notification channels are added in the Healthchecks.io UI, because its API cannot
create them. The PagerDuty channel takes the key from
`terraform output -raw healthchecks_integration_key` in `pagerduty`.

Every object was imported into remote state, so the modules contain no import
blocks. A Healthchecks.io API key belongs to one project, and the API has no project
endpoints, so projects and their keys are managed in the UI.

Not managed, because the providers have no resource for them: PagerDuty
status update notification rules and priorities, and the Healthchecks.io
channels.

The mobile app registers the push contact method. Terraform ignores changes to
its device token, so after reinstalling the app or changing phone, remove the old
entry from state, import the new one and update the token in SOPS.

### `mailjet`

Mailjet is the one place that sends the homelab's email. The module is Mailjet only: it manages the domain's senders and
publishes what other parts need as outputs. It creates no DNS records, and no app reads its state directly.

| Output | Used for |
|--------|----------|
| `smtp_user`, `smtp_password` | The sending key. Copy into SOPS for each app that sends mail (`terraform output -raw smtp_user`). |
| `dns` | The records Mailjet expects for the domain. The `cloudflare` module reads it and creates them. |

The account allows two API keys. The primary one is for Terraform only (`secrets.sops.yaml`) and never goes into an app.
The other, `emails`, is what every app sends with. Keys are created in Mailjet, not by Terraform, because no maintained
provider can manage them. When a key or a DNS value changes, apply `mailjet` first, then `cloudflare`.

### `zoho`

Zoho Mail hosts the mailboxes of the personal domain. No Zoho Mail provider is fit to depend on, so the module talks to
the [Zoho Mail API](https://www.zoho.com/mail/help/api/) with the `restful` provider: it adds the domain, verifies it and
creates and verifies the DKIM key. It creates no DNS records, like `mailjet`: it publishes them as an output, and the
`cloudflare` module reads that and creates them in the personal zone.

| Output | Used for |
|--------|----------|
| `dns` | MX, SPF and DMARC (quarantine), plus the verification and DKIM records once Zoho has issued them. |

`secrets.sops.yaml` holds the data centre (`region`), the domain, the Zoho organization ID (`zoid`) and the credentials of a
Zoho API console Self Client (`client_id`, `client_secret` and a `refresh_token`, from exchanging a grant code with the
`ZohoMail.organization.domains.ALL` scope). The access token is fetched on each run.

Zoho cannot verify what is not yet in DNS, so a new domain is set up in stages, with `-var stage=N` (the default is 3, for the domain that is already set up). After each, apply
`cloudflare` to publish the records:

| Stage | `zoho` does |
|-------|-------------|
| 1 | Adds the domain. Records: MX, SPF, DMARC, verification. |
| 2 | Verifies the domain, enables mail hosting and creates the DKIM key. Adds the DKIM record. |
| 3 (default) | Verifies DKIM, MX and SPF. |

Always apply `zoho` first, then `cloudflare`. A check at the end of the run fails when Zoho has not verified yet.

## Backend

State is stored in an S3-compatible backend (Backblaze B2, `terraform` bucket). The backend config is SOPS-encrypted:

```bash
# backend.sops.tfbackend contains bucket, endpoint, access_key, secret_key
sops -d ../backend.sops.tfbackend > ../.decrypted~backend.sops.tfbackend
terraform init -backend-config=../.decrypted~backend.sops.tfbackend
```

!!! info "Decrypted intermediary"
    The `.decrypted~backend.sops.tfbackend` file is a temporary plaintext copy. It is gitignored (`.decrypted~*` pattern) and must never be committed.

## Providers

| Provider | Version | Purpose |
|----------|---------|---------|
| `carlpett/sops` | `~> 1.1` | Read SOPS-encrypted files as Terraform data sources |
| `goauthentik/authentik` | `~> 2026.0` | Identity configuration, flows, providers, and policies |
| `gmichels/adguard` | `~> 1.7` | AdGuard Home configuration |
| `cloudflare/cloudflare` | `~> 5.0` | Cloudflare resources |
| `oracle/oci` | `8.10.0` | Oracle Cloud Infrastructure resources |
| `Backblaze/b2` | `~> 0.14.0` | Backblaze B2 buckets and application keys |
| `petoju/mysql` | `~> 3.0` | MariaDB databases, users, and grants |
| `cyrilgdn/postgresql` | `~> 1.25` | PostgreSQL databases, roles, and grants |
| `coder/coderd` | `~> 0.0.31` | Coder workspace templates |
| `PagerDuty/pagerduty` | `~> 3.37` | PagerDuty user, service and escalation policy |
| `kristofferahl/healthchecksio` | `~> 2.3` | Healthchecks.io checks |
| `hashicorp/random` | `~> 3.0` | Random password generation |
| `magodo/restful` | `0.26.0` | REST APIs without a provider (agentgateway, Zoho Mail) |

## Running Terraform

```bash
cd terraform/<module>

# Decrypt backend config (required once per session)
sops -d ../backend.sops.tfbackend > ../.decrypted~backend.sops.tfbackend

# Init, plan, apply
terraform init -backend-config=../.decrypted~backend.sops.tfbackend
terraform plan
terraform apply

# Clean up
rm ../.decrypted~backend.sops.tfbackend
```

!!! warning "Never commit `.decrypted~*` files"
    These files contain plaintext secrets. They are gitignored by default, but double-check before committing.
