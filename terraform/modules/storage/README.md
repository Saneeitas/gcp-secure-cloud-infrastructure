# Storage Module

## Purpose

A hardened private Cloud Storage bucket (the S3 module equivalent):
- **Public access prevention** `enforced` and **uniform bucket-level access** (IAM only, no ACLs)
- Named members get `objectViewer` + `objectCreator` only (read/write/list, no delete)
- **Versioning**, with noncurrent versions pruned after 30 days
- **CMEK** default encryption with the KMS module key
- Usage/storage logs delivered to a dedicated `<bucket>-access-logs` bucket (90-day lifecycle)
- Optional weekly **Storage Insights** inventory report into `<bucket>-inventory`

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_id` | `string` | (required) | GCP project ID |
| `region` | `string` | (required) | Bucket location |
| `bucket_name` | `string` | (required) | Globally unique primary bucket name |
| `allowed_members` | `list(string)` | (required) | Members allowed object access |
| `kms_key_id` | `string` | (required) | CMEK resource ID |
| `force_destroy` | `bool` | `false` | Allow deleting non-empty buckets |
| `enable_inventory_report` | `bool` | `false` | Weekly inventory report |
| `insights_service_agent_member` | `string` | `""` | Storage Insights agent (if inventory enabled) |
| `labels` | `map(string)` | `{}` | Labels |

## Outputs

| Name | Description |
|------|-------------|
| `bucket_name` | Primary bucket name |
| `bucket_url` | `gs://` URL |
| `log_bucket_name` | Access-log bucket name |
| `inventory_bucket_name` | Inventory bucket (null when disabled) |
