#!/usr/bin/env bash
# human-detect.sh — 3-layer human activity detection with state machine
#
# Implements Ground Control's human detection system:
#   Layer 1: Lock file (.human-active) with TTL-based expiry
#   Layer 2: Git state (uncommitted changes + recent human commits)
#   Layer 3: Process detection (interactive Claude Code sessions)
#
# State machine: AUTONOMOUS -> HUMAN_ACTIVE -> COOLDOWN -> AUTONOMOUS
# Decision matrix: BLOCKED / LIMITED / CLEAR
#
# Entry point: detect_human_activity (returns current state via echo)
# Commands: detect | resume | state
#
# Usage:
#   source human-detect.sh   # for library use
#   ./human-detect.sh detect  # run detection
#   ./human-detect.sh resume  # manual resume
#   ./human-detect.sh state   # read current state

set -euo pipefail

# ── Source dependencies ──

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/notify.sh"

# ── Load human detection config ──

gc_load_config human_detection 2>/dev/null || true

# Set defaults if config not loaded (per D-08)
LOCK_FILE_TTL_HOURS="${LOCK_FILE_TTL_HOURS:-4}"
COOLDOWN_SECONDS="${COOLDOWN_SECONDS:-300}"
SHORT_POLL_INTERVAL_SECONDS="${SHORT_POLL_INTERVAL_SECONDS:-30}"
RECENT_COMMIT_WINDOW_MINUTES="${RECENT_COMMIT_WINDOW_MINUTES:-10}"

# Compute derived constants
LOCK_FILE_TTL_SECONDS=$(( LOCK_FILE_TTL_HOURS * 3600 ))

# ══════════════════════════════════════════════════════════════
# STATE MACHINE FILE I/O
# ══════════════════════════════════════════════════════════════

# Reads the current state from the state file.
# Returns "AUTONOMOUS" if file does not exist or is unreadable.
read_state() {
  if [ ! -f "$STATE_FILE" ]; then
    echo "AUTONOMOUS"
    return
  fi

  local state
  state=$(grep -o '"state":"[^"]*"' "$STATE_FILE" 2>/dev/null | cut -d'"' -f4) || true

  if [ -z "$state" ]; then
    echo "AUTONOMOUS"
  else
    echo "$state"
  fi
}

# Writes a new state to the state file as JSON.
# Args: NEW_STATE
write_state() {
  local new_state="$1"
  local now
  now=$(date +%s)

  # Ensure directory exists
  mkdir -p "$(dirname "$STATE_FILE")"

  printf '{"state":"%s","since":%s,"cooldown_start":%s}\n' \
    "$new_state" "$now" "${COOLDOWN_START:-0}" > "$STATE_FILE"

  gc_log INFO "human" "State transition -> $new_state"
}

# Reads the cooldown_start timestamp from the state file.
# Returns 0 if not found or file doesn't exist.
read_cooldown_start() {
  local value
  value=$(grep -o '"cooldown_start":[0-9]*' "$STATE_FILE" 2>/dev/null | cut -d':' -f2) || true

  if [ -z "$value" ]; then
    echo "0"
  else
    echo "$value"
  fi
}

# ══════════════════════════════════════════════════════════════
# LAYER 1: Lock File Detection (HUMN-01, HUMN-02, HUMN-09)
# ══════════════════════════════════════════════════════════════

# Checks for .human-active lock file presence and age.
# Returns: "active" (lock present and valid), "expired" (auto-removed), "clear" (no lock)
check_lock_file() {
  if [ ! -f "$LOCK_FILE" ]; then
    echo "clear"
    return
  fi

  local age
  age=$(file_age_seconds "$LOCK_FILE") || { echo "clear"; return; }

  if (( age > LOCK_FILE_TTL_SECONDS )); then
    gc_log WARN "human" "Lock file expired (age: ${age}s, TTL: ${LOCK_FILE_TTL_SECONDS}s)"
    rm -f "$LOCK_FILE"
    gc_notify WARN "Ground Control" "Human lock file expired after ${LOCK_FILE_TTL_HOURS}h -- auto-removed"
    echo "expired"
    return
  fi

  gc_log INFO "human" "Lock file present (age: ${age}s)"
  echo "active"
}

# ══════════════════════════════════════════════════════════════
# LAYER 2: Git State Detection (HUMN-03, HUMN-04)
# ══════════════════════════════════════════════════════════════

# Checks for uncommitted changes and recent human commits.
# Returns: number of positive signals (0, 1, or 2)
check_git_state() {
  local signals=0

  # Check uncommitted changes (staged or unstaged)
  if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    gc_log INFO "human" "Uncommitted changes detected"
    signals=$((signals + 1))
  fi

  # Check recent human commits (non-gc-daemon commits in the time window)
  local human_commits
  human_commits=$(git log --since="${RECENT_COMMIT_WINDOW_MINUTES} minutes ago" \
    --format='%an' 2>/dev/null | grep -v "$GC_COMMITTER" | wc -l | tr -d ' ') || true

  if [ -n "$human_commits" ] && (( human_commits > 0 )); then
    gc_log INFO "human" "$human_commits human commit(s) in last ${RECENT_COMMIT_WINDOW_MINUTES}min"
    signals=$((signals + 1))
  fi

  echo "$signals"
}

# ══════════════════════════════════════════════════════════════
# LAYER 3: Process Detection (HUMN-05)
# ══════════════════════════════════════════════════════════════

# Checks for interactive Claude Code sessions not spawned by supervisor.
# Returns: "active" or "clear"
check_claude_process() {
  if has_interactive_claude; then
    gc_log INFO "human" "Interactive Claude session detected"
    echo "active"
  else
    echo "clear"
  fi
}

# ══════════════════════════════════════════════════════════════
# DECISION MATRIX (HUMN-07)
# ══════════════════════════════════════════════════════════════

# Evaluates combined detection signals and returns operation mode.
# Args: LOCK_STATUS GIT_SIGNALS CLAUDE_STATUS
# Returns: "BLOCKED" (no dev, no push, no audit)
#          "LIMITED" (pull only, no dev, no push)
#          "CLEAR"   (full autonomous operation)
get_decision() {
  local lock_status="$1"
  local git_signals="$2"
  local claude_status="$3"

  if [ "$lock_status" = "active" ] || [ "$claude_status" = "active" ]; then
    echo "BLOCKED"
  elif (( git_signals > 0 )); then
    echo "LIMITED"
  else
    echo "CLEAR"
  fi
}

# ══════════════════════════════════════════════════════════════
# STATE MACHINE (HUMN-06, D-19)
# ══════════════════════════════════════════════════════════════

# Runs the state machine: reads current state, evaluates detection layers,
# transitions state based on the decision matrix.
# Returns: new state (AUTONOMOUS, HUMAN_ACTIVE, or COOLDOWN)
run_state_machine() {
  local current_state
  current_state=$(read_state)

  # Run all three detection layers
  local lock_status
  lock_status=$(check_lock_file)
  local git_signals
  git_signals=$(check_git_state)
  local claude_status
  claude_status=$(check_claude_process)

  # Evaluate combined signals
  local decision
  decision=$(get_decision "$lock_status" "$git_signals" "$claude_status")

  case "$current_state" in
    AUTONOMOUS)
      if [ "$decision" != "CLEAR" ]; then
        write_state "HUMAN_ACTIVE"
        gc_notify WARN "Ground Control" "Human activity detected -- pausing autonomous development"
        echo "HUMAN_ACTIVE"
      else
        echo "AUTONOMOUS"
      fi
      ;;
    HUMAN_ACTIVE)
      if [ "$decision" = "CLEAR" ]; then
        COOLDOWN_START=$(date +%s)
        write_state "COOLDOWN"
        gc_log INFO "human" "All signals clear -- entering cooldown (${COOLDOWN_SECONDS}s)"
        echo "COOLDOWN"
      else
        echo "HUMAN_ACTIVE"
      fi
      ;;
    COOLDOWN)
      if [ "$decision" != "CLEAR" ]; then
        write_state "HUMAN_ACTIVE"
        gc_log INFO "human" "Activity resumed during cooldown -- back to HUMAN_ACTIVE"
        echo "HUMAN_ACTIVE"
      else
        local cooldown_start
        cooldown_start=$(read_cooldown_start)
        local now
        now=$(date +%s)
        local elapsed=$(( now - cooldown_start ))
        if (( elapsed >= COOLDOWN_SECONDS )); then
          write_state "AUTONOMOUS"
          gc_notify INFO "Ground Control" "Cooldown complete -- resuming autonomous development"
          echo "AUTONOMOUS"
        else
          local remaining=$(( COOLDOWN_SECONDS - elapsed ))
          gc_log INFO "human" "Cooldown: ${remaining}s remaining"
          echo "COOLDOWN"
        fi
      fi
      ;;
    *)
      gc_log WARN "human" "Unknown state: $current_state -- resetting to AUTONOMOUS"
      write_state "AUTONOMOUS"
      echo "AUTONOMOUS"
      ;;
  esac
}

# ══════════════════════════════════════════════════════════════
# RESUME COMMAND (HUMN-08, D-20)
# ══════════════════════════════════════════════════════════════

# Manual resume: removes lock file, sets state directly to AUTONOMOUS.
# Skips cooldown per D-20.
do_resume() {
  rm -f "$LOCK_FILE"
  COOLDOWN_START=0
  write_state "AUTONOMOUS"
  gc_log INFO "human" "Manual resume -- state set to AUTONOMOUS"
  gc_notify INFO "Ground Control" "Manual resume -- autonomous development enabled"
  echo "AUTONOMOUS"
}

# ══════════════════════════════════════════════════════════════
# ENTRY POINT
# ══════════════════════════════════════════════════════════════

# Main detection entry point. Ensures directories exist, runs state machine.
# Returns: current state via echo (AUTONOMOUS, HUMAN_ACTIVE, or COOLDOWN)
detect_human_activity() {
  gc_ensure_dirs
  run_state_machine
}

# Direct execution support
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  case "${1:-detect}" in
    detect) detect_human_activity ;;
    resume) do_resume ;;
    state)  read_state ;;
    *)      echo "Usage: human-detect.sh [detect|resume|state]"; exit 1 ;;
  esac
fi
