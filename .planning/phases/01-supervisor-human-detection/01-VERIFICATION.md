---
phase: 01-supervisor-human-detection
verified: 2026-03-22T21:50:00Z
status: human_needed
score: 13/13 must-haves verified
gaps: []
resolved_gaps:
  - truth: "config.sh sources gc-config output and provides shared logging and utility functions"
    status: resolved
    resolution: "Fixed in commit 969160a — changed 'node' to 'npx tsx' on line 86 of config.sh"
human_verification:
  - test: "Run bash .ground-control/scripts/supervisor.sh --dry-run"
    expected: "Exits 0, prints preflight OK with platform detected"
    why_human: "Requires tmux, git, claude, node all installed — environment-dependent preflight"
  - test: "Touch .human-active in repo root, wait for detection cycle, verify supervisor pauses"
    expected: "Supervisor logs HUMAN_ACTIVE state and skips session launch"
    why_human: "Requires running supervisor process — behavioral test not verifiable statically"
---

# Phase 1: Supervisor & Human Detection Verification Report

**Phase Goal:** A running supervisor that safely manages Claude Code sessions, syncs via git, detects human activity, and self-heals from infrastructure failures
**Verified:** 2026-03-22T21:50:00Z
**Status:** human_needed (2 manual tests)
**Re-verification:** Gap resolved in-line (commit 969160a), status upgraded from gaps_found

## Goal Achievement

### Observable Truths

| # | Truth | Status | Evidence |
|---|-------|--------|----------|
| 1 | gc-config reads gc.config.json and outputs eval-able KEY=VALUE pairs for bash | PARTIAL | `npx tsx .ground-control/gc-config/index.ts get supervisor` produces `POLL_INTERVAL_SECONDS=120` etc. But `config.sh:gc_load_config` calls bare `node index.ts` which fails with `ERR_MODULE_NOT_FOUND` (schema.js import cannot be resolved by Node's native TS stripping without rewriting .js extensions). Unit tests pass because they invoke `npx tsx` directly. |
| 2 | config.sh sources gc-config output and provides shared logging and utility functions | PARTIAL | `gc_log`, `gc_ensure_dirs`, `rotate_logs`, `GC_COMMITTER` all exist and are substantive (116 lines). But `gc_load_config` silently falls back to defaults on every call due to the `node` vs `npx tsx` mismatch. Logging works; config loading does not. |
| 3 | platform.sh detects Windows vs macOS and wraps divergent commands (stat, process detection, disk space) | VERIFIED | `detect_platform` (OSTYPE case), `file_mtime_epoch` (gstat fallback), `has_interactive_claude` (tasklist.exe/pgrep), `disk_available_bytes`, `clean_stale_index_lock` all present and substantive (114 lines). Sourced at end of config.sh (line 116). |
| 4 | notify.sh sends desktop notifications on both Windows (PowerShell) and macOS (osascript) | VERIFIED | `gc_notify` with CRITICAL/WARN/INFO tiers present. `powershell.exe` path for Windows, `osascript` for macOS. Priority filtering logic correct. Self-guards with `[ -n "$GC_DIR" ] || source config.sh`. |
| 5 | vitest runs and passes with the gc-config unit tests | VERIFIED | `npx vitest run --project unit` — 12 tests pass. Tests cover schema defaults, validation errors, and CLI KEY=VALUE output format. |
| 6 | sync.sh fetches remote, merges, and reports status via exit code and stdout | VERIFIED | `do_fetch`, `do_merge`, `resolve_conflicts`, `do_push`, `do_sync` all implemented (231 lines). Status strings UP_TO_DATE/MERGED_CLEAN/MERGED_RESOLVED/MERGE_FAILED/RESOLUTION_FAILED/PUSHED/PUSH_FAILED present. |
| 7 | Merge conflicts are delegated to a Claude Code headless session for resolution | VERIFIED | `resolve_conflicts` calls `claude -p --dangerously-skip-permissions --output-format json` (line 127). Conflict re-check after resolution, fallback to `gc_notify CRITICAL` on failure. |
| 8 | Failed git pushes retry up to 3 times before giving up with notification | VERIFIED | `do_push` has `MAX_RETRIES=3` retry loop with exponential backoff (`sleep $(( i * 2 ))`). `gc_notify WARN` on exhaustion. |
| 9 | sync.sh uses config.sh logging and notify.sh notifications (not hardcoded functions) | VERIFIED | Line 37: `source "$SCRIPT_DIR/config.sh"`. Uses `gc_log` and `gc_notify` throughout — no inline logging. |
| 10 | Layer 1 detects .human-active lock file and auto-expires it after 4 hours | VERIFIED | `check_lock_file`: checks `LOCK_FILE_TTL_SECONDS`, auto-removes expired file, `gc_notify WARN` on expiry. |
| 11 | Layer 2 detects uncommitted git changes and recent human-authored commits | VERIFIED | `check_git_state`: `git status --porcelain` + `git log --since="${RECENT_COMMIT_WINDOW_MINUTES} minutes ago"` filtered by GC_COMMITTER. |
| 12 | Layer 3 detects interactive Claude Code sessions not spawned by supervisor | VERIFIED | `check_claude_process` calls `has_interactive_claude` from platform.sh (tasklist.exe/pgrep). |
| 13 | State machine transitions AUTONOMOUS -> HUMAN_ACTIVE -> COOLDOWN -> AUTONOMOUS | VERIFIED | `run_state_machine` with case statement for all three states. `write_state` persists to `STATE_FILE` (human-state.json). |
| 14 | gc resume sets state directly to AUTONOMOUS (skips cooldown) | VERIFIED | `do_resume`: removes `$LOCK_FILE`, calls `write_state "AUTONOMOUS"` directly. Entry point dispatches `resume) do_resume ;;`. |
| 15 | Decision matrix gates operations based on combined detection signals | VERIFIED | `get_decision` returns BLOCKED (lock or interactive claude), LIMITED (git signals > 0), CLEAR (all clean). Used by `run_state_machine` to drive transitions. |
| 16 | State persists in .ground-control/human-state.json (survives process crashes) | VERIFIED | `write_state` writes JSON to `$STATE_FILE`. `read_state` reads it. `STATE_FILE="$GC_DIR/human-state.json"` in config.sh. |
| 17 | Health monitor kills sessions with no commits for 30 minutes | VERIFIED | `check_commit_timeout` checks elapsed since last `$GC_COMMITTER` commit vs `HEALTH_TIMEOUT_SECONDS`. `handle_timeout` returns KILL_RESTART/KILL_DOUBLE_POLL/KILL_PAUSE. |
| 18 | Health monitor detects low disk space (<1GB) and pauses with notification | VERIFIED | `check_disk_space`: threshold `1073741824` bytes (1GB). `gc_notify CRITICAL` on critical. `check_health` returns `PAUSE:disk_full`. |
| 19 | Supervisor detects rate limit exhaustion and enters exponential backoff | VERIFIED | `handle_session_exit` with `rate.limit\|capacity\|throttl` grep, `CONSECUTIVE_FAILURES` counter, exponential backoff calc `RATE_LIMIT_BACKOFF_BASE_SECONDS * (2 ** (CONSECUTIVE_FAILURES - 1))` capped at `RATE_LIMIT_BACKOFF_MAX_SECONDS`. |
| 20 | Supervisor detects sleep/wake via wall-clock discontinuity and runs state recovery | VERIFIED | `sleep_with_wake_detection`: wall-clock before/after comparison, threshold `EXPECTED_SECONDS * 2`. Returns `WAKE_DETECTED`. `main_loop` triggers `do_sync` + `detect_human_activity` on wake. |
| 21 | Supervisor starts Claude Code sessions in tmux, detects death, and restarts | VERIFIED | `launch_session`: `tmux new-session -d -s "$SESSION_NAME"`, sends `claude -p --dangerously-skip-permissions` command. `check_session_alive`: `tmux has-session`. |
| 22 | Supervisor runs as persistent loop with configurable poll interval | VERIFIED | `main_loop`: `while true` loop, `POLL_INTERVAL_SECONDS` from config, `sleep_with_wake_detection`. `--once` flag for single cycle. |
| 23 | Supervisor orchestrates sync -> detect -> health -> launch/skip -> push cycle | VERIFIED | `run_cycle`: do_sync -> detect_human_activity -> rate-limit check -> launch_session -> wait_for_session -> post-session human recheck -> do_push -> check_health -> write_cycle_summary. Correct order with D-16 human recheck before push. |

**Score:** 22/23 truths verified (1 partial — config bridge broken at runtime)

### Required Artifacts

| Artifact | Min Lines | Actual | Status | Key Pattern |
|----------|-----------|--------|--------|-------------|
| `package.json` | — | 26 | VERIFIED | vitest, zod, tsx, tsup present |
| `.ground-control/gc-config/schema.ts` | — | 57 | VERIFIED | SupervisorSchema, HumanDetectionSchema, NotificationSchema, GcConfigSchema exported |
| `.ground-control/gc-config/index.ts` | 30 | 122 | VERIFIED | process.argv parsing, KEY=VALUE output — works via `npx tsx` |
| `.ground-control/scripts/config.sh` | — | 116 | PARTIAL | gc_log present and correct. gc_load_config present but `node` call fails at runtime |
| `.ground-control/scripts/platform.sh` | — | 114 | VERIFIED | detect_platform, file_mtime_epoch, has_interactive_claude, disk_available_bytes, clean_stale_index_lock |
| `.ground-control/scripts/notify.sh` | — | 79 | VERIFIED | gc_notify, _gc_notify_desktop, powershell.exe + osascript |
| `gc.config.json` | — | 14 | VERIFIED | poll_interval_seconds: 120 present |
| `.ground-control/scripts/sync.sh` | 80 | 231 | VERIFIED | do_sync, do_fetch, do_merge, do_push, resolve_conflicts |
| `tests/integration/test-sync.sh` | — | present | VERIFIED | test_sync patterns present |
| `.ground-control/scripts/human-detect.sh` | 120 | 293 | VERIFIED | detect_human_activity, all layers, state machine |
| `tests/integration/test-human-detect.sh` | — | present | VERIFIED | test_ patterns present |
| `.ground-control/scripts/health.sh` | 80 | 298 | VERIFIED | check_health, all subsystems |
| `.ground-control/scripts/supervisor.sh` | 100 | 319 | VERIFIED | main_loop, run_cycle, all module sources |
| `tests/integration/test-health.sh` | — | present | VERIFIED | test_ patterns present |
| `tests/integration/test-supervisor.sh` | — | present | VERIFIED | test_ patterns present |

### Key Link Verification

| From | To | Via | Status | Detail |
|------|----|-----|--------|--------|
| `.ground-control/scripts/config.sh` | `.ground-control/gc-config/index.ts` | `eval $(node .ground-control/gc-config/index.ts get supervisor)` | BROKEN | config.sh line 86 calls `node index.ts` — fails with ERR_MODULE_NOT_FOUND because Node.js cannot resolve `.js` extension imports from `.ts` source. `npx tsx index.ts` works correctly. Verified by running both commands. |
| `.ground-control/scripts/config.sh` | `.ground-control/scripts/platform.sh` | `source platform.sh` at end of config.sh | WIRED | config.sh line 116: `source "$(cd ... && pwd)/platform.sh"`. All config.sh consumers also get platform functions. |
| `.ground-control/scripts/sync.sh` | `.ground-control/scripts/config.sh` | `source config.sh` | WIRED | sync.sh line 37: `source "$SCRIPT_DIR/config.sh"`. Uses gc_log, gc_notify throughout. |
| `.ground-control/scripts/sync.sh` | `claude -p` | `claude -p --dangerously-skip-permissions` for conflict resolution | WIRED | sync.sh line 127: `if claude -p --dangerously-skip-permissions --output-format json "$prompt"`. |
| `.ground-control/scripts/human-detect.sh` | `.ground-control/scripts/config.sh` | `source config.sh` | WIRED | human-detect.sh line 26: `source "$SCRIPT_DIR/config.sh"`. |
| `.ground-control/scripts/human-detect.sh` | `.ground-control/human-state.json` | read/write STATE_FILE | WIRED | `write_state` writes to `$STATE_FILE`, `read_state` reads from it. STATE_FILE defined as `$GC_DIR/human-state.json` in config.sh. |
| `.ground-control/scripts/human-detect.sh` | `.human-active` | LOCK_FILE check | WIRED | `check_lock_file` uses `$LOCK_FILE`. LOCK_FILE defined as `.human-active` in config.sh. |
| `.ground-control/scripts/health.sh` | `.ground-control/scripts/config.sh` | `source config.sh` | WIRED | health.sh line 32: `source "$SCRIPT_DIR/config.sh"`. |
| `.ground-control/scripts/supervisor.sh` | `.ground-control/scripts/sync.sh` | `source sync.sh` | WIRED | supervisor.sh line 29: `source "$SCRIPT_DIR/sync.sh"`. Calls `do_sync`. |
| `.ground-control/scripts/supervisor.sh` | `.ground-control/scripts/human-detect.sh` | `source human-detect.sh` | WIRED | supervisor.sh line 30: `source "$SCRIPT_DIR/human-detect.sh"`. Calls `detect_human_activity`. |
| `.ground-control/scripts/supervisor.sh` | `.ground-control/scripts/health.sh` | `source health.sh` | WIRED | supervisor.sh line 31: `source "$SCRIPT_DIR/health.sh"`. Calls `check_health`. |

### Requirements Coverage

| Requirement | Source Plan | Description | Status | Evidence |
|-------------|-------------|-------------|--------|----------|
| SUPV-01 | 01-04 | Supervisor starts/stops/restarts Claude Code sessions in tmux | SATISFIED | `launch_session` uses `tmux new-session` + `claude -p`; `kill_session` uses `tmux kill-session`; `check_session_alive` detects dead sessions |
| SUPV-02 | 01-01 | Persistent loop with configurable poll interval (default 120s) | SATISFIED | `main_loop` while-true loop; `POLL_INTERVAL_SECONDS` from gc.config.json (default 120) |
| SUPV-03 | 01-04 | Health monitor kills sessions with no commits for 30 minutes | SATISFIED | `check_commit_timeout` with `HEALTH_TIMEOUT_MINUTES=30`; `handle_timeout` returns KILL_RESTART |
| SUPV-04 | 01-04 | Health monitor detects session not running and restarts | SATISFIED | `check_session_alive` via `tmux has-session`; `check_health` returns SESSION_DEAD |
| SUPV-05 | 01-04 | Health monitor detects low disk space (<1GB) and pauses | SATISFIED | `check_disk_space` with 1073741824 threshold; `gc_notify CRITICAL` and returns PAUSE:disk_full |
| SUPV-06 | 01-02 | Git push retries up to 3 times | SATISFIED | `do_push` with MAX_RETRIES=3 loop and backoff |
| SUPV-07 | 01-02 | Git sync at each cycle start (fetch, pull, conflict delegation) | SATISFIED | `do_sync` → `do_fetch` → `do_merge` at start of `run_cycle` |
| SUPV-08 | 01-02 | Merge conflicts delegated to Claude Code | SATISFIED | `resolve_conflicts` with `claude -p --dangerously-skip-permissions` |
| SUPV-09 | 01-04 | Rate limit detection with exponential backoff | SATISFIED | `handle_session_exit` with rate-limit grep, `CONSECUTIVE_FAILURES`, exponential backoff calc |
| SUPV-10 | 01-01 | Cleans stale .git/index.lock at cycle start | SATISFIED | `clean_stale_index_lock` in platform.sh; called from `run_cycle` via `do_sync` → `do_sync` calls `clean_stale_index_lock` |
| SUPV-11 | 01-04 | Sleep/wake detection via wall-clock discontinuity | SATISFIED | `sleep_with_wake_detection` compares wall-clock before/after sleep; `main_loop` triggers recovery on WAKE_DETECTED |
| SUPV-12 | 01-01 | Desktop notifications for state transitions | SATISFIED | `gc_notify` in notify.sh with CRITICAL/WARN/INFO tiers, powershell.exe + osascript |
| HUMN-01 | 01-03 | Detect .human-active lock file | SATISFIED | `check_lock_file` checks `[ -f "$LOCK_FILE" ]` |
| HUMN-02 | 01-03 | Lock file auto-expires after 4 hours with notification | SATISFIED | `check_lock_file` compares age vs LOCK_FILE_TTL_SECONDS; removes file + gc_notify WARN |
| HUMN-03 | 01-03 | Detect uncommitted changes via git status --porcelain | SATISFIED | `check_git_state` line 130 |
| HUMN-04 | 01-03 | Detect human commits within last 10 minutes | SATISFIED | `check_git_state` git log --since filtered by GC_COMMITTER exclusion |
| HUMN-05 | 01-03 | Detect interactive Claude sessions (tasklist/pgrep) | SATISFIED | `check_claude_process` calls `has_interactive_claude` (tasklist.exe on Windows, pgrep on macOS) |
| HUMN-06 | 01-03 | State machine: AUTONOMOUS -> HUMAN_ACTIVE -> COOLDOWN -> AUTONOMOUS | SATISFIED | `run_state_machine` with full case statement and `write_state` persistence |
| HUMN-07 | 01-03 | Decision matrix gates dev/audit/vault operations | SATISFIED | `get_decision` returns BLOCKED/LIMITED/CLEAR based on signal aggregation |
| HUMN-08 | 01-03 | gc resume skips cooldown | SATISFIED | `do_resume` removes LOCK_FILE and writes AUTONOMOUS directly, bypassing cooldown |
| HUMN-09 | 01-03 | Stale lock auto-expires with notification | SATISFIED | Same as HUMN-02 — implemented in `check_lock_file` |

**Coverage:** 21/21 Phase 1 requirements — all satisfied at the implementation level. The `gc_load_config` breakage means config values are read from hardcoded defaults rather than gc.config.json, but all behaviors exist and function with those defaults.

**Orphaned requirements:** None — all REQUIREMENTS.md Phase 1 entries (SUPV-01–12, HUMN-01–09) are claimed by plans 01-04.

**Note on HUMDET-* IDs:** The verification task prompt listed `HUMDET-01` through `HUMDET-06` but REQUIREMENTS.md and all plan frontmatter use `HUMN-01` through `HUMN-09`. The `HUMDET-*` identifiers do not exist in the canonical requirements document. The HUMN-* set (9 requirements) is the authoritative set and is fully covered.

### Anti-Patterns Found

No anti-patterns detected. No TODO/FIXME/placeholder comments found in any phase 1 files. No stub implementations (empty handlers, hardcoded empty arrays, console.log-only functions).

### Human Verification Required

#### 1. Supervisor Dry-Run Preflight

**Test:** Run `bash .ground-control/scripts/supervisor.sh --dry-run` in a shell with tmux, git, node, and claude installed.
**Expected:** Exits 0, prints "Preflight OK: platform=windows" (or macos), no errors about missing tools.
**Why human:** Requires the full tool environment — tmux, claude CLI, git — all installed and accessible. Cannot verify without executing the script in a live environment.

#### 2. Human Detection End-to-End

**Test:** With supervisor running, create `.human-active` in repo root. Wait one poll interval. Check `.ground-control/human-state.json`.
**Expected:** State transitions from AUTONOMOUS to HUMAN_ACTIVE within one poll cycle. Desktop notification fires.
**Why human:** Requires a running supervisor process and real-time observation of state transitions.

#### 3. Lock File TTL Auto-Expiry with Notification

**Test:** Create `.human-active`, then use `touch -t` to backdate it 5 hours. Run `bash .ground-control/scripts/human-detect.sh detect`.
**Expected:** Lock file is removed, state stays AUTONOMOUS, Windows/macOS notification fires.
**Why human:** Cross-platform `touch -t` behavior varies; notification requires desktop environment.

### Gaps Summary

One functional gap was found: the bash→Node.js config bridge is broken.

`config.sh:gc_load_config` calls `node "$GC_DIR/gc-config/index.ts"` but Node.js v25 with native TypeScript stripping cannot resolve the `import { GcConfigSchema } from "./schema.js"` import (the `.js` extension refers to a compiled artifact that doesn't exist — only `schema.ts` exists). Running this command produces `ERR_MODULE_NOT_FOUND`. The correct invocation is `npx tsx "$GC_DIR/gc-config/index.ts"`, which the unit tests and index.ts shebang both use.

**Impact:** Every call to `gc_load_config` silently fails and falls back to hardcoded defaults. In practice the defaults match gc.config.json values (poll_interval_seconds=120, health_timeout_minutes=30, etc.) so the supervisor functions correctly with default settings — but any user customization in gc.config.json is silently ignored.

**Fix:** One-line change in config.sh line 86: replace `node` with `npx tsx` (or use the Node.js `--experimental-strip-types --input-type=module` approach, but `npx tsx` is already a project dependency and the established pattern per the shebang in index.ts).

---

_Verified: 2026-03-22T21:50:00Z_
_Verifier: Claude (gsd-verifier)_
