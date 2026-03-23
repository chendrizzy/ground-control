#!/usr/bin/env bash
# Integration test runner
# Finds and runs all *.test.sh in tests/integration/
# Tracks pass/fail count, exits 1 if any fail.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PASS=0
FAIL=0

echo "=== Integration Test Runner ==="
echo ""

# Find and run all test scripts
shopt -s nullglob
TEST_FILES=("$SCRIPT_DIR"/*.test.sh)
shopt -u nullglob

for test_file in "${TEST_FILES[@]}"; do
  test_name="$(basename "$test_file")"
  echo "--- Running: $test_name ---"

  if bash "$test_file"; then
    echo "PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $test_name"
    FAIL=$((FAIL + 1))
  fi

  echo ""
done

# Explicitly-listed test scripts (test-*.sh naming convention)
# Tests include: test-triage.sh, test-uat-queue.sh, test-validation.sh (Phase 5)
EXPLICIT_TESTS=(
  "$SCRIPT_DIR/test-audit-track.sh"
  "$SCRIPT_DIR/test-lock.sh"
  "$SCRIPT_DIR/test-vault.sh"
  "$SCRIPT_DIR/test-triage.sh"
  "$SCRIPT_DIR/test-uat-queue.sh"
  "$SCRIPT_DIR/test-validation.sh"
)

for test_file in "${EXPLICIT_TESTS[@]}"; do
  if [ -f "$test_file" ]; then
    test_name="$(basename "$test_file")"
    echo "--- Running: $test_name ---"

    if bash "$test_file"; then
      echo "PASS: $test_name"
      PASS=$((PASS + 1))
    else
      echo "FAIL: $test_name"
      FAIL=$((FAIL + 1))
    fi

    echo ""
  fi
done

echo "=== Results: $PASS passed, $FAIL failed ==="

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi

exit 0
