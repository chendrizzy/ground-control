#!/usr/bin/env bash
# test-platform.sh — Integration tests for platform.sh and config.sh modules
#
# Tests: detect_platform, file_mtime_epoch, file_age_seconds,
#        disk_available_bytes, gc_log

set -euo pipefail

# Navigate to repo root (tests expect to run from repo root)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$REPO_ROOT"

# Source the config module (which also sources platform.sh)
source .ground-control/scripts/config.sh

PASS=0
FAIL=0

assert_not_empty() {
  local test_name="$1"
  local value="$2"
  if [ -n "$value" ]; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (empty value)"
    FAIL=$((FAIL + 1))
  fi
}

assert_eq() {
  local test_name="$1"
  local expected="$2"
  local actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (expected '$expected', got '$actual')"
    FAIL=$((FAIL + 1))
  fi
}

echo "=== Platform Integration Tests ==="
echo ""

# Test 1: detect_platform returns non-empty
echo "--- detect_platform ---"
platform_result="$(detect_platform)"
assert_not_empty "detect_platform returns non-empty" "$platform_result"

# Test 2: PLATFORM variable is set
assert_not_empty "PLATFORM variable is set" "$PLATFORM"

# Test 3: file_mtime_epoch on existing file
echo "--- file_mtime_epoch ---"
mtime_result="$(file_mtime_epoch .ground-control/scripts/config.sh)"
assert_not_empty "file_mtime_epoch returns value for existing file" "$mtime_result"

# Test 4: file_mtime_epoch returns numeric value
if [[ "$mtime_result" =~ ^[0-9]+$ ]]; then
  echo "  PASS: file_mtime_epoch returns numeric value"
  PASS=$((PASS + 1))
else
  echo "  FAIL: file_mtime_epoch returned non-numeric: $mtime_result"
  FAIL=$((FAIL + 1))
fi

# Test 5: file_age_seconds on existing file returns >= 0
echo "--- file_age_seconds ---"
age_result="$(file_age_seconds .ground-control/scripts/config.sh)"
if [[ "$age_result" =~ ^[0-9]+$ ]]; then
  echo "  PASS: file_age_seconds returns numeric value ($age_result seconds)"
  PASS=$((PASS + 1))
else
  echo "  FAIL: file_age_seconds returned non-numeric: $age_result"
  FAIL=$((FAIL + 1))
fi

# Test 6: disk_available_bytes returns a number
echo "--- disk_available_bytes ---"
bytes_result="$(disk_available_bytes)"
if [[ "$bytes_result" =~ ^[0-9]+$ ]]; then
  echo "  PASS: disk_available_bytes returns numeric value ($bytes_result bytes)"
  PASS=$((PASS + 1))
else
  echo "  FAIL: disk_available_bytes returned non-numeric: $bytes_result"
  FAIL=$((FAIL + 1))
fi

# Test 7: gc_log writes to log file
echo "--- gc_log ---"
# Ensure log directory exists
gc_ensure_dirs
# Write a test message (ERROR level to always show regardless of log level)
gc_log ERROR "test" "integration test message $(date +%s)" 2>/dev/null
if grep -q "integration test message" "$LOGS_DIR/supervisor.log" 2>/dev/null; then
  echo "  PASS: gc_log writes to supervisor.log"
  PASS=$((PASS + 1))
else
  echo "  FAIL: gc_log did not write to supervisor.log"
  FAIL=$((FAIL + 1))
fi

# Test 8: gc_log format includes platform and module
if grep -q "\[test\]" "$LOGS_DIR/supervisor.log" 2>/dev/null; then
  echo "  PASS: gc_log includes module tag"
  PASS=$((PASS + 1))
else
  echo "  FAIL: gc_log missing module tag"
  FAIL=$((FAIL + 1))
fi

# Test 9: file_mtime_epoch returns error for non-existent file
echo "--- edge cases ---"
if file_mtime_epoch "/nonexistent/file/path" 2>/dev/null; then
  echo "  FAIL: file_mtime_epoch should fail for non-existent file"
  FAIL=$((FAIL + 1))
else
  echo "  PASS: file_mtime_epoch returns error for non-existent file"
  PASS=$((PASS + 1))
fi

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="

# Clean up test log entries
[ "$FAIL" -eq 0 ]
