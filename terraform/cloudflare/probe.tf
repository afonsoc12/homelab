# Copy both into kubernetes/apps/monitoring/gluetun-external/values.sops.yaml.
output "probe_access_client_id" {
  description = "Cloudflare Access service token ID of the external reachability probe"
  value       = module.tunnels.probe_access_client_id
  sensitive   = true
}

output "probe_access_client_secret" {
  description = "Cloudflare Access service token secret of the external reachability probe"
  value       = module.tunnels.probe_access_client_secret
  sensitive   = true
}
