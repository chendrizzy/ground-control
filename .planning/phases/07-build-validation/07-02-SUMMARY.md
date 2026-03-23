---
phase: 07-build-validation
plan: 02
subsystem: infra
tags: [pixelmatch, pngjs, tsup, build-pipeline, dependency-audit]

# Dependency graph
requires:
  - phase: 06-cli-packaging
    provides: "tsup build config, package.json structure, visual-diff.ts"
provides:
  - "Runtime dependency categorization for pixelmatch and pngjs"
  - "Build pipeline verification test suite"
  - "Dependency audit tests preventing future miscategorization"
affects: [build, cli, visual-diff]

# Tech tracking
tech-stack:
  added: [pixelmatch@^6.0.0, pngjs@^7.0.0, "@types/pngjs@^6.0.0"]
  patterns: [dependency-audit-tests, build-output-verification]

key-files:
  created:
    - tests/unit/build-pipeline.test.ts
  modified:
    - package.json
    - package-lock.json

key-decisions:
  - "pixelmatch and pngjs added to dependencies (not devDependencies) because visual-diff.ts runs at runtime in target projects after gc init"

patterns-established:
  - "Dependency audit test pattern: verify runtime imports match package.json dependencies section"
  - "Build output test pattern: verify tsup config, bin field, and files field alignment"

requirements-completed: []

# Metrics
duration: 3min
completed: 2026-03-23
---

# Phase 07 Plan 02: Gap Closure Summary

**pixelmatch/pngjs moved to production dependencies with build pipeline verification tests ensuring correct categorization**

## Performance

- **Duration:** 3 min
- **Started:** 2026-03-23T14:44:45Z
- **Completed:** 2026-03-23T14:47:59Z
- **Tasks:** 1
- **Files modified:** 3

## Accomplishments
- Added pixelmatch and pngjs as production dependencies (were completely missing from package.json)
- Added @types/pngjs to devDependencies for type safety
- Verified npm run build produces dist/cli.js without errors
- Created build-pipeline.test.ts with 6 tests covering dependency audit and build output verification

## Task Commits

Each task was committed atomically:

1. **Task 1: Fix runtime dependencies and verify build pipeline** - `75b01b9` (feat)

## Files Created/Modified
- `package.json` - Added pixelmatch, pngjs to dependencies; @types/pngjs to devDependencies
- `package-lock.json` - Updated with 3 new packages
- `tests/unit/build-pipeline.test.ts` - 6 tests: dependency audit (3) + build output verification (3)

## Decisions Made
- pixelmatch and pngjs added to `dependencies` (not `devDependencies`) because visual-diff.ts is copied to target projects via `gc init` and runs at runtime via `npx tsx`

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

Pre-existing test failures in `tests/unit/cli-scaffold.test.ts` (4 tests, `SCAFFOLD_MANIFEST.dirs` undefined) were observed during full test suite run. Confirmed pre-existing by running on clean master state. Logged to `deferred-items.md`. Not related to this plan's changes.

## User Setup Required

None - no external service configuration required.

## Next Phase Readiness
- Runtime dependencies correctly categorized for visual-diff.ts
- Build pipeline verified and tested
- Dependency audit tests will catch future miscategorization regressions

## Self-Check: PASSED

- FOUND: tests/unit/build-pipeline.test.ts
- FOUND: dist/cli.js
- FOUND: 07-02-SUMMARY.md
- FOUND: commit 75b01b9
- pixelmatch: OK (in dependencies)
- pngjs: OK (in dependencies)

---
*Phase: 07-build-validation*
*Completed: 2026-03-23*
