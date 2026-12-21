# Dev Environment - Root-Level Outputs
# Surfaces key resource identifiers for quick reference after apply.

output "bucket_name" {
  description = "Name of the primary hardened bucket"
  value       = module.storage.bucket_name
}

output "network_name" {
  description = "Name of the primary VPC network"
  value       = module.network.network_name
}

output "kms_key_id" {
  description = "Full resource ID of the customer-managed encryption key"
  value       = module.kms.key_id
}

output "security_log_bucket" {
  description = "Cloud Logging bucket holding 90 days of audit and SSH logs"
  value       = module.monitoring.security_log_bucket
}

output "instance_name" {
  description = "Name of the VM with CMEK-encrypted boot disk"
  value       = module.compute.instance_name
}

output "ssh_command" {
  description = "SSH to the VM through Identity-Aware Proxy"
  value       = module.compute.ssh_command
}

output "secret_id" {
  description = "Resource ID of the CMEK-encrypted Secret Manager secret"
  value       = module.monitoring.secret_id
}

output "remediation_function" {
  description = "Auto-remediation function name (null when disabled)"
  value       = module.monitoring.remediation_function
}
