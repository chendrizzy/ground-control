# Ground Control — Design Spec

**Date:** 2026-03-22
**Status:** Draft
**Author:** Brainstorming session (human + Claude)
**Repository:** github.com/chendrizzy/ground-control

## 1. Overview

**Ground Control** is a project-agnostic framework for autonomous, continuous software development across multiple devices and platforms. It orchestrates Claude Code Max instances (one per platform/device) as team leads, each spawning specialized teammates (Developer, Auditor, Researcher) to build, review, and improve a shared codebase. The system handles its own sync, conflict resolution, cross-platform auditing, knowledge accumulation, and user-reported issue resolution — all within a Claude Code Max subscription and free infrastructure.

Ground Control builds around the GSD (Get Shit Done) agent workflow framework and is designed to be imported into any project via `gc init`.

### Core Principles

1. **Platform-isolated development** — Each device works on its OS-specific code. Shared code changes use a lock protocol.
2. **Hybrid layers** — Bash handles infrastructure (processes, git, health). Claude handles intelligence (dev, audit, research). Obsidian vault handles knowledge (patterns, learnings, retrospectives).
3. **Per-phase session granularity** — Each Claude Code session runs one complete GSD phase, then exits cleanly. STATE.md provides continuity. Zero context contamination.
4. **Self-healing** — Stale locks auto-expire, stuck sessions get killed, human activity is detected and yielded to automatically.
5. **Project-agnostic** — Every component is parameterized by config, not hardcoded. A single `swarm init` scaffolds the system into any repo.
6. **Design-system inheritance** — UI components (feedback widget) auto-detect and inherit the host project's visual design.

### Cost Model

| Component | Cost |
|-----------|------|
| Claude Code (both devices) | Claude Code Max subscription (existing) |
| GitHub (repo, Issues, CI, PRs) | Free tier |
| Git, gh CLI, tmux | Free / pre-installed |
| Obsidian (vault browsing) | Free for personal use |
| Feedback SDK | Self-hosted, no external services |
| **Total additional cost** | **$0** |

## 2. Architecture — Hybrid Layers

```
┌─ Device (Windows or macOS) ──────────────────────────┐
│                                                       │
│  ┌─ Infrastructure Layer (bash) ───────────────────┐  │
│  │ supervisor.sh — lifecycle, health, sync, push   │  │
│  │ human-detect — git state + lock file + process  │  │
│  │ lock-manager — shared code lock protocol        │  │
│  └─────────────────────────────────────────────────┘  │
│                                                       │
│  ┌─ Intelligence Layer (Claude Code) ──────────────┐  │
│  │ Team Lead — reads protocol, spawns teammates    │  │
│  │ ├── Developer — GSD phases, platform code       │  │
│  │ ├── Auditor — cross-platform review, issues     │  │
│  │ └── Researcher — vault management, patterns     │  │
│  └─────────────────────────────────────────────────┘  │
│                                                       │
│  ┌─ Knowledge Layer (Obsidian vault) ──────────────┐  │
│  │ .knowledge/ — patterns, hypotheses, retros      │  │
│  │ _meta/ — schema, index, health metrics          │  │
│  └─────────────────────────────────────────────────┘  │
│                                                       │
└───────────────────────────────────────────────────────┘
         │                              │
         └──── GitHub (free) ───────────┘
              master, Issues, PRs, CI
```

Both devices mirror this architecture identically. Platform is auto-detected; all behavior is parameterized.

### Shared Services (via GitHub)

- **master branch** — Stable code, both platforms pass CI
- **dev/{platform} branches** — Platform-specific development
- **GitHub Issues** — Cross-audit findings, user-reported bugs, feature requests
- **GitHub Actions CI** — Platform-aware validation (see existing `.github/workflows/ci.yml`)
- **.knowledge/ directory** — Committed to repo, shared via git

## 3. Infrastructure Layer

### 3.1 Supervisor (supervisor.sh)

Thin lifecycle manager. Does NOT make intelligent decisions — that's the Intelligence Layer's job.

**Responsibilities:**
- Start/stop/restart Claude Code sessions
- Health monitoring (30-min no-commit timeout → kill + restart)
- Human activity detection (see Section 5)
- Git sync (fetch, pull, conflict delegation)
- Git push and PR management via `gh` CLI
- Session exit → housekeeping → next session launch

**Session Lifecycle:**
```
supervisor.sh (runs in tmux)
  │
  ├─ Cycle Start
  │   ├─ Sync: git fetch + merge origin/master
  │   ├─ Detect: check human activity (3 layers)
  │   └─ Decision: full cycle / safe mode / blocked
  │
  ├─ Launch Claude Code Session (interactive mode)
  │   │  Prompt: "You are the {platform} team lead.
  │   │           Read STATE.md. Run next phase. Exit when done."
  │   │
  │   └─ Session runs (spawns teammates, does work)
  │       ├─ Developer teammate → GSD phase execution
  │       ├─ Auditor teammate → cross-platform review
  │       └─ Researcher teammate → vault updates
  │
  ├─ Session Exits (naturally or health check kill)
  │   ├─ Push changes to dev/{platform}
  │   ├─ Create/update PR if needed
  │   └─ Log cycle results
  │
  └─ Sleep (poll_interval) → Loop
```

### 3.2 Git Sync (sync.sh)

- `git fetch origin --prune`
- Compare local vs remote master
- If behind: `git merge origin/master --no-edit`
- If conflict: supervisor launches a short Claude Code session with the prompt: "Merge conflicts detected in: {file_list}. Read each conflicted file, resolve preserving both platforms' additions, commit with message 'merge: auto-resolve conflicts via Claude', then exit." Supervisor checks exit code — if non-zero, aborts merge and logs for next cycle retry.
- If clean: proceed

### 3.3 Health Monitoring

| Check | Threshold | Action |
|-------|-----------|--------|
| No git commits | 30 minutes | Kill session, restart |
| Session process not running | Immediate | Restart |
| Disk space low | <1GB | Notify, pause dev |
| Git push fails | 3 retries | Notify, continue locally |

## 4. Intelligence Layer

### 4.1 Team Lead Protocol

Each Claude Code session IS the team lead. It reads a coordination protocol file, assesses the current state, and spawns teammates as Claude Code agents.

**Team Lead Prompt (injected by supervisor):**
```
You are the {platform} team lead for {project_name}.

Read these files:
- .planning/STATE.md (current position)
- .planning/ROADMAP.md (what to work on next)
- ./CLAUDE.md (project conventions)
- .swarm/protocol.md (coordination rules)
- .knowledge/_meta/health.md (vault status)

Check for open GitHub Issues labeled platform:{platform}.

Execute ONE phase:
1. If P0/P1 issues exist → fix them first (spawn Developer teammate)
2. If no urgent issues → run next GSD phase (spawn Developer teammate)
3. Spawn Auditor teammate to review other platform's recent changes
4. Spawn Researcher teammate to update knowledge vault

When all teammates complete, commit results, update STATE.md, and EXIT.
Do NOT continue to the next phase — the supervisor handles session rotation.

If blocked, write blocker to .planning/BLOCKER.md and EXIT.
```

### 4.2 Teammates

**Developer:**
- Spawned as a Claude Code agent with `mode: bypassPermissions`
- Runs GSD workflow: `/gsd:execute-phase` or `/gsd:debug` for issue fixes
- Scope: `platform/{this_platform}/` freely + shared code (with lock)
- Commits atomically, updates STATE.md

**Auditor:**
- Spawned as a Claude Code agent (read-only scope)
- Pulls latest master, diffs other platform's recent changes
- Reviews for: bugs, trait violations, missing cfg guards, shared type breakage
- Creates GitHub Issues via `gh` CLI with structured labels
- Does NOT modify code

**Researcher:**
- Spawned as a Claude Code agent
- Scope: `.knowledge/` directory only
- Analyzes: audit findings (what patterns emerge?), dev commits (what approaches worked?), other platform's patterns (what should we adopt?)
- Updates vault entries: create new patterns, flag stale entries, update reference counts
- Runs vault health check: staleness scan, structure optimization suggestions

### 4.3 Skills Integration

The system provides Claude Code Skills that the team lead and teammates invoke:

| Skill | Purpose |
|-------|---------|
| `/swarm:status` | Show swarm state: current cycle, pending issues, vault health |
| `/swarm:pause` | Drop `.human-active` lock file, pause autonomous dev |
| `/swarm:resume` | Remove lock file, resume autonomous dev |
| `/swarm:triage` | Read new GitHub Issues, apply structured labels |
| `/swarm:audit` | Manually trigger cross-platform audit |
| `/swarm:vault-health` | Run vault health check and optimization |

## 5. Human Activity Detection

### 5.1 Three Detection Layers

**Layer 1 — Lock File:**
- Check for `.human-active` file in repo root
- Created by `swarm pause` or manually
- Auto-expires after 4 hours (desktop notification on expiry)

**Layer 2 — Git State:**
- Uncommitted changes in working tree (`git status --porcelain`)
- Human-authored commits within last 10 minutes (check committer != "swarm-daemon")

**Layer 3 — Process Detection:**
- Check for interactive Claude Code sessions (not spawned by supervisor)
- Platform-specific: `tasklist` (Windows) / `pgrep` (macOS)

### 5.2 Decision Matrix

| Signals Detected | Development | Audit + Sync | Vault Update |
|------------------|-------------|--------------|--------------|
| None (all clear) | Run | Run | Run |
| Lock file only | Paused | Run | Run |
| Git dirty / recent human commits | Paused | Pull only | Run |
| Interactive Claude running | Blocked | Paused | Paused |
| Multiple signals | Blocked | Pull only | Deferred |

### 5.3 State Machine

```
AUTONOMOUS ──(human signal)──→ HUMAN ACTIVE
HUMAN ACTIVE ──(all clear)──→ COOLDOWN (5 min)
COOLDOWN ──(5 min clean)──→ AUTONOMOUS (desktop notification)
COOLDOWN ──(new signal)──→ HUMAN ACTIVE (timer resets)
```

**Resume mechanisms:**
- **Explicit:** `swarm pause --resume` or delete `.human-active` → skips cooldown, resumes immediately
- **Implicit:** All detection layers clear for 5 continuous minutes → resumes with desktop notification
- **Stale safety:** Lock older than 4 hours → auto-expire + notify

## 6. Bootstrap Coordination — Multi-Device Setup Detection

### 6.1 The Problem

Ground Control runs on multiple devices independently. Each device runs `gc init` at a different time. The system needs to know when all devices are set up and ready before activating collaborative features (cross-audit, lock protocol, sync). No direct device-to-device communication is available — only the shared git repo.

### 6.2 Device Manifest Protocol

During `gc init`, each device writes a manifest file and pushes it to master:

```
.ground-control/devices/{platform}.json
```

```json
{
  "platform": "windows",
  "hostname": "DESKTOP-ABC123",
  "initialized": "2026-03-22T15:00:00Z",
  "gc_version": "0.1.0",
  "dev_branch": "dev/windows",
  "status": "ready"
}
```

### 6.3 Operational Modes

The supervisor reads `.ground-control/devices/*.json` at every cycle start to determine the mode:

| Mode | Condition | Behavior |
|------|-----------|----------|
| **Solo** | Only this device's manifest exists | Dev runs normally. Audit skipped. Lock protocol disabled (unnecessary). Vault updates run. |
| **Pending partner** | This device ready, partner not yet | Dev runs. Sync watches for new manifests on master. Log: "Waiting for partner device." |
| **Collaborative** | 2+ device manifests with `status: ready` | Full cycle: dev + audit + sync + lock protocol + vault. Cross-audit targets other platform(s). |

### 6.4 Transition Behavior

- **Solo → Collaborative:** Automatic. Next sync cycle sees new manifest on master → activates full protocol. Desktop notification: "Partner device detected ({platform}). Collaborative mode active."
- **Collaborative → Solo:** If a device manifest is removed or marked `status: offline`, the remaining device falls back to solo mode. Notification: "Partner device offline. Continuing in solo mode."
- **Adding a 3rd+ device:** The manifest protocol supports N devices. Each new `{platform}.json` is detected and integrated. Lock protocol and audit scope expand automatically.

### 6.5 Edge Cases

| Scenario | Handling |
|----------|----------|
| Device B runs `gc init` but never pushes | Device A stays in solo mode — correct behavior (can't collaborate if can't push) |
| Both devices init simultaneously | Both push manifests. Next sync cycle on each device sees the other's manifest → both enter collaborative mode |
| Device goes offline mid-session | No manifest change needed. Sync failures are handled by retry logic. If offline for extended period, human can set `status: offline` in manifest |
| Re-init on same platform | Overwrites existing manifest with updated timestamp and version. No disruption. |

## 7. Shared Code Lock Protocol (activates in Collaborative mode)

### 7.1 Priority Hierarchy

| Priority | Lock Holder | Behavior |
|----------|-------------|----------|
| P1 (absolute) | Human (either device) | All autonomous shared-code work stops. Human lock uses 4-hour TTL. |
| P2 (held) | Autonomous (this device) | This team modifies shared code. Other team skips + pulls next cycle. 15-min TTL. |
| P3 (deferred) | Autonomous (other device) | Lock is busy. Skip shared changes, continue platform-only work. |
| P4 (open) | No lock (free) | First team to need shared code claims the lock. |

### 7.2 Lock File Schema

Location: `.planning/shared-lock.json` (tracked by git)

```json
{
  "owner": "windows | macos | human",
  "type": "autonomous | human",
  "created": "2026-03-22T10:15:00Z",
  "ttl_minutes": 15,
  "files": ["models.rs", "commands.rs"],
  "reason": "Adding LibraryFilter type"
}
```

### 7.3 Self-Healing Rules

- Lock older than TTL → auto-expire
- Lock + no commits for 10 minutes → expire
- Git push includes lock deletion automatically
- Race condition (simultaneous claim) → resolved by git push (second pusher fails, retries next cycle)

### 7.4 Symmetry Guarantee

Both teams use identical code paths. The lock module is parameterized by `platform` (auto-detected). Swapping the platform label produces identical behavior.

## 8. Knowledge Vault

### 7.1 Structure

```
.knowledge/
├── patterns/          # Validated approaches
│   └── {slug}.md
├── hypotheses/        # Ideas to test (autoresearch-ready)
│   └── {slug}.md
├── decisions/         # Architectural choices with rationale
│   └── {slug}.md
├── retrospectives/    # Cycle summaries
│   └── cycle-{NNN}.md
├── experiments/       # (Future) autoresearch results
│   └── {slug}.md
└── _meta/
    ├── schema.md      # Entry template and rules
    ├── index.md       # Auto-generated vault index
    └── health.md      # Staleness metrics, reference counts
```

### 7.2 Entry Schema (YAML Frontmatter)

```yaml
---
type: pattern | hypothesis | decision | retro
status: active | validated | flagged | superseded | archived
confidence: high | medium | low
source: windows-team | macos-team | cross-audit | human
created: 2026-03-22
last_validated: 2026-03-22
reference_count: 0  # auto-updated by researcher
tags: [rust, error-handling, patterns]
supersedes: null  # wikilink if applicable
---

# Title
## Context
## Pattern / Hypothesis / Decision
## Evidence
## Related: [[other-entry]]
```

### 7.3 Self-Optimization Lifecycle

| Transition | Trigger | Effect |
|------------|---------|--------|
| active → validated | Referenced by 3+ other entries | Confidence promoted to high |
| active → flagged | Not validated in 30 days | Added to review queue |
| flagged → archived | Not validated in 90 days | Moved to _archive/ |
| active → superseded | New entry contradicts | Linked to replacement |
| flagged → active | Re-validated by researcher | 30-day timer resets |

**Structural evolution:** When 5+ entries share the same tag, the researcher suggests a subdirectory restructure.

### 7.4 Obsidian Integration

- Vault uses wikilinks (`[[entry-name]]`) for cross-references → creates navigable graph in Obsidian
- `.obsidian/` config (workspace, plugins) generated by `swarm init`, added to `.gitignore`
- `.knowledge/` content committed to repo, shared between devices via git
- Human can open vault in Obsidian anytime for visual exploration — the system manages files, Obsidian is the optional UI

### 7.5 Obsidian Cloud Sync — Auto-Detection + Symlink

The repo's `.knowledge/` directory is the canonical source (synced via git). To make it appear in the user's Obsidian app alongside their existing vaults, `swarm init` auto-detects the user's Obsidian hosting setup and creates a symlink.

**Symlink direction:** Always FROM the Obsidian vault directory TO the repo. Git remains the source of truth.

```
{obsidian_vault_root}/{project}-knowledge  →  {repo}/.knowledge/
```

**Auto-detection priority (checked in order during `swarm init`):**

| Priority | Platform | Location Checked |
|----------|----------|-----------------|
| 1 | Any | Read Obsidian's `obsidian.json` config for known vault paths |
| 2 | macOS | `~/Library/Mobile Documents/iCloud~md~obsidian/Documents/` |
| 3 | macOS | `~/Dropbox/Obsidian/` |
| 4 | Windows | `%USERPROFILE%/OneDrive/Obsidian/` |
| 5 | Windows | `%USERPROFILE%/Dropbox/Obsidian/` |
| 6 | Any | `~/Obsidian/` (common local default) |
| 7 | Fallback | Prompt user: "Where do you keep your Obsidian vaults? (or press Enter to skip)" |

**`swarm init` flow:**
1. Detect Obsidian vault root using priority list above
2. If found → create symlink `{vault_root}/{project_name}-knowledge → {repo}/.knowledge/`
3. Store detected path in `swarm.config.json` under `vault.obsidian_root` (no re-prompt on future runs)
4. If not found and user skips → vault works in-repo only, symlink can be added later via `swarm vault --link`

**Safety rules:**
- Symlink points FROM Obsidian TO repo (never reverse) — git owns the data
- If symlink target already exists (re-init), verify it points to the correct repo before overwriting
- Cloud sync (iCloud/OneDrive/Dropbox) sees symlink target content and syncs it — but git push/pull is what moves data between development devices
- `.obsidian/` workspace config is per-device (gitignored), so each device can have its own Obsidian layout preferences

## 9. User Feedback Collection + Autonomous Resolution

### 8.1 Pipeline

```
User Reports → Intake → Triage → Route → Fix → Verify → Close → Notify User
                                    ↓
                              Knowledge Vault (pattern captured)
```

### 8.2 Intake Channels

| Channel | How It Works | Cost |
|---------|-------------|------|
| GitHub Issues | Direct creation with structured templates | Free |
| In-App Widget | Lightweight UI button → captures system info + screenshot → creates Issue via API | Free (SDK) |
| Crash Reports | Panic/crash handler → stack trace + context → auto-creates Issue | Free (built-in) |
| Error Telemetry | Aggregate error counts → threshold exceeded → auto-creates Issue | Free (local) |

All channels normalize to a GitHub Issue with structured metadata (OS, version, platform, component, description, repro steps).

### 8.3 Autonomous Triage

The triage agent (Claude Code, invoked during each cycle) reads new issues and applies:
- **Severity label:** P0 (critical) through P3 (low) based on description analysis
- **Platform label:** From system info metadata
- **Component label:** From reported component or Claude's analysis
- **Auto-acknowledgment:** Posts a comment confirming receipt and classification

### 8.4 Priority Routing

| Severity | Response Time | Swarm Behavior |
|----------|--------------|----------------|
| P0 — Critical | Next cycle | Interrupts development. Fix runs FIRST. |
| P1 — High | Within 3 cycles | Queued ahead of feature work. |
| P2 — Medium | Within 10 cycles | Fixed during normal fix-issues phase. |
| P3 — Low | Backlog | Fixed when no higher-priority work. |

### 8.5 Resolution Flow

1. Developer teammate receives issue context
2. Reproduce: read repro steps, analyze relevant code
3. Diagnose: identify root cause using `/gsd:debug` flow
4. Fix: implement fix with atomic commit referencing issue number
5. Test: CI validates fix on target platform + cross-platform check
6. Close: `gh issue close` with resolution comment explaining the fix
7. Learn: Researcher captures fix pattern in `.knowledge/patterns/`

### 8.6 Feedback SDK

**Design-system inheritance (zero-config default):**
- Widget reads host app's CSS custom properties (`--primary-color`, `--font-family`, `--border-radius`, etc.)
- Falls back to computed style detection (light/dark mode, base font)
- Final fallback: OS-native styling (system fonts, platform controls)
- Config override available but never required
- Headless mode: expose submission API only, no UI — project builds its own

**Packages (Phase 5 = local integration; publishing = Phase 6 stretch goal):**
- `@swarm/feedback` (npm) — TypeScript/JavaScript frontend SDK
- `swarm-feedback` (crate) — Rust backend crash handler
- Both are project-agnostic: configured with repo name + component name
- Phase 5 wires the SDK into the host project locally (file-based import). npm/crate publishing to registries is deferred to Phase 6 (CLI scaffolding + packaging) to avoid scoping Phase 5 with registry/publishing concerns.

## 10. Turnkey Scaffolding

### 9.1 CLI Tool

```bash
npx @swarm/cli init
```

**What it generates:**
- `.swarm/` — config, protocol, supervisor scripts
- `.github/workflows/ci.yml` — platform-aware CI (if not exists)
- `.github/ISSUE_TEMPLATE/` — structured bug report + feedback templates
- `.github/pull_request_template.md` — platform scope checklist
- `.knowledge/` — vault structure with _meta/ seed files
- `.gitignore` updates — `.obsidian/`, `.human-active`, sync logs
- GitHub labels — `platform:windows`, `platform:macos`, `audit`, severity labels
- `swarm.config.json` — central configuration

**Inputs (3 required, rest auto-detected):**
1. Repo path
2. Platform (auto-detected from OS)
3. Main branch name (auto-detected from git)

### 9.2 Configuration

```json
{
  "project": "auto-detected",
  "repo": "owner/repo",
  "main_branch": "master",
  "platform": "auto",
  "poll_interval_seconds": 120,
  "session": {
    "granularity": "phase",
    "health_timeout_minutes": 30,
    "max_retries": 3
  },
  "human_detection": {
    "lock_ttl_hours": 4,
    "cooldown_minutes": 5,
    "git_dirty_check": true,
    "process_check": true
  },
  "lock": {
    "ttl_minutes": 15,
    "stale_commit_timeout_minutes": 10
  },
  "feedback": {
    "enabled": true,
    "theme": "auto",
    "channels": ["github-issues", "in-app-widget", "crash-reports"],
    "triage_auto_ack": true
  },
  "vault": {
    "enabled": true,
    "stale_days": 30,
    "archive_days": 90,
    "restructure_threshold": 5
  },
  "notifications": {
    "desktop": true,
    "on_sync_conflict": true,
    "on_audit_issue": true,
    "on_phase_complete": true,
    "on_human_resume": true
  }
}
```

### 9.3 Skills Package

Distributed as a Claude Code Skills package. Any project with `.swarm/` config gets these skills automatically:

- `/swarm:status` — current cycle state
- `/swarm:pause` / `/swarm:resume` — human activity control
- `/swarm:triage` — process new issues
- `/swarm:audit` — trigger cross-platform review
- `/swarm:vault-health` — run vault optimization

## 11. Autonomous Validation — Tiered UAT

Ground Control minimizes human testing by leveraging the two-device architecture as a native platform validation system and automating as much UAT as possible.

### 11.1 Validation Tiers

| Tier | What | How | Human Needed? |
|------|------|-----|---------------|
| **T1 — Automated** | Unit tests, type checks, lint, build | `cargo test`, `pnpm build`, `tsc --noEmit` — runs every commit via CI | No |
| **T2a — Behavioral** | App responds correctly to inputs | WebDriver/Playwright drives the running app: click, type, assert DOM state | No |
| **T2b — Visual** | UI renders correctly, no layout breaks | Screenshot capture + pixel-diff against baselines + Claude multimodal analysis | No |
| **T2c — Interaction flows** | Full user journeys work end-to-end | Scripted multi-step flows (launch → navigate → interact → verify) with DOM + screenshot assertions at each step | No |
| **T3 — Platform-verified** | "Does this work on real Windows/macOS?" | Each device runs its platform tests natively. `dev/windows` runs ON Windows, `dev/macos` runs ON macOS. The two-device architecture IS the platform validation. | No |
| **T4 — Human-gated** | Subjective UX, "does this feel right?" | Batched into UAT queue, human reviews between cycles via `/gc:verify` | Yes (batched) |

### 11.2 T2 Deep Dive — Automated App Interaction + Visual Validation

T2 is the most technically interesting tier. It replaces the "human clicks through the app" testing pattern with three autonomous layers:

**T2a — Behavioral testing (headless, DOM-based):**
- Tauri apps expose their webview via `tauri-driver` (WebDriver protocol) or Playwright with the webview target
- Tests drive the actual running app: click buttons, type in search fields, toggle filters, navigate between views
- Assertions are DOM-based: "element `#search-results` contains 5 children", "element `.baseline-row` has `display: none`"
- Example tests:
  - Type "zoom" in library search → assert results container has children from multiple apps
  - Click "Hide common shortcuts" toggle → assert all `.is-baseline` rows are hidden
  - Open library from tray → assert library window is visible and sidebar has >0 app entries
- Runs headless (no display needed), fully autonomous, fast (<30s per test suite)

**T2b — Visual validation (screenshot + AI analysis):**
- At key states during T2a flows, Playwright captures full-page screenshots
- **Pixel-diff regression detection:** Compare against known-good baseline screenshots stored in `.ground-control/visual-baselines/`. Flag if diff exceeds threshold (e.g., >2% pixel difference). Catches: broken layouts, missing icons, CSS regressions, rendering glitches.
- **AI visual analysis (Claude multimodal):** When pixel-diff flags a change OR on first run (no baseline), the supervisor's Claude session reads the screenshot and evaluates:
  - "Are shortcuts displayed in grouped columns?"
  - "Is text readable against the background?"
  - "Are there overlapping elements or layout breaks?"
  - "Does the UI match light/dark mode correctly?"
- Claude's assessment is structured (pass/fail per criterion) and logged. Failed items enter the fix pipeline.
- Baseline screenshots are updated automatically when changes are intentional (tied to commits that modify UI files).

**T2c — Interaction flow testing (multi-step journeys):**
- Scripted end-to-end flows that simulate real user sessions:
  1. Launch app → verify tray icon appears
  2. Click "Open Library" in tray → verify library window opens
  3. Wait for scan to complete → verify app list populates
  4. Select an app → verify shortcuts display
  5. Type search query → verify results filter
  6. Toggle baseline filter → verify common shortcuts hide/show
  7. Close library → verify window closes without crash
- Each step captures: DOM state assertions + screenshot + timing
- Catches state machine bugs, navigation errors, and lifecycle issues that unit tests cannot

**Framework integration (project-agnostic):**
- Ground Control provides a test template generator: `gc init --tests` creates a starter test suite
- For Tauri apps: auto-detects `tauri.conf.json`, generates Playwright + tauri-driver config
- For web apps: generates standard Playwright config
- For CLI tools: generates input/output assertion scripts
- Visual baselines stored in `.ground-control/visual-baselines/{platform}/` — platform-specific since rendering differs between Windows and macOS

### 11.2 How T3 Replaces Manual Platform Testing

Traditional cross-platform testing requires a human to build on Platform A, then manually test on Platform B. Ground Control eliminates this:

1. Windows device builds + runs `cargo test` → tests execute against real Win32 APIs, real PE parsing, real registry access
2. macOS device builds + runs `cargo test` → tests execute against real Accessibility APIs, real plist parsing, real .app bundles
3. Cross-audit catches platform-specific regressions: Auditor on Windows reviews macOS code for trait violations (and vice versa)
4. CI gate on PRs to master requires BOTH platforms to pass

**The devices are not simulators — they are the real target platforms.** Every autonomous cycle is a platform integration test.

### 11.3 Human-Gated UAT Queue

Items that genuinely need human eyes are collected, not blocking:

- Each cycle appends to `.ground-control/uat-queue.json`
- Items include: description, priority, platform, originating phase/plan
- Desktop notification when queue reaches threshold: "5 items need your review — run `/gc:verify`"
- Human runs `/gc:verify` at their convenience → walks through items → marks pass/fail
- Failed items auto-create GitHub Issues and enter the fix pipeline
- Autonomous development continues unblocked while UAT items wait

### 11.4 Component Testing

| Component | Test Approach |
|-----------|--------------|
| Supervisor lifecycle | Integration test: start/stop/restart cycle in tmux |
| Human detection | Unit test: mock git status, lock files, process list |
| Lock protocol | Unit test: claim/release/expire/race scenarios |
| Sync + conflict resolution | Integration test: create merge conflict, verify resolution |
| Triage agent | Unit test: sample issues → verify label assignment |
| Vault health | Unit test: create entries with various ages → verify lifecycle transitions |
| Feedback SDK | Unit test: submit → verify Issue creation via mock |
| CI workflow | GitHub Actions validates on actual runners |
| End-to-end | Two tmux sessions simulating both devices on same machine |

## 12. Implementation Phases

| Phase | What | Depends On |
|-------|------|-----------|
| 1 | Supervisor + sync + human detection | Nothing |
| 2 | Team lead protocol + agent spawning + Skills | Phase 1 |
| 3 | Lock protocol + cross-audit | Phase 2 |
| 4 | Knowledge vault + researcher teammate | Phase 2 |
| 5 | Feedback SDK + triage + resolution pipeline | Phase 3 |
| 6 | CLI scaffolding (`swarm init`) + packaging | All above |

## 13. Open Questions

1. **Obsidian auto-install** — Should `swarm init` install Obsidian automatically via winget/brew, or just generate the vault and let the user install Obsidian if they want the visual browser?
2. **Multi-repo support** — Should the system support monorepo setups where platform code lives in separate packages?
3. **More than 2 devices** — The design supports N devices (each with a platform label). Should we plan for 3+ from the start?

---

*Spec generated from brainstorming session 2026-03-22*
*Visual diagrams: .superpowers/brainstorm/3505-1774183608/*
