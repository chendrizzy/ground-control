# Feature Landscape

**Domain:** Autonomous multi-platform development orchestration
**Researched:** 2026-03-22
**Overall Confidence:** MEDIUM-HIGH

## Table Stakes

Features users expect from an autonomous development orchestration system. Missing = system feels incomplete or unsafe.

### Process Supervision

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| Session start/stop/restart | Every process manager (PM2, supervisord, Overmind) does this. Without it, no automation. | Low | Design covers this via supervisor.sh |
| Auto-restart on crash | PM2, systemd, supervisord all auto-restart. Users expect crashed sessions to recover. | Low | Design covers via health monitoring |
| Health check with timeout | PM2 uses heartbeat; supervisord uses process checks. Stuck sessions must be killed. | Low | Design covers: 30-min no-commit timeout |
| Structured logging | PM2 provides log management, rotation, viewing. Overmind gives per-process tmux tabs. Users need to know what happened. | Medium | **MISSING from design.** No log aggregation, rotation, or structured output format defined. Critical gap. |
| Graceful shutdown | Every supervisor supports SIGTERM → wait → SIGKILL. Claude Code sessions need clean exit paths. | Low | Partially covered — design says "exit cleanly" but no graceful shutdown protocol defined |
| Process status dashboard | PM2 has `pm2 status`, Overmind has `overmind status`. Users need a single command to see what's running. | Low | Design has `/gc:status` skill — covers this |

### Multi-Device Coordination

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| Conflict prevention | Any multi-developer system needs this. Git merge conflicts are the #1 pain point. | High | Design covers via shared code lock protocol |
| Automatic sync | GitOps principle: git as single source of truth, auto-sync at boundaries. | Medium | Design covers via sync.sh |
| State continuity across sessions | Per-phase session granularity requires explicit state handoff. Without it, context is lost. | Medium | Design covers via STATE.md |
| Device discovery | System must know who's participating. Without manifests, collaboration can't start. | Medium | Design covers via device manifest protocol |
| Branch strategy automation | Multi-device work needs branch management. Manual branch juggling defeats the purpose. | Medium | Design covers: dev/{platform} branches, PR creation |

### Safety & Human Override

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| Human activity detection | Autonomous systems MUST yield to humans. Every agent framework emphasizes human-in-the-loop. | Medium | Design covers: 3-layer detection (lock, git, process) |
| Pause/resume controls | Users must be able to stop the system instantly. Non-negotiable for trust. | Low | Design covers: `/gc:pause`, `/gc:resume`, `.human-active` lock |
| Rollback / undo capability | Claude Code has `/rewind`. Windsurf uses checkpoint branches. Users expect "undo what the agent did." | Medium | **MISSING from design.** No rollback protocol. If a session produces bad code, there's no automated revert path beyond manual `git reset`. Need pre-session checkpoint commits or tags. |
| Blast radius limits | 2026 agent safety best practice: restrict what agents can touch. Scope boundaries prevent cascading damage. | Medium | Partially covered — platform isolation + shared code lock. But no file-count limits, no diff-size guards, no "too many changes" circuit breaker. |
| Resource consumption guards | Disk space, git history bloat, runaway commits. PM2 monitors memory; agents need equivalent. | Low | Partially covered — disk space check exists. Missing: commit frequency limits, branch count limits, total change size per cycle. |

### CLI & Developer Experience

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| One-command setup | `gc init` with auto-detection. Every modern CLI tool (create-react-app, cargo init, gh repo create) does this. | Medium | Design covers via `gc init` with 3 required inputs |
| Configuration file | Central config that controls all behavior. Standard practice. | Low | Design covers: gc.config.json |
| Status visibility | Users need to see what's happening without digging through logs. | Low | Design covers: `/gc:status` |
| Dry-run mode | Users want to see what WOULD happen before it does. Terraform has `plan`, k8s has `--dry-run`. | Medium | **MISSING from design.** No way to preview what a cycle will do without actually running it. Important for building trust with new users. |

### Feedback & Issue Handling

| Feature | Why Expected | Complexity | Notes |
|---------|--------------|------------|-------|
| Issue intake | Any production system needs bug reporting. GitHub Issues is the standard free-tier solution. | Low | Design covers: GitHub Issues + templates |
| Severity classification | Triage is expected. Without priority, everything is urgent or nothing is. | Low | Design covers: P0-P3 severity labels |
| Auto-acknowledgment | Users expect confirmation their report was received. Standard in ticketing systems. | Low | Design covers: auto-ack comment on new issues |

## Differentiators

Features that set Ground Control apart. Not expected by default, but create significant value.

### Intelligence Layer (Core Differentiators)

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| Team lead protocol with specialized teammates | No other tool spawns Developer/Auditor/Researcher as a coordinated team. Agent Teams exists but has no role specialization protocol. | High | Design covers this well. Key differentiator. |
| Cross-platform auditing | Auditor teammate reviewing the OTHER platform's code is genuinely novel. Catches platform-specific bugs before they ship. | High | Design covers. Unique to Ground Control's multi-device model. |
| Per-phase session granularity | Prevents context bloat by design. Most agent orchestrators let sessions run indefinitely and degrade. GSD integration makes this structured. | Medium | Design covers. Clean session boundaries with STATE.md continuity. |
| Automatic conflict resolution via Claude | Instead of failing on merge conflicts (like every CI system), delegating to Claude for intelligent resolution is a genuine leap. | Medium | Design covers. Most systems just fail and notify. |

### Knowledge Layer (Differentiators)

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| Self-optimizing knowledge vault | Entries have lifecycles (active → validated → flagged → archived). Knowledge doesn't just accumulate — it self-curates. | High | Design covers. Novel approach — most knowledge bases are append-only. |
| Pattern extraction from dev activity | Researcher teammate analyzes commits and audit findings to extract reusable patterns. Learning from your own codebase. | High | Design covers. Genuinely differentiating — automated organizational learning. |
| Cross-platform pattern sharing | Patterns discovered on one platform automatically available to the other. Knowledge transfer without human intervention. | Medium | Design covers via shared .knowledge/ in git. |

### Operational Differentiators

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| Git-only coordination (no server) | Zero infrastructure beyond git. No Redis, no database, no message queue. Lock files + manifests + git push. $0 operational cost. | Medium | Design covers. Major simplicity advantage over alternatives that need infrastructure. |
| Human activity state machine | Not just "pause when human detected" but a proper state machine with cooldown, multi-signal detection, and stale safety. More sophisticated than any comparable tool. | Medium | Design covers well. |
| Design-system inheritance (feedback SDK) | Widget auto-detects host app's CSS variables. Zero-config visual integration is rare — most SDKs require explicit theming. | High | Design covers. Genuine DX improvement for host projects. |
| Operational mode transitions | Solo → Pending Partner → Collaborative with automatic detection. System gracefully handles any number of devices joining/leaving. | Medium | Design covers. Elegant degradation pattern. |

### Features to Add (Not in Design)

| Feature | Value Proposition | Complexity | Notes |
|---------|-------------------|------------|-------|
| Session activity log / audit trail | "What happened while I was away?" — human-readable summary of all actions taken during autonomous operation. Research shows observability is non-negotiable for production agent systems. | Medium | **MISSING.** Users return to find commits but no narrative. Need a cycle-level activity log: what was attempted, what succeeded, what failed, what was deferred. |
| Pre-session checkpoint tags | Git tags before each session starts. Enables instant rollback to pre-session state. Claude Code's `/rewind` only works within a session. | Low | **MISSING.** Simple to implement, high safety value. `gc-checkpoint/{platform}/{timestamp}` tags. |
| Cycle metrics / health scoring | Track: commits per cycle, issues resolved per week, knowledge entries created, audit findings. Enable trend analysis. | Medium | **MISSING.** Codeman-style health scoring (0-100) would give users confidence the system is productive. |
| Progressive disclosure in config | Start with minimal config (3 inputs), reveal advanced options as user gains confidence. Don't overwhelm on first `gc init`. | Low | **MISSING.** gc.config.json is flat — all options visible. Should generate minimal config, with comments pointing to advanced options. |
| Notification preferences | Desktop notifications exist in design but no granularity. Users want to silence non-critical notifications without losing critical ones. | Low | Design has `notifications` config block — partially covers this. Could be more granular (notification levels, quiet hours). |

## Anti-Features

Features to explicitly NOT build. Building these would add complexity without proportional value, violate constraints, or create maintenance burden.

| Anti-Feature | Why Avoid | What to Do Instead |
|--------------|-----------|-------------------|
| Web dashboard / GUI | Violates $0 constraint (needs hosting), adds massive surface area, tmux + CLI is sufficient for the target user (developers). | CLI status commands + structured log files. Obsidian vault provides visual browsing for knowledge. |
| Real-time device-to-device communication | Violates git-only constraint. WebSocket/P2P adds infrastructure, complexity, failure modes. Git sync at cycle boundaries is sufficient. | Git push/pull at cycle boundaries. Lock files for coordination. Manifests for discovery. |
| Custom CI/CD system | GitHub Actions is free, battle-tested, and already handles platform-aware validation. Building a custom CI adds no value. | Generate `.github/workflows/ci.yml` templates during `gc init`. Leverage existing CI. |
| NPM/crate registry publishing (v1) | Premature optimization. SDK packages work as local imports. Publishing adds registry accounts, versioning policy, release automation. | Local file-based imports. Defer publishing to post-v1 when there's actual demand. |
| Obsidian auto-install | Installing software on user's machine without explicit consent is hostile. Different package managers per OS. | Generate vault structure. Document how to install Obsidian. Offer `gc vault --link` for symlink setup. |
| Plugin/extension system | Premature abstraction. The system isn't stable enough for a plugin API. Plugins lock you into interface contracts. | Direct code modification. Skills package covers the extensibility need for now. |
| Multi-repo / monorepo support (v1) | Dramatically increases complexity (cross-repo sync, multiple lock files, dependency graphs). One repo is hard enough. | Single repo focus. Document the constraint. Revisit post-v1 based on real user demand. |
| Automatic PR merge | Merging without human review is a trust violation. Even with passing CI, humans should approve merges to master. | Create PRs automatically. Notify human. Human merges. |
| Token/cost tracking | Claude Code Max is unlimited. Tracking tokens adds complexity for a metric that doesn't affect cost. | Track cycle-level metrics (commits, issues, phases) instead. These measure productivity, not consumption. |
| Conflict-free CRDT-style sync | Massively over-engineered for the use case. Git handles text merge. Claude handles conflicts. CRDTs solve a different problem (real-time collaboration). | Git merge + Claude conflict resolution. Simple, proven, sufficient. |

## Feature Dependencies

```
gc init (CLI scaffolding)
  └── gc.config.json (configuration)
       ├── supervisor.sh (process supervision)
       │    ├── sync.sh (git sync)
       │    ├── human-detect (human activity detection)
       │    │    └── state machine (AUTONOMOUS → HUMAN ACTIVE → COOLDOWN)
       │    ├── health monitoring (timeout, disk, push retries)
       │    └── session launch (Claude Code team lead)
       │         ├── Developer teammate
       │         │    └── shared code lock (collaborative mode only)
       │         ├── Auditor teammate (collaborative mode only)
       │         │    └── GitHub Issues via gh CLI
       │         └── Researcher teammate
       │              └── .knowledge/ vault
       │                   └── Obsidian symlink (optional)
       │
       ├── device manifest protocol
       │    └── operational mode detection (Solo/Pending/Collaborative)
       │         └── lock protocol activation
       │
       └── feedback SDK (depends on host project existing)
            ├── in-app widget (design-system inheritance)
            ├── crash handler
            └── GitHub Issue creation → triage pipeline
```

### Critical Path

1. **supervisor.sh + sync.sh + human-detect** — Foundation. Nothing works without process management.
2. **Team lead protocol + Developer teammate** — Core value. Autonomous development requires this.
3. **Lock protocol + Auditor** — Collaborative mode. Unlocks the multi-device promise.
4. **Knowledge vault + Researcher** — Long-term value accumulation. Can operate in solo mode.
5. **Feedback SDK + triage** — Production readiness. Requires a deployed host app to be useful.
6. **CLI scaffolding** — Packaging. Makes the whole system importable to new projects.

### Dependency Notes

- Auditor and lock protocol only activate in Collaborative mode — they're no-ops in Solo.
- Knowledge vault is useful even in Solo mode (single device learning from itself).
- Feedback SDK is decoupled — it creates GitHub Issues that the triage system processes. Can be developed independently.
- `gc init` is last because it scaffolds everything above. Building it before the components exist means scaffolding a moving target.

## MVP Recommendation

Prioritize for v1:

1. **Supervisor + sync + human detection** (table stakes — system can't run without it)
2. **Team lead + Developer teammate** (core value — autonomous development)
3. **Structured logging + activity log** (table stakes gap — users must know what happened)
4. **Pre-session checkpoint tags** (safety gap — rollback capability is non-negotiable)
5. **Lock protocol + Auditor** (differentiator — multi-device coordination)
6. **Knowledge vault + Researcher** (differentiator — learning system)
7. **`/gc:status` with cycle metrics** (DX — visibility into system health)

Defer to post-v1:
- **Feedback SDK**: Requires a deployed host app. Useful but not needed for core orchestration.
- **Obsidian symlink automation**: Nice-to-have. Vault works without Obsidian.
- **Dry-run mode**: Important for trust but can be added after core stability is proven.
- **CLI packaging (`gc init`)**: Build components first, package them last.

## Sources

- [PM2 vs Supervisord comparison](https://stackshare.io/stackups/pm2-vs-supervisord)
- [Overmind — Process manager for Procfile-based applications and tmux](https://github.com/DarthSim/overmind)
- [Codeman — Manage Claude Code in tmux with WebUI](https://github.com/Ark0N/Codeman)
- [agtx — Multi-session AI coding terminal manager](https://github.com/fynnfluegge/agtx)
- [Claude Code Agent Teams documentation](https://code.claude.com/docs/en/agent-teams)
- [Safe ways to let your coding agent work autonomously](https://ericmjl.github.io/blog/2025/11/8/safe-ways-to-let-your-coding-agent-work-autonomously/)
- [Coding Agents in Production: A 14-Day Incident-Safe Runbook](https://blog.hireninja.com/2025/12/08/coding-agents-in-production-a-14-day-incident-safe-runbook-for-2026/)
- [AI Agent Guardrails: Production Guide for 2026](https://authoritypartners.com/insights/ai-agent-guardrails-production-guide-for-2026/)
- [AI Agent Monitoring and Observability: Production Best Practices](https://www.ai-agentsplus.com/blog/ai-agent-monitoring-observability-2026)
- [Martin Kleppmann — How to do distributed locking](https://martin.kleppmann.com/2016/02/08/how-to-do-distributed-locking.html)
- [Knowledge Management for Software Developers](https://www.alexhyett.com/knowledge-management/)
- [Top Knowledge Management System Features in 2026](https://context-clue.com/blog/top-10-knowledge-management-system-features-in-2026/)
- [Best Developer Experience Tools for 2026](https://sourcegraph.com/blog/best-developer-experience-tools-for-2026)
- [GitOps and Modern DevOps Complete Guide 2026](https://calmops.com/programming/gitops-modern-devops-complete-guide-2026/)
