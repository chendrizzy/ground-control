---
phase: 05-feedback-validation-issue-resolution
plan: 01
subsystem: feedback
tags: [github-issues, triage, bash, zod, claude-cli, gh-cli]

# Dependency graph
requires:
  - phase: 04-knowledge-vault-obsidian-integration
    provides: vault.sh module pattern, gc-config schema extension pattern
provides:
  - Structured GitHub Issue bug report template
  - Autonomous triage module (triage.sh) with severity/component/platform classification
  - Priority issue query function for team-lead routing
  - FeedbackConfigSchema and ValidationConfigSchema in gc-config
  - Developer resolution flow documentation (6-step cycle)
affects: [05-02, 05-03, 06-cli-packaging-scaffold]

# Tech tracking
tech-stack:
  added: [claude -p for AI classification, gh issue for GitHub API]
  patterns: [graceful degradation when CLI tools unavailable, timeout-wrapped AI calls]

key-files:
  created:
    - .github/ISSUE_TEMPLATE/bug-report.yml
    - .github/ISSUE_TEMPLATE/config.yml
    - .ground-control/scripts/triage.sh
    - tests/integration/test-triage.sh
  modified:
    - .ground-control/gc-config/schema.ts
    - .ground-control/gc-config/index.ts
    - .ground-control/prompts/developer.md
    - tests/integration/run-all.sh

key-decisions:
  - "triage.sh uses node -e for JSON parsing (portable, no jq dependency)"
  - "gc_classify_issue sets shell variables (CLASSIFY_*) instead of stdout for multi-value return"
  - "All triage functions degrade gracefully when gh or claude CLI unavailable"

patterns-established:
  - "Graceful CLI degradation: check command -v before use, return safe defaults"
  - "AI classification with timeout: timeout 60 claude -p --output-format json"
  - "Integration test PATH manipulation: restrict PATH to simulate missing tools"

requirements-completed: [FEED-01, FEED-02, FEED-03, FEED-04, FEED-05, FEED-06]

# Metrics
duration: 11min
completed: 2026-03-23
---

# Phase 05 Plan 01: Issue Infrastructure Summary

**GitHub Issue templates with structured bug reports, autonomous triage via claude/gh CLI, and feedback/validation config schemas**

## Performance

- **Duration:** 11 min
- **Started:** 2026-03-23T12:36:31Z
- **Completed:** 2026-03-23T12:47:40Z
- **Tasks:** 2
- **Files modified:** 8

## Accomplishments
- Structured bug report form with OS, version, platform, component, repro steps, expected/actual behavior, and logs fields
- Autonomous triage module with AI-powered classification (severity P0-P3, component, platform) and auto-acknowledgment comments
- Priority issue query function (gc_get_priority_issues) enabling P0-interrupt and P1-queue-ahead routing by team lead
- FeedbackConfigSchema and ValidationConfigSchema extending gc-config with auto_triage, visual_diff_threshold, UAT queue settings
- Developer resolution flow documenting the full reproduce-diagnose-fix-test-close-learn cycle
- 9 integration tests all passing, covering function definitions and graceful degradation

## Task Commits

Each task was committed atomically:

1. **Task 1: GitHub Issue templates + triage.sh module + config schemas** - `5d7a098` (feat)
2. **Task 2: Resolution flow in developer.md + triage integration test** - `88d9a17` (feat)

## Files Created/Modified
- `.github/ISSUE_TEMPLATE/bug-report.yml` - Structured bug report form with 9 form elements
- `.github/ISSUE_TEMPLATE/config.yml` - Template chooser config enabling blank issues
- `.ground-control/scripts/triage.sh` - Autonomous triage module with 5 exported functions
- `.ground-control/gc-config/schema.ts` - Added FeedbackConfigSchema and ValidationConfigSchema
- `.ground-control/gc-config/index.ts` - Extended VALID_SECTIONS and getSectionData for feedback/validation
- `.ground-control/prompts/developer.md` - Added Issue Resolution Flow section (6-step cycle)
- `tests/integration/test-triage.sh` - 9 integration tests for triage module
- `tests/integration/run-all.sh` - Added test-triage.sh to explicit test list

## Decisions Made
- Used node -e for JSON parsing in triage.sh (portable across platforms, avoids jq dependency)
- gc_classify_issue returns values via shell variables (CLASSIFY_SEVERITY, CLASSIFY_COMPONENT, CLASSIFY_PLATFORM) rather than stdout, allowing multi-value return without subshell parsing
- All triage functions check `command -v gh` and `command -v claude` before use, returning safe defaults (empty arrays, zero counts) when unavailable

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

None.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- Issue infrastructure ready for the feedback SDK (plan 05-02) and validation pipeline (plan 05-03)
- triage.sh ready for integration into supervisor cycle
- Config schemas ready for gc.config.json consumption by bash scripts

## Self-Check: PASSED

- All 8 created/modified files verified on disk
- Commit 5d7a098 (Task 1) verified in git log
- Commit 88d9a17 (Task 2) verified in git log

---
*Phase: 05-feedback-validation-issue-resolution*
*Completed: 2026-03-23*
