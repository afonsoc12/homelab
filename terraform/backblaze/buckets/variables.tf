variable "bucket_name" {
  type      = string
  sensitive = true
}

variable "bucket_type" {
  type    = string
  default = "allPrivate"
  validation {
    condition     = contains(["allPublic", "allPrivate"], var.bucket_type)
    error_message = "bucket_type must be allPublic or allPrivate."
  }
}

variable "file_lock" {
  type    = bool
  default = false
}

variable "version_retention_days" {
  type        = number
  default     = 30
  description = "Days B2 keeps hidden (deleted/overwritten) file versions before deleting them. B2 buckets are always versioned; this lifecycle rule is the only control. Minimum is 1."
  validation {
    condition     = var.version_retention_days >= 1
    error_message = "version_retention_days must be at least 1."
  }
}
