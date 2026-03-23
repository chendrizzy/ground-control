import fsExtra from 'fs-extra';
const { copySync, ensureDirSync, writeJsonSync } = fsExtra;
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { GcConfigSchema } from './../../.ground-control/gc-config/schema.js';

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

  // Copy directories
  const dirsToCopy = ['scripts', 'prompts', 'skills', 'gc-config'];
  for (const dir of dirsToCopy) {
    copySync(join(scaffoldSrc, dir), join(dest, dir), { overwrite: true });
  }

  // Copy individual files
  const filesToCopy = ['protocol.md', 'multimodal-prompt.md', 'visual-diff.ts'];
  for (const file of filesToCopy) {
    const srcFile = join(scaffoldSrc, file);
    if (fsExtra.existsSync(srcFile)) {
      copySync(srcFile, join(dest, file), { overwrite: true });
    }
  }

  // Create empty directories
  ensureDirSync(join(dest, 'logs'));
  ensureDirSync(join(dest, 'devices'));
  ensureDirSync(join(dest, 'visual-baselines', 'windows'));
  ensureDirSync(join(dest, 'visual-baselines', 'macos'));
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
