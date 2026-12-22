# GCP Secure Cloud Infrastructure - Terraform

A modular Terraform codebase implementing defense in depth across four domains: data protection (Cloud Storage), network security (VPC firewalling + Cloud NGFW policy), encryption (Cloud KMS) and monitoring/compliance (Cloud Audit Logs, Cloud Monitoring, Eventarc remediation).

## Architecture Overview

```
┌──────────────────────────────────────────────────────────────────┐
│                     Dev Environment (Root)                         │
│   APIs (google_project_service) + CMEK service agents              │
│                                                                    │
│  ┌─────────┐    ┌───────────┐    ┌─────────┐    ┌───────────┐     │
│  │   KMS   │───▶│  Storage  │    │ Network │───▶│  Compute  │     │
│  │ Module  │──┐ │  Module   │    │ Module  │    │  Module   │     │
│  └─────────┘  │ └─────┬─────┘    └─────────┘    └─────┬─────┘     │
│               │       │      ┌────────────┐           │           │
│               └───────┴─────▶│ Monitoring │◀──────────┘           │
│                              │   Module   │                       │
│                              └────────────┘                       │
└──────────────────────────────────────────────────────────────────┘

┌──────────────────────────┐
│  Bootstrap (Standalone)  │  ← GCS bucket for remote state
└──────────────────────────┘
```

**Module dependencies:**
1. **Root** enables APIs and resolves the Cloud Storage, Compute Engine and Secret Manager service agents
2. **KMS** grants those agents encrypt/decrypt and outputs the key ID only after the grants exist
3. **Network** has no dependencies (built in parallel with KMS)
4. **Storage** depends on KMS (CMEK)
5. **Compute** depends on KMS (disk CMEK) and Network (VPC/subnet)
6. **Monitoring** depends on Storage, KMS and Compute

## Deployment

### Prerequisites

- Terraform >= 1.5.7 and the Google Cloud SDK
- A **dedicated** GCP project with billing enabled
- Application Default Credentials for a user with Owner (or equivalent) on the project:
  ```bash
  gcloud auth application-default login
  ```

### Quick Start (Local State)

```bash
cd terraform/environments/dev
cp terraform.tfvars.example terraform.tfvars   # fill in your values
terraform init
terraform plan
terraform apply
```

The first apply enables about 10 APIs. If it fails because an API is still propagating, wait a minute and run `terraform apply` again.

### Opting Into Remote State (Optional)

1. Deploy the bootstrap bucket:
   ```bash
   cd terraform/bootstrap
   terraform init
   terraform apply -var="project_id=YOUR_PROJECT" -var="state_bucket_name=your-unique-state-bucket"
   ```
2. Uncomment the `backend "gcs"` block in `environments/dev/backend.tf` and set the bucket name.
3. Migrate state:
   ```bash
   cd terraform/environments/dev
   terraform init -migrate-state
   ```

The GCS backend locks state natively, so no separate lock table is needed.

To deploy with **Infrastructure Manager** instead, see [`../infra-manager/README.md`](../infra-manager/README.md).

## Optional Features

| Variable | Default | What it adds |
|---|---|---|
| `enable_network_firewall` | `true` | Network firewall policy dropping `firewall_drop_port` (8080) both ways. No extra charge. |
| `enable_cloud_nat` | `true` | Cloud Router + NAT so the VM can install the Ops Agent without a public IP |
| `enable_auto_remediation` | `false` | Eventarc + Cloud Function that restores bucket logging, versioning, PAP, UBLA and CMEK on drift |
| `enable_inventory_report` | `false` | Weekly Storage Insights CSV inventory into a dedicated bucket |

## Validating the Controls After Apply

```bash
cd terraform/environments/dev
BUCKET=$(terraform output -raw bucket_name)

# 1. SSH only via IAP (VM has no external IP)
$(terraform output -raw ssh_command)

# 2. Public access is impossible
gcloud storage buckets add-iam-policy-binding gs://$BUCKET \
  --member=allUsers --role=roles/storage.objectViewer      # → fails: PAP enforced

# 3. Encryption: objects use the CMEK
echo test | gcloud storage cp - gs://$BUCKET/test.txt
gcloud storage objects describe gs://$BUCKET/test.txt --format='value(kms_key)'

# 4. Blocked port: from the VM, egress to tcp/8080 is dropped by the firewall policy
#    (inside the VM)  curl -m 5 http://example.com:8080   → times out

# 5. Drift alert (+ auto-remediation if enabled)
gcloud storage buckets update gs://$BUCKET --no-versioning
#    → email alert; with remediation on, versioning is re-enabled within ~1 minute
gcloud storage buckets describe gs://$BUCKET --format='value(versioning_enabled)'

# 6. Audit trail of data access
gcloud logging read "resource.type=gcs_bucket AND resource.labels.bucket_name=$BUCKET \
  AND logName:data_access" --limit=5
```

To test access as Paulo, Mary or Sofia, add their identities to `allowed_members` (Paulo) or leave them out (Mary), then try `gcloud storage cat` while impersonating each one. KMS key usage can be checked the same way with `gcloud kms encrypt`.

## Policy as Code

```bash
cd terraform/environments/dev
terraform plan -out=tfplan.binary
terraform show -json tfplan.binary > tfplan.json
../../scripts/run-policy-tests.sh tfplan.json
```

To test the policies themselves without a cloud account (this is what CI runs):

```bash
terraform/scripts/test-policies.sh   # compliant fixture passes; non-compliant fixture triggers all 15 denials
```

| Policy | Asserts |
|---|---|
| `kms_rotation` | Every crypto key rotates at least every 90 days |
| `encryption_at_rest` | CMEK on VM boot disks, confidential buckets and every Secret Manager replica |
| `storage_public_access` | PAP enforced and UBLA on every bucket; no `allUsers` / `allAuthenticatedUsers` grants |
| `storage_versioning` | Versioning on confidential buckets |
| `ssh_least_privilege` | No tcp/22 ingress from `0.0.0.0/0`; no external IPs on VMs |
| `no_primitive_roles` | No `owner` / `editor` / `viewer` grants; VMs don't run as the default compute SA |
| `label_completeness` | `project`, `environment`, `owner`, `managed_by` labels on labelled resources |
| `cost_gate` | No paid NGFW Enterprise endpoints; machine types limited to `e2-micro` / `e2-small` |

## Teardown

```bash
cd terraform/environments/dev
terraform destroy
```

Things to know about deletion in GCP:
- **Cloud KMS key rings and keys cannot be deleted.** Key versions are scheduled for destruction (24 hours) and the key ring stays in the project at no cost. Names include a random suffix, so redeploying works.
- **Log buckets** are soft-deleted for 7 days. Their IDs also include a random suffix.
- Buckets that still contain objects need `force_destroy = true`.
- APIs are left enabled (`disable_on_destroy = false`).
- To remove everything, delete the project: `gcloud projects delete YOUR_PROJECT`.

## Project Structure

```
terraform/
├── environments/dev/          # Root module: providers, APIs, service agents, modules
├── modules/
│   ├── kms/                   # Key ring, CMEK, rotation, key IAM
│   ├── storage/               # Primary + log (+ inventory) buckets, IAM
│   ├── network/               # VPC, subnets, firewall, flow logs, NAT, firewall policy
│   ├── compute/               # VM, SA, IAP SSH rule, Ops Agent startup script
│   └── monitoring/            # Audit config, log bucket/sink, alerts, Secret Manager,
│       └── function/          #   remediation Cloud Function source
├── bootstrap/                 # Standalone GCS state bucket
├── policies/                  # Rego policies (conftest)
└── scripts/                   # check-format, validate-modules, run-policy-tests
```
