# Compute Module - Main Configuration
# Launches a Compute Engine VM with a CMEK-encrypted boot disk, a dedicated
# least-privilege service account, Shielded VM, OS Login and no public IP.
# SSH is only possible through Identity-Aware Proxy (IAP) TCP forwarding.
#
# AWS -> GCP mapping:
#   EC2 t3.micro               -> e2-micro (always-free tier in us-central1/us-east1/us-west1)
#   Encrypted EBS (KMS)        -> boot disk with kms_key_self_link (CMEK)
#   IAM instance profile       -> dedicated service account (logWriter + metricWriter)
#   Security group SSH rule    -> firewall rule: tcp/22 from IAP range to tagged VMs
#   SSM Session Manager        -> IAP TCP forwarding + OS Login (IAM-based SSH)
#   IMDSv2                     -> GCE metadata server always requires the
#                                 Metadata-Flavor header (SSRF mitigation built in)
#   CloudWatch agent           -> Google Cloud Ops Agent

locals {
  vm_name = "${var.name_prefix}-vm"
  ssh_tag = "ssh-iap"
}

# =============================================================================
# SERVICE ACCOUNT - Least privilege
# Only allowed to write logs and metrics. No storage, compute or project-wide
# permissions. Replaces the default Compute Engine SA (which has Editor).
# =============================================================================

resource "google_service_account" "vm" {
  project      = var.project_id
  account_id   = "${var.name_prefix}-vm-sa"
  display_name = "Least-privilege SA for ${local.vm_name}"
}

resource "google_project_iam_member" "vm_log_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.vm.email}"
}

resource "google_project_iam_member" "vm_metric_writer" {
  project = var.project_id
  role    = "roles/monitoring.metricWriter"
  member  = "serviceAccount:${google_service_account.vm.email}"
}

# =============================================================================
# FIREWALL - SSH only from the IAP TCP-forwarding range
# Never 0.0.0.0/0. With no external IP on the VM, the only path in is through
# IAP, which authenticates the caller with Google identity + IAM first.
# =============================================================================

resource "google_compute_firewall" "ssh" {
  name        = "${var.name_prefix}-allow-ssh-iap"
  project     = var.project_id
  network     = var.network_id
  direction   = "INGRESS"
  priority    = 1000
  target_tags = [local.ssh_tag]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = var.ssh_source_ranges

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

# Members allowed to open IAP tunnels and log in via OS Login.
resource "google_project_iam_member" "iap_tunnel" {
  for_each = toset(var.ssh_members)

  project = var.project_id
  role    = "roles/iap.tunnelResourceAccessor"
  member  = each.value
}

resource "google_project_iam_member" "os_login" {
  for_each = toset(var.ssh_members)

  project = var.project_id
  role    = "roles/compute.osLogin"
  member  = each.value
}

# =============================================================================
# VM INSTANCE
# =============================================================================

resource "google_compute_instance" "this" {
  name         = local.vm_name
  project      = var.project_id
  zone         = var.zone
  machine_type = var.machine_type

  tags = [local.ssh_tag, "egress-https"]

  boot_disk {
    kms_key_self_link = var.kms_key_id
    auto_delete       = true

    initialize_params {
      image = var.image
      size  = 20
      type  = "pd-standard" # always-free tier covers 30 GB pd-standard
    }
  }

  network_interface {
    subnetwork = var.subnet_id
    # No access_config block => no external IP address.
  }

  service_account {
    email  = google_service_account.vm.email
    scopes = ["cloud-platform"] # access is constrained by the SA's IAM roles
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  metadata = {
    enable-oslogin         = "TRUE" # SSH keys tied to IAM identities, not metadata
    block-project-ssh-keys = "TRUE"
    serial-port-enable     = "FALSE"
  }

  # Installs the Ops Agent and ships the systemd journal (sshd auth events)
  # to Cloud Logging under log name "journald" for brute-force detection.
  metadata_startup_script = file("${path.module}/startup.sh")

  labels = var.labels

  allow_stopping_for_update = true

  depends_on = [
    google_project_iam_member.vm_log_writer,
    google_project_iam_member.vm_metric_writer,
  ]
}
