# Architecture Patterns

**Domain:** Autonomous multi-platform development orchestration
**Researched:** 2026-03-22
**Confidence:** HIGH (design spec validated against established patterns)

## Recommended Architecture

Ground Control uses a **three-layer hybrid architecture** where each layer has strict responsibility boundaries. The design follows the **Ralph Loop pattern** — state lives on disk (STATE.md, config files, lock files), each Claude Code session reads state, executes one phase, writes results back, and exits. Git is the sole inter-device communication channel, acting as a **declarative exchange medium** (similar to the GITER pattern from distributed systems research).

```
┌─ Per-Device Instance ─────────────────────────────────────────────┐
│                                                                    │
│  ┌─ Infrastructure Layer (bash) ────────────────────────────────┐ │
│  │                                                               │ │
│  │  supervisor.sh ──→ Watchdog Loop (poll/check/kill/restart)   │ │
│  │       │                                                       │ │
│  │       ├── sync.sh ────→ git fetch/merge/push                 │ │
│  │       ├── human-detect.sh → 3-layer activity detection       │ │
│  │       ├── lock-manager.sh → shared code lock protocol        │ │
│  │       └── health.sh ──→ timeout/disk/process monitoring      │ │
│  │                                                               │ │
│  └───────────────────────────────────────────────────────────────┘ │
│       │ INTERFACE: prompt injection ↓ | exit code + files ↑       │
│  ┌─ Intelligence Layer (Claude Code) ───────────────────────────┐ │
│  │                                                               │ │
│  │  Team Lead (Claude Code session in tmux)                     │ │
│  │       │                                                       │ │
│  │       ├── Developer (teammate) → GSD phase execution         │ │
│  │       ├── Auditor (teammate) → cross-platform review         │ │
│  │       └── Researcher (teammate) → vault management           │ │
│  │                                                               │ │
│  └───────────────────────────────────────────────────────────────┘ │
│       │ INTERFACE: file read/write to .knowledge/                 │
│  ┌─ Knowledge Layer (.knowledge/) ──────────────────────────────┐ │
│  │                                                               │ │
│  │  patterns/ hypotheses/ decisions/ retrospectives/ _meta/     │ │
│  │  (Obsidian-compatible, wikilinks, YAML frontmatter)          │ │
│  │                                                               │ │
│  └───────────────────────────────────────────────────────────────┘ │
│                                                                    │
└────────────────────────────────────────────────────────────────────┘
         │                                    │
         └──── GitHub (git + Issues + CI) ────┘
              master, dev/{platform}, PRs
```

Both devices mirror this architecture identically. Platform is auto-detected; all behavior is parameterized by `gc.config.json`.

### Component Boundaries

| Component | Layer | Responsibility | Communicates With | Never Does |
|-----------|-------|---------------|-------------------|------------|
| `supervisor.sh` | Infrastructure | Lifecycle loop: sync → detect → launch → housekeep → sleep | sync.sh, human-detect.sh, Claude Code (via prompt) | Make intelligent decisions, parse code, resolve conflicts |
| `sync.sh` | Infrastructure | Git fetch/merge/push, conflict detection | supervisor.sh (called by), git remote | Resolve merge conflicts (delegates to Claude Code) |
| `human-detect.sh` | Infrastructure | 3-layer activity detection, state machine transitions | supervisor.sh (returns status), lock files, git, process list | Decide what to do about human activity (supervisor decides) |
| `lock-manager.sh` | Infrastructure | Shared code lock acquire/release/expire/check | supervisor.sh, `.planning/shared-lock.json` | Decide whether to lock (Claude Code decides when to request) |
| `health.sh` | Infrastructure | Timeout detection, disk space, process health | supervisor.sh (returns health status) | Kill processes directly (reports to supervisor) |
| Team Lead | Intelligence | Read state, prioritize work, spawn teammates, update STATE.md | STATE.md, ROADMAP.md, teammates (via agent teams API) | Run indefinitely (one phase, then exit) |
| Developer | Intelligence | Execute GSD phase, write code, commit | Team Lead (task assignment), platform code, shared code (with lock) | Modify other platform's code, skip lock protocol |
| Auditor | Intelligence | Review other platform's changes, create Issues | Team Lead (spawned by), `gh` CLI, other platform's code | Modify any code (read-only) |
| Researcher | Intelligence | Update vault entries, run health checks | Team Lead (spawned by), `.knowledge/` directory | Modify code outside `.knowledge/` |
| Knowledge Vault | Knowledge | Store patterns, hypotheses, decisions, retrospectives | Researcher (maintained by), all teammates (read by) | N/A (passive data store) |

### Data Flow

```
                    ┌─────────────────────────────────────┐
                    │         SUPERVISOR CYCLE             │
                    │                                      │
  ┌─────────┐      │  1. git fetch + merge (sync.sh)      │
  │  GitHub  │◄────►│  2. human-detect.sh → state machine  │
  │  Remote  │      │  3. IF clear: launch Claude Code     │
  │          │      │  4. Wait for session exit             │
  └─────────┘      │  5. git push + PR (if changes)        │
                    │  6. Log cycle, sleep, repeat           │
                    └──────────────┬────────────────────────┘
                                   │
                    ┌──────────────▼────────────────────────┐
                    │       CLAUDE CODE SESSION              │
                    │                                        │
                    │  1. Read STATE.md → current position   │
                    │  2. Read ROADMAP.md → next work        │
                    │  3. Check Issues (gh issue list)       │
                    │  4. Spawn teammates:                   │
                    │     ├── Developer → execute phase      │
                    │     ├── Auditor → review other platform│
                    │     └── Researcher → update vault      │
                    │  5. Wait for teammates to complete     │
                    │  6. Update STATE.md                    │
                    │  7. Exit (code 0 = success)            │
                    └───────────────────────────────────────┘
```

**Data flow direction is strictly top-down for control, bottom-up for state:**

| Direction | Mechanism | Examples |
|-----------|-----------|---------|
| Supervisor → Claude Code | Prompt injection (stdin) | Team lead prompt with platform, project, state file paths |
| Claude Code → Supervisor | Exit code + file mutations | Exit 0 (success), Exit 1 (error), BLOCKER.md (blocked) |
| Claude Code → Claude Code | Agent Teams API (SendMessage, tasks) | Team lead spawns Developer with task description |
| Device → Device | Git push/pull (async) | STATE.md changes, code commits, lock file updates |
| Any → Knowledge | File write to `.knowledge/` | Pattern entries, retrospectives, health metrics |

## Patterns to Follow

### Pattern 1: Watchdog Supervisor Loop

**What:** The supervisor runs an infinite loop that polls, checks health, and manages Claude Code session lifecycle. It never makes intelligent decisions — it only manages processes.

**When:** Always. This is the core infrastructure pattern.

**Why this pattern:** Watchdog loops are battle-tested in production systems (systemd, supervisord, monit). They're simple, predictable, and recoverable. A bash watchdog can't get "confused" — it either sees a process or doesn't, sees a file or doesn't, sees a timeout or doesn't.

```bash
#!/usr/bin/env bash
# supervisor.sh — Thin lifecycle manager

readonly CONFIG="gc.config.json"
readonly POLL_INTERVAL=$(jq -r '.poll_interval_seconds // 120' "$CONFIG")
readonly HEALTH_TIMEOUT=$(jq -r '.session.health_timeout_minutes // 30' "$CONFIG")

main() {
    log "Ground Control supervisor starting for platform: $(detect_platform)"

    while true; do
        # Phase 1: Sync
        ./sync.sh || { log "WARN: sync failed, continuing with local state"; }

        # Phase 2: Human detection
        local human_state
        human_state=$(./human-detect.sh)

        case "$human_state" in
            AUTONOMOUS)
                run_full_cycle
                ;;
            HUMAN_ACTIVE|COOLDOWN)
                run_safe_mode  # audit + sync only
                ;;
            BLOCKED)
                log "Blocked by human activity, skipping cycle"
                ;;
        esac

        # Phase 3: Housekeeping
        cleanup_stale_locks
        rotate_logs

        sleep "$POLL_INTERVAL"
    done
}

run_full_cycle() {
    local session_pid start_time

    # Launch Claude Code with team lead prompt
    launch_claude_session &
    session_pid=$!
    start_time=$(date +%s)

    # Health monitoring loop
    while kill -0 "$session_pid" 2>/dev/null; do
        local elapsed=$(( $(date +%s) - start_time ))
        local last_commit_age=$(get_last_commit_age)

        if (( last_commit_age > HEALTH_TIMEOUT * 60 )); then
            log "WARN: No commits for ${HEALTH_TIMEOUT}m, killing session"
            kill "$session_pid"
            wait "$session_pid" 2>/dev/null
            break
        fi

        sleep 30
    done

    # Post-session: push and PR
    local exit_code=$?
    if [ $exit_code -eq 0 ]; then
        ./sync.sh --push
    else
        log "Session exited with code $exit_code"
        [ -f ".planning/BLOCKER.md" ] && notify "Session blocked, see BLOCKER.md"
    fi
}
```

### Pattern 2: Prompt-Injection Interface (Bash → Claude Code)

**What:** The supervisor communicates with Claude Code exclusively through the initial prompt. No stdin interaction, no mid-session control. The prompt contains everything the session needs: platform identity, file paths to read, rules to follow, and exit conditions.

**When:** Every time the supervisor launches a Claude Code session.

**Why this pattern:** Claude Code sessions are stateless from the supervisor's perspective. The prompt IS the interface contract. This makes the boundary clean and testable — you can validate the prompt template without running Claude Code.

```bash
launch_claude_session() {
    local platform=$(detect_platform)
    local project=$(jq -r '.project' "$CONFIG")

    local prompt
    prompt=$(cat <<PROMPT
You are the ${platform} team lead for ${project}.

Read these files:
- .planning/STATE.md (current position)
- .planning/ROADMAP.md (what to work on next)
- ./CLAUDE.md (project conventions)
- .ground-control/protocol.md (coordination rules)

Check for open GitHub Issues labeled platform:${platform}.

Execute ONE phase:
1. If P0/P1 issues exist → fix them first (spawn Developer teammate)
2. If no urgent issues → run next GSD phase (spawn Developer teammate)
3. Spawn Auditor teammate to review other platform's recent changes
4. Spawn Researcher teammate to update knowledge vault

When all teammates complete, commit results, update STATE.md, and EXIT.
Do NOT continue to the next phase — the supervisor handles session rotation.

If blocked, write blocker to .planning/BLOCKER.md and EXIT.
PROMPT
    )

    claude --dangerously-skip-permissions -p "$prompt"
}
```

### Pattern 3: File-Based State Machine (Human Detection)

**What:** Human activity detection uses a 4-state machine persisted to a file. State transitions are driven by three detection layers (lock file, git state, process detection). The state file is the single source of truth.

**When:** At the start of every supervisor cycle, before launching any Claude Code session.

**Why this pattern:** File-based state machines are crash-recoverable. If the supervisor process dies mid-cycle, the state file reflects the last valid state. No in-memory state to lose.

```bash
# .ground-control/human-state.json
# {
#   "state": "AUTONOMOUS",
#   "entered_at": "2026-03-22T10:00:00Z",
#   "cooldown_start": null,
#   "last_signal": null
# }

check_human_activity() {
    local signals=0

    # Layer 1: Lock file
    [ -f ".human-active" ] && ((signals++))

    # Layer 2: Git state
    [ -n "$(git status --porcelain 2>/dev/null)" ] && ((signals++))
    has_recent_human_commits && ((signals++))

    # Layer 3: Process detection (platform-specific)
    has_interactive_claude && ((signals++))

    echo "$signals"
}

transition_state() {
    local current_state=$(jq -r '.state' .ground-control/human-state.json)
    local signal_count=$(check_human_activity)

    case "${current_state}:${signal_count}" in
        AUTONOMOUS:0)     echo "AUTONOMOUS" ;;
        AUTONOMOUS:*)     write_state "HUMAN_ACTIVE"; echo "HUMAN_ACTIVE" ;;
        HUMAN_ACTIVE:0)   write_state "COOLDOWN" "$(date -u +%FT%TZ)"; echo "COOLDOWN" ;;
        HUMAN_ACTIVE:*)   echo "HUMAN_ACTIVE" ;;
        COOLDOWN:0)
            local cooldown_start=$(jq -r '.cooldown_start' .ground-control/human-state.json)
            if cooldown_elapsed "$cooldown_start" 300; then
                write_state "AUTONOMOUS"
                notify "Autonomous mode resumed"
                echo "AUTONOMOUS"
            else
                echo "COOLDOWN"
            fi
            ;;
        COOLDOWN:*)       write_state "HUMAN_ACTIVE"; echo "HUMAN_ACTIVE" ;;
    esac
}
```

### Pattern 4: Git-as-Coordination-Bus

**What:** Git is the sole inter-device communication channel. All coordination happens through committed files: STATE.md, shared-lock.json, device manifests, knowledge entries. There is no direct device-to-device communication.

**When:** Every cross-device interaction.

**Why this pattern:** This mirrors the **GITER declarative exchange model** — each device acts as both a producer and consumer of git-committed state files. The git history provides a complete audit trail. Push failures are naturally retryable. Merge conflicts in coordination files are detectable and resolvable. No additional infrastructure required.

**Critical constraint:** Coordination files must be designed for **merge-friendliness**. JSON files with platform-scoped keys merge cleanly. Append-only logs avoid conflicts. STATE.md should use platform-specific sections to minimize merge conflicts.

```
Device A writes:                    Device B reads:
  .planning/STATE.md (windows)   →   git pull → sees windows state
  .planning/shared-lock.json     →   git pull → sees lock status
  .ground-control/devices/       →   git pull → sees device manifest
  .knowledge/patterns/           →   git pull → sees new patterns
```

### Pattern 5: One-Phase-Per-Session (Context Isolation)

**What:** Each Claude Code session executes exactly ONE GSD phase, then exits. The supervisor launches a new session for the next phase. STATE.md provides continuity between sessions.

**When:** Always. This is a core design principle.

**Why this pattern:** Claude Code context windows are finite (200K-1M tokens). Running multiple phases in a single session risks context contamination — earlier phase artifacts pollute the working memory for later phases. The one-phase-per-session pattern ensures each phase starts with a clean context, reading only what it needs from STATE.md. This is the same principle as the **Ralph Loop** — each iteration is stateless, disk is the memory.

**STATE.md as continuity contract:**
```markdown
## Current Position
- **Phase:** 2.3 (Lock Protocol Implementation)
- **Status:** In Progress
- **Platform:** windows
- **Last Action:** Implemented lock acquire/release functions
- **Next Action:** Add TTL expiration and self-healing
- **Blockers:** None

## Recent History
- Phase 2.2: Team lead protocol — COMPLETE (2026-03-22)
- Phase 2.1: Agent spawning — COMPLETE (2026-03-21)
```

## Anti-Patterns to Avoid

### Anti-Pattern 1: Smart Bash
**What:** Putting decision logic, code analysis, or conflict resolution in bash scripts.
**Why bad:** Bash is brittle for complex logic, hard to test, and impossible to maintain at scale. Every "smart" bash addition creates a maintenance burden that compounds.
**Instead:** Bash checks conditions and reports. Claude Code makes decisions. Example: bash detects a merge conflict (file list), but Claude Code resolves it (understanding code semantics).

### Anti-Pattern 2: Long-Running Claude Sessions
**What:** Keeping a single Claude Code session alive across multiple phases or indefinitely.
**Why bad:** Context window fills up, performance degrades, token costs increase, and crash recovery requires replaying the entire conversation. The session becomes a single point of failure.
**Instead:** One phase per session. STATE.md provides continuity. Session crash = restart from last committed state (no work lost beyond current phase).

### Anti-Pattern 3: In-Memory Coordination State
**What:** Storing lock status, human detection state, or device manifests in bash variables or process memory.
**Why bad:** Process crash = state loss. No audit trail. No cross-device visibility. Race conditions between concurrent reads.
**Instead:** All coordination state in git-tracked files with defined schemas. Git push = state broadcast. Git pull = state read.

### Anti-Pattern 4: Direct Device Communication
**What:** Using network sockets, shared databases, or messaging services between devices.
**Why bad:** Adds infrastructure cost (violates $0 constraint), requires both devices online simultaneously, creates availability dependencies, and complicates error handling.
**Instead:** Git-only coordination. Async by design. Devices can be offline for hours and catch up on next sync.

### Anti-Pattern 5: Monolithic Lock File
**What:** Using a single lock file for all shared code, or using OS-level file locks (flock).
**Why bad:** OS file locks don't survive git push/pull. A single lock creates unnecessary contention. No visibility into what's locked or why.
**Instead:** JSON-structured lock file (`shared-lock.json`) committed to git, with owner, TTL, file list, and reason. Self-healing via TTL expiration.

## Interface Contracts

### Contract 1: Supervisor → Claude Code (Launch Interface)

```
INPUT:  Prompt string (team lead protocol)
        - Contains: platform, project name, file paths, rules, exit conditions
        - Delivered via: claude -p "$prompt" (or claude --dangerously-skip-permissions -p "$prompt")
        - Format: Plain text with structured sections

OUTPUT: Exit code
        - 0 = phase completed successfully
        - 1 = error (check logs)
        - File mutations:
          - .planning/STATE.md (updated with phase results)
          - .planning/BLOCKER.md (created if blocked)
          - Code changes (committed to git)
          - .knowledge/ entries (if Researcher ran)
```

### Contract 2: Team Lead → Teammates (Agent Teams Interface)

```
SPAWN:  Agent tool with subagent_type, prompt, mode
        - Developer: mode=bypassPermissions, full GSD context in prompt
        - Auditor: read-only scope, diff analysis prompt
        - Researcher: scope limited to .knowledge/

COMMUNICATE: SendMessage tool
        - Task assignments via TaskCreate
        - Status via TaskUpdate
        - Direct messages for coordination

COMPLETE: Teammate exits → team lead receives result
        - Team lead aggregates results
        - Updates STATE.md with combined outcomes
        - Commits all changes atomically
```

### Contract 3: Lock Protocol Interface

```
ACQUIRE:
  Input:  platform (string), files (string[]), reason (string)
  Check:  Read .planning/shared-lock.json
  If free: Write lock with owner=platform, ttl=15min, commit + push
  If held: Return BUSY (caller skips shared code work)
  If stale: Expire lock, then acquire

RELEASE:
  Input:  platform (string)
  Check:  Verify owner matches
  Action: Delete lock content, commit + push

RACE RESOLUTION:
  Both devices claim simultaneously → second git push fails
  Second device: pull, see lock held by other, back off
  Natural git conflict = natural lock arbitration
```

### Contract 4: Device Manifest Interface

```
WRITE (during gc init):
  Path: .ground-control/devices/{platform}.json
  Schema: { platform, hostname, initialized, gc_version, dev_branch, status }
  Action: Commit + push to master

READ (every supervisor cycle):
  Path: .ground-control/devices/*.json
  Logic: Count manifests with status=ready
    0-1 manifests → Solo mode
    1 ready + this device not ready → Pending
    2+ ready → Collaborative mode

MODE EFFECTS:
  Solo: Skip audit, skip lock protocol, dev + vault only
  Collaborative: Full cycle — dev + audit + sync + lock + vault
```

## Error Handling Strategy Per Layer

### Infrastructure Layer: Catch and Retry, or Kill and Restart

| Error | Strategy | Max Retries | Escalation |
|-------|----------|-------------|------------|
| Git fetch fails | Retry with exponential backoff | 3 | Log warning, continue with local state |
| Git push fails | Retry with backoff | 3 | Continue locally, push next cycle |
| Git merge conflict | Delegate to Claude Code (short session) | 1 | Abort merge, retry next cycle |
| Claude Code session hangs | Kill after health timeout (30min) | N/A | Restart new session |
| Claude Code crashes | Log exit code, restart new session | 3 per hour | Pause supervisor, notify human |
| Disk space low | Notify, pause development | N/A | Human intervention required |
| Lock file stale | Auto-expire based on TTL | N/A | Self-healing, no escalation |

**Key principle:** Infrastructure errors are transient and retryable. The supervisor never gives up permanently — it logs, retries, and continues. Only persistent failures (3+ crashes/hour) trigger human notification.

### Intelligence Layer: Catch and Write Blocker, or Graceful Exit

| Error | Strategy | Recovery |
|-------|----------|----------|
| STATE.md missing/corrupt | Create fresh STATE.md from ROADMAP.md | Session self-heals |
| ROADMAP.md missing | Write BLOCKER.md, exit with code 1 | Supervisor notifies human |
| GSD phase fails | Developer writes failure to STATE.md, exits | Next session retries or skips |
| Teammate crashes | Team lead logs failure, continues with remaining teammates | Partial phase completion is acceptable |
| Lock acquisition fails | Skip shared code changes, do platform-only work | Try again next cycle |
| GitHub Issue creation fails | Log locally, retry via Researcher next cycle | Non-blocking |
| Cross-audit finds critical bug | Create P0 Issue, let priority routing handle it | Next cycle fixes it first |

**Key principle:** Intelligence layer failures produce state artifacts (BLOCKER.md, STATE.md updates, GitHub Issues). Nothing is lost silently. The next session reads these artifacts and responds appropriately.

### Knowledge Layer: Catch and Defer

| Error | Strategy | Recovery |
|-------|----------|----------|
| Vault entry malformed | Researcher flags it, continues | Self-healing on next vault health check |
| Vault health check fails | Log to _meta/health.md | Researcher addresses next cycle |
| Obsidian symlink broken | Log warning, vault continues in-repo | gc init --relink to fix |
| _meta/index.md stale | Researcher regenerates it | Non-blocking |

**Key principle:** Knowledge layer errors are never blocking. The vault is a value-add, not a dependency. Development continues even if the vault is completely broken.

### Error Propagation Rules

```
Infrastructure errors  → NEVER propagate to Intelligence layer
                          (supervisor handles internally)

Intelligence errors    → Propagate via FILE MUTATIONS only
                          (BLOCKER.md, STATE.md, exit code)
                          NEVER via stdout/stderr parsing

Knowledge errors       → NEVER propagate anywhere
                          (self-contained, self-healing)

Cross-device errors    → Propagate via GIT only
                          (push failure = retry, conflict = delegate)
```

## Build Order & Module Structure

### Optimal Build Sequence

The 6-phase structure from the design spec is architecturally sound. Here's the validated build order with dependency rationale:

```
Phase 1: Infrastructure Foundation
├── supervisor.sh (watchdog loop skeleton)
├── sync.sh (git fetch/merge/push)
├── human-detect.sh (3-layer detection + state machine)
├── health.sh (timeout + disk + process monitoring)
├── gc.config.json (configuration schema)
└── .ground-control/ directory structure
    Dependencies: None (foundational)
    Testable without: Claude Code (use mock sessions)
    Delivers: Working supervisor that can launch/kill/restart processes

Phase 2: Intelligence Core
├── Team lead prompt template (.ground-control/protocol.md)
├── Developer teammate prompt + GSD integration
├── Auditor teammate prompt (read-only cross-platform review)
├── Researcher teammate prompt (.knowledge/ management)
├── STATE.md schema and lifecycle
├── Skills package (/gc:status, /gc:pause, /gc:resume)
└── Device manifest protocol (.ground-control/devices/)
    Dependencies: Phase 1 (supervisor must launch sessions)
    Testable with: Phase 1 supervisor running locally
    Delivers: Single-device autonomous development loop

Phase 3: Multi-Device Coordination
├── lock-manager.sh (shared code lock protocol)
├── shared-lock.json schema and lifecycle
├── Cross-audit workflow (Auditor reviews other platform)
├── Collaborative mode activation (multi-manifest detection)
├── Conflict delegation (supervisor → Claude Code merge sessions)
└── Platform-scoped branching (dev/{platform} workflow)
    Dependencies: Phase 2 (team lead must spawn Auditor)
    Testable with: Two tmux sessions simulating both devices
    Delivers: Two-device collaborative development

    *** DOGFOODING CHECKPOINT ***
    After Phase 3, Ground Control can manage its own Phase 4-6 development

Phase 4: Knowledge System (parallelizable with Phase 3 partially)
├── .knowledge/ directory structure and seed files
├── Entry schema (YAML frontmatter + markdown body)
├── Researcher teammate full implementation
├── Self-optimization lifecycle (active → validated → flagged → archived)
├── Vault health checks (_meta/health.md)
├── Obsidian integration (symlink, .obsidian/ config, wikilinks)
└── Obsidian cloud sync auto-detection
    Dependencies: Phase 2 (Researcher teammate must exist)
    Partially parallelizable with Phase 3 (no lock dependency)
    Delivers: Self-maintaining knowledge base

Phase 5: Feedback & Issue Resolution
├── GitHub Issue templates (.github/ISSUE_TEMPLATE/)
├── Feedback SDK (@ground-control/feedback) — TypeScript
├── Crash report handler (gc-feedback crate) — Rust
├── Autonomous triage agent (severity/platform/component labeling)
├── Priority routing (P0-P3 interrupt/queue behavior)
└── Resolution flow (reproduce → diagnose → fix → test → close → learn)
    Dependencies: Phase 3 (lock protocol for shared code fixes)
    Delivers: Complete feedback loop from user to fix to knowledge

Phase 6: CLI & Packaging
├── gc CLI tool (Node.js/TypeScript)
├── gc init scaffolding (generates all config/structure)
├── Auto-detection (platform, main branch, Obsidian vault)
├── GitHub labels setup (platform:*, audit, severity:*)
├── gc.config.json generation with smart defaults
└── npm packaging (@ground-control/cli)
    Dependencies: All above (must scaffold everything)
    Delivers: One-command project import
```

### Module Dependency Graph

```
Phase 1 ──────► Phase 2 ──────► Phase 3 ──► Phase 5
                   │                │
                   │                └──► (dogfood checkpoint)
                   │
                   └──────► Phase 4 (partially parallel with 3)
                                    │
                   All ────────────►Phase 6
```

### Critical Path

**Phase 1 → Phase 2 → Phase 3** is the critical path. These must be sequential and each must be solid before the next begins. Phase 4 can start as soon as Phase 2 is complete (the Researcher teammate exists), even if Phase 3 isn't done yet.

### File Structure at Completion

```
project-root/
├── .ground-control/
│   ├── supervisor.sh          # Phase 1
│   ├── sync.sh                # Phase 1
│   ├── human-detect.sh        # Phase 1
│   ├── health.sh              # Phase 1
│   ├── lock-manager.sh        # Phase 3
│   ├── protocol.md            # Phase 2 (team lead prompt template)
│   ├── human-state.json       # Phase 1 (runtime, gitignored)
│   └── devices/
│       └── {platform}.json    # Phase 2 (device manifests)
├── .knowledge/                # Phase 4
│   ├── patterns/
│   ├── hypotheses/
│   ├── decisions/
│   ├── retrospectives/
│   ├── experiments/
│   └── _meta/
│       ├── schema.md
│       ├── index.md
│       └── health.md
├── .github/
│   ├── workflows/ci.yml       # Phase 3+
│   ├── ISSUE_TEMPLATE/        # Phase 5
│   └── pull_request_template.md
├── .planning/
│   ├── STATE.md               # Phase 2 (runtime state)
│   ├── ROADMAP.md             # Phase 2 (work plan)
│   ├── BLOCKER.md             # Phase 2 (created when blocked)
│   └── shared-lock.json       # Phase 3 (lock protocol)
├── packages/
│   ├── cli/                   # Phase 6 (gc CLI)
│   └── feedback/              # Phase 5 (feedback SDK)
├── gc.config.json             # Phase 1 (central config)
├── .human-active              # Phase 1 (lock file, gitignored)
└── CLAUDE.md                  # Phase 2 (project conventions)
```

## Scalability Considerations

| Concern | 1 Device (Solo) | 2 Devices (Collaborative) | N Devices (Future) |
|---------|-----------------|---------------------------|---------------------|
| Lock contention | No locks needed | Binary lock (one holder) | Priority queue or round-robin |
| Audit scope | Self-audit only | Each audits the other | Each audits N-1 others (parallelizable) |
| Merge conflicts | None (single writer) | Rare (platform isolation) | Increase with N; may need merge coordinator |
| Git push races | None | Occasional (retry handles) | Frequent; may need push queue or rebase strategy |
| STATE.md conflicts | None | Platform-scoped sections | Needs per-platform STATE files |
| Knowledge vault | Single contributor | Two contributors, occasional conflicts | Needs entry-level locking or merge strategy |
| Config complexity | Minimal | Moderate (lock + audit config) | Significant (N-way coordination rules) |

**Recommendation for N>2:** When scaling beyond 2 devices, consider splitting STATE.md into per-platform files (`.planning/state/{platform}.md`) and introducing a lightweight push queue (claim a push slot via lock file before pushing). The current architecture supports this evolution without structural changes.

## Sources

- Design spec: `docs/design.md` (primary source, HIGH confidence)
- PROJECT.md: `.planning/PROJECT.md` (requirements validation)
- [Ralph Loop Pattern — state-on-disk coordination](https://deepwiki.com/github/awesome-copilot/9.4-ralph-loop-pattern) (MEDIUM confidence)
- [GITER: Git-Based Declarative Exchange Model](https://arxiv.org/html/2511.04182v1) (HIGH confidence — peer-reviewed)
- [Claude Code Agent Teams documentation](https://code.claude.com/docs/en/agent-teams) (HIGH confidence — official docs)
- [Distributed Locking patterns](https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html) (HIGH confidence — Martin Kleppmann)
- [AI Agent Error Recovery patterns](https://www.gocodeo.com/post/error-recovery-and-fallback-strategies-in-ai-agent-development) (MEDIUM confidence)
- [systemd Watchdog patterns](https://oneuptime.com/blog/post/2026-03-04-set-up-systemd-watchdog-monitoring-for-critical-services/view) (HIGH confidence)
