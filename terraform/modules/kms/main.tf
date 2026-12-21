# KMS Module - Main Configuration
# Manages a Cloud KMS key ring and a customer-managed symmetric encryption key
# (CMEK) with automatic rotation, plus least-privilege IAM that separates key
# administration from key usage.
#
# NOTE: Cloud KMS key rings and keys cannot be deleted from GCP. On
# `terraform destroy` the key's versions are scheduled for destruction and the
# key ring is removed from state only. A random suffix is appended to names so
# the stack can be re-deployed without name collisions.

resource "random_id" "suffix" {
  byte_length = 2
}

resource "google_kms_key_ring" "this" {
  name     = "${var.name_prefix}-keyring-${random_id.suffix.hex}"
  project  = var.project_id
  location = var.region
}

# Symmetric CMEK with 90-day automatic rotation. Rotation limits the blast
# radius of compromised key material: new data is encrypted with the new
# primary version, while older versions remain available for decryption.
resource "google_kms_crypto_key" "this" {
  name            = "${var.name_prefix}-key"
  key_ring        = google_kms_key_ring.this.id
  purpose         = "ENCRYPT_DECRYPT"
  rotation_period = var.rotation_period

  # Minimum allowed wait (24h) before scheduled versions are destroyed, which
  # keeps dev teardown fast while still allowing an emergency restore window.
  destroy_scheduled_duration = "86400s"

  version_template {
    algorithm        = "GOOGLE_SYMMETRIC_ENCRYPTION"
    protection_level = "SOFTWARE"
  }

  labels = var.labels
}

# =============================================================================
# IAM - Separation of duties
# Admins manage the key lifecycle (rotate, disable, IAM) but cannot use it for
# cryptographic operations. Users can encrypt/decrypt but cannot modify or
# destroy the key. Equivalent to the AWS key policy's admin/usage statements.
# =============================================================================

resource "google_kms_crypto_key_iam_member" "admins" {
  for_each = toset(var.admin_members)

  crypto_key_id = google_kms_crypto_key.this.id
  role          = "roles/cloudkms.admin"
  member        = each.value
}

resource "google_kms_crypto_key_iam_member" "users" {
  for_each = toset(var.usage_members)

  crypto_key_id = google_kms_crypto_key.this.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = each.value
}

# Google service agents (Cloud Storage, Compute Engine, Secret Manager) perform
# envelope encryption on our behalf and must be able to use the key before
# any CMEK-protected resource can be created.
resource "google_kms_crypto_key_iam_member" "service_agents" {
  for_each = var.service_agent_members

  crypto_key_id = google_kms_crypto_key.this.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = each.value
}
