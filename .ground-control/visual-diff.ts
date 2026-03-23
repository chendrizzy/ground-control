/**
 * visual-diff.ts -- Pixel-level screenshot comparison using pixelmatch + pngjs
 *
 * Exports:
 *   - DiffResult interface
 *   - compareScreenshots(actual, baseline, diffOutput, threshold?) -> DiffResult
 *
 * CLI usage:
 *   npx tsx visual-diff.ts <actual> <baseline> <output> [threshold]
 *
 * Per D-13: 2% default threshold for visual regression detection
 * Per D-14: Used by validation.sh for T2b visual regression tests
 */

import { readFileSync, writeFileSync, mkdirSync } from 'fs';
import { dirname } from 'path';
import { PNG } from 'pngjs';
import pixelmatch from 'pixelmatch';

export interface DiffResult {
  totalPixels: number;
  diffPixels: number;
  diffRatio: number;
  passed: boolean;
  diffImagePath: string | null;
}

/**
 * Compare two screenshots pixel-by-pixel.
 *
 * @param actualPath - Path to the actual (current) screenshot PNG
 * @param baselinePath - Path to the baseline (expected) screenshot PNG
 * @param diffOutputPath - Path to write the diff image if comparison fails
 * @param threshold - Maximum allowed diff ratio (default 0.02 = 2%)
 * @returns DiffResult with pixel counts, ratio, pass/fail, and diff image path
 */
export function compareScreenshots(
  actualPath: string,
  baselinePath: string,
  diffOutputPath: string,
  threshold: number = 0.02
): DiffResult {
  const actual = PNG.sync.read(readFileSync(actualPath));
  const baseline = PNG.sync.read(readFileSync(baselinePath));

  // Handle size mismatch: images must be the same dimensions
  if (actual.width !== baseline.width || actual.height !== baseline.height) {
    console.error(
      `Size mismatch: actual=${actual.width}x${actual.height}, baseline=${baseline.width}x${baseline.height}`
    );
    return {
      totalPixels: 0,
      diffPixels: 1,
      diffRatio: 1.0,
      passed: false,
      diffImagePath: null,
    };
  }

  const { width, height } = actual;
  const diff = new PNG({ width, height });
  const totalPixels = width * height;

  const diffPixels = pixelmatch(
    actual.data,
    baseline.data,
    diff.data,
    width,
    height,
    { threshold: 0.1, includeAA: false }
  );

  const diffRatio = totalPixels > 0 ? diffPixels / totalPixels : 0;
  const passed = diffRatio <= threshold;

  let diffImagePath: string | null = null;

  if (!passed) {
    mkdirSync(dirname(diffOutputPath), { recursive: true });
    writeFileSync(diffOutputPath, PNG.sync.write(diff));
    diffImagePath = diffOutputPath;
  }

  return {
    totalPixels,
    diffPixels,
    diffRatio,
    passed,
    diffImagePath,
  };
}

// ── CLI entry point ──

if (process.argv[1] && process.argv[1].endsWith('visual-diff.ts')) {
  const [, , actual, baseline, output, thresholdStr] = process.argv;
  if (!actual || !baseline || !output) {
    console.error(
      'Usage: npx tsx visual-diff.ts <actual> <baseline> <output> [threshold]'
    );
    process.exit(1);
  }
  const result = compareScreenshots(
    actual,
    baseline,
    output,
    thresholdStr ? parseFloat(thresholdStr) : undefined
  );
  console.log(JSON.stringify(result));
  process.exit(result.passed ? 0 : 1);
}
