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
