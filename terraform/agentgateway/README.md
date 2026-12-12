# agentgateway

Manages the MCP servers behind agentgateway through the portal's API. They are stored in the
gateway's Postgres database (`terraform/postgres`). Login, listeners and the secrets stay in
`kubernetes/apps/homelab/agentgateway/values.sops.yaml`.

No tunnel is needed. The portal accepts a bearer token from its Authentik client, so Terraform
signs in as the service account `agentgateway-terraform` with the client credentials grant. The account,
its app password and its access to the portal app are defined in `terraform/authentik/agentgateway.tf`.
The account name and the app password are in `secrets.sops.yaml`; after rotating the token in
`authentik`, copy `terraform output -raw agentgateway_terraform_token` there.

```bash
terraform init -backend-config=../.decrypted~backend.sops.tfbackend
terraform plan
```

Servers added in the portal are left alone. Change the ones defined here in Terraform,
not in the portal, or the next apply reverts them.
