# Backblaze Module

Manages B2 buckets and scoped application keys. Bucket names are SOPS-encrypted; lifecycle config flags (`encryption`, `file_lock`) are plaintext in `secrets.sops.yaml`.

```
terraform/backblaze/
├── terraform.tf       # Provider config + S3 backend
├── main.tf            # Buckets + application keys
└── buckets/           # Reusable bucket submodule
```

## Buckets

| Bucket | Encryption | Object Lock | Used by |
|--------|-----------|-------------|---------|
| `longhorn` | Disabled | No | Longhorn backups |
| `terraform` | SSE-B2 | Yes | Terraform state backend |
| `backups` | SSE-B2 | No | Host-level backups, such as k3s etcd snapshots |

!!! warning "Keep real bucket names out of the repo"
    Use the logical key (`backups`), never the B2 bucket name, in docs, comments, issues and chat. The real names live only in `secrets.sops.yaml`.

## `backups` bucket layout

One bucket holds backups from every host that cannot use a dedicated bucket. Objects are laid out as:

```
<bucket>/<hostname>/<what>/...
```

| Path | Written by |
|------|-----------|
| `<hostname>/etcd/` | k3s etcd snapshots, one folder per server node |

To back up something else, add a row here and use the same shape: the host that owns the data, then a short name for what it is (for example `<hostname>/appdata`). Give each writer its own application key, scoped to its `<hostname>/` prefix and nothing else.

## Version retention

B2 buckets are always versioned: deleting or overwriting a file only hides it, and the hidden version
is billed until a lifecycle rule removes it. The module sets `days_from_hiding_to_deleting` from
`version_retention_days` (default 30). Override it per bucket in `local.version_retention_days` in
`main.tf`.

| Bucket | Retention | Why |
|--------|-----------|-----|
| `longhorn` | 1 day | Longhorn prunes backup blocks constantly and never restores from old versions |
| `terraform` | 30 days (default) | Old state versions are worth keeping |

## Application Keys

The scoped application key (`longhorn`) are managed as Terraform resources. To rotate:

```bash
terraform apply -replace=b2_application_key.longhorn
terraform output -raw longhorn_application_key

```
