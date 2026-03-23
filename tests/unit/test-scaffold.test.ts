import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import fsExtra from 'fs-extra';
const { mkdtempSync, writeJsonSync, removeSync, existsSync, readFileSync } = fsExtra;
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { detectProjectType, scaffoldTests } from '../../src/cli/test-scaffold.js';

describe('detectProjectType', () => {
  let tmpDir: string;
  beforeEach(() => { tmpDir = mkdtempSync(join(tmpdir(), 'gc-test-')); });
  afterEach(() => { removeSync(tmpDir); });

  it('returns "unknown" when no package.json exists', () => {
    expect(detectProjectType(tmpDir)).toBe('unknown');
  });

  it('returns "web" when react in dependencies', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { 'react': '^18.0' } });
    expect(detectProjectType(tmpDir)).toBe('web');
  });

  it('returns "web" when next in dependencies', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { 'next': '^14.0' } });
    expect(detectProjectType(tmpDir)).toBe('web');
  });

  it('returns "web" when @playwright/test in devDependencies', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { devDependencies: { '@playwright/test': '^1.0' } });
    expect(detectProjectType(tmpDir)).toBe('web');
  });

  it('returns "tauri" when @tauri-apps/api in dependencies', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { '@tauri-apps/api': '^2.0' } });
    expect(detectProjectType(tmpDir)).toBe('tauri');
  });

  it('returns "tauri" when @tauri-apps/cli in devDependencies', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { devDependencies: { '@tauri-apps/cli': '^2.0' } });
    expect(detectProjectType(tmpDir)).toBe('tauri');
  });

  it('returns "node" when package.json has bin field', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { bin: { 'mycli': './dist/index.js' } });
    expect(detectProjectType(tmpDir)).toBe('node');
  });

  it('returns "unknown" when package.json has no indicators', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { name: 'empty-project' });
    expect(detectProjectType(tmpDir)).toBe('unknown');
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
  });

  it('creates vitest test template for node projects', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { bin: { 'mycli': './dist/index.js' } });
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
  });
});
