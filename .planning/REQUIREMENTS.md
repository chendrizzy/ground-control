# Requirements: Ground Control

**Defined:** 2026-03-22
**Core Value:** Manage concurrent cross-device development with autonomous progression, cross-platform validation, and post-production maintenance — zero additional cost beyond Claude Code Max.

## v1 Requirements

Requirements for initial release. Each maps to roadmap phases.

### Supervisor & Infrastructure

- [ ] **SUPV-01**: Supervisor starts/stops/restarts Claude Code sessions in tmux
- [ ] **SUPV-02**: Supervisor runs as a persistent loop with configurable poll interval (default 120s)
- [ ] **SUPV-03**: Health monitor kills sessions with no git commits for 30 minutes and restarts
- [ ] **SUPV-04**: Health monitor detects session process not running and restarts immediately
- [ ] **SUPV-05**: Health monitor detects low disk space (<1GB) and pauses development with notification
- [ ] **SUPV-06**: Git push failures retry up to 3 times before continuing locally with notification
- [ ] **SUPV-07**: Supervisor performs git sync at each cycle start (fetch, pull, conflict delegation)
- [ ] **SUPV-08**: Merge conflicts are delegated to a short Claude Code session for resolution
- [ ] **SUPV-09**: Supervisor detects rate limit exhaustion and enters exponential backoff mode *(research addition)*
- [ ] **SUPV-10**: Supervisor cleans stale `.git/index.lock` files at cycle start *(research addition)*
- [ ] **SUPV-11**: Supervisor detects sleep/wake via wall-clock discontinuity and runs state recovery *(research addition)*
- [ ] **SUPV-12**: Desktop notifications for state transitions (phase complete, human resume, sync conflict, audit issue)

### Human Activity Detection

- [ ] **HUMN-01**: Layer 1 — detect `.human-active` lock file in repo root
- [ ] **HUMN-02**: Layer 1 — lock file auto-expires after 4 hours with desktop notification
- [ ] **HUMN-03**: Layer 2 — detect uncommitted changes via `git status --porcelain`
- [ ] **HUMN-04**: Layer 2 — detect human-authored commits within last 10 minutes (committer != gc-daemon)
- [ ] **HUMN-05**: Layer 3 — detect interactive Claude Code sessions not spawned by supervisor (platform-specific: tasklist/pgrep)
- [ ] **HUMN-06**: State machine transitions: AUTONOMOUS -> HUMAN ACTIVE -> COOLDOWN (5 min) -> AUTONOMOUS
- [ ] **HUMN-07**: Decision matrix gates development/audit/vault operations based on detection signals
- [ ] **HUMN-08**: Explicit resume via `gc resume` skips cooldown and resumes immediately
- [ ] **HUMN-09**: Stale lock safety — locks older than 4 hours auto-expire with notification

### Team Lead & Teammates

- [ ] **LEAD-01**: Team lead prompt reads STATE.md, ROADMAP.md, CLAUDE.md, protocol.md, and vault health
- [ ] **LEAD-02**: Team lead checks open GitHub Issues labeled platform:{platform} for P0/P1 priority work
- [ ] **LEAD-03**: Team lead executes exactly ONE phase per session then exits cleanly
- [ ] **LEAD-04**: Team lead writes blocker to BLOCKER.md and exits if blocked
- [ ] **LEAD-05**: Developer teammate spawns with bypassPermissions and executes GSD phase or issue fix
- [ ] **LEAD-06**: Developer teammate scopes work to platform/{this_platform}/ freely, shared code only with lock
- [ ] **LEAD-07**: Auditor teammate reviews other platform's recent changes (read-only)
- [ ] **LEAD-08**: Auditor creates GitHub Issues via gh CLI with structured labels (platform, severity, component)
- [ ] **LEAD-09**: Researcher teammate manages .knowledge/ vault (patterns, flagging, health checks)
- [ ] **LEAD-10**: Team lead updates STATE.md after all teammates complete
- [ ] **LEAD-11**: Session generates human-readable activity log summarizing what happened *(research addition)*
- [ ] **LEAD-12**: Phase handoff document (HANDOFF.md) provides context continuity between sessions *(research addition)*

### Bootstrap & Device Coordination

- [ ] **BOOT-01**: `gc init` writes device manifest to `.ground-control/devices/{platform}.json`
- [ ] **BOOT-02**: Device manifest includes platform, hostname, initialized timestamp, gc_version, dev_branch, status
- [ ] **BOOT-03**: Supervisor reads device manifests at cycle start to determine operational mode
- [ ] **BOOT-04**: Solo mode — only this device's manifest exists; audit skipped, lock disabled
- [ ] **BOOT-05**: Pending partner mode — this device ready, partner not yet; dev runs, sync watches for manifests
- [ ] **BOOT-06**: Collaborative mode — 2+ manifests with status:ready; full cycle (dev + audit + sync + lock + vault)
- [ ] **BOOT-07**: Solo -> Collaborative transition is automatic on next sync when new manifest detected
- [ ] **BOOT-08**: Desktop notification on mode transitions ("Partner device detected", "Partner offline")

### Shared Code Lock Protocol

- [ ] **LOCK-01**: Lock file at `.planning/shared-lock.json` tracked by git
- [ ] **LOCK-02**: Lock schema includes owner, type, created timestamp, TTL, files list, reason
- [ ] **LOCK-03**: Priority hierarchy: P1 human (absolute) > P2 this device > P3 other device > P4 open
- [ ] **LOCK-04**: Human lock uses 4-hour TTL; autonomous lock uses 15-minute TTL
- [ ] **LOCK-05**: Lock older than TTL auto-expires (self-healing)
- [ ] **LOCK-06**: Lock with no commits for 10 minutes auto-expires
- [ ] **LOCK-07**: Race conditions resolved by git push (second pusher fails, retries next cycle)
- [ ] **LOCK-08**: Lock module is parameterized by platform — swapping label produces identical behavior (symmetry guarantee)
- [ ] **LOCK-09**: Lock activates only in Collaborative mode (disabled in Solo mode)

### Knowledge Vault

- [ ] **VAULT-01**: `.knowledge/` directory with patterns/, hypotheses/, decisions/, retrospectives/, experiments/, _meta/
- [ ] **VAULT-02**: Entry schema uses YAML frontmatter (type, status, confidence, source, dates, reference_count, tags)
- [ ] **VAULT-03**: Self-optimization lifecycle: active -> validated (3+ refs), active -> flagged (30 days stale), flagged -> archived (90 days)
- [ ] **VAULT-04**: Researcher creates new patterns from audit findings and dev commits
- [ ] **VAULT-05**: Researcher flags stale entries and updates reference counts
- [ ] **VAULT-06**: Vault uses wikilinks (`[[entry-name]]`) for Obsidian-compatible cross-references
- [ ] **VAULT-07**: `_meta/index.md` auto-generated vault index
- [ ] **VAULT-08**: `_meta/health.md` tracks staleness metrics and reference counts
- [ ] **VAULT-09**: Structural evolution — researcher suggests subdirectory restructure when 5+ entries share a tag

### Feedback & Issue Resolution

- [ ] **FEED-01**: GitHub Issue templates for structured bug reports (OS, version, platform, component, repro steps)
- [ ] **FEED-02**: Autonomous triage applies severity (P0-P3), platform, and component labels to new issues
- [ ] **FEED-03**: Triage posts auto-acknowledgment comment confirming receipt and classification
- [ ] **FEED-04**: P0 issues interrupt development (fix runs first in next cycle)
- [ ] **FEED-05**: P1 issues queued ahead of feature work (within 3 cycles)
- [ ] **FEED-06**: Resolution flow: reproduce -> diagnose -> fix -> test -> close -> learn (pattern captured in vault)
- [ ] **FEED-07**: Feedback SDK (`@ground-control/feedback`) with design-system inheritance (CSS custom properties)
- [ ] **FEED-08**: SDK falls back to computed style detection (light/dark mode), then OS-native styling
- [ ] **FEED-09**: SDK headless mode — submission API only, no UI (host project builds its own)
- [ ] **FEED-10**: Crash report handler captures stack trace + context and auto-creates GitHub Issue

### Skills

- [ ] **SKIL-01**: `/gc:status` shows current cycle state, pending issues, vault health
- [ ] **SKIL-02**: `/gc:pause` drops `.human-active` lock file, pauses autonomous development
- [ ] **SKIL-03**: `/gc:resume` removes lock file, resumes autonomous development
- [ ] **SKIL-04**: `/gc:triage` reads new GitHub Issues and applies structured labels
- [ ] **SKIL-05**: `/gc:audit` manually triggers cross-platform audit
- [ ] **SKIL-06**: `/gc:vault-health` runs vault health check and optimization

### CLI & Packaging

- [ ] **CLI-01**: `gc init` scaffolds `.ground-control/`, `.github/`, `.knowledge/`, config into any repo
- [ ] **CLI-02**: Auto-detects platform from OS, main branch from git
- [ ] **CLI-03**: Auto-detects Obsidian vault location (priority list: obsidian.json, platform-specific paths, fallback prompt)
- [ ] **CLI-04**: Creates symlink from Obsidian vault directory to repo's `.knowledge/` (git owns data)
- [ ] **CLI-05**: Sets up GitHub labels: platform:windows, platform:macos, audit, severity:P0-P3
- [ ] **CLI-06**: Generates `gc.config.json` central configuration with sensible defaults
- [ ] **CLI-07**: GitHub Actions CI template for platform-aware validation
- [ ] **CLI-08**: PR template with platform scope checklist

## v2 Requirements

Deferred to future release. Tracked but not in current roadmap.

### Extended Safety

- **SAFE-01**: Dry-run mode — simulate supervisor cycle without executing, show what would happen
- **SAFE-02**: Graduated autonomy model — start with human approval gates, reduce as trust builds
- **SAFE-03**: Complexity budget per phase — prevent runaway code generation

### Extended Coordination

- **CORD-01**: Support for N>2 devices with per-platform STATE.md files
- **CORD-02**: Push queue for N>3 devices to prevent escalating race conditions
- **CORD-03**: Lock priority queue for multi-device fairness

### Extended Knowledge

- **KNOW-01**: Obsidian auto-install via winget/brew during `gc init`
- **KNOW-02**: Vault search CLI command (`gc vault search <query>`)

### Extended Feedback

- **FEED-11**: npm-published `@ground-control/feedback` package
- **FEED-12**: Crate-published `ground-control-feedback` Rust crash handler
- **FEED-13**: Error telemetry with threshold-based auto-issue creation

## Out of Scope

Explicitly excluded. Documented to prevent scope creep.

| Feature | Reason |
|---------|--------|
| Web dashboard | Unnecessary complexity; CLI + desktop notifications sufficient |
| Real-time device communication | Git-only coordination is a core design principle |
| Custom CI system | GitHub Actions free tier is sufficient |
| Auto-merge PRs | Human review at merge boundaries builds trust |
| Token/cost tracking | Claude Code Max is flat-rate; no cost to track |
| Plugin/extension system | YAGNI; direct code modification is simpler for v1 |
| CRDT-based sync | Git handles sync; CRDTs add unjustifiable complexity |
| Multi-repo support | Single-repo per project; monorepo support deferred |
| Paid APIs or services | Core constraint: $0 additional cost |

## Traceability

Which phases cover which requirements. Updated during roadmap creation.

| Requirement | Phase | Status |
|-------------|-------|--------|
| *(populated by roadmapper)* | | |

**Coverage:**
- v1 requirements: 62 total
- Mapped to phases: 0
- Unmapped: 62

---
*Requirements defined: 2026-03-22*
*Last updated: 2026-03-22 after initial definition*
