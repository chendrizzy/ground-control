# Technology Stack

**Project:** Ground Control
**Researched:** 2026-03-22
**Mode:** Ecosystem (validate & strengthen existing stack decisions)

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

**Why tsup over alternatives:**
- **unbuild**: More complex, designed for monorepo library publishing. Overkill for a CLI tool.
- **esbuild directly**: tsup wraps esbuild with sensible defaults (DTS generation, multiple entry points, format switching). Raw esbuild requires manual config for these.
- **tsc for compilation**: 10-100x slower than esbuild. Reserve for type checking only.
- **Node.js native TS**: Good for dev scripts, but doesn't produce distributable bundles. Can't replace a bundler.

### CLI Framework

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Commander.js | ^14.0 | CLI argument parsing, subcommands | 273M weekly downloads. Mature, actively maintained (v15 planned May 2026). First-class TypeScript support via `@commander-js/extra-typings`. Supports subcommands (`gc init`, `gc start`, `gc pause`). Requires Node >=20 (aligned with our >=22 target). | HIGH |
| @commander-js/extra-typings | ^14.0 | Type-safe CLI options | Infers TypeScript types from option/argument definitions. Provides strong typing for `.opts()` and `.action()` parameters without manual type declarations. | HIGH |

**Why Commander over alternatives:**
- **yargs**: Heavier, more complex API. Commander's `.command()` chaining maps cleanly to `gc <verb>` pattern.
- **citty/unbuild's CLI**: Too new, small ecosystem. Not battle-tested at Commander's scale.
- **oclif**: Framework-level abstraction (plugins, hooks, manifests). Massive overkill for a single CLI tool. Designed for Heroku-scale CLIs.
- **clipanion**: Decorator-based, TypeScript-native. Interesting but niche — 100x fewer downloads than Commander.

### Testing Framework

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Vitest | ^4.1 | Unit + integration testing | 28M weekly downloads. Native TypeScript/ESM support. Jest-compatible API (easy migration). Built-in coverage via `@vitest/coverage-v8`. Projects feature enables separate configs for unit vs integration tests in one process. Watch mode for dev. | HIGH |

**Why Vitest over alternatives:**
- **Jest**: Requires ts-jest or babel transforms for TypeScript. Slower startup. ESM support still experimental. Vitest is the modern successor.
- **node:test**: Built-in but minimal. No watch mode, no coverage integration, no snapshot testing. Fine for simple scripts, insufficient for a framework.
- **mocha + chai**: Requires separate assertion library, separate coverage tool, separate TypeScript transform. Vitest bundles all of this.

### Schema Validation

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Zod | ^3.x | Config validation (`gc.config.json`), manifest schemas, lock file schemas | TypeScript-first with automatic type inference. Define schema once → get runtime validation + TypeScript type. Perfect for validating device manifests, lock files, and config. Zero dependencies. | HIGH |

**Why Zod over alternatives:**
- **AJV**: Faster raw performance but requires separate TypeScript type definitions. Ground Control validates small config files, not high-throughput API payloads — Zod's DX wins.
- **Joi**: No TypeScript type inference. Requires `@types/joi`. Designed for pre-TypeScript era.
- **TypeBox**: JSON Schema compatible but more verbose. Better when you need cross-language schema sharing (we don't).

### Terminal Output

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| picocolors | ^1.x | Terminal color formatting | 14x smaller than chalk (7 kB vs 101 kB). 2x faster loading. Zero dependencies. Used by PostCSS, Vite, Browserslist. Sufficient for CLI status output — no need for chalk's advanced features. | HIGH |

**Why picocolors over chalk:**
- chalk@5 is ESM-only (complicates dual CJS/ESM builds)
- Ground Control needs basic colors for status output, not advanced styling
- picocolors is a transitive dependency of Vite/Vitest already — zero additional weight

### Desktop Notifications

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| node-notifier | ^10.x | Cross-platform desktop notifications | Native notifications on macOS (Notification Center) and Windows (SnoreToast). No Electron dependency. Free. Well-established (2198+ dependents). Supports actions, icons, sounds. | MEDIUM |

**Why node-notifier:**
- **node-toasted-notifier**: Fork with ntfy-toast for Windows. Smaller ecosystem, less battle-tested. Use if node-notifier's Windows support proves insufficient.
- **Native OS commands via bash**: `osascript -e 'display notification'` (macOS) / `powershell [Windows.UI.Notifications]` (Windows). Viable fallback but harder to maintain, no unified API.
- **Electron**: Requires bundling an entire browser runtime. Absurd overhead for notifications.

**Risk note:** node-notifier's maintenance cadence has slowed. If it becomes unmaintained, fall back to direct OS command invocation from bash scripts (see Infrastructure Layer below). Monitor at phase implementation time.

### File Locking (Application-Level)

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| proper-lockfile | ^4.x | Shared code lock protocol | Uses mkdir strategy — atomic on any filesystem including network mounts. Staleness detection via mtime polling. Cross-platform (Windows + macOS + Linux). Works inter-process and inter-machine. 91.4 benchmark score on Context7. | MEDIUM |

**Why proper-lockfile:**
- **lockfile (npm)**: Last published 8+ years ago. Unmaintained. Avoid.
- **os-lock**: Uses fcntl/LockFileEx (OS-level locks). Doesn't survive process crashes cleanly — orphaned locks require manual cleanup. proper-lockfile's mkdir + mtime approach self-heals via staleness detection.
- **Custom implementation**: The design spec's lock protocol (JSON file with TTL in `.planning/shared-lock.json`) is git-tracked and pushed. proper-lockfile handles the local filesystem lock; the git-tracked JSON is application logic on top. Don't conflate these two layers.

**Architecture note:** Ground Control uses TWO locking layers:
1. **Local process lock** (proper-lockfile): Prevents two local processes from writing the same file simultaneously.
2. **Distributed coordination lock** (`.planning/shared-lock.json` via git): Coordinates shared code access across devices. This is application-level JSON, not filesystem locking. proper-lockfile guards local writes to this file; git push/pull distributes it.

### Infrastructure Layer (Bash)

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| Bash | >=4.x (Git Bash on Windows) | Supervisor scripts, sync, health monitoring | Cross-platform via Git Bash (pre-installed with Git on Windows). POSIX-compatible subset ensures macOS/Linux compatibility. Thin lifecycle management — no complex logic in bash. | HIGH |
| GNU coreutils | (bundled) | File ops, process management | Available in Git Bash (Windows) and native on macOS/Linux. Use `command -v` to verify tool availability before use. | HIGH |
| tmux | >=3.x | Session management, agent panes | Required for supervisor lifecycle. Available via brew (macOS) and Git Bash/MSYS2 (Windows). Design spec mandates tmux for session management. | HIGH |
| gh CLI | >=2.x | GitHub Issue/PR management | Official GitHub CLI. Free. Supports issue creation, label management, PR workflows. Already authenticated if user uses GitHub. | HIGH |

**Bash cross-platform best practices (CRITICAL for this project):**

1. **Shebang**: Use `#!/usr/bin/env bash` — portable across macOS/Linux/Git Bash
2. **POSIX subset**: Avoid bashisms where possible. Use `[` over `[[`, `$(cmd)` over backticks
3. **Quote everything**: `"$variable"` always — prevents word splitting on paths with spaces (common on Windows: `C:\Users\Some User\`)
4. **Path handling**: Use forward slashes internally. Git Bash translates automatically. Never hardcode `\` separators.
5. **Command existence checks**: `command -v tmux >/dev/null 2>&1 || { echo "tmux required"; exit 1; }`
6. **Platform detection**: `case "$(uname -s)" in MINGW*|MSYS*) platform="windows";; Darwin*) platform="macos";; esac`
7. **Process detection**: `tasklist` (Windows via Git Bash) vs `pgrep` (macOS). Abstract behind a function.
8. **Line endings**: Commit bash scripts with LF (configure `.gitattributes`: `*.sh text eol=lf`)
9. **Temp files**: Use `mktemp` (available in Git Bash) instead of hardcoded `/tmp/` paths
10. **No GNU-only flags**: Avoid `sed -i ''` (macOS) vs `sed -i` (GNU). Use `sed -i.bak` + `rm` as portable pattern.

### CI/CD

| Technology | Version | Purpose | Why | Confidence |
|------------|---------|---------|-----|------------|
| GitHub Actions | N/A | Platform-aware CI | Free tier (2000 min/month). Native Windows + macOS runners. Matrix strategy for cross-platform testing. | HIGH |

**GitHub Actions platform-aware CI pattern:**

```yaml
strategy:
  fail-fast: false  # Don't cancel macOS if Windows fails (and vice versa)
  matrix:
    os: [ubuntu-latest, windows-latest, macos-latest]
    node-version: [22]
    include:
      - os: windows-latest
        platform: windows
        shell: bash  # Use Git Bash on Windows runners
      - os: macos-latest
        platform: macos
        shell: bash
```

Key patterns:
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
```
commander
@commander-js/extra-typings
zod
picocolors
node-notifier
proper-lockfile
fs-extra
yaml
semver
execa
```

### Dev Only (not shipped)
```
tsup
tsx
typescript
vitest
@vitest/coverage-v8
@types/node
@types/fs-extra
@types/proper-lockfile
```

## Installation

```bash
# Production dependencies
npm install commander @commander-js/extra-typings zod picocolors node-notifier proper-lockfile fs-extra yaml semver execa

# Dev dependencies
npm install -D tsup tsx typescript vitest @vitest/coverage-v8 @types/node @types/fs-extra @types/proper-lockfile
```

## Package.json Configuration

```json
{
  "name": "@ground-control/cli",
  "type": "module",
  "bin": {
    "gc": "./dist/cli.js"
  },
  "exports": {
    ".": {
      "import": "./dist/index.js",
      "require": "./dist/index.cjs"
    }
  },
  "scripts": {
    "build": "tsup",
    "dev": "tsx watch src/cli.ts",
    "typecheck": "tsc --noEmit",
    "test": "vitest",
    "test:ci": "vitest run --coverage"
  },
  "engines": {
    "node": ">=22.0.0"
  }
}
```

## tsup.config.ts

```typescript
import { defineConfig } from 'tsup'

export default defineConfig({
  entry: {
    cli: 'src/cli.ts',       // gc CLI entry point
    index: 'src/index.ts',   // SDK/library exports
  },
  format: ['esm', 'cjs'],
  dts: true,
  clean: true,
  target: 'node22',
  banner: {
    // Hashbang for CLI entry
    js: '#!/usr/bin/env node',
  },
})
```

## vitest.config.ts

```typescript
import { defineConfig } from 'vitest/config'

export default defineConfig({
  test: {
    projects: [
      {
        test: {
          name: 'unit',
          include: ['tests/unit/**/*.test.ts'],
        },
      },
      {
        test: {
          name: 'integration',
          include: ['tests/integration/**/*.test.ts'],
          testTimeout: 30000, // Integration tests may spawn processes
        },
      },
    ],
    coverage: {
      provider: 'v8',
      include: ['src/**/*.ts'],
      exclude: ['src/**/*.d.ts'],
    },
  },
})
```

## Feedback SDK Stack (Phase 5)

The feedback SDK (`@ground-control/feedback`) is a separate package with its own stack concerns:

| Technology | Purpose | Notes |
|------------|---------|-------|
| TypeScript | SDK source | Same tsup build pipeline |
| CSS custom properties | Design-system inheritance | Reads host app's `--primary-color`, `--font-family`, etc. |
| No framework dependency | Framework-agnostic widget | Vanilla JS/TS. No React/Svelte/Vue dependency. Must work in any frontend. |
| GitHub REST API (via fetch) | Issue creation | Native `fetch()` (Node 22+). No axios/got needed. `$0 cost`. |

**Anti-decision:** Do NOT use a UI framework for the feedback widget. It must inject into any host app without conflicts. Vanilla custom elements or plain DOM manipulation only.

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
