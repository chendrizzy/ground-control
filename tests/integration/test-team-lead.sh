#!/usr/bin/env bash
# test-team-lead.sh -- Integration tests for team-lead.sh
#
# Tests: function existence, prompt construction, blocker handling,
#        output capture, timeout usage, results checking.
#
# Pattern: follows test-supervisor.sh structure (grep-based + sourced function tests)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
TEAM_LEAD_SCRIPT="$REPO_ROOT/.ground-control/scripts/team-lead.sh"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

echo "=== team-lead.sh integration tests ==="

# ── Test 1: Syntax check ──
echo ""
echo "Test 1: bash -n team-lead.sh exits 0"
if bash -n "$TEAM_LEAD_SCRIPT" 2>/dev/null; then
  pass "team-lead.sh has valid syntax"
else
  fail "team-lead.sh has syntax errors"
fi

# ── Test 2: Required functions exist ──
echo ""
echo "Test 2: team-lead.sh defines required functions"
for fn in build_team_lead_prompt launch_team_lead check_team_lead_results; do
  if grep -q "^${fn}()" "$TEAM_LEAD_SCRIPT" 2>/dev/null; then
    pass "Function $fn defined"
  else
    fail "Function $fn NOT found in team-lead.sh"
  fi
done

# ── Test 3: build_team_lead_prompt contains platform and mode ──
echo ""
echo "Test 3: build_team_lead_prompt output contains platform, mode, and protocol.md"

# Source config.sh to get PLATFORM and shared functions
cd "$REPO_ROOT"
export GC_LOG_LEVEL="ERROR"
source "$REPO_ROOT/.ground-control/scripts/config.sh"
gc_ensure_dirs

# Extract and eval build_team_lead_prompt function
_fn_body=$(sed -n '/^build_team_lead_prompt()/,/^}/p' "$TEAM_LEAD_SCRIPT")
eval "$_fn_body"

_prompt_output=$(build_team_lead_prompt "SOLO" 2>/dev/null)

if echo "$_prompt_output" | grep -qi "team lead"; then
  pass "Prompt contains 'team lead'"
else
  fail "Prompt missing 'team lead' (got: '$_prompt_output')"
fi

if echo "$_prompt_output" | grep -q "SOLO"; then
  pass "Prompt contains mode 'SOLO'"
else
  fail "Prompt missing mode 'SOLO'"
fi

if echo "$_prompt_output" | grep -q "protocol\.md"; then
  pass "Prompt references protocol.md"
else
  fail "Prompt missing protocol.md reference"
fi

# ── Test 4: build_team_lead_prompt reflects different modes ──
echo ""
echo "Test 4: build_team_lead_prompt reflects COLLABORATIVE mode"
_collab_output=$(build_team_lead_prompt "COLLABORATIVE" 2>/dev/null)

if echo "$_collab_output" | grep -q "COLLABORATIVE"; then
  pass "Prompt contains 'COLLABORATIVE'"
else
  fail "Prompt missing 'COLLABORATIVE' (got: '$_collab_output')"
fi

# ── Test 5: launch_team_lead checks for BLOCKER.md ──
echo ""
echo "Test 5: launch_team_lead contains BLOCKER.md check"
if grep -q "BLOCKER\.md" "$TEAM_LEAD_SCRIPT" 2>/dev/null; then
  pass "launch_team_lead references BLOCKER.md"
else
  fail "launch_team_lead missing BLOCKER.md check"
fi

# Verify it's specifically inside a conditional check
_launch_body=$(sed -n '/^launch_team_lead()/,/^}/p' "$TEAM_LEAD_SCRIPT")
if echo "$_launch_body" | grep -q "BLOCKER\.md"; then
  pass "BLOCKER.md check is inside launch_team_lead function body"
else
  fail "BLOCKER.md check not inside launch_team_lead function body"
fi

# ── Test 6: Output capture to file (not stdout) ──
echo ""
echo "Test 6: launch_team_lead captures output to .json file"
# The redirect uses a variable ($output_file) that is set to a .json path earlier in the function.
# Check that the function both defines a .json output file AND redirects stdout to it.
if echo "$_launch_body" | grep -q '\.json"' && echo "$_launch_body" | grep -q '> "$output_file"'; then
  pass "Output redirected to .json file via variable"
else
  fail "No .json file redirect found in launch_team_lead"
fi

# ── Test 7: Timeout wrapper ──
echo ""
echo "Test 7: launch_team_lead uses timeout command"
if echo "$_launch_body" | grep -q "timeout"; then
  pass "timeout command used in launch_team_lead"
else
  fail "timeout command missing from launch_team_lead"
fi

# ── Test 8: check_team_lead_results reads HANDOFF.md ──
echo ""
echo "Test 8: check_team_lead_results checks for HANDOFF.md"
_check_body=$(sed -n '/^check_team_lead_results()/,/^}/p' "$TEAM_LEAD_SCRIPT")
if echo "$_check_body" | grep -q "HANDOFF\.md"; then
  pass "check_team_lead_results references HANDOFF.md"
else
  fail "check_team_lead_results missing HANDOFF.md check"
fi

# ── Test 9: Sources config.sh ──
echo ""
echo "Test 9: team-lead.sh sources config.sh"
if grep -q 'source.*config\.sh' "$TEAM_LEAD_SCRIPT" 2>/dev/null; then
  pass "Sources config.sh"
else
  fail "Does NOT source config.sh"
fi

# ── Test 10: References claude -p and output-format json ──
echo ""
echo "Test 10: team-lead.sh uses claude -p with output-format json"
if grep -q "claude -p" "$TEAM_LEAD_SCRIPT" 2>/dev/null; then
  pass "Uses 'claude -p'"
else
  fail "Missing 'claude -p'"
fi

if grep -q "output-format json" "$TEAM_LEAD_SCRIPT" 2>/dev/null; then
  pass "Uses '--output-format json'"
else
  fail "Missing '--output-format json'"
fi

# ── Test 11: Activity log check in check_team_lead_results ──
echo ""
echo "Test 11: check_team_lead_results checks for session activity log"
if echo "$_check_body" | grep -q "session-.*\.md"; then
  pass "check_team_lead_results looks for session-*.md activity log"
else
  fail "check_team_lead_results missing activity log check"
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
