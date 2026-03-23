#!/usr/bin/env bash
# Integration test runner
# Discovers and runs all test-*.sh files in tests/integration/
# Tracks pass/fail count, exits 1 if any fail.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PASS=0
FAIL=0

echo "=== Integration Test Runner ==="
echo ""

# Single discovery mechanism: find all test-*.sh files
shopt -s nullglob
TEST_FILES=("$SCRIPT_DIR"/test-*.sh)
shopt -u nullglob

if [ ${#TEST_FILES[@]} -eq 0 ]; then
  echo "ERROR: No test files found matching test-*.sh in $SCRIPT_DIR"
  exit 1
fi

echo "Found ${#TEST_FILES[@]} test files"
echo ""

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

echo "=== Results: $PASS passed, $FAIL failed ==="

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi

exit 0
