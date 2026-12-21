# Policy: SSH Least Privilege Invariant
# No firewall rule may allow tcp/22 (or all ports) ingress from 0.0.0.0/0.
package main

import rego.v1

deny contains msg if {
	some rc in planned_of_type("google_compute_firewall")
	rc.change.after.direction == "INGRESS"
	"0.0.0.0/0" in rc.change.after.source_ranges
	some rule in rc.change.after.allow
	allows_ssh(rule)
	msg := sprintf("Firewall '%s' allows SSH from 0.0.0.0/0 - restrict to the IAP range 35.235.240.0/20", [rc.address])
}

allows_ssh(rule) if rule.protocol in {"all"}

allows_ssh(rule) if {
	rule.protocol == "tcp"
	count(object.get(rule, "ports", [])) == 0
}

allows_ssh(rule) if {
	rule.protocol == "tcp"
	some p in rule.ports
	port_covers_22(p)
}

port_covers_22(p) if p == "22"

port_covers_22(p) if {
	contains(p, "-")
	parts := split(p, "-")
	to_number(parts[0]) <= 22
	to_number(parts[1]) >= 22
}

deny contains msg if {
	some rc in planned_of_type("google_compute_instance")
	some nic in rc.change.after.network_interface
	count(object.get(nic, "access_config", [])) > 0
	msg := sprintf("VM '%s' must not have an external IP (access_config); use IAP for SSH", [rc.address])
}
