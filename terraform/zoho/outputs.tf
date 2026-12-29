# Read by the cloudflare module (terraform/cloudflare/main.tf), which creates the records. Names are relative to the zone.
output "dns" {
  description = "The DNS records Zoho Mail expects for the domain"
  value       = local.records
  sensitive   = true
}
