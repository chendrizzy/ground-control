---
phase: 02-team-lead-agent-spawning
plan: 03
subsystem: intelligence-layer
tags: [teammate-prompts, developer, auditor, researcher, prompt-engineering]
dependency_graph:
  requires: [02-02]
  provides: [teammate-prompt-templates, role-behavior-contracts]
  affects: [protocol.md-dispatch-pattern, supervisor-teammate-spawning]
tech_stack:
  added: []
  patterns: [self-contained-prompt-files, cat-loadable-prompts, structured-github-labels]
key_files:
  created:
    - .ground-control/prompts/developer.md
    - .ground-control/prompts/auditor.md
    - .ground-control/prompts/researcher.md
    - tests/integration/test-teammate-dispatch.sh
  modified: []
decisions:
  - "Prompts are self-contained markdown documents loadable via cat for claude -p"
  - "Auditor enforcement via disallowedTools Write,Edit -- not allowedTools whitelist (per 02-02 decision)"
  - "Researcher scope is prompt-disciplined, not tool-restricted -- vault-only writes enforced by behavioral contract"
  - "gc-daemon committer identity required in Developer and Researcher prompts for autonomous commit tracking"
metrics:
  duration: 5min
  completed: "2026-03-23T09:39:13Z"
  tasks_completed: 2
  tasks_total: 2
  files_created: 4
  files_modified: 0
  test_count: 21
  test_pass: 21
requirements: [LEAD-05, LEAD-06, LEAD-07, LEAD-08, LEAD-09]
---

# Phase 02 Plan 03: Teammate Prompt Templates Summary

Self-contained prompt templates for Developer, Auditor, and Researcher teammates -- each loadable via `cat .ground-control/prompts/{role}.md` and passed to `claude -p` by the team lead protocol.

## What Was Built

### Developer Prompt (86 lines)
Defines the most permissive teammate role with GSD workflow integration and platform-scoped file access:
- GSD phase execution via `/gsd:execute-phase` or direct ROADMAP.md reading (LEAD-05)
- Platform isolation: free access to `platform/{this_platform}/`, forbidden from `platform/{other_platform}/` (LEAD-06)
- Shared code caution in Collaborative mode (lock protocol deferred to Phase 3)
- gc-daemon committer identity for all autonomous commits
- Priority system: P0/P1 issue fixes interrupt phase work
- `--dangerously-skip-permissions` (bypassPermissions) documented

### Auditor Prompt (138 lines)
Defines the read-only cross-platform reviewer with structured GitHub Issue output:
- READ-ONLY enforcement via `--disallowedTools "Write,Edit"` (LEAD-07)
- 5-category review checklist: bugs, platform compatibility, convention violations, security, integration risks
- Structured `gh issue create` with `--label "audit"`, `--label "platform:{platform}"`, `--label "severity:{P0-P3}"`, `--label "component:{name}"` (LEAD-08)
- P0-P3 severity guidelines with concrete examples
- Component label taxonomy matching project structure

### Researcher Prompt (140 lines)
Defines the vault-scoped knowledge manager with YAML frontmatter entry schema:
- Write access restricted to `.knowledge/` directory only (LEAD-09, D-11)
- 4-task priority order: capture patterns, flag stale entries, update reference counts, health check
- Entry format with YAML frontmatter: type, status, confidence, source, timestamps, reference_count, tags
- `[[wikilinks]]` for cross-referencing between entries
- Status lifecycle: active -> validated -> flagged -> archived -> superseded
- Graceful handling when vault not yet initialized (Phase 4)

### Integration Tests (21 tests)
Comprehensive test suite verifying all structural requirements:
- Directory and file existence checks
- Content pattern matching for each role's key requirements
- Self-contained document format (markdown heading start)
- Minimum line count enforcement (40/40/30)
- Cross-reference to requirement IDs (LEAD-05 through LEAD-09, D-11)

## Commits

| Task | Commit | Description |
|------|--------|-------------|
| 1 | a745f0b | Developer and auditor teammate prompt templates |
| 2 | 731ec91 | Researcher prompt and teammate dispatch integration tests |

## Deviations from Plan

None -- plan executed exactly as written.

## Decisions Made

1. **Prompts are self-contained markdown**: Each starts with `# Role Name` heading and contains all instructions needed for autonomous operation. No external references required at runtime -- the team lead simply runs `cat .ground-control/prompts/{role}.md`.

2. **Auditor uses disallowedTools, not allowedTools**: Consistent with the 02-02 decision that `--allowedTools` can accidentally block essential tools like Read and Bash. Using `--disallowedTools "Write,Edit"` is the safer approach.

3. **Researcher scope is prompt-disciplined**: Unlike the Auditor (tool-restricted), the Researcher has full tool access but is instructed via prompt to only write to `.knowledge/`. This is because the Researcher needs Write/Edit tools to create vault entries. Violation detection happens post-hoc via git diff review.

4. **gc-daemon identity in Developer and Researcher**: Both roles that commit code specify the `git -c user.name="gc-daemon"` pattern. The Auditor does not commit (read-only), so no identity is needed there.

## Known Stubs

None -- all prompts are complete behavior contracts ready for use by the team lead dispatch pattern in protocol.md.

## Verification

```
21 tests passed, 0 failed
All 3 prompt files exist with required content
Overall plan verification: PASSED
```

## Self-Check: PASSED

All 4 created files verified on disk. Both task commits (a745f0b, 731ec91) confirmed in git log.
