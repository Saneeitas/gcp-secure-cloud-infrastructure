# KMS Module - Outputs

# depends_on ensures consumers only receive the key ID after the service agents
# have been granted access; otherwise CMEK resource creation would fail.
output "key_id" {
  description = "Full resource ID of the CMEK (projects/.../cryptoKeys/...)"
  value       = google_kms_crypto_key.this.id
  depends_on  = [google_kms_crypto_key_iam_member.service_agents]
}

output "key_ring_id" {
  description = "Full resource ID of the key ring"
  value       = google_kms_key_ring.this.id
}
