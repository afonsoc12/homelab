# OCI Module

Manages the Oracle Cloud free-tier ARM instance `k3s-oci-m3` (UK Cardiff region) used as a K3s master server connected via Tailscale.

```
terraform/oci/
├── terraform.tf       # Provider config + S3 backend
├── main.tf            # Module composition
├── compute/           # Boot volume + instance (k3s-oci-m3)
├── networking/        # VCN, subnet, internet gateway, route table, security list
└── bastion/           # Break-glass access
```

## `networking`

The security list is default-deny inbound; administration goes over Tailscale. Only the following is allowed in:

| Port | Protocol | Purpose |
|------|----------|---------|
| — | ICMP | Path MTU discovery (type 3) |
| 41641 | UDP | Tailscale direct connections |
| 32400 | TCP | Plex relay |
| 22 | TCP | SSH from inside the subnet only (break-glass Bastion) |

The instance has no network security groups; the security list is the only cloud-side filter, and the host firewall (see [Ansible playbooks](../ansible/playbooks.md)) repeats the same policy.
