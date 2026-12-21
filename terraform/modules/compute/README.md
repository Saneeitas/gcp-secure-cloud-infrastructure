# Compute Module

## Purpose

An e2-micro Compute Engine VM (free tier) with:
- **CMEK-encrypted** boot disk (20 GB pd-standard)
- **No external IP**: SSH only through **IAP** (`35.235.240.0/20`) with **OS Login**, project SSH keys blocked
- **Shielded VM** (secure boot, vTPM, integrity monitoring), serial port disabled
- A dedicated service account limited to `logging.logWriter` + `monitoring.metricWriter`
- A startup script that installs the Ops Agent and ships the systemd journal (sshd events) as log `journald`

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_id` | `string` | (required) | GCP project ID |
| `zone` | `string` | (required) | VM zone |
| `name_prefix` | `string` | (required) | Name prefix |
| `machine_type` | `string` | `"e2-micro"` | Machine type |
| `image` | `string` | `"debian-cloud/debian-12"` | Boot image |
| `network_id` | `string` | (required) | VPC ID |
| `subnet_id` | `string` | (required) | Subnet ID |
| `kms_key_id` | `string` | (required) | CMEK for boot disk |
| `ssh_source_ranges` | `list(string)` | `["35.235.240.0/20"]` | Allowed SSH sources (never `0.0.0.0/0`) |
| `ssh_members` | `list(string)` | `[]` | Members granted IAP tunnel + OS Login |
| `labels` | `map(string)` | `{}` | Labels |

## Outputs

| Name | Description |
|------|-------------|
| `instance_id` / `instance_name` | VM identifiers |
| `service_account_email` | VM service account |
| `ssh_command` | `gcloud compute ssh ... --tunnel-through-iap` |
