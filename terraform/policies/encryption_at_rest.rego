# Policy: Encryption-at-Rest Invariant (CMEK)
# VM boot disks, confidential buckets and Secret Manager secrets must use a
# customer-managed Cloud KMS key.
package main

import rego.v1

deny contains msg if {
	some rc in planned_of_type("google_compute_instance")
	not value_set(rc, ["boot_disk", 0, "kms_key_self_link"])
	msg := sprintf("VM '%s' boot disk must be encrypted with a CMEK (kms_key_self_link)", [rc.address])
}

deny contains msg if {
	some rc in planned_of_type("google_storage_bucket")
	rc.change.after.labels.data_classification == "confidential"
	not value_set(rc, ["encryption", 0, "default_kms_key_name"])
	msg := sprintf("Confidential bucket '%s' must set a default CMEK", [rc.address])
}

deny contains msg if {
	some rc in planned_of_type("google_secret_manager_secret")
	some i, replica in rc.change.after.replication[0].user_managed[0].replicas
	not value_set(rc, ["replication", 0, "user_managed", 0, "replicas", i, "customer_managed_encryption", 0, "kms_key_name"])
	msg := sprintf("Secret '%s' replica in %s must use customer-managed encryption", [rc.address, replica.location])
}

deny contains msg if {
	some rc in planned_of_type("google_secret_manager_secret")
	count(object.get(rc.change.after.replication[0], "auto", [])) > 0
	msg := sprintf("Secret '%s' must use user_managed replication with CMEK, not automatic", [rc.address])
}
