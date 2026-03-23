import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import fsExtra from 'fs-extra';
const { mkdtempSync, existsSync, readJsonSync, removeSync, writeJsonSync, readFileSync, readdirSync, statSync } = fsExtra;
import { join, resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { tmpdir } from 'node:os';
import { scaffoldKnowledge, generateConfig, scaffoldGroundControl, SCAFFOLD_MANIFEST } from '../../src/cli/scaffold.js';
import { scaffoldTests } from '../../src/cli/test-scaffold.js';

// Resolve project root from this test file
const __filename = fileURLToPath(import.meta.url);
const __dirname = dirname(__filename);
const PROJECT_ROOT = resolve(__dirname, '..', '..');
const GROUND_CONTROL_SRC = join(PROJECT_ROOT, '.ground-control');

describe('scaffoldKnowledge', () => {
  let tmpDir: string;
  beforeEach(() => { tmpDir = mkdtempSync(join(tmpdir(), 'gc-test-')); });
  afterEach(() => { removeSync(tmpDir); });

  it('creates .knowledge/ with 6 subdirectories', () => {
    scaffoldKnowledge(tmpDir);
    expect(existsSync(join(tmpDir, '.knowledge', 'patterns'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'hypotheses'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'decisions'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'retrospectives'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'experiments'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', '_meta'))).toBe(true);
  });

  it('creates .gitkeep in each subdirectory', () => {
    scaffoldKnowledge(tmpDir);
    expect(existsSync(join(tmpDir, '.knowledge', 'patterns', '.gitkeep'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'hypotheses', '.gitkeep'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'decisions', '.gitkeep'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'retrospectives', '.gitkeep'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', 'experiments', '.gitkeep'))).toBe(true);
    expect(existsSync(join(tmpDir, '.knowledge', '_meta', '.gitkeep'))).toBe(true);
  });
});

describe('generateConfig', () => {
  let tmpDir: string;
  beforeEach(() => { tmpDir = mkdtempSync(join(tmpdir(), 'gc-test-')); });
  afterEach(() => { removeSync(tmpDir); });

  it('creates gc.config.json with all 10 config sections', () => {
    generateConfig(tmpDir, 'windows', 'main');
    const config = readJsonSync(join(tmpDir, 'gc.config.json'));
    expect(config.session).toBeDefined();
    expect(config.human_detection).toBeDefined();
    expect(config.notifications).toBeDefined();
    expect(config.team_lead).toBeDefined();
    expect(config.bootstrap).toBeDefined();
    expect(config.lock).toBeDefined();
    expect(config.audit).toBeDefined();
    expect(config.vault).toBeDefined();
    expect(config.feedback).toBeDefined();
    expect(config.validation).toBeDefined();
  });

  it('includes project.platform and project.main_branch', () => {
    generateConfig(tmpDir, 'macos', 'develop');
    const config = readJsonSync(join(tmpDir, 'gc.config.json'));
    expect(config.project.platform).toBe('macos');
    expect(config.project.main_branch).toBe('develop');
  });

  it('uses Zod defaults for config values', () => {
    generateConfig(tmpDir, 'windows', 'main');
    const config = readJsonSync(join(tmpDir, 'gc.config.json'));
    expect(config.session.poll_interval_seconds).toBe(120);
    expect(config.human_detection.lock_file_ttl_hours).toBe(4);
    expect(config.validation.visual_diff_threshold).toBe(0.02);
  });
});

describe('scaffoldTests', () => {
  let tmpDir: string;
  beforeEach(() => { tmpDir = mkdtempSync(join(tmpdir(), 'gc-test-')); });
  afterEach(() => { removeSync(tmpDir); });

  it('always creates visual-baselines directories', () => {
    scaffoldTests(tmpDir, 'windows');
    expect(existsSync(join(tmpDir, '.ground-control', 'visual-baselines', 'windows'))).toBe(true);
    expect(existsSync(join(tmpDir, '.ground-control', 'visual-baselines', 'macos'))).toBe(true);
    expect(existsSync(join(tmpDir, '.ground-control', 'visual-baselines', 'windows', '.gitkeep'))).toBe(true);
    expect(existsSync(join(tmpDir, '.ground-control', 'visual-baselines', 'macos', '.gitkeep'))).toBe(true);
  });

  it('creates playwright.config.ts for web projects', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { 'react': '^18' } });
    scaffoldTests(tmpDir, 'windows');
    expect(existsSync(join(tmpDir, 'e2e', 'playwright.config.ts'))).toBe(true);
    expect(existsSync(join(tmpDir, 'e2e', 'example.spec.ts'))).toBe(true);
  });

  it('creates playwright.config.ts with tauri comment for tauri projects', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { '@tauri-apps/api': '^2' } });
    scaffoldTests(tmpDir, 'windows');
    expect(existsSync(join(tmpDir, 'e2e', 'playwright.config.ts'))).toBe(true);
    const content = readFileSync(join(tmpDir, 'e2e', 'playwright.config.ts'), 'utf-8');
    expect(content).toContain('Tauri project detected');
    expect(content).toContain('tauri-driver');
  });

  it('creates vitest test template for node projects', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { bin: { mycli: './dist/index.js' } });
    scaffoldTests(tmpDir, 'windows');
    expect(existsSync(join(tmpDir, 'tests', 'example.test.ts'))).toBe(true);
    const content = readFileSync(join(tmpDir, 'tests', 'example.test.ts'), 'utf-8');
    expect(content).toContain('vitest');
  });

  it('creates vitest test template for unknown projects', () => {
    scaffoldTests(tmpDir, 'windows');
    expect(existsSync(join(tmpDir, 'tests', 'example.test.ts'))).toBe(true);
    const content = readFileSync(join(tmpDir, 'tests', 'example.test.ts'), 'utf-8');
    expect(content).toContain('vitest');
    expect(content).toContain('should pass');
  });
});

describe('scaffold manifest validation', () => {
  it('SCAFFOLD_MANIFEST.dirs contains every directory in .ground-control/ that has files', () => {
    const entries = readdirSync(GROUND_CONTROL_SRC, { withFileTypes: true });
    const dirsWithFiles = entries
      .filter((e) => e.isDirectory())
      .filter((name) => {
        const dirPath = join(GROUND_CONTROL_SRC, name.name);
        // Check if directory has any files (non-empty)
        try {
          const contents = readdirSync(dirPath);
          return contents.length > 0;
        } catch {
          return false;
        }
      })
      .map((e) => e.name);

    // Every dir with files should be in dirs or emptyDirs
    const allManifestDirs = [...SCAFFOLD_MANIFEST.dirs, ...SCAFFOLD_MANIFEST.emptyDirs.map((d: string) => d.split('/')[0])];
    for (const dir of dirsWithFiles) {
      expect(
        allManifestDirs.includes(dir),
        `Directory "${dir}" exists in .ground-control/ with files but is not in SCAFFOLD_MANIFEST.dirs or emptyDirs`
      ).toBe(true);
    }
  });

  it('SCAFFOLD_MANIFEST.files contains every non-directory file at .ground-control/ root', () => {
    const entries = readdirSync(GROUND_CONTROL_SRC, { withFileTypes: true });
    const rootFiles = entries
      .filter((e) => e.isFile())
      .map((e) => e.name);

    for (const file of rootFiles) {
      expect(
        (SCAFFOLD_MANIFEST.files as readonly string[]).includes(file),
        `File "${file}" exists in .ground-control/ root but is not in SCAFFOLD_MANIFEST.files`
      ).toBe(true);
    }
  });

  it('scaffoldGroundControl copies all SCAFFOLD_MANIFEST entries to a temp dir', () => {
    const tmpDir = mkdtempSync(join(tmpdir(), 'gc-manifest-'));
    try {
      scaffoldGroundControl(tmpDir);
      const dest = join(tmpDir, '.ground-control');

      // All dirs should exist and have content
      for (const dir of SCAFFOLD_MANIFEST.dirs) {
        expect(existsSync(join(dest, dir)), `Directory ${dir} should exist in scaffolded output`).toBe(true);
      }

      // All files should exist
      for (const file of SCAFFOLD_MANIFEST.files) {
        expect(existsSync(join(dest, file)), `File ${file} should exist in scaffolded output`).toBe(true);
      }

      // All emptyDirs should exist
      for (const dir of SCAFFOLD_MANIFEST.emptyDirs) {
        expect(existsSync(join(dest, dir)), `Empty dir ${dir} should exist in scaffolded output`).toBe(true);
      }
    } finally {
      removeSync(tmpDir);
    }
  });

  it('every file in .ground-control/{scripts,prompts,skills,gc-config}/ exists in scaffolded output', () => {
    const tmpDir = mkdtempSync(join(tmpdir(), 'gc-manifest-'));
    try {
      scaffoldGroundControl(tmpDir);
      const dest = join(tmpDir, '.ground-control');

      // Recursively walk source and compare
      function walkFiles(dir: string): string[] {
        const results: string[] = [];
        const entries = readdirSync(dir, { withFileTypes: true });
        for (const entry of entries) {
          const fullPath = join(dir, entry.name);
          if (entry.isDirectory()) {
            results.push(...walkFiles(fullPath));
          } else {
            results.push(fullPath);
          }
        }
        return results;
      }

      for (const subdir of SCAFFOLD_MANIFEST.dirs) {
        const srcDir = join(GROUND_CONTROL_SRC, subdir);
        const srcFiles = walkFiles(srcDir);

        for (const srcFile of srcFiles) {
          const relativePath = srcFile.slice(GROUND_CONTROL_SRC.length + 1);
          expect(
            existsSync(join(dest, relativePath)),
            `File ${relativePath} from source should exist in scaffolded output`
          ).toBe(true);
        }
      }
    } finally {
      removeSync(tmpDir);
    }
  });
});
