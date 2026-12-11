locals {
  # Add names here — a role and database with the same name is created automatically
  service_databases = toset([
    "agentgateway",
    "airflow",
    "airflow_data",
    "authentik",
    "bambuddy",
    "cookistash",
    "forgejo",
    "ghostfolio",
    "mealie",
    "octo_track",
    "paperless",
    "spliit",
  ])

  # Services whose password is already in their own encrypted values file
  fixed_passwords = {
    agentgateway = regex("://[^:]+:([^@]+)@", yamldecode(
      yamldecode(data.sops_file.agentgateway.raw).extraSecrets[0].stringData["config.yaml"]
    ).config.database.url)[0]
  }
}

data "sops_file" "agentgateway" {
  source_file = "../../kubernetes/apps/homelab/agentgateway/values.sops.yaml"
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
