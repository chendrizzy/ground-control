import { execa } from 'execa';
import fsExtra from 'fs-extra';
const { ensureFileSync, writeFileSync } = fsExtra;
import { join } from 'node:path';
import pc from 'picocolors';

/**
 * GitHub label definitions for Ground Control.
 */
const labels = [
  { name: 'platform:windows', color: '0078D4', description: 'Affects Windows platform' },
  { name: 'platform:macos', color: '999999', description: 'Affects macOS platform' },
  { name: 'audit', color: '7057ff', description: 'Cross-platform audit finding' },
  { name: 'severity:P0', color: 'b60205', description: 'Critical -- blocks development' },
  { name: 'severity:P1', color: 'd93f0b', description: 'High -- fix within 3 cycles' },
  { name: 'severity:P2', color: 'fbca04', description: 'Medium -- fix when convenient' },
  { name: 'severity:P3', color: '0e8a16', description: 'Low -- backlog' },
  { name: 'component:design-cohesion', color: 'c5def5', description: 'Cross-platform design consistency' },
];

/**
 * Create GitHub labels via gh CLI.
 * Checks authentication first -- prints warning and returns if not authenticated.
 * Uses --force to update existing labels.
 */
export async function createGitHubLabels(): Promise<void> {
  // Check if gh is authenticated
  try {
    await execa('gh', ['auth', 'status']);
  } catch {
    console.log(pc.yellow('  GitHub CLI not authenticated. Skipping label setup.'));
    console.log(pc.yellow('  Run "gh auth login" then "gc init --skip-obsidian" to create labels.'));
    return;
  }

  let created = 0;
  for (const label of labels) {
    try {
      await execa('gh', [
        'label', 'create', label.name,
        '--color', label.color,
        '--description', label.description,
        '--force',
      ]);
      created++;
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      console.log(pc.yellow(`  Warning: Could not create label "${label.name}": ${message}`));
    }
  }

  console.log(`  ${pc.green(String(created))} labels created/updated`);
}

/**
 * Generate GitHub Actions CI workflow for cross-platform validation.
 * Uses matrix strategy with windows-latest + macos-latest, fail-fast: false, shell: bash.
 */
export function generateCIWorkflow(targetDir: string, mainBranch: string): void {
  const content = `name: Ground Control Validation

on:
  push:
    branches: [${mainBranch}]
  pull_request:
    branches: [${mainBranch}]

jobs:
  validate:
    strategy:
      fail-fast: false
      matrix:
        platform:
          - { os: windows-latest, name: windows }
          - { os: macos-latest, name: macos }
    runs-on: \${{ matrix.platform.os }}
    defaults:
      run:
        shell: bash
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: '22'
          cache: 'npm'
      - run: npm ci
      - name: T1 -- Type check
        run: npx tsc --noEmit
      - name: T1 -- Unit tests
        run: npm test
      - name: T2 -- Playwright tests
        if: hashFiles('playwright.config.*') != ''
        run: npx playwright install --with-deps && npx playwright test
`;

  const filePath = join(targetDir, '.github', 'workflows', 'gc-validation.yml');
  ensureFileSync(filePath);
  writeFileSync(filePath, content, 'utf-8');
}

/**
 * Generate pull request template with platform scope and cross-platform impact sections.
 */
export function generatePRTemplate(targetDir: string): void {
  const content = `## Summary

<!-- Brief description of changes -->

## Platform Scope

- [ ] Windows only
- [ ] macOS only
- [ ] Shared code (both platforms)
- [ ] Infrastructure (CI, config, scripts)

## Cross-Platform Impact

- [ ] Changes affect shared code in \`.ground-control/\`
- [ ] Changes affect platform-specific directories only
- [ ] UI/visual changes -- screenshots attached for both platforms
- [ ] No cross-platform impact

## Test Results

- [ ] T1 tests pass (unit, typecheck, lint)
- [ ] T2 tests pass (integration, visual)
- [ ] Manual verification complete

## Checklist

- [ ] Code follows project conventions
- [ ] Self-reviewed for platform compatibility
- [ ] Visual baselines updated (if visual changes)
`;

  const filePath = join(targetDir, '.github', 'pull_request_template.md');
  ensureFileSync(filePath);
  writeFileSync(filePath, content, 'utf-8');
}
