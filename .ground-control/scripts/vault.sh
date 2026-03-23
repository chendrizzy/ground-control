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
