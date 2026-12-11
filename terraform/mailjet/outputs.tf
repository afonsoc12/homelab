output "smtp_user" {
  description = "SMTP username (the emails API key) for every app that sends mail (copy into SOPS)"
  value       = local.sending.APIKey
  sensitive   = true
}

output "smtp_password" {
  description = "SMTP password (the emails API secret) for every app that sends mail (copy into SOPS)"
  value       = local.sending.SecretKey
  sensitive   = true
}

# Read by the cloudflare module (terraform/cloudflare/main.tf), which creates the records. Names are relative to the zone.
output "dns" {
  description = "The DNS records Mailjet expects for the domain"
  value = {
    ownership_name  = trimsuffix(trimsuffix(data.mailjet_dns.domain.entries[0].ownership_token_record_name, "."), ".${local.domain}")
    ownership_value = data.mailjet_dns.domain.entries[0].ownership_token
    dkim_name       = trimsuffix(trimsuffix(data.mailjet_dns.domain.entries[0].dkim_record_name, "."), ".${local.domain}")
    dkim_value      = data.mailjet_dns.domain.entries[0].dkim_record_value
    spf_value       = data.mailjet_dns.domain.entries[0].spf_record_value
  }
  sensitive = true
}
