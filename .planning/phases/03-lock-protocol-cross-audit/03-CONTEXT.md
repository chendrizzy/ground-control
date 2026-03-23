# Phase 3: Lock Protocol & Cross-Audit - Context

**Gathered:** 2026-03-23
**Status:** Ready for planning

<domain>
## Phase Boundary

Safe multi-device collaboration: a shared code lock protocol prevents concurrent modifications to shared files, and cross-platform auditing catches platform-specific issues including design cohesion. This phase does NOT include knowledge vault (Phase 4), feedback SDK (Phase 5), or CLI scaffolding (Phase 6).

**DOGFOODING CHECKPOINT:** After this phase, Ground Control can manage its own remaining development.

</domain>

<decisions>
## Implementation Decisions

### Lock protocol architecture
- **D-01:** Lock file at `.planning/shared-lock.json` — git-tracked, pushed to remote so both devices see it
- **D-02:** Lock schema: `{ owner: string (platform), type: "human"|"autonomous", created: ISO-timestamp, ttl_minutes: number, files: string[], reason: string }`
- **D-03:** Priority hierarchy: P1 human (absolute — always wins) > P2 this device > P3 other device > P4 open (no lock)
- **D-04:** Human lock uses 4-hour TTL (matches `.human-active` expiry from Phase 1); autonomous lock uses 15-minute TTL
- **D-05:** Lock older than TTL auto-expires — self-healing, no manual intervention needed
- **D-06:** Lock with no commits for 10 minutes auto-expires — detects abandoned sessions
- **D-07:** Race conditions resolved by git push — second pusher's push fails, they detect the conflict, retry next cycle
- **D-08:** Lock module is parameterized by platform — swapping the label produces identical behavior (symmetry guarantee)
- **D-09:** Lock activates only in Collaborative mode — disabled in Solo mode (no contention possible)
- **D-10:** Implementation as bash module `.ground-control/scripts/lock.sh` sourcing config.sh and platform.sh
- **D-11:** Lock check runs before any shared code modification in team-lead.sh — Developer teammate checks lock before touching files outside its platform directory

### Cross-platform auditing
- **D-12:** Auditor teammate (already defined in Phase 2 prompts) reviews other platform's recent git changes
- **D-13:** Audit scope: `git log --author=gc-daemon` since last audit marker, filtered to other platform's changes
- **D-14:** Audit marker stored in `.ground-control/last-audit-{platform}.json` — tracks what's been reviewed
- **D-15:** Auditor creates GitHub Issues via `gh issue create` with structured labels: platform:{platform}, severity:{P0-P3}, component:{area}
- **D-16:** Design cohesion evaluation: Auditor checks consistent design principles, interaction patterns, UX intent — with lenience for platform-native aesthetics (native title bars, system fonts, scrollbar styles)
- **D-17:** Audit runs in Collaborative mode only — skipped in Solo mode (nothing to audit)

### Claude's Discretion
- Exact lock file read/write implementation details
- Audit diff extraction and presentation format in Auditor prompt
- Lock contention notification wording
- Audit finding severity classification heuristics
- Retry timing for lock acquisition failures

</decisions>

<canonical_refs>
## Canonical References

### Design specification
- `docs/design.md` §3.2 — Git sync protocol (lock integration point)
- `docs/design.md` §6 — Bootstrap Coordination (Solo/Collaborative mode affects lock)
- Design doc lock protocol section (if exists) or REQUIREMENTS.md LOCK-01 through LOCK-09

### Phase 2 outputs (dependencies)
- `.ground-control/scripts/mode-detect.sh` — detect_mode() returns solo/pending/collaborative
- `.ground-control/scripts/team-lead.sh` — launch_team_lead() orchestrates teammates
- `.ground-control/prompts/auditor.md` — Auditor teammate prompt (extend for cross-audit)
- `.ground-control/scripts/supervisor.sh` — Main loop (lock check integration point)
- `.ground-control/gc-config/schema.ts` — Zod schemas (extend for lock config)

### Phase 1 outputs (shared infrastructure)
- `.ground-control/scripts/config.sh` — gc_log, gc_load_config
- `.ground-control/scripts/platform.sh` — detect_platform, file_age_seconds
- `.ground-control/scripts/sync.sh` — Git sync (lock push/pull integration)

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `mode-detect.sh` `detect_mode()` — returns "solo"/"pending"/"collaborative", lock module checks this before activating
- `platform.sh` `file_age_seconds()` — useful for TTL expiry checks on lock file
- `sync.sh` — git push/pull operations that need lock awareness
- `config.sh` `gc_load_config` — load lock config section (TTL values, etc.)
- `gc-config/schema.ts` — extend with LockConfigSchema for lock-specific settings

### Integration Points
- `team-lead.sh` — add lock acquisition before Developer teammate spawns
- `supervisor.sh` — add lock check at cycle start, lock release at cycle end
- `auditor.md` — extend prompt with cross-audit instructions and design cohesion criteria
- `gc.config.json` — add `lock` config section with TTL values

</code_context>

<deferred>
## Deferred Ideas

- Knowledge vault implementation — Phase 4
- Feedback SDK and crash reporting — Phase 5
- T2 autonomous validation framework — Phase 5
- `gc init` scaffolding CLI — Phase 6
- N>2 device lock queue — v2 (CORD-03)

</deferred>

---

*Phase: 03-lock-protocol-cross-audit*
*Context gathered: 2026-03-23*
