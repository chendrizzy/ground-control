#!/usr/bin/env bash
# vault.sh -- Knowledge vault operations for Ground Control
#
# Functions:
#   vault_init                          -- Create .knowledge/ directory structure
#   vault_create_entry TYPE SLUG [SRC]  -- Create a new vault entry with YAML frontmatter
#   vault_read_field FILE FIELD         -- Extract a YAML frontmatter field value
#   vault_update_field FILE FIELD VALUE -- Update a YAML frontmatter field in-place
#   vault_read_tags FILE                -- Parse tags array into one-per-line output
#   vault_is_stale DATE_STR DAYS        -- Check if a date is older than DAYS
#   vault_count_references SLUG         -- Count [[wikilink]] references to an entry
#   vault_flag_stale                    -- Flag active entries older than VAULT_STALE_DAYS
#   vault_archive_flagged               -- Archive flagged entries older than VAULT_ARCHIVE_DAYS
#   vault_update_references             -- Update reference_count for all entries
#   vault_promote_validated             -- Promote active entries with 3+ references
#   vault_generate_index                -- Generate _meta/index.md grouped by type
#   vault_health_check                  -- Generate _meta/health.md with vault metrics
#   vault_check_evolution               -- Detect tags above threshold, suggest restructure
#   _vault_sed_i                        -- Cross-platform sed -i wrapper
#
# Sources: config.sh (for gc_log, gc_load_config)
#
# This script has no entry-point side effects (functions only).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source dependencies if not already loaded
[ -n "${GC_DIR:-}" ] || source "$SCRIPT_DIR/config.sh"

# Load vault config via gc_load_config
gc_load_config vault 2>/dev/null || true

VAULT_DIR=".knowledge"
VAULT_STALE_DAYS="${STALE_DAYS:-30}"
VAULT_ARCHIVE_DAYS="${ARCHIVE_DAYS:-90}"
VAULT_RESTRUCTURE_THRESHOLD="${RESTRUCTURE_THRESHOLD:-5}"

# Valid entry types and their subdirectories
_VAULT_VALID_TYPES="pattern hypothesis decision retrospective experiment"

# ══════════════════════════════════════════════════════════════
# INTERNAL: Cross-platform sed -i wrapper
# ══════════════════════════════════════════════════════════════

# macOS sed requires -i '' while GNU sed uses -i alone.
# Detects platform via OSTYPE and dispatches accordingly.
_vault_sed_i() {
  local expression="$1"
  local file="$2"

  if [[ "${OSTYPE:-}" == darwin* ]]; then
    sed -i '' "$expression" "$file"
  else
    sed -i "$expression" "$file"
  fi
}

# ══════════════════════════════════════════════════════════════
# vault_init -- Create .knowledge/ directory structure
# ══════════════════════════════════════════════════════════════

# Creates the vault directory with all required subdirectories:
#   patterns/, hypotheses/, decisions/, retrospectives/, experiments/
#   _meta/, _meta/archived/
# Also creates _meta/schema.md with entry schema documentation.
# Idempotent: returns 0 if already exists.
vault_init() {
  mkdir -p "$VAULT_DIR/patterns"
  mkdir -p "$VAULT_DIR/hypotheses"
  mkdir -p "$VAULT_DIR/decisions"
  mkdir -p "$VAULT_DIR/retrospectives"
  mkdir -p "$VAULT_DIR/experiments"
  mkdir -p "$VAULT_DIR/_meta/archived"

  # Create schema documentation if it doesn't exist
  if [ ! -f "$VAULT_DIR/_meta/schema.md" ]; then
    cat > "$VAULT_DIR/_meta/schema.md" << 'SCHEMA_EOF'
# Vault Entry Schema

## YAML Frontmatter Fields

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| type | string | yes | Entry type: pattern, hypothesis, decision, retrospective, experiment |
| status | string | yes | Lifecycle: active, validated, flagged, archived, superseded |
| confidence | string | yes | Confidence level: low, medium, high |
| source | string | no | Origin of the entry (e.g., phase reference, observation) |
| created | datetime | yes | ISO-8601 creation timestamp |
| updated | datetime | yes | ISO-8601 last update timestamp |
| reference_count | number | yes | Count of [[wikilink]] references from other entries |
| tags | array | yes | Searchable tags for categorization |

## Lifecycle States

- **active**: Entry is current and in use
- **validated**: Entry has been confirmed through practice
- **flagged**: Entry needs review (stale or contradicted)
- **archived**: Entry is no longer relevant (moved to _meta/archived/)
- **superseded**: Entry replaced by a newer entry

## Wikilinks

Use `[[entry-slug]]` to reference other vault entries. Reference counts are
updated during vault health checks.
SCHEMA_EOF
  fi

  gc_log INFO "vault" "Vault initialized at $VAULT_DIR"
  return 0
}

# ══════════════════════════════════════════════════════════════
# vault_read_field -- Extract a YAML frontmatter field value
# ══════════════════════════════════════════════════════════════

# Uses awk to parse YAML frontmatter between --- markers.
# Strips surrounding quotes from values.
# Args: FILE FIELD
# Stdout: field value
# Returns: 1 if file missing
vault_read_field() {
  local file="$1"
  local field="$2"

  if [ ! -f "$file" ]; then
    return 1
  fi

  local value
  value=$(awk -v field="$field" '
    BEGIN { fm=0 }
    /^---$/ { fm++; next }
    fm == 1 {
      # Match field: value
      if ($0 ~ "^" field ":") {
        sub("^" field ":[[:space:]]*", "")
        # Strip surrounding quotes
        gsub(/^["'\'']|["'\'']$/, "")
        print
        exit
      }
    }
    fm >= 2 { exit }
  ' "$file")

  echo "$value"
}

# ══════════════════════════════════════════════════════════════
# vault_update_field -- Update a YAML frontmatter field in-place
# ══════════════════════════════════════════════════════════════

# Uses _vault_sed_i to replace FIELD: .* with FIELD: VALUE.
# Args: FILE FIELD VALUE
vault_update_field() {
  local file="$1"
  local field="$2"
  local value="$3"

  if [ ! -f "$file" ]; then
    return 1
  fi

  _vault_sed_i "s|^${field}:.*|${field}: ${value}|" "$file"
}

# ══════════════════════════════════════════════════════════════
# vault_read_tags -- Parse tags array from frontmatter
# ══════════════════════════════════════════════════════════════

# Reads tags field, strips brackets, splits by comma, trims whitespace.
# Outputs one tag per line.
# Args: FILE
vault_read_tags() {
  local file="$1"

  local raw_tags
  raw_tags=$(vault_read_field "$file" "tags") || return 1

  # Strip brackets
  raw_tags="${raw_tags#[}"
  raw_tags="${raw_tags%]}"

  # Split by comma, trim whitespace, output one per line
  echo "$raw_tags" | tr ',' '\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//' | grep -v '^$'
}

# ══════════════════════════════════════════════════════════════
# vault_create_entry -- Create a new vault entry
# ══════════════════════════════════════════════════════════════

# Creates a markdown file with YAML frontmatter in the appropriate subdirectory.
# Args: TYPE SLUG [SOURCE]
#   TYPE: pattern, hypothesis, decision, retrospective, experiment
#   SLUG: entry filename (without .md)
#   SOURCE: optional origin reference
# Stdout: filepath of created entry
# Returns: 1 if type invalid or entry already exists
vault_create_entry() {
  local entry_type="$1"
  local slug="$2"
  local source="${3:-}"

  # Validate type
  local valid=false
  for t in $_VAULT_VALID_TYPES; do
    if [ "$t" = "$entry_type" ]; then
      valid=true
      break
    fi
  done

  if [ "$valid" = "false" ]; then
    gc_log WARN "vault" "Invalid entry type: $entry_type"
    return 1
  fi

  # Map type to subdirectory (pluralize)
  local subdir
  case "$entry_type" in
    pattern)        subdir="patterns" ;;
    hypothesis)     subdir="hypotheses" ;;
    decision)       subdir="decisions" ;;
    retrospective)  subdir="retrospectives" ;;
    experiment)     subdir="experiments" ;;
  esac

  local filepath="$VAULT_DIR/$subdir/${slug}.md"

  # Check for duplicate
  if [ -f "$filepath" ]; then
    gc_log WARN "vault" "Entry already exists: $filepath"
    return 1
  fi

  # Ensure directory exists
  mkdir -p "$VAULT_DIR/$subdir"

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  # Write entry with YAML frontmatter
  cat > "$filepath" << ENTRY_EOF
---
type: ${entry_type}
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

ENTRY_EOF

  gc_log INFO "vault" "Created entry: $filepath"
  echo "$filepath"
  return 0
}

# ══════════════════════════════════════════════════════════════
# vault_is_stale -- Check if a date is older than threshold
# ══════════════════════════════════════════════════════════════

# Uses node -e to compare dates (cross-platform safe).
# Args: DATE_STR DAYS
# Returns: 0 if older than DAYS (stale), 1 if within range (fresh)
vault_is_stale() {
  local date_str="$1"
  local days="$2"

  local is_stale
  is_stale=$(node -e "
    const created = new Date(process.argv[1]);
    const threshold = Number(process.argv[2]) * 86400000;
    const age = Date.now() - created.getTime();
    console.log(age > threshold ? 'true' : 'false');
  " "$date_str" "$days" 2>/dev/null) || is_stale="false"

  if [ "$is_stale" = "true" ]; then
    return 0
  else
    return 1
  fi
}

# ══════════════════════════════════════════════════════════════
# vault_count_references -- Count [[wikilink]] references
# ══════════════════════════════════════════════════════════════

# Searches for [[SLUG]] across all vault entries, excluding _meta/
# and the entry itself.
# Args: SLUG
# Stdout: reference count (number)
vault_count_references() {
  local slug="$1"

  local matching_files
  matching_files=$(grep -rl "\[\[${slug}\]\]" "$VAULT_DIR" 2>/dev/null || true)

  local count
  if [ -z "$matching_files" ]; then
    count="0"
  else
    count=$(echo "$matching_files" \
      | grep -v '_meta/' \
      | grep -v "${slug}.md" \
      | wc -l \
      | tr -d ' ') || count="0"
  fi

  echo "$count"
}

# ══════════════════════════════════════════════════════════════
# vault_flag_stale -- Flag active entries older than VAULT_STALE_DAYS
# ══════════════════════════════════════════════════════════════

# Scans all vault entries (excluding _meta/). For each entry with
# status "active" and an `updated` date older than VAULT_STALE_DAYS,
# sets status to "flagged" and updates the timestamp.
# Stdout: count of entries flagged
vault_flag_stale() {
  local flagged=0

  while IFS= read -r file; do
    [ -n "$file" ] || continue

    local status
    status=$(vault_read_field "$file" "status")
    [ "$status" = "active" ] || continue

    local updated
    updated=$(vault_read_field "$file" "updated")
    [ -n "$updated" ] || continue

    if vault_is_stale "$updated" "$VAULT_STALE_DAYS"; then
      vault_update_field "$file" "status" "flagged"
      vault_update_field "$file" "updated" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      gc_log INFO "vault" "Flagged stale entry: $file"
      flagged=$((flagged + 1))
    fi
  done < <(find "$VAULT_DIR" -name '*.md' -not -path '*/_meta/*' 2>/dev/null)

  echo "$flagged"
}

# ══════════════════════════════════════════════════════════════
# vault_archive_flagged -- Archive flagged entries older than VAULT_ARCHIVE_DAYS
# ══════════════════════════════════════════════════════════════

# Scans all vault entries (excluding _meta/). For each entry with
# status "flagged" and an `updated` date older than VAULT_ARCHIVE_DAYS,
# sets status to "archived", updates timestamp, and moves the file
# to _meta/archived/ with a timestamp prefix.
# Stdout: count of entries archived
vault_archive_flagged() {
  local archived=0

  mkdir -p "$VAULT_DIR/_meta/archived"

  while IFS= read -r file; do
    [ -n "$file" ] || continue

    local status
    status=$(vault_read_field "$file" "status")
    [ "$status" = "flagged" ] || continue

    local updated
    updated=$(vault_read_field "$file" "updated")
    [ -n "$updated" ] || continue

    if vault_is_stale "$updated" "$VAULT_ARCHIVE_DAYS"; then
      vault_update_field "$file" "status" "archived"
      vault_update_field "$file" "updated" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      local timestamp
      timestamp=$(date -u '+%Y%m%dT%H%M%SZ')
      local basename_file
      basename_file=$(basename "$file")
      mv "$file" "$VAULT_DIR/_meta/archived/${timestamp}-${basename_file}"
      gc_log INFO "vault" "Archived entry: $file -> _meta/archived/${timestamp}-${basename_file}"
      archived=$((archived + 1))
    fi
  done < <(find "$VAULT_DIR" -name '*.md' -not -path '*/_meta/*' 2>/dev/null)

  echo "$archived"
}

# ══════════════════════════════════════════════════════════════
# vault_update_references -- Update reference_count for all entries
# ══════════════════════════════════════════════════════════════

# Scans all vault entries (excluding _meta/). For each, counts
# [[wikilink]] references from other entries and updates the
# reference_count frontmatter field.
vault_update_references() {
  while IFS= read -r file; do
    [ -n "$file" ] || continue

    local slug
    slug=$(basename "$file" .md)
    local count
    count=$(vault_count_references "$slug")
    vault_update_field "$file" "reference_count" "$count"
    gc_log DEBUG "vault" "Updated refs for $slug: $count"
  done < <(find "$VAULT_DIR" -name '*.md' -not -path '*/_meta/*' 2>/dev/null)
}

# ══════════════════════════════════════════════════════════════
# vault_promote_validated -- Promote active entries with 3+ refs
# ══════════════════════════════════════════════════════════════

# Scans all vault entries (excluding _meta/). For each "active" entry
# with reference_count >= 3, promotes status to "validated".
vault_promote_validated() {
  while IFS= read -r file; do
    [ -n "$file" ] || continue

    local status
    status=$(vault_read_field "$file" "status")
    [ "$status" = "active" ] || continue

    local ref_count
    ref_count=$(vault_read_field "$file" "reference_count")
    ref_count="${ref_count:-0}"

    if [ "$ref_count" -ge 3 ] 2>/dev/null; then
      vault_update_field "$file" "status" "validated"
      vault_update_field "$file" "updated" "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
      gc_log INFO "vault" "Promoted to validated: $file (refs: $ref_count)"
    fi
  done < <(find "$VAULT_DIR" -name '*.md' -not -path '*/_meta/*' 2>/dev/null)
}

# ══════════════════════════════════════════════════════════════
# vault_generate_index -- Generate _meta/index.md with all entries
# ══════════════════════════════════════════════════════════════

# Iterates each type subdirectory, creates a grouped index with
# [[wikilinks]] and entry metadata (status, confidence).
vault_generate_index() {
  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  cat > "$VAULT_DIR/_meta/index.md" << INDEX_HEADER
---
type: meta
generated: ${timestamp}
---

# Knowledge Vault Index

> Auto-generated on ${timestamp}. Do not edit manually.

INDEX_HEADER

  local type_dirs="patterns hypotheses decisions retrospectives experiments"

  for type_dir in $type_dirs; do
    local display_name
    display_name="$(echo "${type_dir:0:1}" | tr '[:lower:]' '[:upper:]')${type_dir:1}"

    echo "## ${display_name}" >> "$VAULT_DIR/_meta/index.md"
    echo "" >> "$VAULT_DIR/_meta/index.md"

    local has_entries=false

    if [ -d "$VAULT_DIR/$type_dir" ]; then
      while IFS= read -r entry; do
        [ -n "$entry" ] || continue
        has_entries=true
        local slug
        slug=$(basename "$entry" .md)
        local entry_status
        entry_status=$(vault_read_field "$entry" "status")
        local entry_confidence
        entry_confidence=$(vault_read_field "$entry" "confidence")
        echo "- [[${slug}]] (${entry_status}, ${entry_confidence})" >> "$VAULT_DIR/_meta/index.md"
      done < <(find "$VAULT_DIR/$type_dir" -maxdepth 1 -name '*.md' 2>/dev/null | sort)
    fi

    if [ "$has_entries" = "false" ]; then
      echo "*No entries yet.*" >> "$VAULT_DIR/_meta/index.md"
    fi

    echo "" >> "$VAULT_DIR/_meta/index.md"
  done

  gc_log INFO "vault" "Index regenerated"
}

# ══════════════════════════════════════════════════════════════
# vault_health_check -- Generate _meta/health.md with vault metrics
# ══════════════════════════════════════════════════════════════

# Counts entries by status, computes average references, finds
# stalest entry, and writes a health report with warnings and
# optimization suggestions.
vault_health_check() {
  local total=0 active=0 validated=0 flagged=0 archived=0 superseded=0
  local total_refs=0
  local stalest_date=""
  local stalest_entry=""

  while IFS= read -r file; do
    [ -n "$file" ] || continue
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

    local ref_count
    ref_count=$(vault_read_field "$file" "reference_count")
    ref_count="${ref_count:-0}"
    if [ "$ref_count" -ge 0 ] 2>/dev/null; then
      total_refs=$((total_refs + ref_count))
    fi

    local updated
    updated=$(vault_read_field "$file" "updated")
    if [ -n "$updated" ]; then
      if [ -z "$stalest_date" ]; then
        stalest_date="$updated"
        stalest_entry=$(basename "$file" .md)
      else
        # Compare dates using node
        local is_older
        is_older=$(node -e "console.log(new Date(process.argv[1]) < new Date(process.argv[2]) ? 'true' : 'false')" "$updated" "$stalest_date" 2>/dev/null) || is_older="false"
        if [ "$is_older" = "true" ]; then
          stalest_date="$updated"
          stalest_entry=$(basename "$file" .md)
        fi
      fi
    fi
  done < <(find "$VAULT_DIR" -name '*.md' -not -path '*/_meta/*' 2>/dev/null)

  # Compute average references
  local avg_refs="0"
  if [ "$total" -gt 0 ]; then
    avg_refs=$(node -e "console.log((${total_refs} / ${total}).toFixed(1))" 2>/dev/null) || avg_refs="0"
  fi

  # Build warnings
  local warnings=""
  if [ "$total" -gt 0 ]; then
    local flagged_pct
    flagged_pct=$(node -e "console.log(Math.round((${flagged} / ${total}) * 100))" 2>/dev/null) || flagged_pct="0"
    if [ "$flagged_pct" -gt 25 ] 2>/dev/null; then
      warnings="${warnings}- **High flagged ratio:** ${flagged_pct}% of entries are flagged (threshold: 25%)\n"
    fi
  fi

  if [ -n "$stalest_date" ]; then
    if vault_is_stale "$stalest_date" 60; then
      warnings="${warnings}- **Stalest entry exceeds 60 days:** ${stalest_entry} (last updated: ${stalest_date})\n"
    fi
  fi

  # Build optimization suggestions
  local suggestions=""
  if [ "$total" -eq 0 ]; then
    suggestions="${suggestions}- Vault is empty. Create entries using \`vault_create_entry\`.\n"
  fi
  if [ "$flagged" -gt 0 ]; then
    suggestions="${suggestions}- ${flagged} flagged entries need review. Archive or update them.\n"
  fi

  # Write health report
  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  cat > "$VAULT_DIR/_meta/health.md" << HEALTH_HEADER
---
type: meta
generated: ${timestamp}
---

# Vault Health Report

> Generated on ${timestamp}

## Metrics

| Metric | Value |
|--------|-------|
| Total Entries | ${total} |
| Active | ${active} |
| Validated | ${validated} |
| Flagged | ${flagged} |
| Archived | ${archived} |
| Superseded | ${superseded} |
| Average References | ${avg_refs} |
| Stalest Entry | ${stalest_entry:-none} |

HEALTH_HEADER

  echo "## Warnings" >> "$VAULT_DIR/_meta/health.md"
  echo "" >> "$VAULT_DIR/_meta/health.md"
  if [ -n "$warnings" ]; then
    echo -e "$warnings" >> "$VAULT_DIR/_meta/health.md"
  else
    echo "No warnings." >> "$VAULT_DIR/_meta/health.md"
  fi
  echo "" >> "$VAULT_DIR/_meta/health.md"

  echo "## Optimization Suggestions" >> "$VAULT_DIR/_meta/health.md"
  echo "" >> "$VAULT_DIR/_meta/health.md"
  if [ -n "$suggestions" ]; then
    echo -e "$suggestions" >> "$VAULT_DIR/_meta/health.md"
  else
    echo "No suggestions. Vault is healthy." >> "$VAULT_DIR/_meta/health.md"
  fi
  echo "" >> "$VAULT_DIR/_meta/health.md"

  gc_log INFO "vault" "Health check complete: total=$total active=$active flagged=$flagged"
}

# ══════════════════════════════════════════════════════════════
# vault_check_evolution -- Detect structural evolution opportunities
# ══════════════════════════════════════════════════════════════

# Counts tag frequency across all vault entries. When a tag appears
# VAULT_RESTRUCTURE_THRESHOLD or more times, creates a GitHub Issue
# suggesting a subdirectory restructure.
vault_check_evolution() {
  local tmp_tags
  tmp_tags=$(mktemp)

  # Collect all tags from all entries
  while IFS= read -r file; do
    [ -n "$file" ] || continue
    vault_read_tags "$file" 2>/dev/null >> "$tmp_tags" || true
  done < <(find "$VAULT_DIR" -name '*.md' -not -path '*/_meta/*' 2>/dev/null)

  # Count and sort tag frequency
  local tmp_counts
  tmp_counts=$(mktemp)
  sort "$tmp_tags" | uniq -c | sort -rn > "$tmp_counts"

  # Check for tags above threshold
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    local count tag
    count=$(echo "$line" | awk '{print $1}')
    tag=$(echo "$line" | awk '{$1=""; print}' | sed 's/^[[:space:]]*//')

    if [ "$count" -ge "$VAULT_RESTRUCTURE_THRESHOLD" ] 2>/dev/null; then
      gc_log INFO "vault" "Evolution trigger: tag '$tag' has $count entries (threshold: $VAULT_RESTRUCTURE_THRESHOLD)"

      if command -v gh >/dev/null 2>&1; then
        gh issue create \
          --title "[Vault] Structural evolution: create ${tag}/ subdirectory" \
          --body "## Structural Evolution Suggestion

The tag **${tag}** appears in **${count}** vault entries, exceeding the restructure threshold of **${VAULT_RESTRUCTURE_THRESHOLD}**.

### Recommendation
Create a dedicated \`${tag}/\` subdirectory under \`.knowledge/\` to group related entries.

### Affected Entries
Run \`grep -rl '${tag}' .knowledge/\` to find all entries with this tag.

*Auto-generated by vault_check_evolution*" \
          --label "component:vault,severity:P3" 2>/dev/null || {
          gc_log WARN "vault" "Failed to create GitHub Issue for tag '$tag' (gh CLI error)"
        }
      else
        gc_log WARN "vault" "gh CLI not available -- skipping Issue creation for tag '$tag'"
      fi
    fi
  done < "$tmp_counts"

  # Cleanup
  rm -f "$tmp_tags" "$tmp_counts"
}
