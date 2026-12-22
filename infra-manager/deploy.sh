#!/usr/bin/env bash
# Deploy the dev environment with Google Cloud Infrastructure Manager.
#
# Infra Manager uploads a single directory and cannot follow module sources
# outside it (../../modules). This script stages the dev root + modules into
# one self-contained directory, rewrites module sources, and excludes
# backend.tf (Infra Manager manages and locks state itself).
#
# Usage:
#   PROJECT_ID=my-project ./deploy.sh preview   # plan only (terraform plan)
#   PROJECT_ID=my-project ./deploy.sh apply     # create / update deployment
#   PROJECT_ID=my-project ./deploy.sh status    # show deployment state
#   PROJECT_ID=my-project ./deploy.sh delete    # destroy all resources
#
# Optional env vars:
#   REGION        Infra Manager location            (default: us-central1)
#   DEPLOYMENT    Deployment name                    (default: gcp-secure-infra-dev)
#   INPUTS_FILE   tfvars inputs file                 (default: ../terraform/environments/dev/terraform.tfvars)
#   TF_VERSION    Terraform version constraint       (default: 1.5.7)
#   SA_NAME       Deployer service account name      (default: infra-manager-deployer)

set -euo pipefail

ACTION="${1:-}"
: "${PROJECT_ID:?Set PROJECT_ID to the target GCP project}"

# Make every gcloud call (including the source staging bucket gcloud creates)
# use the target project, not whatever project is active in gcloud config.
export CLOUDSDK_CORE_PROJECT="$PROJECT_ID"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"

REGION="${REGION:-us-central1}"
DEPLOYMENT="${DEPLOYMENT:-gcp-secure-infra-dev}"
INPUTS_FILE="${INPUTS_FILE:-$REPO_ROOT/terraform/environments/dev/terraform.tfvars}"
TF_VERSION="${TF_VERSION:-1.5.7}"
SA_NAME="${SA_NAME:-infra-manager-deployer}"
SA_ID="projects/${PROJECT_ID}/serviceAccounts/${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"
DEPLOYMENT_ID="projects/${PROJECT_ID}/locations/${REGION}/deployments/${DEPLOYMENT}"

stage() {
  STAGE_DIR="$(mktemp -d)"
  trap 'rm -rf "$STAGE_DIR"' EXIT

  # Root module files (no backend, no local state or tfvars)
  find "$REPO_ROOT/terraform/environments/dev" -maxdepth 1 -name '*.tf' ! -name 'backend.tf' \
    -exec cp {} "$STAGE_DIR/" \;
  cp "$REPO_ROOT/terraform/environments/dev/.terraform.lock.hcl" "$STAGE_DIR/" 2>/dev/null || true

  # Child modules, without any local .terraform caches
  mkdir -p "$STAGE_DIR/modules"
  (cd "$REPO_ROOT/terraform/modules" && tar --exclude='.terraform' -cf - .) | (cd "$STAGE_DIR/modules" && tar -xf -)

  # ../../modules/<name>  ->  ./modules/<name>
  perl -pi -e 's#"\.\./\.\./modules/#"./modules/#g' "$STAGE_DIR"/*.tf

  echo "==> Staged blueprint in $STAGE_DIR"
}

require_inputs() {
  if [ ! -f "$INPUTS_FILE" ]; then
    echo "Inputs file not found: $INPUTS_FILE"
    echo "Copy terraform/environments/dev/terraform.tfvars.example to terraform.tfvars and fill it in,"
    echo "or set INPUTS_FILE=/path/to/inputs.tfvars"
    exit 1
  fi
}

case "$ACTION" in
  preview)
    require_inputs
    stage
    # Preview IDs are limited to 40 characters.
    PREVIEW="$(printf '%.24s' "$DEPLOYMENT")-pv-$(date +%m%d%H%M%S)"
    gcloud infra-manager previews create "projects/${PROJECT_ID}/locations/${REGION}/previews/${PREVIEW}" \
      --service-account "$SA_ID" \
      --local-source "$STAGE_DIR" \
      --inputs-file "$INPUTS_FILE" \
      --tf-version-constraint "$TF_VERSION"
    echo ""
    echo "Export the plan with:"
    echo "  gcloud infra-manager previews export projects/${PROJECT_ID}/locations/${REGION}/previews/${PREVIEW} --file=tfplan"
    ;;

  apply)
    require_inputs
    stage
    gcloud infra-manager deployments apply "$DEPLOYMENT_ID" \
      --service-account "$SA_ID" \
      --local-source "$STAGE_DIR" \
      --inputs-file "$INPUTS_FILE" \
      --tf-version-constraint "$TF_VERSION" \
      --labels "project=gcp-secure-infra,environment=dev,managed_by=infra-manager"
    ;;

  status)
    gcloud infra-manager deployments describe "$DEPLOYMENT_ID"
    echo ""
    gcloud infra-manager resources list --revision "$(gcloud infra-manager deployments describe "$DEPLOYMENT_ID" --format='value(latestRevision)')" \
      --format='table(name.basename(), terraformInfo.address, state)'
    ;;

  delete)
    # Running "deploy.sh delete" is the confirmation; --quiet skips gcloud's
    # interactive prompt so this also works in CI and other non-TTY shells.
    gcloud infra-manager deployments delete "$DEPLOYMENT_ID" --delete-policy=DELETE --quiet
    ;;

  *)
    sed -n '2,24p' "$0"
    exit 1
    ;;
esac
