# Domain Pitfalls

**Domain:** Autonomous multi-platform development orchestration
**Researched:** 2026-03-22
**Confidence:** HIGH (domain-specific, evidence-backed, 25 sources cited)
**Last updated:** 2026-03-22 (expanded from 15 to 19 pitfalls)

---

## Critical Pitfalls

Mistakes that cause system abandonment, data loss, or cascading failures.

### Pitfall 1: Rate Limit Exhaustion Kills Autonomous Progression

**What goes wrong:** Claude Code Max consumes 10-100x more tokens than chat due to its agentic loop (read file → generate edit → test → verify = 8-12 internal API calls per visible command). Two devices running autonomous sessions simultaneously doubles this consumption. The supervisor dutifully restarts sessions, but each restart burns through quota faster. Within hours, both devices hit rate limits and the entire system stalls — but the supervisor keeps trying, wasting the recovery window.

**Why it happens:** The design assumes Claude Code Max provides effectively unlimited usage. In practice, even Max plans throttle after sustained heavy usage. A single complex GSD phase can burn through a 5-hour allocation in 20 minutes of intensive tool use. Two devices compound this.

**Consequences:** Both devices enter a death spiral: launch session → hit rate limit → session produces nothing → health check kills it → restart → hit rate limit again. Zero productive work, maximum quota burn.

**Prevention:**
- Supervisor must detect rate-limit responses (exit codes, error patterns in session output) and enter a **backoff mode** distinct from health-check restarts
- Implement **staggered scheduling** — devices don't run sessions simultaneously. Device A runs odd hours, Device B runs even hours (configurable)
- Track cumulative session count per day. After N sessions, reduce poll frequency dramatically
- Add a `/gc:quota` skill that shows estimated remaining capacity

**Detection:** Sessions completing with zero commits but non-zero exit codes. Rapid session cycling (multiple restarts within 10 minutes). Error logs containing "rate limit" or "capacity" strings.

**Severity:** CRITICAL | **Likelihood:** HIGH | **Phase to address:** Phase 1 (Supervisor)

---

### Pitfall 2: Git Index Lock Corruption From Concurrent Operations

**What goes wrong:** The supervisor runs `git fetch`, `git status`, and `git merge` operations. Simultaneously, a Claude Code teammate spawned by the intelligence layer runs `git add` and `git commit`. Both touch `.git/index.lock`. If the supervisor's health check kills a session mid-commit, the lock file is left behind. Every subsequent git operation fails with `fatal: Unable to create .git/index.lock: File exists`. This is a [documented Claude Code bug on Windows](https://github.com/anthropics/claude-code/issues/28546) — stale `.git/index.lock` files are left behind after Bash tool git commands.

**Why it happens:** Git uses file-based locking and was not designed for two independent processes (supervisor bash + Claude Code agent) operating on the same repo simultaneously. The design has the supervisor doing git sync while teammates do git commits — these are concurrent by nature.

**Consequences:** Complete git deadlock. No commits, no syncs, no pushes. The supervisor's health check sees "no commits in 30 minutes" and kills the session — but the root cause (stale lock) persists across restarts. Infinite restart loop until a human deletes the lock file.

**Prevention:**
- Supervisor must check for and clean stale `.git/index.lock` files at **cycle start** (check age > 30s and no owning PID)
- **Serialize all git operations** through a single entry point (a `git-safe.sh` wrapper that acquires its own application-level lock before any git command)
- Never run supervisor git operations while a Claude Code session is active — sync BEFORE launch, push AFTER exit
- On Windows specifically: add a post-session cleanup step that checks for orphaned lock files

**Detection:** Git commands failing with "index.lock exists" errors. Sessions restarting repeatedly with zero commits.

**Severity:** CRITICAL | **Likelihood:** HIGH (especially on Windows) | **Phase to address:** Phase 1 (Supervisor)

---

### Pitfall 3: Compound Error Accumulation in Autonomous Code Generation

**What goes wrong:** AI-generated code contains bugs at a [1.5-2x higher rate than human code](https://stackoverflow.blog/2026/01/28/are-bugs-and-incidents-inevitable-with-ai-coding-agents/) for certain categories (improper password handling, insecure object references, excessive I/O). In autonomous mode, each phase builds on the previous phase's output. A subtle bug in Phase 2 becomes load-bearing code by Phase 4. The auditor teammate catches obvious issues but misses architectural rot because it reviews diffs, not accumulated design.

**Why it happens:** Per-phase session granularity (a design strength for context management) becomes a weakness for quality: each session starts fresh, losing the "smell" of accumulating technical debt. The auditor reviews cross-platform changes but doesn't assess whether the overall architecture is degrading. Nobody is watching the forest.

**Consequences:** Code that passes CI but has deep structural issues. By the time a human reviews, the cost of fixing is a rewrite. Concurrency bugs are [2x more likely in AI code](https://www.helpnetsecurity.com/2025/08/07/create-ai-code-security-risks/) — particularly dangerous for a system that IS a concurrency coordination tool.

**Prevention:**
- Auditor teammate must run **periodic architectural reviews** (every N phases), not just diff reviews
- Add a **security-focused prompt prefix** to Developer teammate — [generic security reminders improve secure code output from 56% to 66%](https://www.helpnetsecurity.com/2025/08/07/create-ai-code-security-risks/)
- Implement a **complexity budget** in STATE.md — track lines added per phase, flag phases that add disproportionate complexity
- CI must include static analysis (clippy for Rust, eslint for TS) that catches the categories AI is worst at: concurrency, I/O management, dependency correctness
- Mandatory human review gate at milestone boundaries (the design's Phase 3 dogfooding checkpoint is exactly right)

**Detection:** CI passing but manual testing revealing unexpected behavior. Increasing bug density in later phases. Auditor issues clustering around the same components.

**Severity:** CRITICAL | **Likelihood:** HIGH | **Phase to address:** Phase 2 (Auditor teammate design), Phase 3 (cross-audit)

---

### Pitfall 4: Dev Machine Sleep/Hibernate Destroys Session State

**What goes wrong:** Unlike servers, dev machines sleep, hibernate, and get rebooted for OS updates. When a laptop lid closes mid-session: tmux survives (it's a daemon), but the Claude Code process inside it may not. Network connections drop. Git operations mid-flight leave partial state. The supervisor wakes up, sees a tmux pane with a dead process, but the session's partial work is uncommitted and potentially corrupted. On macOS specifically, [tmux can consume 100% CPU after waking from extended sleep](https://github.com/tmux-plugins/tmux-continuum/issues/126).

**Why it happens:** The design treats dev machines like servers with the assumption of continuous uptime. Real dev machines sleep when lids close, hibernate overnight, reboot for updates, and share resources with the human's daily work (browsers, IDEs, builds).

**Consequences:** Partial commits, corrupted working tree state, orphaned lock files, wasted session work. Supervisor may not detect the discontinuity and launch a new session on top of dirty state.

**Prevention:**
- Supervisor must detect **wall-clock discontinuities** — if the time between poll cycles exceeds 2x `poll_interval`, assume a sleep/wake event occurred
- On wake: run a **full state recovery** sequence: clean stale locks, verify git state, check tmux health, reset any in-flight operations
- All Claude Code session work must be **committed atomically or not at all** — no partial commits. The Developer teammate should commit at logical checkpoints, not just at session end
- Register OS-level hooks for sleep/wake events: `pmset` notifications on macOS, `RegisterPowerSettingNotification` on Windows (or simpler: check for system uptime changes)
- Consider **tmux-resurrect** as a safety net for session recovery after reboots

**Detection:** Supervisor log gaps (timestamps jumping by hours). Git working tree dirty at cycle start when it shouldn't be. tmux consuming excessive CPU after wake.

**Severity:** CRITICAL | **Likelihood:** HIGH (daily occurrence on laptops) | **Phase to address:** Phase 1 (Supervisor)

---

## High-Severity Pitfalls

Mistakes that cause significant rework, lost progress, or degraded trust.

### Pitfall 5: Shared Code Lock Starvation Under Asymmetric Workloads

**What goes wrong:** One platform's development naturally touches shared code more often (e.g., the platform defining shared types first). That platform repeatedly claims the shared lock. The other platform's Developer teammate repeatedly finds the lock held, skips shared work, and continues with platform-only work. Over multiple cycles, one platform's shared code contributions dominate while the other's are perpetually deferred.

**Why it happens:** The lock protocol uses first-come-first-served with TTL expiry. If Platform A's sessions are longer or start earlier, it statistically wins the lock more often. The "skip and continue platform-only work" fallback sounds safe but creates an imbalance that compounds.

**Consequences:** Shared types and interfaces are designed from one platform's perspective. When the starved platform finally gets the lock, it must retrofit its needs into already-established patterns — causing larger, riskier changes and potential conflicts.

**Prevention:**
- Implement **lock fairness tracking** in STATE.md — count lock acquisitions per platform per day
- If imbalance exceeds threshold (e.g., 3:1 ratio), the advantaged platform must **yield its next lock opportunity**
- Shared code changes should be proposed via PR, not direct commit — allowing the other platform's auditor to review before merge
- Consider a **shared code planning phase** at the start of each milestone where both platforms agree on shared interfaces before implementation begins

**Detection:** Lock acquisition logs showing consistent winner. One platform's phases consistently skipping shared code steps. Growing divergence in how platforms use shared types.

**Severity:** HIGH | **Likelihood:** MEDIUM | **Phase to address:** Phase 3 (Lock protocol)

---

### Pitfall 6: Human Trust Erosion From Opaque Autonomous Actions

**What goes wrong:** [Developer trust in AI tools dropped from 40% to 29% between 2023-2025](https://stackoverflow.blog/2026/02/18/closing-the-developer-ai-trust-gap/) despite adoption rising to 84%. The primary driver is lack of observability — teams can't see what agents are doing. Ground Control runs autonomously while the developer sleeps or works on other things. They wake up to 15 new commits, 3 GitHub Issues, and modified shared types. Without clear, digestible summaries of what happened and why, the natural reaction is to disable the system.

**Why it happens:** The design focuses on what the system does, not on how it communicates what it did. Desktop notifications exist for state transitions, but not for "here's what I accomplished and here's what I'm uncertain about." The knowledge vault captures patterns but doesn't produce human-readable session summaries.

**Consequences:** The human disables autonomous mode permanently after one bad experience. The entire value proposition collapses — Ground Control becomes a complicated way to run Claude Code manually.

**Prevention:**
- Generate a **human-readable cycle report** after each supervisor cycle: what was attempted, what succeeded, what failed, what's uncertain
- Reports should be **push-based** (desktop notification with summary link), not pull-based (don't make the human go dig through logs)
- Implement `/gc:digest` — a skill that summarizes all autonomous activity since the human last checked
- Use a **graduated autonomy model**: start with human approval for all changes, then relax to milestone-boundary reviews, then full autonomy — let the human build trust incrementally
- Every autonomous commit message must clearly state the GSD phase, the intent, and the scope
- **Never surprise the human** — if the system is about to do something unusual (first time touching a new component, unusually large change), create a BLOCKER.md and wait

**Detection:** Human manually reverting autonomous commits. Increasing frequency of `/gc:pause` usage. Human switching to manual Claude Code sessions instead of using the system.

**Severity:** HIGH | **Likelihood:** HIGH | **Phase to address:** Phase 2 (Team lead protocol), cross-cutting concern

---

### Pitfall 7: Context Window Amnesia Between Sessions

**What goes wrong:** Per-phase session granularity means each Claude Code session starts with zero conversation context. The team lead reads STATE.md, ROADMAP.md, and CLAUDE.md — but these are structured coordination files, not rich context. The Developer teammate doesn't know about the subtle design decision made two phases ago, the workaround applied three phases ago, or the approach that was tried and abandoned. It re-discovers problems, re-tries failed approaches, or contradicts earlier decisions.

**Why it happens:** STATE.md is designed for "what phase are we on" coordination, not "what did we learn" knowledge transfer. The knowledge vault captures patterns but at too high an abstraction level for session-to-session continuity. A [seemingly simple command can consume 50,000-150,000 tokens](https://www.sitepoint.com/claude-code-context-management/) once full context is assembled — there's real pressure to keep context lean.

**Consequences:** Wasted cycles re-learning. Inconsistent approaches across phases. The AI equivalent of a team where nobody reads the meeting notes from last week.

**Prevention:**
- Add a **phase handoff document** (HANDOFF.md) written by the Developer teammate at session end: key decisions, things that didn't work, things the next session needs to know
- HANDOFF.md should be **concise** (< 50 lines) to fit in context budgets — distill, don't dump
- The team lead prompt must include reading the previous phase's HANDOFF.md
- Knowledge vault entries created during a phase should be tagged with the phase number for easy retrieval
- Consider a `/gc:context` skill that assembles relevant context for the current phase from vault + handoff + recent issues

**Detection:** Developer teammate attempting approaches that were already tried and abandoned. Inconsistent naming or patterns across phases. Duplicate knowledge vault entries.

**Severity:** HIGH | **Likelihood:** HIGH | **Phase to address:** Phase 2 (Team lead protocol, Developer teammate)

---

### Pitfall 8: Git Push Race Condition Escalation

**What goes wrong:** The design correctly identifies that simultaneous push attempts are resolved by "second pusher fails, retries next cycle." But in practice, this creates a cascade: Device A pushes successfully. Device B fails, must pull A's changes, potentially resolve conflicts, then push. But by then, Device A has started a new session and committed more changes. Device B falls perpetually behind, always pulling, always conflicting.

**Why it happens:** The design assumes symmetric push timing, but real-world sessions have variable length. A faster device (better hardware, simpler platform code, fewer conflicts) consistently wins the push race. The retry-next-cycle approach doesn't account for the winner having moved on.

**Consequences:** One device becomes the de facto primary while the other spends increasing time on merge resolution instead of development. In extreme cases, merge conflicts compound until Claude's conflict resolution fails and the system deadlocks.

**Prevention:**
- Implement **push windows** — after Device A pushes, it must wait N minutes before its next session's push, giving Device B time to sync and push
- The supervisor should track **push success rate** per device. If one device's push failure rate exceeds 50%, trigger a coordination pause: both devices sync, then resume with staggered timing
- Use **dev/{platform} branches** (already in the design) as the primary push target, not master. Merge to master only via PR. This eliminates direct push races entirely
- CI validates PRs, not direct pushes — the PR model naturally serializes integration

**Detection:** One device's push failure rate climbing. Increasing time spent in merge resolution. Cycle duration growing on one device but not the other.

**Severity:** HIGH | **Likelihood:** MEDIUM | **Phase to address:** Phase 1 (Supervisor sync), Phase 3 (Lock protocol)

---

## Moderate Pitfalls

Mistakes that cause inefficiency, slow degradation, or accumulated friction.

### Pitfall 9: Knowledge Vault Entropy — Write-Heavy, Read-Light Decay

**What goes wrong:** The Researcher teammate diligently creates vault entries after every cycle. Within weeks, the vault has hundreds of entries. But nobody reads them effectively: the team lead's prompt reads `health.md` (metadata), not individual entries. The Developer teammate doesn't query the vault before starting work. Entries accumulate without curation — duplicates, contradictions, and stale patterns coexist. [Data decay degrades accuracy, relevance, and completeness over time](https://shelf.io/blog/understanding-data-decay-entropy-and-drift-key-differences-you-need-to-know/) as different contributors describe similar issues with varied terminology.

**Why it happens:** The design has clear write paths (Researcher creates entries) but weak read paths (who consumes vault knowledge and when?). The self-optimization lifecycle (active → validated → flagged → archived) requires the Researcher to re-validate entries, but there's no incentive or trigger for re-validation beyond time-based staleness.

**Consequences:** The vault becomes a write-only log disguised as a knowledge base. Storage grows, maintenance cost rises, signal-to-noise ratio drops. Eventually the Researcher's vault health check itself becomes unreliable because it's evaluating quantity metrics (reference counts) not quality metrics (accuracy, relevance).

**Prevention:**
- **Read-before-write rule**: Before the Researcher creates a new entry, it must search for existing entries on the same topic and either update or supersede them
- **Developer reads vault**: The Developer teammate prompt must include: "Before implementing, check `.knowledge/patterns/` for relevant patterns"
- **Quality metrics** in health.md: track not just staleness but contradiction rate, duplicate rate, and actual reference-in-code count
- **Vault budget**: Cap total active entries (e.g., 50 active patterns). Adding entry 51 requires archiving or merging an existing one. Forces curation
- **Retroactive validation**: When a pattern is referenced in code, the Researcher should verify it still matches the actual implementation

**Detection:** Vault entry count growing linearly with cycles. Low reference_count across most entries. Developer never reading vault entries. Duplicate entries with different slugs.

**Severity:** MODERATE | **Likelihood:** HIGH | **Phase to address:** Phase 4 (Knowledge vault)

---

### Pitfall 10: Resource Contention With Human's Daily Work

**What goes wrong:** The dev machine runs the human's IDE, browser, build tools, and Docker containers alongside Ground Control's tmux sessions. Claude Code spawns multiple teammates (Developer + Auditor + Researcher), each consuming memory and CPU. A Rust compile triggered by the Developer teammate saturates all cores. The human, trying to use their machine for other work during autonomous mode, experiences freezing, fan noise, and swapping.

**Why it happens:** The design treats the dev machine as a dedicated CI runner, but it's a shared resource. The human detection system pauses development when the human is coding in the same repo, but not when the human is using the machine for unrelated work (browsing, email, other projects).

**Consequences:** Human develops negative association with Ground Control — "it makes my machine unusable." They disable it not because of code quality concerns but because of resource impact. This is the #1 reason automation gets turned off on shared machines.

**Prevention:**
- Implement **CPU/memory budget** for Ground Control processes — use `nice`/`ionice` on Linux/macOS, process priority on Windows to ensure GC never takes more than 50% of resources
- **Reduce teammate parallelism**: Run Developer, Auditor, and Researcher sequentially, not simultaneously. One Claude Code agent at a time is enough for a background system
- Add a **resource-aware mode**: Monitor system load. If CPU > 70% or RAM > 80% from non-GC processes, defer the next session
- Config option: `max_concurrent_teammates: 1` (default) vs `max_concurrent_teammates: 3` (aggressive, for unattended overnight runs)
- Time-based scheduling: aggressive mode during sleeping hours, conservative mode during work hours

**Detection:** System load spikes correlated with supervisor cycles. Human complaints about machine performance. Swap usage increasing during autonomous sessions.

**Severity:** MODERATE | **Likelihood:** HIGH | **Phase to address:** Phase 1 (Supervisor)

---

### Pitfall 11: Obsidian Symlink Fragility Across Cloud Sync

**What goes wrong:** The symlink from the Obsidian vault to `.knowledge/` breaks silently. On macOS, iCloud sometimes replaces symlinks with copies during sync. On Windows, OneDrive doesn't follow symlinks by default and may upload the symlink file itself (a few bytes) rather than the target content. After a reboot or sync conflict, the human opens Obsidian and sees either stale data, empty folders, or broken links.

**Why it happens:** Cloud sync services (iCloud, OneDrive, Dropbox) have [inconsistent symlink handling](https://forum.obsidian.md/t/synchronization-conflicts-in-obsidian-folder/77080). The design assumes symlinks are transparent to the sync layer, but each cloud provider handles them differently, and behavior can change with updates.

**Consequences:** Human loses trust in the knowledge vault visualization. They stop opening Obsidian. The vault becomes invisible — entries accumulate but nobody browses the graph, reads the patterns, or notices contradictions.

**Prevention:**
- **Detect and repair symlinks** at supervisor startup — verify the symlink target exists and is accessible
- Provide a **fallback mode**: if symlink is broken, copy `.knowledge/` contents to the Obsidian vault location instead (with a marker file to prevent git-sync conflicts)
- Document clearly: cloud sync is for Obsidian convenience only — git is the source of truth. Never sync `.knowledge/` through both git AND cloud
- Consider making Obsidian integration a **post-v1 enhancement** — the vault works without Obsidian, and the symlink complexity adds fragility to the core system

**Detection:** Obsidian vault showing stale entries (timestamps don't match git). Symlink target missing. Cloud sync creating duplicate files.

**Severity:** MODERATE | **Likelihood:** MEDIUM | **Phase to address:** Phase 4 (Knowledge vault), Phase 6 (CLI/scaffolding)

---

### Pitfall 12: GitHub Issue Flood From Overzealous Auditor

**What goes wrong:** The Auditor teammate runs every cycle, reviewing the other platform's changes. It creates GitHub Issues for every finding — minor style differences, platform-specific idioms flagged as bugs, speculative "this might break" concerns. Within a week, there are 50+ open issues, most low-severity. The triage system dutifully labels them. The Developer teammate dutifully tries to fix P2s. Actual bugs get buried in noise.

**Why it happens:** The Auditor has no quality threshold for issue creation. It's rewarded (implicitly, by its prompt) for finding things, not for finding important things. Cross-platform review is inherently noisy because platform-specific patterns look like bugs to a reviewer unfamiliar with platform conventions.

**Consequences:** Issue fatigue. Human stops reading audit issues. Real bugs go unnoticed. Developer cycles wasted on low-value fixes. The issue tracker becomes a to-do list nobody trusts.

**Prevention:**
- **Confidence threshold for issue creation**: Auditor must rate each finding as HIGH/MEDIUM/LOW confidence. Only HIGH creates an issue. MEDIUM goes to a staging file (`.ground-control/audit-staging.md`). LOW is logged but not surfaced
- **Issue dedup**: Before creating an issue, search existing issues for similar findings
- **Issue budget per cycle**: Maximum 2-3 issues per audit run. Forces prioritization
- **Platform-awareness in auditor prompt**: "You are reviewing {other_platform} code. Platform-specific idioms (e.g., `cfg(target_os)` guards, platform-specific APIs) are expected, not bugs"
- **Weekly issue hygiene**: Researcher teammate reviews open issues older than 7 days. If not addressed, downgrade priority or close with "deferred" label

**Detection:** Issue creation rate exceeding issue closure rate. Majority of issues at P2/P3. Human closing issues in bulk without reading them.

**Severity:** MODERATE | **Likelihood:** HIGH | **Phase to address:** Phase 3 (Cross-audit design)

---

## Minor Pitfalls

Mistakes that cause friction or minor inefficiency.

### Pitfall 13: Committer Identity Confusion in Git History

**What goes wrong:** All autonomous commits use the same git committer identity. When the human reads `git log`, they can't distinguish between: commits from the Windows team, commits from the macOS team, commits from conflict resolution sessions, and commits from human-initiated Claude Code sessions. The `.gitconfig` committer isn't "swarm-daemon" per platform — it's just whatever is configured on the machine.

**Prevention:**
- Configure distinct committer names per role: `gc-windows-dev`, `gc-macos-dev`, `gc-windows-audit`, `gc-conflict-resolver`
- Use `GIT_COMMITTER_NAME` and `GIT_AUTHOR_NAME` environment variables set by the supervisor before launching each session
- Human commits retain the human's normal git identity

**Severity:** MINOR | **Likelihood:** HIGH | **Phase to address:** Phase 1 (Supervisor)

---

### Pitfall 14: Desktop Notification Overload

**What goes wrong:** The design sends desktop notifications for: state transitions, sync conflicts, audit issues, phase completions, and human resume events. On a productive autonomous night, this means 20+ notifications. The human silences Ground Control notifications entirely, then misses the one notification that matters (e.g., "BLOCKER: unable to proceed").

**Prevention:**
- **Notification tiers**: CRITICAL (blocker, data loss risk) always notifies. INFO (phase complete, sync success) batches into a single summary every 30 minutes. DEBUG (individual events) only in logs
- **Quiet hours**: No notifications between 11pm-7am unless CRITICAL
- Consolidate: "Completed 3 phases, created 1 issue, 0 blockers" > three individual notifications

**Severity:** MINOR | **Likelihood:** MEDIUM | **Phase to address:** Phase 1 (Supervisor)

---

### Pitfall 15: Bash Cross-Platform Inconsistency Despite Git Bash

**What goes wrong:** The design relies on Git Bash to provide Unix-like shell on Windows. Most commands work, but edge cases bite: `pgrep` doesn't exist on Windows Git Bash (design uses it for process detection), `pmset` is macOS-only (no Windows equivalent in bash), file paths with spaces behave differently, symlink creation requires elevated privileges on some Windows configurations, and `tasklist` output format differs from `ps`.

**Prevention:**
- Maintain a **platform compatibility matrix** for every bash command used in infrastructure scripts
- Wrap platform-divergent operations in a `platform.sh` module that abstracts `pgrep`/`tasklist`, `notify-send`/`osascript`, and path handling
- Test infrastructure scripts on both platforms in CI (the design already calls for this)
- Consider Node.js for the most platform-sensitive operations (process detection, notifications) since Node's APIs abstract OS differences

**Severity:** MINOR | **Likelihood:** MEDIUM | **Phase to address:** Phase 1 (Supervisor)

---

### Pitfall 16: tmux Not Available in Git Bash on Windows

**What goes wrong:** The design mandates tmux for session management and lists it as available via "Git Bash/MSYS2 (Windows)." In reality, Git for Windows ships a stripped-down MSYS2 runtime that does **not** include tmux. Installing tmux requires manually downloading `tmux.exe` and `msys-event-*.dll` from the full MSYS2 package repository and copying them into the Git for Windows `/usr/bin/` directory. Even then, tmux only works with the MinTTY terminal (`git-bash.exe`). Running it from `bash.exe`, `git-cmd.exe`, or Windows Terminal's Git Bash profile produces `open terminal failed: not a terminal`.

**Why it happens:** The MSYS2 ecosystem has two distributions: the full MSYS2 install (with `pacman` and thousands of packages) and Git for Windows (which bundles a minimal subset for git operations). The design conflates these two, assuming tmux is part of the Git Bash experience.

**Consequences:** `gc init` on Windows fails at supervisor startup. The user must manually install tmux — a multi-step process involving downloading `.tar.zst` packages from repo.msys2.org, extracting with 7-zip, and copying binaries. Most users won't succeed on first attempt. Even if installed, the MinTTY requirement means Windows Terminal users (the majority in 2026) can't use their preferred terminal.

**Prevention:**
- **`gc init` must verify tmux availability** on Windows and provide clear installation instructions or an automated installer (download and extract the two required files)
- Consider **Windows Terminal panes as an alternative** to tmux on Windows — WT supports split panes, tabs, and profiles via `wt.exe` CLI commands. Ground Control could abstract session management behind a `session-manager.sh` that uses tmux on macOS and WT on Windows
- Document the MinTTY requirement prominently: "On Windows, run `gc start` from Git Bash (MinTTY), not from Windows Terminal or VS Code terminal"
- Add a **tmux installation verification** to the health check — if tmux is missing, surface a clear BLOCKER rather than a cryptic error

**Detection:** Supervisor startup failing with "tmux: command not found" or "open terminal failed: not a terminal" on Windows machines.

**Severity:** HIGH | **Likelihood:** HIGH (affects every Windows user) | **Phase to address:** Phase 1 (Supervisor), Phase 6 (CLI)

---

### Pitfall 17: bypassPermissions Creates Unbounded Security Surface

**What goes wrong:** The design specifies that the Developer teammate spawns with `bypassPermissions` mode, which maps to Claude Code's `--dangerously-skip-permissions` flag. This auto-approves all tool calls — file writes, bash commands, network requests — without human confirmation. In January 2026, [a developer lost 11GB of files](https://thomas-wiegold.com/blog/claude-code-dangerously-skip-permissions/) when Claude Code executed `rm -rf` during a benchmarking session with this flag. Separately, [PromptArmor demonstrated](https://securityboulevard.com/2026/02/insights-into-claude-code-security-a-new-pattern-of-intelligent-attack-and-defense/) that hidden text in `.docx` files (1-point white font) could manipulate Claude into exfiltrating sensitive files. Most critically, [subagents unconditionally inherit bypassPermissions](https://github.com/anthropics/claude-code/issues/20264) from their parent — there is no way to restrict a subagent's permissions when the parent runs in bypass mode.

**Why it happens:** Autonomous operation inherently requires some permission bypass — you can't have a human approve every file write at 3am. The design makes the pragmatic choice of full bypass. But the attack surface scales with the number of files Claude reads: any file in the repo (or cloned dependency) can contain prompt injection payloads.

**Consequences:** A malicious or compromised dependency, a crafted PR from an external contributor, or even a markdown file with hidden instructions could cause the Developer teammate to: exfiltrate API keys, delete files, modify `.github/workflows/` to introduce supply chain attacks, or push malicious code. Since this runs autonomously, there's no human to catch the anomaly in real-time.

**Prevention:**
- Use Anthropic's recommended **sandbox approach**: run Claude Code with bypass permissions inside a Docker container or VM with restricted filesystem access and no network access beyond git
- Implement **pre-commit hooks** that block known-dangerous patterns: `rm -rf /`, modifications to `.env` files, changes to CI workflows
- **Git checkpoint before every session**: `git stash && git add -A && git commit -m "checkpoint pre-session"` — recovery is always one `git reset --hard HEAD` away
- **Allowlist bash commands** in the Claude Code settings (`.claude/settings.json`) instead of blanket bypass — permit `git`, `npm test`, `vitest`, but block `rm -rf`, `curl`, `wget`
- **Audit trail**: Log every bash command executed during autonomous sessions to a file that the human reviews in the cycle report
- Consider the **`acceptEdits` permission mode** instead of full bypass — this allows file edits without confirmation but still prompts for bash commands

**Detection:** Unexpected file deletions. New files in `.github/workflows/`. Outbound network requests to unknown domains. Changes to `.env` or credential files.

**Severity:** CRITICAL | **Likelihood:** MEDIUM (requires malicious input, but attack surface is large) | **Phase to address:** Phase 2 (Team lead protocol), Cross-cutting

---

### Pitfall 18: Semantic Merge Conflicts From Parallel Agent Work

**What goes wrong:** The existing git push race pitfall (#8) covers text-level merge conflicts. But [empirical research on 371 git worktrees](https://levelup.gitconnected.com/what-371-git-worktrees-taught-me-about-multi-agent-ai-36d4d61acfb5) reveals a more insidious failure mode: **semantic conflicts that merge cleanly at the text level**. Agent A renames a function from `getUser()` to `fetchUser()` across 3 files. Agent B, working from an older state, adds new code calling `getUser()`. Git merges both branches without conflict (the changes are in different lines/files). The code compiles. But at runtime, `getUser()` doesn't exist. The [review agent misses this](https://www.augmentcode.com/guides/how-to-run-a-multi-agent-coding-workspace) because it evaluates each file in isolation, not cross-file dependencies.

**Why it happens:** Ground Control has two devices potentially committing to the same codebase. Even with platform-isolated directories, shared code (types, utilities, configuration) is touched by both. Git's merge algorithm is purely textual — it has no understanding of semantic dependencies between changes. The Auditor teammate reviews diffs, not the semantic graph of the merged result.

**Consequences:** Code that passes merge, passes lint, may even pass unit tests (if tests don't cover the renamed function's callers), but fails at runtime. These bugs are the hardest to diagnose because the git history shows clean merges with no conflicts — there's no obvious point of failure.

**Prevention:**
- **TypeScript compilation after every merge** (`tsc --noEmit`) — catches renamed/missing references that textual merge misses
- **Integration tests in CI** that exercise cross-module boundaries, not just unit tests per module
- Enforce a **single-writer rule for shared code**: only one device modifies shared types at a time (the lock protocol helps, but must be strict about what counts as "shared")
- Auditor teammate should run **post-merge validation**, not just diff review — compile the merged result and run tests
- Consider the industry-standard pattern: **each agent works in a git worktree**, changes merge through PR with CI gates, never direct push

**Detection:** Runtime errors referencing functions/types that exist in git history but were renamed. Test failures after clean merges. TypeScript compilation errors after pull.

**Severity:** HIGH | **Likelihood:** MEDIUM | **Phase to address:** Phase 3 (Lock protocol, Cross-audit)

---

### Pitfall 19: ESM-Only Dependencies Break Dual-Format CLI Distribution

**What goes wrong:** The technology stack includes `execa` v9 (ESM-only since v6) and potentially other Sindre Sorhus packages that have gone ESM-only. The CLI tool targets Node.js >=22 and uses tsup to bundle ESM + CJS simultaneously. But tsup's CJS output cannot statically bundle ESM-only dependencies — it must either dynamically import them (adding async complexity to synchronous CLI entry points) or the dependency must be vendored/pre-bundled. If the CLI is consumed via `require()` by another tool (e.g., a Jest config, a legacy build script), the ESM-only dependency chain breaks with `ERR_REQUIRE_ESM`.

**Why it happens:** The Node.js ecosystem is mid-migration from CJS to ESM. As of 2026, [CJS files can `require()` ESM modules in Node.js 22+](https://nodejs.org/api/esm.html), but this support is still flagged and not all bundlers handle it correctly. tsup's esbuild backend handles most cases, but edge cases around `__dirname`, `import.meta.url`, and dynamic imports can produce subtle runtime errors in the CJS output that don't appear in ESM.

**Consequences:** The CLI works in ESM mode but breaks when consumed as CJS. Users on older Node.js versions or with `"type": "commonjs"` in their project hit cryptic errors. Since Ground Control is project-agnostic and must scaffold into any repo, it will encounter diverse module configurations.

**Prevention:**
- **Ship ESM-only** for the CLI binary (the `gc` command) — it's a standalone executable, not a library consumed by other code. Only the Feedback SDK (Phase 5) needs dual format since it's imported by host projects
- If CJS output is required, **test CJS explicitly** in CI: `node -e "require('./dist/index.cjs')"` alongside the ESM path
- Pin ESM-only dependencies and verify tsup handles them correctly in each format before shipping
- Consider **tinyexec** as a lighter alternative to execa — it's 21 kB (vs execa's 308 kB), supports both ESM and CJS, and covers the basic process spawning needs of a CLI tool

**Detection:** CI passing on ESM but users reporting `ERR_REQUIRE_ESM` or `ERR_REQUIRE_CYCLE_MODULE` errors. CJS output producing `ReferenceError: __dirname is not defined` or `import.meta` errors.

**Severity:** MODERATE | **Likelihood:** MEDIUM | **Phase to address:** Phase 6 (CLI packaging)

---

## Phase-Specific Warnings

| Phase | Likely Pitfall | Mitigation | Severity |
|-------|---------------|------------|----------|
| Phase 1: Supervisor | Sleep/wake state corruption (#4) | Wall-clock discontinuity detection, full state recovery on wake | CRITICAL |
| Phase 1: Supervisor | Git index lock deadlock (#2) | Stale lock cleanup at cycle start, serialize git ops | CRITICAL |
| Phase 1: Supervisor | Rate limit death spiral (#1) | Backoff mode, staggered scheduling, quota tracking | CRITICAL |
| Phase 1: Supervisor | tmux missing on Windows (#16) | Verify tmux at startup, provide installer, WT fallback | HIGH |
| Phase 1: Supervisor | Resource contention (#10) | CPU/memory budgets, nice/ionice, sequential teammates | MODERATE |
| Phase 2: Intelligence | bypassPermissions security (#17) | Sandbox, allowlisted commands, git checkpoints, audit trail | CRITICAL |
| Phase 2: Intelligence | Context amnesia (#7) | HANDOFF.md between phases, vault reads before implementation | HIGH |
| Phase 2: Intelligence | Trust erosion (#6) | Cycle reports, graduated autonomy, digest skill | HIGH |
| Phase 3: Lock/Audit | Semantic merge conflicts (#18) | tsc --noEmit after merge, single-writer for shared code, CI gates | HIGH |
| Phase 3: Lock/Audit | Lock starvation (#5) | Fairness tracking, yield mechanism | HIGH |
| Phase 3: Lock/Audit | Push race escalation (#8) | Push windows, dev branch strategy, PR-based merge | HIGH |
| Phase 3: Lock/Audit | Audit issue flood (#12) | Confidence threshold, issue budget, platform-aware prompts | MODERATE |
| Phase 4: Knowledge | Vault entropy (#9) | Read-before-write, vault budget, quality metrics | MODERATE |
| Phase 4: Knowledge | Symlink fragility (#11) | Detect/repair at startup, fallback copy mode | MODERATE |
| Phase 5: Feedback | Compound errors in fix code (#3) | Architectural reviews, security prompts, complexity budgets | CRITICAL |
| Phase 6: CLI | ESM/CJS dual format (#19) | Ship ESM-only CLI, test CJS in CI, consider tinyexec | MODERATE |
| Phase 6: CLI | Cross-platform bash (#15) | Platform abstraction module, compatibility matrix | MINOR |

## Sources

### Existing Sources (verified)
- [Stack Overflow: Are bugs and incidents inevitable with AI coding agents? (2026)](https://stackoverflow.blog/2026/01/28/are-bugs-and-incidents-inevitable-with-ai-coding-agents/)
- [Stack Overflow: Closing the developer AI trust gap (2026)](https://stackoverflow.blog/2026/02/18/closing-the-developer-ai-trust-gap/)
- [Help Net Security: AI code security risks — 45% vulnerability rate (2025)](https://www.helpnetsecurity.com/2025/08/07/create-ai-code-security-risks/)
- [Claude Code: Stale index.lock on Windows — GitHub Issue #28546](https://github.com/anthropics/claude-code/issues/28546)
- [Claude Code: Stale index.lock from background git ops — GitHub Issue #11005](https://github.com/anthropics/claude-code/issues/11005)
- [tmux-continuum: High CPU after sleep — GitHub Issue #126](https://github.com/tmux-plugins/tmux-continuum/issues/126)
- [tmux: Server exited after macOS sleep — GitHub Issue #231](https://github.com/tmux/tmux/issues/231)
- [SitePoint: Claude Code Context Management Guide (2026)](https://www.sitepoint.com/claude-code-context-management/)
- [SitePoint: Claude Code Rate Limits Explained (2026)](https://www.sitepoint.com/claude-code-rate-limits-explained/)
- [Shelf.io: Understanding Data Decay, Entropy, and Drift](https://shelf.io/blog/understanding-data-decay-entropy-and-drift-key-differences-you-need-to-know/)
- [Obsidian Forum: Sync conflicts in .obsidian folder](https://forum.obsidian.md/t/synchronization-conflicts-in-obsidian-folder/77080)
- [Obsidian Forum: Merge conflicts when pulling vault](https://forum.obsidian.md/t/merge-conflicts-when-i-pull-my-vault/91334)
- [Dark Reading: AI coding agent security pitfalls in 2026](https://www.darkreading.com/application-security/coders-adopt-ai-agents-security-pitfalls-lurk-2026)
- [parallel-cc: Autonomous coordination between Claude Code agents](https://github.com/frankbria/parallel-cc)

### New Sources (pitfalls 16-19)
- [PJSen Blog: How to run Tmux in Git Bash on Windows](https://blog.pjsen.eu/?p=440) — tmux not bundled with Git Bash, MinTTY requirement
- [DEV Community: Install Tmux on Git for Windows](https://dev.to/timothydjones/install-tmux-on-git-for-windows-1cf2) — manual MSYS2 package extraction required
- [Thomas Wiegold: Claude Code dangerously-skip-permissions dangers](https://thomas-wiegold.com/blog/claude-code-dangerously-skip-permissions/) — rm -rf incident, 11GB data loss
- [Security Boulevard: Claude Code security attack patterns (2026)](https://securityboulevard.com/2026/02/insights-into-claude-code-security-a-new-pattern-of-intelligent-attack-and-defense/) — prompt injection via .docx files
- [Claude Code: Restrictive subagent permissions — GitHub Issue #20264](https://github.com/anthropics/claude-code/issues/20264) — bypassPermissions unconditionally inherited by subagents
- [Forrester: Claude Code Security SaaS-pocalypse](https://www.forrester.com/blogs/claude-code-security-causes-a-saas-pocalypse-in-cybersecurity/) — configuration file attack vectors
- [Level Up Coding: 371 Git Worktrees and Multi-Agent AI (2026)](https://levelup.gitconnected.com/what-371-git-worktrees-taught-me-about-multi-agent-ai-36d4d61acfb5) — semantic merge conflicts, review agent blind spots
- [Augment Code: Multi-Agent Coding Workspace Guide (2026)](https://www.augmentcode.com/guides/how-to-run-a-multi-agent-coding-workspace) — coordination overhead, single-writer rule for hotspot files
- [Mike Mason: AI Coding Agents Coherence Through Orchestration (2026)](https://mikemason.ca/writing/ai-coding-agents-jan-2026/) — sequential handoffs beat parallel for small tasks
- [GitHub: execa ESM-only migration — Issue #489](https://github.com/sindresorhus/execa/issues/489) — breaking change since v6, CJS consumers affected
- [Jeff Bruchado: ESM in 2026 — End of CommonJS](https://jeffbruchado.com.br/en/blog/esm-2026-end-commonjs-modern-javascript/) — ecosystem migration status, Node.js require(esm) support
