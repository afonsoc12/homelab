# agentgateway

Manages the MCP servers behind agentgateway through its admin API. They are stored in the
gateway's Postgres database (`terraform/postgres`). Login, listeners and the database
connection stay in `kubernetes/apps/homelab/agentgateway/values.sops.yaml`.

The admin API is not reachable over the network, so open a tunnel first:

```bash
kubectl -n homelab port-forward deploy/agentgateway 15000:15000
terraform init -backend-config=../.decrypted~backend.sops.tfbackend
terraform plan
```

Servers added in the portal are left alone. Change the ones defined here in Terraform,
not in the portal, or the next apply reverts them.
