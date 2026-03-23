#!/usr/bin/env bash
# test-mode-detect.sh -- Integration tests for mode-detect.sh
#
# Tests: write_manifest, detect_mode, detect_mode_transition
# Follows established pattern from test-platform.sh

set -euo pipefail

# Navigate to repo root
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$REPO_ROOT"

# Use a temporary GC_DIR to avoid polluting the real one
TEST_GC_DIR="$REPO_ROOT/.test-tmp-integration-mode"
export GC_DIR="$TEST_GC_DIR"
export GC_LOG_LEVEL="ERROR"

# Source the config module (which also sources platform.sh and notify.sh)
source .ground-control/scripts/config.sh
source .ground-control/scripts/mode-detect.sh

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

# Ensure clean test directory
rm -rf "$TEST_GC_DIR"
mkdir -p "$TEST_GC_DIR"
mkdir -p "$TEST_GC_DIR/logs"

echo "=== Mode Detect Integration Tests ==="
echo ""

# Test 1: write_manifest creates a device manifest file
echo "--- write_manifest ---"
write_manifest
MANIFEST_FILE="$TEST_GC_DIR/devices/$PLATFORM.json"
if [ -f "$MANIFEST_FILE" ]; then
  echo "  PASS: write_manifest creates $PLATFORM.json"
  PASS=$((PASS + 1))
else
  echo "  FAIL: write_manifest did not create $PLATFORM.json"
  FAIL=$((FAIL + 1))
fi

# Test 2: manifest contains valid JSON with required fields
manifest_content=$(cat "$MANIFEST_FILE")
assert_not_empty "manifest contains content" "$manifest_content"

# Check required fields exist in JSON using node
has_fields=$(node -e "
  const m = JSON.parse('$(cat "$MANIFEST_FILE" | sed "s/'/\\\\'/g")');
  const ok = m.platform && m.hostname && m.initialized && m.gc_version && m.dev_branch && m.status;
  console.log(ok ? 'true' : 'false');
")
assert_eq "manifest has all required fields" "true" "$has_fields"

# Test 3: detect_mode with no manifests returns SOLO
echo "--- detect_mode ---"
# Clean devices dir for clean state
rm -rf "$TEST_GC_DIR/devices"
mode_result=$(detect_mode)
assert_eq "detect_mode with no manifests returns SOLO" "SOLO" "$mode_result"

# Test 4: detect_mode with 1 ready manifest returns SOLO
mkdir -p "$TEST_GC_DIR/devices"
write_manifest
mode_result=$(detect_mode)
assert_eq "detect_mode with 1 ready manifest returns SOLO" "SOLO" "$mode_result"

# Test 5: detect_mode with 2 ready manifests returns COLLABORATIVE
# Create a second manifest by writing a fake macos one
printf '{"platform":"macos","hostname":"mac-dev","initialized":"2026-03-23T09:00:00Z","gc_version":"0.1.0","dev_branch":"dev/macos","status":"ready"}' > "$TEST_GC_DIR/devices/macos.json"
mode_result=$(detect_mode)
assert_eq "detect_mode with 2 ready manifests returns COLLABORATIVE" "COLLABORATIVE" "$mode_result"

# Test 6: detect_mode with 1 ready + 1 offline returns PENDING
printf '{"platform":"macos","hostname":"mac-dev","initialized":"2026-03-23T09:00:00Z","gc_version":"0.1.0","dev_branch":"dev/macos","status":"offline"}' > "$TEST_GC_DIR/devices/macos.json"
mode_result=$(detect_mode)
assert_eq "detect_mode with 1 ready + 1 offline returns PENDING" "PENDING" "$mode_result"

# Test 7: detect_mode_transition logs notification on mode change
echo "--- detect_mode_transition ---"
# Set previous mode to SOLO
echo "SOLO" > "$TEST_GC_DIR/last-mode.txt"
# Make 2 ready manifests -> COLLABORATIVE
printf '{"platform":"macos","hostname":"mac-dev","initialized":"2026-03-23T09:00:00Z","gc_version":"0.1.0","dev_branch":"dev/macos","status":"ready"}' > "$TEST_GC_DIR/devices/macos.json"
transition_result=$(detect_mode_transition)
assert_eq "detect_mode_transition returns current mode" "COLLABORATIVE" "$transition_result"

# Check that last-mode.txt was updated
stored_mode=$(cat "$TEST_GC_DIR/last-mode.txt")
assert_eq "last-mode.txt updated to current mode" "COLLABORATIVE" "$stored_mode"

# Clean up
rm -rf "$TEST_GC_DIR"

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="

[ "$FAIL" -eq 0 ]
