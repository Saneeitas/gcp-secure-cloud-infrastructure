# Bootstrap - Outputs
# Use these values to configure the GCS backend block in the dev environment.

output "state_bucket_name" {
  description = "Name of the Cloud Storage bucket for Terraform state"
  value       = google_storage_bucket.state.name
}

output "state_bucket_url" {
  description = "gs:// URL of the Terraform state bucket"
  value       = google_storage_bucket.state.url
}
