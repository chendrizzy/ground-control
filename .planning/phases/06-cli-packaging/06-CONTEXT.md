# Phase 6: CLI & Packaging - Context

**Gathered:** 2026-03-23
**Status:** Ready for planning

<domain>
## Phase Boundary

A single `gc init` command scaffolds everything Ground Control needs into any repository — scripts, config, skills, templates, knowledge vault structure, GitHub labels/CI — with auto-detection of platform, main branch, and Obsidian vault. Plus `gc init --tests` for test scaffolding generation. This is the packaging phase — all components are built, this wraps them for distribution.

</domain>

<decisions>
## Implementation Decisions

### CLI framework
- **D-01:** CLI built with Commander.js v14 + @commander-js/extra-typings for type-safe options
- **D-02:** Entry point: `gc` command with subcommands `init`, `start`, `stop`, `status`
- **D-03:** Built with tsup for dual ESM/CJS distribution
- **D-04:** Installed globally via npm: `npm install -g ground-control`

### gc init scaffolding
- **D-05:** `gc init` creates: `.ground-control/` (scripts, skills, prompts, protocol.md, gc-config/), `.github/` (issue templates, CI workflows, PR template), `.knowledge/` (vault structure), `gc.config.json`
- **D-06:** Auto-detects platform from `$OSTYPE` (windows/macos/linux)
- **D-07:** Auto-detects main branch from `git symbolic-ref refs/remotes/origin/HEAD` with fallback to `main`
- **D-08:** Auto-detects Obsidian vault location: check obsidian.json, then platform-specific default paths, then fallback prompt
- **D-09:** Creates symlink from Obsidian vault to repo's `.knowledge/` directory
- **D-10:** Sets up GitHub labels via `gh label create --force`: platform:windows, platform:macos, audit, severity:P0-P3
- **D-11:** Generates `gc.config.json` with all sections and sensible defaults

### gc init --tests
- **D-12:** Generates starter test suite based on host project type (auto-detect: Tauri, web app, Node.js CLI)
- **D-13:** Creates `.ground-control/visual-baselines/{platform}/` directory structure
- **D-14:** Generates Playwright config if web/Tauri project detected
- **D-15:** CI template includes T1 (unit tests, lint, build) + T2 (Playwright tests) tiers

### GitHub Actions CI
- **D-16:** Workflow at `.github/workflows/gc-validation.yml` — matrix strategy for windows + macos
- **D-17:** `fail-fast: false` so both platforms run to completion
- **D-18:** `shell: bash` on Windows (GitHub Actions supports Git Bash natively)
- **D-19:** Steps: checkout → install → T1 tests → T2 tests (if test infrastructure exists)

### PR template
- **D-20:** `.github/pull_request_template.md` with platform scope checklist, test results, cross-platform impact assessment

### gc start / gc stop
- **D-21:** `gc start` launches supervisor.sh in a tmux session
- **D-22:** `gc stop` kills the tmux session gracefully

### Claude's Discretion
- Exact Commander.js option definitions and help text
- Scaffold file copying vs template generation approach
- Obsidian detection path list per platform
- CI workflow caching strategy
- Test scaffolding template content

</decisions>

<canonical_refs>
## Canonical References

- REQUIREMENTS.md CLI-01 through CLI-08, VALI-08
- docs/design.md §9 (if exists) — CLI architecture
- All `.ground-control/` files from Phases 1-5 (these ARE the scaffold source)
- package.json — extend with Commander.js CLI entry point

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- ALL scripts in `.ground-control/scripts/` — these get copied into target repos
- ALL skills in `.ground-control/skills/` — these get copied with symlinks
- ALL prompts in `.ground-control/prompts/` — these get copied
- `gc.config.json` — template for generated config
- `.github/ISSUE_TEMPLATE/` — already created in Phase 5, copied as-is
- `protocol.md` — already created in Phase 2, copied as-is

### Integration Points
- `package.json` — add `bin: { "gc": "./dist/cli.js" }` entry
- `tsup.config.ts` — add CLI entry point
- `src/cli/` or `.ground-control/cli/` — new CLI source directory

</code_context>

<deferred>
## Deferred Ideas

- npm publish workflow — v2
- Obsidian auto-install via winget/brew — v2 (KNOW-01)
- N>2 device support — v2

</deferred>

---

*Phase: 06-cli-packaging*
*Context gathered: 2026-03-23*
