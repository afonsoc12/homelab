output "healthchecksio_integration_key" {
  description = "Key for the PagerDuty integration in Healthchecks.io"
  value       = pagerduty_service_integration.healthchecksio.integration_key
  sensitive   = true
}
