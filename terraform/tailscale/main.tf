data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

# OAuth client created in the Tailscale admin console (Settings, Trust credentials).
# secrets.sops.yaml keys: tailnet, oauth_client_id, oauth_client_secret.
provider "tailscale" {
  tailnet             = data.sops_file.secrets.data["tailnet"]
  oauth_client_id     = data.sops_file.secrets.data["oauth_client_id"]
  oauth_client_secret = data.sops_file.secrets.data["oauth_client_secret"]
}
