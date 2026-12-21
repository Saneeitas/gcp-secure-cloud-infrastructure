# Dev Environment - Variable Declarations
# Variables with defaults are safe for any environment.
# Variables without defaults are environment-specific and require explicit input.

# -----------------------------------------------------------------------------
# Provider Configuration
# -----------------------------------------------------------------------------

variable "project_id" {
  description = "GCP project ID to deploy into. Use a dedicated project so teardown is clean."
  type        = string
}

variable "region" {
  description = "GCP region (default: us-central1 - e2-micro free tier eligible)"
  type        = string
  default     = "us-central1"
}

variable "zone" {
  description = "Zone for the VM (default: <region>-a)"
  type        = string
  default     = null
}

# -----------------------------------------------------------------------------
# Common Labels / Naming
# -----------------------------------------------------------------------------

variable "project_name" {
  description = "Short name used as the resource name prefix and 'project' label (default: gcp-secure-infra)"
  type        = string
  default     = "gcp-secure-infra"

  validation {
    # Longest derived name is "<prefix>-fn-runtime" (service account IDs max 30 chars).
    condition     = can(regex("^[a-z][a-z0-9-]{2,17}$", var.project_name))
    error_message = "project_name must be 3-18 chars, start with a letter, and contain only lowercase letters, digits and '-'."
  }
}

variable "environment" {
  description = "Environment label (default: dev)"
  type        = string
  default     = "dev"
}

variable "owner" {
  description = "Owner label - team or person identifier (lowercase letters, digits, '-', '_'; e.g., 'security-team')"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9_-]{1,63}$", var.owner))
    error_message = "owner must be a valid GCP label value: 1-63 lowercase letters, digits, '-' or '_'."
  }
}

# -----------------------------------------------------------------------------
# KMS Module Variables
# -----------------------------------------------------------------------------

variable "kms_admin_members" {
  description = "IAM members granted Cloud KMS key administration (e.g., ['user:admin@example.com'])"
  type        = list(string)
}

# -----------------------------------------------------------------------------
# Storage Module Variables
# -----------------------------------------------------------------------------

variable "bucket_name" {
  description = "Globally unique name for the primary bucket (e.g., 'my-org-secure-data-dev')"
  type        = string
}

variable "allowed_members" {
  description = "IAM members allowed to read/write the bucket and use the KMS key (e.g., ['user:app-dev@example.com'])"
  type        = list(string)
}

variable "force_destroy" {
  description = "Allow terraform destroy to delete non-empty buckets (default: false; set true for disposable dev)"
  type        = bool
  default     = false
}

variable "enable_inventory_report" {
  description = "Create a weekly Storage Insights inventory report (default: false)"
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------
# Network Module Variables
# -----------------------------------------------------------------------------

variable "management_subnet_cidr" {
  description = "CIDR range for the management subnet (default: 10.0.1.0/24)"
  type        = string
  default     = "10.0.1.0/24"
}

variable "workload_subnet_cidr" {
  description = "CIDR range for the workload subnet (default: 10.0.2.0/24)"
  type        = string
  default     = "10.0.2.0/24"
}

variable "enable_cloud_nat" {
  description = "Provision Cloud NAT so the VM can install packages without a public IP (default: true)"
  type        = bool
  default     = true
}

variable "enable_network_firewall" {
  description = "Provision the network firewall policy (Cloud NGFW Essentials - no extra charge). Default: true"
  type        = bool
  default     = true
}

variable "firewall_drop_port" {
  description = "TCP port to block in the network firewall policy (default: 8080)"
  type        = number
  default     = 8080
}

# -----------------------------------------------------------------------------
# Compute Module Variables
# -----------------------------------------------------------------------------

variable "machine_type" {
  description = "Compute Engine machine type (default: e2-micro for free tier eligibility)"
  type        = string
  default     = "e2-micro"
}

variable "ssh_members" {
  description = "IAM members allowed to SSH via IAP + OS Login (e.g., ['user:admin@example.com']). Project owners already have access."
  type        = list(string)
  default     = []
}

# -----------------------------------------------------------------------------
# Monitoring Module Variables
# -----------------------------------------------------------------------------

variable "notification_email" {
  description = "Email address for security alert notifications. No default - must be provided."
  type        = string
}

variable "enable_auto_remediation" {
  description = "Deploy Eventarc + Cloud Function auto-remediation for bucket drift (default: false)"
  type        = bool
  default     = false
}
