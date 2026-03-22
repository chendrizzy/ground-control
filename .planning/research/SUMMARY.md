# Project Research Summary

**Project:** Ground Control
**Domain:** Autonomous multi-platform development orchestration
**Researched:** 2026-03-22
**Confidence:** HIGH

## Executive Summary

Ground Control is a project-agnostic framework for orchestrating autonomous Claude Code Max sessions across multiple devices. The research validates a **three-layer hybrid architecture** — bash infrastructure for process lifecycle, Claude Code intelligence for development/auditing/research, and an Obsidian-compatible knowledge vault for organizational learning. The recommended stack (Node.js 22+, TypeScript, Commander.js, Vitest, Zod) is mature, well-documented, and aligned with the project's constraints. All core technology choices carry HIGH confidence ratings with strong ecosystem support.

The recommended approach is a **6-phase sequential build** starting with the infrastructure supervisor (bash watchdog loop, git sync, human detection) and progressing through intelligence core, multi-device coordination, knowledge system, feedback pipeline, and finally CLI packaging. The critical path is Phase 1 → Phase 2 → Phase 3, after which the system can dogfood its own development. Phase 4 (knowledge) can partially parallelize with Phase 3. The architecture follows the **Ralph Loop pattern** — state lives on disk, each session reads state, executes one phase, writes results, and exits — with git as the sole inter-device coordination bus.

The primary risks are infrastructure-level: **rate limit exhaustion** creating supervisor death spirals, **git index lock corruption** from concurrent operations (a documented Windows issue), **dev machine sleep/hibernate** destroying session state, and **compound error accumulation** in autonomous code generation. All four critical pitfalls target Phase 1 (supervisor design) or Phase 2 (auditor/team lead protocol), reinforcing that getting the foundation right is non-negotiable. The research also identified four missing features that should be added: structured logging, pre-session checkpoint tags, session activity logs, and a phase handoff document (HANDOFF.md) for context continuity.

## Key Findings

### Recommended Stack

The stack is validated and production-ready. Node.js 22+ provides native TypeScript type stripping, eliminating dev-time compilation. tsup bundles for distribution (ESM + CJS), Commander.js handles CLI subcommands with type-safe options, and Vitest provides modern testing with native TS/ESM support. All core choices have HIGH confidence.

**Core technologies:**
- **Node.js 22+ / TypeScript 5.7+**: Runtime + type system — native TS execution, LTS stability, industry standard
- **Commander.js 14 + @commander-js/extra-typings**: CLI framework — 273M weekly downloads, type-safe subcommand pattern maps to `gc <verb>`
- **tsup 8.5**: Build system — zero-config TypeScript bundler, ESM + CJS output, 14x smaller than alternatives
- **Vitest 4.1**: Testing — native TS/ESM, Jest-compatible API, projects feature for unit vs integration separation
- **Zod 3.x**: Schema validation — TypeScript-first with automatic type inference, perfect for config/manifest validation
- **Bash 4+ (Git Bash on Windows)**: Infrastructure scripts — cross-platform via POSIX subset, thin lifecycle management only
- **proper-lockfile 4.x**: File locking — mkdir strategy, staleness detection, cross-platform (MEDIUM confidence — monitor maintenance)

**Risk flags:**
- node-notifier maintenance has slowed — have bash fallback ready (direct OS notification commands)
- proper-lockfile serves local process locking only — the distributed git-tracked lock is separate application logic
- Bash cross-platform requires strict discipline (10 best practices documented in STACK.md)

### Expected Features

**Must have (table stakes):**
- Process supervision: start/stop/restart, auto-restart on crash, health check with timeout
- Multi-device coordination: conflict prevention (shared code lock), automatic sync, state continuity (STATE.md)
- Safety: human activity detection (3-layer), pause/resume controls, rollback capability
- CLI/DX: one-command setup (`gc init`), configuration file, status visibility
- **Structured logging** — MISSING from design, critical gap
- **Pre-session checkpoint tags** — MISSING from design, needed for rollback
- **Session activity log** — MISSING from design, needed for trust/observability

**Should have (differentiators):**
- Team lead protocol with specialized teammates (Developer/Auditor/Researcher) — unique coordination model
- Cross-platform auditing — Auditor reviews the OTHER platform's code
- Self-optimizing knowledge vault with lifecycle management
- Git-only coordination ($0 infrastructure) — no Redis, no database, no message queue
- Design-system inheritance in feedback SDK — zero-config visual integration
- Graduated autonomy model — build trust incrementally

**Defer (v2+):**
- Feedback SDK (requires deployed host app)
- Obsidian symlink automation (vault works without Obsidian)
- Dry-run mode (trust builder, but not blocking for core functionality)
- CLI packaging as npm module (build components first, package last)
- Web dashboard, real-time device communication, plugin system, multi-repo support

### Architecture Approach

Three-layer hybrid with strict responsibility boundaries. Infrastructure (bash) handles lifecycle only — it never makes intelligent decisions. Intelligence (Claude Code) handles development, auditing, and research via a team lead that spawns specialized teammates. Knowledge (`.knowledge/`) is a passive data store maintained by the Researcher teammate. Communication between layers is file-based: supervisor sends prompts down, receives exit codes and file mutations up. Cross-device coordination is git-only (the GITER declarative exchange pattern). Each session executes exactly one GSD phase then exits (Ralph Loop pattern).

**Major components:**
1. **supervisor.sh** — Watchdog loop: sync → detect human → launch session → housekeep → sleep
2. **Team Lead (Claude Code)** — Read state, prioritize work, spawn teammates, update STATE.md, exit
3. **Developer teammate** — Execute one GSD phase, write code, commit at logical checkpoints
4. **Auditor teammate** — Cross-platform code review, create GitHub Issues (read-only, confidence-gated)
5. **Researcher teammate** — Knowledge vault management, pattern extraction, vault health
6. **Lock protocol** — Two-layer: proper-lockfile for local process safety, git-tracked JSON for distributed coordination
7. **Knowledge vault** — Obsidian-compatible markdown with YAML frontmatter, self-optimizing lifecycle

### Critical Pitfalls

1. **Rate limit death spiral** — Two devices burning through quota simultaneously. Supervisor must detect rate-limit exits and enter backoff mode with staggered scheduling. *Phase 1.*
2. **Git index lock corruption** — Concurrent git operations from supervisor + Claude Code leave orphaned `.git/index.lock`. Serialize all git ops, clean stale locks at cycle start. Documented Windows bug. *Phase 1.*
3. **Dev machine sleep/hibernate** — Laptops aren't servers. Detect wall-clock discontinuities, run full state recovery on wake, commit atomically or not at all. *Phase 1.*
4. **Compound error accumulation** — AI-generated bugs compound across phases. Add periodic architectural reviews, security-focused prompts, complexity budgets, and mandatory human review at milestones. *Phase 2-3.*
5. **Human trust erosion** — Opaque autonomous actions erode trust (developer trust dropped from 40% to 29%). Generate human-readable cycle reports, implement graduated autonomy, add `/gc:digest` skill. *Phase 2, cross-cutting.*

## Implications for Roadmap

Based on combined research, the design spec's 6-phase structure is architecturally sound. The critical adjustments are: (1) Phase 1 must address three critical pitfalls the design underspecifies, (2) Phase 2 needs HANDOFF.md and activity logging not in the original design, (3) the dogfooding checkpoint after Phase 3 is validated as the right milestone boundary.

### Phase 1: Infrastructure Foundation
**Rationale:** Everything depends on the supervisor loop. Three of four critical pitfalls (rate limits, git lock corruption, sleep/wake) target this layer. Getting this wrong means the system can't run safely.
**Delivers:** Working supervisor that can launch/kill/restart Claude Code sessions, git sync, human activity detection with state machine, health monitoring, stale lock cleanup, sleep/wake recovery, rate limit backoff.
**Addresses:** Process supervision (table stakes), human activity detection (table stakes), resource management
**Avoids:** Rate limit death spiral (#1), git index lock (#2), sleep/wake corruption (#4), resource contention (#10)
**Stack elements:** Bash 4+, Git Bash, tmux, gh CLI, jq
**Missing features to add:** Structured logging, wall-clock discontinuity detection, stale `.git/index.lock` cleanup, rate limit backoff mode, notification tiers (CRITICAL/INFO/DEBUG)

### Phase 2: Intelligence Core
**Rationale:** Core value proposition — autonomous development. Depends on Phase 1 supervisor being solid. Must address context amnesia and trust erosion from the start.
**Delivers:** Team lead prompt template, Developer/Auditor/Researcher teammate prompts, STATE.md schema and lifecycle, device manifest protocol, operational mode detection (Solo/Pending/Collaborative), GC skills (`/gc:status`, `/gc:pause`, `/gc:resume`)
**Addresses:** Team lead protocol (differentiator), per-phase session granularity (differentiator), state continuity (table stakes)
**Avoids:** Context amnesia (#7) — via HANDOFF.md, trust erosion (#6) — via cycle reports and graduated autonomy
**Stack elements:** Claude Code Agent Teams API, GSD workflow integration
**Missing features to add:** HANDOFF.md (phase handoff document, <50 lines), session activity log, pre-session checkpoint tags (`gc-checkpoint/{platform}/{timestamp}`), graduated autonomy model

### Phase 3: Multi-Device Coordination
**Rationale:** Unlocks the multi-device promise. Depends on Phase 2 team lead being able to spawn Auditor. Contains the dogfooding checkpoint — after this phase, Ground Control manages its own development.
**Delivers:** Shared code lock protocol (local + distributed), cross-audit workflow, collaborative mode activation, conflict delegation to Claude Code, platform-scoped branching (dev/{platform})
**Addresses:** Conflict prevention (table stakes), lock protocol (differentiator), cross-platform auditing (differentiator)
**Avoids:** Lock starvation (#5) — via fairness tracking, push race escalation (#8) — via dev branch strategy and push windows, audit issue flood (#12) — via confidence thresholds and issue budgets
**Stack elements:** proper-lockfile, git branching, gh CLI for PR creation
**Milestone:** DOGFOODING CHECKPOINT — system can manage its own Phase 4-6 development

### Phase 4: Knowledge System
**Rationale:** Long-term value accumulation. Can start as soon as Phase 2 completes (Researcher teammate exists). Partially parallelizable with Phase 3 since it has no lock dependency.
**Delivers:** `.knowledge/` directory structure, entry schema (YAML frontmatter + markdown), Researcher teammate full implementation, self-optimization lifecycle, vault health checks, Obsidian integration (optional)
**Addresses:** Self-optimizing knowledge vault (differentiator), pattern extraction (differentiator), cross-platform pattern sharing (differentiator)
**Avoids:** Vault entropy (#9) — via read-before-write rule, vault budget (50 active entries), quality metrics, Developer reads vault before implementing
**Stack elements:** yaml (npm), fs-extra, glob/fast-glob

### Phase 5: Feedback & Issue Resolution
**Rationale:** Production readiness. Requires Phase 3 lock protocol for shared code fixes. Requires a deployed host project to be useful — naturally comes late.
**Delivers:** GitHub Issue templates, feedback SDK (`@ground-control/feedback`), crash report handler, autonomous triage agent, priority routing (P0-P3), resolution flow
**Addresses:** Issue intake (table stakes), severity classification (table stakes), design-system inheritance (differentiator)
**Avoids:** Compound error accumulation (#3) — via security-focused prompts, architectural reviews at milestone boundaries, complexity budgets
**Stack elements:** TypeScript, CSS custom properties, GitHub REST API via native fetch, gh CLI

### Phase 6: CLI & Packaging
**Rationale:** Must scaffold everything built in Phases 1-5. Building this last avoids scaffolding a moving target.
**Delivers:** `gc` CLI tool, `gc init` scaffolding, auto-detection (platform, main branch, Obsidian vault), GitHub labels setup, gc.config.json generation with progressive disclosure, npm packaging
**Addresses:** One-command setup (table stakes), configuration file (table stakes), progressive disclosure (missing feature)
**Avoids:** Cross-platform bash inconsistencies (#15) — via platform abstraction module and compatibility matrix
**Stack elements:** Commander.js, @commander-js/extra-typings, Zod, picocolors, fs-extra, semver

### Phase Ordering Rationale

- **Phase 1 → 2 → 3 is the critical path.** Each phase depends on the previous and must be solid before progressing. Three critical pitfalls concentrate in Phase 1 — this is where most rework risk lives.
- **Phase 4 can start after Phase 2** (Researcher teammate exists). It shares no dependencies with Phase 3's lock protocol. This is a parallelization opportunity if resources allow.
- **Phase 5 is naturally late** because it requires both the lock protocol (Phase 3) and a deployed host project. The feedback SDK is decoupled — it creates GitHub Issues that the triage system processes.
- **Phase 6 is last by necessity.** It scaffolds everything above. Building it before components are stable means scaffolding a moving target.
- **The dogfooding checkpoint after Phase 3** is validated by both architecture and pitfall research. It provides a natural human review gate that addresses compound error accumulation (#3).

### Research Flags

**Phases likely needing deeper research during planning:**
- **Phase 1 (Supervisor):** Three critical pitfalls require careful implementation. Rate limit detection patterns, sleep/wake recovery on both Windows and macOS, and git operation serialization all need phase-level research. Cross-platform bash differences (pgrep vs tasklist, process priority, sleep detection) require a compatibility matrix.
- **Phase 3 (Multi-Device):** Lock fairness algorithms, push race mitigation, and conflict delegation to Claude Code are non-trivial distributed coordination problems. The git-as-coordination-bus pattern is validated but implementation details need research.
- **Phase 5 (Feedback SDK):** Design-system inheritance (CSS custom property detection) and framework-agnostic widget injection are specialized frontend concerns that need research.

**Phases with standard patterns (skip research-phase):**
- **Phase 2 (Intelligence Core):** Claude Code Agent Teams API is well-documented. Team lead protocol follows established patterns. STATE.md is a simple markdown file.
- **Phase 4 (Knowledge):** Obsidian-compatible markdown with YAML frontmatter is a well-established pattern. The self-optimization lifecycle is novel but simple (state machine on frontmatter fields).
- **Phase 6 (CLI):** Commander.js CLI scaffolding is extremely well-documented. `gc init` follows standard CLI tool patterns.

## Confidence Assessment

| Area | Confidence | Notes |
|------|------------|-------|
| Stack | HIGH | All core technologies verified via Context7 + npm. Versions current. Only node-notifier and proper-lockfile at MEDIUM (maintenance concerns). |
| Features | MEDIUM-HIGH | Table stakes well-identified from comparable tools (PM2, Overmind, Codeman, agtx). Four missing features identified and addressed. Anti-features clearly scoped. |
| Architecture | HIGH | Design spec validated against established patterns (Ralph Loop, GITER, watchdog supervisor). Three-layer separation is clean. Interface contracts well-defined. |
| Pitfalls | HIGH | 15 pitfalls identified with evidence (GitHub issues, research papers, industry surveys). All critical pitfalls have concrete prevention strategies. Phase-specific warnings mapped. |

**Overall confidence: HIGH**

The project's constraints (Claude Code Max only, $0 infrastructure, git-only coordination) actually simplify the architecture by eliminating entire categories of decisions. The stack is mature, the architecture follows proven patterns, and the pitfalls are well-understood with documented mitigations.

### Gaps to Address

- **Rate limit detection patterns**: Exact exit codes and error strings from Claude Code under rate limiting need empirical testing during Phase 1. No public documentation exists for this.
- **tmux behavior on Windows**: tmux via MSYS2/Git Bash on Windows is less battle-tested than macOS/Linux. Session recovery, sleep handling, and CPU usage after wake need validation during Phase 1 implementation.
- **Agent Teams teammate limits**: Maximum concurrent teammates in Claude Code is not documented. The design assumes 3 simultaneous teammates (Developer + Auditor + Researcher) — may need to run sequentially if limits exist.
- **node-notifier maintenance status**: Monitor before Phase 1 implementation. Have bash fallback (osascript/powershell) ready.
- **Feedback SDK design-system detection**: How reliably can a vanilla JS widget detect and inherit host app CSS custom properties? Needs Phase 5 research spike.

## Sources

### Primary (HIGH confidence)
- Context7: tsup, Commander.js, Vitest, proper-lockfile, node-notifier documentation
- Design spec: `docs/design.md` — primary architecture source
- Claude Code Agent Teams: official documentation
- Martin Kleppmann: distributed locking patterns
- GITER: Git-Based Declarative Exchange Model (peer-reviewed, arXiv)

### Secondary (MEDIUM confidence)
- Stack Overflow surveys: AI code bug rates (1.5-2x), developer trust gap (40% → 29%)
- GitHub Issues: Claude Code git index.lock bugs (#28546, #11005)
- tmux issues: sleep/wake CPU behavior (#126, #231)
- PM2, Overmind, Codeman, agtx: feature comparison for table stakes identification
- SitePoint: Claude Code context management, rate limits

### Tertiary (LOW confidence)
- Knowledge management best practices: general industry sources, not specific to AI-managed vaults
- Obsidian sync conflict patterns: forum reports, may vary by cloud provider and version

---
*Research completed: 2026-03-22*
*Ready for roadmap: yes*
