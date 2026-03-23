# Requirements: Ground Control

**Defined:** 2026-03-22
**Core Value:** Manage concurrent cross-device development with autonomous progression, cross-platform validation, and post-production maintenance — zero additional cost beyond Claude Code Max.

## v1 Requirements

Requirements for initial release. Each maps to roadmap phases.

### Supervisor & Infrastructure

- [x] **SUPV-01**: Supervisor starts/stops/restarts Claude Code sessions in tmux
- [x] **SUPV-02**: Supervisor runs as a persistent loop with configurable poll interval (default 120s)
- [x] **SUPV-03**: Health monitor kills sessions with no git commits for 30 minutes and restarts
- [x] **SUPV-04**: Health monitor detects session process not running and restarts immediately
- [x] **SUPV-05**: Health monitor detects low disk space (<1GB) and pauses development with notification
- [x] **SUPV-06**: Git push failures retry up to 3 times before continuing locally with notification
- [x] **SUPV-07**: Supervisor performs git sync at each cycle start (fetch, pull, conflict delegation)
- [x] **SUPV-08**: Merge conflicts are delegated to a short Claude Code session for resolution
- [x] **SUPV-09**: Supervisor detects rate limit exhaustion and enters exponential backoff mode *(research addition)*
- [x] **SUPV-10**: Supervisor cleans stale `.git/index.lock` files at cycle start *(research addition)*
- [x] **SUPV-11**: Supervisor detects sleep/wake via wall-clock discontinuity and runs state recovery *(research addition)*
- [x] **SUPV-12**: Desktop notifications for state transitions (phase complete, human resume, sync conflict, audit issue)

### Human Activity Detection

- [x] **HUMN-01**: Layer 1 — detect `.human-active` lock file in repo root
- [x] **HUMN-02**: Layer 1 — lock file auto-expires after 4 hours with desktop notification
- [x] **HUMN-03**: Layer 2 — detect uncommitted changes via `git status --porcelain`
- [x] **HUMN-04**: Layer 2 — detect human-authored commits within last 10 minutes (committer != gc-daemon)
- [x] **HUMN-05**: Layer 3 — detect interactive Claude Code sessions not spawned by supervisor (platform-specific: tasklist/pgrep)
- [x] **HUMN-06**: State machine transitions: AUTONOMOUS -> HUMAN ACTIVE -> COOLDOWN (5 min) -> AUTONOMOUS
- [x] **HUMN-07**: Decision matrix gates development/audit/vault operations based on detection signals
- [x] **HUMN-08**: Explicit resume via `gc resume` skips cooldown and resumes immediately
- [x] **HUMN-09**: Stale lock safety — locks older than 4 hours auto-expire with notification

### Team Lead & Teammates

- [x] **LEAD-01**: Team lead prompt reads STATE.md, ROADMAP.md, CLAUDE.md, protocol.md, and vault health
- [x] **LEAD-02**: Team lead checks open GitHub Issues labeled platform:{platform} for P0/P1 priority work
- [x] **LEAD-03**: Team lead executes exactly ONE phase per session then exits cleanly
- [x] **LEAD-04**: Team lead writes blocker to BLOCKER.md and exits if blocked
- [x] **LEAD-05**: Developer teammate spawns with bypassPermissions and executes GSD phase or issue fix
- [x] **LEAD-06**: Developer teammate scopes work to platform/{this_platform}/ freely, shared code only with lock
- [x] **LEAD-07**: Auditor teammate reviews other platform's recent changes (read-only)
- [x] **LEAD-08**: Auditor creates GitHub Issues via gh CLI with structured labels (platform, severity, component)
- [x] **LEAD-09**: Researcher teammate manages .knowledge/ vault (patterns, flagging, health checks)
- [x] **LEAD-13**: Auditor evaluates cross-platform design cohesion — consistent design principles, interaction patterns, and UX intent between Windows and macOS implementations, with lenience for platform-native aesthetic characteristics (native title bars, system fonts, scrollbar styles, etc.)
- [x] **LEAD-10**: Team lead updates STATE.md after all teammates complete
- [x] **LEAD-11**: Session generates human-readable activity log summarizing what happened *(research addition)*
- [x] **LEAD-12**: Phase handoff document (HANDOFF.md) provides context continuity between sessions *(research addition)*

### Bootstrap & Device Coordination

- [x] **BOOT-01**: `gc init` writes device manifest to `.ground-control/devices/{platform}.json`
- [x] **BOOT-02**: Device manifest includes platform, hostname, initialized timestamp, gc_version, dev_branch, status
- [x] **BOOT-03**: Supervisor reads device manifests at cycle start to determine operational mode
- [x] **BOOT-04**: Solo mode — only this device's manifest exists; audit skipped, lock disabled
- [x] **BOOT-05**: Pending partner mode — this device ready, partner not yet; dev runs, sync watches for manifests
- [x] **BOOT-06**: Collaborative mode — 2+ manifests with status:ready; full cycle (dev + audit + sync + lock + vault)
- [x] **BOOT-07**: Solo -> Collaborative transition is automatic on next sync when new manifest detected
- [x] **BOOT-08**: Desktop notification on mode transitions ("Partner device detected", "Partner offline")

### Shared Code Lock Protocol

- [x] **LOCK-01**: Lock file at `.planning/shared-lock.json` tracked by git
- [x] **LOCK-02**: Lock schema includes owner, type, created timestamp, TTL, files list, reason
- [x] **LOCK-03**: Priority hierarchy: P1 human (absolute) > P2 this device > P3 other device > P4 open
- [x] **LOCK-04**: Human lock uses 4-hour TTL; autonomous lock uses 15-minute TTL
- [x] **LOCK-05**: Lock older than TTL auto-expires (self-healing)
- [x] **LOCK-06**: Lock with no commits for 10 minutes auto-expires
- [x] **LOCK-07**: Race conditions resolved by git push (second pusher fails, retries next cycle)
- [x] **LOCK-08**: Lock module is parameterized by platform — swapping label produces identical behavior (symmetry guarantee)
- [x] **LOCK-09**: Lock activates only in Collaborative mode (disabled in Solo mode)

### Knowledge Vault

- [x] **VAULT-01**: `.knowledge/` directory with patterns/, hypotheses/, decisions/, retrospectives/, experiments/, _meta/
- [x] **VAULT-02**: Entry schema uses YAML frontmatter (type, status, confidence, source, dates, reference_count, tags)
- [x] **VAULT-03**: Self-optimization lifecycle: active -> validated (3+ refs), active -> flagged (30 days stale), flagged -> archived (90 days)
- [x] **VAULT-04**: Researcher creates new patterns from audit findings and dev commits
- [x] **VAULT-05**: Researcher flags stale entries and updates reference counts
- [x] **VAULT-06**: Vault uses wikilinks (`[[entry-name]]`) for Obsidian-compatible cross-references
- [x] **VAULT-07**: `_meta/index.md` auto-generated vault index
- [x] **VAULT-08**: `_meta/health.md` tracks staleness metrics and reference counts
- [x] **VAULT-09**: Structural evolution — researcher suggests subdirectory restructure when 5+ entries share a tag

### Feedback & Issue Resolution

- [x] **FEED-01**: GitHub Issue templates for structured bug reports (OS, version, platform, component, repro steps)
- [x] **FEED-02**: Autonomous triage applies severity (P0-P3), platform, and component labels to new issues
- [x] **FEED-03**: Triage posts auto-acknowledgment comment confirming receipt and classification
- [x] **FEED-04**: P0 issues interrupt development (fix runs first in next cycle)
- [x] **FEED-05**: P1 issues queued ahead of feature work (within 3 cycles)
- [x] **FEED-06**: Resolution flow: reproduce -> diagnose -> fix -> test -> close -> learn (pattern captured in vault)
- [x] **FEED-07**: Feedback SDK (`@ground-control/feedback`) with design-system inheritance (CSS custom properties)
- [x] **FEED-08**: SDK falls back to computed style detection (light/dark mode), then OS-native styling
- [x] **FEED-09**: SDK headless mode — submission API only, no UI (host project builds its own)
- [x] **FEED-10**: Crash report handler captures stack trace + context and auto-creates GitHub Issue

### Skills

- [x] **SKIL-01**: `/gc:status` shows current cycle state, pending issues, vault health
- [x] **SKIL-02**: `/gc:pause` drops `.human-active` lock file, pauses autonomous development
- [x] **SKIL-03**: `/gc:resume` removes lock file, resumes autonomous development
- [x] **SKIL-04**: `/gc:triage` reads new GitHub Issues and applies structured labels
- [x] **SKIL-05**: `/gc:audit` manually triggers cross-platform audit
- [x] **SKIL-06**: `/gc:vault-health` runs vault health check and optimization
- [x] **SKIL-07**: `/gc:verify` walks human through batched UAT queue items, records pass/fail, creates issues for failures

### Autonomous Validation

- [x] **VALI-01**: T2a behavioral tests — Playwright/WebDriver drives running app headlessly, asserts DOM state after interactions
- [x] **VALI-02**: T2b visual regression — pixel-diff against platform-specific baselines in `.ground-control/visual-baselines/{platform}/`, flag if >2% pixels differ
- [x] **VALI-03**: T2b Claude multimodal analysis — supervisor's Claude session reads screenshots and evaluates visual quality (layout, readability, overlaps) with structured pass/fail per criterion
- [x] **VALI-04**: T2c interaction flow testing — multi-step scripted user journeys with DOM + screenshot + timing assertions at each step
- [x] **VALI-05**: T4 UAT queue — human-verification items collected in `.ground-control/uat-queue.json` without blocking development
- [x] **VALI-06**: T4 desktop notification when UAT queue reaches configurable review threshold
- [x] **VALI-07**: T4 failed UAT items auto-create GitHub Issues with structured labels (severity, component, platform)
- [x] **VALI-08**: `gc init --tests` generates starter test suite with Playwright/tauri-driver auto-detection based on host project type
- [x] **VALI-09**: Cross-platform visual comparison — T2b screenshots from both platforms compared for design principle cohesion (layout structure, spacing ratios, color palette, typography hierarchy), with allowances for platform-native rendering differences (system chrome, font rendering, scrollbars)

### CLI & Packaging

- [x] **CLI-01**: `gc init` scaffolds `.ground-control/`, `.github/`, `.knowledge/`, config into any repo
- [x] **CLI-02**: Auto-detects platform from OS, main branch from git
- [x] **CLI-03**: Auto-detects Obsidian vault location (priority list: obsidian.json, platform-specific paths, fallback prompt)
- [x] **CLI-04**: Creates symlink from Obsidian vault directory to repo's `.knowledge/` (git owns data)
- [x] **CLI-05**: Sets up GitHub labels: platform:windows, platform:macos, audit, severity:P0-P3
- [x] **CLI-06**: Generates `gc.config.json` central configuration with sensible defaults
- [x] **CLI-07**: GitHub Actions CI template for platform-aware validation
- [x] **CLI-08**: PR template with platform scope checklist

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
| SUPV-01 | Phase 1 | Complete |
| SUPV-02 | Phase 1 | Complete |
| SUPV-03 | Phase 1 | Complete |
| SUPV-04 | Phase 1 | Complete |
| SUPV-05 | Phase 1 | Complete |
| SUPV-06 | Phase 1 | Complete |
| SUPV-07 | Phase 1 | Complete |
| SUPV-08 | Phase 1 | Complete |
| SUPV-09 | Phase 1 | Complete |
| SUPV-10 | Phase 1 | Complete |
| SUPV-11 | Phase 1 | Complete |
| SUPV-12 | Phase 1 | Complete |
| HUMN-01 | Phase 1 | Complete |
| HUMN-02 | Phase 1 | Complete |
| HUMN-03 | Phase 1 | Complete |
| HUMN-04 | Phase 1 | Complete |
| HUMN-05 | Phase 1 | Complete |
| HUMN-06 | Phase 1 | Complete |
| HUMN-07 | Phase 1 | Complete |
| HUMN-08 | Phase 1 | Complete |
| HUMN-09 | Phase 1 | Complete |
| LEAD-01 | Phase 2 | Complete |
| LEAD-02 | Phase 2 | Complete |
| LEAD-03 | Phase 2 | Complete |
| LEAD-04 | Phase 2 | Complete |
| LEAD-05 | Phase 2 | Complete |
| LEAD-06 | Phase 2 | Complete |
| LEAD-07 | Phase 2 | Complete |
| LEAD-08 | Phase 2 | Complete |
| LEAD-09 | Phase 2 | Complete |
| LEAD-10 | Phase 2 | Complete |
| LEAD-11 | Phase 2 | Complete |
| LEAD-12 | Phase 2 | Complete |
| BOOT-01 | Phase 2 | Complete |
| BOOT-02 | Phase 2 | Complete |
| BOOT-03 | Phase 2 | Complete |
| BOOT-04 | Phase 2 | Complete |
| BOOT-05 | Phase 2 | Complete |
| BOOT-06 | Phase 2 | Complete |
| BOOT-07 | Phase 2 | Complete |
| BOOT-08 | Phase 2 | Complete |
| SKIL-01 | Phase 2 | Complete |
| SKIL-02 | Phase 2 | Complete |
| SKIL-03 | Phase 2 | Complete |
| SKIL-04 | Phase 2 | Complete |
| SKIL-05 | Phase 2 | Complete |
| SKIL-06 | Phase 2 | Complete |
| SKIL-07 | Phase 2 | Complete |
| LEAD-13 | Phase 3 | Complete |
| LOCK-01 | Phase 3 | Complete |
| LOCK-02 | Phase 3 | Complete |
| LOCK-03 | Phase 3 | Complete |
| LOCK-04 | Phase 3 | Complete |
| LOCK-05 | Phase 3 | Complete |
| LOCK-06 | Phase 3 | Complete |
| LOCK-07 | Phase 3 | Complete |
| LOCK-08 | Phase 3 | Complete |
| LOCK-09 | Phase 3 | Complete |
| VAULT-01 | Phase 4 | Complete |
| VAULT-02 | Phase 4 | Complete |
| VAULT-03 | Phase 4 | Complete |
| VAULT-04 | Phase 4 | Complete |
| VAULT-05 | Phase 4 | Complete |
| VAULT-06 | Phase 4 | Complete |
| VAULT-07 | Phase 4 | Complete |
| VAULT-08 | Phase 4 | Complete |
| VAULT-09 | Phase 4 | Complete |
| FEED-01 | Phase 5 | Complete |
| FEED-02 | Phase 5 | Complete |
| FEED-03 | Phase 5 | Complete |
| FEED-04 | Phase 5 | Complete |
| FEED-05 | Phase 5 | Complete |
| FEED-06 | Phase 5 | Complete |
| FEED-07 | Phase 5 | Complete |
| FEED-08 | Phase 5 | Complete |
| FEED-09 | Phase 5 | Complete |
| FEED-10 | Phase 5 | Complete |
| CLI-01 | Phase 6 | Complete |
| CLI-02 | Phase 6 | Complete |
| CLI-03 | Phase 6 | Complete |
| CLI-04 | Phase 6 | Complete |
| CLI-05 | Phase 6 | Complete |
| CLI-06 | Phase 6 | Complete |
| CLI-07 | Phase 6 | Complete |
| CLI-08 | Phase 6 | Complete |
| VALI-01 | Phase 5 | Complete |
| VALI-02 | Phase 5 | Complete |
| VALI-03 | Phase 5 | Complete |
| VALI-04 | Phase 5 | Complete |
| VALI-05 | Phase 5 | Complete |
| VALI-06 | Phase 5 | Complete |
| VALI-07 | Phase 5 | Complete |
| VALI-08 | Phase 6 | Complete |
| VALI-09 | Phase 5 | Complete |

**Coverage:**
- v1 requirements: 94 total
- Mapped to phases: 94
- Unmapped: 0
- Phase 1: 21 requirements (SUPV-01–12, HUMN-01–09)
- Phase 2: 27 requirements (LEAD-01–12, BOOT-01–08, SKIL-01–07)
- Phase 3: 10 requirements (LOCK-01–09, LEAD-13)
- Phase 4: 9 requirements (VAULT-01–09)
- Phase 5: 18 requirements (FEED-01–10, VALI-01–07, VALI-09)
- Phase 6: 9 requirements (CLI-01–08, VALI-08)

---
*Requirements defined: 2026-03-22*
*Last updated: 2026-03-22 after roadmap creation — traceability populated*
