# agentgateway

Manages the MCP servers, the OpenRouter LLM provider and its free models, a `free-best` failover model and the portal playground's virtual key behind agentgateway through the portal's API. They are stored in the
gateway's Postgres database (`terraform/postgres`). Login, listeners and the secrets stay in
`kubernetes/apps/ai/agentgateway/values.sops.yaml`.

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

## LLM (`llm.tf`)

- `openrouter` provider and the free models (`openrouter_free_models`). The OpenRouter key is never in
  Terraform: the provider reads `$OPENROUTER_API_KEY` from the gateway pod's environment.
- `free-best`: a virtual model that fails over between the free models, since the free tier often
  answers 429 when a model is overloaded.
- A virtual API key for the portal's Chat Playground (raw, so the playground can pre-fill it; it is
  separate from the key Claude Code and Home Assistant use). Its value is in the encrypted state.
- The local `deepseek-r1-1.5b` model and the client key stay in the gateway's config file. A model
  cannot be defined in both places (the API returns 409).

First rollout, or when moving a model from the config file into Terraform: merge the config change,
restart the gateway (`kubectl -n ai rollout restart deploy/agentgateway`), then apply.
