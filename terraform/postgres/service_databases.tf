locals {
  # Add names here — a role and database with the same name is created automatically
  service_databases = toset([
    "agentgateway",
    "airflow",
    "airflow_data",
    "authentik",
    "bambuddy",
    "coder",
    "cookistash",
    "forgejo",
    "invoiceshelf",
    "mealie",
    "octo_track",
    "paperless",
    "spliit",
    "sure",
    "vaultwarden",
  ])

  # Services whose password is already in their own encrypted values file
  fixed_passwords = {
    agentgateway = regex("://[^:]+:([^@]+)@", yamldecode(data.sops_file.agentgateway.raw).secret.stringData["DATABASE_URL"])[0]
    sure         = yamldecode(data.sops_file.sure.raw).secret.stringData["POSTGRES_PASSWORD"]
    invoiceshelf = yamldecode(data.sops_file.invoiceshelf.raw).secret.stringData["DB_PASSWORD"]
    vaultwarden  = regex("://[^:]+:([^@]+)@", yamldecode(data.sops_file.vaultwarden.raw).secret.stringData["DATABASE_URL"])[0]
  }
}

data "sops_file" "vaultwarden" {
  source_file = "../../kubernetes/apps/homelab/vaultwarden/values.sops.yaml"
  input_type  = "yaml"
}

data "sops_file" "agentgateway" {
  source_file = "../../kubernetes/apps/ai/agentgateway/values.sops.yaml"
  input_type  = "yaml"
}

data "sops_file" "sure" {
  source_file = "../../kubernetes/apps/homelab/sure/values.sops.yaml"
  input_type  = "yaml"
}

data "sops_file" "invoiceshelf" {
  source_file = "../../kubernetes/apps/freelance/invoiceshelf/values.sops.yaml"
  input_type  = "yaml"
}

# ----- Passwords -----

resource "random_password" "this" {
  for_each         = local.service_databases
  length           = 20
  special          = true
  override_special = "!#$%^&*()-_=+|;:,.<>?"
  keepers = {
    user = each.key
  }
}

# ----- Roles (users) -----

resource "postgresql_role" "this" {
  for_each = local.service_databases
  name     = each.key
  login    = true
  password = lookup(local.fixed_passwords, each.key, random_password.this[each.key].result)
  # Match PostgreSQL's canonical timestamp so refresh does not plan the same update.
  valid_until = "9999-12-31 00:00:00+00"
}

# ----- Databases -----

resource "postgresql_database" "this" {
  for_each = local.service_databases
  name     = each.key
  owner    = postgresql_role.this[each.key].name

  lifecycle {
    prevent_destroy = true
  }
}

# ----- Grants -----

resource "postgresql_grant" "this" {
  for_each    = local.service_databases
  role        = postgresql_role.this[each.key].name
  database    = postgresql_database.this[each.key].name
  object_type = "database"
  privileges  = ["ALL"]
}
