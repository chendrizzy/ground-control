---
phase: 02-team-lead-agent-spawning
plan: 02
subsystem: infra
tags: [claude-code, claude-p, team-lead, protocol, bash, session-orchestration]

requires:
  - phase: 01-infrastructure-core
    provides: "config.sh logging/config, supervisor.sh lifecycle, notify.sh notifications, platform.sh detection"
provides:
  - "protocol.md -- complete team lead behavior contract defining session init, priority assessment, teammate dispatch, blocker handling, and post-dispatch output"
  - "team-lead.sh -- bash launcher with build_team_lead_prompt, launch_team_lead, check_team_lead_results functions"
  - "Integration test suite for team-lead.sh (17 tests)"
affects: [02-03-teammate-prompts, 02-04-device-bootstrap, 02-05-gc-skills, 03-cross-platform-sync-lock]

tech-stack:
  added: []
  patterns: ["protocol-driven team lead via claude -p with protocol.md as behavior contract", "file-based output capture for claude -p sessions", "function-only bash modules sourced by supervisor.sh"]

key-files:
  created:
    - .ground-control/protocol.md
    - .ground-control/scripts/team-lead.sh
    - tests/integration/test-team-lead.sh
  modified: []

key-decisions:
  - "Protocol.md is a self-contained behavior contract read by claude -p -- separates behavior definition from launcher mechanics"
  - "team-lead.sh exports functions only (no entry point) -- designed to be sourced by supervisor.sh"
  - "Auditor restricted via --disallowedTools (not --allowedTools) to avoid accidentally blocking essential tools"
  - "Timeout defaults: Developer 900s/200 turns, Auditor 300s/50 turns, Researcher 300s/50 turns"
  - "Rate limit detection via grep on output file after session completes"

patterns-established:
  - "Protocol-driven agent: behavior contract in .md file, launcher in .sh script"
  - "Function-only modules: sourced scripts with no entry-point code at bottom"
  - "Output capture pattern: claude -p > file.json 2>&1 with subsequent cat to read"

requirements-completed: [LEAD-01, LEAD-02, LEAD-03, LEAD-04, LEAD-10, LEAD-11, LEAD-12]

duration: 5min
completed: 2026-03-23
---

# Phase 02 Plan 02: Team Lead Protocol & Launcher Summary

**Protocol.md behavior contract defining session init, priority assessment, mode-dependent teammate dispatch, and HANDOFF.md/activity log output -- with team-lead.sh bash launcher providing build/launch/check functions**

## Performance

- **Duration:** 5 min
- **Started:** 2026-03-23T09:16:43Z
- **Completed:** 2026-03-23T09:21:58Z
- **Tasks:** 2
- **Files created:** 3

## Accomplishments

- Created protocol.md (223 lines) defining the complete team lead behavior contract covering all 7 LEAD requirements (LEAD-01, -02, -03, -04, -10, -11, -12)
- Created team-lead.sh with three functions (build_team_lead_prompt, launch_team_lead, check_team_lead_results) integrating with Phase 1 config/logging infrastructure
- Created 17 integration tests for team-lead.sh, all passing

## Task Commits

Each task was committed atomically:

1. **Task 1: protocol.md -- team lead behavior contract** - `820f22d` (feat)
2. **Task 2: team-lead.sh launcher script with integration tests** - `618a0fb` (feat)

## Files Created/Modified

- `.ground-control/protocol.md` - Complete team lead behavior contract: identity, session init, priority assessment (P0/P1 via gh issue list), one-phase-per-session rule, blocker handling, mode-dependent teammate dispatch, tool restrictions, timeout values, post-dispatch output (STATE.md update, activity log, HANDOFF.md)
- `.ground-control/scripts/team-lead.sh` - Bash launcher sourced by supervisor.sh: builds prompt with platform/mode, launches claude -p with timeout and file output capture, checks BLOCKER.md post-session, verifies HANDOFF.md and activity log exist
- `tests/integration/test-team-lead.sh` - 17 integration tests: syntax check, function existence, prompt content verification, BLOCKER.md check, output file redirect, timeout usage, HANDOFF.md check, config.sh sourcing, claude -p flags, activity log check

## Decisions Made

- **Protocol as self-contained contract:** protocol.md is read by claude -p as the first instruction file, making team lead behavior auditable and modifiable without changing bash code
- **Function-only module:** team-lead.sh has no entry point -- it exports functions only, designed to be sourced by supervisor.sh (matches established Phase 1 module pattern)
- **disallowedTools over allowedTools:** Auditor uses `--disallowedTools "Write,Edit"` instead of `--allowedTools` whitelist to avoid accidentally blocking Read, Bash, and other essential tools
- **Timeout defaults hardcoded with config override:** Developer 900s/200 turns, Auditor/Researcher 300s/50 turns -- configurable via gc.config.json team_lead section
- **Rate limit detection:** Post-session grep on output file for rate limit indicators (rate.limit, overloaded, too many)

## Deviations from Plan

None - plan executed exactly as written.

## Issues Encountered

- Test 6 (output file redirect) initially failed because the grep pattern `> .*\.json` didn't match the variable-based redirect `> "$output_file"`. Fixed by checking both the .json file definition and the `$output_file` redirect separately.

## User Setup Required

None - no external service configuration required.

## Known Stubs

None - all functionality is fully implemented for this plan's scope.

## Next Phase Readiness

- protocol.md is ready to be consumed by the supervisor's team lead launch flow
- team-lead.sh can be sourced by supervisor.sh to replace the generic dev prompt in run_cycle()
- Teammate prompt files (.ground-control/prompts/developer.md, auditor.md, researcher.md) referenced in protocol.md will be created in Plan 02-03
- HANDOFF.md template defined in protocol.md ready for team lead to generate

## Self-Check: PASSED

- [x] .ground-control/protocol.md EXISTS
- [x] .ground-control/scripts/team-lead.sh EXISTS
- [x] tests/integration/test-team-lead.sh EXISTS
- [x] Commit 820f22d EXISTS (Task 1)
- [x] Commit 618a0fb EXISTS (Task 2)

---
*Phase: 02-team-lead-agent-spawning*
*Completed: 2026-03-23*
