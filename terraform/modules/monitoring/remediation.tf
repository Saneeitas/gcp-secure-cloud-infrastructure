# Monitoring Module - Optional Auto-Remediation
#
# Flow: bucket metadata changed -> Admin Activity audit log ->
#       Eventarc trigger -> Cloud Function (gen2) -> re-applies the secure
#       baseline (logging, versioning, public access prevention, uniform
#       bucket-level access, CMEK default key) if any of it drifted.
#
# Gated behind enable_auto_remediation because it pulls in Cloud Functions,
# Cloud Build, Cloud Run, Eventarc and Artifact Registry. Cost at this volume
# is effectively zero (free tiers), but it adds deployment time and APIs.

locals {
  remediation_count = var.enable_auto_remediation ? 1 : 0
}

data "archive_file" "remediation" {
  count = local.remediation_count

  type        = "zip"
  source_dir  = "${path.module}/function"
  output_path = "${path.root}/.terraform/build/bucket-remediation.zip"
}

resource "random_id" "function_source" {
  count = local.remediation_count

  byte_length = 4
}

# Bucket holding the function source archive.
resource "google_storage_bucket" "function_source" {
  count = local.remediation_count

  name     = "${var.name_prefix}-fn-src-${random_id.function_source[0].hex}"
  project  = var.project_id
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true

  labels = merge(var.labels, { purpose = "function-source" })
}

resource "google_storage_bucket_object" "remediation_source" {
  count = local.remediation_count

  # Content hash in the name forces a redeploy whenever the code changes.
  name   = "bucket-remediation-${data.archive_file.remediation[0].output_md5}.zip"
  bucket = google_storage_bucket.function_source[0].name
  source = data.archive_file.remediation[0].output_path
}

# -----------------------------------------------------------------------------
# Eventarc service agent
# On first use of Eventarc in a project its service agent may not exist or
# hold its role yet, and trigger creation fails with "Permission denied while
# using the Eventarc Service Agent". Create it explicitly, grant its role, and
# allow time for IAM propagation before creating the function's trigger.
# -----------------------------------------------------------------------------

resource "google_project_service_identity" "eventarc" {
  provider = google-beta
  count    = local.remediation_count

  project = var.project_id
  service = "eventarc.googleapis.com"
}

resource "google_project_iam_member" "eventarc_agent" {
  count = local.remediation_count

  project = var.project_id
  role    = "roles/eventarc.serviceAgent"
  member  = google_project_service_identity.eventarc[0].member
}

resource "time_sleep" "eventarc_iam_propagation" {
  count = local.remediation_count

  create_duration = "90s"
  depends_on      = [google_project_iam_member.eventarc_agent]
}

# -----------------------------------------------------------------------------
# Service accounts (one per role - build, runtime, trigger)
# -----------------------------------------------------------------------------

resource "google_service_account" "remediation_build" {
  count = local.remediation_count

  project      = var.project_id
  account_id   = "${var.name_prefix}-fn-build"
  display_name = "Builds the bucket remediation function"
}

resource "google_project_iam_member" "remediation_build" {
  for_each = var.enable_auto_remediation ? toset([
    "roles/cloudbuild.builds.builder",
    "roles/logging.logWriter",
    "roles/artifactregistry.writer",
  ]) : toset([])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.remediation_build[0].email}"
}

resource "google_storage_bucket_iam_member" "remediation_build_source" {
  count = local.remediation_count

  bucket = google_storage_bucket.function_source[0].name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.remediation_build[0].email}"
}

resource "google_service_account" "remediation_runtime" {
  count = local.remediation_count

  project      = var.project_id
  account_id   = "${var.name_prefix}-fn-runtime"
  display_name = "Runtime identity of the bucket remediation function"
}

# Scoped to the primary bucket only: can read/update bucket metadata.
resource "google_storage_bucket_iam_member" "remediation_runtime" {
  count = local.remediation_count

  bucket = var.bucket_name
  role   = "roles/storage.admin"
  member = "serviceAccount:${google_service_account.remediation_runtime[0].email}"
}

resource "google_service_account" "remediation_trigger" {
  count = local.remediation_count

  project      = var.project_id
  account_id   = "${var.name_prefix}-fn-trigger"
  display_name = "Eventarc trigger identity for bucket remediation"
}

resource "google_project_iam_member" "remediation_trigger_receiver" {
  count = local.remediation_count

  project = var.project_id
  role    = "roles/eventarc.eventReceiver"
  member  = "serviceAccount:${google_service_account.remediation_trigger[0].email}"
}

# -----------------------------------------------------------------------------
# Function
# -----------------------------------------------------------------------------

resource "google_cloudfunctions2_function" "remediation" {
  count = local.remediation_count

  project     = var.project_id
  name        = "${var.name_prefix}-bucket-remediation"
  location    = var.region
  description = "Restores the secure baseline on ${var.bucket_name} when its configuration drifts"

  build_config {
    runtime         = "python312"
    entry_point     = "remediate"
    service_account = google_service_account.remediation_build[0].id

    source {
      storage_source {
        bucket = google_storage_bucket.function_source[0].name
        object = google_storage_bucket_object.remediation_source[0].name
      }
    }
  }

  service_config {
    max_instance_count             = 1
    available_memory               = "256M"
    timeout_seconds                = 60
    ingress_settings               = "ALLOW_INTERNAL_ONLY"
    all_traffic_on_latest_revision = true
    service_account_email          = google_service_account.remediation_runtime[0].email

    environment_variables = {
      TARGET_BUCKET = var.bucket_name
      LOG_BUCKET    = var.log_bucket_name
      LOG_PREFIX    = "access-logs/${var.bucket_name}"
      KMS_KEY_NAME  = var.kms_key_id
    }
  }

  event_trigger {
    trigger_region        = var.region
    event_type            = "google.cloud.audit.log.v1.written"
    retry_policy          = "RETRY_POLICY_DO_NOT_RETRY"
    service_account_email = google_service_account.remediation_trigger[0].email

    event_filters {
      attribute = "serviceName"
      value     = "storage.googleapis.com"
    }
    event_filters {
      attribute = "methodName"
      value     = "storage.buckets.update"
    }
  }

  labels = var.labels

  depends_on = [
    google_project_iam_member.remediation_build,
    google_storage_bucket_iam_member.remediation_build_source,
    google_project_iam_member.remediation_trigger_receiver,
    time_sleep.eventarc_iam_propagation,
  ]
}

# The trigger identity may invoke only this function's Cloud Run service.
resource "google_cloud_run_service_iam_member" "remediation_invoker" {
  count = local.remediation_count

  project  = var.project_id
  location = var.region
  service  = google_cloudfunctions2_function.remediation[0].name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.remediation_trigger[0].email}"
}
