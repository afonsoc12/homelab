data "sops_file" "secrets" {
  source_file = "secrets.sops.yaml"
  input_type  = "yaml"
}

provider "sops" {}

provider "b2" {
  application_key_id = data.sops_file.secrets.data["application_key_id"]
  application_key    = data.sops_file.secrets.data["application_key"]
}

locals {
  # Days B2 keeps hidden file versions, per bucket key. Buckets not listed use the module default (30).
  # longhorn: block data is never restored from an old version, so keep hidden versions only 1 day.
  version_retention_days = {
    longhorn = 1
  }
}

module "buckets" {
  source = "./buckets"
  for_each = toset([
    for k in nonsensitive(keys(data.sops_file.secrets.data)) :
    split(".", k)[1] if startswith(k, "buckets.") && endswith(k, ".name")
  ])

  bucket_name = data.sops_file.secrets.data["buckets.${each.value}.name"]
  bucket_type = "allPrivate"
  file_lock   = tobool(data.sops_file.secrets.data["buckets.${each.value}.file_lock"])

  version_retention_days = lookup(local.version_retention_days, each.value, 30)
}

resource "b2_application_key" "longhorn" {
  key_name     = "longhorn"
  bucket_ids   = [module.buckets["longhorn"].bucket_id]
  capabilities = ["deleteFiles", "listAllBucketNames", "listBuckets", "listFiles", "readBucketEncryption", "readBucketLogging", "readBucketNotifications", "readBucketReplications", "readBuckets", "readFiles", "shareFiles", "writeBucketEncryption", "writeBucketLogging", "writeBucketNotifications", "writeBucketReplications", "writeFiles"]
}

# One key per k3s server, limited to its own <hostname>/ folder in the backups bucket, so a
# compromised node cannot read or delete the other nodes' etcd snapshots.
locals {
  etcd_snapshot_hosts = ["k3s-m1", "k3s-m2", "k3s-oci-m3"]
}

resource "b2_application_key" "etcd" {
  for_each = toset(local.etcd_snapshot_hosts)

  key_name     = "etcd-${each.value}"
  bucket_ids   = [module.buckets["backups"].bucket_id]
  name_prefix  = "${each.value}/"
  capabilities = ["deleteFiles", "listBuckets", "listFiles", "readFiles", "writeFiles"]
}

# Read-only key for the cluster CronJob that copies the Terraform state (kubernetes/apps/devops/tfstate-backup).
resource "b2_application_key" "tfstate_backup" {
  key_name     = "tfstate-backup"
  bucket_ids   = [module.buckets["terraform"].bucket_id]
  capabilities = ["listBuckets", "listFiles", "readFiles"]
}
