# Phase 5: Feedback, Validation & Issue Resolution - Research

**Researched:** 2026-03-23
**Domain:** GitHub Issue templates, Feedback SDK, T2 autonomous validation, T4 UAT queue
**Confidence:** HIGH

## Summary

Phase 5 builds four interconnected subsystems: (1) GitHub Issue templates with autonomous triage via `gh` CLI, (2) a vanilla TypeScript Feedback SDK (`@ground-control/feedback`) with design-system inheritance via CSS custom properties, (3) a T2 autonomous validation framework using Playwright headless + pixelmatch pixel-diff + Claude multimodal screenshot analysis, and (4) a T4 human-gated UAT queue with JSON file management and desktop notifications.

The existing codebase provides strong integration points: `config.sh` with `gc_log` and `gc_load_config`, `notify.sh` with `gc_notify` for desktop notifications, `team-lead.sh` for session orchestration, and existing skills (`/gc:triage`, `/gc:verify`) that are already defined but need wiring to actual implementation scripts. The gc-config `schema.ts` needs extending with `FeedbackConfigSchema` and `ValidationConfigSchema`. New bash modules (`triage.sh`, `uat-queue.sh`, `validation.sh`) follow the established module pattern of sourcing `config.sh`.

**Primary recommendation:** Structure implementation as four largely independent streams -- GitHub Issue infrastructure (templates + triage), Feedback SDK (standalone package), T2 validation framework (Playwright + pixelmatch + Claude multimodal), and T4 UAT queue -- with a final integration plan wiring them together through the team lead and supervisor.

<user_constraints>
## User Constraints (from CONTEXT.md)

### Locked Decisions
- **D-01:** Issue templates stored in `.github/ISSUE_TEMPLATE/` -- structured bug report with OS, version, platform, component, repro steps fields
- **D-02:** Autonomous triage implemented in `.ground-control/scripts/triage.sh` -- reads untagged issues via `gh issue list`, uses Claude to classify, applies labels via `gh issue edit`
- **D-03:** Triage posts auto-acknowledgment comment via `gh issue comment` confirming receipt and classification
- **D-04:** P0 issues interrupt development -- team lead checks issues before phase work (already in LEAD-02/D-06 from Phase 2)
- **D-05:** P1 issues queued ahead of feature work -- team lead processes within 3 cycles
- **D-06:** `@ground-control/feedback` is a vanilla TypeScript/JavaScript package -- no React/Svelte/Vue dependency, must work in any frontend
- **D-07:** SDK renders a feedback widget that reads host app's CSS custom properties (`--primary-color`, `--font-family`, etc.) for design-system inheritance
- **D-08:** Fallback chain: CSS custom properties -> computed style detection (light/dark mode) -> OS-native styling defaults
- **D-09:** Headless mode -- submission API only, no UI (host project builds its own feedback UI)
- **D-10:** SDK uses native `fetch()` (Node 22+) to create GitHub Issues -- no axios/got dependency, $0 cost
- **D-11:** Crash report handler captures stack trace + context (browser info, URL, timestamp) and auto-creates GitHub Issue
- **D-12:** T2a behavioral tests use Playwright driving running app headlessly -- assert DOM state after interactions
- **D-13:** T2b visual regression: screenshot capture -> pixel-diff against baselines in `.ground-control/visual-baselines/{platform}/` -> flag if >2% pixels differ
- **D-14:** T2b Claude multimodal analysis: supervisor's Claude session reads flagged screenshots, evaluates layout/readability/overlaps with structured pass/fail
- **D-15:** T2c interaction flows: multi-step scripted user journeys with DOM + screenshot + timing assertions at each step
- **D-16:** Visual baselines are platform-specific -- stored per-platform, compared only within same platform
- **D-17:** T2 framework is project-agnostic -- `gc init --tests` (Phase 6) generates starter suite with auto-detection
- **D-18:** UAT items collected in `.ground-control/uat-queue.json` -- array of items with description, source, created timestamp, status
- **D-19:** Development NOT blocked by UAT queue -- items accumulate asynchronously
- **D-20:** Desktop notification when queue reaches configurable threshold (default: 5 items)
- **D-21:** `/gc:verify` skill (already created in Phase 2) walks through items interactively -- presents each, records pass/fail
- **D-22:** Failed UAT items auto-create GitHub Issues with structured labels
- **D-23:** Full cycle: reproduce -> diagnose -> fix -> test -> close -> learn (pattern captured in vault via Researcher)
- **D-24:** Resolution flow orchestrated by Developer teammate -- issue context provided in prompt
- **D-25:** T2b screenshots from both platforms compared for design principle cohesion -- layout structure, spacing ratios, color palette, typography hierarchy
- **D-26:** Allowances for platform-native rendering differences -- system chrome, font rendering, scrollbars

### Claude's Discretion
- Playwright test structure and assertion patterns
- Visual diff algorithm details (pixel comparison threshold tuning)
- Claude multimodal prompt for screenshot analysis
- Crash report format and context capture details
- SDK widget DOM structure and CSS class naming

### Deferred Ideas (OUT OF SCOPE)
- `gc init` scaffolding with test generation -- Phase 6
- npm-published `@ground-control/feedback` package -- v2 (FEED-11)
- Crate-published Rust crash handler -- v2 (FEED-12)
- Error telemetry with threshold-based auto-issue creation -- v2 (FEED-13)
</user_constraints>

<phase_requirements>
## Phase Requirements

| ID | Description | Research Support |
|----|-------------|------------------|
| FEED-01 | GitHub Issue templates for structured bug reports | GitHub Issue Forms YAML syntax with body types (textarea, input, dropdown, checkboxes); `.github/ISSUE_TEMPLATE/` directory with `.yml` extension |
| FEED-02 | Autonomous triage applies severity/platform/component labels | `gh issue list --json --jq` filtering for untriaged issues; `gh issue edit --add-label` for classification |
| FEED-03 | Triage posts auto-acknowledgment comment | `gh issue comment` with structured receipt message |
| FEED-04 | P0 issues interrupt development | Team lead prompt already checks issues (LEAD-02); triage.sh sets labels that team-lead.sh reads |
| FEED-05 | P1 issues queued ahead of feature work | Priority routing logic in team-lead.sh build_team_lead_prompt |
| FEED-06 | Resolution flow: reproduce -> diagnose -> fix -> test -> close -> learn | Orchestrated by Developer teammate; vault pattern capture via Researcher |
| FEED-07 | Feedback SDK with design-system inheritance | CSS custom properties pierce shadow DOM; getComputedStyle fallback; vanilla TS widget with tsup build |
| FEED-08 | SDK fallback: CSS props -> computed style -> OS-native | `getComputedStyle(document.documentElement).getPropertyValue()` for detection; `prefers-color-scheme` media query |
| FEED-09 | SDK headless mode -- submission API only | Export `submitFeedback()` function separately from widget; tree-shakeable entry points |
| FEED-10 | Crash report handler with auto-issue creation | `window.onerror` + `window.onunhandledrejection`; GitHub REST API via native `fetch()` |
| VALI-01 | T2a behavioral tests via Playwright headless | Playwright `@playwright/test` v1.58.2; headless Chromium; DOM assertions |
| VALI-02 | T2b visual regression with pixel-diff | pixelmatch v7.1.0 + pngjs v7.0.0; platform-specific baselines in `.ground-control/visual-baselines/{platform}/` |
| VALI-03 | T2b Claude multimodal screenshot analysis | `claude -p` with image path; structured JSON pass/fail prompt |
| VALI-04 | T2c interaction flow testing | Multi-step Playwright test sequences with screenshot + DOM + timing at each step |
| VALI-05 | T4 UAT queue in `.ground-control/uat-queue.json` | JSON array with Zod schema validation; append-only during dev, interactive during verify |
| VALI-06 | T4 desktop notification at threshold | `gc_notify WARN` from uat-queue.sh when count >= threshold |
| VALI-07 | T4 failed UAT items auto-create GitHub Issues | `gh issue create` with structured labels from uat-queue.sh |
| VALI-09 | Cross-platform visual comparison | Side-by-side Claude multimodal analysis of Windows vs macOS screenshots with platform-native allowances |
</phase_requirements>

## Standard Stack

### Core (Phase-Specific Additions)

| Library | Version | Purpose | Why Standard |
|---------|---------|---------|--------------|
| @playwright/test | ^1.58.2 | T2a/T2c behavioral + interaction flow testing | Industry standard for browser automation. Built-in screenshot, DOM assertion, headless mode. Used by Playwright's own visual comparison. |
| pixelmatch | ^7.1.0 | T2b pixel-level image comparison | ~150 lines, zero dependencies, works on raw typed arrays. Used internally by Playwright. Standard for visual regression. |
| pngjs | ^7.0.0 | PNG read/write for pixelmatch integration | Pure JS PNG encoder/decoder. Required to load screenshots into pixelmatch-compatible buffers. |
| tsup | ^8.5.0 | Bundle Feedback SDK | Already in project. Handles multiple entry points (widget + headless) with ESM+CJS output. |

### Supporting

| Library | Version | Purpose | When to Use |
|---------|---------|---------|-------------|
| zod | ^3.24.0 | Schema validation for UAT queue, feedback config, validation config | Already in project. Extend gc-config/schema.ts with new section schemas. |
| node-notifier | ^10.0.1 | Desktop notifications for UAT threshold | Already planned in stack. Used by notify.sh via gc_notify. |

### Alternatives Considered

| Instead of | Could Use | Tradeoff |
|------------|-----------|----------|
| pixelmatch standalone | Playwright built-in toHaveScreenshot | Playwright's built-in uses pixelmatch internally but requires Playwright test runner context. Standalone pixelmatch gives more control for custom baseline paths and threshold tuning in the validation.sh orchestrator. |
| pixelmatch | pixel-buffer-diff (Pbd) | 8-10x faster, shows added/removed pixels. But much smaller ecosystem, fewer dependents. pixelmatch is battle-tested and what Playwright uses internally. |
| pngjs | sharp | sharp v0.34.5 is faster (native libvips) but adds a large native dependency. pngjs is pure JS, zero native deps, sufficient for screenshot comparison at our scale. |
| Shadow DOM widget | Plain DOM widget | Shadow DOM provides style encapsulation but CSS custom properties already pierce it. Plain DOM is simpler and avoids shadow DOM complexity for a feedback widget. Use plain DOM with scoped CSS class prefix (`gc-feedback-*`). |

**Installation (new dependencies for this phase):**
```bash
npm install --save-dev @playwright/test pixelmatch pngjs
npx playwright install chromium
```

Note: pixelmatch and pngjs are dev dependencies used by the validation framework, not shipped with the CLI. The Feedback SDK has zero additional runtime dependencies (uses native `fetch()`).

## Architecture Patterns

### Recommended Project Structure (New Files)

```
.github/
  ISSUE_TEMPLATE/
    bug-report.yml           # FEED-01: structured bug report form
    config.yml               # Template chooser config
.ground-control/
  scripts/
    triage.sh                # FEED-02/03: autonomous triage module
    uat-queue.sh             # VALI-05/06/07: UAT queue management
    validation.sh            # VALI-01-04: T2 validation orchestrator
  visual-baselines/
    {platform}/              # VALI-02: platform-specific screenshot baselines
  uat-queue.json             # VALI-05: UAT queue data file
  gc-config/
    schema.ts                # EXTEND: add FeedbackConfigSchema, ValidationConfigSchema
packages/
  feedback/
    src/
      index.ts               # SDK main entry (widget + headless)
      widget.ts              # FEED-07: feedback widget with CSS inheritance
      headless.ts            # FEED-09: submission API only
      crash-handler.ts       # FEED-10: crash report handler
      styles.ts              # FEED-08: style detection + fallback chain
      types.ts               # Shared types
    tsup.config.ts           # SDK-specific build config
    package.json             # @ground-control/feedback
    tests/
      widget.test.ts         # Unit tests for SDK
tests/
  unit/
    triage.test.ts           # Triage logic tests
    uat-queue.test.ts        # UAT queue schema + operations tests
    feedback-config.test.ts  # Config schema tests
  integration/
    test-triage.sh           # Triage integration test
    test-uat-queue.sh        # UAT queue integration test
    test-validation.sh       # Validation framework integration test
```

### Pattern 1: GitHub Issue Form Template (YAML)

**What:** Structured bug report form using GitHub Issue Forms syntax
**When to use:** FEED-01 -- `.github/ISSUE_TEMPLATE/bug-report.yml`

```yaml
name: Bug Report
description: Report a bug in a Ground Control-managed project
title: "[Bug]: "
labels: ["bug", "triage"]
body:
  - type: markdown
    attributes:
      value: |
        Thanks for reporting a bug. Please fill in the details below.
  - type: input
    id: os
    attributes:
      label: Operating System
      description: "e.g., Windows 11, macOS 14.2"
      placeholder: "Windows 11 Pro 10.0.26200"
    validations:
      required: true
  - type: input
    id: version
    attributes:
      label: Application Version
      placeholder: "0.1.0"
    validations:
      required: true
  - type: dropdown
    id: platform
    attributes:
      label: Platform
      options:
        - Windows
        - macOS
        - Linux
        - Unknown
    validations:
      required: true
  - type: input
    id: component
    attributes:
      label: Component
      description: "Which part of the system? (e.g., supervisor, sync, feedback, vault)"
      placeholder: "supervisor"
  - type: textarea
    id: repro-steps
    attributes:
      label: Steps to Reproduce
      description: "Step-by-step instructions to reproduce the bug"
      placeholder: |
        1. Run `gc start`
        2. Wait for cycle to complete
        3. Observe error in log
    validations:
      required: true
  - type: textarea
    id: expected
    attributes:
      label: Expected Behavior
    validations:
      required: true
  - type: textarea
    id: actual
    attributes:
      label: Actual Behavior
    validations:
      required: true
  - type: textarea
    id: logs
    attributes:
      label: Relevant Logs
      render: shell
```

### Pattern 2: Triage Script Module (Bash)

**What:** Autonomous triage following the established bash module pattern
**When to use:** FEED-02/03 -- `.ground-control/scripts/triage.sh`

```bash
#!/usr/bin/env bash
# triage.sh -- Autonomous issue triage via gh CLI + Claude classification
# Sources config.sh for gc_log, gc_load_config, gc_notify

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/config.sh"

# List untriaged issues (no severity label)
gc_list_untriaged() {
  gh issue list --state open --json number,title,body,labels \
    --jq '[.[] | select(.labels | map(.name) |
    all(startswith("severity:") | not))]'
}

# Apply triage labels to an issue
gc_triage_issue() {
  local issue_number="$1"
  local severity="$2"
  local component="$3"
  local platform_label="$4"

  gh issue edit "$issue_number" \
    --add-label "severity:$severity" \
    --add-label "component:$component" \
    --add-label "platform:$platform_label"

  # Post acknowledgment comment (FEED-03)
  gh issue comment "$issue_number" \
    --body "Triaged: severity $severity, component $component. This issue has been classified and will be addressed based on priority."

  gc_log INFO "triage" "Issue #$issue_number triaged: $severity, $component, $platform_label"
}
```

### Pattern 3: Feedback SDK with Design-System Inheritance

**What:** Vanilla TS widget that reads host app CSS custom properties
**When to use:** FEED-07/08 -- `packages/feedback/src/styles.ts`

```typescript
// styles.ts -- Design-system inheritance via CSS custom properties

export interface FeedbackTheme {
  primaryColor: string;
  fontFamily: string;
  borderRadius: string;
  backgroundColor: string;
  textColor: string;
  colorScheme: 'light' | 'dark';
}

/**
 * Detect theme from host application.
 * Fallback chain: CSS custom properties -> computed style -> OS defaults
 */
export function detectTheme(): FeedbackTheme {
  const root = document.documentElement;
  const computed = getComputedStyle(root);

  // Layer 1: CSS custom properties from host app
  const primaryColor = computed.getPropertyValue('--primary-color').trim()
    || computed.getPropertyValue('--gc-primary-color').trim();
  const fontFamily = computed.getPropertyValue('--font-family').trim()
    || computed.getPropertyValue('--gc-font-family').trim();
  const borderRadius = computed.getPropertyValue('--border-radius').trim()
    || computed.getPropertyValue('--gc-border-radius').trim();

  // Layer 2: Computed style detection (light/dark mode)
  const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
  const bodyBg = computed.getPropertyValue('background-color').trim();
  const isDark = prefersDark || isColorDark(bodyBg);

  // Layer 3: OS-native defaults
  return {
    primaryColor: primaryColor || (isDark ? '#6b9fff' : '#0066cc'),
    fontFamily: fontFamily || 'system-ui, -apple-system, sans-serif',
    borderRadius: borderRadius || '8px',
    backgroundColor: isDark ? '#1e1e2e' : '#ffffff',
    textColor: isDark ? '#e0e0e0' : '#1a1a1a',
    colorScheme: isDark ? 'dark' : 'light',
  };
}

function isColorDark(color: string): boolean {
  // Parse rgb/rgba and check luminance
  const match = color.match(/\d+/g);
  if (!match || match.length < 3) return false;
  const [r, g, b] = match.map(Number);
  const luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255;
  return luminance < 0.5;
}
```

### Pattern 4: Visual Regression with pixelmatch

**What:** Standalone pixel-diff comparison for T2b validation
**When to use:** VALI-02 -- validation.sh calls this via Node.js

```typescript
// visual-diff.ts -- Pixel comparison for T2b visual regression
import { readFileSync, writeFileSync, mkdirSync } from 'fs';
import { PNG } from 'pngjs';
import pixelmatch from 'pixelmatch';

export interface DiffResult {
  totalPixels: number;
  diffPixels: number;
  diffRatio: number;
  passed: boolean;
  diffImagePath: string | null;
}

export function compareScreenshots(
  actualPath: string,
  baselinePath: string,
  diffOutputPath: string,
  threshold: number = 0.02, // 2% default per D-13
): DiffResult {
  const actual = PNG.sync.read(readFileSync(actualPath));
  const baseline = PNG.sync.read(readFileSync(baselinePath));

  const { width, height } = actual;
  const diff = new PNG({ width, height });

  const diffPixels = pixelmatch(
    actual.data, baseline.data, diff.data,
    width, height,
    { threshold: 0.1, includeAA: false }
  );

  const totalPixels = width * height;
  const diffRatio = diffPixels / totalPixels;
  const passed = diffRatio <= threshold;

  if (!passed) {
    mkdirSync(require('path').dirname(diffOutputPath), { recursive: true });
    writeFileSync(diffOutputPath, PNG.sync.write(diff));
  }

  return {
    totalPixels,
    diffPixels,
    diffRatio,
    passed,
    diffImagePath: passed ? null : diffOutputPath,
  };
}
```

### Pattern 5: Claude Multimodal Screenshot Analysis Prompt

**What:** Structured prompt for Claude to analyze flagged screenshots
**When to use:** VALI-03 -- called by validation.sh when pixel-diff flags a change

```
Analyze this UI screenshot for visual quality issues.

Evaluate each criterion and respond with ONLY a JSON object:

{
  "layout": { "pass": true/false, "detail": "..." },
  "readability": { "pass": true/false, "detail": "..." },
  "overlaps": { "pass": true/false, "detail": "..." },
  "alignment": { "pass": true/false, "detail": "..." },
  "color_contrast": { "pass": true/false, "detail": "..." },
  "overall": { "pass": true/false, "summary": "..." }
}

Criteria:
- layout: Elements arranged in logical groups, no broken grid
- readability: All text readable against its background
- overlaps: No unintentional element overlap or clipping
- alignment: Consistent margins, padding, and alignment
- color_contrast: Sufficient contrast for accessibility

Be strict on overlaps and readability. Be lenient on minor alignment differences.
```

### Pattern 6: UAT Queue JSON Schema

**What:** Zod schema for UAT queue items
**When to use:** VALI-05 -- added to gc-config/schema.ts

```typescript
export const UatItemSchema = z.object({
  id: z.string().min(1),
  description: z.string().min(1),
  type: z.enum(['functional', 'visual', 'interaction', 'integration']),
  source: z.string(), // e.g., "phase-5-plan-02", "validation-t2b"
  platform: z.enum(['windows', 'macos', 'linux', 'all']),
  created: z.string().datetime(),
  status: z.enum(['pending', 'passed', 'failed']).default('pending'),
  failureReason: z.string().optional(),
  issueNumber: z.number().optional(), // GitHub issue # if created
});

export type UatItem = z.infer<typeof UatItemSchema>;

export const UatQueueSchema = z.array(UatItemSchema);
```

### Pattern 7: GitHub REST API Issue Creation (Feedback SDK)

**What:** Native fetch-based GitHub Issue creation for the Feedback SDK
**When to use:** FEED-10 -- crash handler auto-creates issues

```typescript
// github.ts -- Issue creation via native fetch()
export interface IssuePayload {
  title: string;
  body: string;
  labels?: string[];
}

export async function createGitHubIssue(
  repo: string,   // "owner/repo"
  token: string,
  payload: IssuePayload,
): Promise<{ number: number; url: string }> {
  const response = await fetch(
    `https://api.github.com/repos/${repo}/issues`,
    {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${token}`,
        'Content-Type': 'application/json',
        'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28',
      },
      body: JSON.stringify({
        title: payload.title,
        body: payload.body,
        labels: payload.labels ?? [],
      }),
    },
  );

  if (!response.ok) {
    throw new Error(`GitHub API error: ${response.status} ${response.statusText}`);
  }

  const data = await response.json();
  return { number: data.number, url: data.html_url };
}
```

### Anti-Patterns to Avoid

- **Framework-dependent SDK:** The Feedback SDK must be vanilla TS -- no React/Vue/Svelte imports. It must work in any frontend by injecting plain DOM elements.
- **Blocking on UAT:** Development must never wait for human UAT review. The queue is append-only during autonomous cycles; humans review asynchronously.
- **Cross-platform baseline comparison:** Never compare Windows screenshots against macOS baselines. Platform-native rendering differences (system chrome, fonts, scrollbars) make cross-platform pixel-diff meaningless. Only compare within the same platform.
- **Heavy image processing deps:** Do not add sharp or canvas as dependencies for pixel comparison. pixelmatch + pngjs are lightweight and sufficient.
- **Hardcoded repo/token in SDK:** The SDK must accept repo and token as configuration, never hardcode them. Token should come from environment variable or config.

## Don't Hand-Roll

| Problem | Don't Build | Use Instead | Why |
|---------|-------------|-------------|-----|
| Pixel-level image comparison | Custom pixel loop | pixelmatch | Handles anti-aliasing, color space perception, diff image generation. 150 lines, zero deps, battle-tested. |
| PNG file I/O for screenshots | Custom PNG parser | pngjs | Full PNG spec support, async/sync modes, any bit depth. |
| Browser automation for T2 tests | Custom WebDriver client | @playwright/test | First-class screenshot, DOM assertion, headless mode, cross-browser. |
| Issue template structure | Markdown-based templates | GitHub Issue Forms (YAML) | Structured input fields, dropdowns, required validation. Markdown templates lack structure. |
| Desktop notifications | Custom OS-specific code | gc_notify (existing) | Already handles Windows (PowerShell), macOS (osascript), Linux (notify-send). |
| Config validation | Manual JSON parsing | Zod schemas (existing pattern) | Type inference, default values, error messages. Already used throughout project. |
| GitHub API calls from bash | curl with manual JSON | `gh` CLI | Authentication handled, JSON output with `--json`, jq filtering with `--jq`. |

**Key insight:** The project already has patterns for bash module structure (source config.sh, gc_log, gc_load_config), Zod schema validation, and desktop notifications. Phase 5 should extend these patterns, not reinvent them.

## Common Pitfalls

### Pitfall 1: GitHub Issue Form YAML Extension
**What goes wrong:** Template file uses `.yaml` extension and GitHub ignores it
**Why it happens:** GitHub Issue Forms only recognize `.yml` extension, not `.yaml`
**How to avoid:** Always use `.yml` extension for files in `.github/ISSUE_TEMPLATE/`
**Warning signs:** Templates don't appear in the issue creation UI

### Pitfall 2: Cross-Platform Screenshot Baselines
**What goes wrong:** Visual regression tests fail on every platform because baselines were generated on a different platform
**Why it happens:** Font rendering, subpixel antialiasing, system chrome, and scrollbar styles differ between Windows and macOS
**How to avoid:** Store baselines per-platform in `.ground-control/visual-baselines/{platform}/`. Only compare screenshots against same-platform baselines. Use `detect_platform` (existing in platform.sh) to select the correct baseline directory.
**Warning signs:** Every screenshot test fails with >5% pixel difference

### Pitfall 3: Feedback SDK Bundle Size
**What goes wrong:** SDK pulls in heavy dependencies that bloat the host app's bundle
**Why it happens:** Importing unnecessary utilities or using heavy image processing libraries
**How to avoid:** Zero runtime dependencies. Use native `fetch()` for API calls, native DOM API for widget creation, native CSS custom properties for theming. tsup tree-shaking keeps only what's imported.
**Warning signs:** Bundle size exceeds 20KB for the widget entry point

### Pitfall 4: Triage Claude Session Hangs
**What goes wrong:** The triage script launches a Claude session that never exits or runs too long
**Why it happens:** Claude session without timeout or max-turns limit
**How to avoid:** Use `claude -p` with `--output-format json` and wrap with `timeout` command (same pattern as team-lead.sh launch_team_lead). Set a short timeout (60s) since triage is a classification task, not a coding task.
**Warning signs:** Supervisor cycle takes >5 minutes for triage alone

### Pitfall 5: UAT Queue File Corruption
**What goes wrong:** Concurrent read/write to uat-queue.json corrupts the file
**Why it happens:** Multiple processes (validation.sh writing, gc:verify reading) access the same file
**How to avoid:** Use atomic write pattern (write to temp file, then rename). The bash scripts should use a simple file lock or ensure sequential access. In practice, supervisor runs one step at a time so true concurrency is unlikely, but the atomic write pattern is defensive.
**Warning signs:** JSON parse errors when reading uat-queue.json

### Pitfall 6: CSS Custom Property Detection Timing
**What goes wrong:** Widget detects no custom properties and falls back to defaults
**Why it happens:** Widget initializes before host app's stylesheets have loaded
**How to avoid:** Detect theme lazily on first render or use `requestAnimationFrame` to defer detection. Re-detect on `MutationObserver` for style changes.
**Warning signs:** Widget always appears in default theme regardless of host app styling

### Pitfall 7: Playwright Browser Binary Missing
**What goes wrong:** T2 tests fail with "browser not found" error
**Why it happens:** `@playwright/test` installed but `npx playwright install chromium` never ran
**How to avoid:** Include `npx playwright install chromium` in setup instructions and as a prerequisite check in validation.sh
**Warning signs:** Error message mentioning missing browser executable

## Code Examples

### GitHub Issue Template Chooser Config

```yaml
# .github/ISSUE_TEMPLATE/config.yml
blank_issues_enabled: false
contact_links:
  - name: Ground Control Documentation
    url: https://github.com/chendrizzy/ground-control#readme
    about: Check documentation before filing an issue
```

### Feedback SDK Widget Entry Point

```typescript
// packages/feedback/src/widget.ts
import { detectTheme, type FeedbackTheme } from './styles';
import { createGitHubIssue } from './github';
import type { FeedbackConfig } from './types';

const CSS_PREFIX = 'gc-feedback';

export class FeedbackWidget {
  private container: HTMLElement | null = null;
  private theme: FeedbackTheme | null = null;
  private config: FeedbackConfig;

  constructor(config: FeedbackConfig) {
    this.config = config;
  }

  mount(target?: HTMLElement): void {
    this.theme = detectTheme();
    this.container = this.createDOM();
    this.applyTheme(this.container, this.theme);
    (target ?? document.body).appendChild(this.container);
  }

  unmount(): void {
    this.container?.remove();
    this.container = null;
  }

  private createDOM(): HTMLElement {
    const el = document.createElement('div');
    el.className = `${CSS_PREFIX}-container`;
    // ... build form DOM
    return el;
  }

  private applyTheme(el: HTMLElement, theme: FeedbackTheme): void {
    el.style.setProperty(`--${CSS_PREFIX}-primary`, theme.primaryColor);
    el.style.setProperty(`--${CSS_PREFIX}-font`, theme.fontFamily);
    el.style.setProperty(`--${CSS_PREFIX}-radius`, theme.borderRadius);
    el.style.setProperty(`--${CSS_PREFIX}-bg`, theme.backgroundColor);
    el.style.setProperty(`--${CSS_PREFIX}-text`, theme.textColor);
  }
}
```

### Crash Report Handler

```typescript
// packages/feedback/src/crash-handler.ts
import { createGitHubIssue } from './github';
import type { FeedbackConfig } from './types';

interface CrashContext {
  message: string;
  stack: string;
  url: string;
  userAgent: string;
  timestamp: string;
}

export function installCrashHandler(config: FeedbackConfig): () => void {
  const handleError = (event: ErrorEvent) => {
    const ctx: CrashContext = {
      message: event.message,
      stack: event.error?.stack ?? 'No stack trace',
      url: window.location.href,
      userAgent: navigator.userAgent,
      timestamp: new Date().toISOString(),
    };
    reportCrash(config, ctx);
  };

  const handleRejection = (event: PromiseRejectionEvent) => {
    const ctx: CrashContext = {
      message: String(event.reason),
      stack: event.reason?.stack ?? 'No stack trace',
      url: window.location.href,
      userAgent: navigator.userAgent,
      timestamp: new Date().toISOString(),
    };
    reportCrash(config, ctx);
  };

  window.addEventListener('error', handleError);
  window.addEventListener('unhandledrejection', handleRejection);

  // Return cleanup function
  return () => {
    window.removeEventListener('error', handleError);
    window.removeEventListener('unhandledrejection', handleRejection);
  };
}

async function reportCrash(config: FeedbackConfig, ctx: CrashContext): Promise<void> {
  try {
    await createGitHubIssue(config.repo, config.token, {
      title: `[Crash] ${ctx.message.slice(0, 80)}`,
      body: `## Crash Report\n\n**Message:** ${ctx.message}\n**URL:** ${ctx.url}\n**User Agent:** ${ctx.userAgent}\n**Timestamp:** ${ctx.timestamp}\n\n### Stack Trace\n\`\`\`\n${ctx.stack}\n\`\`\``,
      labels: ['bug', 'crash', 'triage'],
    });
  } catch {
    // Silently fail -- don't crash the crash handler
    console.error('[gc-feedback] Failed to report crash');
  }
}
```

### Validation Orchestrator (Bash)

```bash
#!/usr/bin/env bash
# validation.sh -- T2 autonomous validation orchestrator

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/config.sh"

# Run T2b visual regression for a screenshot
gc_visual_diff() {
  local screenshot_path="$1"
  local baseline_dir="$GC_DIR/visual-baselines/$PLATFORM"
  local baseline_name
  baseline_name=$(basename "$screenshot_path")
  local baseline_path="$baseline_dir/$baseline_name"

  if [ ! -f "$baseline_path" ]; then
    gc_log INFO "validation" "No baseline for $baseline_name -- creating initial baseline"
    mkdir -p "$baseline_dir"
    cp "$screenshot_path" "$baseline_path"
    return 0
  fi

  # Run pixelmatch comparison via Node.js
  local diff_result
  diff_result=$(npx tsx "$GC_DIR/scripts/visual-diff.ts" \
    "$screenshot_path" "$baseline_path" 2>/dev/null)

  local diff_ratio
  diff_ratio=$(echo "$diff_result" | node -e "
    const d = JSON.parse(require('fs').readFileSync('/dev/stdin','utf-8'));
    console.log(d.diffRatio);
  " 2>/dev/null)

  if [ "$(echo "$diff_ratio > 0.02" | bc -l 2>/dev/null)" = "1" ]; then
    gc_log WARN "validation" "Visual regression detected: $baseline_name ($diff_ratio diff)"
    return 1
  fi

  gc_log INFO "validation" "Visual check passed: $baseline_name ($diff_ratio diff)"
  return 0
}
```

### UAT Queue Operations (Bash)

```bash
#!/usr/bin/env bash
# uat-queue.sh -- T4 human-gated UAT queue management

source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/config.sh"

UAT_QUEUE_FILE="$GC_DIR/uat-queue.json"

# Add item to UAT queue
gc_uat_add() {
  local description="$1"
  local type="${2:-functional}"
  local source="${3:-unknown}"

  # Initialize queue if not exists
  [ -f "$UAT_QUEUE_FILE" ] || echo '[]' > "$UAT_QUEUE_FILE"

  local id
  id="uat-$(date -u +%Y%m%dT%H%M%S)-$$"
  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  # Append via Node.js for safe JSON manipulation
  node -e "
    const fs = require('fs');
    const q = JSON.parse(fs.readFileSync(process.argv[1], 'utf-8'));
    q.push({
      id: process.argv[2],
      description: process.argv[3],
      type: process.argv[4],
      source: process.argv[5],
      platform: process.argv[6],
      created: process.argv[7],
      status: 'pending'
    });
    const tmp = process.argv[1] + '.tmp';
    fs.writeFileSync(tmp, JSON.stringify(q, null, 2));
    fs.renameSync(tmp, process.argv[1]);
  " "$UAT_QUEUE_FILE" "$id" "$description" "$type" "$source" "$PLATFORM" "$timestamp"

  gc_log INFO "uat-queue" "Added UAT item: $id ($type)"

  # Check threshold for notification
  local count
  count=$(node -e "
    const q = JSON.parse(require('fs').readFileSync(process.argv[1], 'utf-8'));
    console.log(q.filter(i => i.status === 'pending').length);
  " "$UAT_QUEUE_FILE")

  gc_load_config validation 2>/dev/null || true
  local threshold="${UAT_REVIEW_THRESHOLD:-5}"

  if [ "$count" -ge "$threshold" ]; then
    gc_notify WARN "UAT Review Needed" "$count items pending review -- run /gc:verify"
  fi
}
```

## State of the Art

| Old Approach | Current Approach | When Changed | Impact |
|--------------|------------------|--------------|--------|
| Markdown issue templates | GitHub Issue Forms (YAML) | 2021 (GA) | Structured fields, dropdowns, validation. Better for automated parsing. |
| jest-image-snapshot | Playwright built-in toHaveScreenshot | 2022 (Playwright 1.22+) | No extra dependencies for Playwright users. Uses pixelmatch internally. |
| Custom WebDriver setup | Playwright with `npx playwright install` | 2020+ | Zero-config browser management. Auto-downloads correct browser version. |
| Manual pixel comparison | pixelmatch v7 with anti-aliasing detection | 2024 (v7) | ESM-first, TypeScript types, improved accuracy. |

**Deprecated/outdated:**
- GitHub Markdown issue templates: Still work but lack structured fields. Issue Forms (YAML) are the current standard.
- jest-image-snapshot: Still maintained but Playwright's built-in is preferred for Playwright-based test suites.
- puppeteer for screenshots: Playwright supersedes puppeteer with better API, multi-browser support, and built-in visual comparison.

## Open Questions

1. **Claude multimodal invocation method for T2b**
   - What we know: The supervisor's Claude session can read images via `claude -p` with file references. Claude Code supports image analysis natively.
   - What's unclear: The exact syntax for passing a screenshot file path to `claude -p` for multimodal analysis. The `--output-format json` flag may help structure the response.
   - Recommendation: Use `claude -p "Analyze this screenshot: $(cat screenshot.png | base64)" --output-format json` or reference the file path directly. Test during implementation. If `claude -p` doesn't support direct image input, fall back to describing the diff result textually.

2. **Cross-platform visual comparison (VALI-09) implementation**
   - What we know: Both platforms generate screenshots. They cannot be pixel-compared (different rendering). Claude multimodal can compare two images conceptually.
   - What's unclear: Whether to send both screenshots in a single Claude prompt or compare separately and cross-reference results.
   - Recommendation: Send both screenshots in a single prompt with instructions to compare design principles (layout structure, spacing ratios, color palette) while allowing for platform-native differences. This is a "design cohesion" check, not pixel matching.

3. **Triage classification without paid API**
   - What we know: The project uses `claude -p` for headless Claude invocations. No paid API budget.
   - What's unclear: Whether `claude -p` can reliably classify issue severity in under 60 seconds for each issue.
   - Recommendation: Batch all untriaged issues into a single `claude -p` prompt to classify them all at once, rather than one invocation per issue. This reduces session overhead.

## Validation Architecture

### Test Framework

| Property | Value |
|----------|-------|
| Framework | Vitest ^4.1.0 + bash integration tests |
| Config file | `vitest.config.ts` (exists, projects: unit + integration) |
| Quick run command | `npx vitest run --project unit` |
| Full suite command | `npx vitest run && bash tests/integration/run-all.sh` |

### Phase Requirements -> Test Map

| Req ID | Behavior | Test Type | Automated Command | File Exists? |
|--------|----------|-----------|-------------------|-------------|
| FEED-01 | Issue template YAML validity | unit | `npx vitest run tests/unit/issue-template.test.ts -t "template"` | Wave 0 |
| FEED-02 | Triage label assignment | integration | `bash tests/integration/test-triage.sh` | Wave 0 |
| FEED-03 | Triage acknowledgment comment | integration | `bash tests/integration/test-triage.sh` | Wave 0 |
| FEED-07 | SDK theme detection | unit | `npx vitest run tests/unit/feedback-theme.test.ts` | Wave 0 |
| FEED-08 | SDK fallback chain | unit | `npx vitest run tests/unit/feedback-theme.test.ts -t "fallback"` | Wave 0 |
| FEED-09 | SDK headless mode | unit | `npx vitest run tests/unit/feedback-headless.test.ts` | Wave 0 |
| FEED-10 | Crash handler issue creation | unit | `npx vitest run tests/unit/crash-handler.test.ts` | Wave 0 |
| VALI-02 | Pixel-diff comparison | unit | `npx vitest run tests/unit/visual-diff.test.ts` | Wave 0 |
| VALI-05 | UAT queue operations | unit | `npx vitest run tests/unit/uat-queue.test.ts` | Wave 0 |
| VALI-06 | UAT threshold notification | integration | `bash tests/integration/test-uat-queue.sh` | Wave 0 |
| VALI-07 | Failed UAT auto-creates issue | integration | `bash tests/integration/test-uat-queue.sh` | Wave 0 |

### Sampling Rate

- **Per task commit:** `npx vitest run --project unit`
- **Per wave merge:** `npx vitest run && bash tests/integration/run-all.sh`
- **Phase gate:** Full suite green before `/gsd:verify-work`

### Wave 0 Gaps

- [ ] `tests/unit/issue-template.test.ts` -- validates YAML structure of issue template
- [ ] `tests/unit/feedback-theme.test.ts` -- covers FEED-07, FEED-08
- [ ] `tests/unit/feedback-headless.test.ts` -- covers FEED-09
- [ ] `tests/unit/crash-handler.test.ts` -- covers FEED-10
- [ ] `tests/unit/visual-diff.test.ts` -- covers VALI-02
- [ ] `tests/unit/uat-queue.test.ts` -- covers VALI-05
- [ ] `tests/unit/feedback-config.test.ts` -- covers config schema extensions
- [ ] `tests/integration/test-triage.sh` -- covers FEED-02, FEED-03
- [ ] `tests/integration/test-uat-queue.sh` -- covers VALI-06, VALI-07
- [ ] `tests/integration/test-validation.sh` -- covers VALI-01, VALI-02
- [ ] `packages/feedback/tests/widget.test.ts` -- SDK widget unit tests (needs jsdom or happy-dom)

## Sources

### Primary (HIGH confidence)
- GitHub Issue Forms syntax: https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/syntax-for-issue-forms
- GitHub Issue template configuration: https://docs.github.com/en/communities/using-templates-to-encourage-useful-issues-and-pull-requests/configuring-issue-templates-for-your-repository
- Playwright visual comparisons: https://playwright.dev/docs/test-snapshots
- Playwright screenshots API: https://playwright.dev/docs/screenshots
- Playwright SnapshotAssertions API: https://playwright.dev/docs/api/class-snapshotassertions
- pixelmatch GitHub: https://github.com/mapbox/pixelmatch -- API, options, Node.js integration
- GitHub REST API issue creation: https://docs.github.com/en/rest/guides/scripting-with-the-rest-api-and-javascript
- gh CLI issue list: https://cli.github.com/manual/gh_issue_list -- JSON output, jq filtering

### Secondary (MEDIUM confidence)
- CSS custom properties in Shadow DOM: https://dev.to/michaelwarren1106/public-css-custom-properties-in-the-shadow-dom-4hc6
- Shadow DOM styling patterns: https://javascript.info/shadow-dom-style
- Claude Vision capabilities: https://docs.claude.com/en/docs/build-with-claude/vision
- pixel-buffer-diff alternative: https://github.com/p01/pixel-buffer-diff -- 8-10x faster pixelmatch alternative

### Tertiary (LOW confidence)
- Claude multimodal screenshot analysis for UI quality: Pattern inferred from Claude Vision docs + community examples. Exact `claude -p` syntax for image input needs validation during implementation.

## Metadata

**Confidence breakdown:**
- Standard stack: HIGH -- pixelmatch, pngjs, Playwright are well-documented, verified versions via npm registry
- Architecture: HIGH -- follows established project patterns (bash modules, Zod schemas, config.sh)
- GitHub Issue Forms: HIGH -- official GitHub docs, stable YAML syntax
- Feedback SDK: HIGH -- vanilla TS with CSS custom properties is well-documented web standard
- T2b Claude multimodal: MEDIUM -- Claude vision is confirmed capable, but exact invocation syntax via `claude -p` needs testing
- Pitfalls: HIGH -- based on official docs and verified cross-platform considerations

**Research date:** 2026-03-23
**Valid until:** 2026-04-23 (30 days -- stable domain, well-established libraries)
