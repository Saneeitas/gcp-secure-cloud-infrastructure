# KMS Module

## Purpose

Creates a Cloud KMS key ring and a symmetric customer-managed encryption key (CMEK) with automatic 90-day rotation. Key IAM separates **administration** (`roles/cloudkms.admin`) from **usage** (`roles/cloudkms.cryptoKeyEncrypterDecrypter`), so no single principal holds both. It also grants Google service agents (Cloud Storage, Compute Engine, Secret Manager) the encrypter/decrypter role they need for CMEK. The `key_id` output becomes available only after those grants exist.

Key rings can't be deleted in GCP. A random suffix on the key ring name allows redeployment.

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_id` | `string` | (required) | GCP project ID |
| `region` | `string` | (required) | Key ring location (match CMEK resources) |
| `name_prefix` | `string` | (required) | Name prefix |
| `rotation_period` | `string` | `"7776000s"` | Rotation period (1–90 days) |
| `admin_members` | `list(string)` | `[]` | Members granted key administration |
| `usage_members` | `list(string)` | (required) | Members granted encrypt/decrypt |
| `service_agent_members` | `map(string)` | `{}` | Service agents granted encrypt/decrypt |
| `labels` | `map(string)` | `{}` | Labels |

## Outputs

| Name | Description |
|------|-------------|
| `key_id` | Full resource ID of the CMEK |
| `key_ring_id` | Full resource ID of the key ring |
