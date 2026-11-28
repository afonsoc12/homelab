# Read-only role for the wall-et dashboard.
# Scope: CONNECT on airflow_data, USAGE on schema trading212, SELECT on its
# tables and sequences (existing and future). No other privileges, no role
# memberships.

locals {
  wall_et_database = "airflow_data"
  wall_et_schema   = "trading212"
}

resource "random_password" "wall_et_ro" {
  length           = 20
  special          = true
  override_special = "!#$%^&*()-_=+|;:,.<>?"
  keepers = {
    user = "wall_et_ro"
  }
}

resource "postgresql_role" "wall_et_ro" {
  name     = "wall_et_ro"
  login    = true
  password = random_password.wall_et_ro.result
}

resource "postgresql_grant" "wall_et_ro_connect" {
  role        = postgresql_role.wall_et_ro.name
  database    = postgresql_database.this[local.wall_et_database].name
  object_type = "database"
  privileges  = ["CONNECT"]
}

resource "postgresql_grant" "wall_et_ro_schema_usage" {
  role        = postgresql_role.wall_et_ro.name
  database    = postgresql_database.this[local.wall_et_database].name
  schema      = local.wall_et_schema
  object_type = "schema"
  privileges  = ["USAGE"]
}

resource "postgresql_grant" "wall_et_ro_tables" {
  role        = postgresql_role.wall_et_ro.name
  database    = postgresql_database.this[local.wall_et_database].name
  schema      = local.wall_et_schema
  object_type = "table"
  privileges  = ["SELECT"]
}

resource "postgresql_grant" "wall_et_ro_sequences" {
  role        = postgresql_role.wall_et_ro.name
  database    = postgresql_database.this[local.wall_et_database].name
  schema      = local.wall_et_schema
  object_type = "sequence"
  privileges  = ["SELECT"]
}

# Future tables and sequences created by the airflow_data owner role.
resource "postgresql_default_privileges" "wall_et_ro_tables" {
  role        = postgresql_role.wall_et_ro.name
  database    = postgresql_database.this[local.wall_et_database].name
  schema      = local.wall_et_schema
  owner       = postgresql_role.this["airflow_data"].name
  object_type = "table"
  privileges  = ["SELECT"]
}

resource "postgresql_default_privileges" "wall_et_ro_sequences" {
  role        = postgresql_role.wall_et_ro.name
  database    = postgresql_database.this[local.wall_et_database].name
  schema      = local.wall_et_schema
  owner       = postgresql_role.this["airflow_data"].name
  object_type = "sequence"
  privileges  = ["SELECT"]
}
