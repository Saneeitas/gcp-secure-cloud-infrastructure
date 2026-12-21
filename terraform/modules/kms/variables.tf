# KMS Module - Variable Declarations

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "Location of the key ring (must match the region of CMEK-protected resources)"
  type        = string
}

variable "name_prefix" {
  description = "Prefix used for key ring and key names"
  type        = string
}

variable "rotation_period" {
  description = "Automatic rotation period in seconds with 's' suffix (default: 7776000s = 90 days)"
  type        = string
  default     = "7776000s"

  validation {
    condition     = can(regex("^[0-9]+s$", var.rotation_period)) && tonumber(trimsuffix(var.rotation_period, "s")) >= 86400 && tonumber(trimsuffix(var.rotation_period, "s")) <= 7776000
    error_message = "rotation_period must be between 86400s (1 day) and 7776000s (90 days)."
  }
}

variable "admin_members" {
  description = "IAM members granted roles/cloudkms.admin on the key (e.g., ['user:admin@example.com'])"
  type        = list(string)
  default     = []
}

variable "usage_members" {
  description = "IAM members granted roles/cloudkms.cryptoKeyEncrypterDecrypter on the key"
  type        = list(string)

  validation {
    condition     = length(var.usage_members) > 0
    error_message = "At least one usage member is required."
  }
}

variable "service_agent_members" {
  description = "Map of name => service agent member (e.g., serviceAccount:service-123@gs-project-accounts.iam.gserviceaccount.com) that need encrypt/decrypt for CMEK"
  type        = map(string)
  default     = {}
}

variable "labels" {
  description = "Map of labels to apply to all labelable resources in this module"
  type        = map(string)
  default     = {}
}
