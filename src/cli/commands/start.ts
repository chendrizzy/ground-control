import { Command } from 'commander';
import { execa } from 'execa';
import pc from 'picocolors';

export const startCommand = new Command('start')
  .description('Launch Ground Control supervisor in a tmux session')
  .option('-s, --session-name <name>', 'tmux session name', 'gc-supervisor')
  .action(async (opts) => {
    const sessionName = opts.sessionName;

    // Check if tmux is available
    try {
      await execa('which', ['tmux']);
    } catch {
      console.error(pc.red('Error: tmux is not installed or not in PATH.'));
      console.error(pc.red('Install tmux to use Ground Control supervisor.'));
      process.exit(1);
    }

    // Check if session already exists
    try {
      await execa('tmux', ['has-session', '-t', sessionName]);
      console.error(pc.red(`Error: tmux session "${sessionName}" is already running.`));
      console.error(pc.red('Use "gc stop" first, or specify a different --session-name.'));
      process.exit(1);
    } catch {
      // Session doesn't exist — good, we can create it
    }

    // Launch supervisor in tmux session
    try {
      await execa('tmux', [
        'new-session', '-d', '-s', sessionName,
        'bash', '.ground-control/scripts/supervisor.sh',
      ]);
      console.log(pc.green(`Ground Control supervisor started in tmux session "${sessionName}".`));
      console.log(`Attach with: ${pc.cyan(`tmux attach -t ${sessionName}`)}`);
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      console.error(pc.red(`Failed to start supervisor: ${message}`));
      process.exit(1);
    }
  });
