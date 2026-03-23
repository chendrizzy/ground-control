---
name: gc-status
description: Show Ground Control status including platform, mode, cycle count, pending issues, and vault health
user-invocable: true
disable-model-invocation: true
---

# /gc:status

Show the current Ground Control operational status.

## Steps

1. **Detect platform:**
   ```bash
   bash -c 'source .ground-control/scripts/config.sh && echo $PLATFORM'
   ```

2. **Detect operational mode:**
   ```bash
   bash -c 'source .ground-control/scripts/config.sh && source .ground-control/scripts/mode-detect.sh && detect_mode'
   ```

3. **Read human state:**
   Read `.ground-control/human-state.json` and extract the `state` field. If the file does not exist, report "AUTONOMOUS (no state file)".

4. **Count pending issues for this platform:**
   ```bash
   gh issue list --label "platform:$(bash -c 'source .ground-control/scripts/config.sh && echo $PLATFORM')" --state open --json number --jq 'length' 2>/dev/null || echo "0"
   ```

5. **Count P0 (critical) issues:**
   ```bash
   gh issue list --label "severity:P0" --state open --json number --jq 'length' 2>/dev/null || echo "0"
   ```

6. **Read vault health:**
   Read `.knowledge/_meta/health.md` if it exists. If the file does not exist, report "Not initialized".

7. **Find most recent cycle summary:**
   ```bash
   ls -t .ground-control/logs/cycle-*.json 2>/dev/null | head -1
   ```
   If a cycle log is found, extract the cycle number from it. If no cycle logs exist, report "0".

8. **Display formatted status panel:**

   ```
   ============================================
    Ground Control Status
   ============================================
    Platform:        {platform}
    Mode:            {Solo|Pending|Collaborative}
    Human State:     {AUTONOMOUS|HUMAN_ACTIVE|COOLDOWN}
    Cycle Count:     {N}
    Pending Issues:  {N} ({P0_count} critical)
    Vault Health:    {summary or "Not initialized"}
   ============================================
   ```
