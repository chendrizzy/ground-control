# Phase 6: CLI & Packaging - Research

**Researched:** 2026-03-23
**Domain:** CLI scaffolding tool (Commander.js + tsup), cross-platform symlinks, GitHub Actions CI generation, GitHub label automation
**Confidence:** HIGH

## Summary

Phase 6 packages all Ground Control components (built in Phases 1-5) into a distributable CLI tool. The `gc` command uses Commander.js v14 with subcommands (`init`, `start`, `stop`, `status`). The core `gc init` command scaffolds `.ground-control/`, `.github/`, `.knowledge/`, `gc.config.json`, GitHub labels, and an Obsidian vault symlink into any target repo. The `gc init --tests` flag adds Playwright test scaffolding with host project type auto-detection.

The project already has 32 scaffold-source files across `.ground-control/scripts/`, `.ground-control/skills/`, `.ground-control/prompts/`, `.ground-control/gc-config/`, and `.github/ISSUE_TEMPLATE/`. The CLI's job is to copy these into a target repo, generate platform-aware CI workflows, create a PR template, set up GitHub labels via `gh`, detect and symlink Obsidian vaults, and write a default `gc.config.json`. tsup bundles the CLI for distribution with a `#!/usr/bin/env node` shebang via its `banner` option.

**Primary recommendation:** Structure the CLI as `src/cli/` with Commander.js v14 + @commander-js/extra-typings. Use fs-extra for recursive copy operations. Bundle with tsup using a dedicated CLI entry point. Scaffold files are embedded in the package (copied from the repo's own `.ground-control/` at build time or referenced at runtime).

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- D-01: CLI built with Commander.js v14 + @commander-js/extra-typings for type-safe options
- D-02: Entry point: `gc` command with subcommands `init`, `start`, `stop`, `status`
- D-03: Built with tsup for dual ESM/CJS distribution
- D-04: Installed globally via npm: `npm install -g ground-control`
- D-05: `gc init` creates: `.ground-control/` (scripts, skills, prompts, protocol.md, gc-config/), `.github/` (issue templates, CI workflows, PR template), `.knowledge/` (vault structure), `gc.config.json`
- D-06: Auto-detects platform from `$OSTYPE` (windows/macos/linux)
- D-07: Auto-detects main branch from `git symbolic-ref refs/remotes/origin/HEAD` with fallback to `main`
- D-08: Auto-detects Obsidian vault location: check obsidian.json, then platform-specific default paths, then fallback prompt
- D-09: Creates symlink from Obsidian vault to repo's `.knowledge/` directory
- D-10: Sets up GitHub labels via `gh label create --force`: platform:windows, platform:macos, audit, severity:P0-P3
- D-11: Generates `gc.config.json` with all sections and sensible defaults
- D-12: Generates starter test suite based on host project type (auto-detect: Tauri, web app, Node.js CLI)
- D-13: Creates `.ground-control/visual-baselines/{platform}/` directory structure
- D-14: Generates Playwright config if web/Tauri project detected
- D-15: CI template includes T1 (unit tests, lint, build) + T2 (Playwright tests) tiers
- D-16: Workflow at `.github/workflows/gc-validation.yml` -- matrix strategy for windows + macos
- D-17: `fail-fast: false` so both platforms run to completion
- D-18: `shell: bash` on Windows (GitHub Actions supports Git Bash natively)
- D-19: Steps: checkout -> install -> T1 tests -> T2 tests (if test infrastructure exists)
- D-20: `.github/pull_request_template.md` with platform scope checklist, test results, cross-platform impact assessment
- D-21: `gc start` launches supervisor.sh in a tmux session
- D-22: `gc stop` kills the tmux session gracefully

### Claude's Discretion
- Exact Commander.js option definitions and help text
- Scaffold file copying vs template generation approach
- Obsidian detection path list per platform
- CI workflow caching strategy
- Test scaffolding template content

### Deferred Ideas (OUT OF SCOPE)
- npm publish workflow -- v2
- Obsidian auto-install via winget/brew -- v2 (KNOW-01)
- N>2 device support -- v2
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| CLI-01 | `gc init` scaffolds `.ground-control/`, `.github/`, `.knowledge/`, config into any repo | Commander.js subcommand pattern + fs-extra recursive copy + template generation for CI/PR |
| CLI-02 | Auto-detects platform from OS, main branch from git | `process.platform` mapping + `git symbolic-ref` with fallback chain |
| CLI-03 | Auto-detects Obsidian vault location (priority list) | obsidian.json paths per platform + directory existence checks |
| CLI-04 | Creates symlink from Obsidian vault directory to repo's `.knowledge/` | `fs.symlink` with `junction` type on Windows, `dir` on macOS |
| CLI-05 | Sets up GitHub labels via gh CLI | `gh label create --force` with color/description for each label |
| CLI-06 | Generates `gc.config.json` central configuration with sensible defaults | Existing GcConfigSchema with `.default({})` produces all defaults via Zod |
| CLI-07 | GitHub Actions CI template for platform-aware validation | Matrix strategy `[windows-latest, macos-latest]` with `fail-fast: false` |
| CLI-08 | PR template with platform scope checklist | Static markdown template generation |
| VALI-08 | `gc init --tests` generates starter test suite with Playwright/tauri-driver auto-detection | Host project type detection (tauri.conf.json, package.json scripts) + Playwright config generation |
</phase_requirements>

## Standard Stack

### Core (already in project -- extend, do not replace)
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Commander.js | 14.0.3 | CLI framework with subcommands | 273M weekly downloads. Type-safe via extra-typings. `.command()` chaining maps to `gc <verb>`. |
| @commander-js/extra-typings | 14.0.0 | Type inference for CLI options | Infers TS types from option/argument definitions. Must match Commander major.minor. |
| tsup | 8.5.1 | Bundle CLI for distribution | Already used for feedback SDK. Zero-config, handles shebang via `banner` option. |
| picocolors | 1.1.1 | Terminal colors | Already a dependency. 14x smaller than chalk. |
| Zod | 3.24.x | Config validation | Already a dependency. GcConfigSchema already defined with all defaults. |

### New Dependencies Required
| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| fs-extra | 11.3.4 | Recursive copy, ensureDir, JSON read/write | Scaffold generation needs recursive directory copy. 200M+ weekly downloads. |
| execa | 9.6.1 | Cross-platform process execution | For `gc start` (launch tmux), `gc stop` (kill tmux), git commands. ESM-only. |
| semver | 7.7.4 | Version comparison | Device manifest version checking, gc version compatibility. |

### Already Available (dev dependencies)
| Library | Version | Purpose |
|---------|---------|---------|
| tsx | 4.19.x | Dev-time TS execution |
| TypeScript | 5.7.x | Type checking |
| Vitest | 4.1.x | Testing |

### Alternatives Considered
| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| fs-extra | Node.js fs/promises (cp, mkdir) | Node 22 has `fs.cp` with `recursive: true` -- viable but lacks `ensureDir`, `outputJson`, `pathExists` helpers. fs-extra is safer for scaffold generation. |
| execa | child_process | No cross-platform signal handling, verbose API. execa handles Windows cmd wrapping automatically. |
| Template files embedded in dist | Runtime file references | Embedded templates are self-contained when installed globally. Runtime references break when installed outside the repo. |

**Installation:**
```bash
npm install commander@14.0.3 @commander-js/extra-typings@14.0.0 fs-extra@11.3.4 execa@9.6.1 semver@7.7.4
npm install -D @types/fs-extra @types/semver
```

## Architecture Patterns

### Recommended Project Structure
```
src/
  cli/
    index.ts           # Main entry: program definition, subcommand registration
    commands/
      init.ts          # gc init -- scaffold orchestration
      start.ts         # gc start -- launch supervisor in tmux
      stop.ts          # gc stop -- kill tmux session
      status.ts        # gc status -- read and display state
    scaffolders/
      ground-control.ts  # Copy scripts/, skills/, prompts/, protocol.md, gc-config/
      github.ts          # Generate CI workflow, PR template, issue templates
      knowledge.ts       # Create .knowledge/ vault structure with seed files
      config.ts          # Generate gc.config.json with defaults
      labels.ts          # Set up GitHub labels via gh CLI
      obsidian.ts        # Detect vault, create symlink
      tests.ts           # gc init --tests: detect project type, generate test scaffold
    lib/
      detect.ts        # Platform detection, main branch detection, project type detection
      symlink.ts       # Cross-platform symlink creation (junction on Windows)
      templates.ts     # Template file content (embedded strings or bundled files)
```

### Pattern 1: Commander.js Subcommand Registration

**What:** Define the `gc` program with subcommands using Commander.js v14 + extra-typings.
**When to use:** Main CLI entry point.

```typescript
// src/cli/index.ts
import { Command } from '@commander-js/extra-typings';

const program = new Command()
  .name('gc')
  .description('Ground Control -- autonomous multi-platform development framework')
  .version('0.1.0');

program
  .command('init')
  .description('Scaffold Ground Control into the current repository')
  .option('--tests', 'Generate starter test suite with auto-detected framework')
  .option('--skip-labels', 'Skip GitHub label setup')
  .option('--skip-obsidian', 'Skip Obsidian vault detection and symlink')
  .action(async (opts) => {
    // opts is fully typed: { tests?: boolean, skipLabels?: boolean, skipObsidian?: boolean }
    const { initCommand } = await import('./commands/init.js');
    await initCommand(opts);
  });

program
  .command('start')
  .description('Launch supervisor in a tmux session')
  .action(async () => {
    const { startCommand } = await import('./commands/start.js');
    await startCommand();
  });

program
  .command('stop')
  .description('Stop the supervisor tmux session')
  .action(async () => {
    const { stopCommand } = await import('./commands/stop.js');
    await stopCommand();
  });

program
  .command('status')
  .description('Show Ground Control operational status')
  .action(async () => {
    const { statusCommand } = await import('./commands/status.js');
    await statusCommand();
  });

program.parse();
```

**Confidence:** HIGH -- Commander.js v14 API is stable and well-documented.

### Pattern 2: Scaffold Orchestration (gc init)

**What:** Orchestrate all scaffold steps in sequence with progress reporting.
**When to use:** The `gc init` command handler.

```typescript
// src/cli/commands/init.ts
import pc from 'picocolors';

interface InitOptions {
  tests?: boolean;
  skipLabels?: boolean;
  skipObsidian?: boolean;
}

export async function initCommand(opts: InitOptions): Promise<void> {
  const cwd = process.cwd();

  // Step 1: Auto-detect
  console.log(pc.cyan('Detecting environment...'));
  const platform = detectPlatform();
  const mainBranch = await detectMainBranch(cwd);
  console.log(`  Platform: ${pc.green(platform)}`);
  console.log(`  Main branch: ${pc.green(mainBranch)}`);

  // Step 2: Scaffold directories
  console.log(pc.cyan('Scaffolding .ground-control/...'));
  await scaffoldGroundControl(cwd);

  // Step 3: GitHub setup
  console.log(pc.cyan('Setting up .github/...'));
  await scaffoldGitHub(cwd, mainBranch);

  // Step 4: Knowledge vault
  console.log(pc.cyan('Creating .knowledge/ vault...'));
  await scaffoldKnowledge(cwd);

  // Step 5: Config
  console.log(pc.cyan('Generating gc.config.json...'));
  await scaffoldConfig(cwd, platform);

  // Step 6: Device manifest
  console.log(pc.cyan('Writing device manifest...'));
  await writeDeviceManifest(cwd, platform);

  // Step 7: Labels (optional)
  if (!opts.skipLabels) {
    console.log(pc.cyan('Setting up GitHub labels...'));
    await setupLabels();
  }

  // Step 8: Obsidian (optional)
  if (!opts.skipObsidian) {
    console.log(pc.cyan('Detecting Obsidian vault...'));
    await setupObsidianSymlink(cwd, platform);
  }

  // Step 9: Tests (optional)
  if (opts.tests) {
    console.log(pc.cyan('Generating test scaffold...'));
    await scaffoldTests(cwd, platform);
  }

  console.log(pc.green('\nGround Control initialized successfully!'));
}
```

**Confidence:** HIGH -- follows standard CLI scaffold patterns.

### Pattern 3: Cross-Platform Symlink Creation

**What:** Create directory symlinks that work on both Windows and macOS.
**When to use:** Obsidian vault linking (CLI-04).

```typescript
// src/cli/lib/symlink.ts
import { symlink, readlink, lstat } from 'node:fs/promises';
import { resolve } from 'node:path';

export async function createDirectorySymlink(
  target: string,    // Where the symlink points TO (repo's .knowledge/)
  linkPath: string,  // Where the symlink IS CREATED (Obsidian vault dir)
): Promise<void> {
  const absoluteTarget = resolve(target);

  // Check if symlink already exists
  try {
    const stats = await lstat(linkPath);
    if (stats.isSymbolicLink()) {
      const existing = await readlink(linkPath);
      if (resolve(existing) === absoluteTarget) {
        return; // Already correct
      }
    }
    throw new Error(`Path already exists and is not a symlink: ${linkPath}`);
  } catch (err: any) {
    if (err.code !== 'ENOENT') throw err;
  }

  // On Windows, use 'junction' -- does not require admin privileges
  // On macOS/Linux, use 'dir'
  const type = process.platform === 'win32' ? 'junction' : 'dir';
  await symlink(absoluteTarget, linkPath, type);
}
```

**Key detail:** Windows junctions require absolute paths (Node.js auto-normalizes when type is `junction`). Junctions do NOT require admin privileges, unlike directory symlinks on Windows. This is critical for usability.

**Confidence:** HIGH -- verified from Node.js v25 official docs.

### Pattern 4: tsup CLI Bundle Configuration

**What:** Configure tsup to build the CLI with shebang and proper entry points.
**When to use:** Build configuration.

```typescript
// tsup.config.ts (updated for CLI)
import { defineConfig } from 'tsup';

export default defineConfig([
  // CLI entry
  {
    entry: { cli: 'src/cli/index.ts' },
    format: ['esm'],
    dts: false,           // CLI does not need type declarations
    clean: true,
    sourcemap: true,
    target: 'node22',
    banner: {
      js: '#!/usr/bin/env node',
    },
    outDir: 'dist',
  },
  // Feedback SDK (existing, separate config)
  {
    entry: {
      index: 'packages/feedback/src/index.ts',
      headless: 'packages/feedback/src/headless.ts',
    },
    format: ['esm', 'cjs'],
    dts: true,
    clean: false,         // Do not clean -- CLI build already did
    sourcemap: true,
    target: 'es2022',
    outDir: 'packages/feedback/dist',
  },
]);
```

**package.json additions:**
```json
{
  "bin": {
    "gc": "./dist/cli.js"
  }
}
```

**Confidence:** HIGH -- tsup `banner` option for shebang is well-documented. The feedback SDK already uses tsup in this project.

### Pattern 5: Template Embedding Strategy

**What:** Decide how scaffold files are included in the distributed package.
**When to use:** Architecture decision for `gc init` file copying.

**Recommendation: Hybrid approach.**

1. **Static files** (scripts, skills, prompts, protocol.md): Copy from a `templates/` directory that ships with the npm package. At build time, these are just files in the package -- no bundling needed.
2. **Generated files** (gc.config.json, CI workflow, PR template, device manifest): Generate from TypeScript code using template literals. This allows dynamic values (platform, main branch, project name).
3. **Existing files** (issue templates): Copy from `templates/.github/`.

The `templates/` directory in the npm package mirrors the scaffold output:
```
templates/
  ground-control/
    scripts/          # Copied from .ground-control/scripts/
    skills/           # Copied from .ground-control/skills/
    prompts/          # Copied from .ground-control/prompts/
    gc-config/        # Copied from .ground-control/gc-config/
    protocol.md       # Copied from .ground-control/protocol.md
  github/
    ISSUE_TEMPLATE/   # Copied from .github/ISSUE_TEMPLATE/
  knowledge/          # Vault seed structure
```

At `gc init` runtime:
- `fs-extra.copy(templateDir, targetDir)` for static files
- Template functions for generated files (CI YAML, PR template, config JSON)

**Confidence:** MEDIUM -- this is a Claude's Discretion area. The hybrid approach balances simplicity with flexibility.

### Anti-Patterns to Avoid
- **Hardcoding paths to the repo's own `.ground-control/`:** When installed globally via npm, the CLI will not be in the ground-control repo. Templates must be bundled with the package.
- **Using `fs.symlink` with `dir` type on Windows:** Requires admin privileges. Always use `junction` on Windows.
- **Synchronous file operations in the CLI:** Use async fs operations throughout. The CLI does I/O-heavy work (copy many files, run git commands, call gh CLI).
- **Generating CI workflow as a JS object then serializing to YAML:** YAML generation is error-prone with edge cases (multiline strings, anchors). Use a template literal with the exact YAML content.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Recursive directory copy | Custom walk + copy | `fs-extra.copy()` | Handles permissions, symlinks, filtering. Edge cases with nested dirs. |
| CLI argument parsing | Manual argv parsing | Commander.js | Handles help text, validation, subcommands, error messages. |
| Cross-platform process spawning | `child_process.exec` | execa | Handles Windows cmd wrapping, signal forwarding, stream handling. |
| Config default merging | Manual deep merge | Zod `.default({})` + `.parse({})` | Already built -- GcConfigSchema produces all defaults from empty input. |
| YAML serialization for CI | JS object to YAML converter | Template literal string | CI workflow YAML has exact formatting needs. Template literal is more maintainable. |
| GitHub label colors | Custom color scheme | Established GitHub label conventions | Use standard colors: red for P0, orange for P1, yellow for P2, blue for platform. |

**Key insight:** The CLI is a packaging and distribution concern. All business logic already exists in bash scripts and TypeScript schemas from Phases 1-5. The CLI copies and generates -- it should not contain business logic.

## Common Pitfalls

### Pitfall 1: Global Install Path Resolution
**What goes wrong:** `gc init` tries to find template files relative to `process.cwd()` or `__dirname` and fails when installed globally because the package is in a global npm prefix directory.
**Why it happens:** During development, templates are in the repo. After `npm install -g`, they are in `node_modules/ground-control/templates/`.
**How to avoid:** Use `import.meta.dirname` (ESM, Node 21.2+) to resolve the templates directory relative to the CLI script itself, not the working directory. In the tsup build, the templates directory must be included in the npm package (via `files` field in package.json).
**Warning signs:** Tests pass locally but `gc init` fails after global install.

### Pitfall 2: Windows Junction vs Symlink
**What goes wrong:** `fs.symlink(target, path, 'dir')` fails on Windows without admin privileges.
**Why it happens:** Windows directory symlinks (`mklink /D`) require SeCreateSymbolicLinkPrivilege. Junctions (`mklink /J`) do not.
**How to avoid:** Always use `'junction'` type on `process.platform === 'win32'`. Junctions require absolute target paths, but Node.js auto-normalizes when type is `junction`.
**Warning signs:** Works in admin terminal, fails in normal terminal.

### Pitfall 3: obsidian.json Location Varies by Platform
**What goes wrong:** Code looks for obsidian.json in a hardcoded path that does not exist on the user's OS.
**Why it happens:** Obsidian stores its config in platform-specific application data directories.
**How to avoid:** Check platform-specific paths:
- **Windows:** `%APPDATA%/obsidian/obsidian.json` (resolves to `C:\Users\{user}\AppData\Roaming\obsidian\obsidian.json`)
- **macOS:** `~/Library/Application Support/obsidian/obsidian.json`
- **Linux:** `~/.config/obsidian/obsidian.json`
The file contains a `vaults` object with vault paths: `{"vaults":{"<id>":{"path":"/path/to/vault","ts":...,"open":true}}}`.
**Warning signs:** Obsidian detection always falls through to prompt.

### Pitfall 4: Git Symbolic-Ref Fails on Shallow Clones
**What goes wrong:** `git symbolic-ref refs/remotes/origin/HEAD` fails with "fatal: ref refs/remotes/origin/HEAD is not a symbolic ref".
**Why it happens:** Shallow clones or repos that have not run `git remote set-head origin --auto` do not have this ref.
**How to avoid:** Fallback chain: (1) `git symbolic-ref refs/remotes/origin/HEAD`, (2) `git remote show origin | grep 'HEAD branch'`, (3) check if `main` or `master` branch exists locally, (4) default to `main`.
**Warning signs:** Works in full clones, fails in CI or freshly cloned repos.

### Pitfall 5: gh CLI Not Authenticated
**What goes wrong:** `gh label create` fails because the user has not authenticated gh.
**Why it happens:** gh requires `gh auth login` before first use.
**How to avoid:** Check `gh auth status` before attempting label creation. If not authenticated, print a helpful message and skip label setup (non-fatal). The `--skip-labels` flag provides an explicit opt-out.
**Warning signs:** Label setup fails with "not logged in" error that looks like a gc bug.

### Pitfall 6: ESM-Only Dependencies in tsup Bundle
**What goes wrong:** execa v9 is ESM-only. If tsup is configured for CJS output, it may fail or produce broken bundles.
**Why it happens:** execa dropped CJS support in v6.
**How to avoid:** The CLI should output ESM only (`format: ['esm']`). The project is already `"type": "module"` in package.json. This aligns with Node 22 which has full ESM support.
**Warning signs:** Build errors or runtime `require()` failures.

### Pitfall 7: Scaffold Overwrites Existing User Files
**What goes wrong:** Running `gc init` in a repo that already has `.ground-control/` or `.github/` overwrites user customizations.
**Why it happens:** Naive `fs-extra.copy()` overwrites by default.
**How to avoid:** Check for existing files before copying. For re-init scenarios: (1) skip files that already exist (safe default), (2) offer `--force` flag to overwrite, (3) always overwrite generated files (CI workflow, config) but preserve user-modified files (protocol.md, custom skills).
**Warning signs:** User loses custom protocol.md or skill modifications after re-running `gc init`.

## Code Examples

### Obsidian Vault Detection

```typescript
// src/cli/lib/detect.ts
import { readFile, access } from 'node:fs/promises';
import { join } from 'node:path';
import { homedir } from 'node:os';

interface ObsidianVault {
  path: string;
  ts: number;
  open?: boolean;
}

function getObsidianConfigPath(): string {
  switch (process.platform) {
    case 'win32':
      return join(process.env.APPDATA || '', 'obsidian', 'obsidian.json');
    case 'darwin':
      return join(homedir(), 'Library', 'Application Support', 'obsidian', 'obsidian.json');
    default:
      return join(homedir(), '.config', 'obsidian', 'obsidian.json');
  }
}

export async function detectObsidianVaultRoot(): Promise<string | null> {
  // Priority 1: Read obsidian.json for known vault paths
  try {
    const configPath = getObsidianConfigPath();
    const content = await readFile(configPath, 'utf-8');
    const config = JSON.parse(content);
    if (config.vaults) {
      const vaults = Object.values(config.vaults) as ObsidianVault[];
      const openVault = vaults.find(v => v.open);
      if (openVault) {
        return join(openVault.path, '..');
      }
      const sorted = vaults.sort((a, b) => b.ts - a.ts);
      if (sorted.length > 0) {
        return join(sorted[0].path, '..');
      }
    }
  } catch {
    // Config not found or unparseable -- continue to fallbacks
  }

  // Priority 2-6: Platform-specific default paths
  const fallbacks = getFallbackPaths();
  for (const path of fallbacks) {
    try {
      await access(path);
      return path;
    } catch {
      continue;
    }
  }

  return null; // Priority 7: Caller should prompt user
}

function getFallbackPaths(): string[] {
  const home = homedir();
  switch (process.platform) {
    case 'darwin':
      return [
        join(home, 'Library', 'Mobile Documents', 'iCloud~md~obsidian', 'Documents'),
        join(home, 'Dropbox', 'Obsidian'),
        join(home, 'Obsidian'),
      ];
    case 'win32':
      return [
        join(home, 'OneDrive', 'Obsidian'),
        join(home, 'Dropbox', 'Obsidian'),
        join(home, 'Obsidian'),
      ];
    default:
      return [
        join(home, 'Obsidian'),
      ];
  }
}
```

### GitHub Actions CI Workflow Template

```typescript
// src/cli/scaffolders/github.ts
export function generateCIWorkflow(mainBranch: string): string {
  return `name: Ground Control Validation

on:
  push:
    branches: [${mainBranch}]
  pull_request:
    branches: [${mainBranch}]

jobs:
  validate:
    strategy:
      fail-fast: false
      matrix:
        os: [windows-latest, macos-latest]
    runs-on: \${{ matrix.os }}
    defaults:
      run:
        shell: bash

    steps:
      - uses: actions/checkout@v4

      - uses: actions/setup-node@v4
        with:
          node-version: '22'
          cache: 'npm'

      # T1: Unit tests, lint, type check, build
      - name: Install dependencies
        run: npm ci

      - name: Type check
        run: npm run typecheck

      - name: Unit tests
        run: npm test

      # T2: Playwright tests (if infrastructure exists)
      - name: Install Playwright browsers
        if: hashFiles('playwright.config.*') != ''
        run: npx playwright install --with-deps

      - name: Run Playwright tests
        if: hashFiles('playwright.config.*') != ''
        run: npx playwright test
`;
}
```

### GitHub Label Setup

```typescript
// src/cli/scaffolders/labels.ts
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const execFileAsync = promisify(execFile);

interface Label {
  name: string;
  color: string;
  description: string;
}

const GC_LABELS: Label[] = [
  { name: 'platform:windows', color: '0078D4', description: 'Affects Windows platform' },
  { name: 'platform:macos', color: '999999', description: 'Affects macOS platform' },
  { name: 'audit', color: '7057ff', description: 'Cross-platform audit finding' },
  { name: 'severity:P0', color: 'b60205', description: 'Critical -- blocks development' },
  { name: 'severity:P1', color: 'd93f0b', description: 'High -- fix within 3 cycles' },
  { name: 'severity:P2', color: 'fbca04', description: 'Medium -- fix when convenient' },
  { name: 'severity:P3', color: '0e8a16', description: 'Low -- nice to have' },
  { name: 'component:design-cohesion', color: 'c5def5', description: 'Design consistency across platforms' },
];

export async function setupLabels(): Promise<void> {
  // Check gh auth first
  try {
    await execFileAsync('gh', ['auth', 'status']);
  } catch {
    console.log('  gh CLI not authenticated -- skipping label setup');
    console.log('  Run "gh auth login" then "gc init --skip-obsidian" to set up labels');
    return;
  }

  for (const label of GC_LABELS) {
    try {
      await execFileAsync('gh', [
        'label', 'create', label.name,
        '--color', label.color,
        '--description', label.description,
        '--force',
      ]);
    } catch {
      // --force updates existing labels, but other errors are non-fatal
    }
  }
}
```

### Platform and Branch Detection

```typescript
// src/cli/lib/detect.ts

export function detectPlatform(): 'windows' | 'macos' | 'linux' {
  switch (process.platform) {
    case 'win32': return 'windows';
    case 'darwin': return 'macos';
    default: return 'linux';
  }
}

export async function detectMainBranch(cwd: string): Promise<string> {
  // Strategy 1: git symbolic-ref
  try {
    const { stdout } = await execFileAsync('git',
      ['symbolic-ref', 'refs/remotes/origin/HEAD'], { cwd });
    const branch = stdout.trim().replace('refs/remotes/origin/', '');
    if (branch) return branch;
  } catch { /* fallthrough */ }

  // Strategy 2: git remote show origin
  try {
    const { stdout } = await execFileAsync('git',
      ['remote', 'show', 'origin'], { cwd });
    const match = stdout.match(/HEAD branch:\s*(\S+)/);
    if (match?.[1]) return match[1];
  } catch { /* fallthrough */ }

  // Strategy 3: Check common branch names
  try {
    const { stdout } = await execFileAsync('git',
      ['branch', '--list', 'main', 'master'], { cwd });
    const branches = stdout.trim().split('\n').map(b => b.trim().replace('* ', ''));
    if (branches.includes('main')) return 'main';
    if (branches.includes('master')) return 'master';
  } catch { /* fallthrough */ }

  // Default
  return 'main';
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| `__dirname` in ESM | `import.meta.dirname` | Node.js 21.2+ (stable 22) | Use `import.meta.dirname` for path resolution in ESM modules |
| chalk for colors | picocolors | 2023+ | 14x smaller, faster. Already in project. |
| ts-node for dev | tsx | 2024+ | 5-10x faster, already in project |
| `fs.mkdirSync(recursive)` | `fs-extra.ensureDir()` | Stable for years | More idiomatic, handles edge cases |
| Manual YAML generation | Template literals | N/A | YAML generation libraries add complexity for static templates |

**Deprecated/outdated:**
- `commander.js` < v14: Earlier versions lack `@commander-js/extra-typings` alignment
- `chalk@5`: ESM-only, 14x larger than picocolors -- do not use
- `execa` < v6: Pre-ESM versions. v9.6.1 is current.

## Validation Architecture

### Test Framework
| Property | Value |
|----------|-------|
| Framework | Vitest 4.1.x |
| Config file | vitest.config.ts (exists) |
| Quick run command | `npx vitest run --project unit` |
| Full suite command | `npx vitest run` |

### Phase Requirements to Test Map
| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| CLI-01 | gc init scaffolds all directories and files | integration | `npx vitest run tests/unit/cli-init.test.ts` | No -- Wave 0 |
| CLI-02 | Auto-detects platform and main branch | unit | `npx vitest run tests/unit/cli-detect.test.ts` | No -- Wave 0 |
| CLI-03 | Auto-detects Obsidian vault location | unit | `npx vitest run tests/unit/cli-obsidian.test.ts` | No -- Wave 0 |
| CLI-04 | Creates cross-platform symlink | unit | `npx vitest run tests/unit/cli-symlink.test.ts` | No -- Wave 0 |
| CLI-05 | Sets up GitHub labels | unit | `npx vitest run tests/unit/cli-labels.test.ts` | No -- Wave 0 |
| CLI-06 | Generates gc.config.json with defaults | unit | `npx vitest run tests/unit/cli-config-gen.test.ts` | No -- Wave 0 |
| CLI-07 | Generates CI workflow YAML | unit | `npx vitest run tests/unit/cli-ci-gen.test.ts` | No -- Wave 0 |
| CLI-08 | Generates PR template | unit | `npx vitest run tests/unit/cli-pr-template.test.ts` | No -- Wave 0 |
| VALI-08 | gc init --tests generates test scaffold | unit | `npx vitest run tests/unit/cli-test-scaffold.test.ts` | No -- Wave 0 |

### Sampling Rate
- **Per task commit:** `npx vitest run --project unit`
- **Per wave merge:** `npx vitest run`
- **Phase gate:** Full suite green before `/gsd:verify-work`

### Wave 0 Gaps
- [ ] `tests/unit/cli-init.test.ts` -- integration test for full scaffold (covers CLI-01)
- [ ] `tests/unit/cli-detect.test.ts` -- platform/branch detection (covers CLI-02)
- [ ] `tests/unit/cli-obsidian.test.ts` -- Obsidian vault detection (covers CLI-03)
- [ ] `tests/unit/cli-symlink.test.ts` -- cross-platform symlink (covers CLI-04)
- [ ] `tests/unit/cli-labels.test.ts` -- label setup with gh mock (covers CLI-05)
- [ ] `tests/unit/cli-config-gen.test.ts` -- config generation (covers CLI-06)
- [ ] `tests/unit/cli-ci-gen.test.ts` -- CI workflow generation (covers CLI-07)
- [ ] `tests/unit/cli-pr-template.test.ts` -- PR template generation (covers CLI-08)
- [ ] `tests/unit/cli-test-scaffold.test.ts` -- test scaffold generation (covers VALI-08)
- [ ] Update `tsconfig.json` `include` to add `src/cli/**/*.ts`

## Open Questions

1. **Template bundling strategy for global install**
   - What we know: When installed globally, the CLI needs access to template files (scripts, skills, prompts). These can be shipped as part of the npm package via the `files` field.
   - What is unclear: Whether to use a `templates/` directory that duplicates files from `.ground-control/`, or use a build script that copies them at build time.
   - Recommendation: Use a build script (pre-publish) that copies `.ground-control/scripts/`, `.ground-control/skills/`, etc. into a `templates/` directory. The `files` field in package.json includes `templates/`. At runtime, resolve templates via `import.meta.dirname`.

2. **Re-init behavior**
   - What we know: Users may run `gc init` multiple times (version upgrade, adding second device).
   - What is unclear: Exact merge behavior for existing files.
   - Recommendation: Default to skip-if-exists for user-editable files (protocol.md, custom skills), overwrite for generated files (CI workflow, config). Offer `--force` flag for full overwrite. Print clear messages about what was skipped vs overwritten.

3. **gc start/stop tmux session naming**
   - What we know: `gc start` launches supervisor.sh in tmux. `gc stop` kills it.
   - What is unclear: Exact tmux session name convention.
   - Recommendation: Use `gc-{project-name}` as the tmux session name (derived from package.json name or directory name). This prevents conflicts when running GC on multiple projects.

## Sources

### Primary (HIGH confidence)
- Node.js v25 fs.symlink documentation: https://nodejs.org/api/fs.html -- junction type behavior, auto-normalization
- Commander.js v14 npm: https://www.npmjs.com/package/commander (273M weekly, v14.0.3)
- @commander-js/extra-typings: https://github.com/commander-js/extra-typings (v14.0.0, TypeScript 5.0+)
- tsup v8.5.1 npm: https://www.npmjs.com/package/tsup -- banner option for shebang
- Existing project code: `.ground-control/gc-config/schema.ts`, `vitest.config.ts`, `packages/feedback/tsup.config.ts`

### Secondary (MEDIUM confidence)
- Obsidian data storage: https://help.obsidian.md/Files+and+folders/How+Obsidian+stores+data -- platform-specific config paths
- Obsidian forum: https://forum.obsidian.md/t/where-does-obsidian-keep-application-level-data-windows-10/22368 -- Windows APPDATA path
- GitHub Actions matrix: https://codefresh.io/learn/github-actions/github-actions-matrix/ -- matrix strategy patterns
- GitHub CLI label creation: https://til.simonwillison.net/github-actions/creating-github-labels -- gh label create --force
- tsup CLI patterns: https://www.skovy.dev/blog/creating-a-cli-with-typescript -- shebang + bin configuration

### Tertiary (LOW confidence)
- None -- all claims verified with at least two sources

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- all libraries already in project stack research (CLAUDE.md), versions verified against npm registry 2026-03-23
- Architecture: HIGH -- patterns follow standard Commander.js CLI patterns, project already has tsup + Vitest infrastructure
- Pitfalls: HIGH -- cross-platform symlink behavior verified via Node.js docs, Obsidian paths verified via official help docs + forum
- Scaffold content: HIGH -- all 32 source files physically exist in the repo from Phases 1-5

**Research date:** 2026-03-23
**Valid until:** 2026-04-23 (stable domain, libraries are mature)
