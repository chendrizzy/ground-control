#!/usr/bin/env bash
# test-vault.sh -- Integration tests for vault.sh core functions
#
# Tests: vault_init, vault_create_entry, vault_read_field, vault_update_field,
#        vault_read_tags, vault_is_stale, vault_count_references
# Follows established pattern from test-audit-track.sh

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
source "$TEST_GC_DIR/scripts/vault.sh"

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

assert_dir_exists() {
  local test_name="$1"
  local dirpath="$2"
  if [ -d "$dirpath" ]; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (dir not found: $dirpath)"
    FAIL=$((FAIL + 1))
  fi
}

assert_exit_code() {
  local test_name="$1"
  local expected="$2"
  local actual="$3"
  if [ "$expected" = "$actual" ]; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (expected exit $expected, got $actual)"
    FAIL=$((FAIL + 1))
  fi
}

# Cleanup on exit
cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

echo "=== Vault Core Integration Tests ==="
echo ""

# ── Test 1: vault_init creates all directories ──
echo "--- vault_init ---"
vault_init
assert_dir_exists "vault_init creates patterns/" ".knowledge/patterns"
assert_dir_exists "vault_init creates hypotheses/" ".knowledge/hypotheses"
assert_dir_exists "vault_init creates decisions/" ".knowledge/decisions"
assert_dir_exists "vault_init creates retrospectives/" ".knowledge/retrospectives"
assert_dir_exists "vault_init creates experiments/" ".knowledge/experiments"
assert_dir_exists "vault_init creates _meta/" ".knowledge/_meta"
assert_dir_exists "vault_init creates _meta/archived/" ".knowledge/_meta/archived"
assert_file_exists "vault_init creates _meta/schema.md" ".knowledge/_meta/schema.md"

# ── Test 2: vault_init is idempotent ──
echo "--- vault_init idempotent ---"
vault_init
exit_code=$?
assert_eq "vault_init second call returns 0" "0" "$exit_code"

# ── Test 3: vault_create_entry creates file with correct frontmatter ──
echo "--- vault_create_entry ---"
result=$(vault_create_entry "pattern" "test-pattern" "test-source")
assert_file_exists "create_entry creates file" ".knowledge/patterns/test-pattern.md"

type_val=$(vault_read_field ".knowledge/patterns/test-pattern.md" "type")
assert_eq "entry type is pattern" "pattern" "$type_val"

status_val=$(vault_read_field ".knowledge/patterns/test-pattern.md" "status")
assert_eq "entry status is active" "active" "$status_val"

confidence_val=$(vault_read_field ".knowledge/patterns/test-pattern.md" "confidence")
assert_eq "entry confidence is medium" "medium" "$confidence_val"

source_val=$(vault_read_field ".knowledge/patterns/test-pattern.md" "source")
assert_eq "entry source matches" "test-source" "$source_val"

ref_count=$(vault_read_field ".knowledge/patterns/test-pattern.md" "reference_count")
assert_eq "entry reference_count is 0" "0" "$ref_count"

tags_val=$(vault_read_field ".knowledge/patterns/test-pattern.md" "tags")
assert_eq "entry tags is empty array" "[]" "$tags_val"

created_val=$(vault_read_field ".knowledge/patterns/test-pattern.md" "created")
assert_contains "entry created has ISO timestamp" "T" "$created_val"

updated_val=$(vault_read_field ".knowledge/patterns/test-pattern.md" "updated")
assert_contains "entry updated has ISO timestamp" "T" "$updated_val"

# ── Test 4: vault_create_entry duplicate returns 1 ──
echo "--- vault_create_entry duplicate ---"
dup_exit=0
vault_create_entry "pattern" "test-pattern" 2>/dev/null || dup_exit=$?
assert_eq "duplicate entry returns 1" "1" "$dup_exit"

# ── Test 5: vault_create_entry invalid type returns 1 ──
echo "--- vault_create_entry invalid type ---"
invalid_exit=0
vault_create_entry "invalid-type" "some-slug" 2>/dev/null || invalid_exit=$?
assert_eq "invalid type returns 1" "1" "$invalid_exit"

# ── Test 6: vault_read_field reads fields correctly ──
echo "--- vault_read_field ---"
type_result=$(vault_read_field ".knowledge/patterns/test-pattern.md" "type")
assert_eq "read_field type" "pattern" "$type_result"

status_result=$(vault_read_field ".knowledge/patterns/test-pattern.md" "status")
assert_eq "read_field status" "active" "$status_result"

ref_result=$(vault_read_field ".knowledge/patterns/test-pattern.md" "reference_count")
assert_eq "read_field reference_count" "0" "$ref_result"

# ── Test 7: vault_update_field changes field in-place ──
echo "--- vault_update_field ---"
vault_update_field ".knowledge/patterns/test-pattern.md" "status" "flagged"
new_status=$(vault_read_field ".knowledge/patterns/test-pattern.md" "status")
assert_eq "update_field changes status" "flagged" "$new_status"

# Verify other fields are untouched
unchanged_type=$(vault_read_field ".knowledge/patterns/test-pattern.md" "type")
assert_eq "update_field preserves other fields" "pattern" "$unchanged_type"

# ── Test 8: vault_read_tags parses tag arrays ──
echo "--- vault_read_tags ---"
# Manually set tags on an entry
vault_update_field ".knowledge/patterns/test-pattern.md" "tags" "[cross-platform, testing]"
tags_output=$(vault_read_tags ".knowledge/patterns/test-pattern.md")
tag_count=$(echo "$tags_output" | wc -l | tr -d ' ')
assert_eq "read_tags returns 2 tags" "2" "$tag_count"
assert_contains "read_tags includes cross-platform" "cross-platform" "$tags_output"
assert_contains "read_tags includes testing" "testing" "$tags_output"

# ── Test 9: vault_is_stale ──
echo "--- vault_is_stale ---"
# A date 31 days ago should be stale with threshold of 30
old_date=$(node -e "const d = new Date(); d.setDate(d.getDate() - 31); console.log(d.toISOString())")
vault_is_stale "$old_date" 30
stale_exit=$?
assert_eq "31-day-old date is stale (threshold 30)" "0" "$stale_exit"

# Yesterday should be fresh with threshold of 30
yesterday=$(node -e "const d = new Date(); d.setDate(d.getDate() - 1); console.log(d.toISOString())")
fresh_exit=0
vault_is_stale "$yesterday" 30 || fresh_exit=$?
assert_eq "1-day-old date is fresh (threshold 30)" "1" "$fresh_exit"

# ── Test 10: vault_count_references ──
echo "--- vault_count_references ---"
# Create 3 entries that reference test-pattern via wikilink
vault_create_entry "hypothesis" "ref-one" "test"
echo "See [[test-pattern]] for details." >> ".knowledge/hypotheses/ref-one.md"

vault_create_entry "hypothesis" "ref-two" "test"
echo "Related: [[test-pattern]]" >> ".knowledge/hypotheses/ref-two.md"

vault_create_entry "decision" "ref-three" "test"
echo "Based on [[test-pattern]] findings." >> ".knowledge/decisions/ref-three.md"

count=$(vault_count_references "test-pattern")
assert_eq "count_references finds 3 references" "3" "$count"

# ── Test 11: vault_count_references excludes self ──
echo "--- vault_count_references excludes self ---"
# Add a self-reference to test-pattern
echo "Self-ref: [[test-pattern]]" >> ".knowledge/patterns/test-pattern.md"
count_no_self=$(vault_count_references "test-pattern")
assert_eq "count_references excludes self-reference" "3" "$count_no_self"

# ── Test 12: all entry types create correctly ──
echo "--- all entry types ---"
vault_create_entry "hypothesis" "type-test-hyp" "test"
assert_file_exists "hypothesis entry created" ".knowledge/hypotheses/type-test-hyp.md"

vault_create_entry "decision" "type-test-dec" "test"
assert_file_exists "decision entry created" ".knowledge/decisions/type-test-dec.md"

vault_create_entry "retrospective" "type-test-retro" "test"
assert_file_exists "retrospective entry created" ".knowledge/retrospectives/type-test-retro.md"

vault_create_entry "experiment" "type-test-exp" "test"
assert_file_exists "experiment entry created" ".knowledge/experiments/type-test-exp.md"

echo ""
echo "=== Lifecycle & Meta Integration Tests ==="
echo ""

# ── Test 13: vault_flag_stale flags old active entries ──
echo "--- vault_flag_stale ---"
# Reset test-pattern to active for this test
vault_update_field ".knowledge/patterns/test-pattern.md" "status" "active"
# Set updated to 31 days ago
old_date_31=$(node -e "console.log(new Date(Date.now() - 31*86400000).toISOString().replace(/\.\d+Z/,'Z'))")
vault_update_field ".knowledge/patterns/test-pattern.md" "updated" "$old_date_31"
flagged_count=$(vault_flag_stale)
new_status=$(vault_read_field ".knowledge/patterns/test-pattern.md" "status")
assert_eq "vault_flag_stale changes active to flagged" "flagged" "$new_status"
assert_contains "vault_flag_stale returns count" "1" "$flagged_count"

# ── Test 14: vault_flag_stale skips non-active ──
echo "--- vault_flag_stale skips non-active ---"
vault_create_entry "pattern" "skip-validated" "test"
vault_update_field ".knowledge/patterns/skip-validated.md" "status" "validated"
old_date_32=$(node -e "console.log(new Date(Date.now() - 32*86400000).toISOString().replace(/\.\d+Z/,'Z'))")
vault_update_field ".knowledge/patterns/skip-validated.md" "updated" "$old_date_32"
vault_flag_stale > /dev/null
skip_status=$(vault_read_field ".knowledge/patterns/skip-validated.md" "status")
assert_eq "vault_flag_stale skips validated entries" "validated" "$skip_status"

# ── Test 15: vault_archive_flagged archives old flagged entries ──
echo "--- vault_archive_flagged ---"
vault_create_entry "pattern" "archive-me" "test"
vault_update_field ".knowledge/patterns/archive-me.md" "status" "flagged"
old_date_91=$(node -e "console.log(new Date(Date.now() - 91*86400000).toISOString().replace(/\.\d+Z/,'Z'))")
vault_update_field ".knowledge/patterns/archive-me.md" "updated" "$old_date_91"
archived_count=$(vault_archive_flagged)
# Original file should no longer exist
archive_gone=false
[ ! -f ".knowledge/patterns/archive-me.md" ] && archive_gone=true
assert_eq "vault_archive_flagged removes original file" "true" "$archive_gone"
# File should exist in _meta/archived/ with the slug in its name
archived_found=false
ls .knowledge/_meta/archived/*archive-me* >/dev/null 2>&1 && archived_found=true
assert_eq "vault_archive_flagged moves to _meta/archived/" "true" "$archived_found"

# ── Test 16: vault_update_references counts correctly ──
echo "--- vault_update_references ---"
vault_create_entry "pattern" "entry-a" "test"
vault_create_entry "hypothesis" "entry-b" "test"
vault_create_entry "hypothesis" "entry-c" "test"
echo "See [[entry-a]] for details." >> ".knowledge/hypotheses/entry-b.md"
echo "Related: [[entry-a]]" >> ".knowledge/hypotheses/entry-c.md"
vault_update_references
ref_count_a=$(vault_read_field ".knowledge/patterns/entry-a.md" "reference_count")
assert_eq "vault_update_references sets entry-a refs to 2" "2" "$ref_count_a"

# ── Test 17: vault_promote_validated promotes 3+ ref entries ──
echo "--- vault_promote_validated ---"
vault_create_entry "pattern" "popular-entry" "test"
vault_update_field ".knowledge/patterns/popular-entry.md" "reference_count" "3"
vault_promote_validated
promoted_status=$(vault_read_field ".knowledge/patterns/popular-entry.md" "status")
assert_eq "vault_promote_validated promotes active entry with 3 refs" "validated" "$promoted_status"

# ── Test 18: vault_generate_index creates index with wikilinks ──
echo "--- vault_generate_index ---"
vault_generate_index
assert_file_exists "vault_generate_index creates _meta/index.md" ".knowledge/_meta/index.md"
index_content=$(cat ".knowledge/_meta/index.md")
assert_contains "index contains ## Patterns section" "## Patterns" "$index_content"
assert_contains "index contains ## Decisions section" "## Decisions" "$index_content"
# Use grep -F for fixed-string match (wikilink brackets confuse regex)
if echo "$index_content" | grep -qF "[[entry-a]]"; then
  echo "  PASS: index contains wikilink for entry-a"
  PASS=$((PASS + 1))
else
  echo "  FAIL: index contains wikilink for entry-a"
  FAIL=$((FAIL + 1))
fi
if echo "$index_content" | grep -qF "[[popular-entry]]"; then
  echo "  PASS: index contains wikilink for popular-entry"
  PASS=$((PASS + 1))
else
  echo "  FAIL: index contains wikilink for popular-entry"
  FAIL=$((FAIL + 1))
fi

# ── Test 19: vault_health_check creates health report ──
echo "--- vault_health_check ---"
vault_health_check
assert_file_exists "vault_health_check creates _meta/health.md" ".knowledge/_meta/health.md"
health_content=$(cat ".knowledge/_meta/health.md")
assert_contains "health report contains Total Entries" "Total Entries" "$health_content"
assert_contains "health report contains Active metric" "Active" "$health_content"
assert_contains "health report contains Flagged metric" "Flagged" "$health_content"

# ── Test 20: vault_check_evolution runs without error below threshold ──
echo "--- vault_check_evolution (below threshold) ---"
# Create 4 entries with same tag (below threshold of 5)
for i in 1 2 3 4; do
  vault_create_entry "experiment" "evo-test-$i" "test"
  vault_update_field ".knowledge/experiments/evo-test-$i.md" "tags" "[cross-platform]"
done
evo_exit=0
vault_check_evolution || evo_exit=$?
assert_eq "vault_check_evolution exits 0 below threshold" "0" "$evo_exit"

echo ""
echo "=== Results: $PASS passed, $FAIL failed ==="

[ "$FAIL" -eq 0 ]
