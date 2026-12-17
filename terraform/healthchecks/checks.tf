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

# Backup checks. Each one expects a ping every day (or week) and goes down when it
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

    # kubernetes/apps/longhorn-system/longhorn-backup-healthcheck: Longhorn cannot ping,
    # so a CronJob checks its backups after each recurring job should have finished.
    "longhorn-daily-backup" = {
      desc     = "Longhorn daily-backup recurring job (checked 07:00, job runs 04:00)"
      schedule = "0 7 * * *"
      grace    = 7200 # 2 hours
    }
    "longhorn-weekly-backup" = {
      desc     = "Longhorn weekly-backup recurring job (checked Sunday 00:30, job runs Saturday 21:30)"
      schedule = "30 0 * * 0"
      grace    = 28800 # 8 hours
    }
  }
}

resource "healthchecksio_check" "backup" {
  for_each = local.backup_checks

  name     = each.key
  slug     = each.key
  desc     = each.value.desc
  schedule = each.value.schedule
  timezone = "UTC"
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
