---
phase: 02-team-lead-agent-spawning
plan: 01
subsystem: infra
tags: [zod, bash, device-manifest, mode-detection, bootstrap]

# Dependency graph
requires:
  - phase: 01-supervisor-and-human-detection
    provides: gc-config CLI, Zod schema system, config.sh/platform.sh/notify.sh bash modules
provides:
  - DeviceManifestSchema, TeamLeadConfigSchema, BootstrapConfigSchema Zod schemas
  - gc-config CLI with team_lead and bootstrap sections
  - mode-detect.sh with write_manifest, detect_mode, detect_mode_transition functions
  - Mode transition desktop notifications via gc_notify
affects: [02-team-lead-agent-spawning, 03-shared-code-lock-sync]

# Tech tracking
tech-stack:
  added: []
  patterns: [device-manifest-protocol, mode-detection-state-machine, env-overridable-constants]

key-files:
  created:
    - .ground-control/scripts/mode-detect.sh
    - tests/unit/device-manifest.test.ts
    - tests/unit/mode-detect.test.ts
    - tests/integration/test-mode-detect.sh
  modified:
    - .ground-control/gc-config/schema.ts
    - .ground-control/gc-config/index.ts
    - .ground-control/scripts/config.sh

key-decisions:
  - "Used process.argv[1] for node one-liner file path passing instead of string interpolation to avoid Windows path escaping issues"
  - "Made GC_DIR env-overridable (${GC_DIR:-.ground-control}) for testability without affecting production behavior"

patterns-established:
  - "Env-overridable constants: Use ${VAR:-default} pattern for bash constants that tests need to override"
  - "Node argv for file paths: Pass file paths to node via process.argv instead of embedding in -e strings"
  - "Mode detection state machine: SOLO (0-1 ready) -> PENDING (2+ total, <2 ready) -> COLLABORATIVE (2+ ready)"

requirements-completed: [BOOT-01, BOOT-02, BOOT-03, BOOT-04, BOOT-05, BOOT-06, BOOT-07, BOOT-08]

# Metrics
duration: 13min
completed: 2026-03-23
---

# Phase 02 Plan 01: Device Bootstrap Schemas and Mode Detection Summary

**Zod schemas for device manifests with Solo/Pending/Collaborative mode detection via bash module and gc_notify transitions**

## Performance

- **Duration:** 13 min
- **Started:** 2026-03-23T09:16:39Z
- **Completed:** 2026-03-23T09:29:29Z
- **Tasks:** 2 (TDD: RED-GREEN for each)
- **Files modified:** 7

## Accomplishments
- DeviceManifestSchema validates platform/hostname/initialized/gc_version/dev_branch/status per D-16
- TeamLeadConfigSchema and BootstrapConfigSchema extend GcConfigSchema with new sections
- gc-config CLI extended with `get team_lead` and `get bootstrap` commands
- mode-detect.sh provides write_manifest, detect_mode, detect_mode_transition functions
- Mode transitions trigger desktop notifications via gc_notify WARN
- 28 unit tests + 9 integration tests all passing (including all Phase 1 tests)

## Task Commits

Each task was committed atomically (TDD RED then GREEN):

1. **Task 1: Zod schemas for device manifest, team lead config, bootstrap config**
   - `32bbff9` (test: failing tests for schemas and CLI extensions)
   - `2736445` (feat: implement schemas and extend CLI)
2. **Task 2: mode-detect.sh -- manifest I/O and mode detection**
   - `d3ba138` (test: failing tests for mode detection logic)
   - `28f720e` (feat: implement mode-detect.sh with all functions)

## Files Created/Modified
- `.ground-control/gc-config/schema.ts` - Added DeviceManifestSchema, TeamLeadConfigSchema, BootstrapConfigSchema
- `.ground-control/gc-config/index.ts` - Extended VALID_SECTIONS and getSectionData with team_lead, bootstrap
- `.ground-control/scripts/mode-detect.sh` - New module: write_manifest, detect_mode, detect_mode_transition
- `.ground-control/scripts/config.sh` - Made GC_DIR env-overridable for testability
- `tests/unit/device-manifest.test.ts` - 10 tests for Zod schemas and CLI extensions
- `tests/unit/mode-detect.test.ts` - 6 tests for mode detection logic
- `tests/integration/test-mode-detect.sh` - 9 integration tests for manifest I/O and mode detection

## Decisions Made
- Used `process.argv[1]` for passing file paths to node one-liners instead of string interpolation, avoiding Windows path escaping issues in nested bash/node contexts
- Made `GC_DIR` env-overridable (`${GC_DIR:-.ground-control}`) so tests can redirect to temporary directories without polluting the real `.ground-control/` directory

## Deviations from Plan

### Auto-fixed Issues

**1. [Rule 3 - Blocking] Made GC_DIR env-overridable in config.sh**
- **Found during:** Task 2 (mode-detect.sh implementation)
- **Issue:** config.sh unconditionally set `GC_DIR=".ground-control"`, overwriting test-injected values, preventing unit tests from using temporary directories
- **Fix:** Changed to `GC_DIR="${GC_DIR:-.ground-control}"` to respect pre-existing env values
- **Files modified:** .ground-control/scripts/config.sh
- **Verification:** All 28 unit tests pass, all 9+9 integration tests pass
- **Committed in:** 28f720e (Task 2 GREEN commit)

**2. [Rule 1 - Bug] Fixed node one-liner path escaping for Windows**
- **Found during:** Task 2 (mode-detect.sh implementation)
- **Issue:** Node one-liner embedded file path via sed substitution in string, failing on Windows paths with backslashes
- **Fix:** Pass file path via `process.argv[1]` argument instead of string interpolation
- **Files modified:** .ground-control/scripts/mode-detect.sh
- **Verification:** All 6 mode-detect unit tests pass across all scenarios
- **Committed in:** 28f720e (Task 2 GREEN commit)

---

**Total deviations:** 2 auto-fixed (1 blocking, 1 bug)
**Impact on plan:** Both fixes necessary for correctness on Windows. No scope creep.

## Issues Encountered
None beyond the auto-fixed deviations documented above.

## User Setup Required
None - no external service configuration required.

## Known Stubs
None - all schemas, functions, and CLI commands are fully wired with real data sources.

## Next Phase Readiness
- Device manifest protocol ready for supervisor bootstrap integration
- Mode detection ready for team lead dispatch logic (Plan 02-02)
- gc-config team_lead section ready for teammate spawning configuration
- All Phase 1 tests remain green (28 unit + 9 integration)

## Self-Check: PASSED

- All 7 created/modified files exist on disk
- All 4 task commits verified in git log (32bbff9, 2736445, d3ba138, 28f720e)

---
*Phase: 02-team-lead-agent-spawning*
*Completed: 2026-03-23*
