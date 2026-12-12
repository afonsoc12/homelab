data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

provider "pagerduty" {
  token          = data.sops_file.secrets.data["token"]
  service_region = data.sops_file.secrets.data["service_region"]
}
