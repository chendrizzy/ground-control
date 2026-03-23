import { Command } from 'commander';
import { execa } from 'execa';
import pc from 'picocolors';

export const stopCommand = new Command('stop')
  .description('Stop the Ground Control supervisor tmux session')
  .option('-s, --session-name <name>', 'tmux session name', 'gc-supervisor')
  .action(async (opts) => {
    const sessionName = opts.sessionName;

    try {
      await execa('tmux', ['kill-session', '-t', sessionName]);
      console.log(pc.green(`Ground Control supervisor session "${sessionName}" stopped.`));
    } catch {
      console.warn(pc.yellow(`Warning: tmux session "${sessionName}" not found or already stopped.`));
    }
  });
