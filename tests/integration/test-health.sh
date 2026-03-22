#!/usr/bin/env bash
# test-health.sh -- Integration tests for health.sh
#
# Tests: syntax check, disk space, rate limit handling, timeout escalation,
#        function existence.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
HEALTH_SCRIPT="$REPO_ROOT/.ground-control/scripts/health.sh"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

echo "=== health.sh integration tests ==="

# ── Test 1: Syntax check ──
echo ""
echo "Test 1: bash -n health.sh exits 0"
if bash -n "$HEALTH_SCRIPT" 2>/dev/null; then
  pass "health.sh has valid syntax"
else
  fail "health.sh has syntax errors"
fi

# ── Test 2: check_disk_space returns a known value ──
echo ""
echo "Test 2: check_disk_space returns OK, WARNING, CRITICAL, or UNKNOWN"
# Source health.sh to get its functions
cd "$REPO_ROOT"
export GC_LOG_LEVEL="ERROR"  # Suppress info/warn logging noise
source "$HEALTH_SCRIPT"

disk_result=$(check_disk_space 2>/dev/null)
case "$disk_result" in
  OK|WARNING|CRITICAL|UNKNOWN)
    pass "check_disk_space returned '$disk_result'"
    ;;
  *)
    fail "check_disk_space returned unexpected '$disk_result'"
    ;;
esac

# Note: handle_session_exit and handle_timeout modify module-level variables
# (CONSECUTIVE_FAILURES, CONSECUTIVE_TIMEOUTS, BACKOFF_SECONDS). When called
# via $(...) command substitution, changes happen in a subshell and don't
# propagate. We use a temp file to capture output while running in the current shell.
_TMP_OUT=$(mktemp)
trap 'rm -f "$_TMP_OUT"' EXIT

# ── Test 3: handle_session_exit with exit code 0 returns OK ──
echo ""
echo "Test 3: handle_session_exit with exit code 0 returns OK"
# Reset state
CONSECUTIVE_FAILURES=5
BACKOFF_SECONDS=999
handle_session_exit "0" "" > "$_TMP_OUT" 2>/dev/null || true
exit_result=$(cat "$_TMP_OUT")
if [ "$exit_result" = "OK" ]; then
  pass "handle_session_exit(0) returned OK"
else
  fail "handle_session_exit(0) returned '$exit_result' (expected OK)"
fi
if [ "$CONSECUTIVE_FAILURES" = "0" ]; then
  pass "CONSECUTIVE_FAILURES reset to 0"
else
  fail "CONSECUTIVE_FAILURES is $CONSECUTIVE_FAILURES (expected 0)"
fi

# ── Test 4: handle_session_exit with exit code 1 increments failures ──
echo ""
echo "Test 4: handle_session_exit with exit code 1 increments CONSECUTIVE_FAILURES"
CONSECUTIVE_FAILURES=0
BACKOFF_SECONDS=0
# Exit code 1 with empty output -- zero commits in last 30 min triggers rate limit heuristic
handle_session_exit "1" "" > "$_TMP_OUT" 2>/dev/null || true
exit_result=$(cat "$_TMP_OUT")
if [ "$CONSECUTIVE_FAILURES" -ge 1 ]; then
  pass "CONSECUTIVE_FAILURES incremented to $CONSECUTIVE_FAILURES"
else
  fail "CONSECUTIVE_FAILURES not incremented (is $CONSECUTIVE_FAILURES)"
fi

# ── Test 5: After MAX_CONSECUTIVE_FAILURES, returns PAUSE ──
echo ""
echo "Test 5: After MAX_CONSECUTIVE_FAILURES (3), returns PAUSE"
CONSECUTIVE_FAILURES=0
BACKOFF_SECONDS=0
MAX_CONSECUTIVE_FAILURES=3
# Simulate 3 consecutive failures (exit code 1, no output, no recent commits)
handle_session_exit "1" "" > /dev/null 2>&1 || true  # failure 1
handle_session_exit "1" "" > /dev/null 2>&1 || true  # failure 2
handle_session_exit "1" "" > "$_TMP_OUT" 2>/dev/null || true  # failure 3
pause_result=$(cat "$_TMP_OUT")
if [ "$pause_result" = "PAUSE" ]; then
  pass "Returned PAUSE after $MAX_CONSECUTIVE_FAILURES failures"
else
  fail "Expected PAUSE but got '$pause_result' after $MAX_CONSECUTIVE_FAILURES failures"
fi

# ── Test 6: handle_timeout escalation ladder ──
echo ""
echo "Test 6: handle_timeout returns KILL_RESTART then KILL_DOUBLE_POLL"
CONSECUTIVE_TIMEOUTS=0
handle_timeout > "$_TMP_OUT" 2>/dev/null
timeout_1=$(cat "$_TMP_OUT")
handle_timeout > "$_TMP_OUT" 2>/dev/null
timeout_2=$(cat "$_TMP_OUT")
if [ "$timeout_1" = "KILL_RESTART" ]; then
  pass "1st timeout: KILL_RESTART"
else
  fail "1st timeout: expected KILL_RESTART, got '$timeout_1'"
fi
if [ "$timeout_2" = "KILL_DOUBLE_POLL" ]; then
  pass "2nd timeout: KILL_DOUBLE_POLL"
else
  fail "2nd timeout: expected KILL_DOUBLE_POLL, got '$timeout_2'"
fi
# 3rd should be KILL_PAUSE
handle_timeout > "$_TMP_OUT" 2>/dev/null
timeout_3=$(cat "$_TMP_OUT")
if [ "$timeout_3" = "KILL_PAUSE" ]; then
  pass "3rd timeout: KILL_PAUSE"
else
  fail "3rd timeout: expected KILL_PAUSE, got '$timeout_3'"
fi

# ── Test 7: All health functions are defined ──
echo ""
echo "Test 7: All health functions are defined in health.sh"
expected_functions="check_session_alive check_commit_timeout handle_timeout reset_timeout_counter check_disk_space handle_session_exit get_backoff_seconds sleep_with_wake_detection check_health"
for fn in $expected_functions; do
  if grep -q "^${fn}()" "$HEALTH_SCRIPT" 2>/dev/null; then
    pass "Function $fn defined"
  else
    fail "Function $fn NOT found in health.sh"
  fi
done

# ── Summary ──
echo ""
echo "================================"
echo "Results: $PASS passed, $FAIL failed"
echo "================================"

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
