import { Command } from 'commander';
import { execa } from 'execa';
import fsExtra from 'fs-extra';
const { readJsonSync } = fsExtra;
import pc from 'picocolors';
import { join } from 'node:path';

export const statusCommand = new Command('status')
  .description('Show Ground Control supervisor status')
  .option('-s, --session-name <name>', 'tmux session name', 'gc-supervisor')
  .action(async (opts) => {
    const sessionName = opts.sessionName;
    const cwd = process.cwd();

    // Check supervisor status
    let supervisorRunning = false;
    try {
      await execa('tmux', ['has-session', '-t', sessionName]);
      supervisorRunning = true;
    } catch {
      // Session not running
    }

    // Read config if it exists
    let mode = 'unknown';
    try {
      const config = readJsonSync(join(cwd, 'gc.config.json'));
      mode = config?.bootstrap?.mode ?? 'solo';
    } catch {
      // Config not found or invalid
    }

    // Detect platform
    const platformMap: Record<string, string> = {
      win32: 'windows',
      darwin: 'macos',
      linux: 'linux',
    };
    const platform = platformMap[process.platform] ?? process.platform;

    // Print status
    console.log(pc.bold('Ground Control Status'));
    console.log('');
    console.log(`  Supervisor: ${supervisorRunning ? pc.green('running') : pc.red('stopped')}`);
    console.log(`  Session:    ${pc.cyan(sessionName)}`);
    console.log(`  Mode:       ${mode}`);
    console.log(`  Platform:   ${platform}`);
  });
