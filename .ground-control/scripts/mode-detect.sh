#!/usr/bin/env bash
# mode-detect.sh -- Device manifest I/O and operational mode detection
#
# Provides:
#   write_manifest   - Creates device manifest JSON in .ground-control/devices/
#   detect_mode      - Returns SOLO, PENDING, or COLLABORATIVE based on manifests
#   detect_mode_transition - Detects mode changes and sends notifications
#
# Sources: config.sh (for gc_log, PLATFORM), notify.sh (for gc_notify)
#
# This script has no entry-point side effects (functions only) so it can be
# sourced by supervisor.sh and tested directly.

# Source config.sh if not already loaded (provides gc_log, PLATFORM, GC_DIR)
[ -n "$GC_DIR" ] || source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/config.sh"

# Source notify.sh if gc_notify not already available
type gc_notify &>/dev/null || source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/notify.sh"

# ── Device manifest I/O ──

# Creates a device manifest JSON file for the current platform.
# Output: .ground-control/devices/{platform}.json
# Per BOOT-01, BOOT-02, D-15, D-16
write_manifest() {
  local devices_dir="$GC_DIR/devices"
  local manifest_file="$devices_dir/$PLATFORM.json"

  mkdir -p "$devices_dir"

  local hostname_val
  hostname_val=$(hostname)

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  local branch
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo "unknown")

  # Use printf for JSON construction (no jq dependency, per Phase 1 pattern)
  printf '{"platform":"%s","hostname":"%s","initialized":"%s","gc_version":"%s","dev_branch":"%s","status":"ready"}' \
    "$PLATFORM" \
    "$hostname_val" \
    "$timestamp" \
    "0.1.0" \
    "$branch" \
    > "$manifest_file"

  gc_log INFO "mode-detect" "Wrote device manifest: $manifest_file"
}

# ── Mode detection ──

# Reads all device manifests and determines operational mode.
# Returns (stdout): SOLO, PENDING, or COLLABORATIVE
#
# Rules (per D-17, D-18, D-19, D-20):
#   COLLABORATIVE: 2+ ready manifests
#   PENDING:       total >= 2 but ready < 2
#   SOLO:          otherwise (0 or 1 ready, total < 2)
detect_mode() {
  local devices_dir="$GC_DIR/devices"

  # No devices directory or no JSON files -> SOLO
  if [ ! -d "$devices_dir" ]; then
    echo "SOLO"
    return 0
  fi

  local total=0
  local ready=0

  # Read each manifest and count statuses
  for manifest_file in "$devices_dir"/*.json; do
    # Handle no-match glob (no .json files)
    [ -f "$manifest_file" ] || continue

    total=$((total + 1))

    # Extract status field using node one-liner (per Don't Hand-Roll table)
    # Pass file path via process.argv to avoid quoting/escaping issues
    local status
    status=$(node -e "
      const fs = require('fs');
      try {
        const m = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
        console.log(m.status || 'unknown');
      } catch(e) {
        console.log('unknown');
      }
    " "$manifest_file" 2>/dev/null)

    if [ "$status" = "ready" ]; then
      ready=$((ready + 1))
    fi
  done

  # Determine mode
  if [ "$ready" -ge 2 ]; then
    echo "COLLABORATIVE"
  elif [ "$total" -ge 2 ] && [ "$ready" -lt 2 ]; then
    echo "PENDING"
  else
    echo "SOLO"
  fi
}

# ── Mode transition detection ──

# Compares previous mode to current mode and notifies on change.
# Previous mode stored in .ground-control/last-mode.txt
# Per BOOT-07, BOOT-08, D-21, D-22
#
# Returns (stdout): current mode
detect_mode_transition() {
  local mode_file="$GC_DIR/last-mode.txt"

  # Read previous mode (default to empty if file doesn't exist)
  local prev_mode=""
  if [ -f "$mode_file" ]; then
    prev_mode=$(cat "$mode_file")
  fi

  # Get current mode
  local current_mode
  current_mode=$(detect_mode)

  # Detect transition
  if [ -n "$prev_mode" ] && [ "$prev_mode" != "$current_mode" ]; then
    gc_log WARN "mode-detect" "Mode changed: $prev_mode -> $current_mode"
    gc_notify WARN "Ground Control" "Mode changed: $prev_mode -> $current_mode"
  fi

  # Store current mode
  echo "$current_mode" > "$mode_file"

  echo "$current_mode"
}
