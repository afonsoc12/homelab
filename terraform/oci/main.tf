locals {
  compartment_id = data.sops_file.secrets.data["tenancy_ocid"]
}

module "networking" {
  source = "./networking"

  compartment_id      = local.compartment_id
  availability_domain = var.availability_domain
}

module "compute" {
  source = "./compute"

  compartment_id      = local.compartment_id
  availability_domain = var.availability_domain
  subnet_id           = module.networking.subnet_id
}

module "bastion" {
  source = "./bastion"

  compartment_id = local.compartment_id
  subnet_id      = module.networking.subnet_id
  # Optional: narrow who can open sessions (encrypted in secrets.sops.yaml, e.g. a list of CIDRs).
  client_cidr_allow_list = try(jsondecode(data.sops_file.secrets.data["bastion_client_cidr_allow_list"]), ["0.0.0.0/0"])
}
