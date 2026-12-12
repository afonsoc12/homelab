data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

# Shared values: the domain and the Authentik host
data "sops_file" "platform" {
  source_file = "../../kubernetes/apps/values.sops.yaml"
  input_type  = "yaml"
}

# The gateway's own values hold the portal's Authentik client secret
data "sops_file" "gateway" {
  source_file = "../../kubernetes/apps/homelab/agentgateway/values.sops.yaml"
  input_type  = "yaml"
}

locals {
  domain    = yamldecode(data.sops_file.platform.raw).domain
  authentik = yamldecode(data.sops_file.platform.raw).authentik.url
}

# The portal API accepts a bearer token from the portal's Authentik client. The
# service account agentgateway-terraform (managed in terraform/authentik, access to the
# portal app only) trades its app password for one with the client credentials grant.
provider "restful" {
  base_url = coalesce(var.admin_url, "https://mcp.local.${local.domain}")

  security = {
    oauth2 = {
      client_credentials = {
        client_id     = "agentgateway-ui"
        client_secret = yamldecode(data.sops_file.gateway.raw).secret.stringData["UI_CLIENT_SECRET"]
        token_url     = "https://${local.authentik}/application/o/token/"
        endpoint_params = {
          username = [data.sops_file.secrets.data["authentik_service_user"]]
          password = [data.sops_file.secrets.data["authentik_service_token"]]
        }
      }
    }
  }
}

variable "admin_url" {
  description = "Override the gateway URL (debugging only)"
  type        = string
  default     = null
}
