import { Command } from 'commander';
import fsExtra from 'fs-extra';
import pc from 'picocolors';
import { join } from 'node:path';
import { detectPlatform, detectMainBranch } from '../detect.js';
import {
  scaffoldGroundControl,
  scaffoldGitHub,
  scaffoldKnowledge,
  generateConfig,
} from '../scaffold.js';

export const initCommand = new Command('init')
  .description('Initialize Ground Control in a repository')
  .option('-f, --force', 'Overwrite existing Ground Control files')
  .option('--tests', 'Include test scaffolding')
  .option('--skip-labels', 'Skip GitHub label creation')
  .option('--skip-obsidian', 'Skip Obsidian vault detection')
  .action(async (opts) => {
    const cwd = process.cwd();

    // Detect platform and main branch
    const platform = detectPlatform();
    const mainBranch = await detectMainBranch();

    // Check if .ground-control/ already exists
    const gcDir = join(cwd, '.ground-control');
    if (fsExtra.existsSync(gcDir) && !opts.force) {
      console.error(pc.red('Error: .ground-control/ already exists in this directory.'));
      console.error(pc.red('Use --force to overwrite existing files.'));
      process.exit(1);
    }

    // Scaffold directories
    try {
      scaffoldGroundControl(cwd);
      console.log(pc.green('  ✓ .ground-control/ created'));

      scaffoldGitHub(cwd);
      console.log(pc.green('  ✓ .github/ISSUE_TEMPLATE/ created'));

      scaffoldKnowledge(cwd);
      console.log(pc.green('  ✓ .knowledge/ created'));

      generateConfig(cwd, platform, mainBranch);
      console.log(pc.green('  ✓ gc.config.json generated'));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      console.error(pc.red(`Failed to initialize Ground Control: ${message}`));
      process.exit(1);
    }

    // Summary
    console.log('');
    console.log(pc.bold('Ground Control initialized!'));
    console.log(`  Platform:    ${pc.cyan(platform)}`);
    console.log(`  Main branch: ${pc.cyan(mainBranch)}`);
    console.log('');
    console.log(`Run ${pc.cyan('gc start')} to begin autonomous development.`);

    // Flags reserved for future plans
    if (opts.tests) {
      // Plan 03 implements test scaffolding
    }
    if (!opts.skipLabels) {
      // Plan 02 implements GitHub label creation
    }
    if (!opts.skipObsidian) {
      // Plan 02 implements Obsidian vault detection
    }
  });
