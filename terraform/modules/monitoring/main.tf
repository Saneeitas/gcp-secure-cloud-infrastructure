# Monitoring Module - Main Configuration
# Continuous security monitoring for the stack:
# - Cloud Audit Logs: Data Access logs for Cloud Storage
# - 90-day security log bucket fed by a log sink
# - Log-based metric + alert for SSH brute force
# - Email notification channel
# - Log-match alert on primary bucket config/IAM changes
# - Optional Cloud Function auto-remediation
# - Secret Manager secret encrypted with CMEK

resource "random_id" "suffix" {
  byte_length = 2
}

# =============================================================================
# CLOUD AUDIT LOGS - Data Access logging for Cloud Storage
# Admin Activity logs are always on in GCP. Data Access logs (object reads,
# writes, lists) are off by default and must be enabled explicitly to record
# object-level access.
# NOTE: this resource is authoritative for storage.googleapis.com audit config
# in the project and replaces any existing configuration for that service.
# =============================================================================

resource "google_project_iam_audit_config" "storage" {
  project = var.project_id
  service = "storage.googleapis.com"

  audit_log_config {
    log_type = "ADMIN_READ"
  }
  audit_log_config {
    log_type = "DATA_READ"
  }
  audit_log_config {
    log_type = "DATA_WRITE"
  }
}

# =============================================================================
# SECURITY LOG BUCKET - 90-day retention for compliance and IR timelines
# Receives bucket audit logs and VM journald (sshd) logs via a sink. The
# _Default bucket keeps only 30 days.
# Log buckets are soft-deleted for 7 days, so a random suffix keeps the ID
# unique across redeployments.
# =============================================================================

resource "google_logging_project_bucket_config" "security" {
  project        = var.project_id
  location       = var.region
  bucket_id      = "${var.name_prefix}-security-logs-${random_id.suffix.hex}"
  retention_days = var.log_retention_days
  description    = "Security audit and OS authentication logs (${var.log_retention_days}-day retention)"
}

resource "google_logging_project_sink" "security" {
  name        = "${var.name_prefix}-security-sink"
  project     = var.project_id
  destination = "logging.googleapis.com/${google_logging_project_bucket_config.security.id}"

  filter = join(" OR ", [
    "(logName:\"cloudaudit.googleapis.com\" AND resource.type=\"gcs_bucket\" AND resource.labels.bucket_name=\"${var.bucket_name}\")",
    "(resource.type=\"gce_instance\" AND resource.labels.instance_id=\"${var.instance_id}\" AND log_id(\"journald\"))",
  ])

  unique_writer_identity = true
}

# =============================================================================
# NOTIFICATION CHANNEL - Email
# =============================================================================

resource "google_monitoring_notification_channel" "email" {
  project      = var.project_id
  display_name = "${var.name_prefix} security alerts"
  type         = "email"

  labels = {
    email_address = var.notification_email
  }

  user_labels = var.labels
}

# =============================================================================
# SSH BRUTE FORCE DETECTION
# Log-based metric counts failed SSH logins from the VM's journal; the alert
# fires when more than 5 failures occur within 5 minutes.
# =============================================================================

resource "google_logging_metric" "ssh_failures" {
  project = var.project_id
  name    = "${var.name_prefix}-ssh-failed-logins"

  filter = join(" AND ", [
    "resource.type=\"gce_instance\"",
    "resource.labels.instance_id=\"${var.instance_id}\"",
    "log_id(\"journald\")",
    "(\"Invalid user\" OR \"Failed password\" OR \"authentication failure\")",
  ])

  metric_descriptor {
    metric_kind  = "DELTA"
    value_type   = "INT64"
    unit         = "1"
    display_name = "SSH failed logins"
  }
}

# New log-based metrics can take a few minutes to become visible to Cloud
# Monitoring; creating the alert policy immediately can fail with a 404.
resource "time_sleep" "ssh_metric_propagation" {
  create_duration = "120s"

  triggers = {
    metric = google_logging_metric.ssh_failures.id
  }
}

resource "google_monitoring_alert_policy" "ssh_brute_force" {
  project      = var.project_id
  display_name = "${var.name_prefix} SSH brute force"
  combiner     = "OR"

  depends_on = [time_sleep.ssh_metric_propagation]

  conditions {
    display_name = "More than 5 failed SSH logins in 5 minutes"

    condition_threshold {
      filter          = "resource.type = \"gce_instance\" AND metric.type = \"logging.googleapis.com/user/${google_logging_metric.ssh_failures.name}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 5
      duration        = "0s"

      aggregations {
        alignment_period     = "300s"
        per_series_aligner   = "ALIGN_SUM"
        cross_series_reducer = "REDUCE_SUM"
      }

      trigger {
        count = 1
      }
    }
  }

  documentation {
    content   = "More than 5 failed SSH login attempts were recorded on the VM within 5 minutes. Investigate source IPs in the security log bucket."
    mime_type = "text/markdown"
  }

  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = var.labels
}

# =============================================================================
# BUCKET CONFIGURATION DRIFT ALERT
# Admin Activity audit logs record every bucket metadata/IAM change. A
# log-match alert notifies on any change to the primary bucket so drift
# (e.g., logging disabled, versioning suspended) is surfaced immediately.
# =============================================================================

resource "google_monitoring_alert_policy" "bucket_config_change" {
  project      = var.project_id
  display_name = "${var.name_prefix} primary bucket configuration changed"
  combiner     = "OR"

  conditions {
    display_name = "Bucket metadata or IAM policy updated"

    condition_matched_log {
      filter = join(" AND ", [
        "logName:\"cloudaudit.googleapis.com%2Factivity\"",
        "resource.type=\"gcs_bucket\"",
        "resource.labels.bucket_name=\"${var.bucket_name}\"",
        "protoPayload.methodName=(\"storage.buckets.update\" OR \"storage.setIamPermissions\")",
      ])
    }
  }

  alert_strategy {
    notification_rate_limit {
      period = "300s"
    }
    auto_close = "1800s"
  }

  documentation {
    content   = "The primary bucket's configuration or IAM policy changed. Verify the change was authorised.${var.enable_auto_remediation ? " Auto-remediation will restore logging, versioning, public access prevention, uniform access and CMEK." : ""}"
    mime_type = "text/markdown"
  }

  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = var.labels
}

# =============================================================================
# SECRET MANAGER - CMEK-encrypted secret
# User-managed replication pins the secret to one region so it can be
# encrypted with the regional KMS key (customer-managed encryption).
# =============================================================================

resource "google_secret_manager_secret" "demo" {
  project   = var.project_id
  secret_id = "${var.name_prefix}-demo-secret"

  replication {
    user_managed {
      replicas {
        location = var.region
        customer_managed_encryption {
          kms_key_name = var.kms_key_id
        }
      }
    }
  }

  labels = var.labels
}

resource "google_secret_manager_secret_version" "demo" {
  secret = google_secret_manager_secret.demo.id

  # Placeholder value demonstrating encryption-at-rest. In production the
  # value is written out-of-band (CI/CD or gcloud), never committed to code.
  secret_data = jsonencode({
    username = "demo-user"
    password = "REPLACE_WITH_ACTUAL_SECRET_VALUE"
    note     = "Placeholder demonstrating CMEK-encrypted secret storage"
  })
}
