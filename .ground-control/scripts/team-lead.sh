#!/usr/bin/env bash
# team-lead.sh -- Launches the team lead Claude Code session
#
# Called by supervisor.sh do_develop() to replace the generic dev prompt.
# Sources config.sh for gc_log, PLATFORM, LOGS_DIR, GC_DIR.
#
# This script provides functions only -- no entry-point code at bottom.
# It is designed to be sourced by supervisor.sh.
#
# Functions:
#   build_team_lead_prompt MODE  -- constructs the prompt string
#   launch_team_lead MODE        -- launches claude -p and captures output
#   check_team_lead_results      -- verifies HANDOFF.md and activity log exist

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"
type acquire_lock &>/dev/null || source "$SCRIPT_DIR/lock.sh"

# ══════════════════════════════════════════════════════════════
# BUILD PROMPT
# ══════════════════════════════════════════════════════════════

# Constructs the team lead prompt string.
# The prompt instructs claude -p to read protocol.md and follow it.
#
# Args: MODE ("SOLO", "PENDING", "COLLABORATIVE")
# Output: echoes the prompt string to stdout
build_team_lead_prompt() {
  local mode="${1:-SOLO}"

  # Compute lock protocol status for the prompt
  local lock_protocol_status="disabled (Solo mode)"
  if [ "$mode" = "COLLABORATIVE" ]; then
    if [ -f ".planning/shared-lock.json" ]; then
      local lock_owner
      lock_owner=$(node -e "
        const fs = require('fs');
        try { const l = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8')); console.log(l.owner || 'unknown'); } catch(e) { console.log('unknown'); }
      " ".planning/shared-lock.json" 2>/dev/null)
      lock_protocol_status="active (lock held by $lock_owner)"
    else
      lock_protocol_status="active (no lock held)"
    fi
  fi

  cat <<PROMPT
You are the ${PLATFORM} team lead for this project.
Operational mode: ${mode}

Read these files in this exact order:
1. .ground-control/protocol.md (your behavior contract -- follow it exactly)
2. .planning/STATE.md (your current position)
3. .planning/ROADMAP.md (the phase plan)
4. ./CLAUDE.md (project conventions)

Lock protocol: ${lock_protocol_status}

Then follow the protocol instructions to execute one phase.
PROMPT
}

# ══════════════════════════════════════════════════════════════
# LAUNCH TEAM LEAD
# ══════════════════════════════════════════════════════════════

# Launches the team lead as a claude -p session with output captured to file.
# Checks for BLOCKER.md after completion and notifies if found.
#
# Args: MODE ("SOLO", "PENDING", "COLLABORATIVE")
# Returns: exit code from claude -p (0=success, non-zero=failure/blocker)
launch_team_lead() {
  local mode="${1:-SOLO}"

  # Build prompt
  local prompt
  prompt=$(build_team_lead_prompt "$mode")

  # Output file for session capture (not stdout -- per Pitfall 1)
  local output_file="$LOGS_DIR/team-lead-$(date -u +%Y%m%dT%H%M%SZ).json"
  gc_log INFO "team-lead" "Output file: $output_file"

  # Load team_lead config for timeout/max-turns overrides
  eval "$(npx tsx "$GC_DIR/gc-config/index.ts" get team_lead 2>/dev/null)" || true

  # Timeout defaults (per protocol.md timeout table)
  local tl_timeout="${DEVELOPER_TIMEOUT_SECONDS:-900}"
  local tl_max_turns="${DEVELOPER_MAX_TURNS:-200}"

  gc_log INFO "team-lead" "Launching team lead: mode=$mode timeout=${tl_timeout}s max_turns=$tl_max_turns"

  # Launch claude -p with timeout, output to file
  local exit_code=0
  timeout "$tl_timeout" claude -p "$prompt" \
    --dangerously-skip-permissions \
    --output-format json \
    --max-turns "$tl_max_turns" \
    > "$output_file" 2>&1 || exit_code=$?

  gc_log INFO "team-lead" "Team lead exited with code $exit_code"

  # Check for blocker (per LEAD-04, protocol.md Blocker Handling)
  if [ -f "$GC_DIR/BLOCKER.md" ]; then
    gc_log ERROR "team-lead" "Team lead reported blocker -- see BLOCKER.md"
    gc_notify CRITICAL "Ground Control" "Team lead blocked -- see BLOCKER.md"
  fi

  # Check for rate limit indicators in output
  if [ -f "$output_file" ] && grep -qi "rate.limit\|overloaded\|too many" "$output_file" 2>/dev/null; then
    gc_log WARN "team-lead" "Possible rate limit detected in team lead output"
  fi

  return "$exit_code"
}

# ══════════════════════════════════════════════════════════════
# CHECK RESULTS
# ══════════════════════════════════════════════════════════════

# Verifies that the team lead produced expected output files.
# Checks for HANDOFF.md (LEAD-12) and activity log (LEAD-11).
#
# Returns: 0 if HANDOFF.md exists, 1 otherwise
check_team_lead_results() {
  local results_ok=true

  # Check HANDOFF.md (LEAD-12: phase continuity between sessions)
  if [ -f "$GC_DIR/HANDOFF.md" ]; then
    gc_log INFO "team-lead" "HANDOFF.md found -- session continuity preserved"
  else
    gc_log WARN "team-lead" "HANDOFF.md NOT found -- session may not have completed cleanly"
    results_ok=false
  fi

  # Check for activity log (LEAD-11: session generates activity log)
  local latest_log
  latest_log=$(ls -t "$LOGS_DIR"/session-*.md 2>/dev/null | head -1)
  if [ -n "$latest_log" ]; then
    gc_log INFO "team-lead" "Activity log found: $latest_log"
  else
    gc_log WARN "team-lead" "No activity log found in $LOGS_DIR"
  fi

  # Check for BLOCKER.md (informational -- not a failure condition for results check)
  if [ -f "$GC_DIR/BLOCKER.md" ]; then
    gc_log WARN "team-lead" "BLOCKER.md present -- review before next session"
  fi

  if [ "$results_ok" = true ]; then
    return 0
  else
    return 1
  fi
}
