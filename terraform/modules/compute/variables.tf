# Compute Module - Variable Declarations

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "zone" {
  description = "Zone for the VM (must be in the same region as the KMS key ring)"
  type        = string
}

variable "name_prefix" {
  description = "Prefix used for resource names"
  type        = string
}

# Cost note: e2-micro is covered by the GCP always-free tier (one instance per
# month in us-west1, us-central1 or us-east1). Other types incur charges.
variable "machine_type" {
  description = "Compute Engine machine type (default: e2-micro, free tier eligible)"
  type        = string
  default     = "e2-micro"
}

variable "image" {
  description = "Boot image (default: debian-cloud/debian-12)"
  type        = string
  default     = "debian-cloud/debian-12"
}

variable "network_id" {
  description = "ID of the VPC network (from Network module)"
  type        = string
}

variable "subnet_id" {
  description = "ID of the subnet the VM is attached to (from Network module)"
  type        = string
}

variable "kms_key_id" {
  description = "Full resource ID of the Cloud KMS key for boot disk CMEK (from KMS module)"
  type        = string
}

variable "ssh_source_ranges" {
  description = "Source CIDRs allowed to reach tcp/22. Default is Google's IAP TCP-forwarding range only."
  type        = list(string)
  default     = ["35.235.240.0/20"]

  validation {
    condition     = alltrue([for c in var.ssh_source_ranges : can(cidrhost(c, 0)) && c != "0.0.0.0/0"])
    error_message = "ssh_source_ranges must be valid CIDRs and must not include 0.0.0.0/0."
  }
}

variable "ssh_members" {
  description = "IAM members granted IAP tunnel + OS Login access (e.g., ['user:admin@example.com'])"
  type        = list(string)
  default     = []
}

variable "labels" {
  description = "Map of labels to apply to all labelable resources in this module"
  type        = map(string)
  default     = {}
}
