# Roadmap: Ground Control

## Overview

Ground Control delivers autonomous multi-platform development orchestration in 6 phases following a foundation-up dependency chain. Phase 1 builds the bash infrastructure (supervisor, sync, human detection). Phase 2 adds the intelligence layer (team lead, teammates, skills, bootstrap). Phase 3 completes multi-device coordination (lock protocol, cross-audit) — this is the **dogfooding checkpoint** where Ground Control can manage its own remaining development. Phase 4 (knowledge vault) can partially parallelize with Phase 3 since it only depends on Phase 2. Phase 5 adds the feedback/issue pipeline AND the tiered autonomous validation framework (T2 behavioral/visual/interaction testing, T4 human-gated UAT queue). Phase 6 packages everything into the `gc` CLI with test scaffolding generation.

## Phases

**Phase Numbering:**
- Integer phases (1, 2, 3): Planned milestone work
- Decimal phases (2.1, 2.2): Urgent insertions (marked with INSERTED)

Decimal phases appear between their surrounding integers in numeric order.

- [x] **Phase 1: Supervisor & Human Detection** - Bash infrastructure: process lifecycle, git sync, health monitoring, human activity state machine (completed 2026-03-22)
- [x] **Phase 2: Team Lead & Agent Spawning** - Intelligence layer: team lead protocol, teammate spawning, device bootstrap, GC skills (completed 2026-03-23)
- [x] **Phase 3: Lock Protocol & Cross-Audit** - Multi-device coordination: shared code lock, cross-platform auditing — **DOGFOODING CHECKPOINT** (completed 2026-03-23)
- [x] **Phase 4: Knowledge Vault** - Self-optimizing knowledge system: vault structure, researcher implementation, Obsidian integration (completed 2026-03-23)
- [x] **Phase 5: Feedback, Validation & Issue Resolution** - Production pipeline: feedback SDK, crash reports, autonomous triage, priority routing + T2 autonomous validation framework (behavioral, visual, interaction) and T4 human-gated UAT queue (completed 2026-03-23)
- [x] **Phase 6: CLI & Packaging** - Scaffolding tool: `gc init`, auto-detection, GitHub setup, configuration generation, test scaffolding (`gc init --tests`) (completed 2026-03-23)

## Phase Details

### Phase 1: Supervisor & Human Detection
**Goal**: A running supervisor that safely manages Claude Code sessions, syncs via git, detects human activity, and self-heals from infrastructure failures
**Depends on**: Nothing (first phase)
**Requirements**: SUPV-01, SUPV-02, SUPV-03, SUPV-04, SUPV-05, SUPV-06, SUPV-07, SUPV-08, SUPV-09, SUPV-10, SUPV-11, SUPV-12, HUMN-01, HUMN-02, HUMN-03, HUMN-04, HUMN-05, HUMN-06, HUMN-07, HUMN-08, HUMN-09
**Success Criteria** (what must be TRUE):
  1. Supervisor starts a Claude Code session in tmux, detects when it dies, and restarts it automatically
  2. Supervisor performs git fetch/pull at each cycle, delegates merge conflicts to a short Claude Code session, and retries failed pushes up to 3 times
  3. Placing a `.human-active` lock file (or making uncommitted changes, or running an interactive Claude Code session) causes the supervisor to pause development within one cycle
  4. Human activity state machine transitions correctly through AUTONOMOUS → HUMAN ACTIVE → COOLDOWN → AUTONOMOUS, with `gc resume` skipping cooldown
  5. Health monitor kills stuck sessions (no commits for 30 min), detects low disk space, recovers from sleep/wake, backs off on rate limits, and cleans stale git locks
**Plans**: 4 plans

Plans:
- [x] 01-01-PLAN.md — Foundation: test infrastructure, gc-config helper, shared bash modules (config.sh, platform.sh, notify.sh)
- [x] 01-02-PLAN.md — Git sync module with conflict delegation and push retry (sync.sh)
- [x] 01-03-PLAN.md — Human activity detection: 3-layer detection, state machine, decision matrix (human-detect.sh)
- [x] 01-04-PLAN.md — Health monitoring and supervisor main loop (health.sh, supervisor.sh)

### Phase 2: Team Lead & Agent Spawning
**Goal**: An intelligence layer where a team lead reads project state, spawns specialized teammates (Developer, Auditor, Researcher), manages device bootstrap, and provides user-facing skills
**Depends on**: Phase 1
**Requirements**: LEAD-01, LEAD-02, LEAD-03, LEAD-04, LEAD-05, LEAD-06, LEAD-07, LEAD-08, LEAD-09, LEAD-10, LEAD-11, LEAD-12, BOOT-01, BOOT-02, BOOT-03, BOOT-04, BOOT-05, BOOT-06, BOOT-07, BOOT-08, SKIL-01, SKIL-02, SKIL-03, SKIL-04, SKIL-05, SKIL-06, SKIL-07
**Success Criteria** (what must be TRUE):
  1. Team lead reads STATE.md/ROADMAP.md, executes exactly one phase per session, writes a HANDOFF.md for the next session, and exits cleanly
  2. Developer teammate executes GSD phases with platform-scoped work; Auditor teammate reviews other platform's changes and creates GitHub Issues; Researcher teammate manages the knowledge vault
  3. Device manifest protocol detects Solo/Pending Partner/Collaborative modes and transitions automatically when a new device manifest appears via git sync
  4. `/gc:status`, `/gc:pause`, `/gc:resume`, `/gc:triage`, `/gc:audit`, and `/gc:vault-health` skills work correctly from the user's CLI
  5. Session generates a human-readable activity log summarizing what the team lead and teammates accomplished
**Plans**: 5 plans

Plans:
- [x] 02-01-PLAN.md — Device bootstrap: Zod schemas for manifests, mode-detect.sh (Solo/Pending/Collaborative), TDD
- [x] 02-02-PLAN.md — Team lead protocol.md behavior contract and team-lead.sh launcher script
- [x] 02-03-PLAN.md — Teammate prompts: developer.md, auditor.md, researcher.md role definitions
- [x] 02-04-PLAN.md — Supervisor integration: wire team lead + mode detection into supervisor.sh main loop
- [x] 02-05-PLAN.md — GC skills: all 7 /gc:* skill files with Claude Code discovery symlinks

### Phase 3: Lock Protocol & Cross-Audit
**Goal**: Safe multi-device collaboration where shared code is protected by a lock protocol and cross-platform auditing catches platform-specific issues
**Depends on**: Phase 2
**Requirements**: LOCK-01, LOCK-02, LOCK-03, LOCK-04, LOCK-05, LOCK-06, LOCK-07, LOCK-08, LOCK-09, LEAD-13
**Success Criteria** (what must be TRUE):
  1. A device acquires the shared code lock before modifying files outside its platform directory, and the lock is visible to the other device via git
  2. Lock respects priority hierarchy (human > this device > other device > open), auto-expires stale locks (TTL + no-commit timeout), and is disabled in Solo mode
  3. Lock module is parameterized by platform — swapping the platform label produces identical behavior (symmetry guarantee verified by test)
  4. Auditor teammate on one platform reviews the other platform's recent changes and creates well-labeled GitHub Issues for problems found
  5. Auditor evaluates cross-platform design cohesion — consistent design principles and UX intent, with lenience for platform-native aesthetics (native chrome, system fonts, scrollbar styles)
**Plans**: 3 plans

> **DOGFOODING CHECKPOINT**: After Phase 3, Ground Control can manage its own Phase 4–6 development. This is a natural human review gate before transitioning to self-managed build.

Plans:
- [x] 03-01-PLAN.md — Lock module: Zod schemas (LockFileSchema, LockConfigSchema), lock.sh bash module, unit + integration tests
- [x] 03-02-PLAN.md — Audit tracking: audit-track.sh marker module, auditor.md cross-audit protocol + design cohesion evaluation
- [x] 03-03-PLAN.md — Integration: wire lock.sh + audit-track.sh into supervisor.sh, team-lead.sh, protocol.md, developer.md

### Phase 4: Knowledge Vault
**Goal**: A self-optimizing knowledge system where the Researcher teammate captures patterns, manages lifecycle, and maintains vault health with optional Obsidian integration
**Depends on**: Phase 2 (can partially parallelize with Phase 3 — no lock dependency)
**Requirements**: VAULT-01, VAULT-02, VAULT-03, VAULT-04, VAULT-05, VAULT-06, VAULT-07, VAULT-08, VAULT-09
**Success Criteria** (what must be TRUE):
  1. `.knowledge/` directory exists with patterns/, hypotheses/, decisions/, retrospectives/, experiments/, and _meta/ subdirectories, each containing YAML-frontmatter markdown entries
  2. Researcher teammate creates new patterns from audit findings and dev commits, flags stale entries (30+ days), and archives entries that remain flagged for 90 days
  3. Vault uses Obsidian-compatible wikilinks, auto-generates `_meta/index.md`, and tracks health metrics in `_meta/health.md`
  4. Researcher suggests subdirectory restructure when 5+ entries share a tag (structural evolution)
**Plans**: 3 plans

Plans:
- [x] 04-01-PLAN.md — vault.sh core module (init, create, read/write, wikilinks) + VaultConfigSchema + integration and unit tests
- [x] 04-02-PLAN.md — vault.sh lifecycle/meta functions (flag, archive, validate, refs, index, health, evolution) + extended tests
- [x] 04-03-PLAN.md — Researcher prompt extension with vault.sh operations + /gc:vault-health skill wiring

### Phase 5: Feedback, Validation & Issue Resolution
**Goal**: A complete feedback-to-fix pipeline with autonomous validation: users report issues (GitHub, in-app widget, crash reports), the system triages and prioritizes autonomously, T2 validation catches regressions before humans see them, and T4 UAT queues batch subjective reviews efficiently
**Depends on**: Phase 3
**Requirements**: FEED-01, FEED-02, FEED-03, FEED-04, FEED-05, FEED-06, FEED-07, FEED-08, FEED-09, FEED-10, VALI-01, VALI-02, VALI-03, VALI-04, VALI-05, VALI-06, VALI-07, VALI-09
**Success Criteria** (what must be TRUE):
  1. GitHub Issue templates produce structured bug reports; new issues are auto-triaged with severity (P0-P3), platform, and component labels, and receive an acknowledgment comment
  2. P0 issues interrupt development in the next cycle; P1 issues are queued ahead of feature work within 3 cycles
  3. Feedback SDK (`@ground-control/feedback`) renders a widget that inherits the host app's design system via CSS custom properties, with fallback to computed styles and a headless mode
  4. Crash report handler captures stack trace + context and auto-creates a GitHub Issue
  5. Resolution flow completes the full cycle: reproduce -> diagnose -> fix -> test -> close -> learn (pattern captured in vault)
  6. T2a behavioral tests drive running app via Playwright/WebDriver headlessly and assert DOM state after interactions
  7. T2b visual regression detects >2% pixel-diff against platform-specific baselines in `.ground-control/visual-baselines/{platform}/`, and supervisor's Claude session analyzes flagged screenshots for quality issues
  8. T2c interaction flow tests execute multi-step scripted user journeys with DOM + screenshot + timing assertions at each step
  9. T4 UAT queue collects human-verification items in `.ground-control/uat-queue.json` without blocking development; desktop notification at configurable threshold; failed items auto-create GitHub Issues
**Plans**: 5 plans

Plans:
- [x] 05-01-PLAN.md — GitHub Issue templates, triage.sh module, config schemas (FeedbackConfig, ValidationConfig), resolution flow in developer.md
- [x] 05-02-PLAN.md — Feedback SDK (@ground-control/feedback): widget with design-system inheritance, headless mode, crash handler
- [x] 05-03-PLAN.md — T2 validation framework: visual-diff.ts (pixelmatch), multimodal prompt, validation.sh orchestrator (T2a/T2b/T2c)
- [x] 05-04-PLAN.md — T4 UAT queue: uat-queue.sh module, UatItem/UatQueue Zod schemas, threshold notifications, auto-issue creation
- [x] 05-05-PLAN.md — Integration: wire triage + priority routing into team-lead.sh, connect skills to implementation modules, update test runner

### Phase 6: CLI & Packaging
**Goal**: A single `gc init` command scaffolds everything Ground Control needs into any repository — including test infrastructure — with auto-detection and sensible defaults
**Depends on**: Phase 1, Phase 2, Phase 3, Phase 4, Phase 5 (all above)
**Requirements**: CLI-01, CLI-02, CLI-03, CLI-04, CLI-05, CLI-06, CLI-07, CLI-08, VALI-08
**Success Criteria** (what must be TRUE):
  1. `gc init` scaffolds `.ground-control/`, `.github/`, `.knowledge/`, and config files into a fresh repository with one command
  2. Auto-detects platform (OS), main branch (git), and Obsidian vault location (priority list with fallback prompt)
  3. Creates Obsidian symlink, sets up GitHub labels (platform:*, audit, severity:P0-P3), and generates `gc.config.json` with sensible defaults
  4. GitHub Actions CI template and PR template are generated for platform-aware validation
  5. `gc init --tests` generates starter test suite with Playwright/tauri-driver auto-detection, visual baseline directory structure, and CI integration for T1 + T2 tiers
**Plans**: 3 plans

Plans:
- [x] 06-01-PLAN.md — CLI framework (Commander.js, tsup build) + gc init core scaffolding (.ground-control/, .github/, .knowledge/, gc.config.json)
- [x] 06-02-PLAN.md — Obsidian vault detection + symlink, GitHub labels via gh CLI, CI workflow + PR template generation
- [x] 06-03-PLAN.md — gc init --tests scaffolding (project type detection, Playwright/vitest templates) + CLI unit tests

### Phase 7: Build Validation & Integration Hardening
**Goal**: Close audit gaps — validate gc init file manifest, harden test runner coverage, verify build pipeline, and audit runtime dependencies
**Depends on**: Phase 6
**Gap Closure**: Closes INT-01, INT-02, supervisor E2E flow gap from v1.0 audit
**Success Criteria** (what must be TRUE):
  1. gc init copies a validated manifest of all .ground-control/ files — test verifies no file is missing
  2. tests/integration/run-all.sh discovers all test files without manual EXPLICIT_TESTS maintenance
  3. npm run build produces working gc CLI binary, npx vitest run passes all unit tests
  4. Runtime dependencies (pixelmatch, pngjs) correctly categorized in package.json
**Plans**: 2 plans

Plans:
- [ ] 07-01-PLAN.md — Scaffold manifest extraction + validation test (INT-01), unified integration test runner (INT-02)
- [x] 07-02-PLAN.md — Runtime dependency fix (pixelmatch/pngjs), build pipeline verification, dependency audit test

## Progress

**Execution Order:**
Phases execute in numeric order: 1 -> 2 -> 3 -> 4 -> 5 -> 6
Note: Phase 4 can start after Phase 2 completes (parallelize with Phase 3 if desired).

| Phase | Plans Complete | Status | Completed |
|-------|----------------|--------|-----------|
| 1. Supervisor & Human Detection | 4/4 | Complete   | 2026-03-22 |
| 2. Team Lead & Agent Spawning | 5/5 | Complete   | 2026-03-23 |
| 3. Lock Protocol & Cross-Audit | 3/3 | Complete   | 2026-03-23 |
| 4. Knowledge Vault | 3/3 | Complete   | 2026-03-23 |
| 5. Feedback, Validation & Issue Resolution | 5/5 | Complete   | 2026-03-23 |
| 6. CLI & Packaging | 3/3 | Complete   | 2026-03-23 |
| 7. Build Validation & Integration Hardening | 1/2 | In Progress | - |
