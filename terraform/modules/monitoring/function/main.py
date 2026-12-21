"""Bucket configuration auto-remediation.

Triggered by Eventarc on Cloud Audit Log `storage.buckets.update` events.
If the target bucket has drifted from its secure baseline, the baseline is
re-applied in a single PATCH. The PATCH itself emits another audit event; on
that invocation the bucket is compliant and the function exits as a no-op,
so there is no remediation loop.
"""

import json
import os

import functions_framework
from google.cloud import storage

TARGET_BUCKET = os.environ["TARGET_BUCKET"]
LOG_BUCKET = os.environ["LOG_BUCKET"]
LOG_PREFIX = os.environ["LOG_PREFIX"]
KMS_KEY_NAME = os.environ["KMS_KEY_NAME"]


def _log(severity: str, message: str, **fields) -> None:
    # Structured logs are parsed by Cloud Logging into jsonPayload.
    print(json.dumps({"severity": severity, "message": message, **fields}))


@functions_framework.cloud_event
def remediate(cloud_event) -> None:
    payload = (cloud_event.data or {}).get("protoPayload", {})
    resource_name = payload.get("resourceName", "")

    if resource_name != f"projects/_/buckets/{TARGET_BUCKET}":
        return

    actor = payload.get("authenticationInfo", {}).get("principalEmail", "unknown")
    bucket = storage.Client().get_bucket(TARGET_BUCKET)
    fixes = []

    logging_cfg = bucket.get_logging() or {}
    if logging_cfg.get("logBucket") != LOG_BUCKET:
        bucket.enable_logging(LOG_BUCKET, object_prefix=LOG_PREFIX)
        fixes.append("access_logging")

    if not bucket.versioning_enabled:
        bucket.versioning_enabled = True
        fixes.append("versioning")

    iam_cfg = bucket.iam_configuration
    if iam_cfg.public_access_prevention != "enforced":
        iam_cfg.public_access_prevention = "enforced"
        fixes.append("public_access_prevention")

    if not iam_cfg.uniform_bucket_level_access_enabled:
        iam_cfg.uniform_bucket_level_access_enabled = True
        fixes.append("uniform_bucket_level_access")

    if bucket.default_kms_key_name != KMS_KEY_NAME:
        bucket.default_kms_key_name = KMS_KEY_NAME
        fixes.append("default_kms_key")

    if not fixes:
        _log("INFO", "Bucket compliant, no action", bucket=TARGET_BUCKET, actor=actor)
        return

    bucket.patch()
    _log(
        "WARNING",
        "Remediated bucket configuration drift",
        bucket=TARGET_BUCKET,
        actor=actor,
        fixes=fixes,
    )
