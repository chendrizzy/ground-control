# Phase 4: Knowledge Vault - Research

**Researched:** 2026-03-23
**Domain:** Bash YAML frontmatter processing, knowledge vault lifecycle, Obsidian wikilink compatibility
**Confidence:** HIGH

## Summary

Phase 4 implements a self-optimizing knowledge vault at `.knowledge/` managed by the Researcher teammate. The vault stores patterns, hypotheses, decisions, retrospectives, and experiments as markdown files with YAML frontmatter. The Researcher creates entries from audit findings and dev commits, manages lifecycle transitions (active/validated/flagged/archived), updates reference counts, and maintains health metrics.

The core technical challenge is implementing YAML frontmatter parsing and manipulation in bash (`vault.sh`) without introducing new npm dependencies. The project already uses `node -e` one-liners for JSON parsing in lock.sh, audit-track.sh, and team-lead.sh -- this same pattern extends cleanly to YAML frontmatter via `awk` for extraction and `sed` for field updates. The frontmatter format is simple enough (flat key-value pairs, no nested YAML) that awk/sed handling is reliable and cross-platform.

The Researcher prompt at `.ground-control/prompts/researcher.md` already defines the full entry format, task priorities, and scope restrictions. This phase wires those instructions to actual vault.sh functions and extends the prompt with lifecycle automation instructions. The `gc-vault-health` skill already exists and needs wiring to vault.sh functions. The gc-config schema needs a `VaultConfigSchema` for staleness/archive thresholds.

**Primary recommendation:** Implement vault.sh as a functions-only bash module (matching lock.sh/health.sh pattern), use awk for frontmatter extraction and sed for field updates, extend the existing Researcher prompt with vault operation instructions, and add VaultConfigSchema to gc-config/schema.ts.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **D-01:** `.knowledge/` directory at repo root with subdirectories: patterns/, hypotheses/, decisions/, retrospectives/, experiments/, _meta/
- **D-02:** Entry schema uses YAML frontmatter: type, status, confidence, source, created, updated, reference_count, tags
- **D-03:** Status values: active, validated (3+ references), flagged (30 days stale), archived (90 days after flagged)
- **D-04:** Vault uses Obsidian-compatible wikilinks (`[[entry-name]]`) for cross-references
- **D-05:** `_meta/index.md` auto-generated vault index listing all entries grouped by type
- **D-06:** `_meta/health.md` tracks staleness metrics, reference counts, and optimization suggestions
- **D-07:** Researcher creates new patterns from audit findings (Auditor Issues -> pattern entries) and dev commits (successful approaches -> decision entries)
- **D-08:** Researcher flags stale entries (30+ days without reference update) during each vault maintenance cycle
- **D-09:** Researcher archives entries that remain flagged for 90 days -- moves to _meta/archived/ with archive timestamp
- **D-10:** Researcher updates reference_count when entries are cited in new patterns or decisions
- **D-11:** Structural evolution: when 5+ entries share a tag, Researcher suggests creating a subdirectory and files an Issue
- **D-12:** Obsidian vault symlink created by `gc init` (Phase 6) -- this phase only creates the `.knowledge/` structure that Obsidian reads
- **D-13:** Wikilinks format: `[[entry-name]]` without path prefix -- Obsidian resolves these within the vault
- **D-14:** No Obsidian-specific config files in `.knowledge/` -- Obsidian config lives in user's vault settings (outside repo)
- **D-15:** Vault operations implemented as bash module `.ground-control/scripts/vault.sh` sourcing config.sh
- **D-16:** Researcher prompt template at `.ground-control/prompts/researcher.md` already exists from Phase 2 -- extend with vault operation instructions
- **D-17:** Vault health check callable via `/gc:vault-health` skill (already created in Phase 2 -- wire to vault.sh functions)
- **D-18:** Entry creation uses a template function in vault.sh that generates frontmatter with defaults

### Claude's Discretion
- Exact YAML frontmatter field order and formatting
- Vault health scoring algorithm details
- Pattern extraction heuristics from audit findings
- Archive file naming convention
- Index generation formatting

### Deferred Ideas (OUT OF SCOPE)
- Feedback SDK and crash reporting -- Phase 5
- T2 autonomous validation framework -- Phase 5
- `gc init` scaffolding (including Obsidian symlink setup) -- Phase 6
- Vault search CLI command -- v2 (KNOW-02)
- Obsidian auto-install -- v2 (KNOW-01)
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| VAULT-01 | `.knowledge/` directory with patterns/, hypotheses/, decisions/, retrospectives/, experiments/, _meta/ | Directory structure creation in vault.sh `vault_init` function; matches design spec Section 7.1 |
| VAULT-02 | Entry schema uses YAML frontmatter (type, status, confidence, source, dates, reference_count, tags) | Frontmatter template generation via heredoc in vault.sh; awk-based field extraction for reading |
| VAULT-03 | Self-optimization lifecycle: active -> validated (3+ refs), active -> flagged (30 days stale), flagged -> archived (90 days) | Lifecycle functions in vault.sh using date arithmetic and `vault_update_field` sed operations |
| VAULT-04 | Researcher creates new patterns from audit findings and dev commits | Researcher prompt extension with pattern extraction instructions; vault.sh `vault_create_entry` function |
| VAULT-05 | Researcher flags stale entries and updates reference counts | `vault_flag_stale` and `vault_update_references` functions using find + awk + sed |
| VAULT-06 | Vault uses wikilinks (`[[entry-name]]`) for Obsidian-compatible cross-references | grep-based reference counting; wikilink format in entry template `## Related` section |
| VAULT-07 | `_meta/index.md` auto-generated vault index | `vault_generate_index` function iterating subdirectories and generating grouped markdown |
| VAULT-08 | `_meta/health.md` tracks staleness metrics and reference counts | `vault_health_check` function computing metrics and writing health report |
| VAULT-09 | Structural evolution -- researcher suggests subdirectory restructure when 5+ entries share a tag | `vault_check_evolution` function counting tag frequency and creating GitHub Issues via `gh` |
</phase_requirements>

## Standard Stack

### Core (No New Dependencies)

This phase uses only bash (awk, sed, find, grep, date) and the existing Node.js runtime for date arithmetic. No new npm packages required.

| Tool | Purpose | Why Standard |
|------|---------|--------------|
| awk | YAML frontmatter field extraction | Available in Git Bash on Windows and native on macOS. Handles `---` delimiter detection and key-value parsing reliably for flat YAML. |
| sed | YAML frontmatter field updates (in-place) | Cross-platform with `-i` caveat (see Pitfalls). Used for updating `status`, `updated`, `reference_count` fields. |
| find | Entry discovery, staleness detection | Already used in health.sh and researcher.md patterns. `-name "*.md" -not -path "*/_meta/*"` pattern established. |
| grep -r | Wikilink reference counting | `grep -rl "\[\[entry-name\]\]" .knowledge/` pattern already documented in researcher.md. |
| node -e | Date arithmetic, JSON operations | Established pattern from lock.sh (TTL calculation), audit-track.sh (marker I/O). Used for ISO-8601 date comparison. |

### Integration Points (Existing, Extended)

| Component | File | Change |
|-----------|------|--------|
| gc-config schema | `.ground-control/gc-config/schema.ts` | Add `VaultConfigSchema` with stale_days, archive_days, restructure_threshold |
| gc-config index | `.ground-control/gc-config/index.ts` | Add "vault" to VALID_SECTIONS, add case to getSectionData |
| Researcher prompt | `.ground-control/prompts/researcher.md` | Extend with vault.sh function usage instructions |
| gc-vault-health skill | `.ground-control/skills/gc-vault-health/SKILL.md` | Wire to vault.sh `vault_health_check` function |

## Architecture Patterns

### Recommended Project Structure

```
.ground-control/
  scripts/
    vault.sh              # NEW -- vault operations module (functions only)
  prompts/
    researcher.md         # EXTEND -- add vault operation instructions
  gc-config/
    schema.ts             # EXTEND -- add VaultConfigSchema
    index.ts              # EXTEND -- add "vault" section
  skills/
    gc-vault-health/
      SKILL.md            # EXTEND -- wire to vault.sh functions

.knowledge/               # NEW -- created by vault_init
  patterns/
  hypotheses/
  decisions/
  retrospectives/
  experiments/
  _meta/
    schema.md             # Entry template and rules
    index.md              # Auto-generated vault index
    health.md             # Staleness metrics, reference counts

tests/
  integration/
    test-vault.sh         # NEW -- vault.sh integration tests
  unit/
    vault-schema.test.ts  # NEW -- VaultConfigSchema tests
```

### Pattern 1: Functions-Only Bash Module (vault.sh)

**What:** vault.sh exports functions but has no entry-point code, matching the established pattern from lock.sh, health.sh, audit-track.sh, and team-lead.sh.

**When to use:** Always -- this is the project's standard module pattern.

**Example:**
```bash
#!/usr/bin/env bash
# vault.sh -- Knowledge vault operations for Ground Control
#
# Functions:
#   vault_init                          -- Create .knowledge/ directory structure
#   vault_create_entry TYPE SLUG        -- Create new vault entry with frontmatter
#   vault_read_field FILE FIELD         -- Read a YAML frontmatter field value
#   vault_update_field FILE FIELD VALUE -- Update a YAML frontmatter field
#   vault_flag_stale                    -- Flag entries not updated in stale_days
#   vault_archive_flagged               -- Archive entries flagged for archive_days
#   vault_update_references             -- Update reference_count for all entries
#   vault_generate_index                -- Regenerate _meta/index.md
#   vault_health_check                  -- Generate health metrics to _meta/health.md
#   vault_check_evolution               -- Check for structural evolution triggers
#
# This script has no entry-point side effects (functions only).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -n "${GC_DIR:-}" ] || source "$SCRIPT_DIR/config.sh"

# ── Load vault config ──
gc_load_config vault 2>/dev/null || true

VAULT_DIR=".knowledge"
VAULT_STALE_DAYS="${STALE_DAYS:-30}"
VAULT_ARCHIVE_DAYS="${ARCHIVE_DAYS:-90}"
VAULT_RESTRUCTURE_THRESHOLD="${RESTRUCTURE_THRESHOLD:-5}"
```

### Pattern 2: YAML Frontmatter Extraction via awk

**What:** Use awk to extract a specific field value from YAML frontmatter delimited by `---` markers.

**When to use:** Any time vault.sh needs to read a frontmatter field from a `.knowledge/*.md` file.

**Example:**
```bash
# Read a single frontmatter field from a markdown file.
# Args: FILE FIELD
# Output: field value on stdout, empty string if not found
vault_read_field() {
  local file="$1"
  local field="$2"

  if [ ! -f "$file" ]; then
    echo ""
    return 1
  fi

  awk -v field="$field" '
    /^---$/ { fm++; next }
    fm == 1 {
      # Match field: value (handles quoted and unquoted values)
      if ($0 ~ "^" field ":") {
        sub("^" field ":[[:space:]]*", "")
        # Strip surrounding quotes if present
        gsub(/^["'\''"]|["'\''"]$/, "")
        print
        exit
      }
    }
    fm >= 2 { exit }
  ' "$file"
}
```

**Cross-platform note:** This awk pattern uses only POSIX-compatible features. It works identically on macOS awk, GNU awk (gawk), and Git Bash's awk on Windows.

### Pattern 3: YAML Frontmatter Field Update via sed

**What:** Use sed to update a specific field in YAML frontmatter in-place.

**When to use:** Updating `status`, `updated`, `reference_count`, or other frontmatter fields.

**Example:**
```bash
# Update a frontmatter field value in-place.
# Args: FILE FIELD NEW_VALUE
# Handles the sed -i portability issue between macOS and GNU sed.
vault_update_field() {
  local file="$1"
  local field="$2"
  local value="$3"

  # Cross-platform sed -i (see Pitfall 1)
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sed -i '' "s/^${field}:.*/${field}: ${value}/" "$file"
  else
    sed -i "s/^${field}:.*/${field}: ${value}/" "$file"
  fi
}
```

### Pattern 4: Entry Creation via Heredoc Template

**What:** Generate a new vault entry with YAML frontmatter using a heredoc for clean multi-line output.

**When to use:** Creating new pattern, hypothesis, decision, retrospective, or experiment entries.

**Example:**
```bash
# Create a new vault entry with frontmatter defaults.
# Args: TYPE SLUG [SOURCE]
#   TYPE: pattern | hypothesis | decision | retrospective | experiment
#   SLUG: kebab-case filename (without .md)
#   SOURCE: audit-finding | dev-commit | manual (default: manual)
vault_create_entry() {
  local type="$1"
  local slug="$2"
  local source="${3:-manual}"

  # Determine directory from type
  local dir
  case "$type" in
    pattern)       dir="$VAULT_DIR/patterns" ;;
    hypothesis)    dir="$VAULT_DIR/hypotheses" ;;
    decision)      dir="$VAULT_DIR/decisions" ;;
    retrospective) dir="$VAULT_DIR/retrospectives" ;;
    experiment)    dir="$VAULT_DIR/experiments" ;;
    *)
      gc_log ERROR "vault" "Unknown entry type: $type"
      return 1
      ;;
  esac

  local filepath="$dir/${slug}.md"
  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  if [ -f "$filepath" ]; then
    gc_log WARN "vault" "Entry already exists: $filepath"
    return 1
  fi

  mkdir -p "$dir"

  cat > "$filepath" << EOF
---
type: ${type}
status: active
confidence: medium
source: ${source}
created: ${timestamp}
updated: ${timestamp}
reference_count: 0
tags: []
---

# ${slug}

## Context

## Details

## Related

EOF

  gc_log INFO "vault" "Created entry: $filepath"
  echo "$filepath"
}
```

### Pattern 5: Date Arithmetic via node -e

**What:** Use the existing `node -e` pattern for date calculations (staleness, archive windows).

**When to use:** Checking if an entry's `updated` field is older than stale_days or archive_days.

**Example:**
```bash
# Check if a date is older than N days ago.
# Args: ISO_DATE DAYS_THRESHOLD
# Returns: 0 if older (stale), 1 if within threshold
vault_is_stale() {
  local date_str="$1"
  local days="$2"

  local is_old
  is_old=$(node -e "
    const d = new Date(process.argv[1]);
    const threshold = Date.now() - (parseInt(process.argv[2]) * 86400000);
    console.log(d.getTime() < threshold ? 'true' : 'false');
  " "$date_str" "$days" 2>/dev/null) || is_old="false"

  [ "$is_old" = "true" ]
}
```

### Pattern 6: Wikilink Reference Counting

**What:** Count how many vault entries reference a given entry via `[[entry-name]]` wikilinks.

**When to use:** Updating `reference_count` fields and detecting validated entries (3+ references).

**Example:**
```bash
# Count references to a vault entry via wikilinks.
# Args: SLUG (entry name without .md)
# Output: integer count on stdout
vault_count_references() {
  local slug="$1"

  # grep for [[slug]] across all vault entries, excluding the entry itself
  local count
  count=$(grep -rl "\[\[${slug}\]\]" "$VAULT_DIR/" 2>/dev/null \
    | grep -v "_meta/" \
    | grep -v "/${slug}.md$" \
    | wc -l | tr -d ' ') || count="0"

  echo "$count"
}
```

### Anti-Patterns to Avoid

- **Installing yq or other YAML parsing tools:** The frontmatter is flat key-value pairs. awk handles this without additional dependencies. Adding yq would require installation on every device and complicate the zero-cost constraint.
- **Using the `yaml` npm package from bash:** The project's CLAUDE.md lists `yaml ^2.x` for TypeScript/Node.js usage. vault.sh is bash -- keep parsing in awk/sed to avoid Node.js startup overhead on every field read.
- **Parsing nested YAML:** The entry schema uses only flat key-value pairs (the only array is `tags: [...]`). Do not build a general-purpose YAML parser. Handle `tags` as a special case with bracket extraction.
- **Using file mtime for staleness:** Already learned from lock.sh (Pitfall 3) -- git pull resets mtime. Always use the `updated` field from YAML frontmatter.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Date arithmetic | Custom bash date math | `node -e` with Date API | Established pattern from lock.sh; handles timezones, ISO-8601 correctly |
| JSON construction | Manual printf JSON | `node -e` with JSON.stringify | Avoids escaping bugs in bash printf (lock.sh already uses this for complex JSON) |
| Cross-platform sed -i | Single sed command | Platform-detecting wrapper | macOS sed requires `sed -i ''`, GNU sed requires `sed -i` with no argument |
| Slug generation | Custom regex | `tr` pipeline | `echo "$title" \| tr '[:upper:]' '[:lower:]' \| tr ' ' '-' \| tr -cd 'a-z0-9-'` is sufficient |

**Key insight:** The project already established the `node -e` one-liner pattern for operations that are awkward in pure bash (date math, JSON parsing). Extend this pattern for vault operations rather than fighting bash limitations.

## Common Pitfalls

### Pitfall 1: sed -i Portability Between macOS and GNU

**What goes wrong:** `sed -i 's/old/new/' file` works on GNU sed (Linux, Git Bash on Windows) but fails on macOS because macOS sed requires an explicit backup extension: `sed -i '' 's/old/new/' file`.
**Why it happens:** macOS ships BSD sed which has different `-i` flag semantics.
**How to avoid:** Use a platform-detecting wrapper function. The project already detects `$OSTYPE` in platform.sh. Create a `_vault_sed_i` helper:
```bash
_vault_sed_i() {
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sed -i '' "$@"
  else
    sed -i "$@"
  fi
}
```
**Warning signs:** Tests pass on Windows/Linux but fail on macOS with "extra characters after \p command" error.

### Pitfall 2: File mtime Reset by git pull

**What goes wrong:** Using `find -mtime +30` to detect stale entries gives incorrect results after `git pull` because git resets file modification times to the checkout time.
**Why it happens:** git does not preserve original file timestamps; all files get current time on checkout/pull.
**How to avoid:** Always use the `updated` field from YAML frontmatter for staleness checks. The existing researcher.md already shows the `find -mtime +30` pattern -- this needs to be corrected in the prompt to use `vault_read_field` + `vault_is_stale` instead.
**Warning signs:** Entries get flagged/unflagged incorrectly after git sync operations.

### Pitfall 3: awk Frontmatter Parsing with Nested Content

**What goes wrong:** If markdown body content contains `---` (horizontal rules), awk-based frontmatter extraction reads into the body.
**Why it happens:** awk counts `---` delimiters, but `---` is valid markdown for horizontal rules.
**How to avoid:** The awk parser should exit after the second `---` delimiter (frontmatter close). The pattern in Pattern 2 above uses `fm >= 2 { exit }` which handles this correctly.
**Warning signs:** Field reads return unexpected values or empty strings for entries with horizontal rules.

### Pitfall 4: Tags Array Parsing in awk

**What goes wrong:** The `tags` field uses YAML array syntax `[tag1, tag2]` which doesn't match the simple `key: value` awk pattern.
**Why it happens:** Tags is the one non-scalar field in the frontmatter schema.
**How to avoid:** Handle tags as a special case. Extract the bracket content and split by comma:
```bash
vault_read_tags() {
  local file="$1"
  local raw
  raw=$(vault_read_field "$file" "tags")
  # Strip brackets and split by comma
  echo "$raw" | tr -d '[]' | tr ',' '\n' | sed 's/^[[:space:]]*//' | sed '/^$/d'
}
```
**Warning signs:** Tag-based operations (structural evolution, index grouping) silently produce empty results.

### Pitfall 5: Race Condition on Vault Writes

**What goes wrong:** Two teammates (Developer via vault reference, Researcher via vault update) modify the same vault entry simultaneously.
**Why it happens:** The Researcher runs after the Developer in the dispatch sequence, but both may have been spawned with stale file state.
**How to avoid:** This is already handled by the sequential dispatch pattern (protocol.md: Developer -> Auditor -> Researcher). The Researcher always runs last, seeing the Developer's committed changes. No additional locking needed.
**Warning signs:** None expected with current sequential dispatch. Would become an issue only if parallel dispatch were implemented.

### Pitfall 6: Slug Collision in Entry Names

**What goes wrong:** Two entries with similar names produce the same slug (e.g., "cross-platform paths" and "Cross Platform Paths" both become `cross-platform-paths.md`).
**Why it happens:** Slug generation normalizes case and punctuation.
**How to avoid:** `vault_create_entry` checks if the file exists and returns error. The Researcher should append a disambiguating suffix (e.g., date or counter) when collision is detected.
**Warning signs:** "Entry already exists" errors in Researcher output.

## Code Examples

### Vault Initialization Function

```bash
# Source: Derived from design spec Section 7.1 and D-01
vault_init() {
  if [ -d "$VAULT_DIR" ]; then
    gc_log DEBUG "vault" "Vault already exists at $VAULT_DIR"
    return 0
  fi

  mkdir -p "$VAULT_DIR/patterns"
  mkdir -p "$VAULT_DIR/hypotheses"
  mkdir -p "$VAULT_DIR/decisions"
  mkdir -p "$VAULT_DIR/retrospectives"
  mkdir -p "$VAULT_DIR/experiments"
  mkdir -p "$VAULT_DIR/_meta"
  mkdir -p "$VAULT_DIR/_meta/archived"

  # Create schema seed file
  cat > "$VAULT_DIR/_meta/schema.md" << 'SCHEMA'
---
type: meta
status: active
---

# Vault Entry Schema

## Required Frontmatter Fields

| Field | Type | Values |
|-------|------|--------|
| type | string | pattern, hypothesis, decision, retrospective, experiment |
| status | string | active, validated, flagged, archived, superseded |
| confidence | string | low, medium, high |
| source | string | audit-finding, dev-commit, manual, experiment |
| created | ISO-8601 | Auto-set on creation |
| updated | ISO-8601 | Updated on any modification |
| reference_count | integer | Auto-updated by Researcher |
| tags | array | e.g., [cross-platform, error-handling] |

## Status Lifecycle

- active -> validated (3+ reference_count)
- active -> flagged (30 days without update)
- flagged -> active (re-validated with new information)
- flagged -> archived (90 days after flagging)
- active -> superseded (replaced by newer entry)

## Wikilinks

Use `[[entry-name]]` (no path prefix) for cross-references.
Obsidian resolves these within the vault automatically.
SCHEMA

  # Create initial health report
  vault_health_check

  # Create initial index
  vault_generate_index

  gc_log INFO "vault" "Vault initialized at $VAULT_DIR"
}
```

### Stale Entry Flagging

```bash
# Source: D-03, D-08 lifecycle requirements
vault_flag_stale() {
  local flagged_count=0

  # Find all active entries
  while IFS= read -r file; do
    local status
    status=$(vault_read_field "$file" "status")

    # Only flag active entries (not already flagged/archived/validated)
    if [ "$status" != "active" ]; then
      continue
    fi

    local updated
    updated=$(vault_read_field "$file" "updated")

    if [ -z "$updated" ]; then
      continue
    fi

    if vault_is_stale "$updated" "$VAULT_STALE_DAYS"; then
      vault_update_field "$file" "status" "flagged"
      vault_update_field "$file" "updated" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      gc_log INFO "vault" "Flagged stale entry: $file (last updated: $updated)"
      flagged_count=$((flagged_count + 1))
    fi
  done < <(find "$VAULT_DIR" -name "*.md" -not -path "$VAULT_DIR/_meta/*")

  echo "$flagged_count"
}
```

### Archive Flagged Entries

```bash
# Source: D-03, D-09 -- archive entries flagged for archive_days
vault_archive_flagged() {
  local archived_count=0
  local archive_dir="$VAULT_DIR/_meta/archived"
  mkdir -p "$archive_dir"

  while IFS= read -r file; do
    local status
    status=$(vault_read_field "$file" "status")

    if [ "$status" != "flagged" ]; then
      continue
    fi

    local updated
    updated=$(vault_read_field "$file" "updated")

    if [ -z "$updated" ]; then
      continue
    fi

    if vault_is_stale "$updated" "$VAULT_ARCHIVE_DAYS"; then
      local basename
      basename=$(basename "$file")
      local timestamp
      timestamp=$(date -u '+%Y%m%dT%H%M%SZ')

      # Update status before moving
      vault_update_field "$file" "status" "archived"
      vault_update_field "$file" "updated" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

      # Move to archive with timestamp prefix
      mv "$file" "$archive_dir/${timestamp}-${basename}"
      gc_log INFO "vault" "Archived entry: $file -> $archive_dir/${timestamp}-${basename}"
      archived_count=$((archived_count + 1))
    fi
  done < <(find "$VAULT_DIR" -name "*.md" -not -path "$VAULT_DIR/_meta/*")

  echo "$archived_count"
}
```

### Health Check and Metrics

```bash
# Source: D-06, VAULT-08
vault_health_check() {
  local total=0 active=0 validated=0 flagged=0 archived=0 superseded=0
  local total_refs=0
  local stalest_date="" stalest_entry=""

  while IFS= read -r file; do
    total=$((total + 1))

    local status
    status=$(vault_read_field "$file" "status")
    case "$status" in
      active)     active=$((active + 1)) ;;
      validated)  validated=$((validated + 1)) ;;
      flagged)    flagged=$((flagged + 1)) ;;
      archived)   archived=$((archived + 1)) ;;
      superseded) superseded=$((superseded + 1)) ;;
    esac

    local refs
    refs=$(vault_read_field "$file" "reference_count")
    refs="${refs:-0}"
    total_refs=$((total_refs + refs))

    local updated
    updated=$(vault_read_field "$file" "updated")
    if [ -n "$updated" ]; then
      if [ -z "$stalest_date" ] || [[ "$updated" < "$stalest_date" ]]; then
        stalest_date="$updated"
        stalest_entry=$(basename "$file" .md)
      fi
    fi
  done < <(find "$VAULT_DIR" -name "*.md" -not -path "$VAULT_DIR/_meta/*")

  local avg_refs=0
  if (( total > 0 )); then
    avg_refs=$((total_refs / total))
  fi

  # Determine warnings
  local warnings=""
  if (( flagged > total / 4 )) && (( total > 4 )); then
    warnings="${warnings}- Over 25% of entries are flagged as stale\n"
  fi
  if [ -n "$stalest_date" ] && vault_is_stale "$stalest_date" 60; then
    warnings="${warnings}- Stalest entry is over 60 days old: ${stalest_entry}\n"
  fi
  if [ -z "$warnings" ]; then
    warnings="None"
  fi

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  # Write health report
  cat > "$VAULT_DIR/_meta/health.md" << EOF
---
type: meta
generated: ${timestamp}
---

# Vault Health Report

**Generated:** ${timestamp}

## Metrics

| Metric | Value |
|--------|-------|
| Total Entries | ${total} |
| Active | ${active} |
| Validated | ${validated} |
| Flagged | ${flagged} |
| Archived | ${archived} |
| Superseded | ${superseded} |
| Average Reference Count | ${avg_refs} |
| Stalest Entry | ${stalest_entry:-N/A} (${stalest_date:-N/A}) |

## Warnings

${warnings}

## Optimization Suggestions

$(if (( total == 0 )); then echo "- Vault is empty. Researcher should begin capturing patterns from development activity."; fi)
$(if (( flagged > 0 )); then echo "- ${flagged} entries flagged for review. Consider archiving or updating with new information."; fi)
EOF

  gc_log INFO "vault" "Health check complete: total=$total active=$active flagged=$flagged"
}
```

### Index Generation

```bash
# Source: D-05, VAULT-07
vault_generate_index() {
  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  cat > "$VAULT_DIR/_meta/index.md" << EOF
---
type: meta
generated: ${timestamp}
---

# Knowledge Vault Index

**Auto-generated:** ${timestamp}
**Do not edit manually** -- regenerated by Researcher teammate.

EOF

  # Generate sections for each entry type
  for type_dir in patterns hypotheses decisions retrospectives experiments; do
    local dir_path="$VAULT_DIR/$type_dir"
    local display_name
    display_name=$(echo "$type_dir" | sed 's/./\U&/')  # Capitalize first letter

    echo "## ${display_name}" >> "$VAULT_DIR/_meta/index.md"
    echo "" >> "$VAULT_DIR/_meta/index.md"

    if [ -d "$dir_path" ] && [ "$(ls -A "$dir_path" 2>/dev/null)" ]; then
      for entry in "$dir_path"/*.md; do
        local slug
        slug=$(basename "$entry" .md)
        local status
        status=$(vault_read_field "$entry" "status")
        local confidence
        confidence=$(vault_read_field "$entry" "confidence")
        echo "- [[${slug}]] (${status:-unknown}, ${confidence:-unknown})" >> "$VAULT_DIR/_meta/index.md"
      done
    else
      echo "*No entries yet.*" >> "$VAULT_DIR/_meta/index.md"
    fi

    echo "" >> "$VAULT_DIR/_meta/index.md"
  done
}
```

### Structural Evolution Check

```bash
# Source: D-11, VAULT-09
vault_check_evolution() {
  # Count tag frequency across all entries
  local tag_counts
  tag_counts=$(mktemp)

  while IFS= read -r file; do
    vault_read_tags "$file" | while IFS= read -r tag; do
      if [ -n "$tag" ]; then
        echo "$tag"
      fi
    done
  done < <(find "$VAULT_DIR" -name "*.md" -not -path "$VAULT_DIR/_meta/*") \
    | sort | uniq -c | sort -rn > "$tag_counts"

  # Check for tags with 5+ entries
  while read -r count tag; do
    if (( count >= VAULT_RESTRUCTURE_THRESHOLD )); then
      gc_log INFO "vault" "Structural evolution trigger: tag '$tag' has $count entries (threshold: $VAULT_RESTRUCTURE_THRESHOLD)"

      # Create GitHub Issue suggesting restructure
      gh issue create \
        --title "[Vault] Structural evolution: create ${tag}/ subdirectory" \
        --body "## Suggestion

The knowledge vault tag \`${tag}\` now has ${count} entries (threshold: ${VAULT_RESTRUCTURE_THRESHOLD}).

Consider creating a dedicated subdirectory for this topic to improve organization.

## Entries with this tag

\`\`\`bash
grep -rl '${tag}' .knowledge/ --include='*.md' | grep -v _meta/
\`\`\`

## Generated By
Automated vault structural evolution check by Ground Control Researcher." \
        --label "component:vault" \
        --label "severity:P3" 2>/dev/null || \
        gc_log WARN "vault" "Failed to create evolution issue for tag '$tag'"
    fi
  done < "$tag_counts"

  rm -f "$tag_counts"
}
```

### VaultConfigSchema (TypeScript)

```typescript
// Source: Design spec Section 9.2 vault config
export const VaultConfigSchema = z.object({
  enabled: z.boolean().default(true),
  stale_days: z.number().min(1).default(30),
  archive_days: z.number().min(1).default(90),
  restructure_threshold: z.number().min(2).default(5),
});

export type VaultConfig = z.infer<typeof VaultConfigSchema>;
```

### Researcher Prompt Extension (Key Additions)

The existing researcher.md needs these additions for vault.sh integration:

```markdown
## Vault Operations (via vault.sh)

The vault.sh module provides functions for vault management. Source it before use:

\`\`\`bash
source .ground-control/scripts/vault.sh
\`\`\`

### Creating Entries

\`\`\`bash
# Create a pattern from an audit finding
vault_create_entry "pattern" "cross-platform-path-handling" "audit-finding"

# Create a decision from a dev approach
vault_create_entry "decision" "sequential-teammate-dispatch" "dev-commit"
\`\`\`

### Lifecycle Management

\`\`\`bash
# Flag stale entries (run every cycle)
vault_flag_stale

# Archive long-flagged entries
vault_archive_flagged

# Update all reference counts
vault_update_references

# Promote entries with 3+ references to validated
vault_promote_validated
\`\`\`

### Health and Index

\`\`\`bash
# Generate health report
vault_health_check

# Regenerate index
vault_generate_index

# Check for structural evolution
vault_check_evolution
\`\`\`
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| yq for YAML parsing | awk/sed for flat YAML; yq for complex | Ongoing | yq is overkill for frontmatter-level YAML; awk is sufficient and zero-dependency |
| File mtime for staleness | YAML frontmatter `updated` field | Learned in Phase 3 | git operations reset mtime; frontmatter dates are the only reliable source |
| Obsidian wikilinks with paths | `[[name]]` without path prefix | Obsidian convention | Obsidian resolves wikilinks across the entire vault regardless of subdirectory |

**Deprecated/outdated:**
- Using `find -mtime` for vault staleness detection. The existing researcher.md currently shows this pattern -- it must be replaced with frontmatter-based date checking.

## Open Questions

1. **Tag Array Syntax Normalization**
   - What we know: YAML allows both `tags: [a, b]` and multi-line `tags:\n  - a\n  - b` syntax
   - What's unclear: Which format the Researcher will naturally produce when creating entries
   - Recommendation: Standardize on inline `tags: [a, b]` in the template; the awk parser handles this; document in schema.md

2. **Validated Status Promotion Timing**
   - What we know: Entries with 3+ references should transition from `active` to `validated` (D-03)
   - What's unclear: Should this happen during reference count updates or as a separate pass?
   - Recommendation: Combine into `vault_update_references` -- after updating counts, promote any with count >= 3

3. **Archive Directory Browsability in Obsidian**
   - What we know: Archived entries move to `_meta/archived/`. Obsidian can see files in `_meta/`.
   - What's unclear: Whether archived entries showing in Obsidian graph is desirable
   - Recommendation: This is fine -- archived entries are still searchable. Their `status: archived` frontmatter distinguishes them. No exclusion needed.

## Validation Architecture

### Test Framework

| Property | Value |
|----------|-------|
| Framework | Vitest 4.1 (unit) + bash test scripts (integration) |
| Config file | `vitest.config.ts` (exists) |
| Quick run command | `npm run test:unit` |
| Full suite command | `npm test && bash tests/integration/run-all.sh` |

### Phase Requirements to Test Map

| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| VAULT-01 | Directory structure creation | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-02 | Frontmatter field read/write | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-03 | Lifecycle transitions (flag/archive/validate) | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-04 | Entry creation with correct type/source | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-05 | Stale flagging and reference count update | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-06 | Wikilink reference counting | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-07 | Index generation content | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-08 | Health report metrics accuracy | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| VAULT-09 | Evolution check with threshold | integration | `bash tests/integration/test-vault.sh` | Wave 0 |
| N/A | VaultConfigSchema validation | unit | `npm run test:unit` | Wave 0 |

### Sampling Rate

- **Per task commit:** `bash tests/integration/test-vault.sh`
- **Per wave merge:** `npm test && bash tests/integration/run-all.sh`
- **Phase gate:** Full suite green before `/gsd:verify-work`

### Wave 0 Gaps

- [ ] `tests/integration/test-vault.sh` -- vault.sh integration tests (pattern: test-audit-track.sh)
- [ ] `tests/unit/vault-schema.test.ts` -- VaultConfigSchema Zod validation tests (pattern: lock-schema.test.ts)
- [ ] Add `test-vault.sh` to `tests/integration/run-all.sh`

## Sources

### Primary (HIGH confidence)
- Design spec `docs/design.md` Section 7 (Section 8 in file) -- Knowledge vault architecture, entry schema, lifecycle, Obsidian integration
- Existing codebase: lock.sh, health.sh, audit-track.sh, team-lead.sh -- established bash module patterns, node -e pattern, test patterns
- Existing researcher.md prompt -- entry format, task priorities, scope restrictions
- Existing gc-vault-health SKILL.md -- health check interface contract
- Existing gc-config/schema.ts -- Zod schema pattern for config sections

### Secondary (MEDIUM confidence)
- [Parse YAML from bash with sed and awk (GitHub Gist)](https://gist.github.com/briantjacobs/7753bf850ca5e39be409) -- awk-based YAML parsing patterns
- [Read YAML file from Bash script (GitHub Gist)](https://gist.github.com/pkuczynski/8665367) -- bash YAML variable assignment
- [How to parse YAML file in bash (LinuxHint)](https://linuxhint.com/parse-yaml-file-bash/) -- sed/awk approach validation
- [Generate Jekyll frontmatter with bash](https://tlatsas.github.io/2011/08/31/generate-jekyll-front-matter-with-bash/) -- heredoc template generation pattern
- [Obsidian Forum: Wikilinks vs Markdown links](https://forum.obsidian.md/t/wikilink-vs-markdown-the-latter-suffers-from-lack-of-support/86920) -- wikilink format for backlink support

### Tertiary (LOW confidence)
- None -- all research domains are well-covered by codebase patterns and verified documentation

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- no new dependencies; extends established bash patterns already proven in Phases 1-3
- Architecture: HIGH -- follows exact module pattern (functions-only, source config.sh, gc_load_config) from lock.sh/health.sh/audit-track.sh
- Pitfalls: HIGH -- most pitfalls are already-learned lessons from Phase 3 (mtime vs JSON timestamp) or well-documented cross-platform issues (sed -i)
- Validation: HIGH -- test infrastructure exists (Vitest + bash integration scripts), test patterns established

**Research date:** 2026-03-23
**Valid until:** 2026-04-23 (stable -- bash tooling and patterns are mature)
