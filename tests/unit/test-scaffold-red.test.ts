import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import fsExtra from 'fs-extra';
const { mkdtempSync, writeJsonSync, removeSync, existsSync, readFileSync } = fsExtra;
import { join } from 'node:path';
import { tmpdir } from 'node:os';

// These imports will fail until the module is created
import { detectProjectType, scaffoldTests } from '../../src/cli/test-scaffold.js';

describe('detectProjectType', () => {
  let tmpDir: string;
  beforeEach(() => { tmpDir = mkdtempSync(join(tmpdir(), 'gc-test-')); });
  afterEach(() => { removeSync(tmpDir); });

  it('returns "unknown" when no package.json exists', () => {
    expect(detectProjectType(tmpDir)).toBe('unknown');
  });

  it('returns "tauri" when @tauri-apps/api in dependencies', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { '@tauri-apps/api': '^2.0' } });
    expect(detectProjectType(tmpDir)).toBe('tauri');
  });

  it('returns "web" when react in dependencies', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { 'react': '^18.0' } });
    expect(detectProjectType(tmpDir)).toBe('web');
  });

  it('returns "node" when package.json has bin field', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { bin: { mycli: './dist/index.js' } });
    expect(detectProjectType(tmpDir)).toBe('node');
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
  });

  it('creates playwright.config.ts for web projects', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { dependencies: { 'react': '^18' } });
    scaffoldTests(tmpDir, 'windows');
    expect(existsSync(join(tmpDir, 'e2e', 'playwright.config.ts'))).toBe(true);
    expect(existsSync(join(tmpDir, 'e2e', 'example.spec.ts'))).toBe(true);
  });

  it('creates vitest test template for node projects', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { bin: { mycli: './dist/index.js' } });
    scaffoldTests(tmpDir, 'windows');
    expect(existsSync(join(tmpDir, 'tests', 'example.test.ts'))).toBe(true);
  });
});
