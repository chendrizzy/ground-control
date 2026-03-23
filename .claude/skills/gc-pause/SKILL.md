---
name: gc-pause
description: Pause Ground Control autonomous development by creating the human-active lock file
user-invocable: true
disable-model-invocation: true
---

# /gc:pause

Pause Ground Control autonomous development. Creates the `.human-active` lock file and updates the human detection state machine to `HUMAN_ACTIVE`.

## Steps

1. **Create the lock file:**
   ```bash
   touch .human-active
   ```

2. **Update human state:**
   Write the following JSON to `.ground-control/human-state.json`:
   ```json
   {
     "state": "HUMAN_ACTIVE",
     "entered_at": "<current ISO timestamp>",
     "cooldown_start": null,
     "last_signal": "manual_pause"
   }
   ```

   Use this command:
   ```bash
   printf '{"state":"HUMAN_ACTIVE","entered_at":"%s","cooldown_start":null,"last_signal":"manual_pause"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > .ground-control/human-state.json
   ```

3. **Confirm to user:**

   > Ground Control paused. Autonomous development will not run while `.human-active` exists.
   > Use `/gc:resume` to resume, or the lock will auto-expire after 4 hours.
