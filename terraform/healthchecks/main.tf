data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

provider "healthchecksio" {
  api_key = data.sops_file.secrets.data["api_key"]
}
