#!/usr/bin/env bash
# lock.sh -- Shared code lock protocol for Ground Control
#
# Functions:
#   acquire_lock FILES REASON [TYPE]  -- Attempt to claim the lock
#   release_lock                      -- Release the lock if we own it
#   check_lock_status                 -- Check current lock state (stdout: JSON or "UNLOCKED")
#   is_lock_available                 -- Quick check: 0=available, 1=held by another
#   expire_stale_locks                -- Self-healing: expire TTL-exceeded or inactive locks
#   evaluate_lock_priority            -- Internal: determines ACQUIRE/DEFER/OVERRIDE
#   write_lock                        -- Internal: writes lock JSON file
#   read_lock_field                   -- Internal: reads a field from lock JSON
#
# Sources: config.sh (for gc_log, PLATFORM, GC_COMMITTER)
#          notify.sh (for gc_notify)
#          mode-detect.sh (for detect_mode)
#
# This script has no entry-point side effects (functions only).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source dependencies if not already loaded
[ -n "${GC_DIR:-}" ] || source "$SCRIPT_DIR/config.sh"
type gc_notify &>/dev/null || source "$SCRIPT_DIR/notify.sh"
type detect_mode &>/dev/null || source "$SCRIPT_DIR/mode-detect.sh"

# ── Load lock config via gc_load_config ──

gc_load_config lock 2>/dev/null || true

LOCK_AUTONOMOUS_TTL_MINUTES="${AUTONOMOUS_TTL_MINUTES:-15}"
LOCK_HUMAN_TTL_MINUTES="${HUMAN_TTL_MINUTES:-240}"
LOCK_INACTIVITY_TIMEOUT_MINUTES="${INACTIVITY_TIMEOUT_MINUTES:-10}"
LOCK_FILE_PATH=".planning/shared-lock.json"

# ══════════════════════════════════════════════════════════════
# INTERNAL: Read a field from the lock JSON
# ══════════════════════════════════════════════════════════════

# Reads a single field from the lock JSON file.
# Uses node -e with process.argv[1] for file path (established pattern).
# Args: FIELD
# Returns: field value on stdout, exit 1 if no lock file
read_lock_field() {
  local field="$1"

  if [ ! -f "$LOCK_FILE_PATH" ]; then
    echo ""
    return 1
  fi

  local value
  value=$(node -e "
    const fs = require('fs');
    try {
      const lock = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
      const val = lock[process.argv[2]];
      if (Array.isArray(val)) {
        console.log(JSON.stringify(val));
      } else {
        console.log(val !== undefined && val !== null ? String(val) : '');
      }
    } catch(e) {
      console.log('');
      process.exit(1);
    }
  " "$LOCK_FILE_PATH" "$field" 2>/dev/null) || { echo ""; return 1; }

  echo "$value"
}

# ══════════════════════════════════════════════════════════════
# INTERNAL: Write lock JSON file
# ══════════════════════════════════════════════════════════════

# Writes lock JSON to LOCK_FILE_PATH.
# Uses printf JSON construction (same pattern as write_manifest).
# Args: OWNER TYPE TTL FILES REASON
#   FILES is comma-separated; converted to JSON array via node.
write_lock() {
  local owner="$1"
  local type="$2"
  local ttl="$3"
  local files="$4"
  local reason="$5"

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  # Convert comma-separated files to JSON array
  local files_json
  files_json=$(node -e "
    const f = process.argv[1].split(',').map(s=>s.trim()).filter(Boolean);
    console.log(JSON.stringify(f));
  " "$files" 2>/dev/null) || files_json="[]"

  # Ensure .planning directory exists
  mkdir -p "$(dirname "$LOCK_FILE_PATH")"

  printf '{"owner":"%s","type":"%s","created":"%s","ttl_minutes":%s,"files":%s,"reason":"%s"}' \
    "$owner" \
    "$type" \
    "$timestamp" \
    "$ttl" \
    "$files_json" \
    "$reason" \
    > "$LOCK_FILE_PATH"

  gc_log INFO "lock" "Lock written: owner=$owner type=$type ttl=${ttl}min"
}

# ══════════════════════════════════════════════════════════════
# INTERNAL: Evaluate lock priority
# ══════════════════════════════════════════════════════════════

# Per D-03 priority hierarchy:
#   P1: human always wins (OVERRIDE)
#   P2: this device already owns it (ACQUIRE)
#   P3: other device holds it (DEFER)
#   No lock: ACQUIRE
#
# Args: REQUESTER_TYPE REQUESTER_PLATFORM
# Returns (stdout): ACQUIRE, DEFER, or OVERRIDE
evaluate_lock_priority() {
  local requester_type="$1"
  local requester_platform="$2"

  # No lock file exists -> ACQUIRE
  if [ ! -f "$LOCK_FILE_PATH" ]; then
    echo "ACQUIRE"
    return 0
  fi

  # P1: human always wins
  if [ "$requester_type" = "human" ]; then
    echo "OVERRIDE"
    return 0
  fi

  # Read current lock info
  local current_type
  current_type=$(read_lock_field "type") || current_type=""
  local current_owner
  current_owner=$(read_lock_field "owner") || current_owner=""

  # Autonomous cannot override human lock
  if [ "$current_type" = "human" ]; then
    echo "DEFER"
    return 0
  fi

  # P2: we already own it
  if [ "$current_owner" = "$requester_platform" ]; then
    echo "ACQUIRE"
    return 0
  fi

  # P3: other device holds it
  echo "DEFER"
  return 0
}

# ══════════════════════════════════════════════════════════════
# Expire stale locks (self-healing)
# ══════════════════════════════════════════════════════════════

# Per D-05 and D-06, checks two conditions:
#   - TTL expiry (D-05): lock age exceeds ttl_minutes
#   - Inactivity expiry (D-06): no gc-daemon commits in inactivity window
#
# CRITICAL: Uses JSON created field for TTL, NOT file mtime (Pitfall 3).
expire_stale_locks() {
  if [ ! -f "$LOCK_FILE_PATH" ]; then
    return 0
  fi

  # ── D-05: TTL expiry ──

  local created
  created=$(read_lock_field "created") || created=""
  local ttl_minutes
  ttl_minutes=$(read_lock_field "ttl_minutes") || ttl_minutes="15"

  if [ -n "$created" ]; then
    local age_seconds
    age_seconds=$(node -e "
      const c = new Date(process.argv[1]);
      console.log(Math.floor((Date.now() - c.getTime()) / 1000));
    " "$created" 2>/dev/null) || age_seconds="0"

    local ttl_seconds=$(( ttl_minutes * 60 ))

    if (( age_seconds > ttl_seconds )); then
      local owner
      owner=$(read_lock_field "owner") || owner="unknown"
      gc_log WARN "lock" "Lock expired: owner=$owner age=${age_seconds}s ttl=${ttl_seconds}s"

      rm -f "$LOCK_FILE_PATH"
      git add "$LOCK_FILE_PATH" 2>/dev/null || true
      git commit -m "lock: expire stale lock (TTL exceeded, owner=$owner)" \
        --author="$GC_COMMITTER <gc@localhost>" --allow-empty --no-verify 2>/dev/null || true

      gc_notify WARN "Ground Control" "Stale lock expired (owner=$owner, TTL exceeded)"
      return 0
    fi
  fi

  # ── D-06: Inactivity expiry ──

  local recent_commits
  recent_commits=$(git log --author="$GC_COMMITTER" \
    --since="${LOCK_INACTIVITY_TIMEOUT_MINUTES} minutes ago" \
    --format='%h' 2>/dev/null | wc -l | tr -d ' ') || recent_commits="1"

  if (( recent_commits == 0 )); then
    local owner
    owner=$(read_lock_field "owner") || owner="unknown"
    gc_log WARN "lock" "Lock expired: owner=$owner no gc-daemon commits in ${LOCK_INACTIVITY_TIMEOUT_MINUTES}min"

    rm -f "$LOCK_FILE_PATH"
    git add "$LOCK_FILE_PATH" 2>/dev/null || true
    git commit -m "lock: expire stale lock (inactivity, owner=$owner)" \
      --author="$GC_COMMITTER <gc@localhost>" --allow-empty --no-verify 2>/dev/null || true

    gc_notify WARN "Ground Control" "Stale lock expired (owner=$owner, inactivity)"
  fi
}

# ══════════════════════════════════════════════════════════════
# acquire_lock -- Attempt to claim the shared code lock
# ══════════════════════════════════════════════════════════════

# Per D-07, D-09:
#   - Gates on COLLABORATIVE mode (D-09: skip if not collaborative)
#   - Runs self-healing before acquisition
#   - Evaluates priority hierarchy
#   - Commits and pushes lock file; push failure means race lost
#
# Args: FILES REASON [TYPE]
#   FILES: comma-separated list of files to lock
#   REASON: human-readable reason for the lock
#   TYPE: "autonomous" (default) or "human"
# Returns: 0 + "ACQUIRED" or 1 + "DEFERRED"
acquire_lock() {
  local files="$1"
  local reason="$2"
  local type="${3:-autonomous}"

  # D-09: Gate on COLLABORATIVE mode
  local mode
  mode=$(detect_mode)
  if [ "$mode" != "COLLABORATIVE" ]; then
    gc_log DEBUG "lock" "Mode is $mode (not COLLABORATIVE) -- lock not needed"
    echo "ACQUIRED"
    return 0
  fi

  # Self-healing: expire stale locks first
  expire_stale_locks

  # Determine TTL based on type
  local ttl
  if [ "$type" = "human" ]; then
    ttl="$LOCK_HUMAN_TTL_MINUTES"
  else
    ttl="$LOCK_AUTONOMOUS_TTL_MINUTES"
  fi

  # Evaluate priority
  local priority
  priority=$(evaluate_lock_priority "$type" "$PLATFORM")

  case "$priority" in
    ACQUIRE|OVERRIDE)
      # Write lock file
      write_lock "$PLATFORM" "$type" "$ttl" "$files" "$reason"

      # Commit lock file
      git add "$LOCK_FILE_PATH" 2>/dev/null || true
      git commit -m "lock: acquire for $PLATFORM ($reason)" \
        --author="$GC_COMMITTER <gc@localhost>" --no-verify 2>/dev/null || true

      # Attempt push -- race condition check
      # Source sync.sh if do_push not available
      type do_push &>/dev/null || source "$SCRIPT_DIR/sync.sh" 2>/dev/null || true

      local push_result
      push_result=$(do_push 2>/dev/null) || push_result="PUSH_FAILED"

      if [ "$push_result" = "PUSH_FAILED" ]; then
        # Pull and check if someone else acquired the lock
        git pull --rebase origin "$(git rev-parse --abbrev-ref HEAD)" 2>/dev/null || true

        # Re-read lock owner after pull
        local new_owner
        new_owner=$(read_lock_field "owner") || new_owner=""

        if [ "$new_owner" != "$PLATFORM" ]; then
          gc_log WARN "lock" "Lost lock race to $new_owner"
          gc_notify WARN "Ground Control" "Lock race lost to $new_owner"
          echo "DEFERRED"
          return 1
        fi
      fi

      gc_log INFO "lock" "Lock acquired: files=$files reason=$reason"
      echo "ACQUIRED"
      return 0
      ;;
    DEFER)
      local current_owner
      current_owner=$(read_lock_field "owner") || current_owner="unknown"
      gc_log INFO "lock" "Lock held by $current_owner -- deferring"
      gc_notify WARN "Ground Control" "Shared code locked by $current_owner -- deferring"
      echo "DEFERRED"
      return 1
      ;;
  esac
}

# ══════════════════════════════════════════════════════════════
# release_lock -- Release the lock if we own it
# ══════════════════════════════════════════════════════════════

# Per Pitfall 5: release does NOT push -- bundles with next dev push.
# Only removes lock if owner matches PLATFORM (safety check).
release_lock() {
  if [ ! -f "$LOCK_FILE_PATH" ]; then
    gc_log DEBUG "lock" "No lock file to release"
    return 0
  fi

  local owner
  owner=$(read_lock_field "owner") || owner=""

  if [ "$owner" != "$PLATFORM" ]; then
    gc_log WARN "lock" "Cannot release lock owned by $owner (we are $PLATFORM)"
    return 0
  fi

  rm -f "$LOCK_FILE_PATH"
  git add "$LOCK_FILE_PATH" 2>/dev/null || true
  git commit -m "lock: release for $PLATFORM" \
    --author="$GC_COMMITTER <gc@localhost>" --no-verify 2>/dev/null || true

  gc_log INFO "lock" "Lock released by $PLATFORM"
}

# ══════════════════════════════════════════════════════════════
# check_lock_status -- Check current lock state
# ══════════════════════════════════════════════════════════════

# Returns: JSON content of lock file, or "UNLOCKED" if no lock
check_lock_status() {
  if [ ! -f "$LOCK_FILE_PATH" ]; then
    echo "UNLOCKED"
    return 0
  fi

  cat "$LOCK_FILE_PATH"
}

# ══════════════════════════════════════════════════════════════
# is_lock_available -- Quick availability check
# ══════════════════════════════════════════════════════════════

# Returns: 0 if available (no lock or we hold it), 1 if held by another
is_lock_available() {
  if [ ! -f "$LOCK_FILE_PATH" ]; then
    return 0
  fi

  # Self-healing first
  expire_stale_locks

  # Check again after expiry
  if [ ! -f "$LOCK_FILE_PATH" ]; then
    return 0
  fi

  local owner
  owner=$(read_lock_field "owner") || owner=""

  if [ "$owner" = "$PLATFORM" ]; then
    return 0  # We hold it
  fi

  return 1  # Someone else holds it
}
