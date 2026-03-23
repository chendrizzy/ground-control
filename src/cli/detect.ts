import { execa } from 'execa';

/**
 * Detect the current platform.
 * Maps process.platform to Ground Control platform names.
 */
export function detectPlatform(): 'windows' | 'macos' | 'linux' {
  const map: Record<string, 'windows' | 'macos' | 'linux'> = {
    win32: 'windows',
    darwin: 'macos',
    linux: 'linux',
  };
  return map[process.platform] ?? 'linux';
}

/**
 * Detect the main branch name from the remote.
 * Falls back to "main" if detection fails.
 */
export async function detectMainBranch(): Promise<string> {
  try {
    const { stdout } = await execa('git', ['symbolic-ref', 'refs/remotes/origin/HEAD']);
    // stdout is like "refs/remotes/origin/main" or "refs/remotes/origin/master"
    return stdout.trim().replace('refs/remotes/origin/', '');
  } catch {
    // Fallback: try to check if master or main exists locally
    try {
      await execa('git', ['rev-parse', '--verify', 'master']);
      return 'master';
    } catch {
      return 'main';
    }
  }
}

/**
 * Detect the git repository root directory.
 * Falls back to cwd if not in a git repo.
 */
export async function detectGitRoot(): Promise<string> {
  try {
    const { stdout } = await execa('git', ['rev-parse', '--show-toplevel']);
    return stdout.trim();
  } catch {
    return process.cwd();
  }
}
