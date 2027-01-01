# Login for postgres_exporter (kubernetes/apps/databases/postgres-exporter). pg_monitor covers the
# statistics views and database sizes; it cannot read table data.

resource "random_password" "postgres_exporter" {
  length           = 20
  special          = true
  override_special = "!#$%^&*()-_=+|;:,.<>?"
  keepers = {
    user = "postgres_exporter"
  }
}

resource "postgresql_role" "postgres_exporter" {
  name     = "postgres_exporter"
  login    = true
  password = random_password.postgres_exporter.result
  roles    = ["pg_monitor"]
  # Match PostgreSQL's canonical timestamp so refresh does not plan the same update.
  valid_until = "9999-12-31 00:00:00+00"
}
