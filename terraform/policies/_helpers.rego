# Shared helpers for all policies.
# Policies evaluate `terraform show -json` plan output via resource_changes,
# which includes after_unknown so values computed at apply time (e.g. KMS key
# IDs) are treated as "set" rather than missing.
package main

import rego.v1

# Every resource that will exist after apply (create, update, no-op).
planned contains rc if {
	some rc in input.resource_changes
	not "delete" in rc.change.actions
}

planned_of_type(t) := {rc | some rc in planned; rc.type == t}

# True when attribute path is set to a non-empty value, or will be known after apply.
value_set(rc, path) if {
	v := object.get(rc.change.after, path, "")
	v != ""
	v != null
}

value_set(rc, path) if {
	object.get(rc.change.after_unknown, path, false) == true
}
