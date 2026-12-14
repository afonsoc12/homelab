# Manages Coder's workspace templates through its API. Applied from a machine that can reach Coder
# (the LAN or the tailnet) and the cluster (kubeconfig), not by ArgoCD.
#   secrets.sops.yaml: token  (a Coder API token), owners  (comma-separated GitHub owners for the template)
data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

data "sops_file" "global" {
  source_file = "../../kubernetes/apps/values.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

locals {
  coder_host = "coder.local.${data.sops_file.global.data["domain"]}"
}

provider "coderd" {
  url   = "https://${local.coder_host}"
  token = data.sops_file.secrets.data["token"]
}
