#!/usr/bin/env bash
# Self-test for the Rego policies, using synthetic plan fixtures:
#   - testdata/compliant.json     must pass every policy
#   - testdata/noncompliant.json  must trigger exactly EXPECTED_FAILURES denials
# Needs no cloud credentials, so it runs in CI.
# Requires: conftest (https://www.conftest.dev/install/)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
POLICY_DIR="$(dirname "$SCRIPT_DIR")/policies"
TESTDATA="$POLICY_DIR/testdata"
EXPECTED_FAILURES=15

if ! command -v conftest &> /dev/null; then
  echo "Error: conftest is not installed. See https://www.conftest.dev/install/"
  exit 1
fi

echo "=== Compliant fixture (expect 0 failures) ==="
conftest test "$TESTDATA/compliant.json" --policy "$POLICY_DIR" --all-namespaces --no-color

echo ""
echo "=== Non-compliant fixture (expect $EXPECTED_FAILURES failures) ==="
# conftest exits non-zero when policies deny, which is expected here.
conftest test "$TESTDATA/noncompliant.json" --policy "$POLICY_DIR" --all-namespaces --no-color || true

report=$(conftest test "$TESTDATA/noncompliant.json" --policy "$POLICY_DIR" --all-namespaces --output json || true)
actual=$(python3 -c "import json,sys; print(sum(len(r.get('failures') or []) for r in json.loads(sys.argv[1])))" "$report")

echo ""
if [ "$actual" -ne "$EXPECTED_FAILURES" ]; then
  echo "✗ Expected $EXPECTED_FAILURES failures on the non-compliant fixture, got $actual."
  exit 1
fi
echo "✓ Policies pass compliant input and catch all $EXPECTED_FAILURES violations."
