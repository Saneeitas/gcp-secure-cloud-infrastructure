# Policy: No Primitive Roles Invariant (replaces AWS no-wildcard-resource)
# Basic roles (owner/editor/viewer) are far broader than any workload needs;
# all IAM grants must use predefined or custom roles.
package main

import rego.v1

primitive_roles := {"roles/owner", "roles/editor", "roles/viewer"}

iam_types := {
	"google_project_iam_member",
	"google_project_iam_binding",
	"google_storage_bucket_iam_member",
	"google_storage_bucket_iam_binding",
	"google_kms_crypto_key_iam_member",
	"google_kms_crypto_key_iam_binding",
	"google_service_account_iam_member",
}

deny contains msg if {
	some t in iam_types
	some rc in planned_of_type(t)
	rc.change.after.role in primitive_roles
	msg := sprintf("IAM grant '%s' uses primitive role %s - use a predefined least-privilege role", [rc.address, rc.change.after.role])
}

deny contains msg if {
	some rc in planned_of_type("google_compute_instance")
	some sa in rc.change.after.service_account
	endswith(sa.email, "-compute@developer.gserviceaccount.com")
	msg := sprintf("VM '%s' must not run as the default Compute Engine service account", [rc.address])
}
