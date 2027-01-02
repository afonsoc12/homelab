# Channels (integrations) cannot be created through the API. Add them in the
# Healthchecks.io UI; they are only looked up here.
data "healthchecksio_channel" "this" {
  for_each = toset(["discord", "email", "pd"])

  kind = each.key
}

# Pinged by kubernetes/apps/monitoring/cluster-heartbeat through its slug.
# Import the existing check before the first apply: a second check with the same
# slug would break the pings.
resource "healthchecksio_check" "k3s_cluster" {
  name     = "k3s-cluster"
  slug     = "k3s-cluster"
  desc     = "Checks if the k3s-cluster is operational"
  schedule = "* * * * *"
  timezone = "UTC"
  grace    = 900 # seconds

  # Sorted to match the order the API returns
  channels = sort([for channel in data.healthchecksio_channel.this : channel.id])

  lifecycle {
    prevent_destroy = true

    # The provider returns an empty ID, not an error, for a missing channel
    precondition {
      condition     = alltrue([for channel in data.healthchecksio_channel.this : try(length(channel.id) > 0, false)])
      error_message = "A Discord, email or PagerDuty channel is missing in Healthchecks.io."
    }
  }
}

# Dead man's switch of the alerting stack: Alertmanager pings it every 2 to 3 minutes, so it goes down
# within 10 minutes of Prometheus or Alertmanager stopping. Its ping URL (output alerting_ping_url) goes in
# kubernetes/apps/monitoring/prometheus-stack/values.sops.yaml.
resource "healthchecksio_check" "alerting" {
  name    = "alerting"
  slug    = "alerting"
  desc    = "Checks if Prometheus and Alertmanager are working"
  timeout = 240 # seconds without a ping before it is late
  grace   = 60

  # Sorted to match the order the API returns
  channels = sort([for channel in data.healthchecksio_channel.this : channel.id])

  lifecycle {
    prevent_destroy = true

    # The provider returns an empty ID, not an error, for a missing channel
    precondition {
      condition     = alltrue([for channel in data.healthchecksio_channel.this : try(length(channel.id) > 0, false)])
      error_message = "A Discord, email or PagerDuty channel is missing in Healthchecks.io."
    }
  }
}

output "alerting_ping_url" {
  value     = healthchecksio_check.alerting.ping_url
  sensitive = true
}

# Database backup checks. Each one expects a daily ping and goes down when it
# is missing, or as soon as the job reports a failure. Grace is counted from the NEXT
# expected ping, not the last one, so it is kept short: a missed daily run alerts
# about a day after the last good one, not two. They notify Discord and
# email only, not PagerDuty.
locals {
  backup_channels = sort([for kind in ["discord", "email"] : data.healthchecksio_channel.this[kind].id])

  backup_checks = {
    # kubernetes/apps/databases/*: the backup CronJob pings /start, then its exit code.
    "postgres-backup" = {
      desc     = "Daily PostgreSQL dump (databases/postgres-backup)"
      schedule = "0 3 * * *"
      grace    = 7200 # 2 hours
    }
    "mariadb-backup" = {
      desc     = "Daily MariaDB dump (databases/mariadb-backup)"
      schedule = "0 3 * * *"
      grace    = 7200 # 2 hours
    }
    # kubernetes/apps/devops/tfstate-backup: pings /start, then success, or /fail.
    "tfstate-backup" = {
      desc     = "Daily encrypted copy of the Terraform state (devops/tfstate-backup)"
      schedule = "30 2 * * *"
      grace    = 7200 # 2 hours
    }
    # The NAS's Appdata Backup plugin: its hook script (ansible, docker_compose role) pings /start, then
    # success, or /fail. The schedule is in the server's time zone.
    "appdata-backup" = {
      desc     = "Weekly appdata and flash backup (hoarder)"
      schedule = "0 22 * * 5"
      timezone = "Europe/London"
      grace    = 21600 # 6 hours
    }
  }
}

resource "healthchecksio_check" "backup" {
  for_each = local.backup_checks

  name     = each.key
  slug     = each.key
  desc     = each.value.desc
  schedule = each.value.schedule
  timezone = lookup(each.value, "timezone", "UTC")
  grace    = each.value.grace
  channels = local.backup_channels

  lifecycle {
    prevent_destroy = true

    # The provider returns an empty ID, not an error, for a missing channel
    precondition {
      condition     = alltrue([for kind in ["discord", "email"] : try(length(data.healthchecksio_channel.this[kind].id) > 0, false)])
      error_message = "A Discord or email channel is missing in Healthchecks.io."
    }
  }
}

# Goes in ansible/inventory/group_vars/unraid.sops.yml.
output "appdata_backup_ping_url" {
  value     = healthchecksio_check.backup["appdata-backup"].ping_url
  sensitive = true
}
