#!/usr/bin/env bash
# test-uat-queue.sh -- Integration tests for uat-queue.sh
#
# Tests: gc_uat_init, gc_uat_add, gc_uat_list, gc_uat_count,
#        gc_uat_update, gc_uat_clear_completed, corrupted file recovery,
#        function definitions
# Follows established pattern from test-vault.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

TEST_DIR=$(mktemp -d)
TEST_GC_DIR="$TEST_DIR/.ground-control"
mkdir -p "$TEST_GC_DIR/logs"

# Initialize a git repo in the temp dir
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
source "$TEST_GC_DIR/scripts/uat-queue.sh"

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

assert_contains() {
  local test_name="$1"
  local expected="$2"
  local actual="$3"
  if echo "$actual" | grep -q "$expected"; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (expected to contain '$expected', got '$actual')"
    FAIL=$((FAIL + 1))
  fi
}

# Cleanup on exit
cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

echo "=== UAT Queue Integration Tests ==="
echo ""

# ── Test 1: gc_uat_init creates empty queue ──
echo "--- Test 1: gc_uat_init creates empty queue ---"
gc_uat_init
assert_eq "queue file exists" "true" "$([ -f "$GC_DIR/uat-queue.json" ] && echo true || echo false)"
content=$(cat "$GC_DIR/uat-queue.json")
assert_eq "queue file contains empty array" "[]" "$content"

# ── Test 2: gc_uat_add appends item ──
echo "--- Test 2: gc_uat_add appends item ---"
item_id=$(gc_uat_add "Test button click" "test-source" "all" "functional")
queue_content=$(cat "$GC_DIR/uat-queue.json")
item_count=$(node -e "console.log(JSON.parse(require('fs').readFileSync(process.argv[1],'utf-8')).length)" "$GC_DIR/uat-queue.json")
assert_eq "queue has 1 item after add" "1" "$item_count"
assert_contains "item has correct description" "Test button click" "$queue_content"
assert_contains "item has correct source" "test-source" "$queue_content"
assert_contains "item has correct platform" '"all"' "$queue_content"
assert_contains "item has status pending" '"pending"' "$queue_content"

# ── Test 3: gc_uat_add generates unique IDs ──
echo "--- Test 3: gc_uat_add generates unique IDs ---"
id1=$(gc_uat_add "Item one" "src1" "windows" "visual")
id2=$(gc_uat_add "Item two" "src2" "macos" "interaction")
assert_contains "id1 starts with uat-" "uat-" "$id1"
assert_contains "id2 starts with uat-" "uat-" "$id2"
ids_different="false"
[ "$id1" != "$id2" ] && ids_different="true"
assert_eq "IDs are different" "true" "$ids_different"

# ── Test 4: gc_uat_count returns correct count ──
echo "--- Test 4: gc_uat_count returns correct count ---"
total_count=$(gc_uat_count)
assert_eq "total count is 3" "3" "$total_count"
pending_count=$(gc_uat_count "pending")
assert_eq "pending count is 3" "3" "$pending_count"

# ── Test 5: gc_uat_list returns all items ──
echo "--- Test 5: gc_uat_list returns all items ---"
list_output=$(gc_uat_list)
list_count=$(node -e "console.log(JSON.parse(process.argv[1]).length)" "$list_output")
assert_eq "list returns 3 items" "3" "$list_count"
# Test filtered list
pending_list=$(gc_uat_list "pending")
pending_list_count=$(node -e "console.log(JSON.parse(process.argv[1]).length)" "$pending_list")
assert_eq "filtered pending list returns 3" "3" "$pending_list_count"

# ── Test 6: gc_uat_update changes status ──
echo "--- Test 6: gc_uat_update changes status ---"
gc_uat_update "$item_id" "passed"
updated_status=$(node -e "
  const q = JSON.parse(require('fs').readFileSync(process.argv[1],'utf-8'));
  const item = q.find(i => i.id === process.argv[2]);
  console.log(item.status);
" "$GC_DIR/uat-queue.json" "$item_id")
assert_eq "status changed to passed" "passed" "$updated_status"

# ── Test 7: gc_uat_update with failure reason ──
echo "--- Test 7: gc_uat_update with failure reason ---"
gc_uat_update "$id1" "failed" "Visual regression detected"
failed_reason=$(node -e "
  const q = JSON.parse(require('fs').readFileSync(process.argv[1],'utf-8'));
  const item = q.find(i => i.id === process.argv[2]);
  console.log(item.failureReason);
" "$GC_DIR/uat-queue.json" "$id1")
assert_eq "failureReason is set" "Visual regression detected" "$failed_reason"
failed_status=$(node -e "
  const q = JSON.parse(require('fs').readFileSync(process.argv[1],'utf-8'));
  const item = q.find(i => i.id === process.argv[2]);
  console.log(item.status);
" "$GC_DIR/uat-queue.json" "$id1")
assert_eq "status is failed" "failed" "$failed_status"

# ── Test 8: gc_uat_clear_completed removes passed items ──
echo "--- Test 8: gc_uat_clear_completed removes passed items ---"
count_before=$(gc_uat_count)
gc_uat_clear_completed
count_after=$(gc_uat_count)
assert_eq "had 3 items before clear" "3" "$count_before"
assert_eq "has 2 items after clear (1 passed removed)" "2" "$count_after"

# ── Test 9: gc_uat_init handles corrupted file ──
echo "--- Test 9: gc_uat_init handles corrupted file ---"
echo "not valid json {{{" > "$GC_DIR/uat-queue.json"
gc_uat_init
recovered_content=$(cat "$GC_DIR/uat-queue.json")
assert_eq "corrupted file recovered to empty array" "[]" "$recovered_content"
backup_exists="false"
[ -f "$GC_DIR/uat-queue.json.bak" ] && backup_exists="true"
assert_eq "backup file created" "true" "$backup_exists"

# ── Test 10: All expected functions are defined ──
echo "--- Test 10: All expected functions are defined ---"
all_defined="true"
for fn in gc_uat_init gc_uat_add gc_uat_list gc_uat_count gc_uat_update gc_uat_check_threshold gc_uat_create_issues gc_uat_clear_completed; do
  if ! type "$fn" &>/dev/null; then
    echo "  FAIL: function $fn not defined"
    all_defined="false"
    FAIL=$((FAIL + 1))
  fi
done
if [ "$all_defined" = "true" ]; then
  echo "  PASS: all 8 functions defined"
  PASS=$((PASS + 1))
fi

echo ""
echo "=== test-uat-queue: $PASS/$((PASS + FAIL)) passed ==="

[ "$FAIL" -eq 0 ]
