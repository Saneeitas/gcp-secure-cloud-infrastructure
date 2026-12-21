# Storage Module - Variable Declarations

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "Bucket location (single region, must match the KMS key ring location)"
  type        = string
}

variable "bucket_name" {
  description = "Globally unique name for the primary bucket"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9._-]{1,48}[a-z0-9]$", var.bucket_name))
    error_message = "bucket_name must be 3-50 chars of lowercase letters, digits, '.', '_' or '-' (suffixes like -access-logs are appended)."
  }
}

variable "allowed_members" {
  description = "IAM members allowed to read/write/list objects (e.g., ['serviceAccount:app@proj.iam.gserviceaccount.com']). At least one is required."
  type        = list(string)

  validation {
    condition     = length(var.allowed_members) > 0
    error_message = "At least one IAM member must be provided."
  }

  validation {
    condition     = alltrue([for m in var.allowed_members : !contains(["allUsers", "allAuthenticatedUsers"], m)])
    error_message = "allUsers / allAuthenticatedUsers are not permitted."
  }
}

variable "kms_key_id" {
  description = "Full resource ID of the Cloud KMS key used for CMEK (from KMS module)"
  type        = string
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete buckets that still contain objects (default: false)"
  type        = bool
  default     = false
}

variable "enable_inventory_report" {
  description = "Create a weekly Storage Insights inventory report (default: false; small per-object charge)"
  type        = bool
  default     = false
}

variable "insights_service_agent_member" {
  description = "Storage Insights service agent member, required when enable_inventory_report = true"
  type        = string
  default     = ""
}

variable "labels" {
  description = "Map of labels to apply to all labelable resources in this module"
  type        = map(string)
  default     = {}
}
