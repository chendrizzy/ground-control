#!/usr/bin/env bash
# sync.sh — Pull remote changes, resolve conflicts via Claude Code Max
# Uses `claude -p` (--print mode) which is covered by Claude Code Max subscription
# No API keys needed.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
MAIN_BRANCH="master"
LOG_FILE="$SCRIPT_DIR/sync.log"

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"; }

cd "$REPO_ROOT"

# Detect platform and dev branch
if [[ "$OSTYPE" == "msys" || "$OSTYPE" == "win32" || "$OSTYPE" == "cygwin" ]]; then
  PLATFORM="windows"
  DEV_BRANCH="dev/windows"
else
  PLATFORM="macos"
  DEV_BRANCH="dev/macos"
fi

CURRENT_BRANCH=$(git branch --show-current)

# ── Step 1: Fetch remote state ──
log "SYNC: Fetching origin..."
git fetch origin --prune 2>/dev/null

# ── Step 2: Check for new commits on master ──
LOCAL_MASTER=$(git rev-parse "$MAIN_BRANCH" 2>/dev/null || echo "none")
REMOTE_MASTER=$(git rev-parse "origin/$MAIN_BRANCH" 2>/dev/null || echo "none")

if [ "$LOCAL_MASTER" = "$REMOTE_MASTER" ]; then
  log "SYNC: Already up to date with origin/$MAIN_BRANCH"
  echo "UP_TO_DATE"
  exit 0
fi

NEW_COMMITS=$(git rev-list "$LOCAL_MASTER".."$REMOTE_MASTER" --count 2>/dev/null || echo "0")
log "SYNC: $NEW_COMMITS new commit(s) on origin/$MAIN_BRANCH"

# ── Step 3: Merge remote master into current branch ──
log "SYNC: Merging origin/$MAIN_BRANCH into $CURRENT_BRANCH..."

if git merge "origin/$MAIN_BRANCH" --no-edit 2>/dev/null; then
  log "SYNC: Clean merge — no conflicts"
  echo "MERGED_CLEAN"
  exit 0
fi

# ── Step 4: Conflict detected — resolve via Claude Code Max ──
CONFLICTED_FILES=$(git diff --name-only --diff-filter=U 2>/dev/null)

if [ -z "$CONFLICTED_FILES" ]; then
  log "SYNC: Merge failed but no conflict markers — aborting merge"
  git merge --abort 2>/dev/null || true
  echo "MERGE_FAILED"
  exit 1
fi

log "SYNC: Conflicts detected in: $CONFLICTED_FILES"
log "SYNC: Invoking Claude Code Max for resolution..."

# Build conflict context for Claude
CONFLICT_CONTEXT=""
for file in $CONFLICTED_FILES; do
  CONFLICT_CONTEXT+="
=== FILE: $file ===
$(cat "$file")
=== END: $file ===
"
done

# Use claude -p (print mode) — covered by Max subscription, no API key needed
RESOLUTION=$(claude -p "You are resolving git merge conflicts in a Rust/Svelte/TypeScript project (Shorty).
Platform-specific code lives in separate modules (platform/windows/, platform/macos/).
Shared code (models.rs, db.rs, commands.rs) should preserve BOTH sides' additions.

For each conflicted file below, output the FULLY RESOLVED content.
Format: === RESOLVED: filepath === then the content, then === END ===

$CONFLICT_CONTEXT" 2>/dev/null) || {
  log "SYNC: Claude resolution failed — aborting merge for manual review"
  git merge --abort 2>/dev/null || true
  echo "RESOLUTION_FAILED"
  exit 1
}

# Apply resolutions
RESOLVED_COUNT=0
for file in $CONFLICTED_FILES; do
  # Extract resolved content between markers
  RESOLVED=$(echo "$RESOLUTION" | sed -n "/=== RESOLVED: $file ===/,/=== END ===/p" | sed '1d;$d')

  if [ -n "$RESOLVED" ]; then
    echo "$RESOLVED" > "$file"
    git add "$file"
    RESOLVED_COUNT=$((RESOLVED_COUNT + 1))
    log "SYNC: Resolved $file"
  else
    log "SYNC: WARNING — no resolution found for $file"
  fi
done

if [ "$RESOLVED_COUNT" -gt 0 ]; then
  git commit --no-edit -m "merge: auto-resolve $RESOLVED_COUNT conflict(s) via Claude

Conflicts in: $CONFLICTED_FILES
Resolved by: Claude Code Max (sync daemon)"
  log "SYNC: Auto-resolved $RESOLVED_COUNT file(s)"
  echo "MERGED_RESOLVED"
else
  git merge --abort 2>/dev/null || true
  log "SYNC: Could not resolve any conflicts — aborted"
  echo "RESOLUTION_FAILED"
fi
