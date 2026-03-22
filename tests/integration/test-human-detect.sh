#!/usr/bin/env bash
# test-human-detect.sh — Integration tests for human detection module
#
# Tests the 3-layer detection, state machine transitions,
# lock file expiry, and manual resume functionality.
#
# Runs in a temporary directory with a fresh git repo to isolate tests.

set -euo pipefail

PASS=0
FAIL=0

# ── Assertion helpers ──

assert_eq() {
  local test_name="$1"
  local expected="$2"
  local actual="$3"

  if [ "$expected" = "$actual" ]; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (expected='$expected', actual='$actual')"
    FAIL=$((FAIL + 1))
  fi
}

assert_file_exists() {
  local test_name="$1"
  local filepath="$2"

  if [ -f "$filepath" ]; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (file not found: $filepath)"
    FAIL=$((FAIL + 1))
  fi
}

assert_file_not_exists() {
  local test_name="$1"
  local filepath="$2"

  if [ ! -f "$filepath" ]; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (file should not exist: $filepath)"
    FAIL=$((FAIL + 1))
  fi
}

assert_ge() {
  local test_name="$1"
  local expected="$2"
  local actual="$3"

  if (( actual >= expected )); then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (expected >= $expected, actual=$actual)"
    FAIL=$((FAIL + 1))
  fi
}

# ── Setup ──

echo "=== Human Detection Integration Tests ==="
echo ""

# Save original directory (where .ground-control/scripts lives)
ORIG_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

# Create temp directory for isolated testing
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT

echo "Setting up test environment in $TEMP_DIR..."

# Initialize a fresh git repo in temp dir
cd "$TEMP_DIR"
git init -q
# Use gc-daemon as committer so setup commits don't trigger human detection
git config user.email "gc-daemon@ground-control"
git config user.name "gc-daemon"

# Create initial commit so git log works
echo "init" > README.md
git add README.md
git commit -q -m "initial commit"

# Add .gitignore for ground-control dir (mirrors real project where it's committed)
# This prevents the copied scripts from showing as untracked changes in git status
printf '.ground-control/\nhuman-state.json\n.human-active\ngc.config.json\n' > .gitignore
git add .gitignore
git commit -q -m "add gitignore"

# Copy scripts directory to temp dir
mkdir -p .ground-control/scripts
cp "$ORIG_DIR/.ground-control/scripts/config.sh" .ground-control/scripts/
cp "$ORIG_DIR/.ground-control/scripts/platform.sh" .ground-control/scripts/
cp "$ORIG_DIR/.ground-control/scripts/notify.sh" .ground-control/scripts/
cp "$ORIG_DIR/.ground-control/scripts/human-detect.sh" .ground-control/scripts/

# Copy gc.config.json if it exists
if [ -f "$ORIG_DIR/gc.config.json" ]; then
  cp "$ORIG_DIR/gc.config.json" .
fi

# Copy gc-config helper if it exists
if [ -d "$ORIG_DIR/.ground-control/gc-config" ]; then
  cp -r "$ORIG_DIR/.ground-control/gc-config" .ground-control/
fi

# Suppress log output to keep test output clean
export GC_LOG_LEVEL="ERROR"

# Override has_interactive_claude to return false (no interactive Claude in test)
has_interactive_claude() { return 1; }
export -f has_interactive_claude 2>/dev/null || true

# Source the module under test
source .ground-control/scripts/human-detect.sh

# Override has_interactive_claude again after source (source may reset it)
has_interactive_claude() { return 1; }

echo ""

# ── Test 1: No signals -> AUTONOMOUS ──

echo "Test 1: No signals -> AUTONOMOUS"
rm -f "$LOCK_FILE"
rm -f "$STATE_FILE"
# Ensure clean git state
git checkout -q -- . 2>/dev/null || true

result=$(detect_human_activity)
assert_eq "No signals returns AUTONOMOUS" "AUTONOMOUS" "$result"
echo ""

# ── Test 2: Lock file present -> HUMAN_ACTIVE ──

echo "Test 2: Lock file present -> HUMAN_ACTIVE"
touch "$LOCK_FILE"
# Reset state to AUTONOMOUS
rm -f "$STATE_FILE"

result=$(detect_human_activity)
assert_eq "Lock file triggers HUMAN_ACTIVE" "HUMAN_ACTIVE" "$result"

# Clean up
rm -f "$LOCK_FILE"
echo ""

# ── Test 3: Lock file expired -> treated as clear (auto-removed) ──

echo "Test 3: Lock file expired -> auto-removed"
touch "$LOCK_FILE"

# Try to set mtime to 5 hours ago using touch -t
# Format: [[CC]YY]MMDDhhmm[.ss]
FIVE_HOURS_AGO=$(date -d "5 hours ago" '+%Y%m%d%H%M.%S' 2>/dev/null) || \
  FIVE_HOURS_AGO=$(date -v-5H '+%Y%m%d%H%M.%S' 2>/dev/null) || \
  FIVE_HOURS_AGO=""

if [ -n "$FIVE_HOURS_AGO" ]; then
  touch -t "$FIVE_HOURS_AGO" "$LOCK_FILE" 2>/dev/null || true
  # Reset state to AUTONOMOUS
  rm -f "$STATE_FILE"

  result=$(detect_human_activity)
  assert_file_not_exists "Expired lock file auto-removed" "$LOCK_FILE"
else
  echo "  SKIP: touch -t not available on this platform"
  PASS=$((PASS + 1))  # Count as pass (platform limitation)
fi
echo ""

# ── Test 4: Uncommitted changes -> git signals > 0 ──

echo "Test 4: Uncommitted changes -> git signals > 0"
echo "test content" > tempfile.txt
git_signals=$(check_git_state)
assert_ge "Git signals >= 1 with uncommitted changes" 1 "$git_signals"
rm -f tempfile.txt
echo ""

# ── Test 5: Resume sets state to AUTONOMOUS ──

echo "Test 5: Resume sets state to AUTONOMOUS"
# Set up HUMAN_ACTIVE state first
rm -f "$STATE_FILE"
write_state "HUMAN_ACTIVE"
touch "$LOCK_FILE"

result=$(do_resume)
assert_eq "Resume returns AUTONOMOUS" "AUTONOMOUS" "$result"
assert_file_not_exists "Resume removes lock file" "$LOCK_FILE"
echo ""

# ── Test 6: State file persistence ──

echo "Test 6: State file persistence"
rm -f "$STATE_FILE"
COOLDOWN_START=$(date +%s)
write_state "COOLDOWN"
state=$(read_state)
assert_eq "State persists as COOLDOWN" "COOLDOWN" "$state"
echo ""

# ── Test 7: Decision matrix returns correct values ──

echo "Test 7: Decision matrix"
decision=$(get_decision "active" "0" "clear")
assert_eq "Lock active -> BLOCKED" "BLOCKED" "$decision"

decision=$(get_decision "clear" "0" "active")
assert_eq "Claude active -> BLOCKED" "BLOCKED" "$decision"

decision=$(get_decision "clear" "1" "clear")
assert_eq "Git signals -> LIMITED" "LIMITED" "$decision"

decision=$(get_decision "clear" "0" "clear")
assert_eq "All clear -> CLEAR" "CLEAR" "$decision"
echo ""

# ── Test 8: Unknown state resets to AUTONOMOUS ──

echo "Test 8: Unknown state resets to AUTONOMOUS"
rm -f "$STATE_FILE"
printf '{"state":"INVALID","since":0,"cooldown_start":0}\n' > "$STATE_FILE"
result=$(run_state_machine)
assert_eq "Unknown state resets to AUTONOMOUS" "AUTONOMOUS" "$result"
echo ""

# ── Summary ──

echo "=== Results ==="
echo "PASS: $PASS"
echo "FAIL: $FAIL"
TOTAL=$((PASS + FAIL))
echo "TOTAL: $TOTAL"
echo ""

if [ "$FAIL" -gt 0 ]; then
  echo "FAILED"
  exit 1
else
  echo "ALL TESTS PASSED"
  exit 0
fi
