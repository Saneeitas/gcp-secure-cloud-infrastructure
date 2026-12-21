# Policy: Versioning Invariant
# Buckets labelled data_classification=confidential must enable versioning.
package main

import rego.v1

deny contains msg if {
	some rc in planned_of_type("google_storage_bucket")
	rc.change.after.labels.data_classification == "confidential"
	not rc.change.after.versioning[0].enabled
	msg := sprintf("Confidential bucket '%s' must enable versioning", [rc.address])
}
