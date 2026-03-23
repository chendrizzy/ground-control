#!/usr/bin/env bash
# test-audit-track.sh -- Integration tests for audit-track.sh
#
# Tests: get_last_audit_marker, write_audit_marker, get_audit_diff_range
# Follows established pattern from test-mode-detect.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

TEST_DIR=$(mktemp -d)
TEST_GC_DIR="$TEST_DIR/.ground-control"
mkdir -p "$TEST_GC_DIR/logs"

# Initialize a git repo in the temp dir for commit hash tests
cd "$TEST_DIR"
git init --initial-branch=main
git config user.email "test@test.com"
git config user.name "test"
echo "test" > README.md
git add . && git commit -m "init"

# Copy scripts and config into test GC_DIR
cp -r "$REPO_ROOT/.ground-control/scripts" "$TEST_GC_DIR/scripts"
cp -r "$REPO_ROOT/.ground-control/gc-config" "$TEST_GC_DIR/gc-config"

export GC_DIR="$TEST_GC_DIR"
export GC_LOG_LEVEL="ERROR"
export PLATFORM="windows"

source "$TEST_GC_DIR/scripts/config.sh"
source "$TEST_GC_DIR/scripts/audit-track.sh"

PASS=0
FAIL=0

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

# Cleanup on exit
cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

echo "=== Audit Track Integration Tests ==="
echo ""

# Test 1: No marker exists -- get_last_audit_marker returns empty string
echo "--- get_last_audit_marker ---"
result=$(get_last_audit_marker "macos")
assert_eq "no marker returns empty string" "" "$result"

# Test 2: Write then read marker
echo "--- write_audit_marker + read ---"
write_audit_marker "macos" "abc1234"
result=$(get_last_audit_marker "macos")
assert_eq "write then read returns correct hash" "abc1234" "$result"

# Test 3: Marker file has correct schema
echo "--- marker file schema ---"
MARKER_FILE="$TEST_GC_DIR/last-audit-macos.json"
has_fields=$(node -e "
  const fs = require('fs');
  const m = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
  const ok = m.target_platform && m.last_commit && m.audited_at && m.auditor_platform;
  console.log(ok ? 'true' : 'false');
" "$MARKER_FILE")
assert_eq "marker has all required fields" "true" "$has_fields"

target_platform_val=$(node -e "
  const fs = require('fs');
  const m = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
  console.log(m.target_platform);
" "$MARKER_FILE")
assert_eq "marker target_platform is macos" "macos" "$target_platform_val"

auditor_platform_val=$(node -e "
  const fs = require('fs');
  const m = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
  console.log(m.auditor_platform);
" "$MARKER_FILE")
assert_eq "marker auditor_platform is windows" "windows" "$auditor_platform_val"

# Test 4: Get diff range with no marker
echo "--- get_audit_diff_range ---"
# Remove marker to test no-marker case
rm -f "$TEST_GC_DIR/last-audit-linux.json"
result=$(get_audit_diff_range "linux")
assert_eq "diff range with no marker returns fallback" "--since=48 hours ago" "$result"

# Test 5: Get diff range with marker using a real commit hash
REAL_HASH=$(git rev-parse HEAD)
write_audit_marker "linux" "$REAL_HASH"
result=$(get_audit_diff_range "linux")
assert_eq "diff range with marker returns hash..HEAD" "${REAL_HASH}..HEAD" "$result"

# Test 6: Overwrite marker -- second write replaces first
echo "--- overwrite marker ---"
write_audit_marker "macos" "hash_one"
write_audit_marker "macos" "hash_two"
result=$(get_last_audit_marker "macos")
assert_eq "overwrite marker returns latest hash" "hash_two" "$result"

# Test 7: Different platforms have independent markers
echo "--- independent platform markers ---"
write_audit_marker "macos" "mac_hash_123"
write_audit_marker "linux" "linux_hash_456"
mac_result=$(get_last_audit_marker "macos")
linux_result=$(get_last_audit_marker "linux")
assert_eq "macos marker is independent" "mac_hash_123" "$mac_result"
assert_eq "linux marker is independent" "linux_hash_456" "$linux_result"

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="

[ "$FAIL" -eq 0 ]
