# Policy: Label Completeness Invariant (replaces AWS tag completeness)
# Labelled resource types created by the project modules must carry the
# standard label set for cost allocation and ownership.
package main

import rego.v1

required_labels := {"project", "environment", "owner", "managed_by"}

labelled_types := {
	"google_storage_bucket",
	"google_compute_instance",
	"google_kms_crypto_key",
	"google_secret_manager_secret",
	"google_cloudfunctions2_function",
}

deny contains msg if {
	some t in labelled_types
	some rc in planned_of_type(t)
	labels := object.get(rc.change.after, "labels", {})
	missing := required_labels - {k | some k, _ in labels}
	count(missing) > 0
	msg := sprintf("Resource '%s' is missing required labels: %v", [rc.address, sort(missing)])
}
