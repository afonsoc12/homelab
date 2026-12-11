resource "pagerduty_escalation_policy" "default" {
  name        = "Default"
  description = ""
  num_loops   = 0

  rule {
    escalation_delay_in_minutes = 30

    target {
      type = "user_reference"
      id   = pagerduty_user.owner.id
    }
  }
}

resource "pagerduty_service" "k3s_cluster" {
  name                    = "k3s-cluster"
  description             = "Checks if the k3s-cluster is operational"
  escalation_policy       = pagerduty_escalation_policy.default.id
  alert_creation          = "create_alerts_and_incidents"
  acknowledgement_timeout = "null"
  auto_resolve_timeout    = "null"

  incident_urgency_rule {
    type    = "constant"
    urgency = "high"
  }

  lifecycle {
    prevent_destroy = true
  }
}

# Receives the Healthchecks.io notifications
resource "pagerduty_service_integration" "healthchecksio" {
  name    = "k3s-cluster - Healthchecks.io"
  service = pagerduty_service.k3s_cluster.id
  vendor  = "PAW96FC"

  # Replacing it rotates the key that Healthchecks.io holds
  lifecycle {
    prevent_destroy = true
  }
}
