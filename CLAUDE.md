## Project

**Ground Control**

A project-agnostic framework for autonomous multi-platform development. Orchestrates Claude Code Max instances across devices as team leads that spawn Developer, Auditor, and Researcher teammates. Handles sync, conflict resolution, cross-platform auditing, knowledge accumulation, and user-reported issue resolution.

**Core Value:** Manage concurrent cross-device development with autonomous progression, cross-platform validation, and post-production maintenance — zero additional cost beyond Claude Code Max.

### Architecture

Three-layer hybrid:
- **Infrastructure (bash):** Supervisor lifecycle, git sync, human detection, health checks
- **Intelligence (Claude Code):** Team lead protocol, agent spawning, GSD workflow integration
- **Knowledge (Obsidian vault):** Pattern sharing, self-optimizing learnings database

### Constraints

- Claude Code Max subscription only — no paid APIs or services
- All infrastructure local or free tier (GitHub, Obsidian, git)
- Project-agnostic — must scaffold into any repo via `gc init`
- Design-system inheritance — UI components adapt to host project's visual design
- Builds around the GSD agent workflow framework (external dependency)

### Technology Stack

| Technology | Purpose |
|------------|---------|
| Node.js / TypeScript | CLI tool (`gc`), feedback SDK (`@ground-control/feedback`) |
| Bash | Supervisor scripts, sync, health monitoring |
| GitHub Actions | CI/CD templates for platform-aware validation |
| GitHub CLI (`gh`) | Issue management, PR creation, label management |
| Obsidian (optional) | Visual knowledge vault browsing |
| Claude Code | Team lead sessions, agent spawning |

### Key Design Decisions

| Decision | Rationale |
|----------|-----------|
| Platform-isolated teams | Minimizes conflicts; each team owns its platform directory |
| Per-phase session granularity | Prevents context bloat; STATE.md provides continuity |
| Bidirectional shared code lock | File-based lock with TTL prevents simultaneous shared code modification |
| Layered human detection | Git state + lock file + process check; any signal pauses dev |
| Obsidian cloud sync via symlink | Repo owns files (git sync); symlink makes vault visible in user's Obsidian |
| Feedback SDK with design-system inheritance | Auto-detects host app CSS variables; zero-config visual cohesion |

## Conventions

- Scripts use bash (cross-platform via Git Bash on Windows)
- Config via `gc.config.json` at project root (when imported into a project)
- Skills prefixed with `/gc:` (e.g., `/gc:status`, `/gc:pause`)
- CLI commands prefixed with `gc` (e.g., `gc init`, `gc start`)

## Architecture

See `docs/design.md` for the full design specification.
