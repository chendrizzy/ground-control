import { Command } from 'commander';
import fsExtra from 'fs-extra';
import pc from 'picocolors';
import { join } from 'node:path';
import { detectPlatform, detectMainBranch, detectObsidianVault, createObsidianSymlink } from '../detect.js';
import {
  scaffoldGroundControl,
  scaffoldGitHub,
  scaffoldKnowledge,
  generateConfig,
} from '../scaffold.js';
import { createGitHubLabels, generateCIWorkflow, generatePRTemplate } from '../github-setup.js';
import { scaffoldTests } from '../test-scaffold.js';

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
      console.log(pc.green('  + .ground-control/ created'));

      scaffoldGitHub(cwd);
      console.log(pc.green('  + .github/ISSUE_TEMPLATE/ created'));

      scaffoldKnowledge(cwd);
      console.log(pc.green('  + .knowledge/ created'));

      generateConfig(cwd, platform, mainBranch);
      console.log(pc.green('  + gc.config.json generated'));
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      console.error(pc.red(`Failed to initialize Ground Control: ${message}`));
      process.exit(1);
    }

    // Generate CI workflow and PR template
    console.log(pc.cyan('  Generating CI workflow...'));
    generateCIWorkflow(cwd, mainBranch);
    console.log(`  ${pc.green('+')} .github/workflows/ (CI validation)`);

    console.log(pc.cyan('  Generating PR template...'));
    generatePRTemplate(cwd);
    console.log(`  ${pc.green('+')} .github/pull_request_template.md`);

    // Obsidian vault detection
    if (!opts.skipObsidian) {
      console.log(pc.cyan('  Detecting Obsidian vault...'));
      const vaultPath = await detectObsidianVault();
      if (vaultPath) {
        console.log(`  Vault found: ${pc.green(vaultPath)}`);
        createObsidianSymlink(vaultPath, join(cwd, '.knowledge'));
        console.log(`  ${pc.green('+')} Obsidian symlink created`);
      } else {
        console.log(pc.yellow('  No Obsidian vault detected. Symlink skipped.'));
      }
    }

    // GitHub label creation
    if (!opts.skipLabels) {
      console.log(pc.cyan('  Setting up GitHub labels...'));
      await createGitHubLabels();
    }

    // Summary
    console.log('');
    console.log(pc.bold('Ground Control initialized!'));
    console.log(`  Platform:    ${pc.cyan(platform)}`);
    console.log(`  Main branch: ${pc.cyan(mainBranch)}`);
    console.log('');
    console.log(`Run ${pc.cyan('gc start')} to begin autonomous development.`);

    // Test scaffolding
    if (opts.tests) {
      console.log(pc.cyan('  Generating test scaffold...'));
      scaffoldTests(cwd, platform);
      console.log(`  ${pc.green('+')} Test scaffold generated`);
    }
  });
