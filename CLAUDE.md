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

<!-- GSD:project-start source:PROJECT.md -->
## Project

**Ground Control**

A project-agnostic framework for autonomous, continuous software development across multiple devices and platforms. Ground Control orchestrates Claude Code Max instances (one per platform/device) as team leads, each spawning specialized teammates (Developer, Auditor, Researcher) to build, review, and improve a shared codebase. It handles sync, conflict resolution, cross-platform auditing, knowledge accumulation, and user-reported issue resolution — all within a Claude Code Max subscription and free infrastructure.

**Core Value:** Manage concurrent cross-device development with autonomous progression, cross-platform validation, and post-production maintenance — zero additional cost beyond Claude Code Max.

### Constraints

- **Cost**: $0 additional — Claude Code Max subscription only, all infrastructure free tier
- **Dependencies**: GSD agent workflow framework (external, pre-installed)
- **Platforms**: Windows + macOS (initial), design supports N platforms
- **Project-agnostic**: Must scaffold into any repo via `gc init`, no hardcoded project assumptions
- **Design-system inheritance**: UI components (feedback widget) must auto-detect host project's visual design
- **Session granularity**: One GSD phase per Claude Code session — prevents context bloat
<!-- GSD:project-end -->

<!-- GSD:stack-start source:research/STACK.md -->
## Technology Stack

## Recommended Stack
### Core Runtime & Language
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Node.js | >=22.x LTS | Runtime for CLI + SDK | LTS with native TypeScript type stripping (stable since 22.18.0). Commander 14 requires >=20. Native TS execution eliminates dev-time compilation. | HIGH |
| TypeScript | ~5.7+ | Type system, compile-time safety | Industry standard. Most-used language on GitHub since Aug 2025 (2.6M monthly contributors). Project Corsa (Go port) will deliver ~10x faster builds. | HIGH |
### Build System
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| tsup | ^8.5 | Bundle CLI + SDK for distribution | Zero-config TypeScript bundler powered by esbuild. Outputs ESM + CJS simultaneously. 2285+ dependents on npm. Handles multiple entry points natively (CLI bin + SDK exports). 14x smaller than alternatives. | HIGH |
| tsx | ^4.x | Dev-time TypeScript execution | Runs .ts files 5-10x faster than ts-node via esbuild. Watch mode built in. Use for development; tsup for production builds. | HIGH |
| tsc | (bundled) | Type checking only | Use `tsc --noEmit` in CI for type verification. Do NOT use tsc for compilation — tsup handles that via esbuild. | HIGH |
- **unbuild**: More complex, designed for monorepo library publishing. Overkill for a CLI tool.
- **esbuild directly**: tsup wraps esbuild with sensible defaults (DTS generation, multiple entry points, format switching). Raw esbuild requires manual config for these.
- **tsc for compilation**: 10-100x slower than esbuild. Reserve for type checking only.
- **Node.js native TS**: Good for dev scripts, but doesn't produce distributable bundles. Can't replace a bundler.
### CLI Framework
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Commander.js | ^14.0 | CLI argument parsing, subcommands | 273M weekly downloads. Mature, actively maintained (v15 planned May 2026). First-class TypeScript support via `@commander-js/extra-typings`. Supports subcommands (`gc init`, `gc start`, `gc pause`). Requires Node >=20 (aligned with our >=22 target). | HIGH |
| @commander-js/extra-typings | ^14.0 | Type-safe CLI options | Infers TypeScript types from option/argument definitions. Provides strong typing for `.opts()` and `.action()` parameters without manual type declarations. | HIGH |
- **yargs**: Heavier, more complex API. Commander's `.command()` chaining maps cleanly to `gc <verb>` pattern.
- **citty/unbuild's CLI**: Too new, small ecosystem. Not battle-tested at Commander's scale.
- **oclif**: Framework-level abstraction (plugins, hooks, manifests). Massive overkill for a single CLI tool. Designed for Heroku-scale CLIs.
- **clipanion**: Decorator-based, TypeScript-native. Interesting but niche — 100x fewer downloads than Commander.
### Testing Framework
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Vitest | ^4.1 | Unit + integration testing | 28M weekly downloads. Native TypeScript/ESM support. Jest-compatible API (easy migration). Built-in coverage via `@vitest/coverage-v8`. Projects feature enables separate configs for unit vs integration tests in one process. Watch mode for dev. | HIGH |
- **Jest**: Requires ts-jest or babel transforms for TypeScript. Slower startup. ESM support still experimental. Vitest is the modern successor.
- **node:test**: Built-in but minimal. No watch mode, no coverage integration, no snapshot testing. Fine for simple scripts, insufficient for a framework.
- **mocha + chai**: Requires separate assertion library, separate coverage tool, separate TypeScript transform. Vitest bundles all of this.
### Schema Validation
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Zod | ^3.x | Config validation (`gc.config.json`), manifest schemas, lock file schemas | TypeScript-first with automatic type inference. Define schema once → get runtime validation + TypeScript type. Perfect for validating device manifests, lock files, and config. Zero dependencies. | HIGH |
- **AJV**: Faster raw performance but requires separate TypeScript type definitions. Ground Control validates small config files, not high-throughput API payloads — Zod's DX wins.
- **Joi**: No TypeScript type inference. Requires `@types/joi`. Designed for pre-TypeScript era.
- **TypeBox**: JSON Schema compatible but more verbose. Better when you need cross-language schema sharing (we don't).
### Terminal Output
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| picocolors | ^1.x | Terminal color formatting | 14x smaller than chalk (7 kB vs 101 kB). 2x faster loading. Zero dependencies. Used by PostCSS, Vite, Browserslist. Sufficient for CLI status output — no need for chalk's advanced features. | HIGH |
- chalk@5 is ESM-only (complicates dual CJS/ESM builds)
- Ground Control needs basic colors for status output, not advanced styling
- picocolors is a transitive dependency of Vite/Vitest already — zero additional weight
### Desktop Notifications
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| node-notifier | ^10.x | Cross-platform desktop notifications | Native notifications on macOS (Notification Center) and Windows (SnoreToast). No Electron dependency. Free. Well-established (2198+ dependents). Supports actions, icons, sounds. | MEDIUM |
- **node-toasted-notifier**: Fork with ntfy-toast for Windows. Smaller ecosystem, less battle-tested. Use if node-notifier's Windows support proves insufficient.
- **Native OS commands via bash**: `osascript -e 'display notification'` (macOS) / `powershell [Windows.UI.Notifications]` (Windows). Viable fallback but harder to maintain, no unified API.
- **Electron**: Requires bundling an entire browser runtime. Absurd overhead for notifications.
### File Locking (Application-Level)
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| proper-lockfile | ^4.x | Shared code lock protocol | Uses mkdir strategy — atomic on any filesystem including network mounts. Staleness detection via mtime polling. Cross-platform (Windows + macOS + Linux). Works inter-process and inter-machine. 91.4 benchmark score on Context7. | MEDIUM |
- **lockfile (npm)**: Last published 8+ years ago. Unmaintained. Avoid.
- **os-lock**: Uses fcntl/LockFileEx (OS-level locks). Doesn't survive process crashes cleanly — orphaned locks require manual cleanup. proper-lockfile's mkdir + mtime approach self-heals via staleness detection.
- **Custom implementation**: The design spec's lock protocol (JSON file with TTL in `.planning/shared-lock.json`) is git-tracked and pushed. proper-lockfile handles the local filesystem lock; the git-tracked JSON is application logic on top. Don't conflate these two layers.
### Infrastructure Layer (Bash)
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Bash | >=4.x (Git Bash on Windows) | Supervisor scripts, sync, health monitoring | Cross-platform via Git Bash (pre-installed with Git on Windows). POSIX-compatible subset ensures macOS/Linux compatibility. Thin lifecycle management — no complex logic in bash. | HIGH |
| GNU coreutils | (bundled) | File ops, process management | Available in Git Bash (Windows) and native on macOS/Linux. Use `command -v` to verify tool availability before use. | HIGH |
| tmux | >=3.x | Session management, agent panes | Required for supervisor lifecycle. Available via brew (macOS) and Git Bash/MSYS2 (Windows). Design spec mandates tmux for session management. | HIGH |
| gh CLI | >=2.x | GitHub Issue/PR management | Official GitHub CLI. Free. Supports issue creation, label management, PR workflows. Already authenticated if user uses GitHub. | HIGH |
### CI/CD
| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| GitHub Actions | N/A | Platform-aware CI | Free tier (2000 min/month). Native Windows + macOS runners. Matrix strategy for cross-platform testing. | HIGH |
- `fail-fast: false` — both platforms run to completion regardless of failures
- `shell: bash` on Windows — GitHub Actions supports Git Bash natively
- Matrix `include` for platform-specific env vars and steps
- Conditional steps: `if: matrix.platform == 'windows'` for platform-specific validation
- Cache strategy: `actions/cache` with platform-specific keys
### Supporting Libraries
| Library | Version | Purpose | When to Use | Confidence |
|---------|---------|---------|-------------|------------|
| fs-extra | ^11.x | Enhanced file operations | Recursive copy, ensureDir, JSON read/write. Use for scaffold generation (`gc init`). | HIGH |
| glob / fast-glob | ^3.x / ^3.x | File pattern matching | Vault health checks (find stale entries), scaffold template discovery. | HIGH |
| yaml | ^2.x | YAML frontmatter parsing | Knowledge vault entries use YAML frontmatter. Parse/serialize vault metadata. | HIGH |
| semver | ^7.x | Version comparison | Device manifest version checking, gc version compatibility. | HIGH |
| execa | ^9.x | Process execution from Node.js | Launching Claude Code sessions, running git commands from CLI tool. Cross-platform process spawning with proper signal handling. ESM-only since v6. | MEDIUM |
## Alternatives Considered (Full Matrix)
| Category | Recommended | Alternative | Why Not |
|----------|-------------|-------------|---------|
| Build | tsup | unbuild | Monorepo-oriented, more config. Overkill for single CLI. |
| Build | tsup | esbuild (raw) | No DTS generation, no format switching without manual config. |
| Build | tsup | rollup | Slower, more complex config. Better for frontend bundles. |
| CLI | Commander | yargs | Heavier API, less clean subcommand pattern. |
| CLI | Commander | oclif | Full framework with plugins/hooks. Massive overhead for our needs. |
| CLI | Commander | meow | Minimal — no subcommand support. Would require manual routing. |
| Test | Vitest | Jest | Slower TS support, ESM issues, requires transforms. |
| Test | Vitest | node:test | Too minimal. No watch, no coverage, no snapshots. |
| Validation | Zod | AJV | No TS type inference. Better for high-throughput APIs, not config files. |
| Colors | picocolors | chalk | 14x larger, ESM-only in v5, overkill for status output. |
| Notifications | node-notifier | Electron | Bundles entire browser runtime. Absurd for notifications. |
| Lock | proper-lockfile | lockfile (npm) | Unmaintained (8+ years stale). |
| Lock | proper-lockfile | os-lock | OS-level locks don't self-heal on crash. |
| Process | execa | child_process | No cross-platform signal handling, verbose API, no piping helpers. |
## Dev Dependencies vs Production Dependencies
### Production (shipped with `gc` CLI)
### Dev Only (not shipped)
## Installation
# Production dependencies
# Dev dependencies
## Package.json Configuration
## tsup.config.ts
## vitest.config.ts
## Feedback SDK Stack (Phase 5)
| Technology | Purpose | Notes |
|------------|---------|-------|
| TypeScript | SDK source | Same tsup build pipeline |
| CSS custom properties | Design-system inheritance | Reads host app's `--primary-color`, `--font-family`, etc. |
| No framework dependency | Framework-agnostic widget | Vanilla JS/TS. No React/Svelte/Vue dependency. Must work in any frontend. |
| GitHub REST API (via fetch) | Issue creation | Native `fetch()` (Node 22+). No axios/got needed. `$0 cost`. |
## Sources
### Context7 (HIGH confidence)
- tsup documentation: `/websites/tsup_egoist_dev` — bundle formats, multiple entry points, config
- Commander.js: `/tj/commander.js` — subcommands, TypeScript extra typings, options parsing
- Vitest: `/vitest-dev/vitest` — projects configuration, workspace setup, mixed environments
- proper-lockfile: `/moxystudio/node-proper-lockfile` — mkdir strategy, staleness detection, cross-platform
- node-notifier: `/mikaelbr/node-notifier` — cross-platform notification support
### Official/Verified (HIGH-MEDIUM confidence)
- tsup v8.5.1: https://www.npmjs.com/package/tsup (last published ~4 months ago)
- Commander v14.0.3: https://www.npmjs.com/package/commander (273M weekly downloads, v15 planned May 2026)
- Vitest v4.1.0: https://www.npmjs.com/package/vitest (28M weekly downloads, last published ~10 days ago)
- Node.js native TS: type stripping stable since v22.18.0 (July 2025)
- TypeScript on GitHub: most-used language since Aug 2025 (2.6M monthly contributors)
### WebSearch (MEDIUM confidence)
- picocolors benchmarks: https://github.com/alexeyraspopov/picocolors — 14x smaller, 2x faster than chalk
- tsx performance: https://github.com/privatenumber/tsx — 5-10x faster than ts-node
- Cross-platform bash: https://www.plcourses.com/cross-platform-bash-scripting/
- GitHub Actions matrix: https://codefresh.io/learn/github-actions/github-actions-matrix/
- Zod vs AJV comparison: https://www.bitovi.com/blog/comparing-schema-validation-libraries-ajv-joi-yup-and-zod
<!-- GSD:stack-end -->

<!-- GSD:conventions-start source:CONVENTIONS.md -->
## Conventions

Conventions not yet established. Will populate as patterns emerge during development.
<!-- GSD:conventions-end -->

<!-- GSD:architecture-start source:ARCHITECTURE.md -->
## Architecture

Architecture not yet mapped. Follow existing patterns found in the codebase.
<!-- GSD:architecture-end -->

<!-- GSD:workflow-start source:GSD defaults -->
## GSD Workflow Enforcement

Before using Edit, Write, or other file-changing tools, start work through a GSD command so planning artifacts and execution context stay in sync.

Use these entry points:
- `/gsd:quick` for small fixes, doc updates, and ad-hoc tasks
- `/gsd:debug` for investigation and bug fixing
- `/gsd:execute-phase` for planned phase work

Do not make direct repo edits outside a GSD workflow unless the user explicitly asks to bypass it.
<!-- GSD:workflow-end -->

<!-- GSD:profile-start -->
## Developer Profile

> Profile not yet configured. Run `/gsd:profile-user` to generate your developer profile.
> This section is managed by `generate-claude-profile` -- do not edit manually.
<!-- GSD:profile-end -->
