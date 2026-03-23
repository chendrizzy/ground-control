#!/usr/bin/env bash
# triage.sh -- Autonomous issue triage module for Ground Control
#
# Functions:
#   gc_list_untriaged         -- List open issues without severity labels
#   gc_classify_issue         -- Classify issue via Claude AI
#   gc_triage_issue           -- Apply labels and post acknowledgment comment
#   gc_run_triage             -- Orchestrate full triage cycle
#   gc_get_priority_issues    -- Query issues by severity level
#
# This script has no entry-point side effects (functions only).
# Designed to be sourced by supervisor or team-lead scripts.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
[ -n "${GC_DIR:-}" ] || source "$SCRIPT_DIR/config.sh"

# ── List untriaged issues ──

# Returns JSON array of open issues that have no severity: label.
# Falls back to empty array if gh CLI is not available.
gc_list_untriaged() {
  if ! command -v gh &>/dev/null; then
    gc_log WARN "triage" "gh CLI not available, skipping untriaged issue lookup"
    echo "[]"
    return 0
  fi

  local result
  result=$(gh issue list --state open --json number,title,body,labels \
    --jq '[.[] | select(.labels | map(.name) | all(startswith("severity:") | not))]' 2>/dev/null) || {
    gc_log WARN "triage" "Failed to list untriaged issues"
    echo "[]"
    return 0
  }

  echo "$result"
}

# ── Classify issue via Claude ──

# Uses claude -p to classify an issue by severity, component, and platform.
# Args: ISSUE_NUMBER TITLE BODY
# Output: Sets CLASSIFY_SEVERITY, CLASSIFY_COMPONENT, CLASSIFY_PLATFORM variables
gc_classify_issue() {
  local issue_number="$1"
  local title="$2"
  local body="$3"

  # Default classifications if AI is unavailable
  CLASSIFY_SEVERITY="P2"
  CLASSIFY_COMPONENT="unknown"
  CLASSIFY_PLATFORM="unknown"

  if ! command -v claude &>/dev/null; then
    gc_log WARN "triage" "claude CLI not available, using default classification for #$issue_number"
    return 0
  fi

  local prompt="Classify this GitHub issue. Return ONLY valid JSON with these fields:
- severity: P0 (system down), P1 (major feature broken), P2 (minor bug), or P3 (cosmetic/enhancement)
- component: the affected component (e.g., supervisor, sync, vault, feedback, audit, config, bootstrap, cli)
- platform: windows, macos, linux, or unknown

Issue #${issue_number}
Title: ${title}
Body: ${body}"

  local ai_output
  ai_output=$(timeout 60 claude -p --output-format json "$prompt" 2>/dev/null) || {
    gc_log WARN "triage" "Claude classification timed out or failed for #$issue_number, using defaults"
    return 0
  }

  # Parse JSON output -- extract fields
  local severity component platform_label
  severity=$(echo "$ai_output" | node -e "
    const chunks = [];
    process.stdin.on('data', c => chunks.push(c));
    process.stdin.on('end', () => {
      try {
        const d = JSON.parse(chunks.join(''));
        const r = typeof d.result === 'string' ? JSON.parse(d.result) : d;
        console.log(r.severity || 'P2');
      } catch { console.log('P2'); }
    });
  " 2>/dev/null) || severity="P2"

  component=$(echo "$ai_output" | node -e "
    const chunks = [];
    process.stdin.on('data', c => chunks.push(c));
    process.stdin.on('end', () => {
      try {
        const d = JSON.parse(chunks.join(''));
        const r = typeof d.result === 'string' ? JSON.parse(d.result) : d;
        console.log(r.component || 'unknown');
      } catch { console.log('unknown'); }
    });
  " 2>/dev/null) || component="unknown"

  platform_label=$(echo "$ai_output" | node -e "
    const chunks = [];
    process.stdin.on('data', c => chunks.push(c));
    process.stdin.on('end', () => {
      try {
        const d = JSON.parse(chunks.join(''));
        const r = typeof d.result === 'string' ? JSON.parse(d.result) : d;
        console.log(r.platform || 'unknown');
      } catch { console.log('unknown'); }
    });
  " 2>/dev/null) || platform_label="unknown"

  CLASSIFY_SEVERITY="$severity"
  CLASSIFY_COMPONENT="$component"
  CLASSIFY_PLATFORM="$platform_label"

  gc_log DEBUG "triage" "Classified #$issue_number: $CLASSIFY_SEVERITY, $CLASSIFY_COMPONENT, $CLASSIFY_PLATFORM"
}

# ── Triage a single issue ──

# Applies severity, component, and platform labels, then posts acknowledgment.
# Args: ISSUE_NUMBER SEVERITY COMPONENT PLATFORM_LABEL
gc_triage_issue() {
  local issue_number="$1"
  local severity="$2"
  local component="$3"
  local platform_label="$4"

  if ! command -v gh &>/dev/null; then
    gc_log WARN "triage" "gh CLI not available, cannot triage issue #$issue_number"
    return 1
  fi

  # Apply labels
  gh issue edit "$issue_number" \
    --add-label "severity:$severity" \
    --add-label "component:$component" \
    --add-label "platform:$platform_label" 2>/dev/null || {
    gc_log WARN "triage" "Failed to apply labels to issue #$issue_number"
    return 1
  }

  # Post acknowledgment comment
  gh issue comment "$issue_number" --body \
    "Triaged: severity **${severity}**, component **${component}**, platform **${platform_label}**. This issue has been classified and will be addressed based on priority." \
    2>/dev/null || {
    gc_log WARN "triage" "Failed to post acknowledgment on issue #$issue_number"
    return 1
  }

  gc_log INFO "triage" "Issue #$issue_number triaged: $severity, $component, $platform_label"
}

# ── Run full triage cycle ──

# Orchestrates: list untriaged -> classify each -> triage each.
# Returns: count of triaged issues (on stdout)
gc_run_triage() {
  if ! command -v gh &>/dev/null; then
    gc_log WARN "triage" "gh CLI not available, skipping triage run"
    echo "0"
    return 0
  fi

  local issues
  issues=$(gc_list_untriaged)

  local count
  count=$(echo "$issues" | node -e "
    const chunks = [];
    process.stdin.on('data', c => chunks.push(c));
    process.stdin.on('end', () => {
      try { console.log(JSON.parse(chunks.join('')).length); }
      catch { console.log(0); }
    });
  " 2>/dev/null) || count=0

  if [ "$count" -eq 0 ] 2>/dev/null; then
    gc_log INFO "triage" "No untriaged issues found"
    echo "0"
    return 0
  fi

  gc_log INFO "triage" "Found $count untriaged issue(s), starting classification"

  local triaged=0

  # Iterate over each issue
  while IFS= read -r issue_json; do
    local number title body
    number=$(echo "$issue_json" | node -e "
      const chunks = [];
      process.stdin.on('data', c => chunks.push(c));
      process.stdin.on('end', () => {
        try { console.log(JSON.parse(chunks.join('')).number); }
        catch { console.log(''); }
      });
    " 2>/dev/null) || continue

    title=$(echo "$issue_json" | node -e "
      const chunks = [];
      process.stdin.on('data', c => chunks.push(c));
      process.stdin.on('end', () => {
        try { console.log(JSON.parse(chunks.join('')).title); }
        catch { console.log(''); }
      });
    " 2>/dev/null) || title=""

    body=$(echo "$issue_json" | node -e "
      const chunks = [];
      process.stdin.on('data', c => chunks.push(c));
      process.stdin.on('end', () => {
        try { console.log(JSON.parse(chunks.join('')).body || ''); }
        catch { console.log(''); }
      });
    " 2>/dev/null) || body=""

    if [ -z "$number" ]; then
      continue
    fi

    gc_classify_issue "$number" "$title" "$body"
    if gc_triage_issue "$number" "$CLASSIFY_SEVERITY" "$CLASSIFY_COMPONENT" "$CLASSIFY_PLATFORM"; then
      triaged=$((triaged + 1))
    fi
  done < <(echo "$issues" | node -e "
    const chunks = [];
    process.stdin.on('data', c => chunks.push(c));
    process.stdin.on('end', () => {
      try {
        const arr = JSON.parse(chunks.join(''));
        arr.forEach(item => console.log(JSON.stringify(item)));
      } catch {}
    });
  " 2>/dev/null)

  gc_log INFO "triage" "Triage complete: $triaged issue(s) triaged"
  echo "$triaged"
}

# ── Query priority issues ──

# Returns JSON array of open issues with a given severity label.
# Args: SEVERITY (e.g., "P0", "P1")
# Used by team-lead for priority routing (FEED-04, FEED-05).
gc_get_priority_issues() {
  local severity="$1"

  if ! command -v gh &>/dev/null; then
    gc_log WARN "triage" "gh CLI not available, cannot query priority issues"
    echo "[]"
    return 0
  fi

  local result
  result=$(gh issue list --state open --label "severity:$severity" \
    --json number,title,body 2>/dev/null) || {
    gc_log WARN "triage" "Failed to query priority issues for severity:$severity"
    echo "[]"
    return 0
  }

  echo "$result"
}
