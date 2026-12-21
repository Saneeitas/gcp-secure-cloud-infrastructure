# Bootstrap - Remote State Bucket
# Provisions the Cloud Storage bucket used as the Terraform GCS backend for the
# dev environment. Run this ONCE before enabling the GCS backend.
#
# Unlike the AWS S3 backend, the GCS backend implements state locking natively
# (via object generation preconditions), so no separate lock table is needed.
#
# Usage:
#   cd terraform/bootstrap
#   terraform init
#   terraform apply -var="project_id=my-project" -var="state_bucket_name=my-unique-tf-state-bucket"

terraform {
  required_version = ">= 1.5.7"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_project_service" "storage" {
  project            = var.project_id
  service            = "storage.googleapis.com"
  disable_on_destroy = false
}

# =============================================================================
# STATE BUCKET
# - Versioning protects against accidental state corruption; every state write
#   creates a new object generation that can be restored.
# - Public access prevention is enforced: state files contain sensitive
#   infrastructure details and must never be publicly readable.
# - Uniform bucket-level access disables legacy object ACLs so access is
#   governed by IAM only.
# - Encrypted at rest by Google-managed keys by default.
# =============================================================================

resource "google_storage_bucket" "state" {
  name     = var.state_bucket_name
  project  = var.project_id
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false

  versioning {
    enabled = true
  }

  # Keep the 10 most recent noncurrent state versions; older ones are pruned
  # to avoid unbounded storage growth.
  lifecycle_rule {
    condition {
      num_newer_versions = 10
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  labels = merge(var.labels, {
    purpose = "terraform-remote-state"
  })

  depends_on = [google_project_service.storage]
}
