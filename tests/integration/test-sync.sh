#!/usr/bin/env bash
# test-sync.sh -- Integration tests for sync.sh
#
# Tests:
#   1. Syntax check (bash -n)
#   2. Function definitions exist (do_sync, do_fetch, do_merge, do_push, resolve_conflicts)
#   3. do_sync returns UP_TO_DATE on a fresh repo with no remote changes
#   4. do_push returns 0 when there are no unpushed commits
#
# Usage: bash tests/integration/test-sync.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

PASS=0
FAIL=0
TOTAL=0

# ── Test helpers ──

pass() {
  PASS=$((PASS + 1))
  TOTAL=$((TOTAL + 1))
  echo "  PASS: $1"
}

fail() {
  FAIL=$((FAIL + 1))
  TOTAL=$((TOTAL + 1))
  echo "  FAIL: $1 -- $2"
}

echo "=== sync.sh integration tests ==="
echo ""

# ── Test 1: Syntax check ──

echo "Test 1: bash -n syntax check"
if bash -n "$REPO_ROOT/.ground-control/scripts/sync.sh" 2>/dev/null; then
  pass "sync.sh has no syntax errors"
else
  fail "sync.sh has syntax errors" "bash -n failed"
fi

# ── Test 2: Function definitions exist ──

echo "Test 2: Required function definitions"
SYNC_CONTENT=$(cat "$REPO_ROOT/.ground-control/scripts/sync.sh")

for func in do_sync do_fetch do_merge do_push resolve_conflicts; do
  if echo "$SYNC_CONTENT" | grep -q "^${func}()"; then
    pass "function $func() defined"
  else
    fail "function $func() not found" "expected ${func}() definition"
  fi
done

# ── Test 3: do_sync on fresh temp repo returns UP_TO_DATE ──

echo "Test 3: do_sync on fresh repo (UP_TO_DATE)"

# Create a temporary bare remote and a working clone
TMPDIR_BASE=$(mktemp -d)
BARE_REPO="$TMPDIR_BASE/remote.git"
WORK_REPO="$TMPDIR_BASE/work"

# Setup bare remote
git init --bare "$BARE_REPO" >/dev/null 2>&1

# Clone and create initial commit
git clone "$BARE_REPO" "$WORK_REPO" >/dev/null 2>&1
pushd "$WORK_REPO" >/dev/null

# Create initial commit on master
git checkout -b master >/dev/null 2>&1
echo "initial" > readme.txt
git add readme.txt >/dev/null 2>&1
git commit -m "initial" >/dev/null 2>&1
git push origin master >/dev/null 2>&1

# Set origin/HEAD to point to master
git remote set-head origin master >/dev/null 2>&1

# Copy Ground Control scripts to temp repo so sync.sh can source them
mkdir -p .ground-control/scripts
cp "$REPO_ROOT/.ground-control/scripts/config.sh" .ground-control/scripts/
cp "$REPO_ROOT/.ground-control/scripts/platform.sh" .ground-control/scripts/
cp "$REPO_ROOT/.ground-control/scripts/notify.sh" .ground-control/scripts/
cp "$REPO_ROOT/.ground-control/scripts/sync.sh" .ground-control/scripts/

# Also need gc-config helper for gc_load_config
if [ -d "$REPO_ROOT/.ground-control/gc-config" ]; then
  cp -r "$REPO_ROOT/.ground-control/gc-config" .ground-control/gc-config
fi

# Copy gc.config.json if it exists
if [ -f "$REPO_ROOT/gc.config.json" ]; then
  cp "$REPO_ROOT/gc.config.json" gc.config.json
fi

# Suppress log output for testing, set log level high
export GC_LOG_LEVEL="ERROR"

# Source sync.sh and run do_sync
source .ground-control/scripts/sync.sh 2>/dev/null

# Capture do_sync output (re-set branch vars for temp repo context)
MAIN_BRANCH="master"
CURRENT_BRANCH="master"
RESULT=$(do_sync 2>/dev/null)

if echo "$RESULT" | grep -q "UP_TO_DATE"; then
  pass "do_sync returns UP_TO_DATE on fresh repo"
else
  fail "do_sync did not return UP_TO_DATE" "got: $RESULT"
fi

# ── Test 4: do_push returns 0 with no unpushed commits ──

echo "Test 4: do_push with no unpushed commits"
PUSH_RESULT=$(do_push 2>/dev/null)
PUSH_EXIT=$?

if [ "$PUSH_EXIT" -eq 0 ]; then
  pass "do_push returns 0 when nothing to push"
else
  fail "do_push returned non-zero" "exit code: $PUSH_EXIT"
fi

# ── Cleanup ──

popd >/dev/null
rm -rf "$TMPDIR_BASE"

# ── Test 5: Key patterns present in sync.sh ──

echo "Test 5: Key patterns in sync.sh"
SYNC_FILE="$REPO_ROOT/.ground-control/scripts/sync.sh"

if grep -q 'source.*config\.sh' "$SYNC_FILE"; then
  pass "sources config.sh"
else
  fail "does not source config.sh" "expected source.*config.sh"
fi

if grep -q 'source.*notify\.sh' "$SYNC_FILE"; then
  pass "sources notify.sh"
else
  fail "does not source notify.sh" "expected source.*notify.sh"
fi

if grep -q 'claude -p --dangerously-skip-permissions' "$SYNC_FILE"; then
  pass "uses claude -p --dangerously-skip-permissions for conflict resolution"
else
  fail "missing claude invocation" "expected claude -p --dangerously-skip-permissions"
fi

if grep -q 'MAX_RETRIES=3' "$SYNC_FILE"; then
  pass "push retry with MAX_RETRIES=3"
else
  fail "missing retry logic" "expected MAX_RETRIES=3"
fi

if grep -q 'gc_notify' "$SYNC_FILE"; then
  pass "uses gc_notify for notifications"
else
  fail "missing gc_notify" "expected gc_notify calls"
fi

if grep -q 'gc_log' "$SYNC_FILE"; then
  pass "uses gc_log for structured logging"
else
  fail "missing gc_log" "expected gc_log calls"
fi

if grep -q 'GC_COMMITTER' "$SYNC_FILE"; then
  pass "uses GC_COMMITTER variable"
else
  fail "missing GC_COMMITTER" "expected GC_COMMITTER usage"
fi

if grep -q 'clean_stale_index_lock' "$SYNC_FILE"; then
  pass "calls clean_stale_index_lock"
else
  fail "missing clean_stale_index_lock" "expected clean_stale_index_lock call"
fi

# Check status strings
for status in UP_TO_DATE MERGED_CLEAN MERGED_RESOLVED MERGE_FAILED RESOLUTION_FAILED; do
  if grep -q "\"$status\"" "$SYNC_FILE"; then
    pass "status string $status present"
  else
    fail "missing status string $status" "expected echo \"$status\""
  fi
done

# ── Summary ──

echo ""
echo "=== Results: $PASS passed, $FAIL failed, $TOTAL total ==="

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
