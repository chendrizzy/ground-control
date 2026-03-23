# Phase 2: Team Lead & Agent Spawning - Context

**Gathered:** 2026-03-22
**Status:** Ready for planning

<domain>
## Phase Boundary

An intelligence layer where the supervisor launches a Claude Code "team lead" session that reads project state, prioritizes work (issues > phases), spawns specialized teammates (Developer, Auditor, Researcher), manages device bootstrap modes (Solo/Pending/Collaborative), and provides user-facing `/gc:*` skills. This phase does NOT include the lock protocol (Phase 3), knowledge vault implementation (Phase 4), or feedback SDK (Phase 5).

</domain>

<decisions>
## Implementation Decisions

### Team lead session protocol
- **D-01:** Team lead launched via `claude -p` with a protocol prompt file at `.ground-control/protocol.md` — this file defines the team lead's full behavior contract
- **D-02:** One phase per session — team lead reads STATE.md to determine current phase, executes it, writes HANDOFF.md for the next session, then exits cleanly
- **D-03:** Team lead prompt includes context from: STATE.md, ROADMAP.md, CLAUDE.md, protocol.md, and vault health summary (if vault exists)
- **D-04:** Team lead communicates results via HANDOFF.md file and exit codes — not stdout parsing (per Phase 1 pattern D-04)
- **D-05:** Work priority order: P0 issues (interrupt) → P1 issues (next cycle) → next incomplete roadmap phase → audit request → vault maintenance
- **D-06:** Team lead checks open GitHub Issues labeled `platform:{platform}` at session start via `gh issue list`
- **D-07:** If team lead encounters an unresolvable blocker, it writes to `.ground-control/BLOCKER.md` and exits with non-zero code — supervisor reads this and notifies

### Teammate spawning and coordination
- **D-08:** Each teammate is a separate `claude -p` invocation spawned by the team lead — not a subagent within the same session (avoids context contamination between roles)
- **D-09:** Developer teammate runs with `--allowedTools` that permits file writes, git commits, and bash execution — the most permissive role
- **D-10:** Auditor teammate is read-only by default — can read files and run `gh issue create` but cannot modify project code (enforced via `--allowedTools` whitelist)
- **D-11:** Researcher teammate can read files and write only to `.knowledge/` directory (vault scope) — no project code modifications
- **D-12:** Teammates run sequentially within a session: Developer → Auditor → Researcher — avoids git contention and simplifies state management (per Phase 1 pattern of sequential module execution)
- **D-13:** If a teammate fails (non-zero exit), team lead logs the failure and continues with remaining teammates — one failure doesn't halt the cycle
- **D-14:** Activity log written to `.ground-control/logs/session-{ISO-timestamp}.md` after all teammates complete — human-readable summary of what each teammate accomplished

### Device bootstrap and mode detection
- **D-15:** `gc init` writes device manifest to `.ground-control/devices/{platform}.json` — this file is git-tracked and synced to all devices
- **D-16:** Manifest schema: `{ platform, hostname, initialized (ISO timestamp), gc_version, dev_branch, status ("ready"|"offline") }`
- **D-17:** Supervisor reads all device manifests at cycle start to determine operational mode — count of manifests with `status: "ready"` determines mode
- **D-18:** Solo mode (1 manifest): dev runs normally, audit skipped, lock protocol disabled, vault updates run
- **D-19:** Pending partner mode (1 ready + 1 non-ready): dev runs, sync watches for partner manifest updates
- **D-20:** Collaborative mode (2+ manifests with status: ready): full cycle — dev + audit + sync + lock + vault
- **D-21:** Mode transitions are automatic — detected at each cycle start via git-synced manifests. Desktop notification on transition ("Partner device detected", "Entering collaborative mode")
- **D-22:** Solo → Collaborative transition triggers on next sync when a new `status: ready` manifest appears

### GC skills
- **D-23:** Skills implemented as Claude Code skill `.md` files in `.ground-control/skills/` — installed by `gc init`, invokable as `/gc:*`
- **D-24:** `/gc:status` shows: platform, current mode (Solo/Collaborative), cycle count, session state, pending issues count, vault health summary (if exists)
- **D-25:** `/gc:pause` creates `.human-active` lock file and logs state transition; `/gc:resume` removes lock file, resets human-state.json to AUTONOMOUS
- **D-26:** `/gc:triage` reads open GitHub Issues without severity labels, uses Claude to classify severity (P0-P3) and component, applies labels and posts acknowledgment comment
- **D-27:** `/gc:audit` manually triggers cross-platform audit — spawns Auditor teammate outside the normal cycle
- **D-28:** `/gc:vault-health` runs vault health check: counts stale entries, checks reference counts, reports metrics
- **D-29:** `/gc:verify` walks through `.ground-control/uat-queue.json` items interactively — presents each item, records pass/fail, creates GitHub Issues for failures
- **D-30:** Skills are project-local (part of `.ground-control/` scaffolding), not globally installed — each project gets its own skill set

### Claude's Discretion
- Exact `claude -p` flag combinations and timeout values for team lead and teammate sessions
- HANDOFF.md format and content structure
- Activity log format and level of detail
- Teammate prompt engineering (the exact prompts that define Developer/Auditor/Researcher behavior)
- Retry logic and backoff for teammate launch failures
- Session timeout handling (what happens if a teammate takes too long)

</decisions>

<canonical_refs>
## Canonical References

**Downstream agents MUST read these before planning or implementing.**

### Architecture and team lead protocol
- `docs/design.md` §2 — Architecture overview: three-layer hybrid, component hierarchy
- `docs/design.md` §3 — Infrastructure Layer: supervisor lifecycle (already built in Phase 1)
- `docs/design.md` §3.1 — Supervisor responsibilities, session lifecycle diagram, teammate spawning flow
- `docs/design.md` §4 — Intelligence Layer: team lead protocol, teammate roles, skills

### Human detection integration
- `docs/design.md` §5 — Human Activity Detection: 3 layers, decision matrix, state machine (built in Phase 1, team lead must respect)
- `.ground-control/scripts/human-detect.sh` — Working implementation to integrate with

### Bootstrap coordination
- `docs/design.md` §6 — Bootstrap Coordination: device manifest protocol, Solo/Pending/Collaborative modes, transition rules

### Skills reference
- `docs/design.md` §4 (skills table) — Skill purposes and expected behaviors

### Existing infrastructure (Phase 1)
- `.ground-control/scripts/supervisor.sh` — Main loop that will launch team lead sessions
- `.ground-control/scripts/config.sh` — Shared logging, config loading functions
- `.ground-control/scripts/platform.sh` — Platform detection, file utilities
- `.ground-control/scripts/notify.sh` — Cross-platform notification dispatch
- `.ground-control/scripts/sync.sh` — Git sync module
- `.ground-control/scripts/health.sh` — Health monitoring
- `.ground-control/gc-config/schema.ts` — Zod schemas (may need extension for new config sections)
- `gc.config.json` — Config file (may need new sections for team lead settings)

### Research findings
- `.planning/research/ARCHITECTURE.md` — Supervisor patterns, layer boundaries
- `.planning/research/PITFALLS.md` — Rate limit handling, committer identity, cross-platform issues

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `supervisor.sh` main loop structure — the `do_develop()` function is the integration point where team lead sessions will be launched
- `config.sh` provides `gc_log`, `gc_load_config`, `gc_ensure_dirs` — team lead scripts can source this
- `platform.sh` provides `detect_platform`, `has_interactive_claude` — needed for mode detection and teammate spawning
- `notify.sh` provides `gc_notify` — for mode transition and session completion notifications
- `human-detect.sh` provides `check_human_activity` — team lead must call this before and after sessions
- `gc-config/schema.ts` Zod validation — extend with team lead and bootstrap config sections

### Established Patterns
- **Module communication**: Exit codes + stdout for status, separate log files per module (D-04 from Phase 1)
- **Config loading**: `eval $(npx tsx .ground-control/gc-config/index.ts get section)` — cache at cycle start
- **Platform abstraction**: All platform-specific code goes through platform.sh wrappers
- **Logging**: `gc_log LEVEL MODULE MESSAGE` → structured format in supervisor.log
- **Notification tiers**: CRITICAL (always), WARN (desktop), INFO (log-only)

### Integration Points
- `supervisor.sh` `do_develop()` function — replace Shorty-specific Claude invocation with team lead protocol
- `supervisor.sh` `do_audit()` function — replace with Auditor teammate dispatch
- `gc.config.json` — add `team_lead` and `bootstrap` config sections
- `.ground-control/devices/` — new directory for device manifests
- `.ground-control/skills/` — new directory for GC skill files
- `.ground-control/protocol.md` — new file defining team lead behavior contract

</code_context>

<specifics>
## Specific Ideas

- The existing `src/loop.sh` prototype's `do_develop()` and `do_audit()` functions demonstrate the exact `claude -p` pattern needed for team lead and auditor spawning — generalize these
- The `src/audit.sh` prototype shows the cross-platform audit pattern with diff extraction and Claude-based review
- Committer identity for all autonomous work should be `gc-daemon` (established in Phase 1)
- Team lead prompt should reference GSD workflow integration — the Developer teammate uses `/gsd:*` commands for autonomous development

</specifics>

<deferred>
## Deferred Ideas

- Lock protocol for shared code — Phase 3
- Cross-platform design cohesion auditing details — Phase 3 (LEAD-13)
- Knowledge vault implementation — Phase 4
- Feedback SDK and crash reporting — Phase 5
- `gc init` scaffolding CLI — Phase 6
- T2 autonomous validation framework — Phase 5
- UAT queue system implementation — Phase 5

</deferred>

---

*Phase: 02-team-lead-agent-spawning*
*Context gathered: 2026-03-22*
