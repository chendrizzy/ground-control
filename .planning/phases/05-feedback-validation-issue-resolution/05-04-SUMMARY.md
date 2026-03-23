---
phase: 05-feedback-validation-issue-resolution
plan: 04
subsystem: validation
tags: [uat, bash, zod, queue, notifications, github-issues]

# Dependency graph
requires:
  - phase: 01-foundation-infrastructure
    provides: config.sh logging, gc_load_config, notify.sh gc_notify
  - phase: 04-knowledge-vault
    provides: vault.sh bash module pattern (functions-only, atomic writes)
provides:
  - UAT queue JSON file management (.ground-control/uat-queue.json)
  - UatItemSchema and UatQueueSchema Zod validation
  - Threshold-based desktop notifications for pending UAT items
  - Automatic GitHub Issue creation for failed UAT items
affects: [05-feedback-validation-issue-resolution, 06-cli-packaging]

# Tech tracking
tech-stack:
  added: []
  patterns: [atomic-write-via-tmp-mv, node-one-liner-json-manipulation, threshold-notification]

key-files:
  created:
    - .ground-control/scripts/uat-queue.sh
    - tests/integration/test-uat-queue.sh
    - tests/unit/uat-queue.test.ts
  modified:
    - .ground-control/gc-config/schema.ts

key-decisions:
  - "Node one-liners for JSON manipulation in bash (cross-platform, avoids jq dependency)"
  - "Atomic write pattern: write to .tmp then mv to prevent corruption on concurrent access"
  - "gc_uat_check_threshold auto-called after every gc_uat_add to catch threshold crossings immediately"

patterns-established:
  - "UAT queue async collection: items added without blocking development flow"
  - "Corrupted file recovery: backup to .bak and reinitialize on invalid JSON"

requirements-completed: [VALI-05, VALI-06, VALI-07]

# Metrics
duration: 8min
completed: 2026-03-23
---

# Phase 05 Plan 04: UAT Queue Summary

**Bash UAT queue module with JSON persistence, threshold notifications via gc_notify, and auto-issue creation via gh CLI**

## Performance

- **Duration:** 8 min
- **Started:** 2026-03-23T12:36:50Z
- **Completed:** 2026-03-23T12:45:00Z
- **Tasks:** 2
- **Files modified:** 4

## Accomplishments
- UatItemSchema and UatQueueSchema added to gc-config/schema.ts with full field validation, enum constraints, and defaults
- uat-queue.sh bash module with 8 functions: init, add, list, count, update, check_threshold, create_issues, clear_completed
- Atomic write pattern (write to .tmp then mv) prevents file corruption
- Threshold notification fires via gc_notify WARN when pending items reach configurable limit (default 5)
- Failed UAT items auto-create GitHub Issues with severity:P2, component:uat, platform:* labels
- Corrupted queue file detected and recovered automatically (backup + reinitialize)

## Task Commits

Each task was committed atomically:

1. **Task 1: UAT queue Zod schemas + uat-queue.sh module** - `46d787e` (feat)
2. **Task 2: UAT queue integration + unit tests** - `02e5bef` (test)

## Files Created/Modified
- `.ground-control/gc-config/schema.ts` - Added UatItemSchema, UatQueueSchema with type/platform enums and optional failure fields
- `.ground-control/scripts/uat-queue.sh` - UAT queue management module (8 exported functions, sources config.sh + notify.sh)
- `tests/integration/test-uat-queue.sh` - 10 integration test cases (22 assertions) covering all queue operations
- `tests/unit/uat-queue.test.ts` - 9 Vitest unit tests for Zod schema validation

## Decisions Made
- Node one-liners for JSON manipulation in bash (cross-platform, avoids jq dependency) -- consistent with Phase 02/04 patterns
- Atomic write pattern: write to .tmp then mv to prevent corruption on concurrent access
- gc_uat_check_threshold auto-called after every gc_uat_add to catch threshold crossings immediately
- gc_uat_create_issues gracefully degrades when gh CLI unavailable (logs warning, returns 0)

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered
None

## User Setup Required
None - no external service configuration required.

## Next Phase Readiness
- UAT queue module ready for consumption by other Phase 05 plans (feedback intake, triage routing)
- gc_uat_add can be called from any bash script that sources uat-queue.sh
- Zod schemas available for TypeScript consumers importing from schema.ts

---
*Phase: 05-feedback-validation-issue-resolution*
*Completed: 2026-03-23*
