# Phase 4: Knowledge Vault - Context

**Gathered:** 2026-03-23
**Status:** Ready for planning

<domain>
## Phase Boundary

A self-optimizing knowledge system where the Researcher teammate captures patterns from audit findings and dev commits, manages entry lifecycle (active → validated → flagged → archived), and maintains vault health with optional Obsidian integration via symlinks. This phase does NOT include the feedback SDK (Phase 5) or CLI scaffolding (Phase 6).

</domain>

<decisions>
## Implementation Decisions

### Vault structure
- **D-01:** `.knowledge/` directory at repo root with subdirectories: patterns/, hypotheses/, decisions/, retrospectives/, experiments/, _meta/
- **D-02:** Entry schema uses YAML frontmatter: type, status, confidence, source, created, updated, reference_count, tags
- **D-03:** Status values: active, validated (3+ references), flagged (30 days stale), archived (90 days after flagged)
- **D-04:** Vault uses Obsidian-compatible wikilinks (`[[entry-name]]`) for cross-references
- **D-05:** `_meta/index.md` auto-generated vault index listing all entries grouped by type
- **D-06:** `_meta/health.md` tracks staleness metrics, reference counts, and optimization suggestions

### Researcher teammate behavior
- **D-07:** Researcher creates new patterns from audit findings (Auditor Issues → pattern entries) and dev commits (successful approaches → decision entries)
- **D-08:** Researcher flags stale entries (30+ days without reference update) during each vault maintenance cycle
- **D-09:** Researcher archives entries that remain flagged for 90 days — moves to _meta/archived/ with archive timestamp
- **D-10:** Researcher updates reference_count when entries are cited in new patterns or decisions
- **D-11:** Structural evolution: when 5+ entries share a tag, Researcher suggests creating a subdirectory and files an Issue

### Obsidian integration
- **D-12:** Obsidian vault symlink created by `gc init` (Phase 6) — this phase only creates the `.knowledge/` structure that Obsidian reads
- **D-13:** Wikilinks format: `[[entry-name]]` without path prefix — Obsidian resolves these within the vault
- **D-14:** No Obsidian-specific config files in `.knowledge/` — Obsidian config lives in user's vault settings (outside repo)

### Implementation approach
- **D-15:** Vault operations implemented as bash module `.ground-control/scripts/vault.sh` sourcing config.sh
- **D-16:** Researcher prompt template at `.ground-control/prompts/researcher.md` already exists from Phase 2 — extend with vault operation instructions
- **D-17:** Vault health check callable via `/gc:vault-health` skill (already created in Phase 2 — wire to vault.sh functions)
- **D-18:** Entry creation uses a template function in vault.sh that generates frontmatter with defaults

### Claude's Discretion
- Exact YAML frontmatter field order and formatting
- Vault health scoring algorithm details
- Pattern extraction heuristics from audit findings
- Archive file naming convention
- Index generation formatting

</decisions>

<canonical_refs>
## Canonical References

- `docs/design.md` §7 (if exists) — Knowledge vault architecture
- `.ground-control/prompts/researcher.md` — Existing Researcher prompt (extend)
- `.ground-control/skills/gc-vault-health/SKILL.md` — Existing skill (wire to vault.sh)
- REQUIREMENTS.md VAULT-01 through VAULT-09

</canonical_refs>

<code_context>
## Existing Code Insights

### Reusable Assets
- `config.sh` — gc_log, gc_load_config for vault config section
- `researcher.md` — Phase 2 Researcher prompt template (extend with vault operations)
- `gc-vault-health` skill — Already created, needs wiring to vault.sh functions
- `gc-config/schema.ts` — Extend with VaultConfigSchema

### Integration Points
- `team-lead.sh` — Researcher teammate already dispatched; vault.sh functions used in Researcher prompt
- `researcher.md` — Add vault operation instructions (create, flag, archive, health check)
- `gc.config.json` — Add vault config section (staleness thresholds, archive policy)

</code_context>

<deferred>
## Deferred Ideas

- Feedback SDK and crash reporting — Phase 5
- T2 autonomous validation framework — Phase 5
- `gc init` scaffolding (including Obsidian symlink setup) — Phase 6
- Vault search CLI command — v2 (KNOW-02)
- Obsidian auto-install — v2 (KNOW-01)

</deferred>

---

*Phase: 04-knowledge-vault*
*Context gathered: 2026-03-23*
