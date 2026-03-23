#!/usr/bin/env bash
# test-teammate-dispatch.sh -- Integration tests for teammate prompt files
#
# Tests: prompt file existence, structural requirements, role-specific content
# per LEAD-05 through LEAD-09 and D-09 through D-11.
#
# Pattern: follows test-team-lead.sh structure (grep-based content verification)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
PROMPTS_DIR="$REPO_ROOT/.ground-control/prompts"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

echo "=== teammate-dispatch integration tests ==="

# ── Test 1: Prompts directory exists ──
echo ""
echo "Test 1: .ground-control/prompts/ directory exists"
if [ -d "$PROMPTS_DIR" ]; then
  pass "Prompts directory exists"
else
  fail "Prompts directory does NOT exist"
fi

# ── Test 2: Developer prompt exists and is non-empty ──
echo ""
echo "Test 2: developer.md exists and is non-empty"
if [ -s "$PROMPTS_DIR/developer.md" ]; then
  pass "developer.md exists and is non-empty"
else
  fail "developer.md missing or empty"
fi

# ── Test 3: Auditor prompt exists and is non-empty ──
echo ""
echo "Test 3: auditor.md exists and is non-empty"
if [ -s "$PROMPTS_DIR/auditor.md" ]; then
  pass "auditor.md exists and is non-empty"
else
  fail "auditor.md missing or empty"
fi

# ── Test 4: Researcher prompt exists and is non-empty ──
echo ""
echo "Test 4: researcher.md exists and is non-empty"
if [ -s "$PROMPTS_DIR/researcher.md" ]; then
  pass "researcher.md exists and is non-empty"
else
  fail "researcher.md missing or empty"
fi

# ── Test 5: Developer has GSD reference (LEAD-05) ──
echo ""
echo "Test 5: developer.md references GSD workflow (LEAD-05)"
if grep -qiE "GSD|gsd|execute-phase" "$PROMPTS_DIR/developer.md" 2>/dev/null; then
  pass "Developer prompt references GSD workflow"
else
  fail "Developer prompt missing GSD reference"
fi

# ── Test 6: Developer has platform scoping (LEAD-06) ──
echo ""
echo "Test 6: developer.md has platform scoping (LEAD-06)"
if grep -q "platform/" "$PROMPTS_DIR/developer.md" 2>/dev/null; then
  pass "Developer prompt has platform scoping"
else
  fail "Developer prompt missing platform/ scoping"
fi

# ── Test 7: Auditor has read-only instruction (LEAD-07) ──
echo ""
echo "Test 7: auditor.md has READ-ONLY instruction (LEAD-07)"
if grep -qE "READ-ONLY|read-only|Read-Only" "$PROMPTS_DIR/auditor.md" 2>/dev/null; then
  pass "Auditor prompt has read-only instruction"
else
  fail "Auditor prompt missing read-only instruction"
fi

# ── Test 8: Auditor has issue creation (LEAD-08) ──
echo ""
echo "Test 8: auditor.md has gh issue create (LEAD-08)"
if grep -q "gh issue create" "$PROMPTS_DIR/auditor.md" 2>/dev/null; then
  pass "Auditor prompt has gh issue create"
else
  fail "Auditor prompt missing gh issue create"
fi

# ── Test 9: Auditor has structured labels (LEAD-08) ──
echo ""
echo "Test 9: auditor.md has structured severity labels (LEAD-08)"
if grep -q "\-\-label.*severity" "$PROMPTS_DIR/auditor.md" 2>/dev/null; then
  pass "Auditor prompt has severity labels"
else
  fail "Auditor prompt missing severity labels"
fi

# ── Test 10: Researcher has vault scope (LEAD-09) ──
echo ""
echo "Test 10: researcher.md references .knowledge (LEAD-09)"
if grep -q "\.knowledge" "$PROMPTS_DIR/researcher.md" 2>/dev/null; then
  pass "Researcher prompt references .knowledge vault"
else
  fail "Researcher prompt missing .knowledge reference"
fi

# ── Test 11: Researcher has write restriction (D-11) ──
echo ""
echo "Test 11: researcher.md has write restriction to .knowledge only (D-11)"
if grep -qE "ONLY.*\.?knowledge|only.*\.?knowledge" "$PROMPTS_DIR/researcher.md" 2>/dev/null; then
  pass "Researcher prompt has vault-only write restriction"
else
  fail "Researcher prompt missing vault-only write restriction"
fi

# ── Test 12: All prompts are self-contained (start with markdown heading) ──
echo ""
echo "Test 12: All prompts start with '# ' (self-contained documents)"
ALL_HEADED=true
for role in developer auditor researcher; do
  if head -1 "$PROMPTS_DIR/${role}.md" 2>/dev/null | grep -q "^# "; then
    pass "${role}.md starts with markdown heading"
  else
    fail "${role}.md does NOT start with markdown heading"
    ALL_HEADED=false
  fi
done

# ── Test 13: Developer has gc-daemon identity ──
echo ""
echo "Test 13: developer.md specifies gc-daemon committer identity"
if grep -q "gc-daemon" "$PROMPTS_DIR/developer.md" 2>/dev/null; then
  pass "Developer prompt has gc-daemon identity"
else
  fail "Developer prompt missing gc-daemon identity"
fi

# ── Test 14: Auditor has disallowedTools or cannot modify enforcement ──
echo ""
echo "Test 14: auditor.md enforces read-only via disallowedTools"
if grep -qE "disallowedTools|cannot modify" "$PROMPTS_DIR/auditor.md" 2>/dev/null; then
  pass "Auditor prompt references tool restriction enforcement"
else
  fail "Auditor prompt missing tool restriction enforcement"
fi

# ── Test 15: Researcher has wikilink format reference ──
echo ""
echo "Test 15: researcher.md references wikilink format"
if grep -qE "wikilink|\[\[" "$PROMPTS_DIR/researcher.md" 2>/dev/null; then
  pass "Researcher prompt references wikilink format"
else
  fail "Researcher prompt missing wikilink reference"
fi

# ── Test 16: Researcher has YAML frontmatter reference ──
echo ""
echo "Test 16: researcher.md references YAML frontmatter"
if grep -qE "frontmatter|YAML" "$PROMPTS_DIR/researcher.md" 2>/dev/null; then
  pass "Researcher prompt references YAML frontmatter"
else
  fail "Researcher prompt missing YAML frontmatter reference"
fi

# ── Test 17: Minimum line count check ──
echo ""
echo "Test 17: All prompts meet minimum line counts"
DEV_LINES=$(wc -l < "$PROMPTS_DIR/developer.md")
AUD_LINES=$(wc -l < "$PROMPTS_DIR/auditor.md")
RES_LINES=$(wc -l < "$PROMPTS_DIR/researcher.md")

if [ "$DEV_LINES" -ge 40 ]; then
  pass "developer.md has $DEV_LINES lines (min 40)"
else
  fail "developer.md has only $DEV_LINES lines (need 40+)"
fi

if [ "$AUD_LINES" -ge 40 ]; then
  pass "auditor.md has $AUD_LINES lines (min 40)"
else
  fail "auditor.md has only $AUD_LINES lines (need 40+)"
fi

if [ "$RES_LINES" -ge 30 ]; then
  pass "researcher.md has $RES_LINES lines (min 30)"
else
  fail "researcher.md has only $RES_LINES lines (need 30+)"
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
