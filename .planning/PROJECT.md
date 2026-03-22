# Ground Control

## What This Is

A project-agnostic framework for autonomous, continuous software development across multiple devices and platforms. Ground Control orchestrates Claude Code Max instances (one per platform/device) as team leads, each spawning specialized teammates (Developer, Auditor, Researcher) to build, review, and improve a shared codebase. It handles sync, conflict resolution, cross-platform auditing, knowledge accumulation, and user-reported issue resolution — all within a Claude Code Max subscription and free infrastructure.

## Core Value

Manage concurrent cross-device development with autonomous progression, cross-platform validation, and post-production maintenance — zero additional cost beyond Claude Code Max.

## Requirements

### Validated

(None yet — ship to validate)

### Active

#### Infrastructure Layer
- [ ] Supervisor lifecycle management (start/stop/restart Claude Code sessions in tmux)
- [ ] Health monitoring (30-min no-commit timeout, process checks, disk space, push retries)
- [ ] Git sync with conflict delegation to Claude Code for resolution
- [ ] Human activity detection (3 layers: lock file, git state, process detection)
- [ ] Human activity state machine (AUTONOMOUS → HUMAN ACTIVE → COOLDOWN → AUTONOMOUS)
- [ ] Desktop notifications for state transitions

#### Intelligence Layer
- [ ] Team lead protocol (reads STATE.md/ROADMAP.md, spawns teammates, exits cleanly)
- [ ] Developer teammate (GSD phase execution, platform-scoped + shared code with lock)
- [ ] Auditor teammate (cross-platform review, GitHub Issue creation via gh CLI)
- [ ] Researcher teammate (vault management, pattern extraction, health checks)
- [ ] Skills package (/gc:status, /gc:pause, /gc:resume, /gc:triage, /gc:audit, /gc:vault-health)

#### Bootstrap & Coordination
- [ ] Device manifest protocol (.ground-control/devices/{platform}.json)
- [ ] Operational mode detection (Solo → Pending Partner → Collaborative)
- [ ] Automatic mode transitions via git sync
- [ ] Shared code lock protocol (priority hierarchy, TTL, self-healing)
- [ ] Lock symmetry guarantee (parameterized by platform, identical code paths)

#### Knowledge Layer
- [ ] Vault structure (.knowledge/ with patterns, hypotheses, decisions, retrospectives, experiments)
- [ ] YAML frontmatter entry schema with lifecycle metadata
- [ ] Self-optimization lifecycle (active → validated → flagged → archived → superseded)
- [ ] Obsidian integration (wikilinks, auto-symlink detection, cloud sync awareness)

#### Feedback & Issue Resolution
- [ ] GitHub Issue intake (direct creation + structured templates)
- [ ] In-app feedback widget SDK with design-system inheritance
- [ ] Crash report handler (stack trace + context → auto-creates Issue)
- [ ] Autonomous triage (severity/platform/component labels, auto-acknowledgment)
- [ ] Priority routing (P0-P3, interrupt vs. queue behavior)
- [ ] Resolution flow (reproduce → diagnose → fix → test → close → learn)

#### CLI & Packaging
- [ ] `gc init` CLI scaffolding (generates .ground-control/, .github/, .knowledge/, config)
- [ ] Auto-detection of platform, main branch, Obsidian vault location
- [ ] GitHub labels setup (platform:*, audit, severity:*)
- [ ] gc.config.json central configuration

### Out of Scope

- Paid APIs or services — all infrastructure must be free or included in Claude Code Max
- Direct device-to-device communication — coordination is git-only
- Obsidian auto-install — generate vault, user installs Obsidian if desired
- npm/crate registry publishing in v1 — SDK packages are local imports; publishing deferred
- More than 2 devices in v1 — design supports N devices but initial target is 2

## Context

**Architecture:** Three-layer hybrid:
- **Infrastructure (bash):** Supervisor lifecycle, git sync, human detection, health checks
- **Intelligence (Claude Code):** Team lead protocol, agent spawning, GSD workflow integration
- **Knowledge (Obsidian vault):** Pattern sharing, self-optimizing learnings database

**Technology Stack:**
- Node.js / TypeScript — CLI tool (`gc`), feedback SDK (`@ground-control/feedback`)
- Bash — Supervisor scripts, sync, health monitoring (cross-platform via Git Bash on Windows)
- GitHub Actions — CI/CD templates for platform-aware validation
- GitHub CLI (`gh`) — Issue management, PR creation, label management
- Obsidian (optional) — Visual knowledge vault browsing
- Claude Code — Team lead sessions, agent spawning

**First Consumer:** github.com/chendrizzy/Shorty (Tauri + Rust + Svelte desktop app)

**Branching Strategy:**
- `master` — stable code, both platforms pass CI
- `dev/{platform}` — platform-specific development branches (dev/windows, dev/macos)

**GSD Integration:** Builds around the GSD agent workflow framework. Team leads invoke GSD skills (/gsd:execute-phase, /gsd:debug) for structured development.

**Naming:** The design spec uses "swarm" in some references (historical). The canonical name is "Ground Control" with `gc` CLI prefix and `.ground-control/` config directory.

## Constraints

- **Cost**: $0 additional — Claude Code Max subscription only, all infrastructure free tier
- **Dependencies**: GSD agent workflow framework (external, pre-installed)
- **Platforms**: Windows + macOS (initial), design supports N platforms
- **Project-agnostic**: Must scaffold into any repo via `gc init`, no hardcoded project assumptions
- **Design-system inheritance**: UI components (feedback widget) must auto-detect host project's visual design
- **Session granularity**: One GSD phase per Claude Code session — prevents context bloat

## Key Decisions

| Decision | Rationale | Outcome |
|----------|-----------|---------|
| Platform-isolated teams | Minimizes conflicts; each team owns its platform directory | -- Pending |
| Per-phase session granularity | Prevents context bloat; STATE.md provides continuity | -- Pending |
| Bidirectional shared code lock | File-based lock with TTL prevents simultaneous shared code modification | -- Pending |
| Layered human detection (3 layers) | Git state + lock file + process check; any signal pauses dev | -- Pending |
| Obsidian cloud sync via symlink | Repo owns files (git sync); symlink makes vault visible in user's Obsidian | -- Pending |
| Feedback SDK with design-system inheritance | Auto-detects host app CSS variables; zero-config visual cohesion | -- Pending |
| Device manifest protocol for bootstrap | Git-only coordination; each device writes manifest, supervisor reads at cycle start | -- Pending |
| Phase 3 as dogfooding checkpoint | After Phase 3, Ground Control manages its own Phase 4-6 development | -- Pending |

## Evolution

This document evolves at phase transitions and milestone boundaries.

**After each phase transition** (via `/gsd:transition`):
1. Requirements invalidated? -> Move to Out of Scope with reason
2. Requirements validated? -> Move to Validated with phase reference
3. New requirements emerged? -> Add to Active
4. Decisions to log? -> Add to Key Decisions
5. "What This Is" still accurate? -> Update if drifted

**After each milestone** (via `/gsd:complete-milestone`):
1. Full review of all sections
2. Core Value check — still the right priority?
3. Audit Out of Scope — reasons still valid?
4. Update Context with current state

---
*Last updated: 2026-03-22 after initialization*
