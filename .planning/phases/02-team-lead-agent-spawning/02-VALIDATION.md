---
phase: 02
slug: team-lead-agent-spawning
status: draft
nyquist_compliant: true
wave_0_complete: false
created: 2026-03-22
---

# Phase 02 — Validation Strategy

> Per-phase validation contract for feedback sampling during execution.

---

## Test Infrastructure

| Property | Value |
|----------|-------|
| **Framework** | vitest 4.x (unit), bash (integration) |
| **Config file** | vitest.config.ts, tests/integration/run-all.sh |
| **Quick run command** | `npx vitest run --project unit 2>&1 \| tail -20` |
| **Full suite command** | `npx vitest run && bash tests/integration/run-all.sh` |
| **Estimated runtime** | ~15 seconds |

---

## Sampling Rate

- **After every task commit:** Run `npx vitest run --project unit 2>&1 | tail -20`
- **After every plan wave:** Run `npx vitest run && bash tests/integration/run-all.sh`
- **Before `/gsd:verify-work`:** Full suite must be green
- **Max feedback latency:** 15 seconds

---

## Per-Task Verification Map

| Task ID | Plan | Wave | Requirement | Test Type | Automated Command | File Exists | Status |
|---------|------|------|-------------|-----------|-------------------|-------------|--------|
| 02-01-01 | 01 | 1 | BOOT-01–08 | unit+integration | `npx vitest run tests/unit/device-manifest.test.ts` | ❌ W0 | ⬜ pending |
| 02-01-02 | 01 | 1 | BOOT-03–07 | integration | `bash tests/integration/test-mode-detect.sh` | ❌ W0 | ⬜ pending |
| 02-02-01 | 02 | 1 | LEAD-01–04 | syntax+content | `bash -n .ground-control/scripts/team-lead.sh && grep -q "build_team_lead_prompt" .ground-control/scripts/team-lead.sh` | ❌ W0 | ⬜ pending |
| 02-02-02 | 02 | 1 | LEAD-10–12 | integration | `bash tests/integration/test-team-lead.sh` | ❌ W0 | ⬜ pending |
| 02-03-01 | 03 | 2 | LEAD-05–06 | content | `grep -q "bypassPermissions\|dangerously-skip-permissions" .ground-control/prompts/developer.md` | ❌ W0 | ⬜ pending |
| 02-03-02 | 03 | 2 | LEAD-07–09 | content | `grep -q "disallowedTools\|read-only" .ground-control/prompts/auditor.md` | ❌ W0 | ⬜ pending |
| 02-04-01 | 04 | 3 | LEAD-03,10 | syntax | `bash -n .ground-control/scripts/supervisor.sh` | ✅ | ⬜ pending |
| 02-04-02 | 04 | 3 | BOOT-03–07 | integration | `bash tests/integration/test-supervisor.sh` | ✅ | ⬜ pending |
| 02-05-01 | 05 | 2 | SKIL-01–07 | content | `ls .ground-control/skills/gc-*/SKILL.md \| wc -l` (expect 7) | ❌ W0 | ⬜ pending |
| 02-05-02 | 05 | 2 | SKIL-01–07 | integration | `bash tests/integration/test-skills.sh` | ❌ W0 | ⬜ pending |

*Status: ⬜ pending · ✅ green · ❌ red · ⚠️ flaky*

---

## Wave 0 Requirements

- [ ] `tests/unit/device-manifest.test.ts` — stubs for BOOT-01–08 (Zod schema validation)
- [ ] `tests/integration/test-mode-detect.sh` — mode detection integration tests
- [ ] `tests/integration/test-team-lead.sh` — team lead launcher syntax and content tests
- [ ] `tests/integration/test-skills.sh` — skill file existence and structure tests

*Existing vitest + bash test infrastructure from Phase 1 covers framework needs.*

---

## Manual-Only Verifications

| Behavior | Requirement | Why Manual | Test Instructions |
|----------|-------------|------------|-------------------|
| Team lead spawns Claude -p session | LEAD-01 | Requires active Claude Code binary | Run `bash .ground-control/scripts/team-lead.sh --dry-run`, verify prompt generation |
| Auditor creates GitHub Issue | LEAD-08 | Requires gh CLI auth + real repo | Manually verify `gh issue create` command in auditor prompt |
| Mode transition notification | BOOT-07,08 | Requires two device manifests via git | Simulate by creating two manifest files, verify notification triggers |

---

## Validation Sign-Off

- [x] All tasks have `<automated>` verify or Wave 0 dependencies
- [x] Sampling continuity: no 3 consecutive tasks without automated verify
- [x] Wave 0 covers all MISSING references
- [x] No watch-mode flags
- [x] Feedback latency < 15s
- [x] `nyquist_compliant: true` set in frontmatter

**Approval:** approved 2026-03-22
