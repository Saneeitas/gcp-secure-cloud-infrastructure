# Bootstrap - Variable Declarations

variable "project_id" {
  description = "GCP project ID that will host the state bucket. No default - must be provided."
  type        = string
}

variable "region" {
  description = "Region for the state bucket (default: us-central1)"
  type        = string
  default     = "us-central1"
}

variable "state_bucket_name" {
  description = "Globally unique name for the Cloud Storage bucket used for Terraform state. No default - must be provided."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9._-]{1,61}[a-z0-9]$", var.state_bucket_name))
    error_message = "state_bucket_name must be 3-63 chars of lowercase letters, digits, '.', '_' or '-'."
  }
}

variable "labels" {
  description = "Map of labels to apply to the state bucket (keys/values must be lowercase)"
  type        = map(string)
  default     = {}
}
