terraform {
  required_version = ">= 1.10"

  backend "s3" {
    # Remaining conf stored in backend.sops.tfbackend
    key                         = "homelab/mailjet"
    encrypt                     = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_s3_checksum            = true
    skip_metadata_api_check     = true
    use_path_style              = true
  }

  required_providers {
    sops = {
      source  = "carlpett/sops"
      version = "~> 1.1"
    }
    mailjet = {
      source  = "Enalean/mailjet"
      version = "0.2.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.5"
    }
  }
}
