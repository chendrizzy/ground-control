import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import { detectPlatform } from '../../src/cli/detect.js';
import { detectProjectType } from '../../src/cli/test-scaffold.js';
import fsExtra from 'fs-extra';
const { mkdtempSync, writeJsonSync, removeSync, ensureDirSync, writeFileSync } = fsExtra;
import { join } from 'node:path';
import { tmpdir } from 'node:os';

describe('detectPlatform', () => {
  it('returns a valid platform string', () => {
    const result = detectPlatform();
    expect(['windows', 'macos', 'linux']).toContain(result);
  });

  it('returns windows on Windows', () => {
    // This test runs in a Windows environment per project env
    expect(detectPlatform()).toBe('windows');
  });
});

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

  it('returns "tauri" when src-tauri/tauri.conf.json exists', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { name: 'my-app' });
    ensureDirSync(join(tmpDir, 'src-tauri'));
    writeFileSync(join(tmpDir, 'src-tauri', 'tauri.conf.json'), '{}');
    expect(detectProjectType(tmpDir)).toBe('tauri');
  });

  it('returns "node" when package.json has bin field', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { bin: { mycli: './dist/index.js' } });
    expect(detectProjectType(tmpDir)).toBe('node');
  });

  it('returns "unknown" when package.json has no indicators', () => {
    writeJsonSync(join(tmpDir, 'package.json'), { name: 'empty-project' });
    expect(detectProjectType(tmpDir)).toBe('unknown');
  });

  it('returns "tauri" over "web" when both tauri and web deps present', () => {
    writeJsonSync(join(tmpDir, 'package.json'), {
      dependencies: { '@tauri-apps/api': '^2.0', 'react': '^18.0' },
    });
    expect(detectProjectType(tmpDir)).toBe('tauri');
  });
});
