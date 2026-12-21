# Network Module - Outputs

output "network_id" {
  description = "ID of the primary VPC network"
  value       = google_compute_network.primary.id
}

output "network_name" {
  description = "Name of the primary VPC network"
  value       = google_compute_network.primary.name
}

output "management_subnet_id" {
  description = "ID of the management subnet"
  value       = google_compute_subnetwork.management.id
}

output "workload_subnet_id" {
  description = "ID of the workload subnet"
  value       = google_compute_subnetwork.workload.id
}

output "firewall_policy_id" {
  description = "ID of the network firewall policy (null when disabled)"
  value       = var.enable_network_firewall ? google_compute_network_firewall_policy.this[0].id : null
}
