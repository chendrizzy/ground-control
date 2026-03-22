#!/usr/bin/env bash
# loop.sh — Autonomous development supervisor for Shorty
#
# This is the main entry point. Run it in a terminal (or tmux/screen session)
# and it will continuously:
#   1. Sync with remote master
#   2. Fix any GitHub issues assigned to this platform
#   3. Run GSD autonomous development (discuss → plan → execute per phase)
#   4. Push changes and create PRs
#   5. Audit the other platform's recent work
#   6. Repeat
#
# Cost: $0 beyond Claude Code Max subscription
# Dependencies: git, gh (GitHub CLI), claude (Claude Code)
#
# Usage:
#   ./loop.sh              # Run forever
#   ./loop.sh --once       # Run one cycle and exit
#   ./loop.sh --dry-run    # Show what would happen without executing

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
LOG_FILE="$SCRIPT_DIR/loop.log"
POLL_INTERVAL=120  # seconds between cycles
CYCLE_COUNT=0

# ── Parse flags ──
RUN_ONCE=false
DRY_RUN=false
for arg in "$@"; do
  case "$arg" in
    --once) RUN_ONCE=true ;;
    --dry-run) DRY_RUN=true ;;
  esac
done

# ── Platform detection ──
if [[ "$OSTYPE" == "msys" || "$OSTYPE" == "win32" || "$OSTYPE" == "cygwin" ]]; then
  PLATFORM="windows"
  DEV_BRANCH="dev/windows"
  PLATFORM_LABEL="platform:windows"
else
  PLATFORM="macos"
  DEV_BRANCH="dev/macos"
  PLATFORM_LABEL="platform:macos"
fi

log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] [$PLATFORM] $*" | tee -a "$LOG_FILE"; }

notify() {
  local title="$1" msg="$2"
  if [[ "$PLATFORM" == "windows" ]]; then
    powershell -Command "
      Add-Type -AssemblyName System.Windows.Forms
      \$n = New-Object System.Windows.Forms.NotifyIcon
      \$n.Icon = [System.Drawing.SystemIcons]::Information
      \$n.Visible = \$true
      \$n.ShowBalloonTip(5000, '$title', '$msg', 'Info')
      Start-Sleep -Seconds 6
      \$n.Dispose()
    " 2>/dev/null || true
  else
    osascript -e "display notification \"$msg\" with title \"$title\"" 2>/dev/null || true
  fi
}

cd "$REPO_ROOT"

# ── Preflight checks ──
check_deps() {
  local missing=()
  command -v git >/dev/null || missing+=(git)
  command -v gh >/dev/null || missing+=(gh)
  command -v claude >/dev/null || missing+=(claude)

  if [ ${#missing[@]} -gt 0 ]; then
    log "ERROR: Missing dependencies: ${missing[*]}"
    log "Install them and retry."
    exit 1
  fi

  # Verify gh is authenticated
  if ! gh auth status >/dev/null 2>&1; then
    log "ERROR: GitHub CLI not authenticated. Run: gh auth login"
    exit 1
  fi

  # Verify we're on the right branch
  CURRENT=$(git branch --show-current)
  if [ "$CURRENT" != "$DEV_BRANCH" ]; then
    log "Switching to $DEV_BRANCH..."
    git checkout "$DEV_BRANCH" 2>/dev/null || git checkout -b "$DEV_BRANCH"
  fi

  log "Preflight OK: platform=$PLATFORM, branch=$DEV_BRANCH"
}

# ── Phase 1: Sync ──
do_sync() {
  log "── SYNC ──"
  SYNC_RESULT=$(bash "$SCRIPT_DIR/sync.sh" 2>&1 | tail -1)
  log "Sync result: $SYNC_RESULT"

  case "$SYNC_RESULT" in
    MERGED_RESOLVED)
      notify "Shorty Sync" "Conflicts auto-resolved by Claude"
      ;;
    RESOLUTION_FAILED)
      notify "Shorty Sync" "Merge conflicts need manual review!"
      log "WARNING: Manual conflict resolution needed — pausing development"
      return 1
      ;;
  esac
  return 0
}

# ── Phase 2: Fix platform issues ──
do_fix_issues() {
  log "── FIX ISSUES ──"

  # Get open issues for this platform
  ISSUES=$(gh issue list \
    --label "$PLATFORM_LABEL" \
    --state open \
    --json number,title,body \
    --limit 3 \
    2>/dev/null || echo "[]")

  ISSUE_COUNT=$(echo "$ISSUES" | python3 -c "import sys,json; print(len(json.load(sys.stdin)))" 2>/dev/null || echo "0")

  if [ "$ISSUE_COUNT" = "0" ]; then
    log "No open issues for $PLATFORM"
    return 0
  fi

  log "Found $ISSUE_COUNT issue(s) to fix"

  # Process one issue at a time
  ISSUE_NUM=$(echo "$ISSUES" | python3 -c "import sys,json; print(json.load(sys.stdin)[0]['number'])" 2>/dev/null)
  ISSUE_TITLE=$(echo "$ISSUES" | python3 -c "import sys,json; print(json.load(sys.stdin)[0]['title'])" 2>/dev/null)
  ISSUE_BODY=$(echo "$ISSUES" | python3 -c "import sys,json; print(json.load(sys.stdin)[0]['body'][:1000])" 2>/dev/null)

  log "Fixing issue #$ISSUE_NUM: $ISSUE_TITLE"

  # Use Claude Code to fix the issue
  claude -p "You are working on the Shorty project (Tauri + Rust + Svelte desktop app).
You are on the $PLATFORM device, fixing a $PLATFORM-specific issue.

Read ./CLAUDE.md for project conventions.

## Issue #$ISSUE_NUM: $ISSUE_TITLE

$ISSUE_BODY

## Instructions
1. Read the relevant file(s) mentioned in the issue
2. Fix the issue with minimal, targeted changes
3. Run \`cargo check\` to verify compilation
4. Commit with message: \"fix($PLATFORM): $ISSUE_TITLE (closes #$ISSUE_NUM)\"

Only fix THIS issue. Do not refactor or improve surrounding code." 2>/dev/null && {
    log "Issue #$ISSUE_NUM fix attempted"
    # Close the issue if commit references it
    gh issue close "$ISSUE_NUM" --comment "Auto-fixed by $PLATFORM sync daemon" 2>/dev/null || true
  } || {
    log "WARNING: Failed to fix issue #$ISSUE_NUM"
  }
}

# ── Phase 3: Autonomous GSD development ──
do_develop() {
  log "── DEVELOP ──"

  # Check if there's GSD work to do
  if [ ! -d ".planning" ]; then
    log "No .planning directory — skipping autonomous development"
    return 0
  fi

  log "Starting GSD autonomous development..."
  notify "Shorty Dev" "Starting autonomous development cycle"

  # Run Claude Code with GSD autonomous command
  # This handles: discuss → plan → execute → verify for each remaining phase
  # Claude Code Max covers unlimited usage
  claude -p "You are autonomously developing the Shorty project on $PLATFORM.

Read ./CLAUDE.md and .planning/STATE.md for current project state.
Read .planning/ROADMAP.md to find the next incomplete phase.

IMPORTANT CONSTRAINTS:
- You are on $PLATFORM — only modify and test $PLATFORM-specific code
- Shared code changes are OK but must not break the other platform
- Use \`cargo check\` frequently to verify compilation
- Commit each logical unit of work atomically
- When done with a phase or context is getting large, STOP and summarize what you accomplished

Start by running /gsd:progress to see current state, then /gsd:next to continue.
If all phases are complete, output DEVELOPMENT_COMPLETE." 2>/dev/null && {
    log "Development cycle complete"
  } || {
    log "Development cycle ended (may have hit context limit — normal)"
  }
}

# ── Phase 4: Push and create PR ──
do_push() {
  log "── PUSH ──"

  # Check if there are unpushed commits
  UNPUSHED=$(git log "origin/$DEV_BRANCH".."$DEV_BRANCH" --oneline 2>/dev/null | head -20)

  if [ -z "$UNPUSHED" ]; then
    log "No unpushed commits"
    return 0
  fi

  COMMIT_COUNT=$(echo "$UNPUSHED" | wc -l | tr -d ' ')
  log "Pushing $COMMIT_COUNT commit(s) to origin/$DEV_BRANCH..."

  git push origin "$DEV_BRANCH" 2>/dev/null || {
    log "WARNING: Push failed — will retry next cycle"
    return 1
  }

  # Check if there's an open PR, create one if not
  EXISTING_PR=$(gh pr list --head "$DEV_BRANCH" --state open --json number --limit 1 2>/dev/null || echo "[]")
  HAS_PR=$(echo "$EXISTING_PR" | python3 -c "import sys,json; print(len(json.load(sys.stdin))>0)" 2>/dev/null || echo "False")

  if [ "$HAS_PR" = "False" ]; then
    # Get summary of changes for PR body
    CHANGES=$(git log "origin/master".."$DEV_BRANCH" --oneline | head -20)

    gh pr create \
      --base master \
      --head "$DEV_BRANCH" \
      --title "[$PLATFORM] Autonomous development cycle $(date +%Y-%m-%d)" \
      --body "$(cat <<EOF
## Platform: $PLATFORM

### Commits
\`\`\`
$CHANGES
\`\`\`

### Automated
This PR was created by the Shorty sync daemon running autonomous GSD development on $PLATFORM.

- [ ] CI passes on $PLATFORM
- [ ] CI passes on other platform (cross-compile check)
- [ ] No regressions in shared code
EOF
)" \
      --label "$PLATFORM_LABEL" \
      2>/dev/null && {
        log "Created PR for $DEV_BRANCH"
        notify "Shorty PR" "Created PR from $DEV_BRANCH"
      } || {
        log "PR creation failed (may already exist)"
      }
  else
    log "PR already exists — pushed new commits to it"
  fi
}

# ── Phase 5: Audit other platform ──
do_audit() {
  log "── AUDIT ──"
  bash "$SCRIPT_DIR/audit.sh" 2>&1 | while read -r line; do log "  $line"; done
}

# ══════════════════════════════════════════════════
#  MAIN LOOP
# ══════════════════════════════════════════════════

main_cycle() {
  CYCLE_COUNT=$((CYCLE_COUNT + 1))
  log "═══════════════════════════════════════════"
  log "CYCLE $CYCLE_COUNT starting"
  log "═══════════════════════════════════════════"

  # Phase 1: Sync with remote
  do_sync || {
    log "Sync failed — skipping this cycle"
    return 0
  }

  # Phase 2: Fix outstanding issues for this platform
  do_fix_issues

  # Phase 3: Autonomous development
  do_develop

  # Phase 4: Push changes and manage PR
  do_push

  # Phase 5: Audit other platform's work
  do_audit

  log "CYCLE $CYCLE_COUNT complete"
  notify "Shorty Loop" "Cycle $CYCLE_COUNT complete"
}

# ── Entry point ──
log "════════════════════════════════════════════════"
log "  SHORTY SYNC DAEMON"
log "  Platform: $PLATFORM"
log "  Branch:   $DEV_BRANCH"
log "  Mode:     $([ "$RUN_ONCE" = true ] && echo 'single cycle' || echo 'continuous')"
log "════════════════════════════════════════════════"

check_deps

if [ "$DRY_RUN" = true ]; then
  log "DRY RUN — would execute: sync → fix issues → develop → push → audit"
  exit 0
fi

if [ "$RUN_ONCE" = true ]; then
  main_cycle
  exit 0
fi

# Continuous loop
while true; do
  main_cycle

  log "Sleeping ${POLL_INTERVAL}s until next cycle..."
  sleep "$POLL_INTERVAL"
done
