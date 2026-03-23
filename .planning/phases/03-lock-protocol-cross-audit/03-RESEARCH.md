# Phase 3: Lock Protocol & Cross-Audit - Research

**Researched:** 2026-03-23
**Domain:** Distributed file locking via git, cross-platform code auditing, bash module design
**Confidence:** HIGH

## Summary

Phase 3 implements two closely related features: (1) a shared code lock protocol that prevents two devices from simultaneously modifying shared files, and (2) cross-platform auditing where each device's Auditor teammate reviews the other platform's recent changes and creates GitHub Issues for problems found.

The lock protocol is a custom application-level mechanism using a git-tracked JSON file (`.planning/shared-lock.json`). It is NOT a filesystem lock (no `proper-lockfile` or OS-level locking). The concurrency resolution strategy is elegant: git push is the arbiter. If two devices try to claim the lock simultaneously, the second `git push` fails, the device detects the conflict, and retries next cycle. This leverages git's built-in atomic push semantics as a distributed consensus mechanism.

The cross-audit feature extends the existing Auditor prompt (`.ground-control/prompts/auditor.md`) with audit marker tracking, design cohesion evaluation, and structured git-log-based change discovery. The audit marker (`.ground-control/last-audit-{platform}.json`) tracks what has already been reviewed to avoid redundant audits.

**Primary recommendation:** Implement lock.sh as a pure bash module following the exact patterns from config.sh/mode-detect.sh/human-detect.sh (source dependencies, export functions, no entry-point side effects). Add a `LockConfigSchema` to schema.ts for TTL configuration. Integrate lock checks into supervisor.sh's `run_cycle()` and team-lead.sh's `launch_team_lead()`. Extend auditor.md with cross-audit instructions and create audit-track.sh for marker management.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **D-01:** Lock file at `.planning/shared-lock.json` -- git-tracked, pushed to remote so both devices see it
- **D-02:** Lock schema: `{ owner: string (platform), type: "human"|"autonomous", created: ISO-timestamp, ttl_minutes: number, files: string[], reason: string }`
- **D-03:** Priority hierarchy: P1 human (absolute -- always wins) > P2 this device > P3 other device > P4 open (no lock)
- **D-04:** Human lock uses 4-hour TTL (matches `.human-active` expiry from Phase 1); autonomous lock uses 15-minute TTL
- **D-05:** Lock older than TTL auto-expires -- self-healing, no manual intervention needed
- **D-06:** Lock with no commits for 10 minutes auto-expires -- detects abandoned sessions
- **D-07:** Race conditions resolved by git push -- second pusher's push fails, they detect the conflict, retry next cycle
- **D-08:** Lock module is parameterized by platform -- swapping the label produces identical behavior (symmetry guarantee)
- **D-09:** Lock activates only in Collaborative mode -- disabled in Solo mode (no contention possible)
- **D-10:** Implementation as bash module `.ground-control/scripts/lock.sh` sourcing config.sh and platform.sh
- **D-11:** Lock check runs before any shared code modification in team-lead.sh -- Developer teammate checks lock before touching files outside its platform directory
- **D-12:** Auditor teammate (already defined in Phase 2 prompts) reviews other platform's recent git changes
- **D-13:** Audit scope: `git log --author=gc-daemon` since last audit marker, filtered to other platform's changes
- **D-14:** Audit marker stored in `.ground-control/last-audit-{platform}.json` -- tracks what's been reviewed
- **D-15:** Auditor creates GitHub Issues via `gh issue create` with structured labels: platform:{platform}, severity:{P0-P3}, component:{area}
- **D-16:** Design cohesion evaluation: Auditor checks consistent design principles, interaction patterns, UX intent -- with lenience for platform-native aesthetics (native title bars, system fonts, scrollbar styles)
- **D-17:** Audit runs in Collaborative mode only -- skipped in Solo mode (nothing to audit)

### Claude's Discretion
- Exact lock file read/write implementation details
- Audit diff extraction and presentation format in Auditor prompt
- Lock contention notification wording
- Audit finding severity classification heuristics
- Retry timing for lock acquisition failures

### Deferred Ideas (OUT OF SCOPE)
- Knowledge vault implementation -- Phase 4
- Feedback SDK and crash reporting -- Phase 5
- T2 autonomous validation framework -- Phase 5
- `gc init` scaffolding CLI -- Phase 6
- N>2 device lock queue -- v2 (CORD-03)
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| LOCK-01 | Lock file at `.planning/shared-lock.json` tracked by git | lock.sh writes JSON to this path; sync.sh pushes it with other changes |
| LOCK-02 | Lock schema includes owner, type, created timestamp, TTL, files list, reason | LockFileSchema Zod validation + bash JSON construction via printf |
| LOCK-03 | Priority hierarchy: P1 human > P2 this device > P3 other device > P4 open | Priority evaluation function in lock.sh with clear case/if logic |
| LOCK-04 | Human lock uses 4-hour TTL; autonomous lock uses 15-minute TTL | LockConfigSchema with configurable TTL defaults |
| LOCK-05 | Lock older than TTL auto-expires (self-healing) | check_lock_expiry() using file_age_seconds from platform.sh + JSON created timestamp |
| LOCK-06 | Lock with no commits for 10 minutes auto-expires | check_lock_activity() using git log --author=gc-daemon --since |
| LOCK-07 | Race conditions resolved by git push (second pusher fails, retries next cycle) | do_push already returns PUSH_FAILED; lock acquisition wraps push with conflict detection |
| LOCK-08 | Lock module is parameterized by platform -- swapping label produces identical behavior | All functions take PLATFORM as input; no hardcoded platform strings |
| LOCK-09 | Lock activates only in Collaborative mode (disabled in Solo mode) | Guard at top of lock functions: `if mode != COLLABORATIVE, return 0` |
| LEAD-13 | Auditor evaluates cross-platform design cohesion | Extended auditor.md prompt section on design cohesion criteria |
</phase_requirements>

## Standard Stack

### Core (no new dependencies -- all bash + existing Zod/Node.js)

| Technology | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Bash | >=4.x | lock.sh and audit-track.sh modules | Matches all Phase 1/2 infrastructure scripts; Git Bash on Windows |
| Node.js one-liners | >=22.x | JSON parsing in bash (read lock file fields) | Established pattern from mode-detect.sh -- `node -e` with `process.argv[1]` for safe path handling |
| Zod | ^3.24 | LockFileSchema, LockConfigSchema validation | Existing dependency; pattern established by DeviceManifestSchema, SupervisorSchema |
| printf JSON | N/A | Write lock file JSON without jq | Established pattern from write_manifest() in mode-detect.sh |
| gh CLI | >=2.x | Auditor creates GitHub Issues | Already used in auditor.md prompt template |
| git | Any | Lock distribution via push/pull, audit diff discovery | Core infrastructure |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| file_age_seconds | (platform.sh) | TTL expiry calculation | When checking if lock has expired based on file mtime |
| detect_mode | (mode-detect.sh) | Collaborative mode gate | Before any lock operation, to skip if Solo/Pending |
| gc_notify | (notify.sh) | Lock contention and audit notifications | When lock is contended, when audit creates issues |
| gc_load_config | (config.sh) | Load lock TTL configuration | At lock.sh source time |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Git push as lock arbiter | proper-lockfile (filesystem) | proper-lockfile handles local inter-process locking but NOT cross-device coordination via git. The design's git-push-as-arbiter approach is intentional -- it provides distributed consensus for free. proper-lockfile could complement (local guard against double-spawn) but is unnecessary given supervisor's single-session-at-a-time design. |
| printf JSON construction | jq | jq is not guaranteed to be available (not in Git Bash default install). Node.js is already a dependency. printf matches the established write_manifest pattern. |
| node -e for JSON parsing | grep/sed extraction | Fragile with nested JSON. Node.js JSON.parse is correct and safe. Established pattern from detect_mode(). |

**Installation:**
```bash
# No new packages required -- all infrastructure uses existing dependencies
```

## Architecture Patterns

### Recommended Project Structure (new files in bold)

```
.ground-control/
  scripts/
    config.sh              # Existing: constants, logging, config loading
    platform.sh            # Existing: cross-platform abstractions
    sync.sh                # Existing: git fetch/merge/push (MODIFY: lock-aware push)
    human-detect.sh        # Existing: human activity detection
    health.sh              # Existing: session health monitoring
    mode-detect.sh         # Existing: Solo/Pending/Collaborative detection
    team-lead.sh           # Existing: team lead prompt + launch (MODIFY: lock integration)
    notify.sh              # Existing: desktop notifications
    supervisor.sh          # Existing: main loop (MODIFY: lock check in cycle)
    **lock.sh**            # NEW: shared code lock protocol
    **audit-track.sh**     # NEW: audit marker tracking
  prompts/
    developer.md           # Existing (MODIFY: add lock-aware instructions)
    auditor.md             # Existing (MODIFY: extend with cross-audit + design cohesion)
    researcher.md          # Existing (no changes)
  gc-config/
    schema.ts              # Existing (MODIFY: add LockConfigSchema, AuditConfigSchema)
    index.ts               # Existing (MODIFY: add lock and audit sections)
  protocol.md              # Existing (MODIFY: add lock protocol instructions for team lead)
.planning/
  **shared-lock.json**     # NEW: the lock file itself (git-tracked)
```

### Pattern 1: Lock Module (lock.sh) -- Functions-Only Design

**What:** A bash module that exports lock management functions without side effects at source time. Follows the exact pattern of mode-detect.sh and human-detect.sh.

**When to use:** Always for infrastructure modules that need to be sourced by supervisor.sh.

**Example:**
```bash
#!/usr/bin/env bash
# lock.sh -- Shared code lock protocol for Ground Control
#
# Functions:
#   acquire_lock FILES REASON    -- Attempt to claim the lock
#   release_lock                 -- Release the lock if we own it
#   check_lock_status            -- Check current lock state
#   is_lock_available            -- Quick check: can we modify shared code?
#   expire_stale_locks           -- Self-healing: expire TTL-exceeded locks

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/notify.sh"
source "$SCRIPT_DIR/mode-detect.sh"

# Load lock config
gc_load_config lock 2>/dev/null || true

# Defaults (per D-04)
LOCK_AUTONOMOUS_TTL_MINUTES="${LOCK_AUTONOMOUS_TTL_MINUTES:-15}"
LOCK_HUMAN_TTL_MINUTES="${LOCK_HUMAN_TTL_MINUTES:-240}"
LOCK_INACTIVITY_TIMEOUT_MINUTES="${LOCK_INACTIVITY_TIMEOUT_MINUTES:-10}"

LOCK_FILE_PATH=".planning/shared-lock.json"
```

### Pattern 2: JSON Read/Write Without jq

**What:** Use `printf` for JSON writing and `node -e` with `process.argv[1]` for JSON reading. This is the established pattern from mode-detect.sh.

**When to use:** Every lock file read/write operation.

**Example (write):**
```bash
write_lock() {
  local owner="$1"
  local lock_type="$2"
  local ttl="$3"
  local files="$4"    # comma-separated
  local reason="$5"

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  # Convert comma-separated files to JSON array
  local files_json
  files_json=$(node -e "
    const files = process.argv[1].split(',').map(f => f.trim()).filter(Boolean);
    console.log(JSON.stringify(files));
  " "$files")

  printf '{"owner":"%s","type":"%s","created":"%s","ttl_minutes":%d,"files":%s,"reason":"%s"}\n' \
    "$owner" "$lock_type" "$timestamp" "$ttl" "$files_json" "$reason" \
    > "$LOCK_FILE_PATH"
}
```

**Example (read):**
```bash
read_lock_field() {
  local field="$1"
  [ -f "$LOCK_FILE_PATH" ] || { echo ""; return 1; }

  node -e "
    const fs = require('fs');
    try {
      const lock = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
      console.log(lock[process.argv[2]] || '');
    } catch(e) {
      console.log('');
    }
  " "$LOCK_FILE_PATH" "$field" 2>/dev/null
}
```

### Pattern 3: Priority Evaluation

**What:** The lock priority hierarchy determines whether a lock request should proceed, wait, or be denied.

**When to use:** Every lock acquisition attempt.

**Example:**
```bash
# Evaluates lock priority.
# Returns (stdout): ACQUIRE (take the lock), DEFER (skip shared code this cycle),
#                    OVERRIDE (human priority overrides autonomous)
evaluate_lock_priority() {
  local requester_type="$1"     # "human" or "autonomous"
  local requester_platform="$2"  # our PLATFORM

  # No lock file = P4 open = ACQUIRE
  if [ ! -f "$LOCK_FILE_PATH" ]; then
    echo "ACQUIRE"
    return 0
  fi

  local lock_owner
  lock_owner=$(read_lock_field "owner")
  local lock_type
  lock_type=$(read_lock_field "type")

  # P1: Human request always wins
  if [ "$requester_type" = "human" ]; then
    echo "OVERRIDE"
    return 0
  fi

  # Current lock is human = P1 absolute, autonomous must defer
  if [ "$lock_type" = "human" ]; then
    echo "DEFER"
    return 0
  fi

  # P2: We already own the lock
  if [ "$lock_owner" = "$requester_platform" ]; then
    echo "ACQUIRE"
    return 0
  fi

  # P3: Other device owns the lock
  echo "DEFER"
  return 0
}
```

### Pattern 4: Audit Marker Tracking

**What:** Track which commits have been audited to avoid redundant review. The marker stores the last-reviewed commit hash per platform.

**Example:**
```bash
# audit-track.sh

AUDIT_MARKER_PREFIX="$GC_DIR/last-audit"

# Read the last audited commit hash for a target platform.
get_last_audit_marker() {
  local target_platform="$1"
  local marker_file="${AUDIT_MARKER_PREFIX}-${target_platform}.json"

  [ -f "$marker_file" ] || { echo ""; return 0; }

  node -e "
    const fs = require('fs');
    try {
      const m = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
      console.log(m.last_commit || '');
    } catch(e) {
      console.log('');
    }
  " "$marker_file" 2>/dev/null
}

# Write audit marker after successful audit.
write_audit_marker() {
  local target_platform="$1"
  local commit_hash="$2"
  local marker_file="${AUDIT_MARKER_PREFIX}-${target_platform}.json"

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  printf '{"target_platform":"%s","last_commit":"%s","audited_at":"%s","auditor_platform":"%s"}\n' \
    "$target_platform" "$commit_hash" "$timestamp" "$PLATFORM" \
    > "$marker_file"
}
```

### Pattern 5: Supervisor Integration Points

**What:** Lock checks integrate into the existing supervisor.sh run_cycle() flow at specific points.

**Integration flow:**
```
run_cycle():
  Step 0: Load config
  Step 1: Housekeeping
  Step 2: Git sync (fetch/merge) -- pulls latest lock state
  Step 2.5: Detect mode
  Step 3: Human detection
  Step 4: AUTONOMOUS path:
    >> NEW: expire_stale_locks()  -- self-healing before any lock check
    >> launch_team_lead() -- team lead checks lock before Developer spawn
    >> Post-session: release_lock() if we hold it
    >> Recheck human + push (existing)
```

### Anti-Patterns to Avoid

- **Using filesystem locks (flock/lockfile):** This is a distributed coordination problem solved via git push, NOT a local process synchronization problem. Do not use `proper-lockfile` or `flock` for the shared-lock.json file.
- **Parsing JSON with grep/sed/awk:** Always use `node -e` for JSON parsing. Pattern established in mode-detect.sh. grep/sed will break on edge cases (escaped quotes, multiline, etc.).
- **Hardcoding platform names in lock logic:** The lock module must be symmetric. Never write `if platform == "windows" then ...`. Use the PLATFORM variable parameterically.
- **Blocking on lock acquisition:** Never spin-wait for a lock. If the lock is held by another device, DEFER and continue with platform-only work. Try again next cycle.
- **Modifying shared-lock.json and pushing separately from other changes:** The lock file push should happen as part of the normal do_push() flow. Adding a separate push creates race conditions.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| JSON parsing in bash | Custom grep/sed/awk extraction | `node -e` with `process.argv[1]` | Node.js is already a dependency. JSON.parse handles all edge cases. Established pattern from mode-detect.sh. |
| Cross-platform file timestamps | Custom stat wrappers per OS | `file_age_seconds()` from platform.sh | Already handles Windows/macOS/Linux stat differences |
| Notification dispatch | Custom platform-specific notification code | `gc_notify()` from notify.sh | Already handles Windows PowerShell / macOS osascript / Linux notify-send |
| Config with defaults | Inline default values scattered in code | Zod schema with `.default()` + `gc_load_config` | Established pattern: define once in schema.ts, consume everywhere via eval |
| ISO timestamp generation | Platform-specific date formatting | `date -u '+%Y-%m-%dT%H:%M:%SZ'` | Works identically on Git Bash (Windows) and native macOS/Linux |
| Git commit age detection | Custom log parsing | `git log --author=gc-daemon --since="N minutes ago" --format='%h'` | Established pattern from human-detect.sh check_git_state() |

**Key insight:** This phase builds NO new infrastructure. Every building block already exists in Phase 1/2 output. The work is composing existing primitives (file_age_seconds, detect_mode, gc_notify, gc_load_config, node -e JSON parsing, printf JSON writing) into lock management and audit tracking functions, then integrating them into the supervisor loop and team lead protocol.

## Common Pitfalls

### Pitfall 1: Lock File Push Timing

**What goes wrong:** Lock is written to `.planning/shared-lock.json` but not pushed before the Developer teammate starts work. The other device does not see the lock.
**Why it happens:** The lock file must be committed and pushed as its own step BEFORE development work begins, otherwise it only reaches the remote with the development commits.
**How to avoid:** Lock acquisition flow: (1) write lock JSON, (2) `git add .planning/shared-lock.json`, (3) `git commit -m "lock: acquire for $PLATFORM"`, (4) `git push`. If push fails, another device claimed first -- DEFER.
**Warning signs:** Both devices modify shared code in the same cycle without conflict.

### Pitfall 2: Lock File Left Behind After Crash

**What goes wrong:** The supervisor or session crashes after acquiring the lock but before releasing it. The lock persists, blocking the other device.
**Why it happens:** No cleanup on abnormal exit.
**How to avoid:** Two self-healing mechanisms: (1) TTL expiry -- lock older than ttl_minutes auto-expires, (2) Inactivity expiry -- lock with no gc-daemon commits for 10 minutes auto-expires. Both devices check these conditions at cycle start.
**Warning signs:** Lock file has a very old `created` timestamp and no recent commits from the owner.

### Pitfall 3: Lock Check Uses File mtime Instead of JSON created Field

**What goes wrong:** Using `file_age_seconds()` on the lock file checks when the file was last modified on THIS device (after git pull), not when it was originally created. A lock created 20 minutes ago by the other device could have mtime of 30 seconds (when git pulled it).
**Why it happens:** Git pull updates file mtime to current time.
**How to avoid:** ALWAYS use the `created` field inside the JSON for TTL calculations, not the file's filesystem mtime. Parse the ISO timestamp with `node -e "console.log(Math.floor((Date.now() - new Date(process.argv[1]).getTime()) / 1000))" "$created_value"` to get age in seconds.
**Warning signs:** Locks appearing to never expire because mtime resets on every pull.

### Pitfall 4: Audit Scope Too Broad or Too Narrow

**What goes wrong:** Auditor reviews commits it has already reviewed (wasted work), or misses commits between audit runs.
**Why it happens:** No persistent marker of "last audited commit."
**How to avoid:** Use audit markers (`.ground-control/last-audit-{platform}.json`) that store the commit hash of the last reviewed commit. Next audit starts from that hash: `git log --author=gc-daemon {last_hash}..HEAD -- <paths>`.
**Warning signs:** Auditor creating duplicate issues, or finding issues that were already fixed.

### Pitfall 5: Race Between Lock Release and Push

**What goes wrong:** Device A releases the lock (deletes the file), commits, pushes. But the push includes both the lock release AND the code changes. Device B pulls and sees both simultaneously -- it never saw the lock was held.
**Why it happens:** Lock release bundled into the same push as code changes.
**How to avoid:** This is actually the correct and expected behavior. The lock protects the modification window, not the visibility of the lock itself. Device B seeing "no lock + code changes" is fine -- the lock prevented B from modifying during A's session. The protection happens at acquisition time, not release time.
**Warning signs:** None -- this is working as designed.

### Pitfall 6: Git Status Dirty From Lock File Changes

**What goes wrong:** The lock file modification shows up in `git status --porcelain`, triggering the human detection layer 2 (uncommitted changes), which pauses autonomous development.
**Why it happens:** human-detect.sh check_git_state() considers any uncommitted change as a human signal.
**How to avoid:** The lock module should commit the lock file immediately after writing it (as part of acquire_lock). There should never be a period where shared-lock.json is modified but uncommitted. Alternatively, the human detection could exclude `.planning/shared-lock.json` from its dirty check -- but the commit-immediately approach is cleaner and avoids modifying Phase 1 code.
**Warning signs:** Supervisor entering HUMAN_ACTIVE state after lock operations.

### Pitfall 7: Auditor Prompt Becomes Too Large

**What goes wrong:** The auditor prompt is extended with so many instructions (cross-audit, design cohesion, audit markers) that it exceeds the claude -p effective context window.
**Why it happens:** Packing too much into a single markdown file.
**How to avoid:** Keep the auditor prompt focused on WHAT to do, not HOW to do everything. The `--since` and `--author` git commands should be concise. Design cohesion evaluation should be a short checklist, not a dissertation.
**Warning signs:** Auditor session timing out (300s) before completing review.

## Code Examples

### Lock Acquisition Flow (lock.sh)

```bash
# Attempts to acquire the shared code lock.
# Args: FILES (comma-separated), REASON (description)
# Outputs: ACQUIRED, DEFERRED, or FAILED
# Returns: 0 for ACQUIRED, 1 for DEFERRED/FAILED
acquire_lock() {
  local files="$1"
  local reason="$2"
  local lock_type="${3:-autonomous}"

  # Mode gate (D-09)
  local mode
  mode=$(detect_mode)
  if [ "$mode" != "COLLABORATIVE" ]; then
    gc_log DEBUG "lock" "Lock skipped: mode=$mode (not COLLABORATIVE)"
    echo "ACQUIRED"  # No lock needed in Solo/Pending
    return 0
  fi

  # Self-healing: expire stale locks first
  expire_stale_locks

  # Determine TTL
  local ttl
  if [ "$lock_type" = "human" ]; then
    ttl="$LOCK_HUMAN_TTL_MINUTES"
  else
    ttl="$LOCK_AUTONOMOUS_TTL_MINUTES"
  fi

  # Evaluate priority
  local priority
  priority=$(evaluate_lock_priority "$lock_type" "$PLATFORM")

  case "$priority" in
    ACQUIRE|OVERRIDE)
      # Write the lock file
      write_lock "$PLATFORM" "$lock_type" "$ttl" "$files" "$reason"

      # Commit and push the lock
      git add "$LOCK_FILE_PATH" 2>/dev/null
      git commit -m "lock: acquire for $PLATFORM ($reason)" --author="$GC_COMMITTER <gc@localhost>" 2>/dev/null || true

      local push_result
      push_result=$(do_push 2>&1 | tail -1) || push_result="PUSH_FAILED"

      if [ "$push_result" = "PUSH_FAILED" ]; then
        # Another device may have claimed first -- pull and check
        git pull --rebase origin "$CURRENT_BRANCH" 2>/dev/null || true
        local current_owner
        current_owner=$(read_lock_field "owner")
        if [ "$current_owner" != "$PLATFORM" ]; then
          gc_log WARN "lock" "Race lost: $current_owner claimed lock first"
          gc_notify WARN "Ground Control" "Lock contention: $current_owner holds shared lock"
          echo "DEFERRED"
          return 1
        fi
      fi

      gc_log INFO "lock" "Lock acquired: files=$files reason=$reason"
      echo "ACQUIRED"
      return 0
      ;;
    DEFER)
      local lock_owner
      lock_owner=$(read_lock_field "owner")
      gc_log INFO "lock" "Lock deferred: held by $lock_owner"
      echo "DEFERRED"
      return 1
      ;;
  esac
}
```

### Lock Expiry Check (lock.sh)

```bash
# Expires stale locks based on TTL and inactivity.
# Per D-05 and D-06.
expire_stale_locks() {
  [ -f "$LOCK_FILE_PATH" ] || return 0

  local created
  created=$(read_lock_field "created")
  local ttl_minutes
  ttl_minutes=$(read_lock_field "ttl_minutes")
  local owner
  owner=$(read_lock_field "owner")

  # Check TTL expiry (D-05)
  if [ -n "$created" ] && [ -n "$ttl_minutes" ]; then
    local age_seconds
    age_seconds=$(node -e "
      const created = new Date(process.argv[1]);
      const now = Date.now();
      console.log(Math.floor((now - created.getTime()) / 1000));
    " "$created" 2>/dev/null) || age_seconds=0

    local ttl_seconds=$(( ttl_minutes * 60 ))
    if (( age_seconds > ttl_seconds )); then
      gc_log WARN "lock" "Lock expired: owner=$owner age=${age_seconds}s ttl=${ttl_seconds}s"
      rm -f "$LOCK_FILE_PATH"
      git add "$LOCK_FILE_PATH" 2>/dev/null
      git commit -m "lock: expire stale lock (TTL exceeded)" --author="$GC_COMMITTER <gc@localhost>" 2>/dev/null || true
      return 0
    fi
  fi

  # Check inactivity expiry (D-06)
  if [ -n "$owner" ]; then
    local recent_commits
    recent_commits=$(git log --author="$GC_COMMITTER" --since="${LOCK_INACTIVITY_TIMEOUT_MINUTES} minutes ago" --format='%h' 2>/dev/null | wc -l | tr -d ' ')

    if (( recent_commits == 0 )); then
      gc_log WARN "lock" "Lock expired: owner=$owner no commits for ${LOCK_INACTIVITY_TIMEOUT_MINUTES}min"
      rm -f "$LOCK_FILE_PATH"
      git add "$LOCK_FILE_PATH" 2>/dev/null
      git commit -m "lock: expire stale lock (inactivity)" --author="$GC_COMMITTER <gc@localhost>" 2>/dev/null || true
      return 0
    fi
  fi
}
```

### Lock Config Schema Extension (schema.ts)

```typescript
/**
 * Lock protocol configuration.
 * Controls TTL values for autonomous and human locks.
 */
export const LockConfigSchema = z.object({
  autonomous_ttl_minutes: z.number().min(5).default(15),
  human_ttl_minutes: z.number().min(30).default(240),
  inactivity_timeout_minutes: z.number().min(5).default(10),
});

export type LockConfig = z.infer<typeof LockConfigSchema>;

/**
 * Audit configuration.
 * Controls audit behavior.
 */
export const AuditConfigSchema = z.object({
  max_commits_per_audit: z.number().min(1).default(50),
});

export type AuditConfig = z.infer<typeof AuditConfigSchema>;
```

### Lock File Schema (schema.ts)

```typescript
/**
 * Shared lock file schema.
 * Validates the contents of .planning/shared-lock.json.
 * Per D-02: { owner, type, created, ttl_minutes, files, reason }
 */
export const LockFileSchema = z.object({
  owner: z.string().min(1),
  type: z.enum(["autonomous", "human"]),
  created: z.string().datetime(),
  ttl_minutes: z.number().min(1),
  files: z.array(z.string()),
  reason: z.string(),
});

export type LockFile = z.infer<typeof LockFileSchema>;
```

### Auditor Prompt Extension -- Cross-Audit Section

```markdown
## Cross-Platform Audit Protocol

### Finding Changes to Audit

1. Read the audit marker to find where the last audit ended:
   ```bash
   cat .ground-control/last-audit-{other_platform}.json
   ```

2. Get changes since the last audit marker:
   ```bash
   # If marker exists with a commit hash:
   git log {last_commit}..HEAD --author="gc-daemon" --oneline -- platform/{other_platform}/ src/
   # If no marker (first audit):
   git log --author="gc-daemon" --since="48 hours ago" --oneline -- platform/{other_platform}/ src/
   ```

3. Review the diffs for those commits:
   ```bash
   git diff {last_commit}..HEAD -- platform/{other_platform}/ src/
   ```

### Design Cohesion Evaluation

In addition to bug-hunting, evaluate cross-platform design consistency:

**Check these (should be consistent):**
- Layout structure and information hierarchy
- Interaction patterns (how users accomplish tasks)
- Color palette and spacing ratios
- Typography hierarchy (heading sizes, body text)
- Error handling and feedback patterns
- Navigation flow and menu structure

**Allow these to differ (platform-native):**
- Title bar style (native window chrome)
- System fonts and font rendering
- Scrollbar appearance
- Context menu styling
- File picker dialogs
- System-level keyboard shortcuts

Create issues with label `component:design-cohesion` for design inconsistencies.

### After Audit

Write the audit marker with the latest reviewed commit hash:
```bash
echo '{"target_platform":"{other_platform}","last_commit":"{latest_hash}","audited_at":"{timestamp}","auditor_platform":"{this_platform}"}' > .ground-control/last-audit-{other_platform}.json
```
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Filesystem locks (flock, lockfile) | Git-tracked JSON + push-as-arbiter | Design spec (2026-03) | Distributed consensus without additional infrastructure |
| jq for JSON in bash | node -e one-liners | Project convention (Phase 1) | No additional dependency; Node.js already required |
| Manual audit tracking | Marker-based incremental audit | Design spec (2026-03) | Prevents duplicate reviews, ensures coverage |

**Deprecated/outdated:**
- `lockfile` npm package: Last published 8+ years ago. Not relevant here (we use git, not filesystem locks).
- `proper-lockfile`: Good for local inter-process locking but does not solve cross-device coordination via git. The CLAUDE.md mentions it for filesystem locking; this phase's lock is fundamentally different.

## Open Questions

1. **Lock commit author identity**
   - What we know: gc-daemon is the committer for all autonomous commits
   - What's unclear: Should lock commits use a distinct author string (e.g., "gc-lock") to differentiate from development commits in git log?
   - Recommendation: Use `gc-daemon` consistently. The commit message prefix `lock:` is sufficient for filtering. Adding a new author identity complicates git log filtering elsewhere.

2. **Lock file in .planning/ vs .ground-control/**
   - What we know: D-01 specifies `.planning/shared-lock.json`. CONTEXT.md is locked on this.
   - What's unclear: `.planning/` is typically for GSD workflow artifacts, while `.ground-control/` is for runtime state. The lock is runtime state.
   - Recommendation: Follow D-01 exactly (`.planning/shared-lock.json`). The decision is locked. The rationale is that `.planning/` is already git-tracked and synced, while `.ground-control/` has some gitignored subdirectories.

3. **Inactivity check scope for D-06**
   - What we know: Lock with no commits for 10 minutes auto-expires.
   - What's unclear: Should this check commits from the lock OWNER specifically, or any gc-daemon commits? If Device A holds the lock but Device B commits (non-shared code), does that reset the timer?
   - Recommendation: Check commits from the lock owner specifically: `git log --author=gc-daemon --since="10 minutes ago" --grep="$lock_owner"` or check if commits touch the locked files. Simplest: check any gc-daemon commits from THIS cycle (the lock holder should be the one committing).

## Validation Architecture

### Test Framework

| Property | Value |
|----------|-------|
| Framework | Vitest 4.1 (unit) + bash test scripts (integration) |
| Config file | `vitest.config.ts` (exists) |
| Quick run command | `npx vitest run --project unit` |
| Full suite command | `npx vitest run && bash tests/integration/run-all.sh` |

### Phase Requirements -> Test Map

| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| LOCK-01 | Lock file at .planning/shared-lock.json | unit | `npx vitest run tests/unit/lock-schema.test.ts -t "lock file path"` | Wave 0 |
| LOCK-02 | Lock schema validation | unit | `npx vitest run tests/unit/lock-schema.test.ts -t "schema"` | Wave 0 |
| LOCK-03 | Priority hierarchy evaluation | integration | `bash tests/integration/test-lock.sh` (priority tests) | Wave 0 |
| LOCK-04 | Human 4h TTL, autonomous 15min TTL | unit | `npx vitest run tests/unit/lock-schema.test.ts -t "TTL defaults"` | Wave 0 |
| LOCK-05 | TTL auto-expiry | integration | `bash tests/integration/test-lock.sh` (expiry tests) | Wave 0 |
| LOCK-06 | Inactivity auto-expiry | integration | `bash tests/integration/test-lock.sh` (inactivity tests) | Wave 0 |
| LOCK-07 | Git push race resolution | manual-only | Requires 2 devices pushing simultaneously | N/A |
| LOCK-08 | Platform symmetry guarantee | unit | `npx vitest run tests/unit/lock-schema.test.ts -t "symmetry"` | Wave 0 |
| LOCK-09 | Collaborative mode gate | integration | `bash tests/integration/test-lock.sh` (mode gate tests) | Wave 0 |
| LEAD-13 | Design cohesion evaluation | manual-only | Requires visual inspection of auditor output | N/A |

### Sampling Rate

- **Per task commit:** `npx vitest run --project unit`
- **Per wave merge:** `npx vitest run && bash tests/integration/run-all.sh`
- **Phase gate:** Full suite green before `/gsd:verify-work`

### Wave 0 Gaps

- [ ] `tests/unit/lock-schema.test.ts` -- covers LOCK-01, LOCK-02, LOCK-04, LOCK-08
- [ ] `tests/integration/test-lock.sh` -- covers LOCK-03, LOCK-05, LOCK-06, LOCK-09
- [ ] `tests/integration/test-audit-track.sh` -- covers audit marker read/write

## Sources

### Primary (HIGH confidence)
- Existing codebase: `.ground-control/scripts/mode-detect.sh` -- JSON parsing pattern, functions-only module design
- Existing codebase: `.ground-control/scripts/human-detect.sh` -- state machine pattern, config loading, file age checking
- Existing codebase: `.ground-control/scripts/supervisor.sh` -- cycle integration points, module sourcing pattern
- Existing codebase: `.ground-control/gc-config/schema.ts` -- Zod schema pattern with defaults
- Existing codebase: `.ground-control/prompts/auditor.md` -- audit prompt structure and issue creation pattern
- Design spec: `docs/design.md` Section 7 -- Lock protocol priority hierarchy, schema, self-healing rules
- CONTEXT.md: D-01 through D-17 -- locked implementation decisions

### Secondary (MEDIUM confidence)
- [Baeldung - JSON in Shell Scripts](https://www.baeldung.com/linux/json-shell-parse-validate-print) -- JSON parsing approaches in bash
- [Xebia - JSON shell scripting with Node.js](https://xebia.com/blog/json-shell-scripting-with-node-js/) -- node -e patterns for JSON manipulation
- [Git LFS File Locking](https://github.com/git-lfs/git-lfs/wiki/File-Locking) -- inspiration for file-level locking via git (different mechanism but similar concept)

### Tertiary (LOW confidence)
- None -- all findings are verified against the existing codebase or official design spec.

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- no new dependencies; all building blocks exist in Phase 1/2 codebase
- Architecture: HIGH -- follows exact patterns from existing bash modules and Zod schemas
- Pitfalls: HIGH -- identified through analysis of existing code (mtime vs JSON timestamp, git status interaction, push timing)
- Integration points: HIGH -- verified by reading supervisor.sh, team-lead.sh, sync.sh source code

**Research date:** 2026-03-23
**Valid until:** 2026-04-22 (30 days -- stable domain, no external API dependencies)
