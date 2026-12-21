# Monitoring Module - Variable Declarations

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "Region for the log bucket, secret replica and remediation function"
  type        = string
}

variable "name_prefix" {
  description = "Prefix used for resource names"
  type        = string
}

variable "bucket_name" {
  description = "Name of the primary bucket to monitor (from Storage module)"
  type        = string
}

variable "log_bucket_name" {
  description = "Name of the access-log bucket (from Storage module), used by remediation"
  type        = string
}

variable "kms_key_id" {
  description = "Full resource ID of the Cloud KMS key for Secret Manager CMEK (from KMS module)"
  type        = string
}

variable "instance_id" {
  description = "Numeric ID of the VM whose logs feed SSH brute-force detection (from Compute module)"
  type        = string
}

variable "notification_email" {
  description = "Email address for security alert notifications. No default - must be provided."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$", var.notification_email))
    error_message = "notification_email must be a valid email address (e.g., 'user@example.com')."
  }
}

variable "log_retention_days" {
  description = "Retention for the security log bucket in days (default: 90)"
  type        = number
  default     = 90
}

variable "enable_auto_remediation" {
  description = "Deploy the Eventarc + Cloud Function bucket auto-remediation (default: false)"
  type        = bool
  default     = false
}

variable "labels" {
  description = "Map of labels to apply to all labelable resources in this module"
  type        = map(string)
  default     = {}
}
