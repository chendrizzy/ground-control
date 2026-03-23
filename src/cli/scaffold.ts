import fsExtra from 'fs-extra';
const { copySync, ensureDirSync, writeJsonSync } = fsExtra;
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { GcConfigSchema } from './../../.ground-control/gc-config/schema.js';

/**
 * Scaffold manifest: single source of truth for what gc init copies.
 * - dirs: directories with content to copy recursively
 * - files: individual files at .ground-control/ root to copy
 * - emptyDirs: directories to create empty (runtime-only, no source content)
 *
 * Adding a file/dir to .ground-control/ without updating this manifest
 * will fail the cli-scaffold.test.ts validation test.
 */
export const SCAFFOLD_MANIFEST = {
  dirs: ['scripts', 'prompts', 'skills', 'gc-config'] as const,
  files: ['protocol.md', 'multimodal-prompt.md', 'visual-diff.ts'] as const,
  emptyDirs: ['logs', 'devices', 'visual-baselines/windows', 'visual-baselines/macos'] as const,
} as const;

/**
 * Resolve the scaffold source directory.
 * In development: uses the .ground-control directory at the package root.
 * In dist (bundled): uses ../scaffold relative to the dist output.
 * For v1, we always resolve from the package root.
 */
function getPackageRoot(): string {
  const thisFile = fileURLToPath(import.meta.url);
  const thisDir = dirname(thisFile);
  // In dist mode, thisDir is <root>/dist; in dev, thisDir is <root>/src/cli
  if (thisDir.includes('dist')) {
    return join(thisDir, '..');
  }
  // In dev mode (src/cli), go up two levels
  return join(thisDir, '..', '..');
}

function getScaffoldDir(): string {
  return join(getPackageRoot(), '.ground-control');
}

function getGitHubDir(): string {
  return join(getPackageRoot(), '.github');
}

/**
 * Scaffold .ground-control/ into the target directory.
 * Copies scripts, prompts, skills, gc-config, protocol.md, multimodal-prompt.md, visual-diff.ts.
 * Creates empty logs/, devices/, and visual-baselines/{windows,macos}/ directories.
 */
export function scaffoldGroundControl(targetDir: string): void {
  const scaffoldSrc = getScaffoldDir();
  const dest = join(targetDir, '.ground-control');

  // Copy directories from manifest
  for (const dir of SCAFFOLD_MANIFEST.dirs) {
    copySync(join(scaffoldSrc, dir), join(dest, dir), { overwrite: true });
  }

  // Copy individual files from manifest
  for (const file of SCAFFOLD_MANIFEST.files) {
    const srcFile = join(scaffoldSrc, file);
    if (fsExtra.existsSync(srcFile)) {
      copySync(srcFile, join(dest, file), { overwrite: true });
    }
  }

  // Create empty directories from manifest
  for (const emptyDir of SCAFFOLD_MANIFEST.emptyDirs) {
    ensureDirSync(join(dest, emptyDir));
  }
}

/**
 * Scaffold .github/ISSUE_TEMPLATE/ into the target directory.
 * Copies bug-report.yml and config.yml.
 */
export function scaffoldGitHub(targetDir: string): void {
  const githubSrc = getGitHubDir();
  const dest = join(targetDir, '.github', 'ISSUE_TEMPLATE');

  const templateSrc = join(githubSrc, 'ISSUE_TEMPLATE');
  if (fsExtra.existsSync(templateSrc)) {
    copySync(templateSrc, dest, { overwrite: true });
  }
}

/**
 * Scaffold .knowledge/ into the target directory.
 * Creates subdirectories with .gitkeep files.
 */
export function scaffoldKnowledge(targetDir: string): void {
  const dest = join(targetDir, '.knowledge');
  const subdirs = [
    'patterns',
    'hypotheses',
    'decisions',
    'retrospectives',
    'experiments',
    '_meta',
  ];

  for (const subdir of subdirs) {
    const fullPath = join(dest, subdir);
    ensureDirSync(fullPath);
    // Create .gitkeep to ensure the empty directory is tracked by git
    const gitkeep = join(fullPath, '.gitkeep');
    if (!fsExtra.existsSync(gitkeep)) {
      fsExtra.writeFileSync(gitkeep, '');
    }
  }
}

/**
 * Generate gc.config.json with Zod schema defaults plus auto-detected values.
 * Uses GcConfigSchema.parse({}) to get all defaults, then adds project section.
 */
export function generateConfig(
  targetDir: string,
  platform: string,
  mainBranch: string,
): void {
  // Parse with empty object to get all Zod defaults
  const defaults = GcConfigSchema.parse({});

  const config = {
    project: {
      platform,
      main_branch: mainBranch,
    },
    ...defaults,
  };

  writeJsonSync(join(targetDir, 'gc.config.json'), config, { spaces: 2 });
}
