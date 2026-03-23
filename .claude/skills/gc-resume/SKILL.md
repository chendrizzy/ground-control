---
name: gc-resume
description: Resume Ground Control autonomous development by removing the human-active lock file
user-invocable: true
disable-model-invocation: true
---

# /gc:resume

Resume Ground Control autonomous development. Removes the `.human-active` lock file and resets the human detection state machine to `AUTONOMOUS`.

## Steps

1. **Remove the lock file:**
   ```bash
   rm -f .human-active
   ```

2. **Reset human state to AUTONOMOUS:**
   Write the following JSON to `.ground-control/human-state.json`:
   ```json
   {
     "state": "AUTONOMOUS",
     "entered_at": "<current ISO timestamp>",
     "cooldown_start": null,
     "last_signal": "manual_resume"
   }
   ```

   Use this command:
   ```bash
   printf '{"state":"AUTONOMOUS","entered_at":"%s","cooldown_start":null,"last_signal":"manual_resume"}\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > .ground-control/human-state.json
   ```

3. **Confirm to user:**

   > Ground Control resumed. Autonomous development will continue on next supervisor cycle.
