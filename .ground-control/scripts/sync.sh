#!/usr/bin/env bash
# sync.sh -- Git sync module for Ground Control
#
# Provides git fetch, merge, conflict delegation (via Claude Code),
# and push with retry logic. Designed to be sourced by supervisor.sh
# or run standalone.
#
# Functions:
#   do_fetch          - Fetch origin, report new commits
#   do_merge          - Merge origin/main into current branch
#   resolve_conflicts - Delegate merge conflicts to Claude Code headless session
#   do_push           - Push with retry (3 attempts, exponential backoff)
#   do_sync           - Main entry point: fetch + merge orchestration
#
# Exit code contract:
#   0: success (UP_TO_DATE, MERGED_CLEAN, MERGED_RESOLVED, PUSHED)
#   1: failure (MERGE_FAILED, RESOLUTION_FAILED, PUSH_FAILED)
#
# Status strings (last line of stdout):
#   UP_TO_DATE       - Local matches remote, nothing to do
#   MERGED_CLEAN     - Merge succeeded without conflicts
#   MERGED_RESOLVED  - Merge had conflicts, Claude resolved them
#   MERGE_FAILED     - Merge failed (no conflict markers)
#   RESOLUTION_FAILED - Claude could not resolve conflicts
#   PUSHED           - Push succeeded
#   PUSH_FAILED      - Push failed after retries
#
# Usage:
#   source sync.sh   # loads functions for supervisor to call
#   ./sync.sh        # runs do_sync directly

set -euo pipefail

# ── Source shared modules ──

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/notify.sh"

# ── Load config ──

gc_load_config supervisor 2>/dev/null || true

# ── Branch detection ──

MAIN_BRANCH=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's@^refs/remotes/origin/@@') || MAIN_BRANCH="master"
CURRENT_BRANCH=$(git branch --show-current 2>/dev/null) || CURRENT_BRANCH="master"

# ── Functions ──

# Fetch remote changes and report status.
# Outputs: UP_TO_DATE (if no new commits) or count of new commits.
# Returns: 0 always (fetch failures are non-fatal).
do_fetch() {
  gc_log INFO "sync" "Fetching origin..."

  if ! git fetch origin --prune 2>/dev/null; then
    gc_log WARN "sync" "git fetch failed -- continuing with local state"
    echo "FETCH_FAILED"
    return 1
  fi

  # Compare local vs remote main branch
  local LOCAL
  LOCAL=$(git rev-parse "$MAIN_BRANCH" 2>/dev/null || echo "none")
  local REMOTE
  REMOTE=$(git rev-parse "origin/$MAIN_BRANCH" 2>/dev/null || echo "none")

  if [ "$LOCAL" = "$REMOTE" ]; then
    gc_log INFO "sync" "Up to date"
    echo "UP_TO_DATE"
    return 0
  fi

  local count
  count=$(git rev-list "$LOCAL".."$REMOTE" --count 2>/dev/null || echo "0")
  gc_log INFO "sync" "$count new commit(s) on origin/$MAIN_BRANCH"
  echo "BEHIND"
  return 0
}

# Merge origin/main into current branch.
# Outputs: MERGED_CLEAN, MERGE_FAILED, or delegates to resolve_conflicts.
# Returns: 0 on success, 1 on failure.
do_merge() {
  gc_log INFO "sync" "Merging origin/$MAIN_BRANCH into $CURRENT_BRANCH"

  if git merge "origin/$MAIN_BRANCH" --no-edit 2>/dev/null; then
    gc_log INFO "sync" "Clean merge -- no conflicts"
    echo "MERGED_CLEAN"
    return 0
  fi

  # Check for actual conflict markers
  local CONFLICTED
  CONFLICTED=$(git diff --name-only --diff-filter=U 2>/dev/null)

  if [ -z "$CONFLICTED" ]; then
    gc_log WARN "sync" "Merge failed but no conflict markers -- aborting merge"
    git merge --abort 2>/dev/null || true
    echo "MERGE_FAILED"
    return 1
  fi

  # Delegate conflict resolution to Claude Code
  resolve_conflicts "$CONFLICTED"
}

# Resolve merge conflicts by delegating to a Claude Code headless session.
# Per D-08 (Research Pattern 4): uses claude -p --dangerously-skip-permissions.
# Args: CONFLICTED_FILES (newline-separated list of conflicted file paths)
# Outputs: MERGED_RESOLVED or RESOLUTION_FAILED.
# Returns: 0 on resolution, 1 on failure.
resolve_conflicts() {
  local CONFLICTED_FILES="$1"

  gc_log WARN "sync" "Conflicts in: $(echo "$CONFLICTED_FILES" | tr '\n' ' ')"
  gc_notify WARN "Ground Control Sync" "Merge conflicts detected -- delegating to Claude"

  # Build the resolution prompt
  local prompt="You are resolving git merge conflicts. For each conflicted file, \
read it, resolve preserving both sides' additions where possible, run git add \
on each resolved file, then commit with message 'merge: auto-resolve conflicts \
via ${GC_COMMITTER}'."

  # Invoke Claude Code in print mode with permissions skip for automated resolution
  if claude -p --dangerously-skip-permissions --output-format json "$prompt" 2>/dev/null; then
    # Verify all conflicts are resolved
    local REMAINING
    REMAINING=$(git diff --name-only --diff-filter=U 2>/dev/null)

    if [ -z "$REMAINING" ]; then
      gc_log INFO "sync" "All conflicts resolved by Claude"
      gc_notify WARN "Ground Control Sync" "Conflicts auto-resolved"
      echo "MERGED_RESOLVED"
      return 0
    else
      gc_log WARN "sync" "Claude session completed but conflicts remain: $(echo "$REMAINING" | tr '\n' ' ')"
    fi
  else
    gc_log WARN "sync" "Claude conflict resolution session failed"
  fi

  # Resolution failed -- abort merge
  git merge --abort 2>/dev/null || true
  gc_notify CRITICAL "Ground Control Sync" "Merge conflicts need manual review"
  echo "RESOLUTION_FAILED"
  return 1
}

# Push current branch to origin with retry logic.
# Per SUPV-06: retries up to 3 times with exponential backoff.
# Outputs: PUSHED or PUSH_FAILED.
# Returns: 0 on success, 1 after all retries exhausted.
do_push() {
  # Check for unpushed commits
  local UNPUSHED
  UNPUSHED=$(git log "origin/$CURRENT_BRANCH".."$CURRENT_BRANCH" --oneline 2>/dev/null) || UNPUSHED=""

  if [ -z "$UNPUSHED" ]; then
    gc_log INFO "sync" "No unpushed commits"
    return 0
  fi

  local COMMIT_COUNT
  COMMIT_COUNT=$(echo "$UNPUSHED" | wc -l | tr -d ' ')
  gc_log INFO "sync" "Pushing $COMMIT_COUNT commit(s)"

  local MAX_RETRIES=3
  local i
  for i in 1 2 3; do
    if git push origin "$CURRENT_BRANCH" 2>/dev/null; then
      gc_log INFO "sync" "Push succeeded"
      echo "PUSHED"
      return 0
    else
      gc_log WARN "sync" "Push failed (attempt $i/$MAX_RETRIES)"
      sleep $(( i * 2 ))
    fi
  done

  gc_notify WARN "Ground Control Sync" "Push failed after $MAX_RETRIES attempts -- continuing locally"
  echo "PUSH_FAILED"
  return 1
}

# Main sync entry point.
# Orchestrates: ensure dirs -> clean stale locks -> fetch -> merge.
# Does NOT call do_push (supervisor decides when to push).
# Returns: 0 on UP_TO_DATE or successful merge, 1 on failure.
do_sync() {
  gc_ensure_dirs
  clean_stale_index_lock

  # Fetch remote state
  local fetch_result
  fetch_result=$(do_fetch)

  if [ "$fetch_result" = "UP_TO_DATE" ]; then
    echo "UP_TO_DATE"
    return 0
  fi

  if [ "$fetch_result" = "FETCH_FAILED" ]; then
    gc_log WARN "sync" "Fetch failed -- skipping merge"
    echo "FETCH_FAILED"
    return 1
  fi

  # Merge remote into current branch
  local merge_result
  merge_result=$(do_merge)

  gc_log INFO "sync" "Sync result: $merge_result"
  echo "$merge_result"

  case "$merge_result" in
    MERGED_CLEAN|MERGED_RESOLVED)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

# ── Main execution block (when run directly, not sourced) ──

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
  do_sync
fi
