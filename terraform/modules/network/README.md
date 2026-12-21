# Network Module

## Purpose

A custom-mode VPC with management and workload subnets (Private Google Access on), VPC Flow Logs (5-second aggregation, 50% sampling, full metadata) and a **deny-all ingress and egress** baseline at priority 65534 with logging. That baseline plays the role of the AWS NACLs. Workloads tagged `egress-https` may make outbound tcp/443 calls only. Cloud NAT provides that egress without public IPs.

An optional global **network firewall policy** (Cloud NGFW Essentials, no extra charge) drops `firewall_drop_port` in both directions. The VPC evaluates the policy *before* classic firewall rules.

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `project_id` | `string` | (required) | GCP project ID |
| `region` | `string` | (required) | Region |
| `name_prefix` | `string` | (required) | Name prefix |
| `management_subnet_cidr` | `string` | `"10.0.1.0/24"` | Management subnet |
| `workload_subnet_cidr` | `string` | `"10.0.2.0/24"` | Workload subnet |
| `flow_log_sampling` | `number` | `0.5` | Flow log sampling rate |
| `enable_cloud_nat` | `bool` | `true` | Cloud Router + NAT |
| `enable_network_firewall` | `bool` | `true` | Network firewall policy |
| `firewall_drop_port` | `number` | `8080` | TCP port to drop |

## Outputs

| Name | Description |
|------|-------------|
| `network_id` / `network_name` | VPC |
| `management_subnet_id` / `workload_subnet_id` | Subnets |
| `firewall_policy_id` | Firewall policy (null when disabled) |
