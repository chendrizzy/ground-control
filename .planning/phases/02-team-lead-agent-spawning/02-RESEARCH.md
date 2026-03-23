# Phase 2: Team Lead & Agent Spawning - Research

**Researched:** 2026-03-22
**Domain:** Claude Code session orchestration, agent spawning, device bootstrap, skill authoring
**Confidence:** HIGH

## Summary

Phase 2 builds the intelligence layer on top of the Phase 1 supervisor infrastructure. The core technical challenge is orchestrating Claude Code sessions -- a team lead session reads project state, then spawns separate `claude -p` processes for each teammate role (Developer, Auditor, Researcher). This is NOT an Agent Teams implementation; the CONTEXT.md locks the architecture as separate `claude -p` invocations per teammate (D-08), with sequential execution (D-12) and file-based communication (D-04, D-14).

The secondary domains are device bootstrap (manifest-based mode detection for Solo/Pending/Collaborative operation) and GC skills (Claude Code skill `.md` files providing `/gc:*` commands). Both are well-specified in the CONTEXT.md decisions and design spec, with straightforward file-based implementations. The Zod schema system from Phase 1 extends cleanly to device manifest and team lead config validation.

The most critical research finding is that spawning `claude -p` from within a running Claude Code session's Bash tool causes stdout/stderr suppression (documented bug). The team lead must capture teammate output via file redirection, not stdout parsing -- which aligns perfectly with the locked decision D-04 (communicate via files and exit codes, not stdout parsing).

**Primary recommendation:** Build the team lead as a protocol.md prompt file + bash launcher script that spawns teammates sequentially via `claude -p --dangerously-skip-permissions --output-format json`, captures results to files, and communicates back to the supervisor via exit codes and file mutations (HANDOFF.md, activity logs, STATE.md updates).

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **D-01:** Team lead launched via `claude -p` with a protocol prompt file at `.ground-control/protocol.md` -- this file defines the team lead's full behavior contract
- **D-02:** One phase per session -- team lead reads STATE.md to determine current phase, executes it, writes HANDOFF.md for the next session, then exits cleanly
- **D-03:** Team lead prompt includes context from: STATE.md, ROADMAP.md, CLAUDE.md, protocol.md, and vault health summary (if vault exists)
- **D-04:** Team lead communicates results via HANDOFF.md file and exit codes -- not stdout parsing (per Phase 1 pattern D-04)
- **D-05:** Work priority order: P0 issues (interrupt) > P1 issues (next cycle) > next incomplete roadmap phase > audit request > vault maintenance
- **D-06:** Team lead checks open GitHub Issues labeled `platform:{platform}` at session start via `gh issue list`
- **D-07:** If team lead encounters an unresolvable blocker, it writes to `.ground-control/BLOCKER.md` and exits with non-zero code -- supervisor reads this and notifies
- **D-08:** Each teammate is a separate `claude -p` invocation spawned by the team lead -- not a subagent within the same session (avoids context contamination between roles)
- **D-09:** Developer teammate runs with `--allowedTools` that permits file writes, git commits, and bash execution -- the most permissive role
- **D-10:** Auditor teammate is read-only by default -- can read files and run `gh issue create` but cannot modify project code (enforced via `--allowedTools` whitelist)
- **D-11:** Researcher teammate can read files and write only to `.knowledge/` directory (vault scope) -- no project code modifications
- **D-12:** Teammates run sequentially within a session: Developer > Auditor > Researcher -- avoids git contention and simplifies state management (per Phase 1 pattern of sequential module execution)
- **D-13:** If a teammate fails (non-zero exit), team lead logs the failure and continues with remaining teammates -- one failure doesn't halt the cycle
- **D-14:** Activity log written to `.ground-control/logs/session-{ISO-timestamp}.md` after all teammates complete -- human-readable summary of what each teammate accomplished
- **D-15:** `gc init` writes device manifest to `.ground-control/devices/{platform}.json` -- this file is git-tracked and synced to all devices
- **D-16:** Manifest schema: `{ platform, hostname, initialized (ISO timestamp), gc_version, dev_branch, status ("ready"|"offline") }`
- **D-17:** Supervisor reads all device manifests at cycle start to determine operational mode -- count of manifests with `status: "ready"` determines mode
- **D-18:** Solo mode (1 manifest): dev runs normally, audit skipped, lock protocol disabled, vault updates run
- **D-19:** Pending partner mode (1 ready + 1 non-ready): dev runs, sync watches for partner manifest updates
- **D-20:** Collaborative mode (2+ manifests with status: ready): full cycle -- dev + audit + sync + lock + vault
- **D-21:** Mode transitions are automatic -- detected at each cycle start via git-synced manifests. Desktop notification on transition
- **D-22:** Solo > Collaborative transition triggers on next sync when a new `status: ready` manifest appears
- **D-23:** Skills implemented as Claude Code skill `.md` files in `.ground-control/skills/` -- installed by `gc init`, invokable as `/gc:*`
- **D-24:** `/gc:status` shows: platform, current mode, cycle count, session state, pending issues count, vault health summary
- **D-25:** `/gc:pause` creates `.human-active` lock file and logs state transition; `/gc:resume` removes lock file, resets human-state.json to AUTONOMOUS
- **D-26:** `/gc:triage` reads open GitHub Issues without severity labels, uses Claude to classify severity (P0-P3) and component, applies labels and posts acknowledgment comment
- **D-27:** `/gc:audit` manually triggers cross-platform audit -- spawns Auditor teammate outside the normal cycle
- **D-28:** `/gc:vault-health` runs vault health check: counts stale entries, checks reference counts, reports metrics
- **D-29:** `/gc:verify` walks through `.ground-control/uat-queue.json` items interactively -- presents each item, records pass/fail, creates GitHub Issues for failures
- **D-30:** Skills are project-local (part of `.ground-control/` scaffolding), not globally installed -- each project gets its own skill set

### Claude's Discretion
- Exact `claude -p` flag combinations and timeout values for team lead and teammate sessions
- HANDOFF.md format and content structure
- Activity log format and level of detail
- Teammate prompt engineering (the exact prompts that define Developer/Auditor/Researcher behavior)
- Retry logic and backoff for teammate launch failures
- Session timeout handling (what happens if a teammate takes too long)

### Deferred Ideas (OUT OF SCOPE)
- Lock protocol for shared code -- Phase 3
- Cross-platform design cohesion auditing details -- Phase 3 (LEAD-13)
- Knowledge vault implementation -- Phase 4
- Feedback SDK and crash reporting -- Phase 5
- `gc init` scaffolding CLI -- Phase 6
- T2 autonomous validation framework -- Phase 5
- UAT queue system implementation -- Phase 5
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| LEAD-01 | Team lead prompt reads STATE.md, ROADMAP.md, CLAUDE.md, protocol.md, and vault health | Protocol.md prompt template pattern; file-read instruction in prompt injection |
| LEAD-02 | Team lead checks open GitHub Issues labeled platform:{platform} for P0/P1 priority work | `gh issue list --label --json` pattern from src/loop.sh prototype |
| LEAD-03 | Team lead executes exactly ONE phase per session then exits cleanly | One-phase-per-session pattern (Architecture Pattern 5); --max-turns as safety net |
| LEAD-04 | Team lead writes blocker to BLOCKER.md and exits if blocked | File-based state machine pattern from Phase 1; exit code contract |
| LEAD-05 | Developer teammate spawns with bypassPermissions and executes GSD phase or issue fix | `claude -p --dangerously-skip-permissions` flags; output capture via file redirect |
| LEAD-06 | Developer teammate scopes work to platform/{this_platform}/ freely, shared code only with lock | Prompt-based scoping (lock protocol in Phase 3 -- stub awareness only here) |
| LEAD-07 | Auditor teammate reviews other platform's recent changes (read-only) | `--disallowedTools "Write,Edit"` for read-only enforcement; diff extraction pattern |
| LEAD-08 | Auditor creates GitHub Issues via gh CLI with structured labels | `gh issue create --label` pattern from src/audit.sh prototype |
| LEAD-09 | Researcher teammate manages .knowledge/ vault | `--allowedTools` scoped to vault directory; stub implementation (vault details Phase 4) |
| LEAD-10 | Team lead updates STATE.md after all teammates complete | File mutation as output contract; team lead aggregates teammate results |
| LEAD-11 | Session generates human-readable activity log | Markdown log file at `.ground-control/logs/session-{timestamp}.md` |
| LEAD-12 | Phase handoff document (HANDOFF.md) provides context continuity between sessions | Structured markdown with phase results, next actions, blockers |
| BOOT-01 | `gc init` writes device manifest to `.ground-control/devices/{platform}.json` | Zod schema validation; JSON file write with platform detection |
| BOOT-02 | Device manifest includes platform, hostname, initialized timestamp, gc_version, dev_branch, status | Zod DeviceManifestSchema extending existing schema pattern |
| BOOT-03 | Supervisor reads device manifests at cycle start to determine operational mode | Glob `.ground-control/devices/*.json`, parse, count ready manifests |
| BOOT-04 | Solo mode -- only this device's manifest exists; audit skipped, lock disabled | Mode enum in config; supervisor cycle branching |
| BOOT-05 | Pending partner mode -- this device ready, partner not yet; dev runs, sync watches | Mode detection logic; log message pattern |
| BOOT-06 | Collaborative mode -- 2+ manifests with status:ready; full cycle | Mode detection triggers full teammate dispatch |
| BOOT-07 | Solo -> Collaborative transition automatic on next sync | Manifest re-read at cycle start; comparison with previous mode |
| BOOT-08 | Desktop notification on mode transitions | `gc_notify WARN` for mode change events |
| SKIL-01 | `/gc:status` shows current cycle state, pending issues, vault health | Skill .md file with shell context injection for runtime data |
| SKIL-02 | `/gc:pause` drops `.human-active` lock file | Skill .md with bash execution to create lock file |
| SKIL-03 | `/gc:resume` removes lock file, resumes autonomous development | Skill .md with bash execution to remove lock file and reset state |
| SKIL-04 | `/gc:triage` reads new GitHub Issues and applies structured labels | Skill .md with `gh` CLI commands and Claude classification |
| SKIL-05 | `/gc:audit` manually triggers cross-platform audit | Skill .md that spawns auditor teammate pattern |
| SKIL-06 | `/gc:vault-health` runs vault health check | Skill .md that reads `.knowledge/_meta/health.md` (stub until Phase 4) |
| SKIL-07 | `/gc:verify` walks human through batched UAT queue items | Skill .md that reads `.ground-control/uat-queue.json` (stub until Phase 5) |
</phase_requirements>

## Standard Stack

### Core (Phase 2 additions)

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| Claude Code CLI | current | Team lead + teammate sessions | `claude -p` is the locked interface (D-01, D-08) |
| Zod | ^3.24.0 | Device manifest and config schema validation | Already in use from Phase 1; extends naturally |
| gh CLI | >=2.x | Issue management for triage, audit | Already verified in Phase 1 preflight; free tier |
| Bash (>=4.x) | system | Team lead launcher, mode detection, manifest reader | Established Phase 1 pattern; cross-platform via Git Bash |

### Supporting (existing from Phase 1)

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| picocolors | ^1.1.1 | Terminal output formatting | Status skill display, log formatting |
| tsx | ^4.19.0 | TypeScript execution for config/schema helpers | Device manifest validation, config extension |

### No New Dependencies Required

Phase 2 requires zero new npm dependencies. All work is:
- Bash scripts (team-lead launcher, mode detection)
- Markdown files (protocol.md, skill definitions, prompt templates)
- TypeScript (Zod schema extensions for device manifests and team lead config)
- JSON (device manifests, activity logs)

## Architecture Patterns

### Recommended Project Structure (Phase 2 additions)

```
.ground-control/
  protocol.md                    # Team lead behavior contract (D-01)
  scripts/
    supervisor.sh                # MODIFIED: integrate team lead launch
    team-lead.sh                 # NEW: launches claude -p with protocol
    mode-detect.sh               # NEW: reads manifests, determines mode
    config.sh                    # EXISTING: source for shared functions
  gc-config/
    schema.ts                    # MODIFIED: add team_lead + bootstrap schemas
    index.ts                     # MODIFIED: add new config sections
  devices/
    {platform}.json              # NEW: device manifests (git-tracked)
  skills/
    gc-status/SKILL.md           # NEW: /gc:status skill
    gc-pause/SKILL.md            # NEW: /gc:pause skill
    gc-resume/SKILL.md           # NEW: /gc:resume skill
    gc-triage/SKILL.md           # NEW: /gc:triage skill
    gc-audit/SKILL.md            # NEW: /gc:audit skill
    gc-vault-health/SKILL.md     # NEW: /gc:vault-health skill
    gc-verify/SKILL.md           # NEW: /gc:verify skill
  prompts/
    developer.md                 # NEW: Developer teammate prompt template
    auditor.md                   # NEW: Auditor teammate prompt template
    researcher.md                # NEW: Researcher teammate prompt template
  logs/
    session-{timestamp}.md       # NEW: activity logs (git-ignored)
  BLOCKER.md                     # NEW: created when team lead is blocked
  HANDOFF.md                     # NEW: phase continuity between sessions
```

### Pattern 1: Protocol-Driven Team Lead

**What:** The team lead is a Claude Code session launched via `claude -p` whose entire behavior is defined by `.ground-control/protocol.md`. The supervisor injects platform identity and file paths; the protocol file defines priorities, teammate dispatch rules, and exit conditions.

**When to use:** Every supervisor cycle when human state is AUTONOMOUS.

**Why:** Separating the protocol from the launcher makes the team lead's behavior auditable, testable (read the file), and modifiable without changing bash code. The supervisor remains a thin lifecycle manager (Anti-Pattern 1 from Architecture research).

```bash
# team-lead.sh -- launches team lead session
launch_team_lead() {
  local platform="$1"
  local mode="$2"

  local prompt
  prompt=$(cat <<PROMPT
You are the ${platform} team lead for this project.
Operational mode: ${mode}

Read these files in order:
1. .ground-control/protocol.md (your behavior contract)
2. .planning/STATE.md (current position)
3. .planning/ROADMAP.md (phase plan)
4. ./CLAUDE.md (project conventions)

Then follow the protocol to execute one phase.
PROMPT
  )

  # Capture output to file, not stdout (per D-04)
  local output_file="$LOGS_DIR/team-lead-$(date +%s).json"
  claude -p "$prompt" \
    --dangerously-skip-permissions \
    --output-format json \
    --max-turns 200 \
    > "$output_file" 2>&1

  local exit_code=$?
  echo "$exit_code"
}
```

### Pattern 2: Sequential Teammate Dispatch

**What:** The team lead spawns teammates one at a time via `claude -p`, waits for completion, checks exit code, logs results, then proceeds to the next teammate. This is NOT Agent Teams -- each teammate is a separate OS process.

**When to use:** Within every team lead session.

**Why:** Sequential execution avoids git contention (D-12), simplifies error handling (D-13), and aligns with Phase 1's established pattern of sequential module execution. Each teammate gets a clean git state.

**Critical implementation note:** The team lead itself IS a Claude Code session. When it spawns `claude -p` via the Bash tool, stdout/stderr from the child process are suppressed (documented bug). The team lead MUST redirect teammate output to files and read those files afterward.

```bash
# Inside team lead session (executed by Claude Code's Bash tool)
# Teammate output goes to file, not stdout
timeout 600 claude -p "$(cat .ground-control/prompts/developer.md)" \
  --dangerously-skip-permissions \
  --output-format json \
  > /tmp/gc-developer-result.json 2>&1
DEV_EXIT=$?

# Team lead reads the file to understand what happened
cat /tmp/gc-developer-result.json
```

### Pattern 3: File-Based Mode Detection

**What:** At each cycle start, read all `.ground-control/devices/*.json` manifest files, count those with `status: "ready"`, and determine Solo/Pending/Collaborative mode. Mode affects which teammates are dispatched.

**When to use:** Before launching the team lead session.

**Why:** Git-as-coordination-bus pattern (Architecture Pattern 4). Manifests are git-tracked, so mode detection is eventually consistent across devices. No direct communication needed.

```bash
# mode-detect.sh
detect_mode() {
  local devices_dir="$GC_DIR/devices"
  local ready_count=0
  local total_count=0

  if [ ! -d "$devices_dir" ]; then
    echo "SOLO"
    return 0
  fi

  for manifest in "$devices_dir"/*.json; do
    [ -f "$manifest" ] || continue
    total_count=$((total_count + 1))
    local status
    status=$(node -e "console.log(JSON.parse(require('fs').readFileSync('$manifest','utf8')).status)" 2>/dev/null || echo "unknown")
    if [ "$status" = "ready" ]; then
      ready_count=$((ready_count + 1))
    fi
  done

  if (( ready_count >= 2 )); then
    echo "COLLABORATIVE"
  elif (( total_count >= 2 )); then
    echo "PENDING"
  else
    echo "SOLO"
  fi
}
```

### Pattern 4: Claude Code Skill Files

**What:** Each `/gc:*` skill is a `.md` file in `.ground-control/skills/{skill-name}/SKILL.md` with YAML frontmatter defining invocation rules and markdown body defining behavior.

**When to use:** For all 7 GC skills.

**Why:** Claude Code natively discovers skills from project `.claude/skills/` directories. By placing them in `.ground-control/skills/` and ensuring `.ground-control/` is an add-dir or symlinked, the skills become available as `/gc:*` commands. Skills merge the old "commands" and "skills" concepts into a single interface.

```markdown
---
name: gc-status
description: Show Ground Control status including platform, mode, cycle count, pending issues, and vault health
user-invocable: true
---

# /gc:status

Show the current Ground Control operational status.

## Steps

1. Read `.ground-control/devices/*.json` to determine operational mode (Solo/Pending/Collaborative)
2. Read `.ground-control/human-state.json` for current state machine position
3. Run `gh issue list --label "platform:$(detect_platform)" --state open --json number` to count pending issues
4. Read `.knowledge/_meta/health.md` if it exists for vault health summary
5. Read the most recent `.ground-control/logs/cycle-*.json` for cycle count

## Output Format

Display a formatted status panel with:
- Platform: {platform}
- Mode: {Solo|Pending|Collaborative}
- Human State: {AUTONOMOUS|HUMAN_ACTIVE|COOLDOWN}
- Cycle Count: {N}
- Pending Issues: {N} ({P0_count} critical)
- Vault Health: {summary or "Not initialized"}
```

### Anti-Patterns to Avoid

- **Agent Teams for teammate dispatch:** The CONTEXT.md locks D-08 as separate `claude -p` processes. Do NOT use the Agent Teams experimental feature -- it adds complexity (shared task lists, inter-teammate messaging) that is unnecessary for sequential dispatch. Agent Teams is designed for parallel coordination; this system uses sequential execution.

- **Stdout parsing for teammate results:** The documented `claude -p` stdout suppression bug when spawned from a Bash tool means stdout is unreliable. Always redirect output to files and read those files.

- **Putting teammate selection logic in bash:** The team lead (Claude Code session) decides which teammates to spawn based on mode, priority, and project state. Bash only launches the team lead; it does not decide what work to do (Anti-Pattern 1: Smart Bash).

- **Global skill installation:** Skills are project-local (D-30). Do NOT install to `~/.claude/skills/`. Keep in `.ground-control/skills/` for portability.

- **Interactive prompts in skills:** All skills must work in non-interactive mode since they may be invoked by the team lead session (which runs via `claude -p`). Skills that need human input (like `/gc:verify`) should detect whether they're in interactive mode.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| JSON parsing in bash | Custom sed/awk JSON extraction | `node -e "..."` one-liners or tsx helper | Bash JSON parsing is fragile; Node.js has native JSON.parse |
| Config validation | Manual field checking in bash | Zod schemas + gc-config CLI helper | Already established in Phase 1; type-safe, default-aware |
| Platform detection | Per-script OSTYPE checks | `source config.sh` which sources `platform.sh` | Already provides `$PLATFORM` and `detect_platform()` |
| Desktop notifications | Direct powershell/osascript calls | `gc_notify PRIORITY TITLE MESSAGE` from notify.sh | Already abstracted in Phase 1 with priority tiers |
| Issue listing/creation | Raw `gh` commands with custom parsing | Standardized `gh issue list --json` + `gh issue create` patterns | gh CLI handles auth, pagination, formatting |
| Device manifest I/O | Raw file reads in bash | Zod-validated TypeScript helper (extend gc-config) | Type safety, default values, schema evolution |

**Key insight:** Phase 2 reuses Phase 1's infrastructure heavily. The team-lead.sh launcher is the primary new bash script; everything else builds on established modules (config.sh, platform.sh, notify.sh) and extends existing TypeScript helpers (gc-config schemas).

## Common Pitfalls

### Pitfall 1: claude -p Output Suppression When Spawned From Bash Tool

**What goes wrong:** When the team lead (itself a Claude Code session) uses its Bash tool to run `claude -p` as a child process, stdout and stderr from the child are completely suppressed. The team lead cannot see what the teammate produced.

**Why it happens:** The `claude` binary in pipe mode inherits file descriptors (particularly fd 3 and other control fds) from the parent process, interfering with the Bash tool's output collection mechanism. This is a documented bug (GitHub issue #28407).

**How to avoid:** Always redirect teammate output to a file: `claude -p "prompt" > /tmp/result.json 2>&1`. The team lead then reads the file with the Read tool. This also aligns with D-04 (file-based communication).

**Warning signs:** Team lead reports "teammate completed successfully" but has no information about what was done. Empty activity logs.

### Pitfall 2: --allowedTools Ignored in Bypass Mode

**What goes wrong:** Setting `--allowedTools` to restrict an Auditor to read-only has no effect when `--dangerously-skip-permissions` is also set. The Auditor can still write files.

**Why it happens:** `--dangerously-skip-permissions` is equivalent to `--permission-mode bypassPermissions`, which overrides all tool restrictions. There is a documented issue where `--allowedTools` is ignored in this mode.

**How to avoid:** Use `--disallowedTools "Write,Edit"` instead of `--allowedTools` for the Auditor role. The `--disallowedTools` flag works correctly in all modes including bypassPermissions. For the Researcher, use `--disallowedTools` to block writes outside `.knowledge/` or enforce via prompt (defense in depth).

**Warning signs:** Auditor modifying project files. Researcher writing outside `.knowledge/`.

### Pitfall 3: Team Lead Session Timeout Without Result Capture

**What goes wrong:** A teammate session hangs or takes too long. The team lead's `timeout` command kills it, but no result is captured. The team lead doesn't know if partial work was committed.

**Why it happens:** `claude -p` sessions don't have a built-in timeout. Without explicit handling, a stuck session blocks the entire cycle.

**How to avoid:** Wrap each teammate invocation with `timeout <seconds> claude -p ... > result.json 2>&1`. Check the exit code (124 = timeout on Linux/Mac, 137 = killed). After timeout, run `git status --porcelain` to check if partial work exists and `git log --since="10 minutes ago" --author="gc-daemon"` to check for commits.

**Warning signs:** Team lead cycle taking hours. Single teammate consuming entire session time.

### Pitfall 4: Device Manifest Race Condition During Init

**What goes wrong:** Two devices run `gc init` simultaneously, both write manifests, both push. Second push fails because first push advanced HEAD.

**Why it happens:** Git push is not atomic across devices. Both devices create their platform-specific manifest and attempt to push.

**How to avoid:** This is handled by the existing sync pattern -- the second device's push fails, it pulls (getting the first device's manifest), resolves (no conflict since manifests are different files), and re-pushes. The supervisor retry logic from Phase 1 (SUPV-06) handles this naturally.

**Warning signs:** Multiple `gc init` runs showing push failures. This is expected and self-healing.

### Pitfall 5: Skill Files Not Discovered by Claude Code

**What goes wrong:** Skills placed in `.ground-control/skills/` are not picked up by Claude Code as `/gc:*` commands.

**Why it happens:** Claude Code discovers skills from `.claude/skills/` in directories added via `--add-dir` or the project root. `.ground-control/skills/` is not automatically on the search path.

**How to avoid:** Two approaches (choose one):
1. Symlink: `.claude/skills/gc-status` -> `../../.ground-control/skills/gc-status/`
2. Place skills directly in `.claude/skills/` (but this puts GC artifacts in a non-GC directory)

The recommended approach is option 1 -- symlinks from `.claude/skills/` to `.ground-control/skills/` entries. This keeps the canonical files in `.ground-control/` while making them discoverable.

**Warning signs:** `/gc:status` not recognized as a command. Claude Code not loading skill frontmatter.

### Pitfall 6: OAuth Token Expiry in Long-Running Headless Sessions

**What goes wrong:** A teammate session running via `claude -p` fails after 10-15 minutes with a 401 authentication error because OAuth tokens expire and are not refreshed in non-interactive mode.

**Why it happens:** Claude Code's OAuth token refresh mechanism requires interactive session presence. In headless mode, tokens can expire without renewal.

**How to avoid:** Set `--max-turns` to limit session length (recommend 200 for Developer, 50 for Auditor, 50 for Researcher). Also use bash `timeout` as a hard kill switch (recommend 900s for Developer, 300s for Auditor, 300s for Researcher). Monitor exit codes for auth failures (non-zero exit with specific error patterns).

**Warning signs:** Teammates failing consistently after the same duration. Error logs mentioning "authentication" or "401".

## Code Examples

### Team Lead Launcher (team-lead.sh)

```bash
#!/usr/bin/env bash
# team-lead.sh -- Launches the team lead Claude Code session
#
# Called by supervisor.sh in place of the generic dev prompt.
# Reads mode from mode-detect.sh, constructs prompt, launches session.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/config.sh"
source "$SCRIPT_DIR/mode-detect.sh"

launch_team_lead() {
  local mode
  mode=$(detect_mode)
  gc_log INFO "team-lead" "Launching team lead in $mode mode"

  # Build prompt with platform and mode context
  local prompt
  prompt=$(cat <<PROMPT
You are the ${PLATFORM} team lead for this project.
Operational mode: ${mode}

Read these files in this exact order:
1. .ground-control/protocol.md (your behavior contract -- follow it exactly)
2. .planning/STATE.md (your current position)
3. .planning/ROADMAP.md (the phase plan)
4. ./CLAUDE.md (project conventions)

Then follow the protocol instructions.
PROMPT
  )

  local output_file="$LOGS_DIR/team-lead-$(date -u +%Y%m%dT%H%M%SZ).json"

  timeout 3600 claude -p "$prompt" \
    --dangerously-skip-permissions \
    --output-format json \
    --max-turns 200 \
    > "$output_file" 2>&1

  local exit_code=$?

  # Check for blocker
  if [ -f "$GC_DIR/BLOCKER.md" ]; then
    gc_log ERROR "team-lead" "Team lead reported blocker"
    gc_notify CRITICAL "Ground Control" "Team lead blocked -- see BLOCKER.md"
  fi

  # Notify mode transitions
  local new_mode
  new_mode=$(detect_mode)
  if [ "$new_mode" != "$mode" ]; then
    gc_log WARN "team-lead" "Mode transition: $mode -> $new_mode"
    gc_notify WARN "Ground Control" "Mode changed: $mode -> $new_mode"
  fi

  return $exit_code
}
```

### Device Manifest Schema (TypeScript extension)

```typescript
import { z } from "zod";

export const DeviceManifestSchema = z.object({
  platform: z.enum(["windows", "macos", "linux"]),
  hostname: z.string().min(1),
  initialized: z.string().datetime(),
  gc_version: z.string(),
  dev_branch: z.string(),
  status: z.enum(["ready", "offline"]).default("ready"),
});

export type DeviceManifest = z.infer<typeof DeviceManifestSchema>;

export const TeamLeadConfigSchema = z.object({
  developer_timeout_seconds: z.number().min(60).default(900),
  auditor_timeout_seconds: z.number().min(60).default(300),
  researcher_timeout_seconds: z.number().min(60).default(300),
  developer_max_turns: z.number().min(10).default(200),
  auditor_max_turns: z.number().min(5).default(50),
  researcher_max_turns: z.number().min(5).default(50),
});

export type TeamLeadConfig = z.infer<typeof TeamLeadConfigSchema>;

export const BootstrapConfigSchema = z.object({
  mode: z.enum(["solo", "pending", "collaborative"]).default("solo"),
});

export type BootstrapConfig = z.infer<typeof BootstrapConfigSchema>;
```

### Teammate Dispatch Pattern (within protocol.md instructions)

```markdown
## Teammate Dispatch

For each teammate, execute the following pattern:

1. **Build the prompt** from the template file in `.ground-control/prompts/{role}.md`
2. **Launch via Bash tool:**
   ```bash
   timeout {TIMEOUT} claude -p "$(cat .ground-control/prompts/{role}.md)" \
     --dangerously-skip-permissions \
     --output-format json \
     {TOOL_RESTRICTIONS} \
     > /tmp/gc-{role}-result.json 2>&1
   echo "EXIT:$?"
   ```
3. **Read the result file** to understand what the teammate accomplished
4. **Check git log** for commits made by the teammate:
   ```bash
   git log --author="gc-daemon" --since="30 minutes ago" --oneline
   ```
5. **Log the result** to the activity log
6. **If exit code is non-zero:** log the failure, continue to next teammate (D-13)

### Tool Restrictions by Role

| Role | Flag | Value |
|------|------|-------|
| Developer | --dangerously-skip-permissions | (full access) |
| Auditor | --disallowedTools | "Write,Edit,Bash(git commit*),Bash(git add*)" |
| Researcher | --disallowedTools | "Write,Edit" (except .knowledge/) |
```

### Skill File Example (/gc:pause)

```markdown
---
name: gc-pause
description: Pause Ground Control autonomous development by creating the human-active lock file
user-invocable: true
disable-model-invocation: true
---

# /gc:pause

Pause autonomous development immediately.

## Steps

1. Create the `.human-active` lock file in the repository root:
   ```bash
   touch .human-active
   ```

2. Update the human state file to HUMAN_ACTIVE:
   ```bash
   echo '{"state":"HUMAN_ACTIVE","entered_at":"'$(date -u +%Y-%m-%dT%H:%M:%SZ)'","cooldown_start":null,"last_signal":"manual_pause"}' > .ground-control/human-state.json
   ```

3. Confirm to the user:
   "Ground Control paused. Autonomous development will not run while `.human-active` exists.
   Use `/gc:resume` to resume, or the lock will auto-expire after 4 hours."
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Claude Code "commands" (.claude/commands/) | Skills (.claude/skills/*/SKILL.md) | 2025 H2 | Unified interface; frontmatter controls invocation |
| --allowedTools for restrictions | --disallowedTools (denylist) | 2025 | allowedTools unreliable with bypassPermissions; disallowedTools works correctly |
| Agent Teams for multi-agent | Separate `claude -p` processes | Current | Agent Teams is experimental with known bugs (tmux pane issues, disconnected messaging); separate processes are stable |
| Subagent within session | Separate `claude -p` invocations | Current design choice (D-08) | Avoids context contamination; each teammate gets full 200K context window |

**Deprecated/outdated:**
- `.claude/commands/*.md`: Merged into skills system. Use `.claude/skills/*/SKILL.md` instead.
- `--allowedTools` with `--dangerously-skip-permissions`: Unreliable. Use `--disallowedTools` for restrictions.

## Open Questions

1. **Researcher tool restriction granularity**
   - What we know: `--disallowedTools "Write,Edit"` blocks all writes. But the Researcher needs to write to `.knowledge/`.
   - What's unclear: Can `--disallowedTools` accept path-scoped restrictions like `"Write(NOT .knowledge/*)"` or is it tool-name-only?
   - Recommendation: Use prompt-based enforcement for Researcher scope ("You may ONLY write to files within `.knowledge/`"). The protocol.md instructions serve as the guardrail. If path-scoped tool restrictions exist, use them as defense in depth. Otherwise, give the Researcher write access but rely on prompt discipline. The Researcher role has low risk since it only runs after Developer and Auditor.

2. **Skill discovery path for .ground-control/skills/**
   - What we know: Claude Code discovers skills from `.claude/skills/` in the project root or added directories.
   - What's unclear: Whether `.ground-control/skills/` is automatically discovered or requires explicit configuration.
   - Recommendation: Create symlinks from `.claude/skills/gc-*` to `.ground-control/skills/gc-*/`. Test during implementation and document the working approach.

3. **Team lead session token budget**
   - What we know: The team lead itself is a Claude Code session that spawns teammates. It needs context for protocol.md, STATE.md, ROADMAP.md, CLAUDE.md, plus room to dispatch teammates.
   - What's unclear: What percentage of the context window is consumed by the protocol + state files, leaving room for teammate management.
   - Recommendation: Keep protocol.md concise (under 2000 words). Teammate prompts should be in separate files (`.ground-control/prompts/`) loaded just-in-time, not embedded in protocol.md.

## Validation Architecture

### Test Framework
| Property | Value |
|----------|-------|
| Framework | Vitest 4.1.0 |
| Config file | `vitest.config.ts` (projects: unit + integration) |
| Quick run command | `npx vitest run --project unit` |
| Full suite command | `npx vitest run` |

### Phase Requirements to Test Map
| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| BOOT-01 | Device manifest write | unit | `npx vitest run tests/unit/device-manifest.test.ts -t "writes manifest"` | Wave 0 |
| BOOT-02 | Manifest schema validation | unit | `npx vitest run tests/unit/device-manifest.test.ts -t "schema"` | Wave 0 |
| BOOT-03 | Mode detection from manifests | unit | `npx vitest run tests/unit/mode-detect.test.ts -t "detects mode"` | Wave 0 |
| BOOT-04 | Solo mode behavior | unit | `npx vitest run tests/unit/mode-detect.test.ts -t "solo"` | Wave 0 |
| BOOT-05 | Pending mode behavior | unit | `npx vitest run tests/unit/mode-detect.test.ts -t "pending"` | Wave 0 |
| BOOT-06 | Collaborative mode behavior | unit | `npx vitest run tests/unit/mode-detect.test.ts -t "collaborative"` | Wave 0 |
| BOOT-07 | Mode transition detection | unit | `npx vitest run tests/unit/mode-detect.test.ts -t "transition"` | Wave 0 |
| BOOT-08 | Mode transition notification | integration | `bash tests/integration/test-mode-detect.sh` | Wave 0 |
| LEAD-01 | Protocol reads correct files | manual-only | Verify protocol.md contains file-read instructions | N/A |
| LEAD-02 | Issue check via gh | integration | `bash tests/integration/test-team-lead.sh` | Wave 0 |
| LEAD-03 | One phase per session | manual-only | Observe team lead exits after one phase | N/A |
| LEAD-04 | Blocker file written on block | integration | `bash tests/integration/test-team-lead.sh` | Wave 0 |
| LEAD-05 | Developer spawns with bypass | integration | `bash tests/integration/test-teammate-dispatch.sh` | Wave 0 |
| LEAD-07 | Auditor is read-only | integration | `bash tests/integration/test-teammate-dispatch.sh` | Wave 0 |
| LEAD-10 | STATE.md updated after session | manual-only | Observe STATE.md changes post-session | N/A |
| LEAD-11 | Activity log generated | integration | `bash tests/integration/test-team-lead.sh` | Wave 0 |
| LEAD-12 | HANDOFF.md written | integration | `bash tests/integration/test-team-lead.sh` | Wave 0 |
| SKIL-01 | gc-status shows info | manual-only | Invoke `/gc:status` in interactive Claude | N/A |
| SKIL-02 | gc-pause creates lock | integration | `bash tests/integration/test-skills.sh` | Wave 0 |
| SKIL-03 | gc-resume removes lock | integration | `bash tests/integration/test-skills.sh` | Wave 0 |

### Sampling Rate
- **Per task commit:** `npx vitest run --project unit`
- **Per wave merge:** `npx vitest run && bash tests/integration/run-all.sh`
- **Phase gate:** Full suite green before `/gsd:verify-work`

### Wave 0 Gaps
- [ ] `tests/unit/device-manifest.test.ts` -- covers BOOT-01, BOOT-02 (schema validation + manifest writing)
- [ ] `tests/unit/mode-detect.test.ts` -- covers BOOT-03 through BOOT-07 (mode detection logic)
- [ ] `tests/integration/test-mode-detect.sh` -- covers BOOT-08 (notification on transition)
- [ ] `tests/integration/test-team-lead.sh` -- covers LEAD-02, LEAD-04, LEAD-11, LEAD-12 (team lead behaviors)
- [ ] `tests/integration/test-teammate-dispatch.sh` -- covers LEAD-05, LEAD-07 (teammate spawning)
- [ ] `tests/integration/test-skills.sh` -- covers SKIL-02, SKIL-03 (pause/resume file operations)

## Sources

### Primary (HIGH confidence)
- `docs/design.md` sections 2-4, 6 -- Architecture, intelligence layer, bootstrap coordination
- `.planning/research/ARCHITECTURE.md` -- Patterns 1-5, interface contracts, build order
- `.planning/phases/02-team-lead-agent-spawning/02-CONTEXT.md` -- All locked decisions D-01 through D-30
- Phase 1 codebase -- supervisor.sh, config.sh, platform.sh, notify.sh, health.sh, gc-config/schema.ts
- `src/loop.sh` and `src/audit.sh` -- Prototype patterns for `claude -p` dispatch and audit flow

### Secondary (MEDIUM confidence)
- [Claude Code CLI reference](https://code.claude.com/docs/en/cli-reference) -- `--dangerously-skip-permissions`, `--output-format`, `--max-turns` flags
- [Claude Code skills documentation](https://code.claude.com/docs/en/skills) -- SKILL.md format, frontmatter fields, discovery
- [Claude Code Agent Teams docs](https://code.claude.com/docs/en/agent-teams) -- Confirmed design decision to NOT use Agent Teams
- [Claude Code sub-agents docs](https://code.claude.com/docs/en/sub-agents) -- `--disallowedTools` behavior
- [GitHub: claude -p stdout suppression bug #28407](https://github.com/anthropics/claude-code/issues/28407) -- Critical bug affecting teammate output capture

### Tertiary (LOW confidence -- needs validation)
- [Claude Code Agent Teams spawning in tmux issues #23615](https://github.com/anthropics/claude-code/issues/23615) -- tmux pane spawning breaks layout (validates D-08 decision)
- [Claude Code --allowedTools ignored with bypassPermissions](https://github.com/anthropics/claude-agent-sdk-typescript/issues/115) -- Use --disallowedTools instead
- OAuth token expiry in non-interactive mode -- Multiple GitHub issues report 10-15 minute timeout; needs empirical validation

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- No new dependencies; extends Phase 1 infrastructure with established patterns
- Architecture: HIGH -- Locked decisions from CONTEXT.md define the architecture; design spec provides detailed specification; prototype code validates patterns
- Pitfalls: HIGH -- stdout suppression bug is documented and independently verified; --allowedTools limitation has a known workaround; timeout handling follows standard bash patterns
- Skill authoring: MEDIUM -- Skill discovery path for non-standard directories needs validation during implementation
- Token/session limits: MEDIUM -- OAuth timeout and context budget are empirical concerns; --max-turns and bash timeout provide mitigation

**Research date:** 2026-03-22
**Valid until:** 2026-04-22 (30 days -- stable domain, CLI flags may evolve)
