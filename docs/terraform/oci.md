# OCI Module

Manages the Oracle Cloud free-tier ARM instance `k3s-oci-m3` (UK Cardiff region) used as a K3s master server connected via Tailscale.

```
terraform/oci/
├── terraform.tf       # Provider config + S3 backend
├── main.tf            # Module composition
├── compute/           # Boot volume + instance (k3s-oci-m3)
└── networking/        # VCN, subnet, internet gateway, route table, and a security list that is default-deny inbound. SSH is not exposed; administration goes over Tailscale. Only the following is allowed in:

| Port | Protocol | Purpose |
|------|----------|---------|
| — | ICMP | Path MTU discovery (type 3) |
| 41641 | UDP | Tailscale direct connections |
| 32400 | TCP | Plex relay |

The instance has no network security groups; the security list is the only cloud-side filter, and the host firewall (see [Ansible playbooks](../ansible/playbooks.md)) repeats the same policy.
