# Network Module - Main Configuration
# Implements VPC segmentation (management + workload subnets), deny-by-default
# VPC firewall rules, VPC Flow Logs, Cloud NAT for controlled egress, and an
# optional network firewall policy (Cloud NGFW Essentials) with a port block.
#
# AWS -> GCP mapping:
#   VPC / subnets           -> custom-mode VPC / regional subnets
#   NACLs (deny all)        -> lowest-priority deny-all ingress + egress rules
#   Security groups         -> tag-scoped allow rules (see compute module)
#   VPC Flow Logs           -> subnet log_config (delivered to Cloud Logging)
#   AWS Network Firewall    -> global network firewall policy (free tier)

# =============================================================================
# PRIMARY VPC - Management and Workload Segmentation
# =============================================================================

resource "google_compute_network" "primary" {
  name                    = "${var.name_prefix}-vpc"
  project                 = var.project_id
  auto_create_subnetworks = false # custom mode - no default subnets in every region
  routing_mode            = "REGIONAL"

  # Evaluate the network firewall policy before classic VPC rules so its
  # explicit denies cannot be bypassed by a broader VPC allow rule.
  network_firewall_policy_enforcement_order = "BEFORE_CLASSIC_FIREWALL"
}

# Shared flow-log settings: 5-second aggregation, 50% sampling and full
# metadata give good security visibility at a modest logging cost.
locals {
  flow_log_config = {
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = var.flow_log_sampling
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Management subnet - for bastion hosts, admin tooling and jump boxes.
resource "google_compute_subnetwork" "management" {
  name          = "${var.name_prefix}-management-subnet"
  project       = var.project_id
  region        = var.region
  network       = google_compute_network.primary.id
  ip_cidr_range = var.management_subnet_cidr

  # Reach Google APIs (Logging, KMS, Secret Manager) without public IPs.
  private_ip_google_access = true

  log_config {
    aggregation_interval = local.flow_log_config.aggregation_interval
    flow_sampling        = local.flow_log_config.flow_sampling
    metadata             = local.flow_log_config.metadata
  }
}

# Workload subnet - for application instances and services.
resource "google_compute_subnetwork" "workload" {
  name          = "${var.name_prefix}-workload-subnet"
  project       = var.project_id
  region        = var.region
  network       = google_compute_network.primary.id
  ip_cidr_range = var.workload_subnet_cidr

  private_ip_google_access = true

  log_config {
    aggregation_interval = local.flow_log_config.aggregation_interval
    flow_sampling        = local.flow_log_config.flow_sampling
    metadata             = local.flow_log_config.metadata
  }
}

# =============================================================================
# VPC FIREWALL - Deny-all by default (NACL equivalent)
# GCP VPCs already have implied deny-ingress / allow-egress rules. We add
# explicit, logged deny-all rules at priority 65534 so that BOTH directions are
# default-deny and every dropped packet is visible in firewall logs. Specific
# allow rules (lower priority number = evaluated first) open only what is needed.
# =============================================================================

resource "google_compute_firewall" "deny_all_ingress" {
  name      = "${var.name_prefix}-deny-all-ingress"
  project   = var.project_id
  network   = google_compute_network.primary.id
  direction = "INGRESS"
  priority  = 65534

  deny {
    protocol = "all"
  }

  source_ranges = ["0.0.0.0/0"]

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

resource "google_compute_firewall" "deny_all_egress" {
  name      = "${var.name_prefix}-deny-all-egress"
  project   = var.project_id
  network   = google_compute_network.primary.id
  direction = "EGRESS"
  priority  = 65534

  deny {
    protocol = "all"
  }

  destination_ranges = ["0.0.0.0/0"]

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

# Workloads tagged "egress-https" may make outbound HTTPS calls only (Google
# APIs, OS package repositories, Ops Agent). All other egress stays denied.
resource "google_compute_firewall" "allow_egress_https" {
  name        = "${var.name_prefix}-allow-egress-https"
  project     = var.project_id
  network     = google_compute_network.primary.id
  direction   = "EGRESS"
  priority    = 1000
  target_tags = ["egress-https"]

  allow {
    protocol = "tcp"
    ports    = ["443"]
  }

  destination_ranges = ["0.0.0.0/0"]

  log_config {
    metadata = "INCLUDE_ALL_METADATA"
  }
}

# =============================================================================
# CLOUD NAT - Controlled outbound internet without public IPs
# Instances have no external IPs; Cloud NAT provides egress for package
# installation. Inbound connections from the internet remain impossible.
# Cost: ~$0.0014/hr per VM plus $0.045/GiB processed (pennies for a single VM).
# =============================================================================

resource "google_compute_router" "this" {
  count = var.enable_cloud_nat ? 1 : 0

  name    = "${var.name_prefix}-router"
  project = var.project_id
  region  = var.region
  network = google_compute_network.primary.id
}

resource "google_compute_router_nat" "this" {
  count = var.enable_cloud_nat ? 1 : 0

  name                               = "${var.name_prefix}-nat"
  project                            = var.project_id
  region                             = var.region
  router                             = google_compute_router.this[0].name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.workload.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }

  log_config {
    enable = true
    filter = "ERRORS_ONLY"
  }
}

# =============================================================================
# OPTIONAL: NETWORK FIREWALL POLICY (Cloud NGFW Essentials)
# Replaces AWS Network Firewall's stateful rule group. Essentials-tier rules
# (L3/L4 allow/deny) carry no additional charge, unlike AWS Network Firewall
# (~$288/month). Enterprise-tier features (IPS / TLS inspection) are NOT used
# here because they require paid firewall endpoints.
# =============================================================================

resource "google_compute_network_firewall_policy" "this" {
  count = var.enable_network_firewall ? 1 : 0

  name        = "${var.name_prefix}-fw-policy"
  project     = var.project_id
  description = "Explicitly blocks TCP/${var.firewall_drop_port} in both directions"
}

resource "google_compute_network_firewall_policy_rule" "drop_port_egress" {
  count = var.enable_network_firewall ? 1 : 0

  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.this[0].name
  rule_name       = "drop-tcp-${var.firewall_drop_port}-egress"
  description     = "Drop outbound traffic on blocked port"
  priority        = 1000
  direction       = "EGRESS"
  action          = "deny"
  enable_logging  = true

  match {
    dest_ip_ranges = ["0.0.0.0/0"]
    layer4_configs {
      ip_protocol = "tcp"
      ports       = [tostring(var.firewall_drop_port)]
    }
  }
}

resource "google_compute_network_firewall_policy_rule" "drop_port_ingress" {
  count = var.enable_network_firewall ? 1 : 0

  project         = var.project_id
  firewall_policy = google_compute_network_firewall_policy.this[0].name
  rule_name       = "drop-tcp-${var.firewall_drop_port}-ingress"
  description     = "Drop inbound traffic on blocked port"
  priority        = 1001
  direction       = "INGRESS"
  action          = "deny"
  enable_logging  = true

  match {
    src_ip_ranges = ["0.0.0.0/0"]
    layer4_configs {
      ip_protocol = "tcp"
      ports       = [tostring(var.firewall_drop_port)]
    }
  }
}

resource "google_compute_network_firewall_policy_association" "this" {
  count = var.enable_network_firewall ? 1 : 0

  name              = "${var.name_prefix}-fw-policy-assoc"
  project           = var.project_id
  firewall_policy   = google_compute_network_firewall_policy.this[0].name
  attachment_target = google_compute_network.primary.id
}
