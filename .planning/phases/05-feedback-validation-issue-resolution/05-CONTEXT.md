# Phase 5: Feedback, Validation & Issue Resolution - Context

**Gathered:** 2026-03-23
**Status:** Ready for planning

<domain>
## Phase Boundary

A complete feedback-to-fix pipeline with autonomous validation: GitHub Issue templates for structured bug reports, autonomous triage with severity/platform/component labels, priority-based routing (P0 interrupts, P1 queued), Feedback SDK with design-system inheritance, crash report handler, T2 autonomous validation framework (behavioral/visual/interaction), and T4 human-gated UAT queue. This phase does NOT include CLI scaffolding (Phase 6).

</domain>

<decisions>
## Implementation Decisions

### GitHub Issue templates and triage
- **D-01:** Issue templates stored in `.github/ISSUE_TEMPLATE/` — structured bug report with OS, version, platform, component, repro steps fields
- **D-02:** Autonomous triage implemented in `.ground-control/scripts/triage.sh` — reads untagged issues via `gh issue list`, uses Claude to classify, applies labels via `gh issue edit`
- **D-03:** Triage posts auto-acknowledgment comment via `gh issue comment` confirming receipt and classification
- **D-04:** P0 issues interrupt development — team lead checks issues before phase work (already in LEAD-02/D-06 from Phase 2)
- **D-05:** P1 issues queued ahead of feature work — team lead processes within 3 cycles

### Feedback SDK
- **D-06:** `@ground-control/feedback` is a vanilla TypeScript/JavaScript package — no React/Svelte/Vue dependency, must work in any frontend
- **D-07:** SDK renders a feedback widget that reads host app's CSS custom properties (`--primary-color`, `--font-family`, etc.) for design-system inheritance
- **D-08:** Fallback chain: CSS custom properties → computed style detection (light/dark mode) → OS-native styling defaults
- **D-09:** Headless mode — submission API only, no UI (host project builds its own feedback UI)
- **D-10:** SDK uses native `fetch()` (Node 22+) to create GitHub Issues — no axios/got dependency, $0 cost
- **D-11:** Crash report handler captures stack trace + context (browser info, URL, timestamp) and auto-creates GitHub Issue

### T2 Autonomous validation framework
- **D-12:** T2a behavioral tests use Playwright driving running app headlessly — assert DOM state after interactions
- **D-13:** T2b visual regression: screenshot capture → pixel-diff against baselines in `.ground-control/visual-baselines/{platform}/` → flag if >2% pixels differ
- **D-14:** T2b Claude multimodal analysis: supervisor's Claude session reads flagged screenshots, evaluates layout/readability/overlaps with structured pass/fail
- **D-15:** T2c interaction flows: multi-step scripted user journeys with DOM + screenshot + timing assertions at each step
- **D-16:** Visual baselines are platform-specific — stored per-platform, compared only within same platform
- **D-17:** T2 framework is project-agnostic — `gc init --tests` (Phase 6) generates starter suite with auto-detection

### T4 Human-gated UAT queue
- **D-18:** UAT items collected in `.ground-control/uat-queue.json` — array of items with description, source, created timestamp, status
- **D-19:** Development NOT blocked by UAT queue — items accumulate asynchronously
- **D-20:** Desktop notification when queue reaches configurable threshold (default: 5 items)
- **D-21:** `/gc:verify` skill (already created in Phase 2) walks through items interactively — presents each, records pass/fail
- **D-22:** Failed UAT items auto-create GitHub Issues with structured labels

### Resolution flow
- **D-23:** Full cycle: reproduce → diagnose → fix → test → close → learn (pattern captured in vault via Researcher)
- **D-24:** Resolution flow orchestrated by Developer teammate — issue context provided in prompt

### Cross-platform visual comparison
- **D-25:** T2b screenshots from both platforms compared for design principle cohesion — layout structure, spacing ratios, color palette, typography hierarchy
- **D-26:** Allowances for platform-native rendering differences — system chrome, font rendering, scrollbars

### Claude's Discretion
- Playwright test structure and assertion patterns
- Visual diff algorithm details (pixel comparison threshold tuning)
- Claude multimodal prompt for screenshot analysis
- Crash report format and context capture details
- SDK widget DOM structure and CSS class naming

</decisions>

<canonical_refs>
## Canonical References

- `docs/design.md` §8 — Feedback pipeline (if exists)
- `docs/design.md` §9 — Issue templates and triage
- `docs/design.md` §10 — Feedback SDK architecture
- `docs/design.md` §11 — Tiered autonomous validation (T1-T4)
- REQUIREMENTS.md FEED-01 through FEED-10, VALI-01 through VALI-07, VALI-09

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `triage.sh` pattern follows Phase 1-4 module pattern (source config.sh, gc_log, gc_load_config)
- `/gc:triage` skill already created in Phase 2 — wire to triage.sh
- `/gc:verify` skill already created in Phase 2 — wire to UAT queue operations
- `gc-config/schema.ts` — extend with FeedbackConfigSchema, ValidationConfigSchema
- `notify.sh` gc_notify — for UAT queue threshold notifications

### Integration Points
- `.github/ISSUE_TEMPLATE/` — new directory for issue templates
- `.ground-control/scripts/triage.sh` — new triage module
- `.ground-control/scripts/uat-queue.sh` — new UAT queue module
- `.ground-control/scripts/validation.sh` — new T2 validation orchestrator
- `packages/feedback/` — new SDK package directory
- `team-lead.sh` — integrate triage check at session start

</code_context>

<deferred>
## Deferred Ideas

- `gc init` scaffolding with test generation — Phase 6
- npm-published `@ground-control/feedback` package — v2 (FEED-11)
- Crate-published Rust crash handler — v2 (FEED-12)
- Error telemetry with threshold-based auto-issue creation — v2 (FEED-13)

</deferred>

---

*Phase: 05-feedback-validation-issue-resolution*
*Context gathered: 2026-03-23*
