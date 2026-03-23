---
name: gc-triage
description: Triage open GitHub Issues -- classify severity, apply labels, post acknowledgment
user-invocable: true
disable-model-invocation: true
---

# /gc:triage

Read open GitHub Issues that have not yet been triaged (no severity label), classify them by severity and component, apply structured labels, and post an acknowledgment comment.

## Steps

1. **List untriaged issues:**
   ```bash
   gh issue list --state open --json number,title,body,labels --jq '[.[] | select(.labels | map(.name) | all(startswith("severity:") | not))]'
   ```

   If no untriaged issues are found, report "No untriaged issues found." and stop.

2. **For each untriaged issue:**

   a. Read the issue title and body.

   b. **Classify severity** based on the content:
      - **P0** -- Crash, data loss, security vulnerability, or complete feature failure
      - **P1** -- Blocks a feature or workflow, significant degradation
      - **P2** -- Non-blocking bug, workaround available
      - **P3** -- Minor issue, cosmetic, or style improvement

   c. **Identify component** from file paths or keywords mentioned in the issue body (e.g., `supervisor`, `sync`, `human-detect`, `team-lead`, `vault`, `feedback`, `cli`).

   d. **Detect platform** from the issue body or existing labels (e.g., mentions of "Windows", "macOS", OS-specific paths).

   e. **Apply labels:**
      ```bash
      gh issue edit {number} --add-label "severity:{P0-P3}" --add-label "component:{name}" --add-label "platform:{platform}"
      ```

   f. **Post acknowledgment comment:**
      ```bash
      gh issue comment {number} --body "Triaged: severity {level}, component {name}. This issue has been classified and will be addressed based on priority."
      ```

3. **Summary:**
   Report: "Triaged {N} issues: {breakdown by severity}"

## Implementation

This skill's logic is backed by `.ground-control/scripts/triage.sh`. The module provides:
- `gc_list_untriaged` -- list issues without severity labels
- `gc_classify_issue` -- use Claude to classify severity/component/platform
- `gc_triage_issue` -- apply labels and post acknowledgment comment
- `gc_run_triage` -- orchestrate full triage pass
- `gc_get_priority_issues` -- query issues by severity for priority routing

To use from bash:
```bash
source .ground-control/scripts/triage.sh
gc_run_triage
```
