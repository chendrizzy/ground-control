import fsExtra from 'fs-extra';
const { existsSync, readJsonSync, ensureDirSync, writeFileSync, ensureFileSync } = fsExtra;
import { join } from 'node:path';
import pc from 'picocolors';

/**
 * Detect the project type from package.json in the target directory.
 * Priority: tauri > web > node > unknown
 */
export function detectProjectType(targetDir: string): 'tauri' | 'web' | 'node' | 'unknown' {
  let pkg: Record<string, unknown>;
  try {
    pkg = readJsonSync(join(targetDir, 'package.json')) as Record<string, unknown>;
  } catch {
    return 'unknown';
  }

  // Merge dependencies + devDependencies into a single set of package names
  const deps = Object.keys((pkg.dependencies as Record<string, string>) ?? {});
  const devDeps = Object.keys((pkg.devDependencies as Record<string, string>) ?? {});
  const packages = new Set([...deps, ...devDeps]);

  // Check in priority order

  // 1. Tauri detection
  if (
    packages.has('@tauri-apps/api') ||
    packages.has('@tauri-apps/cli') ||
    existsSync(join(targetDir, 'src-tauri', 'tauri.conf.json'))
  ) {
    return 'tauri';
  }

  // 2. Web detection
  const webIndicators = [
    '@playwright/test',
    'playwright',
    'next',
    'vite',
    'react',
    'react-dom',
    'vue',
    'svelte',
    '@angular/core',
  ];
  if (webIndicators.some((indicator) => packages.has(indicator))) {
    return 'web';
  }

  // 3. Node CLI detection
  if (pkg.bin) {
    return 'node';
  }

  // 4. Fallback
  return 'unknown';
}

/**
 * Scaffold test infrastructure based on auto-detected project type.
 * Always creates visual-baselines directories.
 * Generates Playwright config for web/tauri, Vitest template for node/unknown.
 */
export function scaffoldTests(targetDir: string, platform: string): void {
  const projectType = detectProjectType(targetDir);
  console.log('  Project type: ' + pc.green(projectType));

  // Always create visual baselines directories
  ensureDirSync(join(targetDir, '.ground-control', 'visual-baselines', 'windows'));
  writeFileSync(join(targetDir, '.ground-control', 'visual-baselines', 'windows', '.gitkeep'), '');
  ensureDirSync(join(targetDir, '.ground-control', 'visual-baselines', 'macos'));
  writeFileSync(join(targetDir, '.ground-control', 'visual-baselines', 'macos', '.gitkeep'), '');
  console.log(`  ${pc.green('+')} .ground-control/visual-baselines/ (windows, macos)`);

  if (projectType === 'web' || projectType === 'tauri') {
    // Generate Playwright config
    let playwrightConfig = '';

    if (projectType === 'tauri') {
      playwrightConfig += `// Tauri project detected. For desktop app testing:
// 1. Install @playwright/test and tauri-driver
// 2. Use webview connection via tauri-driver for native testing
// See: https://v2.tauri.app/develop/tests/webdriver/
//
`;
    }

    playwrightConfig += `import { defineConfig, devices } from '@playwright/test';

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  forbidOnly: !!process.env.CI,
  retries: process.env.CI ? 2 : 0,
  workers: process.env.CI ? 1 : undefined,
  reporter: 'html',
  use: {
    baseURL: 'http://localhost:3000',
    trace: 'on-first-retry',
    screenshot: 'only-on-failure',
  },
  projects: [
    { name: 'chromium', use: { ...devices['Desktop Chrome'] } },
  ],
});
`;

    ensureFileSync(join(targetDir, 'e2e', 'playwright.config.ts'));
    writeFileSync(join(targetDir, 'e2e', 'playwright.config.ts'), playwrightConfig);
    console.log(`  ${pc.green('+')} e2e/playwright.config.ts`);

    // Generate example spec
    const exampleSpec = `import { test, expect } from '@playwright/test';

test('homepage has title', async ({ page }) => {
  await page.goto('/');
  await expect(page).toHaveTitle(/.+/);
});
`;

    ensureFileSync(join(targetDir, 'e2e', 'example.spec.ts'));
    writeFileSync(join(targetDir, 'e2e', 'example.spec.ts'), exampleSpec);
    console.log(`  ${pc.green('+')} e2e/example.spec.ts`);
  } else {
    // Node or unknown -- generate Vitest template
    const vitestTemplate = `import { describe, it, expect } from 'vitest';

describe('example', () => {
  it('should pass', () => {
    expect(true).toBe(true);
  });
});
`;

    ensureFileSync(join(targetDir, 'tests', 'example.test.ts'));
    writeFileSync(join(targetDir, 'tests', 'example.test.ts'), vitestTemplate);
    console.log(`  ${pc.green('+')} tests/example.test.ts`);
  }
}
