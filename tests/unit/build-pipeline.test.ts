import { describe, it, expect } from 'vitest';
import { readFileSync } from 'fs';
import { join, dirname } from 'path';
import { fileURLToPath } from 'url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const projectRoot = join(__dirname, '..', '..');

describe('dependency audit', () => {
  const pkg = JSON.parse(readFileSync(join(projectRoot, 'package.json'), 'utf-8'));
  const deps = pkg.dependencies || {};
  const devDeps = pkg.devDependencies || {};

  it('pixelmatch is a production dependency', () => {
    expect(deps).toHaveProperty('pixelmatch');
    expect(devDeps).not.toHaveProperty('pixelmatch');
  });

  it('pngjs is a production dependency', () => {
    expect(deps).toHaveProperty('pngjs');
    expect(devDeps).not.toHaveProperty('pngjs');
  });

  it('visual-diff.ts imports match package.json dependencies', () => {
    const visualDiff = readFileSync(
      join(projectRoot, '.ground-control', 'visual-diff.ts'),
      'utf-8'
    );
    // Extract import names from visual-diff.ts
    const imports = [...visualDiff.matchAll(/from ['"](\w[\w-]*)['"];?/g)]
      .map(m => m[1])
      .filter(name => !name.startsWith('fs') && !name.startsWith('path') && !name.startsWith('node'));

    for (const imp of imports) {
      expect(
        deps[imp] || devDeps[imp],
        `visual-diff.ts imports "${imp}" but it is not in package.json`
      ).toBeTruthy();
    }
  });
});

describe('build output', () => {
  it('tsup config targets cli entry point', () => {
    const tsupConfig = readFileSync(join(projectRoot, 'tsup.config.ts'), 'utf-8');
    expect(tsupConfig).toContain("cli: 'src/cli/index.ts'");
  });

  it('package.json bin points to dist/cli.js', () => {
    const pkg = JSON.parse(readFileSync(join(projectRoot, 'package.json'), 'utf-8'));
    expect(pkg.bin.gc).toBe('./dist/cli.js');
  });

  it('package.json includes dist and scaffold in files', () => {
    const pkg = JSON.parse(readFileSync(join(projectRoot, 'package.json'), 'utf-8'));
    expect(pkg.files).toContain('dist');
    expect(pkg.files).toContain('scaffold');
  });
});
