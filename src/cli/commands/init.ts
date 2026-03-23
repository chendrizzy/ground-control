import { Command } from 'commander';

// Stub — full implementation in Task 2
export const initCommand = new Command('init')
  .description('Initialize Ground Control in a repository')
  .option('-f, --force', 'Overwrite existing Ground Control files')
  .option('--tests', 'Include test scaffolding')
  .option('--skip-labels', 'Skip GitHub label creation')
  .option('--skip-obsidian', 'Skip Obsidian vault detection')
  .action(async () => {
    console.log('gc init — not yet implemented');
  });
