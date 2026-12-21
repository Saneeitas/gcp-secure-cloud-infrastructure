# Policy: Cost Gate Invariant
# Block resources that would push this learning stack beyond free/near-free:
# - Cloud NGFW Enterprise firewall endpoints (~$1.75/hr each)
# - Machine types outside the small allow-list
package main

import rego.v1

allowed_machine_types := {"e2-micro", "e2-small"}

deny contains msg if {
	some rc in planned_of_type("google_network_security_firewall_endpoint")
	msg := sprintf("'%s' is a paid Cloud NGFW Enterprise endpoint - not permitted in this stack", [rc.address])
}

deny contains msg if {
	some rc in planned_of_type("google_compute_instance")
	not rc.change.after.machine_type in allowed_machine_types
	msg := sprintf("VM '%s' machine_type %s is not in the cost allow-list %v", [rc.address, rc.change.after.machine_type, allowed_machine_types])
}
