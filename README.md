# GCP Secure Cloud Infrastructure

[![CI](https://github.com/Saneeitas/gcp-secure-cloud-infrastructure/actions/workflows/ci.yml/badge.svg)](https://github.com/Saneeitas/gcp-secure-cloud-infrastructure/actions/workflows/ci.yml)

A secure, monitored Google Cloud environment (Cloud Storage, VPC firewalling, Cloud KMS, Cloud Audit Logs, Cloud Monitoring), codified in **Terraform** and deployable two ways: with the **Terraform CLI** or with **Google Cloud Infrastructure Manager**, GCP's native managed IaC service.

## Project Status

**Complete and verified.** Both deployment paths have been applied to a real GCP project, every control was tested, and both teardowns left no stack resources behind.

| Area | Status |
|---|---|
| Core stack (KMS, network, storage, compute, monitoring) | ✅ Deployed and tested with the Terraform CLI (53 resources) |
| Infrastructure Manager workflow | ✅ Preview, apply and delete tested (84 resources) |
| Auto-remediation (`enable_auto_remediation`) | ✅ Restored bucket drift in ~4 s |
| Inventory report (`enable_inventory_report`) | ✅ Report config created; first scheduled report not observed (runs a day after deploy) |
| Policy as code | ✅ 17/17 pass on real plans; all 15 seeded violations caught |
| CI (GitHub Actions) | ✅ fmt, validate on Terraform 1.5.7, policy self-test, shellcheck |
| Remote state bootstrap | ⚪ Validated, not deployed |
| Paulo / Mary / Sofia access tests | ⚪ Documented approach; not run with separate test identities |

See [Verified Deployment](#verified-deployment) for the individual test results and [Known Limitations](#known-limitations) for GCP behaviours to be aware of.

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

## GCP Services Used

| Control | GCP service / feature |
|---|---|
| Private data store | Cloud Storage with public access prevention `enforced` and uniform bucket-level access |
| Least-privilege data access | Bucket IAM (`objectViewer` + `objectCreator`) for named members only |
| Encryption at rest | Cloud KMS customer-managed keys (CMEK) with 90-day rotation |
| Key separation of duties | Key-level IAM: `cloudkms.admin` vs. `cryptoKeyEncrypterDecrypter` |
| Data access logging | Cloud Storage usage/storage logs + Cloud Audit Logs (Data Access) |
| Asset inventory | Storage Insights inventory reports (optional) |
| Network segmentation | Custom-mode VPC with management and workload subnets |
| Default-deny networking | Priority-65534 deny-all ingress and egress firewall rules, tag-scoped allow rules |
| Network visibility | VPC Flow Logs + firewall rule logging |
| Port blocking / L4 policy | Global network firewall policy (Cloud NGFW Essentials) |
| Controlled egress | Cloud NAT (no public IPs on VMs) |
| Hardened compute | Compute Engine e2-micro, CMEK boot disk, Shielded VM |
| Workload identity | Dedicated service account (`logging.logWriter`, `monitoring.metricWriter`) |
| Administrative access | Identity-Aware Proxy TCP forwarding + OS Login |
| Log retention | Cloud Logging bucket with 90-day retention + log sink |
| Threat detection | Log-based metric + Cloud Monitoring alert policy (SSH brute force) |
| Change detection | Log-match alert on bucket metadata / IAM changes |
| Auto-remediation | Eventarc audit-log trigger → Cloud Function (gen2) |
| Secrets | Secret Manager with user-managed replication and CMEK |
| Notifications | Cloud Monitoring email notification channel |
| Infrastructure as code | Terraform, deployable via CLI or Infrastructure Manager |
| Remote state | GCS backend (native locking) |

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
│   ├── scripts/                # Format / validate / policy scripts + policy self-test
│   └── README.md
│
├── .github/workflows/ci.yml    # fmt, validate (Terraform 1.5.7), policy self-test, shellcheck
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

## Verified Deployment

The stack was deployed end to end in `us-central1` twice: with the Terraform CLI (core stack, 53 resources) and with Infrastructure Manager (all optional features, 84 resources). Each control was exercised, then the stack was removed with `terraform destroy` and `deploy.sh delete` respectively.

| Control | Test | Result |
|---|---|---|
| Public access prevention | Grant `allUsers` objectViewer on the primary bucket | Rejected, policy unchanged |
| CMEK, bucket | Upload an object and inspect `kms_key` | Encrypted with the project CMEK |
| CMEK, disk and secret | Describe the VM boot disk and the Secret Manager replica | Both use the project CMEK |
| No public IP | Describe the VM network interface | No access config (no external IP) |
| Shielded VM | Describe `shieldedInstanceConfig` | Secure boot, vTPM and integrity monitoring on |
| IAP + OS Login | `gcloud compute ssh --tunnel-through-iap` | Login as the IAM identity's POSIX user |
| Egress allow-list | `curl` from the VM to ports 443 / 80 / 8080 | 443 allowed; 80 and 8080 blocked |
| Metadata protection | Query the metadata server without `Metadata-Flavor` | HTTP 403 |
| SSH brute-force detection | 8 invalid-user SSH attempts | Events in Cloud Logging and the 90-day security bucket; metric counted 16 log lines (threshold 5) |
| Drift detection | Toggle bucket versioning off and on | `storage.buckets.update` audit events with the principal recorded |
| Data Access audit logs | Read and write objects | `storage.objects.get` / `create` logged |
| Policy as code | Conftest against the real plan, plus the fixture self-test | 17/17 pass on the plan; all 15 seeded violations caught |
| Infrastructure Manager | `deploy.sh preview` + `apply` with all optional features on | Deployment ACTIVE, 84 managed resources; 17/17 policies pass on the exported preview plan |
| Auto-remediation | Disable bucket versioning | Cloud Function restored it within ~4 s; its own follow-up event was a no-op (no loop) |
| Inventory report | Describe Storage Insights report config | Weekly CSV report scheduled into the inventory bucket |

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

## Known Limitations

- **KMS key rings can't be deleted.** GCP keeps key rings forever. On teardown, key versions are scheduled for destruction after 24 hours and the empty key ring remains at no cost. Names carry a random suffix, so redeploying works.
- **Log buckets are soft-deleted** for 7 days after teardown. Their IDs also carry a random suffix.
- **The storage audit config is authoritative.** `google_project_iam_audit_config` replaces any existing Data Access log settings for `storage.googleapis.com` in the project. This is another reason to use a dedicated project.
- **Service-created leftovers.** Infrastructure Manager and Cloud Functions create their own staging and source buckets and an Artifact Registry repository (`gcf-artifacts`). These sit outside the Terraform state and survive teardown. They cost a few cents a month at most; delete the project for a fully clean slate.
- **First-deploy propagation.** New log-based metrics and the Eventarc service agent take time to propagate. The code waits for both (`time_sleep`), but on a brand-new project a first apply can still need one re-run.
- **IAP/OS Login** requires the deploying identity, or the members in `ssh_members`, to hold the IAP tunnel and OS Login roles. Project owners already have them.

## Prerequisites

- Google Cloud SDK (`gcloud`)
- Terraform >= 1.5.7
- A GCP project with billing enabled, and Owner (or equivalent) on it
- Optional: [conftest](https://www.conftest.dev/install/) for policy checks

## License

This project is for portfolio/educational purposes.
