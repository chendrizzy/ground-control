#!/usr/bin/env bash
# health.sh -- Health monitoring for Ground Control supervisor
#
# Monitors:
#   - Session liveness (tmux session exists)
#   - Commit timeout with 3-level escalation (SUPV-03, SUPV-04)
#   - Disk space (SUPV-05, D-14)
#   - Rate limit detection with exponential backoff (SUPV-09, D-11)
#   - Sleep/wake detection via wall-clock discontinuity (SUPV-11, D-13)
#
# Functions:
#   check_session_alive SESSION_NAME  - Check if tmux session exists
#   check_commit_timeout              - Check for gc-daemon commits within timeout
#   handle_timeout                    - Escalation ladder for consecutive timeouts
#   reset_timeout_counter             - Reset timeout counter on healthy commit
#   check_disk_space                  - Check available disk space
#   handle_session_exit EXIT_CODE OUTPUT - Rate limit detection + backoff
#   get_backoff_seconds               - Current backoff value
#   sleep_with_wake_detection SECS    - Sleep with wall-clock discontinuity check
#   check_health SESSION_NAME         - Aggregate health check
#
# Usage:
#   source health.sh     # for library use
#   ./health.sh check    # run aggregate health check
#   ./health.sh disk     # check disk space only

set -euo pipefail

# ── Source dependencies ──

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/notify.sh"

# ── Load config ──

gc_load_config supervisor 2>/dev/null || true

# Set defaults if config not loaded (per D-08)
HEALTH_TIMEOUT_MINUTES="${HEALTH_TIMEOUT_MINUTES:-30}"
MAX_CONSECUTIVE_FAILURES="${MAX_CONSECUTIVE_FAILURES:-3}"
RATE_LIMIT_BACKOFF_BASE_SECONDS="${RATE_LIMIT_BACKOFF_BASE_SECONDS:-120}"
RATE_LIMIT_BACKOFF_MAX_SECONDS="${RATE_LIMIT_BACKOFF_MAX_SECONDS:-1800}"

# Compute derived constants
HEALTH_TIMEOUT_SECONDS=$(( HEALTH_TIMEOUT_MINUTES * 60 ))

# ── Module-level state (persists across calls within a session, reset on source) ──

CONSECUTIVE_FAILURES=0
BACKOFF_SECONDS=0
CONSECUTIVE_TIMEOUTS=0

# ══════════════════════════════════════════════════════════════
# SESSION HEALTH (SUPV-03, SUPV-04)
# ══════════════════════════════════════════════════════════════

# Checks if a tmux session with the given name exists.
# Args: SESSION_NAME (default "gc-session")
# Returns: 0 if alive, 1 if not
check_session_alive() {
  local session_name="${1:-gc-session}"
  tmux has-session -t "$session_name" 2>/dev/null && return 0 || return 1
}

# Checks whether gc-daemon has committed within the health timeout window.
# Outputs: "OK" or "TIMEOUT"
# Returns: 0 if OK, 1 if timed out
check_commit_timeout() {
  local last_commit_time
  last_commit_time=$(git log --author="$GC_COMMITTER" --format='%at' -1 2>/dev/null || echo "0")
  local now
  now=$(date +%s)
  local elapsed=$(( now - last_commit_time ))

  if (( elapsed > HEALTH_TIMEOUT_SECONDS )); then
    gc_log WARN "health" "No gc-daemon commits for ${elapsed}s (timeout: ${HEALTH_TIMEOUT_SECONDS}s)"
    echo "TIMEOUT"
    return 1
  fi

  echo "OK"
  return 0
}

# Escalation ladder for consecutive commit timeouts (per D-10).
# Outputs: KILL_RESTART (1st), KILL_DOUBLE_POLL (2nd), KILL_PAUSE (3rd+)
handle_timeout() {
  CONSECUTIVE_TIMEOUTS=$((CONSECUTIVE_TIMEOUTS + 1))

  case "$CONSECUTIVE_TIMEOUTS" in
    1)
      gc_log WARN "health" "1st timeout -- killing and restarting session"
      echo "KILL_RESTART"
      ;;
    2)
      gc_log WARN "health" "2nd consecutive timeout -- killing, doubling poll interval"
      echo "KILL_DOUBLE_POLL"
      ;;
    *)
      gc_log ERROR "health" "3rd+ timeout -- killing, pausing until manual resume"
      gc_notify CRITICAL "Ground Control" "Session timed out ${CONSECUTIVE_TIMEOUTS}x -- pausing. Run gc resume."
      echo "KILL_PAUSE"
      ;;
  esac
}

# Resets the timeout counter (called when a healthy commit is detected).
reset_timeout_counter() {
  CONSECUTIVE_TIMEOUTS=0
}

# ══════════════════════════════════════════════════════════════
# DISK SPACE (SUPV-05, D-14)
# ══════════════════════════════════════════════════════════════

# Checks available disk space on the current partition.
# Outputs: "OK" (>=2GB), "WARNING" (1-2GB), "CRITICAL" (<1GB), "UNKNOWN" (can't determine)
# Returns: 0 for OK/WARNING/UNKNOWN, 1 for CRITICAL
check_disk_space() {
  local bytes
  bytes=$(disk_available_bytes 2>/dev/null) || bytes=""

  if [ -z "$bytes" ] || [ "$bytes" = "0" ]; then
    gc_log WARN "health" "Could not determine disk space"
    echo "UNKNOWN"
    return 0
  fi

  local gb=$(( bytes / 1073741824 ))

  if (( bytes < 1073741824 )); then
    gc_log ERROR "health" "Low disk space: ${gb}GB (<1GB) -- pausing development"
    gc_notify CRITICAL "Ground Control" "Disk space critically low (${gb}GB) -- development paused"
    echo "CRITICAL"
    return 1
  fi

  if (( bytes < 2147483648 )); then
    gc_log WARN "health" "Disk space warning: ${gb}GB (<2GB)"
    gc_notify WARN "Ground Control" "Disk space low: ${gb}GB"
    echo "WARNING"
    return 0
  fi

  echo "OK"
  return 0
}

# ══════════════════════════════════════════════════════════════
# RATE LIMIT DETECTION (SUPV-09, D-11)
# ══════════════════════════════════════════════════════════════

# Handles session exit by detecting possible rate limiting.
# Uses two heuristics:
#   1. Output contains rate-limit keywords
#   2. Zero commits + non-zero exit code
# On rate limit detection: increments failure counter, calculates exponential backoff.
# After MAX_CONSECUTIVE_FAILURES: pauses with notification.
#
# Args: EXIT_CODE SESSION_OUTPUT (optional)
# Outputs: "OK", "BACKOFF:N", or "PAUSE"
# Returns: 0 for OK/BACKOFF, 1 for PAUSE
handle_session_exit() {
  local exit_code="$1"
  local session_output="${2:-}"
  local is_rate_limited=false

  # Check output for rate limit signals
  if echo "${session_output}" | grep -qi "rate.limit\|capacity\|throttl" 2>/dev/null; then
    is_rate_limited=true
  fi

  # Check for zero-commit session with non-zero exit
  local commits_this_session
  commits_this_session=$(git log --author="$GC_COMMITTER" --since="30 minutes ago" --format='%h' 2>/dev/null | wc -l | tr -d ' ')

  if [ "$exit_code" != "0" ] && (( commits_this_session == 0 )); then
    is_rate_limited=true
  fi

  if [ "$is_rate_limited" = true ]; then
    CONSECUTIVE_FAILURES=$((CONSECUTIVE_FAILURES + 1))

    if (( CONSECUTIVE_FAILURES >= MAX_CONSECUTIVE_FAILURES )); then
      gc_log ERROR "health" "Rate limit: ${CONSECUTIVE_FAILURES} consecutive failures -- pausing"
      gc_notify CRITICAL "Ground Control" "Rate limit exhaustion detected -- pausing. Run gc resume."
      BACKOFF_SECONDS=0
      echo "PAUSE"
      return 1
    fi

    BACKOFF_SECONDS=$(( RATE_LIMIT_BACKOFF_BASE_SECONDS * (2 ** (CONSECUTIVE_FAILURES - 1)) ))
    if (( BACKOFF_SECONDS > RATE_LIMIT_BACKOFF_MAX_SECONDS )); then
      BACKOFF_SECONDS=$RATE_LIMIT_BACKOFF_MAX_SECONDS
    fi

    gc_log WARN "health" "Possible rate limit (failure ${CONSECUTIVE_FAILURES}/${MAX_CONSECUTIVE_FAILURES}) -- backing off ${BACKOFF_SECONDS}s"
    gc_notify WARN "Ground Control" "Rate limit backoff: ${BACKOFF_SECONDS}s"
    echo "BACKOFF:$BACKOFF_SECONDS"
    return 0
  else
    CONSECUTIVE_FAILURES=0
    BACKOFF_SECONDS=0
    echo "OK"
    return 0
  fi
}

# Returns the current backoff duration in seconds.
get_backoff_seconds() {
  echo "$BACKOFF_SECONDS"
}

# ══════════════════════════════════════════════════════════════
# SLEEP/WAKE DETECTION (SUPV-11, D-13)
# ══════════════════════════════════════════════════════════════

# Sleeps for the expected duration and detects wall-clock discontinuity
# (e.g., laptop lid close/open, system suspend/resume).
# If elapsed time is more than 2x the expected sleep, a wake event is detected.
#
# Args: EXPECTED_SECONDS
# Outputs: "OK" or "WAKE_DETECTED"
# Returns: 0 for OK, 1 for WAKE_DETECTED
sleep_with_wake_detection() {
  local expected_seconds="$1"
  local before
  before=$(date +%s)

  sleep "$expected_seconds"

  local after
  after=$(date +%s)
  local elapsed=$(( after - before ))
  local threshold=$(( expected_seconds * 2 ))

  if (( elapsed > threshold )); then
    gc_log WARN "health" "Wall-clock discontinuity: slept ${elapsed}s (expected ${expected_seconds}s) -- running state recovery"
    echo "WAKE_DETECTED"
    return 1
  fi

  echo "OK"
  return 0
}

# ══════════════════════════════════════════════════════════════
# AGGREGATE HEALTH CHECK
# ══════════════════════════════════════════════════════════════

# Runs all health checks in sequence and returns the first critical issue.
# Args: SESSION_NAME (default "gc-session")
# Outputs: "HEALTHY", "PAUSE:disk_full", "SESSION_DEAD", or escalation action
# Returns: 0 if healthy, 1 if issue found
check_health() {
  local session_name="${1:-gc-session}"

  # Disk check
  local disk_status
  disk_status=$(check_disk_space)
  if [ "$disk_status" = "CRITICAL" ]; then
    echo "PAUSE:disk_full"
    return 1
  fi

  # Session alive check (only if session should be running)
  if ! check_session_alive "$session_name"; then
    gc_log WARN "health" "Session $session_name not found"
    echo "SESSION_DEAD"
    return 1
  fi

  # Commit timeout check
  local timeout_status
  timeout_status=$(check_commit_timeout) || true
  if [ "$timeout_status" = "TIMEOUT" ]; then
    local escalation
    escalation=$(handle_timeout)
    echo "$escalation"
    return 1
  else
    reset_timeout_counter
  fi

  echo "HEALTHY"
  return 0
}

# ── Main execution block (when run directly, not sourced) ──

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  case "${1:-check}" in
    check) check_health "${2:-gc-session}" ;;
    disk)  check_disk_space ;;
    *)     echo "Usage: health.sh [check|disk] [session-name]"; exit 1 ;;
  esac
fi
