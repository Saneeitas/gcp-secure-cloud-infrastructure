# Dev Environment - Main Configuration
# Enables required APIs, resolves Google service agents for CMEK, and wires
# the child modules together with common labels and inter-module dependencies.

provider "google" {
  project = var.project_id
  region  = var.region
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
}

locals {
  zone        = coalesce(var.zone, "${var.region}-a")
  name_prefix = var.project_name

  # GCP labels must be lowercase; keys mirror the AWS tag set.
  common_labels = {
    project     = var.project_name
    environment = var.environment
    owner       = var.owner
    managed_by  = "terraform"
  }

  base_services = [
    "cloudresourcemanager.googleapis.com",
    "serviceusage.googleapis.com",
    "iam.googleapis.com",
    "compute.googleapis.com",
    "cloudkms.googleapis.com",
    "storage.googleapis.com",
    "secretmanager.googleapis.com",
    "logging.googleapis.com",
    "monitoring.googleapis.com",
    "iap.googleapis.com",
  ]

  inventory_services = var.enable_inventory_report ? ["storageinsights.googleapis.com"] : []

  remediation_services = var.enable_auto_remediation ? [
    "cloudfunctions.googleapis.com",
    "cloudbuild.googleapis.com",
    "run.googleapis.com",
    "eventarc.googleapis.com",
    "artifactregistry.googleapis.com",
    "pubsub.googleapis.com",
  ] : []

  services = toset(concat(local.base_services, local.inventory_services, local.remediation_services))
}

# =============================================================================
# PROJECT APIS
# disable_on_destroy = false so tearing down this stack never disables APIs
# that other workloads in the project might rely on.
# =============================================================================

resource "google_project_service" "this" {
  for_each = local.services

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# =============================================================================
# SERVICE AGENTS - Google-managed identities that perform CMEK encryption
# =============================================================================

data "google_project" "this" {
  project_id = var.project_id
}

data "google_storage_project_service_account" "gcs" {
  project = var.project_id

  depends_on = [google_project_service.this]
}

resource "google_project_service_identity" "secretmanager" {
  provider = google-beta

  project = var.project_id
  service = "secretmanager.googleapis.com"

  depends_on = [google_project_service.this]
}

resource "google_project_service_identity" "storageinsights" {
  provider = google-beta
  count    = var.enable_inventory_report ? 1 : 0

  project = var.project_id
  service = "storageinsights.googleapis.com"

  depends_on = [google_project_service.this]
}

locals {
  cmek_service_agents = {
    storage       = "serviceAccount:${data.google_storage_project_service_account.gcs.email_address}"
    compute       = "serviceAccount:service-${data.google_project.this.number}@compute-system.iam.gserviceaccount.com"
    secretmanager = google_project_service_identity.secretmanager.member
  }
}

# =============================================================================
# KMS MODULE - Must be provisioned first (other modules depend on key ID)
# =============================================================================

module "kms" {
  source = "../../modules/kms"

  project_id            = var.project_id
  region                = var.region
  name_prefix           = local.name_prefix
  admin_members         = var.kms_admin_members
  usage_members         = var.allowed_members
  service_agent_members = local.cmek_service_agents
  labels                = local.common_labels

  depends_on = [google_project_service.this]
}

# =============================================================================
# NETWORK MODULE - VPC, subnets, flow logs, firewall, NAT, firewall policy
# =============================================================================

module "network" {
  source = "../../modules/network"

  project_id              = var.project_id
  region                  = var.region
  name_prefix             = local.name_prefix
  management_subnet_cidr  = var.management_subnet_cidr
  workload_subnet_cidr    = var.workload_subnet_cidr
  enable_cloud_nat        = var.enable_cloud_nat
  enable_network_firewall = var.enable_network_firewall
  firewall_drop_port      = var.firewall_drop_port

  depends_on = [google_project_service.this]
}

# =============================================================================
# STORAGE MODULE - Depends on KMS for CMEK
# =============================================================================

module "storage" {
  source = "../../modules/storage"

  project_id                    = var.project_id
  region                        = var.region
  bucket_name                   = var.bucket_name
  allowed_members               = var.allowed_members
  kms_key_id                    = module.kms.key_id
  force_destroy                 = var.force_destroy
  enable_inventory_report       = var.enable_inventory_report
  insights_service_agent_member = var.enable_inventory_report ? google_project_service_identity.storageinsights[0].member : ""
  labels                        = local.common_labels
}

# =============================================================================
# COMPUTE MODULE - Depends on KMS (disk CMEK) and Network (VPC/subnet)
# =============================================================================

module "compute" {
  source = "../../modules/compute"

  project_id   = var.project_id
  zone         = local.zone
  name_prefix  = local.name_prefix
  machine_type = var.machine_type
  network_id   = module.network.network_id
  subnet_id    = module.network.workload_subnet_id
  kms_key_id   = module.kms.key_id
  ssh_members  = var.ssh_members
  labels       = local.common_labels
}

# =============================================================================
# MONITORING MODULE - Depends on Storage, KMS and Compute outputs
# =============================================================================

module "monitoring" {
  source = "../../modules/monitoring"

  project_id              = var.project_id
  region                  = var.region
  name_prefix             = local.name_prefix
  bucket_name             = module.storage.bucket_name
  log_bucket_name         = module.storage.log_bucket_name
  kms_key_id              = module.kms.key_id
  instance_id             = module.compute.instance_id
  notification_email      = var.notification_email
  enable_auto_remediation = var.enable_auto_remediation
  labels                  = local.common_labels
}
