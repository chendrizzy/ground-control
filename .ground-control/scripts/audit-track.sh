#!/usr/bin/env bash
# audit-track.sh -- Audit marker tracking for Ground Control
#
# Functions:
#   get_last_audit_marker TARGET_PLATFORM  -- Read last audited commit hash
#   write_audit_marker TARGET_PLATFORM COMMIT_HASH  -- Write audit marker after review
#   get_audit_diff_range TARGET_PLATFORM   -- Get git log range for next audit
#
# Audit markers stored in .ground-control/last-audit-{platform}.json
# Per D-14: tracks what has been reviewed to avoid redundant audits
#
# This script has no entry-point side effects (functions only).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -n "${GC_DIR:-}" ] || source "$SCRIPT_DIR/config.sh"

AUDIT_MARKER_PREFIX="$GC_DIR/last-audit"

# ── Audit marker I/O ──

# Reads the last audited commit hash for a target platform.
# Args: TARGET_PLATFORM (e.g., "macos", "windows")
# Output (stdout): commit hash string, or empty string if no marker exists
get_last_audit_marker() {
  local target_platform="$1"
  local marker_file="${AUDIT_MARKER_PREFIX}-${target_platform}.json"

  if [ ! -f "$marker_file" ]; then
    echo ""
    return 0
  fi

  node -e "
    const fs = require('fs');
    try {
      const m = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
      console.log(m.last_commit || '');
    } catch(e) {
      console.log('');
    }
  " "$marker_file" 2>/dev/null
}

# Writes an audit marker after a successful review.
# Args: TARGET_PLATFORM COMMIT_HASH
# Output: writes .ground-control/last-audit-{platform}.json
write_audit_marker() {
  local target_platform="$1"
  local commit_hash="$2"
  local marker_file="${AUDIT_MARKER_PREFIX}-${target_platform}.json"

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  printf '{"target_platform":"%s","last_commit":"%s","audited_at":"%s","auditor_platform":"%s"}\n' \
    "$target_platform" "$commit_hash" "$timestamp" "$PLATFORM" \
    > "$marker_file"

  gc_log INFO "audit-track" "Wrote audit marker for $target_platform: $commit_hash"
}

# Gets the git log range argument for the next audit.
# Args: TARGET_PLATFORM
# Output (stdout): "{hash}..HEAD" if marker exists, "--since=48 hours ago" if no marker
get_audit_diff_range() {
  local target_platform="$1"

  local last_commit
  last_commit=$(get_last_audit_marker "$target_platform")

  if [ -n "$last_commit" ] && git rev-parse --verify "$last_commit" &>/dev/null; then
    echo "${last_commit}..HEAD"
  else
    echo "--since=48 hours ago"
  fi
}
