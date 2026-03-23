import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import fsExtra from 'fs-extra';
const { mkdtempSync, existsSync, readJsonSync, removeSync, writeJsonSync, readFileSync } = fsExtra;
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { scaffoldKnowledge, generateConfig } from '../../src/cli/scaffold.js';
import { scaffoldTests } from '../../src/cli/test-scaffold.js';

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
