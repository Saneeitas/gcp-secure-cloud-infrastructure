# Policy: KMS Rotation Invariant
# Every Cloud KMS crypto key must rotate automatically at least every 90 days.
package main

import rego.v1

max_rotation_seconds := 7776000

deny contains msg if {
	some rc in planned_of_type("google_kms_crypto_key")
	not value_set(rc, ["rotation_period"])
	msg := sprintf("KMS key '%s' must set rotation_period", [rc.address])
}

deny contains msg if {
	some rc in planned_of_type("google_kms_crypto_key")
	period := rc.change.after.rotation_period
	is_string(period)
	to_number(trim_suffix(period, "s")) > max_rotation_seconds
	msg := sprintf("KMS key '%s' rotation_period %s exceeds 90 days", [rc.address, period])
}
