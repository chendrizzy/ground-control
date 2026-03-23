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

# ── Test 7: Sources mode-detect.sh ──
echo ""
echo "Test 7: supervisor.sh sources mode-detect.sh"
if grep -q "source.*mode-detect\.sh" "$SUPERVISOR_SCRIPT" 2>/dev/null; then
  pass "Sources mode-detect.sh"
else
  fail "Does NOT source mode-detect.sh"
fi

# ── Test 8: Sources team-lead.sh ──
echo ""
echo "Test 8: supervisor.sh sources team-lead.sh"
if grep -q "source.*team-lead\.sh" "$SUPERVISOR_SCRIPT" 2>/dev/null; then
  pass "Sources team-lead.sh"
else
  fail "Does NOT source team-lead.sh"
fi

# ── Test 9: Calls detect_mode_transition ──
echo ""
echo "Test 9: supervisor.sh calls detect_mode_transition in run_cycle"
if grep -q "detect_mode_transition" "$SUPERVISOR_SCRIPT" 2>/dev/null; then
  pass "Calls detect_mode_transition"
else
  fail "Does NOT call detect_mode_transition"
fi

# ── Test 10: Calls launch_team_lead ──
echo ""
echo "Test 10: supervisor.sh calls launch_team_lead in run_cycle"
# Verify it is inside the run_cycle function
_run_cycle_body=$(sed -n '/^run_cycle()/,/^}/p' "$SUPERVISOR_SCRIPT")
if echo "$_run_cycle_body" | grep -q "launch_team_lead"; then
  pass "launch_team_lead called in run_cycle"
else
  fail "launch_team_lead NOT found in run_cycle"
fi

# ── Test 11: No generic dev prompt in AUTONOMOUS section ──
echo ""
echo "Test 11: Old generic dev prompt is NOT in supervisor.sh"
if grep -q "Read ./CLAUDE.md and .planning/STATE.md" "$SUPERVISOR_SCRIPT" 2>/dev/null; then
  fail "Old generic dev prompt still present"
else
  pass "Old generic dev prompt removed"
fi

# ── Test 12: write_manifest in preflight ──
echo ""
echo "Test 12: supervisor.sh calls write_manifest in preflight"
_preflight_body=$(sed -n '/^preflight()/,/^}/p' "$SUPERVISOR_SCRIPT")
if echo "$_preflight_body" | grep -q "write_manifest"; then
  pass "write_manifest called in preflight"
else
  fail "write_manifest NOT found in preflight"
fi

# ── Test 13: check_team_lead_results in run_cycle ──
echo ""
echo "Test 13: supervisor.sh calls check_team_lead_results"
if echo "$_run_cycle_body" | grep -q "check_team_lead_results"; then
  pass "check_team_lead_results called in run_cycle"
else
  fail "check_team_lead_results NOT found in run_cycle"
fi

# ── Test 14: gc.config.json team_lead section ──
echo ""
echo "Test 14: gc.config.json team_lead section readable via gc-config CLI"
_tl_output=$(npx tsx "$REPO_ROOT/.ground-control/gc-config/index.ts" get team_lead 2>/dev/null)
if echo "$_tl_output" | grep -q "DEVELOPER_TIMEOUT_SECONDS"; then
  pass "team_lead section outputs DEVELOPER_TIMEOUT_SECONDS"
else
  fail "team_lead section missing DEVELOPER_TIMEOUT_SECONDS (got: '$_tl_output')"
fi

# ── Test 15: gc.config.json bootstrap section ──
echo ""
echo "Test 15: gc.config.json bootstrap section readable via gc-config CLI"
_bs_output=$(npx tsx "$REPO_ROOT/.ground-control/gc-config/index.ts" get bootstrap 2>/dev/null)
if echo "$_bs_output" | grep -q "MODE"; then
  pass "bootstrap section outputs MODE"
else
  fail "bootstrap section missing MODE (got: '$_bs_output')"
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
