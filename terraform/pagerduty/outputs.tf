output "healthchecks_integration_key" {
  description = "Key for the PagerDuty integration in Healthchecks.io"
  value       = pagerduty_service_integration.healthchecks.integration_key
  sensitive   = true
}
