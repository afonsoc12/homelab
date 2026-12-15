variable "compartment_id" {
  description = "OCI compartment OCID"
  type        = string
}

variable "subnet_id" {
  description = "Subnet the Bastion's private endpoint lives in (the node's subnet)"
  type        = string
}

variable "client_cidr_allow_list" {
  description = "Source networks that may open a session to the Bastion. Sessions also need OCI API credentials and the matching SSH key, so the default is open to make break-glass work from anywhere; narrow it with the bastion_client_cidr_allow_list key in secrets.sops.yaml."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "max_session_ttl_in_seconds" {
  description = "Longest session the Bastion allows (OCI maximum: 3 hours)"
  type        = number
  default     = 10800
}
