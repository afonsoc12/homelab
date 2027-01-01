output "bucket_ids" {
  value = { for k, v in module.buckets : k => v.bucket_id }
}

output "bucket_names" {
  value     = { for k, v in module.buckets : k => v.bucket_name }
  sensitive = true
}

output "longhorn_key_id" {
  value = b2_application_key.longhorn.application_key_id
}

output "longhorn_application_key" {
  value     = b2_application_key.longhorn.application_key
  sensitive = true
}

output "etcd_key_ids" {
  value = { for k, v in b2_application_key.etcd : k => v.application_key_id }
}

output "etcd_application_keys" {
  value     = { for k, v in b2_application_key.etcd : k => v.application_key }
  sensitive = true
}

output "tfstate_backup_key_id" {
  value = b2_application_key.tfstate_backup.application_key_id
}

output "tfstate_backup_application_key" {
  value     = b2_application_key.tfstate_backup.application_key
  sensitive = true
}
