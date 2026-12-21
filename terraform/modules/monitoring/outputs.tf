# Monitoring Module - Outputs

output "security_log_bucket" {
  description = "Resource ID of the 90-day security log bucket"
  value       = google_logging_project_bucket_config.security.id
}

output "notification_channel_id" {
  description = "ID of the email notification channel"
  value       = google_monitoring_notification_channel.email.id
}

output "ssh_alert_policy_id" {
  description = "ID of the SSH brute-force alert policy"
  value       = google_monitoring_alert_policy.ssh_brute_force.id
}

output "bucket_change_alert_policy_id" {
  description = "ID of the bucket configuration change alert policy"
  value       = google_monitoring_alert_policy.bucket_config_change.id
}

output "secret_id" {
  description = "Resource ID of the CMEK-encrypted Secret Manager secret"
  value       = google_secret_manager_secret.demo.id
}

output "remediation_function" {
  description = "Name of the auto-remediation Cloud Function (null when disabled)"
  value       = var.enable_auto_remediation ? google_cloudfunctions2_function.remediation[0].name : null
}
