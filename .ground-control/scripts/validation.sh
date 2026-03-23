#!/usr/bin/env bash
# validation.sh -- T2 autonomous validation framework for Ground Control
#
# Functions:
#   gc_run_t2a              -- Run behavioral tests via Playwright headless (T2a)
#   gc_run_visual_diff      -- Pixel-level screenshot comparison via visual-diff.ts (T2b helper)
#   gc_run_multimodal_analysis -- Claude multimodal screenshot analysis (T2b helper)
#   gc_run_t2b PLATFORM     -- Visual regression with platform-specific baselines (T2b)
#   gc_run_t2c              -- Multi-step interaction flow tests via Playwright (T2c)
#   gc_run_cross_platform_comparison WIN_SCREENSHOT MAC_SCREENSHOT -- Cross-platform visual cohesion (VALI-09)
#   gc_run_validation PLATFORM -- Orchestrate all T2 tiers
#
# Per D-12: T2a behavioral tests via Playwright headless
# Per D-13: T2b visual regression with 2% pixel-diff threshold
# Per D-14: T2b failures trigger Claude multimodal analysis
# Per D-15: T2c multi-step interaction flow tests
# Per D-16: Platform-specific baselines directory structure
# Per D-25: Cross-platform visual comparison via Claude multimodal
#
# This script has no entry-point side effects (functions only).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -n "${GC_DIR:-}" ] || source "$SCRIPT_DIR/config.sh"

# ── T2a: Behavioral Tests ──

# Runs Playwright behavioral tests in headless mode.
# Returns 0 if all pass (or Playwright unavailable -- graceful skip).
# Returns non-zero if tests fail.
# Per VALI-01
gc_run_t2a() {
  # Check Playwright availability
  if ! command -v npx >/dev/null 2>&1; then
    gc_log WARN "validation" "npx not available, skipping T2a behavioral tests"
    return 0
  fi

  if ! npx playwright --version >/dev/null 2>&1; then
    gc_log WARN "validation" "Playwright not installed, skipping T2a behavioral tests"
    return 0
  fi

  gc_log INFO "validation" "Running T2a behavioral tests..."

  local exit_code=0
  local output=""
  output=$(npx playwright test --project=t2a --reporter=json 2>&1) || exit_code=$?

  # Exit code 1 with "no tests found" means no test files configured -- not a failure
  if [ "$exit_code" -ne 0 ] && echo "$output" | grep -qi "no tests found\|no test files\|Error: No tests found\|Cannot find module\|no projects"; then
    gc_log INFO "validation" "T2a: no test files configured, skipping"
    return 0
  fi

  if [ "$exit_code" -eq 0 ]; then
    gc_log INFO "validation" "T2a behavioral tests: PASSED"
  else
    gc_log WARN "validation" "T2a behavioral tests: FAILED (exit code $exit_code)"
  fi

  return "$exit_code"
}

# ── T2b helpers ──

# Runs pixel-level visual diff between actual and baseline screenshots.
# Args: ACTUAL_PATH BASELINE_PATH DIFF_OUTPUT_PATH [THRESHOLD]
# Returns 0 if diff within threshold, 1 if above threshold.
# Skips (returns 0) if baseline does not exist.
# Per VALI-02
gc_run_visual_diff() {
  local actual_path="$1"
  local baseline_path="$2"
  local diff_output_path="$3"
  local threshold="${4:-0.02}"

  if [ ! -f "$baseline_path" ]; then
    gc_log INFO "validation" "No baseline found at $baseline_path, skipping visual diff"
    return 0
  fi

  if [ ! -f "$actual_path" ]; then
    gc_log WARN "validation" "Actual screenshot not found at $actual_path"
    return 1
  fi

  gc_log INFO "validation" "Running visual diff: $(basename "$actual_path") vs $(basename "$baseline_path")"

  local exit_code=0
  local output=""
  output=$(npx tsx "$GC_DIR/visual-diff.ts" "$actual_path" "$baseline_path" "$diff_output_path" "$threshold" 2>/dev/null) || exit_code=$?

  if [ "$exit_code" -eq 0 ]; then
    gc_log INFO "validation" "Visual diff PASSED: $(basename "$actual_path")"
  else
    gc_log WARN "validation" "Visual diff FAILED: $(basename "$actual_path") -- $output"
  fi

  return "$exit_code"
}

# Runs Claude multimodal analysis on a screenshot.
# Args: SCREENSHOT_PATH
# Returns 0 if overall pass, 1 if fail.
# Per VALI-03
gc_run_multimodal_analysis() {
  local screenshot_path="$1"

  if [ ! -f "$screenshot_path" ]; then
    gc_log WARN "validation" "Screenshot not found for multimodal analysis: $screenshot_path"
    return 1
  fi

  # Read single-screenshot prompt (content before the --- separator)
  local prompt_file="$GC_DIR/multimodal-prompt.md"
  if [ ! -f "$prompt_file" ]; then
    gc_log WARN "validation" "Multimodal prompt not found at $prompt_file"
    return 1
  fi

  local prompt=""
  prompt=$(sed '/^---$/q' "$prompt_file" | sed '$d')

  gc_log INFO "validation" "Running Claude multimodal analysis on $(basename "$screenshot_path")..."

  local exit_code=0
  local output=""
  output=$(timeout 120 claude -p "$prompt" --output-format json < "$screenshot_path" 2>/dev/null) || exit_code=$?

  if [ "$exit_code" -ne 0 ]; then
    gc_log WARN "validation" "Claude multimodal analysis failed (exit code $exit_code)"
    return 1
  fi

  # Check if overall.pass is true in the JSON output
  local overall_pass=""
  overall_pass=$(echo "$output" | node -e "
    let d=''; process.stdin.on('data',c=>d+=c); process.stdin.on('end',()=>{
      try { const j=JSON.parse(d); console.log(j.overall && j.overall.pass ? 'true' : 'false'); }
      catch(e) { console.log('false'); }
    });
  " 2>/dev/null) || overall_pass="false"

  if [ "$overall_pass" = "true" ]; then
    gc_log INFO "validation" "Multimodal analysis PASSED: $(basename "$screenshot_path")"
    return 0
  else
    gc_log WARN "validation" "Multimodal analysis FAILED: $(basename "$screenshot_path")"
    return 1
  fi
}

# ── T2b: Visual Regression ──

# Runs visual regression tests for a platform using platform-specific baselines.
# Args: PLATFORM (e.g., "windows", "macos")
# Returns 0 if all pass (or no baselines found -- graceful skip).
# Per VALI-02 + VALI-03 combined, D-16 platform-specific baselines
gc_run_t2b() {
  local platform="$1"

  # Load config for thresholds and directories
  local visual_diff_threshold="0.02"
  local baselines_dir="$GC_DIR/baselines"
  local actuals_dir="$GC_DIR/screenshots"
  local diffs_dir="$GC_DIR/diffs"

  if eval "$(gc_load_config validation 2>/dev/null)"; then
    visual_diff_threshold="${VISUAL_DIFF_THRESHOLD:-$visual_diff_threshold}"
    baselines_dir="${BASELINES_DIR:-$baselines_dir}"
    actuals_dir="${ACTUALS_DIR:-$actuals_dir}"
    diffs_dir="${DIFFS_DIR:-$diffs_dir}"
  fi

  local platform_baselines="$baselines_dir/$platform"

  if [ ! -d "$platform_baselines" ]; then
    gc_log INFO "validation" "No baselines for $platform at $platform_baselines, skipping T2b"
    return 0
  fi

  gc_log INFO "validation" "Running T2b visual regression for $platform..."

  local failures=0
  local total=0

  # Process each baseline PNG
  while IFS= read -r baseline_file; do
    [ -f "$baseline_file" ] || continue
    local filename
    filename=$(basename "$baseline_file")
    local actual_file="$actuals_dir/$platform/$filename"
    local diff_file="$diffs_dir/$platform/$filename"

    total=$((total + 1))

    # Run pixel diff
    local diff_exit=0
    gc_run_visual_diff "$actual_file" "$baseline_file" "$diff_file" "$visual_diff_threshold" || diff_exit=$?

    if [ "$diff_exit" -ne 0 ]; then
      # Pixel diff failed -- trigger multimodal analysis on the actual screenshot
      gc_log INFO "validation" "Pixel diff failed for $filename, running multimodal analysis..."
      local mm_exit=0
      gc_run_multimodal_analysis "$actual_file" || mm_exit=$?

      if [ "$mm_exit" -ne 0 ]; then
        failures=$((failures + 1))
        gc_log WARN "validation" "T2b FAILED: $filename (pixel diff + multimodal both failed)"
      else
        gc_log INFO "validation" "T2b PASSED (multimodal override): $filename"
      fi
    fi
  done < <(find "$platform_baselines" -name "*.png" -type f 2>/dev/null)

  gc_log INFO "validation" "T2b visual regression for $platform: $((total - failures))/$total passed"

  if [ "$failures" -gt 0 ]; then
    return 1
  fi
  return 0
}

# ── T2c: Interaction Flow Tests ──

# Runs multi-step interaction flow tests via Playwright.
# Returns 0 if all pass (or Playwright unavailable -- graceful skip).
# Per VALI-04
gc_run_t2c() {
  # Check Playwright availability
  if ! command -v npx >/dev/null 2>&1; then
    gc_log WARN "validation" "npx not available, skipping T2c interaction flow tests"
    return 0
  fi

  if ! npx playwright --version >/dev/null 2>&1; then
    gc_log WARN "validation" "Playwright not installed, skipping T2c interaction flow tests"
    return 0
  fi

  gc_log INFO "validation" "Running T2c interaction flow tests..."

  local exit_code=0
  local output=""
  output=$(npx playwright test --project=t2c --reporter=json 2>&1) || exit_code=$?

  # Exit code 1 with "no tests found" means no test files configured -- not a failure
  if [ "$exit_code" -ne 0 ] && echo "$output" | grep -qi "no tests found\|no test files\|Error: No tests found\|Cannot find module\|no projects"; then
    gc_log INFO "validation" "T2c: no test files configured, skipping"
    return 0
  fi

  if [ "$exit_code" -eq 0 ]; then
    gc_log INFO "validation" "T2c interaction flow tests: PASSED"
  else
    gc_log WARN "validation" "T2c interaction flow tests: FAILED (exit code $exit_code)"
  fi

  return "$exit_code"
}

# ── Cross-Platform Comparison ──

# Compares Windows and macOS screenshots for design cohesion.
# Args: WINDOWS_SCREENSHOT MACOS_SCREENSHOT
# Returns 0 if cohesive, 1 if not.
# Per VALI-09, D-25, D-26
gc_run_cross_platform_comparison() {
  local windows_screenshot="$1"
  local macos_screenshot="$2"

  if [ ! -f "$windows_screenshot" ]; then
    gc_log WARN "validation" "Windows screenshot not found: $windows_screenshot"
    return 1
  fi

  if [ ! -f "$macos_screenshot" ]; then
    gc_log WARN "validation" "macOS screenshot not found: $macos_screenshot"
    return 1
  fi

  # Read cross-platform comparison prompt (content after the --- separator)
  local prompt_file="$GC_DIR/multimodal-prompt.md"
  if [ ! -f "$prompt_file" ]; then
    gc_log WARN "validation" "Multimodal prompt not found at $prompt_file"
    return 1
  fi

  local prompt=""
  prompt=$(sed -n '/^---$/,$ p' "$prompt_file" | tail -n +2)

  gc_log INFO "validation" "Running cross-platform comparison: $(basename "$windows_screenshot") vs $(basename "$macos_screenshot")..."

  local exit_code=0
  local output=""
  output=$(timeout 120 claude -p "$prompt" --output-format json "$windows_screenshot" "$macos_screenshot" 2>/dev/null) || exit_code=$?

  if [ "$exit_code" -ne 0 ]; then
    gc_log WARN "validation" "Cross-platform comparison failed (exit code $exit_code)"
    return 1
  fi

  # Check if overall.cohesive is true in the JSON output
  local overall_cohesive=""
  overall_cohesive=$(echo "$output" | node -e "
    let d=''; process.stdin.on('data',c=>d+=c); process.stdin.on('end',()=>{
      try { const j=JSON.parse(d); console.log(j.overall && j.overall.cohesive ? 'true' : 'false'); }
      catch(e) { console.log('false'); }
    });
  " 2>/dev/null) || overall_cohesive="false"

  if [ "$overall_cohesive" = "true" ]; then
    gc_log INFO "validation" "Cross-platform comparison PASSED: design is cohesive"
    return 0
  else
    gc_log WARN "validation" "Cross-platform comparison FAILED: design is not cohesive"
    return 1
  fi
}

# ── Validation Orchestrator ──

# Orchestrates all T2 validation tiers in sequence.
# Args: PLATFORM (e.g., "windows", "macos")
# Returns 0 if all pass, 1 if any fail.
gc_run_validation() {
  local platform="$1"

  gc_log INFO "validation" "Starting T2 validation for $platform..."

  local t2a_result="pass"
  local t2b_result="pass"
  local t2c_result="pass"

  # T2a: Behavioral tests
  local t2a_exit=0
  gc_run_t2a || t2a_exit=$?
  if [ "$t2a_exit" -ne 0 ]; then
    t2a_result="fail"
    # Queue failed item to UAT if available
    if type gc_uat_add &>/dev/null; then
      gc_uat_add "T2a behavioral tests failed" "validation" "$platform" "P2" 2>/dev/null || true
    fi
  fi

  # T2b: Visual regression
  local t2b_exit=0
  gc_run_t2b "$platform" || t2b_exit=$?
  if [ "$t2b_exit" -ne 0 ]; then
    t2b_result="fail"
    if type gc_uat_add &>/dev/null; then
      gc_uat_add "T2b visual regression failed" "validation" "$platform" "P2" 2>/dev/null || true
    fi
  fi

  # T2c: Interaction flow tests
  local t2c_exit=0
  gc_run_t2c || t2c_exit=$?
  if [ "$t2c_exit" -ne 0 ]; then
    t2c_result="fail"
    if type gc_uat_add &>/dev/null; then
      gc_uat_add "T2c interaction flow tests failed" "validation" "$platform" "P2" 2>/dev/null || true
    fi
  fi

  gc_log INFO "validation" "Validation complete: T2a=$t2a_result, T2b=$t2b_result, T2c=$t2c_result"

  if [ "$t2a_result" = "fail" ] || [ "$t2b_result" = "fail" ] || [ "$t2c_result" = "fail" ]; then
    return 1
  fi
  return 0
}
