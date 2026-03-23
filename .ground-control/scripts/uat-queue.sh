#!/usr/bin/env bash
# uat-queue.sh -- T4 UAT queue management
# Collects human-verification items asynchronously (D-19: never blocks development)
# Sources config.sh for gc_log, gc_load_config, and notify.sh for gc_notify
#
# Functions:
#   gc_uat_init                                    -- Create/validate uat-queue.json
#   gc_uat_add DESC SOURCE PLATFORM [TYPE]         -- Add item to queue
#   gc_uat_list [STATUS]                           -- List items (optionally filtered)
#   gc_uat_count [STATUS]                          -- Count items (optionally filtered)
#   gc_uat_update ID STATUS [FAILURE_REASON]       -- Update item status
#   gc_uat_check_threshold                         -- Notify if pending >= threshold
#   gc_uat_create_issues                           -- Create GitHub Issues for failed items
#   gc_uat_clear_completed                         -- Remove passed items from queue
#
# This script has no entry-point side effects (functions only).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source dependencies if not already loaded
[ -n "${GC_DIR:-}" ] || source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/notify.sh"

UAT_QUEUE_FILE="$GC_DIR/uat-queue.json"

# ══════════════════════════════════════════════════════════════
# gc_uat_init -- Create empty queue if file doesn't exist
# If file exists, validate it's valid JSON array.
# If corrupted, back up to .bak and reinitialize.
# ══════════════════════════════════════════════════════════════
gc_uat_init() {
  if [ ! -f "$UAT_QUEUE_FILE" ]; then
    echo '[]' > "$UAT_QUEUE_FILE"
    gc_log INFO "uat-queue" "Initialized empty UAT queue"
    return 0
  fi

  # Validate existing file is a valid JSON array
  if ! node -e "const d=JSON.parse(require('fs').readFileSync(process.argv[1],'utf-8')); if(!Array.isArray(d)) throw new Error('not array');" "$UAT_QUEUE_FILE" 2>/dev/null; then
    gc_log WARN "uat-queue" "Corrupted UAT queue detected, backing up and reinitializing"
    cp "$UAT_QUEUE_FILE" "${UAT_QUEUE_FILE}.bak"
    echo '[]' > "$UAT_QUEUE_FILE"
  fi

  return 0
}

# ══════════════════════════════════════════════════════════════
# gc_uat_add -- Add a new item to the UAT queue
# Args: DESCRIPTION SOURCE PLATFORM [TYPE]
# TYPE defaults to "functional" if not provided
# ══════════════════════════════════════════════════════════════
gc_uat_add() {
  local description="$1"
  local source="$2"
  local platform="$3"
  local type="${4:-functional}"

  # Ensure queue file exists
  gc_uat_init

  # Generate unique id
  local id="uat-$(date +%s)-$RANDOM"

  # Get ISO timestamp
  local created
  created=$(node -e "console.log(new Date().toISOString())")

  # Build JSON item
  local item_json
  item_json=$(node -e "console.log(JSON.stringify({
    id: process.argv[1],
    description: process.argv[2],
    type: process.argv[3],
    source: process.argv[4],
    platform: process.argv[5],
    created: process.argv[6],
    status: 'pending'
  }))" "$id" "$description" "$type" "$source" "$platform" "$created")

  # Atomic write: read existing, append, write to tmp, mv
  node -e "
    const fs = require('fs');
    const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
    q.push(JSON.parse(process.argv[2]));
    fs.writeFileSync(process.argv[3], JSON.stringify(q, null, 2));
  " "$UAT_QUEUE_FILE" "$item_json" "${UAT_QUEUE_FILE}.tmp"
  mv "${UAT_QUEUE_FILE}.tmp" "$UAT_QUEUE_FILE"

  gc_log INFO "uat-queue" "Added UAT item: $description"

  # Check threshold after adding
  gc_uat_check_threshold

  echo "$id"
}

# ══════════════════════════════════════════════════════════════
# gc_uat_list -- List items from the UAT queue
# Args: [STATUS_FILTER] -- optional status to filter by
# Output: JSON array to stdout
# ══════════════════════════════════════════════════════════════
gc_uat_list() {
  local status_filter="${1:-}"

  gc_uat_init

  if [ -z "$status_filter" ]; then
    cat "$UAT_QUEUE_FILE"
  else
    node -e "
      const fs = require('fs');
      const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
      const filtered = q.filter(item => item.status === process.argv[2]);
      console.log(JSON.stringify(filtered, null, 2));
    " "$UAT_QUEUE_FILE" "$status_filter"
  fi
}

# ══════════════════════════════════════════════════════════════
# gc_uat_count -- Count items in the UAT queue
# Args: [STATUS_FILTER] -- optional status to filter by
# Output: number to stdout
# ══════════════════════════════════════════════════════════════
gc_uat_count() {
  local status_filter="${1:-}"

  gc_uat_init

  if [ -z "$status_filter" ]; then
    node -e "
      const fs = require('fs');
      const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
      console.log(q.length);
    " "$UAT_QUEUE_FILE"
  else
    node -e "
      const fs = require('fs');
      const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
      console.log(q.filter(item => item.status === process.argv[2]).length);
    " "$UAT_QUEUE_FILE" "$status_filter"
  fi
}

# ══════════════════════════════════════════════════════════════
# gc_uat_update -- Update an item's status
# Args: ID STATUS [FAILURE_REASON]
# ══════════════════════════════════════════════════════════════
gc_uat_update() {
  local id="$1"
  local status="$2"
  local failure_reason="${3:-}"

  gc_uat_init

  node -e "
    const fs = require('fs');
    const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
    const idx = q.findIndex(item => item.id === process.argv[2]);
    if (idx === -1) { console.error('Item not found: ' + process.argv[2]); process.exit(1); }
    q[idx].status = process.argv[3];
    if (process.argv[4]) { q[idx].failureReason = process.argv[4]; }
    fs.writeFileSync(process.argv[5], JSON.stringify(q, null, 2));
  " "$UAT_QUEUE_FILE" "$id" "$status" "$failure_reason" "${UAT_QUEUE_FILE}.tmp"
  mv "${UAT_QUEUE_FILE}.tmp" "$UAT_QUEUE_FILE"

  gc_log INFO "uat-queue" "Updated UAT item $id: $status"
}

# ══════════════════════════════════════════════════════════════
# gc_uat_check_threshold -- Notify if pending items >= threshold
# Per D-20, VALI-06: configurable threshold, default 5
# ══════════════════════════════════════════════════════════════
gc_uat_check_threshold() {
  # Load validation config for threshold (default 5)
  local threshold=5
  if eval "$(gc_load_config validation 2>/dev/null)"; then
    threshold="${UAT_QUEUE_THRESHOLD:-5}"
  fi

  gc_uat_init

  local pending_count
  pending_count=$(node -e "
    const fs = require('fs');
    const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
    console.log(q.filter(item => item.status === 'pending').length);
  " "$UAT_QUEUE_FILE")

  if [ "$pending_count" -ge "$threshold" ]; then
    gc_notify WARN "UAT Review Needed" "$pending_count items awaiting human verification. Run /gc:verify to review."
    gc_log INFO "uat-queue" "Threshold reached: $pending_count pending items (threshold: $threshold)"
  fi
}

# ══════════════════════════════════════════════════════════════
# gc_uat_create_issues -- Create GitHub Issues for failed items
# Per D-22, VALI-07: auto-create issues with structured labels
# Returns count of issues created
# ══════════════════════════════════════════════════════════════
gc_uat_create_issues() {
  # Check if gh is available
  if ! command -v gh &>/dev/null; then
    gc_log WARN "uat-queue" "gh CLI not available, skipping issue creation"
    echo "0"
    return 0
  fi

  gc_uat_init

  # Get failed items without issueNumber
  local failed_items
  failed_items=$(node -e "
    const fs = require('fs');
    const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
    const failed = q.filter(item => item.status === 'failed' && !item.issueNumber);
    console.log(JSON.stringify(failed));
  " "$UAT_QUEUE_FILE")

  local count=0
  local item_count
  item_count=$(node -e "console.log(JSON.parse(process.argv[1]).length)" "$failed_items")

  if [ "$item_count" -eq 0 ]; then
    echo "0"
    return 0
  fi

  # Process each failed item
  local i=0
  while [ "$i" -lt "$item_count" ]; do
    local item_id item_desc item_platform item_type item_reason item_source
    item_id=$(node -e "console.log(JSON.parse(process.argv[1])[$i].id)" "$failed_items")
    item_desc=$(node -e "console.log(JSON.parse(process.argv[1])[$i].description)" "$failed_items")
    item_platform=$(node -e "console.log(JSON.parse(process.argv[1])[$i].platform)" "$failed_items")
    item_type=$(node -e "console.log(JSON.parse(process.argv[1])[$i].type)" "$failed_items")
    item_reason=$(node -e "console.log(JSON.parse(process.argv[1])[$i].failureReason || 'No reason provided')" "$failed_items")
    item_source=$(node -e "console.log(JSON.parse(process.argv[1])[$i].source)" "$failed_items")

    local body="## UAT Failure Report

**ID:** $item_id
**Type:** $item_type
**Platform:** $item_platform
**Source:** $item_source

## Description
$item_desc

## Failure Reason
$item_reason
"

    local issue_url
    issue_url=$(gh issue create \
      --title "[UAT Failed]: $item_desc" \
      --body "$body" \
      --label "severity:P2" \
      --label "component:uat" \
      --label "platform:$item_platform" 2>/dev/null) || {
      gc_log WARN "uat-queue" "Failed to create issue for $item_id"
      i=$((i + 1))
      continue
    }

    # Extract issue number from URL
    local issue_number
    issue_number=$(echo "$issue_url" | grep -oE '[0-9]+$')

    if [ -n "$issue_number" ]; then
      # Update the item with the issue number
      node -e "
        const fs = require('fs');
        const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
        const idx = q.findIndex(item => item.id === process.argv[2]);
        if (idx !== -1) { q[idx].issueNumber = parseInt(process.argv[3]); }
        fs.writeFileSync(process.argv[4], JSON.stringify(q, null, 2));
      " "$UAT_QUEUE_FILE" "$item_id" "$issue_number" "${UAT_QUEUE_FILE}.tmp"
      mv "${UAT_QUEUE_FILE}.tmp" "$UAT_QUEUE_FILE"
      gc_log INFO "uat-queue" "Created issue #$issue_number for $item_id"
      count=$((count + 1))
    fi

    i=$((i + 1))
  done

  echo "$count"
}

# ══════════════════════════════════════════════════════════════
# gc_uat_clear_completed -- Remove items with status "passed"
# Uses atomic write pattern
# ══════════════════════════════════════════════════════════════
gc_uat_clear_completed() {
  gc_uat_init

  node -e "
    const fs = require('fs');
    const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
    const remaining = q.filter(item => item.status !== 'passed');
    fs.writeFileSync(process.argv[2], JSON.stringify(remaining, null, 2));
  " "$UAT_QUEUE_FILE" "${UAT_QUEUE_FILE}.tmp"
  mv "${UAT_QUEUE_FILE}.tmp" "$UAT_QUEUE_FILE"

  gc_log INFO "uat-queue" "Cleared completed (passed) items from queue"
}
