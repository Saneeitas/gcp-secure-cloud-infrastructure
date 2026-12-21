#!/usr/bin/env bash
# One-time setup for Infrastructure Manager deployments:
#   1. Enables the Infrastructure Manager (config.googleapis.com) API
#   2. Creates a dedicated deployer service account
#   3. Grants it roles/config.agent plus the predefined roles needed to manage
#      the resources in this stack (no basic Owner/Editor role)
#
# Usage:
#   PROJECT_ID=my-project ./setup.sh
#
# Requires: gcloud authenticated as a user who can manage IAM on the project.

set -euo pipefail

: "${PROJECT_ID:?Set PROJECT_ID to the target GCP project}"
SA_NAME="${SA_NAME:-infra-manager-deployer}"
SA_EMAIL="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

ROLES=(
  roles/config.agent                       # run Infra Manager deployments
  roles/serviceusage.serviceUsageAdmin     # enable project APIs
  roles/resourcemanager.projectIamAdmin    # project IAM grants + audit config
  roles/iam.serviceAccountAdmin            # create workload service accounts
  roles/iam.serviceAccountUser             # attach SAs to VM / function
  roles/cloudkms.admin                     # key ring, key, key IAM
  roles/compute.admin                      # VPC, firewall, NAT, VM
  roles/storage.admin                      # buckets + bucket IAM
  roles/secretmanager.admin                # secret + version
  roles/logging.admin                      # log bucket, sink, log metric
  roles/monitoring.admin                   # alert policies, channels
  # Optional features (harmless if unused):
  roles/cloudfunctions.admin               # auto-remediation function
  roles/run.admin                          # function's Cloud Run service IAM
  roles/eventarc.admin                     # audit-log trigger
  roles/storageinsights.admin              # inventory report config
)

echo "==> Enabling Infrastructure Manager API in ${PROJECT_ID}"
gcloud services enable config.googleapis.com --project "${PROJECT_ID}"

if ! gcloud iam service-accounts describe "${SA_EMAIL}" --project "${PROJECT_ID}" >/dev/null 2>&1; then
  echo "==> Creating service account ${SA_EMAIL}"
  gcloud iam service-accounts create "${SA_NAME}" \
    --project "${PROJECT_ID}" \
    --display-name "Infrastructure Manager deployer"
fi

for role in "${ROLES[@]}"; do
  echo "==> Granting ${role}"
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member "serviceAccount:${SA_EMAIL}" \
    --role "${role}" \
    --condition None \
    --quiet >/dev/null
done

echo ""
echo "Done. Deployer service account: ${SA_EMAIL}"
