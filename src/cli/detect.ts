import { execa } from 'execa';
import { homedir } from 'node:os';
import { join, resolve } from 'node:path';
import { readFileSync, existsSync, symlinkSync, lstatSync, readlinkSync } from 'node:fs';
import pc from 'picocolors';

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
 * Detect the Obsidian vault location.
 * Priority: obsidian.json config (open vault first, then most recent) -> default paths.
 * Never throws -- returns null on any error.
 */
export async function detectObsidianVault(): Promise<string | null> {
  try {
    // Step 1: Try reading Obsidian's config file for known vault paths
    const configPath = getObsidianConfigPath();
    if (configPath && existsSync(configPath)) {
      try {
        const raw = readFileSync(configPath, 'utf-8');
        const config = JSON.parse(raw) as {
          vaults?: Record<string, { path: string; ts: number; open?: boolean }>;
        };
        if (config.vaults) {
          const entries = Object.values(config.vaults);

          // Prefer open vault
          const openVault = entries.find((v) => v.open === true);
          if (openVault && existsSync(openVault.path)) {
            return openVault.path;
          }

          // Fallback to most recent by timestamp
          const sorted = entries
            .filter((v) => existsSync(v.path))
            .sort((a, b) => (b.ts ?? 0) - (a.ts ?? 0));
          if (sorted.length > 0) {
            return sorted[0].path;
          }
        }
      } catch {
        // Config parse failed -- fall through to default paths
      }
    }

    // Step 2: Check platform-specific default paths
    const defaults = getDefaultVaultPaths();
    for (const p of defaults) {
      if (existsSync(p)) {
        return p;
      }
    }

    // Step 3: No vault found
    return null;
  } catch {
    return null;
  }
}

/**
 * Get the path to Obsidian's config file based on the current platform.
 */
function getObsidianConfigPath(): string | null {
  const home = homedir();
  switch (process.platform) {
    case 'win32':
      return join(process.env.APPDATA || join(home, 'AppData', 'Roaming'), 'obsidian', 'obsidian.json');
    case 'darwin':
      return join(home, 'Library', 'Application Support', 'obsidian', 'obsidian.json');
    case 'linux':
      return join(home, '.config', 'obsidian', 'obsidian.json');
    default:
      return null;
  }
}

/**
 * Get default Obsidian vault paths for the current platform.
 */
function getDefaultVaultPaths(): string[] {
  const home = homedir();
  switch (process.platform) {
    case 'win32':
      return [
        join(home, 'OneDrive', 'Obsidian'),
        join(home, 'Dropbox', 'Obsidian'),
        join(home, 'Documents', 'Obsidian'),
        join(home, 'Obsidian'),
      ];
    case 'darwin':
      return [
        join(home, 'Library', 'Mobile Documents', 'iCloud~md~obsidian', 'Documents'),
        join(home, 'Dropbox', 'Obsidian'),
        join(home, 'Documents', 'Obsidian'),
        join(home, 'Obsidian'),
      ];
    default:
      return [
        join(home, 'Documents', 'Obsidian'),
        join(home, 'Obsidian'),
      ];
  }
}

/**
 * Create a symlink from the Obsidian vault to the knowledge directory.
 * Uses junction on Windows (no admin required), dir symlink elsewhere.
 * Never throws -- prints warning on failure.
 */
export function createObsidianSymlink(vaultPath: string, knowledgeDir: string): void {
  const linkPath = join(vaultPath, 'ground-control-knowledge');

  try {
    // Check if symlink already exists
    try {
      const stats = lstatSync(linkPath);
      if (stats.isSymbolicLink() || stats.isDirectory()) {
        // Check if it points to the same target
        try {
          const currentTarget = readlinkSync(linkPath);
          if (resolve(currentTarget) === resolve(knowledgeDir)) {
            // Same target -- skip silently
            return;
          }
        } catch {
          // readlinkSync failed (might be a junction on Windows) -- check via resolve
        }
        console.log(pc.yellow('  Warning: Obsidian symlink already exists with different target. Skipping.'));
        return;
      }
    } catch {
      // lstatSync threw -- symlink does not exist, proceed to create
    }

    const symlinkType = process.platform === 'win32' ? 'junction' : 'dir';
    symlinkSync(resolve(knowledgeDir), linkPath, symlinkType);
  } catch {
    console.log(pc.yellow('  Warning: Could not create Obsidian symlink.'));
  }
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
