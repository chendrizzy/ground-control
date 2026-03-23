#!/usr/bin/env bash
# supervisor.sh -- Main supervisor loop for Ground Control
#
# This is the entry point that orchestrates all modules into a persistent
# development loop:
#   sync -> human detect -> health check -> session launch/skip -> push -> sleep
#
# Supports:
#   --once      Run a single cycle and exit
#   --dry-run   Preflight only, no execution
#   --verbose   Set log level to INFO
#   --debug     Set log level to DEBUG
#
# Usage:
#   bash .ground-control/scripts/supervisor.sh              # Run forever
#   bash .ground-control/scripts/supervisor.sh --once       # Single cycle
#   bash .ground-control/scripts/supervisor.sh --dry-run    # Preflight check

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
cd "$REPO_ROOT"

# ── Source all modules ──

source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/notify.sh"
source "$SCRIPT_DIR/sync.sh"
source "$SCRIPT_DIR/human-detect.sh"
source "$SCRIPT_DIR/health.sh"
source "$SCRIPT_DIR/mode-detect.sh"
source "$SCRIPT_DIR/team-lead.sh"
source "$SCRIPT_DIR/lock.sh"
source "$SCRIPT_DIR/audit-track.sh"

# ══════════════════════════════════════════════════════════════
# PARSE CLI FLAGS
# ══════════════════════════════════════════════════════════════

RUN_ONCE=false
DRY_RUN=false
GC_LOG_LEVEL="${GC_LOG_LEVEL:-WARN}"

for arg in "$@"; do
  case "$arg" in
    --once)    RUN_ONCE=true ;;
    --dry-run) DRY_RUN=true ;;
    --verbose) GC_LOG_LEVEL="INFO" ;;
    --debug)   GC_LOG_LEVEL="DEBUG" ;;
  esac
done
export GC_LOG_LEVEL

SESSION_NAME="gc-session"
CYCLE_COUNT=0

# ══════════════════════════════════════════════════════════════
# PREFLIGHT (generalized from src/loop.sh check_deps)
# ══════════════════════════════════════════════════════════════

preflight() {
  gc_ensure_dirs

  # Ensure device manifest exists (per BOOT-01)
  write_manifest

  local missing=()
  command -v git >/dev/null || missing+=(git)
  command -v claude >/dev/null || missing+=(claude)
  command -v tmux >/dev/null || missing+=(tmux)
  command -v node >/dev/null || missing+=(node)

  if [ ${#missing[@]} -gt 0 ]; then
    gc_log ERROR "supervisor" "Missing: ${missing[*]}"
    exit 1
  fi

  # Verify git repo
  git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
    gc_log ERROR "supervisor" "Not inside a git repository"
    exit 1
  }

  gc_log INFO "supervisor" "Preflight OK: platform=$PLATFORM"
}

# ══════════════════════════════════════════════════════════════
# SESSION MANAGEMENT (SUPV-01)
# ══════════════════════════════════════════════════════════════

# Launches a Claude Code session in a tmux pane.
# Args: PROMPT (the development instruction to send)
launch_session() {
  local prompt="$1"

  # Kill any existing session first
  tmux kill-session -t "$SESSION_NAME" 2>/dev/null || true

  # Create new detached tmux session with generous dimensions
  tmux new-session -d -s "$SESSION_NAME" -x 200 -y 50

  # Send the claude command into the session
  tmux send-keys -t "$SESSION_NAME" "claude -p --dangerously-skip-permissions --output-format json '${prompt//\'/\'\\\'\'}'" C-m

  gc_log INFO "supervisor" "Session launched: $SESSION_NAME"
}

# Waits for the tmux session to complete (pane process exits).
wait_for_session() {
  while tmux has-session -t "$SESSION_NAME" 2>/dev/null; do
    local pane_pid
    pane_pid=$(tmux list-panes -t "$SESSION_NAME" -F '#{pane_pid}' 2>/dev/null || echo "")

    if [ -z "$pane_pid" ]; then
      break
    fi

    # Check if the process under the pane is still running
    # On Windows (MSYS), we check the pane; on macOS/Linux, check process
    case "$PLATFORM" in
      windows)
        # tmux has-session above handles the check; poll with sleep
        ;;
      *)
        if ! kill -0 "$pane_pid" 2>/dev/null; then
          break
        fi
        ;;
    esac

    sleep 5
  done

  gc_log INFO "supervisor" "Session completed"
}

# Kills the tmux session if running.
kill_session() {
  tmux kill-session -t "$SESSION_NAME" 2>/dev/null || true
  gc_log INFO "supervisor" "Session killed: $SESSION_NAME"
}

# ══════════════════════════════════════════════════════════════
# CYCLE SUMMARY (D-26)
# ══════════════════════════════════════════════════════════════

# Writes a JSON summary of the cycle to the logs directory.
# Args: CYCLE_NUM CYCLE_START SYNC_RESULT HUMAN_STATE HEALTH_STATUS SESSION_RAN
write_cycle_summary() {
  local cycle_num="$1"
  local cycle_start="$2"
  local sync_result="$3"
  local human_state="$4"
  local health_status="$5"
  local session_ran="$6"

  local cycle_end
  cycle_end=$(date +%s)
  local duration=$(( cycle_end - cycle_start ))
  local summary_file="$LOGS_DIR/cycle-${cycle_num}.json"

  # Read lock status for cycle summary (informational)
  local lock_status
  lock_status=$(check_lock_status 2>/dev/null || echo "UNKNOWN")

  # Use printf for JSON construction (no jq dependency)
  printf '{"cycle":%d,"start":%d,"end":%d,"duration_seconds":%d,"platform":"%s","sync_result":"%s","human_state":"%s","health_status":"%s","session_ran":%s,"lock_status":"%s"}\n' \
    "$cycle_num" "$cycle_start" "$cycle_end" "$duration" \
    "$PLATFORM" "$sync_result" "$human_state" "$health_status" "$session_ran" "$lock_status" \
    > "$summary_file"

  gc_log INFO "supervisor" "Cycle summary written to $summary_file"
}

# ══════════════════════════════════════════════════════════════
# MAIN CYCLE
# ══════════════════════════════════════════════════════════════

run_cycle() {
  CYCLE_COUNT=$((CYCLE_COUNT + 1))
  local cycle_start
  cycle_start=$(date +%s)
  gc_log INFO "supervisor" "=== CYCLE $CYCLE_COUNT ==="

  # Step 0: Load config (per D-06: once per cycle start)
  gc_load_config supervisor 2>/dev/null || true

  # Step 1: Pre-cycle housekeeping
  clean_stale_index_lock
  rotate_logs

  # Step 2: Git sync (per D-15: before session launch)
  local sync_result="SKIPPED"
  sync_result=$(do_sync 2>&1 | tail -1) || true
  gc_log INFO "supervisor" "Sync: $sync_result"

  if [ "$sync_result" = "RESOLUTION_FAILED" ]; then
    gc_log WARN "supervisor" "Sync failed -- skipping this cycle"
    write_cycle_summary "$CYCLE_COUNT" "$cycle_start" "$sync_result" "N/A" "N/A" false
    return 0
  fi

  # Step 2.5: Detect operational mode
  local current_mode
  current_mode=$(detect_mode_transition)
  gc_log INFO "supervisor" "Mode: $current_mode"

  # Step 3: Human detection (per D-15: main gate before session launch)
  local human_state
  human_state=$(detect_human_activity)
  gc_log INFO "supervisor" "Human state: $human_state"

  # Step 4: Act on human state
  local session_ran=false
  case "$human_state" in
    AUTONOMOUS)
      # Check rate limit backoff
      local backoff
      backoff=$(get_backoff_seconds)
      if (( backoff > 0 )); then
        gc_log WARN "supervisor" "Rate limit backoff active: ${backoff}s remaining"
        write_cycle_summary "$CYCLE_COUNT" "$cycle_start" "$sync_result" "$human_state" "BACKOFF" false
        return 0
      fi

      # Expire stale locks before any work (self-healing per D-05, D-06)
      expire_stale_locks

      # Launch team lead session (per D-01, D-02)
      gc_log INFO "supervisor" "Launching team lead in $current_mode mode"
      launch_team_lead "$current_mode"
      local tl_exit=$?
      session_ran=true

      # Check team lead results
      check_team_lead_results
      if [ $tl_exit -ne 0 ]; then
        gc_log WARN "supervisor" "Team lead exited with code $tl_exit"
      fi

      # Release lock if we held it (safe no-op if we don't own it)
      release_lock

      # Handle session exit (per D-16: recheck before push)
      local session_exit=$tl_exit
      local exit_result
      exit_result=$(handle_session_exit "$session_exit" "")
      gc_log INFO "supervisor" "Session exit handling: $exit_result"

      # Recheck human state before push (per D-16)
      local post_human
      post_human=$(detect_human_activity)
      if [ "$post_human" = "AUTONOMOUS" ]; then
        do_push 2>&1 | tail -1 || true
      else
        gc_log WARN "supervisor" "Human activity detected post-session -- skipping push"
      fi
      ;;
    HUMAN_ACTIVE)
      gc_log INFO "supervisor" "Human active -- pausing development"
      ;;
    COOLDOWN)
      gc_log INFO "supervisor" "In cooldown -- pausing development"
      ;;
  esac

  # Step 5: Health check (when session ran)
  local health_status="N/A"
  if [ "$session_ran" = true ]; then
    health_status=$(check_health "$SESSION_NAME" 2>/dev/null) || health_status="ISSUE"
    gc_log INFO "supervisor" "Health: $health_status"
  fi

  # Step 6: Cycle summary
  write_cycle_summary "$CYCLE_COUNT" "$cycle_start" "$sync_result" "$human_state" "$health_status" "$session_ran"
  gc_log INFO "supervisor" "Cycle $CYCLE_COUNT complete"
}

# ══════════════════════════════════════════════════════════════
# MAIN LOOP
# ══════════════════════════════════════════════════════════════

main_loop() {
  while true; do
    run_cycle

    # Determine sleep interval
    local sleep_seconds="${POLL_INTERVAL_SECONDS:-120}"

    # Check for rate limit backoff
    local backoff
    backoff=$(get_backoff_seconds)
    if (( backoff > 0 )); then
      sleep_seconds=$backoff
    fi

    # Check human state for short-poll (per D-21)
    local state
    state=$(read_state)
    if [ "$state" = "HUMAN_ACTIVE" ]; then
      sleep_seconds="${SHORT_POLL_INTERVAL_SECONDS:-30}"
    fi

    gc_log INFO "supervisor" "Sleeping ${sleep_seconds}s..."

    # Sleep with wake detection
    local wake_result
    wake_result=$(sleep_with_wake_detection "$sleep_seconds") || true
    if [ "$wake_result" = "WAKE_DETECTED" ]; then
      gc_log WARN "supervisor" "Wake detected -- running recovery cycle"
      # Run sync and human detection again (state recovery per D-13)
      do_sync 2>&1 | tail -1 || true
      detect_human_activity >/dev/null
    fi

    # Break if --once was passed (shouldn't reach here, but safety)
    if [ "$RUN_ONCE" = true ]; then
      break
    fi
  done
}

# ══════════════════════════════════════════════════════════════
# ENTRY POINT
# ══════════════════════════════════════════════════════════════

gc_log INFO "supervisor" "========================================"
gc_log INFO "supervisor" "  GROUND CONTROL SUPERVISOR"
gc_log INFO "supervisor" "  Platform: $PLATFORM"
gc_log INFO "supervisor" "  Mode: $([ "$RUN_ONCE" = true ] && echo 'single cycle' || echo 'continuous')"
gc_log INFO "supervisor" "========================================"

preflight

if [ "$DRY_RUN" = true ]; then
  gc_log INFO "supervisor" "DRY RUN -- would execute: sync -> detect -> health -> launch -> push"
  echo "DRY RUN -- would execute: sync -> detect -> health -> launch -> push"
  exit 0
fi

if [ "$RUN_ONCE" = true ]; then
  run_cycle
  exit 0
fi

main_loop
