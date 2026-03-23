#!/usr/bin/env bash
# test-skills.sh -- Integration tests for GC skill files
#
# Tests: directory structure, YAML frontmatter, content requirements,
#        Claude Code discovery symlinks.
#
# Pattern: follows test-team-lead.sh structure (grep-based validation)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
SKILLS_DIR="$REPO_ROOT/.ground-control/skills"
CLAUDE_SKILLS_DIR="$REPO_ROOT/.claude/skills"

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); echo "  PASS: $1"; }
fail() { FAIL=$((FAIL + 1)); echo "  FAIL: $1"; }

ALL_SKILLS="gc-status gc-pause gc-resume gc-triage gc-audit gc-vault-health gc-verify"

echo "=== GC skills integration tests ==="

# ── Test 1: Skills directory exists ──
echo ""
echo "Test 1: .ground-control/skills/ directory exists"
if [ -d "$SKILLS_DIR" ]; then
  pass "Skills directory exists"
else
  fail "Skills directory missing: $SKILLS_DIR"
fi

# ── Test 2: All 7 skills have SKILL.md ──
echo ""
echo "Test 2: All 7 skills have SKILL.md"
for skill in $ALL_SKILLS; do
  if [ -f "$SKILLS_DIR/$skill/SKILL.md" ]; then
    pass "$skill/SKILL.md exists"
  else
    fail "$skill/SKILL.md missing"
  fi
done

# ── Test 3: Each SKILL.md has YAML frontmatter ──
echo ""
echo "Test 3: Each SKILL.md contains YAML frontmatter"
for skill in $ALL_SKILLS; do
  if head -1 "$SKILLS_DIR/$skill/SKILL.md" 2>/dev/null | grep -q "^---"; then
    pass "$skill has frontmatter delimiter"
  else
    fail "$skill missing frontmatter delimiter"
  fi
done

# ── Test 4: Each SKILL.md has name: field ──
echo ""
echo "Test 4: Each SKILL.md has name: field"
for skill in $ALL_SKILLS; do
  if grep -q "^name:" "$SKILLS_DIR/$skill/SKILL.md" 2>/dev/null; then
    pass "$skill has name: field"
  else
    fail "$skill missing name: field"
  fi
done

# ── Test 5: Each SKILL.md has user-invocable: true ──
echo ""
echo "Test 5: Each SKILL.md has user-invocable: true"
for skill in $ALL_SKILLS; do
  if grep -q "user-invocable: true" "$SKILLS_DIR/$skill/SKILL.md" 2>/dev/null; then
    pass "$skill has user-invocable: true"
  else
    fail "$skill missing user-invocable: true"
  fi
done

# ── Test 6: .claude/skills/ discovery directory exists with 7 entries ──
echo ""
echo "Test 6: .claude/skills/ discovery directory exists with 7 entries"
if [ -d "$CLAUDE_SKILLS_DIR" ]; then
  pass ".claude/skills/ directory exists"
else
  fail ".claude/skills/ directory missing"
fi

entry_count=$(ls -1 "$CLAUDE_SKILLS_DIR" 2>/dev/null | wc -l | tr -d ' ')
if [ "$entry_count" = "7" ]; then
  pass ".claude/skills/ has 7 entries"
else
  fail ".claude/skills/ has $entry_count entries (expected 7)"
fi

# ── Test 7: gc-status has mode reference ──
echo ""
echo "Test 7: gc-status/SKILL.md references mode"
if grep -qi "mode" "$SKILLS_DIR/gc-status/SKILL.md" 2>/dev/null; then
  pass "gc-status references mode"
else
  fail "gc-status missing mode reference"
fi

# ── Test 8: gc-pause has human-active lock reference ──
echo ""
echo "Test 8: gc-pause/SKILL.md references human-active"
if grep -q "human-active" "$SKILLS_DIR/gc-pause/SKILL.md" 2>/dev/null; then
  pass "gc-pause references human-active"
else
  fail "gc-pause missing human-active reference"
fi

# ── Test 9: gc-resume has human-active removal ──
echo ""
echo "Test 9: gc-resume/SKILL.md references removing human-active"
if grep -q "human-active" "$SKILLS_DIR/gc-resume/SKILL.md" 2>/dev/null; then
  pass "gc-resume references human-active"
else
  fail "gc-resume missing human-active reference"
fi

# ── Test 10: gc-triage has gh issue reference ──
echo ""
echo "Test 10: gc-triage/SKILL.md references gh issue"
if grep -q "gh issue" "$SKILLS_DIR/gc-triage/SKILL.md" 2>/dev/null; then
  pass "gc-triage references gh issue"
else
  fail "gc-triage missing gh issue reference"
fi

# ── Test 11: gc-audit has auditor reference ──
echo ""
echo "Test 11: gc-audit/SKILL.md references auditor"
if grep -qi "auditor" "$SKILLS_DIR/gc-audit/SKILL.md" 2>/dev/null; then
  pass "gc-audit references auditor"
else
  fail "gc-audit missing auditor reference"
fi

# ── Test 12: gc-vault-health has .knowledge reference ──
echo ""
echo "Test 12: gc-vault-health/SKILL.md references .knowledge"
if grep -q "\.knowledge" "$SKILLS_DIR/gc-vault-health/SKILL.md" 2>/dev/null; then
  pass "gc-vault-health references .knowledge"
else
  fail "gc-vault-health missing .knowledge reference"
fi

# ── Test 13: gc-verify has uat-queue reference ──
echo ""
echo "Test 13: gc-verify/SKILL.md references uat-queue"
if grep -q "uat-queue" "$SKILLS_DIR/gc-verify/SKILL.md" 2>/dev/null; then
  pass "gc-verify references uat-queue"
else
  fail "gc-verify missing uat-queue reference"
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
