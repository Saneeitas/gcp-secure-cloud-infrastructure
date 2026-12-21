# Storage Module - Main Configuration
# Implements a hardened private Cloud Storage bucket (S3 module equivalent):
# - Public access prevention enforced (S3 Block Public Access)
# - Uniform bucket-level access - IAM only, no object ACLs (BucketOwnerEnforced)
# - Least-privilege IAM for named members only (bucket policy allow list)
# - Object versioning for data protection
# - CMEK encryption with the KMS module key (SSE-KMS)
# - Usage/storage logs delivered to a dedicated log bucket (server access logs)
# - Optional weekly Storage Insights inventory report (S3 Inventory)

locals {
  log_bucket_name       = "${var.bucket_name}-access-logs"
  inventory_bucket_name = "${var.bucket_name}-inventory"

  # Read + write + list (GetObject/PutObject/ListBucket equivalent).
  # Deliberately NOT objectAdmin: allowed members cannot delete objects or
  # change object-level metadata beyond what objectCreator permits.
  member_roles = ["roles/storage.objectViewer", "roles/storage.objectCreator"]

  member_bindings = {
    for pair in setproduct(var.allowed_members, local.member_roles) :
    "${pair[1]}|${pair[0]}" => { member = pair[0], role = pair[1] }
  }
}

# =============================================================================
# LOG BUCKET - Receives usage and storage logs for the primary bucket
# =============================================================================

resource "google_storage_bucket" "logs" {
  name     = local.log_bucket_name
  project  = var.project_id
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.force_destroy

  encryption {
    default_kms_key_name = var.kms_key_id
  }

  # Retain access logs for 90 days to match audit-log retention.
  lifecycle_rule {
    condition {
      age = 90
    }
    action {
      type = "Delete"
    }
  }

  labels = merge(var.labels, { purpose = "access-logs" })
}

# Cloud Storage delivers usage logs as the cloud-storage-analytics group; with
# uniform bucket-level access it needs objectCreator on the log bucket.
resource "google_storage_bucket_iam_member" "log_writer" {
  bucket = google_storage_bucket.logs.name
  role   = "roles/storage.objectCreator"
  member = "group:cloud-storage-analytics@google.com"
}

# =============================================================================
# PRIMARY BUCKET
# =============================================================================

resource "google_storage_bucket" "primary" {
  name     = var.bucket_name
  project  = var.project_id
  location = var.region

  # Defense-in-depth: the bucket cannot be made public even if someone later
  # grants allUsers/allAuthenticatedUsers by mistake.
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true
  force_destroy               = var.force_destroy

  versioning {
    enabled = true
  }

  # CMEK: object data is envelope-encrypted with our Cloud KMS key, giving us
  # control over rotation and the ability to revoke access by disabling it.
  encryption {
    default_kms_key_name = var.kms_key_id
  }

  logging {
    log_bucket        = google_storage_bucket.logs.name
    log_object_prefix = "access-logs/${var.bucket_name}"
  }

  # Clean up old noncurrent versions after 30 days to cap versioning cost.
  lifecycle_rule {
    condition {
      days_since_noncurrent_time = 30
      with_state                 = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }

  labels = merge(var.labels, { data_classification = "confidential" })

  depends_on = [google_storage_bucket_iam_member.log_writer]
}

# Least-privilege access for named members only. GCP IAM is deny-by-default,
# so principals not listed here (and without project-level storage roles)
# have no access - equivalent to the S3 bucket policy explicit deny.
resource "google_storage_bucket_iam_member" "allowed" {
  for_each = local.member_bindings

  bucket = google_storage_bucket.primary.name
  role   = each.value.role
  member = each.value.member
}

# =============================================================================
# OPTIONAL: STORAGE INSIGHTS INVENTORY REPORT (weekly, CSV)
# =============================================================================

resource "time_static" "inventory_start" {
  count = var.enable_inventory_report ? 1 : 0
}

locals {
  # Reports start the day after creation and run for one year.
  inventory_start = var.enable_inventory_report ? timeadd(time_static.inventory_start[0].rfc3339, "24h") : null
  inventory_end   = var.enable_inventory_report ? timeadd(time_static.inventory_start[0].rfc3339, "8760h") : null
}

resource "google_storage_bucket" "inventory" {
  count = var.enable_inventory_report ? 1 : 0

  name     = local.inventory_bucket_name
  project  = var.project_id
  location = var.region

  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.force_destroy

  encryption {
    default_kms_key_name = var.kms_key_id
  }

  labels = merge(var.labels, { purpose = "inventory-reports" })
}

resource "google_project_iam_member" "insights_collector" {
  count = var.enable_inventory_report ? 1 : 0

  project = var.project_id
  role    = "roles/storage.insightsCollectorService"
  member  = var.insights_service_agent_member
}

resource "google_storage_bucket_iam_member" "insights_writer" {
  count = var.enable_inventory_report ? 1 : 0

  bucket = google_storage_bucket.inventory[0].name
  role   = "roles/storage.objectCreator"
  member = var.insights_service_agent_member
}

resource "google_storage_insights_report_config" "weekly" {
  count = var.enable_inventory_report ? 1 : 0

  project      = var.project_id
  location     = var.region
  display_name = "${var.bucket_name}-weekly-inventory"

  frequency_options {
    frequency = "WEEKLY"
    start_date {
      day   = tonumber(formatdate("D", local.inventory_start))
      month = tonumber(formatdate("M", local.inventory_start))
      year  = tonumber(formatdate("YYYY", local.inventory_start))
    }
    end_date {
      day   = tonumber(formatdate("D", local.inventory_end))
      month = tonumber(formatdate("M", local.inventory_end))
      year  = tonumber(formatdate("YYYY", local.inventory_end))
    }
  }

  csv_options {
    record_separator = "\n"
    delimiter        = ","
    header_required  = true
  }

  object_metadata_report_options {
    metadata_fields = [
      "project", "bucket", "name", "size", "updated", "storageClass",
      "etag", "contentType", "timeCreated", "kmsKeyName", "generation"
    ]
    storage_filters {
      bucket = google_storage_bucket.primary.name
    }
    storage_destination_options {
      bucket           = google_storage_bucket.inventory[0].name
      destination_path = "inventory/${var.bucket_name}"
    }
  }

  depends_on = [
    google_project_iam_member.insights_collector,
    google_storage_bucket_iam_member.insights_writer,
  ]
}
