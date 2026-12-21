# Storage Module - Outputs

output "bucket_name" {
  description = "Name of the primary bucket"
  value       = google_storage_bucket.primary.name
}

output "bucket_url" {
  description = "gs:// URL of the primary bucket"
  value       = google_storage_bucket.primary.url
}

output "log_bucket_name" {
  description = "Name of the access-log bucket"
  value       = google_storage_bucket.logs.name
}

output "inventory_bucket_name" {
  description = "Name of the inventory report bucket (null when disabled)"
  value       = var.enable_inventory_report ? google_storage_bucket.inventory[0].name : null
}
