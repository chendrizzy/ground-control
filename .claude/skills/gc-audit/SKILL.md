---
name: gc-audit
description: Manually trigger a cross-platform audit outside the normal cycle
user-invocable: true
disable-model-invocation: true
---

# /gc:audit

Manually trigger a cross-platform audit. This spawns the Auditor teammate to review recent changes from the other platform, outside of the normal supervisor cycle.

## Steps

1. **Determine the other platform:**
   ```bash
   bash -c 'source .ground-control/scripts/config.sh && echo $PLATFORM'
   ```
   If this platform is "windows", the audit target is "macos" (and vice versa).

2. **Check if the other platform has recent changes:**
   ```bash
   git log --since="24 hours ago" --oneline -- "platform/{other_platform}/" 2>/dev/null
   ```
   If no recent changes are found, report:
   > No recent changes from {other_platform} to audit.

   And stop.

3. **If changes exist, spawn the auditor:**
   ```bash
   timeout 300 claude -p "$(cat .ground-control/prompts/auditor.md)" \
     --dangerously-skip-permissions \
     --output-format json \
     --disallowedTools "Write,Edit" \
     > /tmp/gc-manual-audit-result.json 2>&1
   ```

4. **Read the result file** (`/tmp/gc-manual-audit-result.json`) and display a summary of audit findings.

5. **Note:** This runs the Auditor teammate prompt directly -- the same behavior the team lead would dispatch during a normal cycle, but triggered manually by the user.
