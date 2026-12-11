data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

# The gateway's admin API has no login and only listens on the pod's localhost.
# Open a tunnel before running Terraform (see README.md).
provider "restful" {
  base_url = var.admin_url
}

variable "admin_url" {
  description = "agentgateway admin API, reached through a port-forward"
  type        = string
  default     = "http://localhost:15000"
}
