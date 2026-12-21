# GCP Secure Cloud Infrastructure

A secure, monitored Google Cloud environment (Cloud Storage, VPC firewalling, Cloud KMS, Cloud Audit Logs, Cloud Monitoring), codified in **Terraform** and deployable two ways: with the **Terraform CLI** or with **Google Cloud Infrastructure Manager**, GCP's native managed IaC service.

This is the GCP port of the [AWS Secure Cloud Infrastructure](https://github.com/Saneeitas/aws-secure-cloud-infrastructure) project. It implements the same architecture and security requirements with GCP-native controls.

## Scenario

As a **cloud security specialist at AnyCompany Financial Bank**, I was tasked by the Director of IT with securing the company's cloud resources. The bank provides checking and savings accounts, credit cards, loans and investment products. All of these rely on **personally identifiable information (PII)** such as account numbers, contact details and personal IDs.

Key areas to secure:
- **Cloud Storage buckets** storing sensitive financial data
- **The network** hosting workloads (VPC, subnets, firewalls)
- **Encryption keys** protecting data at rest

Controls follow the **Google Cloud Architecture Framework (security pillar)**, the **principle of least privilege**, and internal IT standards.

### Access Testing Approach

Access is tested with test identities (for example, Google accounts or service accounts standing in for **Paulo**, **Mary** and **Sofia**):
- **Paulo** and **Mary** are account managers. Paulo is placed in `allowed_members`; Mary is not. This verifies that bucket IAM, KMS key IAM and firewall rules work independently.
- **Sofia** is a financial advisor, used to test KMS key usage (`cryptoKeyEncrypterDecrypter`) separately from key administration (`cloudkms.admin`).

### Solution Requirements

| Requirement | Description | Phase(s) |
|-------------|-------------|----------|
| **R1** | Design | Phase 2 |
| **R2** | Optimize cost | Phase 2 |
| **R3** | Restrict access | Phases 1, 2, 3 |
| **R4** | Enforce compliance | Phases 3, 4 |
| **R5** | Encrypt data | Phase 3 |
| **R6** | Withstand penetration testing | Phase 2 |
| **R7** | Monitor and log user activity | Phases 1, 4 |
| **R8** | Generate alert and change management notifications | Phase 4 |

### Project Phases

| Phase | Focus | Key Deliverables |
|-------|-------|-----------------|
| **Phase 1** | Cloud Storage Data Protection | Public access prevention, uniform bucket-level access, least-privilege IAM, versioning, usage logs, inventory |
| **Phase 2** | Network Security | Custom VPC segmentation, deny-all firewall rules, IAP-only SSH, VPC Flow Logs, Cloud NAT, network firewall policy |
| **Phase 3** | Cloud KMS Encryption | CMEK, 90-day rotation, admin/usage separation, CMEK on buckets, disks and secrets |
| **Phase 4** | Monitoring & Compliance | Data Access audit logs, 90-day security log bucket, SSH brute-force alerting, bucket drift alerting, auto-remediation, Secret Manager |

## Highlights

- Layered defense in depth: project IAM + bucket IAM + KMS key IAM + public access prevention
- **No public IPs**: SSH only through Identity-Aware Proxy with OS Login (IAM-bound SSH keys)
- Customer-managed encryption keys (CMEK) with 90-day rotation on buckets, VM disks and secrets
- Deny-all ingress *and* egress firewall baseline with explicit, logged allow rules
- Cloud NGFW network firewall policy (Essentials tier, no extra charge), evaluated before VPC rules
- Event-driven auto-remediation: Audit Log → Eventarc → Cloud Function restores the bucket baseline
- Policy as code (OPA/Conftest) for encryption, public access, SSH exposure, primitive roles, labels and cost
- Close to $0 running cost: e2-micro free tier, no paid security SKUs

## AWS → GCP Service Mapping

| AWS (original) | GCP (this repo) |
|---|---|
| S3 bucket + Block Public Access | Cloud Storage bucket + public access prevention `enforced` |
| S3 bucket policy (principal allow list) | Bucket IAM (`objectViewer` + `objectCreator`) for named members, uniform bucket-level access |
| SSE-KMS + bucket keys | CMEK (`default_kms_key_name`) |
| S3 server access logging | Cloud Storage usage/storage logs to a dedicated log bucket |
| S3 Inventory | Storage Insights inventory reports (optional) |
| KMS key + key policy | Cloud KMS key ring/key + key-level IAM (admin vs. encrypter/decrypter) |
| VPC, subnets, NACLs | Custom-mode VPC, regional subnets, priority-65534 deny-all firewall rules |
| Security groups | Tag-scoped VPC firewall allow rules |
| VPC Flow Logs | Subnet flow logs (Cloud Logging) |
| AWS Network Firewall | Global network firewall policy (Cloud NGFW Essentials) |
| EC2 + encrypted EBS | Compute Engine e2-micro + CMEK boot disk, Shielded VM |
| IAM instance profile | Dedicated service account (`logging.logWriter`, `monitoring.metricWriter`) |
| SSM Session Manager | IAP TCP forwarding + OS Login |
| IMDSv2 | GCE metadata server (always requires the `Metadata-Flavor` header) |
| CloudTrail S3 data events | Cloud Audit Logs: Data Access logs for `storage.googleapis.com` |
| CloudWatch Logs (90 days) | Cloud Logging bucket with 90-day retention + log sink |
| Metric filter + alarm | Log-based metric + Cloud Monitoring alert policy |
| SNS email | Monitoring email notification channel |
| AWS Config rule | Log-match alert on bucket metadata / IAM changes |
| Config remediation (SSM Automation) | Eventarc audit-log trigger → Cloud Function (gen2) |
| Secrets Manager + KMS | Secret Manager, user-managed replication with CMEK |
| CloudFormation | Infrastructure Manager (managed Terraform; Deployment Manager lost support on 2026-04-01) |
| S3 + DynamoDB remote state | GCS backend (native locking) |

## Repository Structure

```
.
├── terraform/                  # Terraform implementation (single source of truth)
│   ├── environments/dev/       # Dev environment root module
│   ├── modules/
│   │   ├── kms/                # Key ring, CMEK, rotation, key IAM
│   │   ├── storage/            # Hardened bucket, log bucket, IAM, inventory
│   │   ├── network/            # VPC, subnets, firewall, flow logs, NAT, firewall policy
│   │   ├── compute/            # VM, CMEK disk, service account, IAP SSH
│   │   └── monitoring/         # Audit logs, log bucket, alerts, remediation, Secret Manager
│   ├── bootstrap/              # Standalone: GCS bucket for remote state
│   ├── policies/               # OPA/Conftest policy-as-code
│   ├── scripts/                # Format / validate / policy scripts
│   └── README.md
│
├── infra-manager/              # Google Cloud Infrastructure Manager workflow
│   ├── setup.sh                # API + least-privilege deployer service account
│   ├── deploy.sh               # preview | apply | status | delete
│   └── README.md
│
└── README.md                   # This file
```

## Security Domains

| Domain | Controls |
|--------|----------|
| **Data Protection** | Public access prevention, uniform bucket-level access, named-member IAM only, versioning, CMEK, usage logs, inventory |
| **Network Security** | Custom VPC segmentation, deny-all ingress/egress, HTTPS-only egress via Cloud NAT, VPC Flow Logs, firewall rule logging, network firewall policy |
| **Encryption** | Cloud KMS CMEK, 90-day rotation, separated admin/usage IAM, service-agent-scoped grants |
| **Compute** | No external IP, IAP-only SSH, OS Login, Shielded VM (secure boot, vTPM, integrity monitoring), dedicated least-privilege SA, serial port disabled |
| **Monitoring & Compliance** | Data Access audit logs, 90-day security log bucket, SSH brute-force alert, bucket drift alert, auto-remediation, CMEK Secret Manager |

## Quick Start

Use a **dedicated GCP project** with billing enabled so teardown can't affect anything else.

```bash
gcloud auth login
gcloud auth application-default login
gcloud config set project YOUR_PROJECT_ID
```

### Option A: Terraform CLI

```bash
cd terraform/environments/dev
cp terraform.tfvars.example terraform.tfvars   # fill in your values
terraform init
terraform plan
terraform apply
```

See [`terraform/README.md`](terraform/README.md) for remote state, policy checks, testing and teardown.

### Option B: Infrastructure Manager

```bash
cd infra-manager
PROJECT_ID=YOUR_PROJECT_ID ./setup.sh            # once
PROJECT_ID=YOUR_PROJECT_ID ./deploy.sh preview
PROJECT_ID=YOUR_PROJECT_ID ./deploy.sh apply
```

See [`infra-manager/README.md`](infra-manager/README.md).

## Implementation Comparison

| Aspect | Terraform CLI | Infrastructure Manager |
|--------|---------------|------------------------|
| Where Terraform runs | Your machine / CI | Google-managed Cloud Build |
| State | Local, or GCS backend (bootstrap) | Managed and locked by Infra Manager |
| Identity | Your user / ADC | Dedicated deployer service account |
| Plan | `terraform plan` | `gcloud infra-manager previews create` |
| History / audit | Your CI logs | Revisions + Cloud Audit Logs |
| Drift detection | `terraform plan` | Preview against the deployment |
| Terraform version | Any >= 1.5.7 | Pinned via `--tf-version-constraint` |

## Cost

Designed to run at close to **$0** in `us-central1`:
- e2-micro VM and 20 GB pd-standard disk: always-free tier
- Cloud KMS: ~$0.06/month per active key version
- Cloud NAT: ~$0.0014/hour for one VM plus $0.045/GiB processed
- Logging/Monitoring: within free allotments at this scale
- Network firewall policy (Essentials): no extra charge

Cloud NGFW **Enterprise** endpoints (~$1.75/hour) are intentionally not used, and the `cost_gate` policy blocks them.

## Prerequisites

- Google Cloud SDK (`gcloud`)
- Terraform >= 1.5.7
- A GCP project with billing enabled, and Owner (or equivalent) on it
- Optional: [conftest](https://www.conftest.dev/install/) for policy checks

## License

This project is for portfolio/educational purposes.
