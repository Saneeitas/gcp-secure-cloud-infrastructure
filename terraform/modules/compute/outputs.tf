# Compute Module - Outputs

output "instance_id" {
  description = "Numeric ID of the VM instance"
  value       = google_compute_instance.this.instance_id
}

output "instance_name" {
  description = "Name of the VM instance"
  value       = google_compute_instance.this.name
}

output "service_account_email" {
  description = "Email of the VM's least-privilege service account"
  value       = google_service_account.vm.email
}

output "ssh_command" {
  description = "Command to SSH to the VM through IAP"
  value       = "gcloud compute ssh ${google_compute_instance.this.name} --zone ${google_compute_instance.this.zone} --project ${var.project_id} --tunnel-through-iap"
}
