# Phase 1: Supervisor & Human Detection - Research

**Researched:** 2026-03-22
**Domain:** Bash infrastructure -- process lifecycle, git sync, health monitoring, human activity state machine
**Confidence:** HIGH

## Summary

Phase 1 delivers the bash infrastructure layer for Ground Control: a supervisor loop that manages Claude Code sessions in tmux, syncs via git, detects human activity through a 3-layer state machine, and self-heals from infrastructure failures (stale locks, sleep/wake, rate limits, disk pressure). The existing prototype in `src/loop.sh` and `src/sync.sh` demonstrates the core patterns but is hardcoded to the "Shorty" project -- this phase generalizes those scripts for project-agnostic use.

The primary technical challenge is **cross-platform bash scripting** that works identically on Git Bash (Windows, bash 5.2, MSYS2) and macOS (bash 3.2 default or brew-installed bash 5.x). Verified testing on the actual target environment (Windows Git Bash) confirms that `date +%s`, GNU `stat -c '%Y'`, `df -B1`, `tmux 3.3`, and `tasklist.exe` all work -- but `pgrep` and `jq` are NOT available. macOS will need a mirrored verification pass during implementation, but the POSIX-safe subset is well-understood.

The second major challenge is **rate limit detection** for Claude Code Max sessions. Claude Code has no documented exit codes for rate limiting -- it uses internal retry logic and surfaces "API Error: Rate limit reached" as a user-visible message only after exhausting retries. The supervisor must detect this through output parsing (with `--output-format json`) rather than exit codes, making it inherently fragile. The recommended strategy is defensive: exponential backoff on ANY session failure that produces zero commits.

**Primary recommendation:** Build modular scripts in `.ground-control/scripts/` following the existing prototype patterns. Use a thin `gc-config` Node.js helper for JSON config loading (avoiding jq dependency). Wrap all platform-divergent operations in `platform.sh`. Use `claude -p --output-format json --dangerously-skip-permissions` for conflict resolution sessions.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **D-01:** Modular script structure -- one file per concern, called from a main supervisor loop
- **D-02:** Module layout: `supervisor.sh` (main loop), `sync.sh` (git sync + conflict delegation), `human-detect.sh` (3-layer detection + state machine), `health.sh` (session monitoring, disk, sleep/wake), `notify.sh` (cross-platform desktop notifications), `config.sh` (shared functions + config loading)
- **D-03:** All scripts live in `.ground-control/scripts/` when scaffolded into a project (not `src/`)
- **D-04:** Each module returns exit codes and/or writes status to stdout for the supervisor to consume -- no global state mutation between modules
- **D-05:** A thin Node.js helper (`gc-config`) reads `gc.config.json`, validates with Zod schema, and exports key=value pairs that bash sources via `eval $(node gc-config get supervisor)`
- **D-06:** Config loaded once at cycle start, cached as shell variables for the duration of the cycle
- **D-07:** Config sections match the design spec schema: `session.*`, `human_detection.*`, `lock.*`, `notifications.*`, `vault.*`
- **D-08:** Missing config falls back to sensible defaults -- scripts never fail on missing optional config
- **D-09:** 30-minute no-commit timeout per design spec
- **D-10:** Escalation ladder: 1st timeout -> kill + restart; 2nd consecutive -> kill + double poll interval; 3rd -> kill + notify + pause until manual resume
- **D-11:** Rate limit detection: check Claude Code exit code + stderr patterns for throttle signals -> enter exponential backoff (2min, 4min, 8min, max 30min)
- **D-12:** Stale `.git/index.lock` cleanup at cycle start -- check mtime, remove if older than 5 minutes
- **D-13:** Sleep/wake detection: record wall-clock time before sleep interval, compare after -- if gap > 2x poll_interval, trigger full state recovery
- **D-14:** Disk space check: `df` on repo partition, warn at <2GB, pause dev at <1GB
- **D-15:** Full 3-layer detection runs at cycle start (before session launch) -- this is the main gate
- **D-16:** Recheck after session exit, before push -- prevents pushing during unexpected human activity
- **D-17:** No continuous monitoring during session
- **D-18:** State machine implemented as a file: `.ground-control/human-state.json` (gitignored, per-device)
- **D-19:** State transitions: AUTONOMOUS -> HUMAN_ACTIVE (any signal) -> COOLDOWN (all clear, 5min timer) -> AUTONOMOUS (timer expires)
- **D-20:** `gc resume` command deletes `.human-active` lock file AND sets state directly to AUTONOMOUS (skips cooldown)
- **D-21:** Short-poll during HUMAN_ACTIVE state (30s interval) to detect clearance quickly
- **D-22:** Lock file expiry: 4-hour TTL on `.human-active`, auto-expire with notification
- **D-23:** Structured log format: `[ISO-timestamp] [platform] [module] [level] message`
- **D-24:** Log levels: ERROR (always shown), WARN (default), INFO (verbose mode), DEBUG (--debug flag)
- **D-25:** Log file: `.ground-control/logs/supervisor.log`, rotated daily, keep 7 days
- **D-26:** Cycle summary written to `.ground-control/logs/cycle-{N}.json` -- machine-readable for Phase 2 activity logs

### Claude's Discretion
- Exact Claude Code session launch command and flags (interactive vs print mode, timeout options)
- Process detection implementation details per platform (tasklist parsing on Windows, pgrep on macOS)
- Notification urgency tiers (which events get notifications vs silent logging)
- Exact git operations serialization strategy (lock file vs sequential execution)
- Temp file handling and cleanup

### Deferred Ideas (OUT OF SCOPE)
- Team lead protocol and teammate spawning -- Phase 2
- Cross-platform auditing -- Phase 3
- Device manifest writing during init -- Phase 2
- Knowledge vault updates -- Phase 4
- Feedback SDK -- Phase 5
- `gc init` scaffolding -- Phase 6
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| SUPV-01 | Supervisor starts/stops/restarts Claude Code sessions in tmux | tmux session management patterns verified; `tmux new-session -d`, `send-keys`, `kill-session` all work on both platforms |
| SUPV-02 | Supervisor runs as a persistent loop with configurable poll interval (default 120s) | Watchdog loop pattern from ARCHITECTURE.md; config via `gc-config` Node.js helper |
| SUPV-03 | Health monitor kills sessions with no git commits for 30 minutes and restarts | `git log --since` with gc-daemon committer filter; GNU stat for timestamp comparison |
| SUPV-04 | Health monitor detects session process not running and restarts immediately | `tmux list-panes -F '#{pane_pid}'` for process status; platform-specific pid checks |
| SUPV-05 | Health monitor detects low disk space (<1GB) and pauses with notification | `df -B1 .` verified working on Git Bash; parse available bytes |
| SUPV-06 | Git push failures retry up to 3 times before continuing locally with notification | Retry loop with exponential backoff; existing sync.sh pattern |
| SUPV-07 | Supervisor performs git sync at each cycle start | Existing `src/sync.sh` pattern: fetch, merge, conflict delegation |
| SUPV-08 | Merge conflicts delegated to short Claude Code session | `claude -p --output-format json --dangerously-skip-permissions` for headless conflict resolution |
| SUPV-09 | Supervisor detects rate limit exhaustion and enters exponential backoff | Output parsing for "rate limit" strings; zero-commit detection as proxy signal |
| SUPV-10 | Supervisor cleans stale `.git/index.lock` files at cycle start | `stat -c '%Y'` for mtime (GNU stat verified on Git Bash); age > 300s = stale |
| SUPV-11 | Supervisor detects sleep/wake via wall-clock discontinuity | `date +%s` before/after sleep; gap > 2x poll_interval triggers recovery |
| SUPV-12 | Desktop notifications for state transitions | PowerShell `NotifyIcon` on Windows, `osascript` on macOS; existing prototype pattern |
| HUMN-01 | Layer 1 -- detect `.human-active` lock file in repo root | Simple `[ -f ".human-active" ]` check |
| HUMN-02 | Layer 1 -- lock file auto-expires after 4 hours with notification | `stat -c '%Y'` for mtime, compare with current epoch; 14400s threshold |
| HUMN-03 | Layer 2 -- detect uncommitted changes via `git status --porcelain` | Standard git command, cross-platform |
| HUMN-04 | Layer 2 -- detect human-authored commits within last 10 minutes | `git log --since='10 minutes ago' --format='%an'` filtered against gc-daemon |
| HUMN-05 | Layer 3 -- detect interactive Claude Code sessions not spawned by supervisor | `tasklist.exe /FI "IMAGENAME eq claude.exe"` on Windows; `pgrep -f claude` on macOS |
| HUMN-06 | State machine transitions: AUTONOMOUS -> HUMAN_ACTIVE -> COOLDOWN -> AUTONOMOUS | File-based state machine in `.ground-control/human-state.json` |
| HUMN-07 | Decision matrix gates operations based on detection signals | Signal count determines mode: 0=AUTONOMOUS, lock-only=paused-dev, git-dirty=pull-only, interactive-claude=blocked |
| HUMN-08 | Explicit resume via `gc resume` skips cooldown | Delete `.human-active` + write state=AUTONOMOUS to human-state.json |
| HUMN-09 | Stale lock safety -- locks older than 4 hours auto-expire with notification | Same mechanism as HUMN-02 |
</phase_requirements>

## Standard Stack

### Core (Phase 1 specific)

| Tool | Version | Purpose | Why Standard |
|------|---------|---------|--------------|
| Bash | >=4.x (5.2 on Git Bash, 3.2 default on macOS) | All supervisor scripts | Cross-platform via Git Bash; POSIX subset avoids macOS 3.2 issues |
| GNU coreutils | bundled with Git Bash | stat, date, df, etc. | Verified: `stat -c`, `date +%s`, `df -B1` all work in Git Bash |
| tmux | >=3.x (3.3 verified on Windows via cargo, 3.x via brew on macOS) | Session management | Required for Claude Code session lifecycle; verified working |
| Claude Code CLI | 2.1.81 (current) | Session execution | `-p` for headless, `--output-format json` for parseable output |
| Node.js | >=22.x LTS | `gc-config` helper for JSON config | Already in project stack; avoids jq dependency |
| git | >=2.x | All sync operations | Pre-installed on both platforms |
| gh CLI | >=2.x | Issue/PR management (used by sync for PR creation) | Pre-installed or easily available |

### Supporting

| Tool | Version | Purpose | When to Use |
|------|---------|---------|-------------|
| Zod | ^3.x | Config schema validation in gc-config helper | Loaded by Node.js gc-config, not by bash |
| PowerShell | 5.1+ (Windows built-in) | Desktop notifications on Windows | Used by notify.sh Windows branch |
| osascript | built-in (macOS) | Desktop notifications on macOS | Used by notify.sh macOS branch |
| tasklist.exe | Windows built-in | Process detection on Windows | Used by human-detect.sh Windows branch |
| pgrep | macOS built-in | Process detection on macOS | Used by human-detect.sh macOS branch |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| Node.js gc-config | jq for JSON parsing | jq is NOT installed by default in Git Bash; Node.js is already a project dependency |
| PowerShell/osascript notifications | node-notifier (npm) | node-notifier v10.0.1 last published 4 years ago; native commands are more reliable and zero-dependency |
| tasklist.exe / pgrep | Node.js process detection via execa | Adds unnecessary Node.js runtime to a bash script; platform commands are simpler and faster |
| File-based state machine | In-memory variables | File-based survives process crashes; in-memory loses state (Anti-Pattern 3 from ARCHITECTURE.md) |

### Dependencies NOT needed in Phase 1

- `jq` -- use Node.js `gc-config` helper instead (jq not in Git Bash by default)
- `python3` -- existing prototype uses it for JSON parsing; replace with gc-config
- `node-notifier` -- use native OS notification commands (more reliable, zero deps)
- `proper-lockfile` -- Phase 3 concern (shared code lock protocol)

## Architecture Patterns

### Recommended Project Structure (Phase 1 output)

```
.ground-control/
  scripts/
    supervisor.sh        # Main watchdog loop
    sync.sh              # Git fetch/merge/push + conflict delegation
    human-detect.sh      # 3-layer detection + state machine
    health.sh            # Session monitoring, disk, sleep/wake
    notify.sh            # Cross-platform desktop notifications
    config.sh            # Shared functions, platform detection, logging
    platform.sh          # Platform-abstracted commands (process detection, stat, etc.)
  gc-config/
    index.js             # Node.js config loader (reads gc.config.json, exports key=value)
    schema.js            # Zod schema for gc.config.json
  logs/                  # Runtime logs (gitignored)
    supervisor.log
    cycle-{N}.json
  human-state.json       # Runtime state (gitignored)
gc.config.json           # Central config at repo root
.human-active            # Lock file at repo root (gitignored)
```

### Pattern 1: Watchdog Supervisor Loop

**What:** Infinite loop: sync -> detect -> launch/skip -> housekeep -> sleep. Never makes intelligent decisions.
**When to use:** Always -- this is the core.
**Example:**
```bash
# Source: docs/design.md SS3.1 + .planning/research/ARCHITECTURE.md Pattern 1
main_loop() {
    while true; do
        local cycle_start
        cycle_start=$(date +%s)

        # Pre-cycle housekeeping
        clean_stale_index_lock
        load_config  # eval $(node gc-config get supervisor)

        # Sync
        sync_result=$(bash "$SCRIPTS_DIR/sync.sh" 2>&1 | tail -1)
        handle_sync_result "$sync_result"

        # Human detection
        human_state=$(bash "$SCRIPTS_DIR/human-detect.sh")
        case "$human_state" in
            AUTONOMOUS)    run_full_cycle ;;
            HUMAN_ACTIVE)  run_safe_mode ;;
            COOLDOWN)      run_safe_mode ;;
            BLOCKED)       log WARN "Blocked by human activity" ;;
        esac

        # Post-cycle
        write_cycle_summary "$cycle_start"
        rotate_logs_if_needed

        # Sleep with wall-clock discontinuity detection
        sleep_with_wake_detection "$POLL_INTERVAL"
    done
}
```

### Pattern 2: Platform Abstraction Layer

**What:** A `platform.sh` module that wraps every platform-divergent command behind a unified function interface.
**When to use:** Any command that differs between Windows Git Bash and macOS.
**Example:**
```bash
# Source: Verified empirically on Git Bash 5.2.37 / MSYS2

detect_platform() {
    case "$OSTYPE" in
        msys|cygwin|win32) echo "windows" ;;
        darwin*)           echo "macos" ;;
        *)                 echo "linux" ;;
    esac
}

# Process detection: is an interactive Claude Code session running?
has_interactive_claude() {
    local platform
    platform=$(detect_platform)
    case "$platform" in
        windows)
            # tasklist.exe available at /c/WINDOWS/system32/tasklist.exe
            # Filter for claude.exe processes NOT spawned by this supervisor
            tasklist.exe /FI "IMAGENAME eq claude.exe" /NH 2>/dev/null | grep -qi "claude" && return 0
            return 1
            ;;
        macos)
            # pgrep available natively on macOS
            pgrep -f "claude" >/dev/null 2>&1 && return 0
            return 1
            ;;
    esac
}

# File age in seconds (works on both platforms with GNU coreutils)
file_age_seconds() {
    local file="$1"
    local file_mtime
    file_mtime=$(stat -c '%Y' "$file" 2>/dev/null) || return 1
    local now
    now=$(date +%s)
    echo $(( now - file_mtime ))
}

# Disk space available in bytes
disk_available_bytes() {
    df -B1 . 2>/dev/null | awk 'NR==2 {print $4}'
}
```

**CRITICAL NOTE on macOS stat:** macOS default `stat` uses BSD syntax (`stat -f '%m'` not `stat -c '%Y'`). If the user runs macOS with Homebrew GNU coreutils (`brew install coreutils`), `gstat -c '%Y'` works. The `platform.sh` module MUST handle this:

```bash
file_mtime_epoch() {
    local file="$1"
    case "$(detect_platform)" in
        windows|linux)
            stat -c '%Y' "$file" 2>/dev/null
            ;;
        macos)
            # Try GNU stat first (from brew coreutils), fall back to BSD stat
            gstat -c '%Y' "$file" 2>/dev/null || stat -f '%m' "$file" 2>/dev/null
            ;;
    esac
}
```

### Pattern 3: Config Loading via Node.js Helper

**What:** A tiny Node.js script that reads `gc.config.json`, validates with Zod, and outputs `key=value` pairs for bash to `eval`.
**When to use:** At cycle start, cached for the cycle.
**Why:** Avoids jq dependency (not in Git Bash). Node.js is already in the project stack. Zod validation catches config errors early.
**Example:**
```javascript
// .ground-control/gc-config/index.js
// Usage: eval $(node .ground-control/gc-config/index.js get supervisor)
// Output: POLL_INTERVAL=120\nHEALTH_TIMEOUT=30\n...

import { z } from 'zod';
import { readFileSync } from 'fs';

const SupervisorSchema = z.object({
    poll_interval_seconds: z.number().default(120),
    health_timeout_minutes: z.number().default(30),
    max_consecutive_failures: z.number().default(3),
    rate_limit_backoff_base: z.number().default(120),
    rate_limit_backoff_max: z.number().default(1800),
});

const section = process.argv[3]; // "supervisor", "human_detection", etc.
const config = JSON.parse(readFileSync('gc.config.json', 'utf-8'));
const validated = SupervisorSchema.parse(config.session || {});

// Output as eval-able key=value pairs
for (const [key, value] of Object.entries(validated)) {
    console.log(`${key.toUpperCase()}=${value}`);
}
```

### Pattern 4: Claude Code Session Launch for Conflict Resolution

**What:** Using `claude -p --output-format json --dangerously-skip-permissions` for headless conflict resolution.
**When to use:** When `sync.sh` detects merge conflicts.
**Example:**
```bash
# Source: Verified Claude Code 2.1.81 CLI flags
resolve_conflicts() {
    local conflict_files="$1"
    local prompt="Merge conflicts detected in: ${conflict_files}.
Read each conflicted file, resolve preserving both platforms' additions,
commit with message 'merge: auto-resolve conflicts via Claude', then exit."

    # --dangerously-skip-permissions: no permission prompts (safe in controlled env)
    # -p: non-interactive, exit when done
    # --output-format json: parseable output for success/failure detection
    local result
    result=$(claude -p \
        --dangerously-skip-permissions \
        --output-format json \
        "$prompt" 2>&1) || {
        log ERROR "Claude conflict resolution failed"
        git merge --abort 2>/dev/null || true
        return 1
    }
    return 0
}
```

### Pattern 5: Sleep with Wall-Clock Discontinuity Detection

**What:** Record epoch time before `sleep`, compare after. If gap exceeds 2x expected, assume sleep/wake.
**When to use:** Every poll interval sleep.
**Example:**
```bash
# Source: Decision D-13 + Pitfall #4 from PITFALLS.md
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
        log WARN "Wall-clock discontinuity detected: slept ${elapsed}s (expected ${expected_seconds}s)"
        log INFO "Running full state recovery..."
        run_state_recovery
    fi
}

run_state_recovery() {
    clean_stale_index_lock
    # Re-sync git state
    bash "$SCRIPTS_DIR/sync.sh" 2>&1 | tail -1
    # Re-check human activity (state may have changed during sleep)
    bash "$SCRIPTS_DIR/human-detect.sh" >/dev/null
    # Validate tmux session health
    check_tmux_health
    log INFO "State recovery complete"
}
```

### Anti-Patterns to Avoid

- **Smart Bash:** Never put decision logic (what to fix, how to resolve conflicts) in bash. Bash checks conditions and reports; Claude Code makes decisions. (ARCHITECTURE.md Anti-Pattern 1)
- **Global state mutation between modules:** Each module takes inputs (args, config vars) and returns outputs (exit code, stdout). No shared global variables between modules. (Decision D-04)
- **In-memory state:** All state persisted to files. Process crash = no state loss. (ARCHITECTURE.md Anti-Pattern 3)
- **Continuous human monitoring during session:** Too complex for bash, creates race conditions. Detection at cycle start and after session exit only. (Decision D-17)
- **Direct jq usage:** Not available in Git Bash by default. Use Node.js gc-config helper. (Verified empirically)
- **Associative arrays in bash:** Not available in macOS bash 3.2. Use simple variables or files instead.
- **`echo -n`:** Not POSIX standard; macOS/BSD echo treats `-n` as literal. Use `printf` instead.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| JSON config parsing in bash | Custom sed/awk JSON parser | Node.js gc-config helper with Zod | JSON parsing in bash is fragile; Node.js is already a dependency; Zod catches schema errors |
| Cross-platform notifications | Single notification function with inline platform checks | Dedicated `notify.sh` module with platform dispatch | Notification code is complex per-platform; isolating it keeps other modules clean |
| Process detection | Universal process detection function | `platform.sh` with per-platform implementations | `tasklist.exe` and `pgrep` have completely different output formats and flags |
| File locking for git operations | flock-based locking | Sequential execution (sync before launch, push after exit) | flock is not available on all platforms; sequential execution is simpler and sufficient |
| Log rotation | Custom rotation logic | `date`-based filename + `find -mtime +7 -delete` | Standard Unix pattern; no library needed |
| Epoch time arithmetic | Date parsing libraries | `date +%s` arithmetic | Available on both platforms (verified); simple integer math |

**Key insight:** The existing prototype (`src/loop.sh`, `src/sync.sh`) already demonstrates the right level of bash sophistication. The generalization is mostly about parameterization (removing hardcoded "Shorty" references) and modularization (splitting the monolithic loop into separate files per Decision D-02), NOT about adding complexity.

## Common Pitfalls

### Pitfall 1: Rate Limit Death Spiral
**What goes wrong:** Supervisor detects no commits -> kills session -> restarts -> Claude Code immediately hits rate limit again -> zero commits -> kill -> restart -> infinite loop burning quota.
**Why it happens:** Claude Code Max has internal retry logic. By the time "API Error: Rate limit reached" surfaces, retries are exhausted. Restarting immediately compounds the problem.
**How to avoid:** Treat ANY session that produces zero commits AND exits non-zero as a potential rate limit. Enter exponential backoff (2min, 4min, 8min, max 30min). Track consecutive zero-commit sessions. After 3 consecutive, pause and notify human.
**Warning signs:** Multiple session restarts within 10 minutes. Session runtime < 60 seconds with non-zero exit. Log messages containing "rate limit" or "capacity".
**Confidence:** HIGH (PITFALLS.md #1, multiple GitHub issues confirm behavior)

### Pitfall 2: Git index.lock Deadlock
**What goes wrong:** Claude Code session gets killed mid-commit. Stale `.git/index.lock` left behind. Every subsequent git operation fails. Supervisor sees "no commits" -> kills again -> lock persists -> infinite loop.
**Why it happens:** Documented Claude Code bug on Windows (#28546, #11005). Git's file-based locking is not designed for external process termination.
**How to avoid:** At cycle start, check `.git/index.lock`. If it exists and is older than 5 minutes (300 seconds), delete it. NEVER run supervisor git operations while a Claude Code session is active -- sync BEFORE launch, push AFTER exit.
**Warning signs:** Git commands failing with "Unable to create .git/index.lock: File exists".
**Confidence:** HIGH (Verified bug reports, empirically confirmed pattern)

### Pitfall 3: macOS bash 3.2 Incompatibilities
**What goes wrong:** Scripts use bash 4+ features (associative arrays, `${var,,}` lowercase, `|&` pipe-stderr) that work on Git Bash 5.2 but fail on macOS default bash 3.2.
**Why it happens:** macOS ships bash 3.2 due to GPLv3 licensing. Users may not have brew-installed bash 5.
**How to avoid:** Never use: associative arrays (`declare -A`), `${var,,}` or `${var^^}`, `|&` pipe stderr, `[[ =~ ]]` with unquoted regex containing groups, `echo -n` (use `printf`). Test every script with `bash --posix` mode. Use `#!/usr/bin/env bash` shebang.
**Warning signs:** "syntax error" or "bad substitution" errors on macOS only.
**Confidence:** HIGH (Well-documented, multiple sources confirm)

### Pitfall 4: Sleep/Wake State Corruption
**What goes wrong:** Laptop lid closes mid-session. tmux survives but Claude Code process may not. Network drops. Git operations mid-flight leave partial state. Supervisor wakes up, doesn't detect the discontinuity, launches new session on dirty state.
**Why it happens:** Dev machines are not servers. They sleep, hibernate, and share resources.
**How to avoid:** Wall-clock discontinuity detection (Pattern 5 above). On wake: clean stale locks, re-sync, re-check human state, validate tmux session health. All work must be committed atomically or not at all.
**Warning signs:** Supervisor log timestamps jumping by hours. Git working tree dirty at cycle start.
**Confidence:** HIGH (PITFALLS.md #4, daily occurrence on laptops)

### Pitfall 5: Notification Spam
**What goes wrong:** Every state transition, sync event, and health check produces a desktop notification. On a productive autonomous night: 20+ notifications. User silences Ground Control entirely, misses the one critical notification.
**Why it happens:** No notification priority tiers.
**How to avoid:** Implement 3 tiers: CRITICAL (blocker, data loss risk -- always notifies), WARN (sync conflict, human resume -- notifies once), INFO (cycle complete, sync success -- logged only, no notification). Consider quiet hours.
**Warning signs:** User disabling notifications entirely.
**Confidence:** MEDIUM (PITFALLS.md #14, common UX pattern)

### Pitfall 6: Platform-Specific stat/date Differences
**What goes wrong:** `stat -c '%Y' file` works on Linux/Git Bash (GNU stat) but fails on macOS (BSD stat uses `-f '%m'`). Scripts work on one platform, silently fail on the other.
**Why it happens:** GNU vs BSD coreutils have different flag syntax for the same operation.
**How to avoid:** All platform-divergent commands go through `platform.sh`. The `file_mtime_epoch()` function (Pattern 2 above) handles the GNU/BSD split. On macOS, try `gstat` (from brew coreutils) first, fall back to BSD `stat`.
**Warning signs:** Functions returning empty strings on one platform.
**Confidence:** HIGH (Verified empirically: GNU stat works in Git Bash, BSD stat is macOS default)

## Code Examples

Verified patterns from the existing prototype and official docs.

### Claude Code Session Launch in tmux

```bash
# Source: Verified Claude Code 2.1.81 flags + tmux 3.3 on Git Bash
launch_session() {
    local session_name="gc-session"
    local prompt="$1"

    # Kill any existing session
    tmux kill-session -t "$session_name" 2>/dev/null || true

    # Create new detached session
    tmux new-session -d -s "$session_name" -x 200 -y 50

    # Send Claude Code command to the session
    # --dangerously-skip-permissions: autonomous mode, no prompts
    # -p: non-interactive, exits when done
    # --output-format json: parseable output
    tmux send-keys -t "$session_name" \
        "claude -p --dangerously-skip-permissions --output-format json '${prompt}'" C-m

    log INFO "Session launched in tmux: $session_name"
}

# Check if session is still running
is_session_alive() {
    local session_name="gc-session"
    tmux has-session -t "$session_name" 2>/dev/null
}
```

### Stale index.lock Cleanup

```bash
# Source: Decision D-12, verified stat -c '%Y' on Git Bash
clean_stale_index_lock() {
    local lock_file=".git/index.lock"
    if [ -f "$lock_file" ]; then
        local age
        age=$(file_age_seconds "$lock_file") || return 0
        if (( age > 300 )); then  # 5 minutes
            log WARN "Removing stale .git/index.lock (age: ${age}s)"
            rm -f "$lock_file"
        else
            log INFO ".git/index.lock exists but is recent (age: ${age}s) -- skipping"
        fi
    fi
}
```

### Rate Limit Detection via Zero-Commit Heuristic

```bash
# Source: Decision D-11, WebSearch findings on Claude Code rate limit behavior
CONSECUTIVE_FAILURES=0
BACKOFF_SECONDS=0

handle_session_exit() {
    local exit_code="$1"
    local session_output="$2"

    # Check for rate limit indicators
    local is_rate_limited=false
    if echo "$session_output" | grep -qi "rate.limit\|capacity\|throttl"; then
        is_rate_limited=true
    fi

    # Check for zero commits during session
    local commits_during_session
    commits_during_session=$(git log --since="$SESSION_START_TIME" --author="gc-daemon" --oneline 2>/dev/null | wc -l)

    if [ "$exit_code" -ne 0 ] && [ "$commits_during_session" -eq 0 ]; then
        CONSECUTIVE_FAILURES=$((CONSECUTIVE_FAILURES + 1))

        if [ "$is_rate_limited" = true ] || [ "$CONSECUTIVE_FAILURES" -ge 2 ]; then
            # Exponential backoff: 120, 240, 480, 960, max 1800
            local base=${RATE_LIMIT_BACKOFF_BASE:-120}
            local max=${RATE_LIMIT_BACKOFF_MAX:-1800}
            BACKOFF_SECONDS=$(( base * (2 ** (CONSECUTIVE_FAILURES - 1)) ))
            (( BACKOFF_SECONDS > max )) && BACKOFF_SECONDS=$max

            log WARN "Rate limit suspected (failure #${CONSECUTIVE_FAILURES}). Backing off ${BACKOFF_SECONDS}s"
            notify "WARN" "Ground Control" "Rate limit detected. Backing off ${BACKOFF_SECONDS}s"
            sleep "$BACKOFF_SECONDS"
        fi

        # Escalation ladder (D-10)
        if [ "$CONSECUTIVE_FAILURES" -ge 3 ]; then
            log ERROR "3 consecutive failures. Pausing supervisor. Manual resume required."
            notify "CRITICAL" "Ground Control" "Supervisor paused after 3 failures. Run gc resume."
            wait_for_resume
        fi
    else
        CONSECUTIVE_FAILURES=0
        BACKOFF_SECONDS=0
    fi
}
```

### Human Detection State Machine

```bash
# Source: Design spec SS5, Decisions D-15 through D-22
# State file: .ground-control/human-state.json
# Format: {"state":"AUTONOMOUS","entered_at":"ISO","cooldown_start":null,"last_signal":null}

read_state() {
    if [ -f ".ground-control/human-state.json" ]; then
        node -e "
            const s = JSON.parse(require('fs').readFileSync('.ground-control/human-state.json','utf8'));
            console.log(s.state);
        " 2>/dev/null || echo "AUTONOMOUS"
    else
        echo "AUTONOMOUS"
    fi
}

write_state() {
    local new_state="$1"
    local cooldown_start="${2:-null}"
    local now
    now=$(date -u +%FT%TZ)

    # Use Node.js for reliable JSON writing (avoids jq dependency)
    node -e "
        const fs = require('fs');
        const state = {
            state: '${new_state}',
            entered_at: '${now}',
            cooldown_start: ${cooldown_start:+\"$cooldown_start\"}${cooldown_start:-null},
            last_signal: '${now}'
        };
        fs.mkdirSync('.ground-control', { recursive: true });
        fs.writeFileSync('.ground-control/human-state.json', JSON.stringify(state, null, 2));
    "
}

check_human_activity() {
    local signals=0

    # Layer 1: Lock file
    if [ -f ".human-active" ]; then
        local lock_age
        lock_age=$(file_age_seconds ".human-active") || lock_age=0
        if (( lock_age > 14400 )); then  # 4 hours = 14400 seconds
            log WARN "Lock file expired (age: ${lock_age}s). Removing."
            rm -f ".human-active"
            notify "WARN" "Ground Control" "Human-active lock expired after 4 hours"
        else
            ((signals++))
        fi
    fi

    # Layer 2: Git state
    if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
        ((signals++))
    fi
    if git log --since='10 minutes ago' --format='%an' 2>/dev/null | grep -qv "gc-daemon"; then
        ((signals++))
    fi

    # Layer 3: Process detection (platform-specific)
    if has_interactive_claude; then
        ((signals++))
    fi

    echo "$signals"
}
```

### Git Committer Identity Configuration

```bash
# Source: PITFALLS.md #13, Decision to use gc-daemon as committer
configure_git_identity() {
    local platform
    platform=$(detect_platform)

    export GIT_COMMITTER_NAME="gc-daemon"
    export GIT_COMMITTER_EMAIL="gc-daemon@ground-control.local"
    export GIT_AUTHOR_NAME="gc-${platform}-dev"
    export GIT_AUTHOR_EMAIL="gc-${platform}-dev@ground-control.local"
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| `claude -p "prompt"` (text output) | `claude -p --output-format json "prompt"` | Claude Code 2.x (2025) | Machine-parseable output for automation |
| No permission modes | `--dangerously-skip-permissions` or `--permission-mode bypassPermissions` | Claude Code 2.x (2025) | Enables true autonomous operation |
| Manual tmux session management | `tmux new-session -d` + `send-keys` | Always available | Standard automation pattern |
| jq for JSON in bash | Node.js inline (`node -e`) | Project-specific decision | jq not available in Git Bash; Node.js already required |
| `python3 -c` for JSON parsing (prototype) | `node -e` for JSON operations | Phase 1 | Eliminates python3 dependency; Node.js already required |

**Deprecated/outdated:**
- `--max-turns` flag: Does NOT exist in Claude Code 2.1.81 despite being referenced in some guides. Only `--max-budget-usd` exists for cost control.
- `python3` for JSON parsing: Used in the prototype `src/loop.sh` but should be replaced with Node.js (already a project dependency).

## Open Questions

1. **Claude Code exit codes are undocumented**
   - What we know: Exit 0 = success. Non-zero = error. No documented mapping of specific exit codes to specific error types.
   - What's unclear: Whether rate limiting produces a specific exit code vs. a generic error code. Whether `--output-format json` includes error type in the JSON output.
   - Recommendation: Use the zero-commit heuristic (Pattern above) as the primary detection signal. Parse output for "rate limit" strings as secondary. Do not rely on specific exit codes. Empirically test during Phase 1 implementation and document findings.

2. **macOS stat compatibility without brew coreutils**
   - What we know: macOS default `stat` uses BSD syntax (`-f '%m'`). Git Bash uses GNU stat (`-c '%Y'`). Brew's `gstat` provides GNU syntax on macOS.
   - What's unclear: Whether we can require `brew install coreutils` as a prerequisite, or must support stock macOS tools.
   - Recommendation: Support both. `platform.sh` tries `gstat` first, falls back to BSD `stat -f '%m'`. Document in setup that brew coreutils is recommended but not required.

3. **tmux on macOS behavior after sleep**
   - What we know: tmux-continuum GitHub issue #126 reports 100% CPU after extended sleep on macOS. tmux/tmux issue #231 reports server exit after sleep.
   - What's unclear: Whether this affects tmux 3.x on modern macOS (Big Sur+). Whether it affects our use case (we detect sleep/wake and run recovery).
   - Recommendation: The wall-clock discontinuity detection (Pattern 5) handles this -- on wake, validate tmux session health. If tmux server has exited, restart it. Log the event.

4. **Interactive Claude Code process detection accuracy**
   - What we know: `tasklist.exe /FI "IMAGENAME eq claude.exe"` finds ALL Claude processes on Windows. `pgrep -f claude` finds all on macOS. Neither distinguishes supervisor-spawned from human-interactive sessions.
   - What's unclear: How to reliably distinguish a human-launched Claude Code session from one launched by the supervisor in tmux.
   - Recommendation: Track the supervisor's own session PID. On Windows, use `tmux list-panes -t gc-session -F '#{pane_pid}'` to get the PID of the supervisor's session. Any Claude process NOT matching that PID is human-interactive. On macOS, same approach with `pgrep` filtered against known PID.

## Validation Architecture

### Test Framework

| Property | Value |
|----------|-------|
| Framework | Vitest ^4.1 (for gc-config Node.js helper unit tests) + bash integration tests |
| Config file | None yet -- Wave 0 gap |
| Quick run command | `npx vitest run --reporter=verbose tests/gc-config/` |
| Full suite command | `bash .ground-control/scripts/test-suite.sh` (integration tests) |

### Phase Requirements -> Test Map

| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| SUPV-01 | Session start/stop/restart in tmux | integration | `bash tests/integration/test-session-lifecycle.sh` | Wave 0 |
| SUPV-02 | Persistent loop with configurable poll | integration | `bash tests/integration/test-supervisor-loop.sh --once` | Wave 0 |
| SUPV-03 | Kill session after 30min no commits | integration | `bash tests/integration/test-health-timeout.sh` | Wave 0 |
| SUPV-04 | Detect dead session process | unit (bash) | `bash tests/unit/test-health-process-detection.sh` | Wave 0 |
| SUPV-05 | Disk space detection | unit (bash) | `bash tests/unit/test-health-disk-space.sh` | Wave 0 |
| SUPV-06 | Git push retry logic | unit (bash) | `bash tests/unit/test-sync-push-retry.sh` | Wave 0 |
| SUPV-07 | Git sync at cycle start | integration | `bash tests/integration/test-sync-cycle.sh` | Wave 0 |
| SUPV-08 | Merge conflict delegation | integration | `bash tests/integration/test-conflict-resolution.sh` | Wave 0 |
| SUPV-09 | Rate limit backoff | unit (bash) | `bash tests/unit/test-rate-limit-backoff.sh` | Wave 0 |
| SUPV-10 | Stale index.lock cleanup | unit (bash) | `bash tests/unit/test-stale-lock-cleanup.sh` | Wave 0 |
| SUPV-11 | Sleep/wake detection | unit (bash) | `bash tests/unit/test-sleep-wake-detection.sh` | Wave 0 |
| SUPV-12 | Desktop notifications | manual-only | Manual: verify notification appears | N/A (visual) |
| HUMN-01 | Lock file detection | unit (bash) | `bash tests/unit/test-human-detect-lock.sh` | Wave 0 |
| HUMN-02 | Lock file auto-expiry | unit (bash) | `bash tests/unit/test-human-detect-lock-expiry.sh` | Wave 0 |
| HUMN-03 | Uncommitted changes detection | unit (bash) | `bash tests/unit/test-human-detect-git-dirty.sh` | Wave 0 |
| HUMN-04 | Human commit detection | unit (bash) | `bash tests/unit/test-human-detect-commits.sh` | Wave 0 |
| HUMN-05 | Interactive Claude detection | unit (bash) | `bash tests/unit/test-human-detect-process.sh` | Wave 0 |
| HUMN-06 | State machine transitions | unit (bash) | `bash tests/unit/test-state-machine.sh` | Wave 0 |
| HUMN-07 | Decision matrix | unit (bash) | `bash tests/unit/test-decision-matrix.sh` | Wave 0 |
| HUMN-08 | Explicit resume | unit (bash) | `bash tests/unit/test-gc-resume.sh` | Wave 0 |
| HUMN-09 | Stale lock safety | unit (bash) | Same as HUMN-02 | Wave 0 |

### Sampling Rate
- **Per task commit:** `bash tests/unit/test-{module}.sh` for the module being changed
- **Per wave merge:** `bash .ground-control/scripts/test-suite.sh` (all tests)
- **Phase gate:** Full suite green before `/gsd:verify-work`

### Wave 0 Gaps
- [ ] `tests/unit/` directory and test harness script (bash test runner with assert functions)
- [ ] `tests/integration/` directory for multi-module tests
- [ ] `tests/gc-config/` directory for Node.js gc-config unit tests (Vitest)
- [ ] Test fixtures: mock git repos, mock config files, mock process lists
- [ ] Vitest config for gc-config tests: `vitest.config.ts`

## Sources

### Primary (HIGH confidence)
- `docs/design.md` SS3 (Infrastructure Layer), SS5 (Human Detection), SS6 (Bootstrap) -- design spec
- `.planning/research/ARCHITECTURE.md` -- validated architecture patterns, anti-patterns, error handling
- `.planning/research/PITFALLS.md` -- domain pitfalls #1, #2, #4, #10, #13, #14, #15
- `src/loop.sh`, `src/sync.sh` -- working prototype code (Shorty-specific but pattern-correct)
- Claude Code CLI `--help` output (v2.1.81) -- verified flags empirically
- Empirical verification on Git Bash 5.2.37/MSYS2: `stat -c`, `date +%s`, `df -B1`, `tmux 3.3`, `tasklist.exe`, no `pgrep`, no `jq`

### Secondary (MEDIUM confidence)
- [Claude Code CLI Reference](https://code.claude.com/docs/en/cli-reference) -- official docs for `-p`, `--output-format`, `--dangerously-skip-permissions`
- [Claude Code Rate Limits Guide](https://www.sitepoint.com/claude-code-rate-limits-explained/) -- rate limit behavior patterns
- [Claude Code Rate Limit Fix Guide](https://blog.laozhang.ai/en/posts/claude-code-rate-limit-reached) -- error message patterns
- [Claude Code Permissions Guide](https://code.claude.com/docs/en/permissions) -- `--dangerously-skip-permissions` safety
- [Git index.lock stale fix guide](https://devtoolbox.dedyn.io/blog/git-index-lock-file-exists-fix-guide) -- cleanup patterns
- [Claude Code index.lock bug #28546](https://github.com/anthropics/claude-code/issues/28546) -- Windows-specific stale lock issue
- [Claude Code index.lock bug #11005](https://github.com/anthropics/claude-code/issues/11005) -- background git operations stale lock
- [tmux scripting guide](https://tao-of-tmux.readthedocs.io/en/latest/manuscript/10-scripting.html) -- session management patterns
- [tmux MSYS2 package](https://packages.msys2.org/packages/tmux?variant=x86_64) -- tmux 3.6.a-1 available
- [Install tmux on Git for Windows](https://dev.to/timothydjones/install-tmux-on-git-for-windows-1cf2) -- installation guide

### Tertiary (LOW confidence)
- [Cross-platform shell differences](https://tech-champion.com/programming/write-cross-platform-shell-linux-vs-macos-differences-that-break-production/) -- Linux vs macOS command differences
- [POSIX compliance guide](https://www.tutorialpedia.org/blog/making-unix-shell-scripts-posix-compliant/) -- POSIX shell compatibility
- [tmux-continuum sleep issue #126](https://github.com/tmux-plugins/tmux-continuum/issues/126) -- macOS sleep/wake CPU issue
- [Claude Code rate limit issue #27336](https://github.com/anthropics/claude-code/issues/27336) -- rate limit on Max plan
- [Claude Code rate limit issue #29579](https://github.com/anthropics/claude-code/issues/29579) -- rate limit despite low usage
- [tasklist Microsoft docs](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/tasklist) -- Windows process listing

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- all tools verified empirically on target platform (Git Bash 5.2.37)
- Architecture: HIGH -- patterns validated against design spec and working prototype
- Pitfalls: HIGH -- documented in project research, confirmed by official bug reports and community evidence
- Cross-platform compatibility: MEDIUM -- Git Bash verified, macOS needs verification during implementation
- Rate limit detection: MEDIUM -- no official exit code documentation; heuristic approach recommended

**Research date:** 2026-03-22
**Valid until:** 2026-04-22 (30 days -- stable domain, bash tooling does not change rapidly)
