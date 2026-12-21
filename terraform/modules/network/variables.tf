# Network Module - Variable Declarations

variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "Region for subnets, router and NAT"
  type        = string
}

variable "name_prefix" {
  description = "Prefix used for resource names"
  type        = string
}

variable "management_subnet_cidr" {
  description = "CIDR range for the management subnet (default: 10.0.1.0/24)"
  type        = string
  default     = "10.0.1.0/24"
}

variable "workload_subnet_cidr" {
  description = "CIDR range for the workload subnet (default: 10.0.2.0/24)"
  type        = string
  default     = "10.0.2.0/24"
}

variable "flow_log_sampling" {
  description = "Fraction of flows sampled by VPC Flow Logs, 0.0-1.0 (default: 0.5)"
  type        = number
  default     = 0.5

  validation {
    condition     = var.flow_log_sampling > 0 && var.flow_log_sampling <= 1
    error_message = "flow_log_sampling must be greater than 0 and at most 1."
  }
}

variable "enable_cloud_nat" {
  description = "Provision Cloud Router + Cloud NAT for workload subnet egress (default: true)"
  type        = bool
  default     = true
}

variable "enable_network_firewall" {
  description = "Provision a network firewall policy (Cloud NGFW Essentials, no extra cost) that drops firewall_drop_port (default: true)"
  type        = bool
  default     = true
}

variable "firewall_drop_port" {
  description = "TCP port to block in the network firewall policy (default: 8080)"
  type        = number
  default     = 8080

  validation {
    condition     = var.firewall_drop_port >= 1 && var.firewall_drop_port <= 65535
    error_message = "firewall_drop_port must be between 1 and 65535."
  }
}
