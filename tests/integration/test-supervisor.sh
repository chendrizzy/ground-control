#!/usr/bin/env bash
# test-supervisor.sh -- Integration tests for supervisor.sh
#
# Tests: syntax check, dry-run mode, function definitions, module sourcing,
#        flag handling, cycle summary output.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SUPERVISOR_SCRIPT="$REPO_ROOT/.ground-control/scripts/supervisor.sh"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

echo "=== supervisor.sh integration tests ==="

# ── Test 1: Syntax check ──
echo ""
echo "Test 1: bash -n supervisor.sh exits 0"
if bash -n "$SUPERVISOR_SCRIPT" 2>/dev/null; then
  pass "supervisor.sh has valid syntax"
else
  fail "supervisor.sh has syntax errors"
fi

# ── Test 2: --dry-run exits 0 and outputs DRY RUN ──
echo ""
echo "Test 2: supervisor.sh --dry-run exits 0 and outputs DRY RUN"
cd "$REPO_ROOT"
export GC_LOG_LEVEL="ERROR"  # Suppress info/warn logging noise
dry_output=$(bash "$SUPERVISOR_SCRIPT" --dry-run 2>/dev/null) || true
if echo "$dry_output" | grep -q "DRY RUN"; then
  pass "--dry-run outputs 'DRY RUN'"
else
  fail "--dry-run did not output 'DRY RUN' (got: '$dry_output')"
fi

# ── Test 3: Functions are defined ──
echo ""
echo "Test 3: supervisor.sh defines required functions"
expected_functions="preflight launch_session kill_session run_cycle main_loop write_cycle_summary wait_for_session"
for fn in $expected_functions; do
  if grep -q "^${fn}()" "$SUPERVISOR_SCRIPT" 2>/dev/null; then
    pass "Function $fn defined"
  else
    fail "Function $fn NOT found in supervisor.sh"
  fi
done

# ── Test 4: Sources all required modules ──
echo ""
echo "Test 4: supervisor.sh sources all required modules"
required_sources="config.sh sync.sh human-detect.sh health.sh notify.sh"
for mod in $required_sources; do
  if grep -q "source.*${mod}" "$SUPERVISOR_SCRIPT" 2>/dev/null; then
    pass "Sources $mod"
  else
    fail "Does NOT source $mod"
  fi
done

# ── Test 5: Handles all CLI flags ──
echo ""
echo "Test 5: supervisor.sh handles --once, --dry-run, --verbose, --debug flags"
expected_flags="--once --dry-run --verbose --debug"
for flag in $expected_flags; do
  if grep -qF -- "$flag" "$SUPERVISOR_SCRIPT" 2>/dev/null; then
    pass "Handles $flag"
  else
    fail "Does NOT handle $flag"
  fi
done

# ── Test 6: write_cycle_summary produces JSON output ──
echo ""
echo "Test 6: write_cycle_summary produces valid-looking JSON"
# Source dependencies to get gc_log, gc_ensure_dirs, LOGS_DIR, PLATFORM
source "$REPO_ROOT/.ground-control/scripts/config.sh"
source "$REPO_ROOT/.ground-control/scripts/notify.sh"
gc_ensure_dirs

# Extract write_cycle_summary function from supervisor.sh and eval it
# (Cannot source supervisor.sh directly as it runs entry-point code at bottom)
_fn_body=$(sed -n '/^write_cycle_summary()/,/^}/p' "$SUPERVISOR_SCRIPT")
eval "$_fn_body"

# Call write_cycle_summary directly
_test_cycle_num=99
_test_start=$(date +%s)
write_cycle_summary "$_test_cycle_num" "$_test_start" "UP_TO_DATE" "AUTONOMOUS" "HEALTHY" true 2>/dev/null

_summary_file="$LOGS_DIR/cycle-99.json"
if [ -f "$_summary_file" ]; then
  _content=$(cat "$_summary_file")
  if echo "$_content" | grep -qF '"cycle":99'; then
    pass "JSON contains cycle number"
  else
    fail "JSON missing cycle number (content: $_content)"
  fi
  if echo "$_content" | grep -qF '"platform"'; then
    pass "JSON contains platform"
  else
    fail "JSON missing platform"
  fi
  # Verify opening/closing braces
  if echo "$_content" | grep -q '^{.*}$'; then
    pass "JSON has valid brace structure"
  else
    fail "JSON brace structure invalid"
  fi
  # Clean up test file
  rm -f "$_summary_file"
else
  fail "write_cycle_summary did not create $_summary_file"
fi

# ── Summary ──
echo ""
echo "================================"
echo "Results: $PASS passed, $FAIL failed"
echo "================================"

if [ "$FAIL" -gt 0 ]; then
  exit 1
fi
exit 0
