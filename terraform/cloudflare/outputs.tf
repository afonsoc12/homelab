output "tunnel_k3s_cluster_token" {
  description = "Cloudflare tunnel token for k3s-cluster"
  value       = module.tunnels.k3s_cluster_token
  sensitive   = true
}

output "cert_manager_token" {
  description = "Account token for cert-manager DNS-01 (copy into SOPS)"
  value       = cloudflare_account_token.cert_manager.value
  sensitive   = true
}

output "ddns_token" {
  description = "Account token for the DDNS jobs (copy into SOPS)"
  value       = cloudflare_account_token.ddns.value
  sensitive   = true
}
