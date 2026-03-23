#!/usr/bin/env bash
# test-validation.sh -- Integration tests for validation.sh
#
# Tests: gc_run_t2a, gc_run_t2b, gc_run_t2c, gc_run_visual_diff,
#        gc_run_multimodal_analysis, gc_run_cross_platform_comparison,
#        gc_run_validation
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

# Copy scripts, config, and supporting files into test GC_DIR
cp -r "$REPO_ROOT/.ground-control/scripts" "$TEST_GC_DIR/scripts"
cp -r "$REPO_ROOT/.ground-control/gc-config" "$TEST_GC_DIR/gc-config"
cp "$REPO_ROOT/.ground-control/visual-diff.ts" "$TEST_GC_DIR/visual-diff.ts"
cp "$REPO_ROOT/.ground-control/multimodal-prompt.md" "$TEST_GC_DIR/multimodal-prompt.md"

export GC_DIR="$TEST_GC_DIR"
export GC_LOG_LEVEL="ERROR"
export PLATFORM="windows"

source "$TEST_GC_DIR/scripts/config.sh"
source "$TEST_GC_DIR/scripts/validation.sh"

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

assert_fn_exists() {
  local test_name="$1"
  local fn_name="$2"
  if type "$fn_name" &>/dev/null; then
    echo "  PASS: $test_name"
    PASS=$((PASS + 1))
  else
    echo "  FAIL: $test_name (function $fn_name not found)"
    FAIL=$((FAIL + 1))
  fi
}

# Cleanup on exit
cleanup() {
  rm -rf "$TEST_DIR"
}
trap cleanup EXIT

echo "=== Validation Framework Integration Tests ==="
echo ""

# ── Test 1: All functions are defined ──
echo "--- function definitions ---"
assert_fn_exists "gc_run_t2a is defined" "gc_run_t2a"
assert_fn_exists "gc_run_t2b is defined" "gc_run_t2b"
assert_fn_exists "gc_run_t2c is defined" "gc_run_t2c"
assert_fn_exists "gc_run_visual_diff is defined" "gc_run_visual_diff"
assert_fn_exists "gc_run_multimodal_analysis is defined" "gc_run_multimodal_analysis"
assert_fn_exists "gc_run_cross_platform_comparison is defined" "gc_run_cross_platform_comparison"
assert_fn_exists "gc_run_validation is defined" "gc_run_validation"

# ── Test 2: gc_run_t2a skips gracefully when Playwright unavailable or no tests ──
echo "--- gc_run_t2a graceful skip ---"
# Either Playwright is not installed or no test files exist -- both should return 0
t2a_exit=0
gc_run_t2a || t2a_exit=$?
assert_eq "gc_run_t2a returns 0 when no tests configured" "0" "$t2a_exit"

# ── Test 3: gc_run_visual_diff handles missing baseline ──
echo "--- gc_run_visual_diff missing baseline ---"
vd_exit=0
gc_run_visual_diff "/tmp/nonexistent-actual.png" "/tmp/nonexistent-baseline.png" "/tmp/diff-out.png" 0.02 || vd_exit=$?
assert_eq "gc_run_visual_diff returns 0 for missing baseline" "0" "$vd_exit"

# ── Test 4: gc_run_t2b handles missing baselines dir ──
echo "--- gc_run_t2b missing baselines dir ---"
t2b_exit=0
gc_run_t2b "nonexistent-platform" || t2b_exit=$?
assert_eq "gc_run_t2b returns 0 for missing baselines dir" "0" "$t2b_exit"

# ── Test 5: validation.sh sources config.sh successfully ──
echo "--- config.sh sourcing ---"
# If we got this far, config.sh was sourced successfully
# Verify key config variables exist
config_ok="true"
[ -z "${GC_DIR:-}" ] && config_ok="false"
assert_eq "config.sh sourced successfully (GC_DIR set)" "true" "$config_ok"

# ── Test 6: gc_run_t2c skips gracefully when Playwright unavailable or no tests ──
echo "--- gc_run_t2c graceful skip ---"
t2c_exit=0
gc_run_t2c || t2c_exit=$?
assert_eq "gc_run_t2c returns 0 when no tests configured" "0" "$t2c_exit"

# ── Test 7: gc_run_multimodal_analysis handles missing screenshot ──
echo "--- gc_run_multimodal_analysis missing screenshot ---"
mm_exit=0
gc_run_multimodal_analysis "/tmp/nonexistent-screenshot.png" || mm_exit=$?
assert_eq "gc_run_multimodal_analysis returns 1 for missing screenshot" "1" "$mm_exit"

# ── Test 8: gc_run_cross_platform_comparison handles missing screenshots ──
echo "--- gc_run_cross_platform_comparison missing screenshots ---"
cp_exit=0
gc_run_cross_platform_comparison "/tmp/nonexistent-win.png" "/tmp/nonexistent-mac.png" || cp_exit=$?
assert_eq "gc_run_cross_platform_comparison returns 1 for missing screenshots" "1" "$cp_exit"

# ── Test 9: gc_run_validation orchestrates gracefully ──
echo "--- gc_run_validation orchestration ---"
# With no Playwright and no baselines, all tiers should skip (return 0)
val_exit=0
gc_run_validation "test-platform" || val_exit=$?
assert_eq "gc_run_validation returns 0 when all tiers skip" "0" "$val_exit"

# ── Test 10: multimodal-prompt.md has both sections ──
echo "--- multimodal-prompt.md sections ---"
single_section=$(sed '/^---$/q' "$TEST_GC_DIR/multimodal-prompt.md" | grep -c "color_contrast" || true)
cross_section=$(sed -n '/^---$/,$ p' "$TEST_GC_DIR/multimodal-prompt.md" | grep -c "Cross-Platform" || true)
assert_eq "multimodal prompt has single-screenshot section" "1" "$single_section"
assert_eq "multimodal prompt has cross-platform section" "1" "$cross_section"

echo ""
echo "=== test-validation: $PASS/$((PASS + FAIL)) passed ==="

[ "$FAIL" -eq 0 ]
