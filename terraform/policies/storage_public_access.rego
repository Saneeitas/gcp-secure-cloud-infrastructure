# Policy: Cloud Storage Public Access Invariant
# Every bucket must enforce public access prevention and uniform bucket-level
# access, and no IAM grant may target allUsers / allAuthenticatedUsers.
package main

import rego.v1

public_members := {"allUsers", "allAuthenticatedUsers"}

deny contains msg if {
	some rc in planned_of_type("google_storage_bucket")
	rc.change.after.public_access_prevention != "enforced"
	msg := sprintf("Bucket '%s' must set public_access_prevention = \"enforced\"", [rc.address])
}

deny contains msg if {
	some rc in planned_of_type("google_storage_bucket")
	rc.change.after.uniform_bucket_level_access != true
	msg := sprintf("Bucket '%s' must enable uniform_bucket_level_access", [rc.address])
}

deny contains msg if {
	some t in {"google_storage_bucket_iam_member", "google_storage_bucket_iam_binding"}
	some rc in planned_of_type(t)
	some m in members_of(rc)
	m in public_members
	msg := sprintf("Bucket IAM '%s' must not grant access to %s", [rc.address, m])
}

members_of(rc) := {rc.change.after.member} if rc.type == "google_storage_bucket_iam_member"

members_of(rc) := {m | some m in rc.change.after.members} if rc.type == "google_storage_bucket_iam_binding"
