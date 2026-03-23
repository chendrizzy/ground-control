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
echo "=== Results: $PASS passed, $FAIL failed ==="

[ "$FAIL" -eq 0 ]
