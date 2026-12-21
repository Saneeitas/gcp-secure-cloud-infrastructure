# Monitoring Module

## Purpose

- **Cloud Audit Logs:** enables Data Access logs (`ADMIN_READ`, `DATA_READ`, `DATA_WRITE`) for Cloud Storage, the CloudTrail data events equivalent. This setting is authoritative for `storage.googleapis.com` in the project.
- **Security log bucket:** a 90-day Cloud Logging bucket fed by a sink with the primary bucket's audit logs and the VM's `journald` logs.
- **SSH brute force:** a log-based metric plus an alert when there are more than 5 failures in 5 minutes.
- **Bucket drift:** a log-match alert on `storage.buckets.update` / `storage.setIamPermissions` for the primary bucket (the AWS Config rule equivalent).
- **Auto-remediation (optional):** an Eventarc audit-log trigger runs a Python Cloud Function (gen2) that restores logging, versioning, PAP, UBLA and the CMEK default. Build, runtime and trigger each use their own least-privilege service account.
- **Secret Manager:** a secret with user-managed replication encrypted by the CMEK.
- **Email notification channel** for all alerts.

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_id` | `string` | (required) | GCP project ID |
| `region` | `string` | (required) | Region |
| `name_prefix` | `string` | (required) | Name prefix |
| `bucket_name` | `string` | (required) | Primary bucket |
| `log_bucket_name` | `string` | (required) | Access-log bucket |
| `kms_key_id` | `string` | (required) | CMEK |
| `instance_id` | `string` | (required) | VM numeric ID |
| `notification_email` | `string` | (required) | Alert email |
| `log_retention_days` | `number` | `90` | Security log retention |
| `enable_auto_remediation` | `bool` | `false` | Deploy remediation function |
| `labels` | `map(string)` | `{}` | Labels |

## Outputs

| Name | Description |
|------|-------------|
| `security_log_bucket` | Log bucket ID |
| `notification_channel_id` | Email channel |
| `ssh_alert_policy_id` / `bucket_change_alert_policy_id` | Alert policies |
| `secret_id` | Secret Manager secret |
| `remediation_function` | Function name (null when disabled) |
