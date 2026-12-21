# Infrastructure Manager Deployment

[Infrastructure Manager](https://cloud.google.com/infrastructure-manager/docs/overview) (Infra Manager) is Google Cloud's managed infrastructure-as-code service, the GCP counterpart to AWS CloudFormation. It runs Terraform for you inside Google-managed Cloud Build, stores and locks state, keeps a revision history, and runs as a dedicated service account.

It replaces **Cloud Deployment Manager** (YAML/Jinja), which lost support on 2026-04-01 and isn't available to new organizations.

This folder deploys the **same Terraform code** as [`../terraform/environments/dev`](../terraform/environments/dev). There's one source of truth with two ways to deploy it.

## How It Works

```
deploy.sh
  ├─ stages environments/dev/*.tf + modules/ into one directory
  │    (Infra Manager can't follow module paths outside the uploaded folder)
  ├─ rewrites "../../modules/x" → "./modules/x", drops backend.tf
  └─ gcloud infra-manager deployments apply --local-source <staged dir>
         └─ Cloud Build runs terraform init/plan/apply as the deployer SA
               └─ state + revisions stored by Infra Manager
```

## 1. One-Time Setup

```bash
cd infra-manager
PROJECT_ID=your-project ./setup.sh
```

This enables `config.googleapis.com` and creates `infra-manager-deployer@PROJECT.iam.gserviceaccount.com`. That service account gets `roles/config.agent` plus only the predefined admin roles for the services in this stack (no Owner or Editor).

`roles/resourcemanager.projectIamAdmin` is included because the stack grants project roles and sets the Cloud Storage audit config. Treat this service account as privileged.

## 2. Inputs

Infra Manager reads a `.tfvars` file. By default the script reuses the Terraform CLI file:

```bash
cp ../terraform/environments/dev/terraform.tfvars.example ../terraform/environments/dev/terraform.tfvars
# edit values
```

Or point to another file with `INPUTS_FILE=/path/to/inputs.tfvars`. Files matching `*.tfvars` are git-ignored.

## 3. Preview, Apply, Inspect

```bash
PROJECT_ID=your-project ./deploy.sh preview   # like terraform plan
PROJECT_ID=your-project ./deploy.sh apply     # create / update
PROJECT_ID=your-project ./deploy.sh status    # deployment + managed resources
```

To run the policy-as-code checks against an Infra Manager preview:

```bash
gcloud infra-manager previews export projects/P/locations/us-central1/previews/NAME --file=tfplan
terraform show -json tfplan.tfplan > tfplan.json    # run from an initialised copy of the root
../terraform/scripts/run-policy-tests.sh tfplan.json
```

## 4. Delete

```bash
PROJECT_ID=your-project ./deploy.sh delete
```

The same GCP deletion caveats apply as for the CLI workflow: KMS key rings persist, and log buckets are soft-deleted for 7 days. See [`../terraform/README.md`](../terraform/README.md#teardown).

## Settings

| Env var | Default | Purpose |
|---|---|---|
| `PROJECT_ID` | (required) | Target project |
| `REGION` | `us-central1` | Infra Manager location |
| `DEPLOYMENT` | `gcp-secure-infra-dev` | Deployment name |
| `INPUTS_FILE` | `../terraform/environments/dev/terraform.tfvars` | Terraform inputs |
| `TF_VERSION` | `1.5.7` | `--tf-version-constraint` |
| `SA_NAME` | `infra-manager-deployer` | Deployer service account |

## CloudFormation → Infra Manager

| CloudFormation | Infrastructure Manager |
|---|---|
| Template (YAML/JSON) | Terraform configuration |
| Stack | Deployment |
| Change set | Preview |
| Stack events / history | Revisions + Cloud Build logs |
| Service role | Deployer service account |
| `Fn::ImportValue` across stacks | Module outputs within one deployment |
| Drift detection | Preview against the current deployment |
