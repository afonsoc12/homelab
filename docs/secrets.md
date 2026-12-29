# Secrets Management (SOPS)

All secrets in this repo are encrypted with [SOPS](https://github.com/getsops/sops) and committed as ciphertext. **No plaintext secrets are ever committed.**

## Encryption Key

Encryption is done with an [age](https://github.com/FiloSottile/age) key. The public recipient is in `.sops.yaml`; the **private key is never committed** and lives only on the operator machine and in the cluster.

Set `SOPS_AGE_KEY_FILE` to your private key file to encrypt and decrypt locally. On macOS sops does not look in `~/.config`, so always set it explicitly.

In the cluster the key is the `homelab-sops-age` secret in `addons`, created by the bootstrap Helmfile from the file `SOPS_AGE_KEY_FILE` points at. The ArgoCD repo server mounts it at `/var/run/secrets/homelab-sops-age/homelab.key` and sets `SOPS_AGE_KEY_FILE` to that path.

## Encryption Rules (`.sops.yaml`)

The `.sops.yaml` at the repo root defines which fields are encrypted per file path:

| Path regex | Encrypted fields |
|------------|-----------------|
| `kubernetes/.*.y?ml` | `stringData`, `loadBalancerIP` |
| `terraform/cloudflare/dns/.*\.sops\.yaml` | `name`, `content` (DNS record names and IPs) |
| Everything else | Full file encryption (fallback rule) |

`.sops.yaml` only holds generic rules. Files that need only some keys encrypted (for example the ansible inventory `*.sops.yml` files) carry their own `encrypted_regex`, set with `--encrypted-regex` when the file is encrypted and stored in the file's `sops:` footer. Never add a per-file rule to `.sops.yaml`.

Using `encrypted_regex` means only sensitive fields are encrypted — the rest of the file is readable YAML, which keeps diffs clean and reviewable.

`mac_only_encrypted: true` ensures the SOPS MAC covers only the encrypted values, not the full file.

## Patterns by Tool

=== "Kubernetes"

    ArgoCD apps reference `values.sops.yaml` alongside `values.yaml`. ArgoCD decrypts on the fly using the cluster's SOPS key (injected as a Kubernetes secret during bootstrap).

    ```
    kubernetes/apps/<namespace>/<app>/
    ├── values.yaml          # plain values — readable
    └── values.sops.yaml     # encrypted — only sensitive keys are ciphertext
    ```

    Edit a Kubernetes secret file:
    ```bash
    sops kubernetes/apps/homelab/myapp/values.sops.yaml
    ```

=== "Ansible"

    The `community.sops.sops` vars plugin decrypts inventory secrets automatically at runtime. No manual decryption step needed.

    ```
    ansible/inventory/
    ├── hosts_secrets.sops.yaml          # host IPs, SSH keys
    └── group_vars/k3s_cluster.sops.yml  # cluster token, k3s version
    ```

    Edit:
    ```bash
    sops ansible/inventory/hosts_secrets.sops.yaml
    ```

=== "Terraform"

    The `carlpett/sops` Terraform provider reads `.sops.yaml` files as data sources and exposes their values as Terraform locals.

    ```hcl
    data "sops_file" "secrets" {
      source_file = "secrets.sops.yaml"
      input_type  = "yaml"
    }

    provider "cloudflare" {
      api_token = data.sops_file.secrets.data["api_token"]
    }
    ```

## Common Operations

```bash
# Edit an encrypted file (opens $EDITOR with decrypted content)
sops <file>.sops.yaml

# Encrypt a new file
sops --encrypt --in-place <file>.sops.yaml

# Decrypt to stdout (for inspection)
sops -d <file>.sops.yaml

# Rotate keys (re-encrypt with new key)
sops rotate -i <file>.sops.yaml
```

## Pre-commit Hook (gitleaks)

[gitleaks](https://github.com/gitleaks/gitleaks) runs as a pre-commit hook and blocks any commit that contains secrets (API keys, tokens, private keys, etc.). This acts as a last-resort safety net.

```bash
# Install pre-commit hooks
pre-commit install

# Run manually
pre-commit run gitleaks --all-files
```
