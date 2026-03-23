import { describe, it, expect, beforeEach, afterEach } from "vitest";
import { mkdirSync, writeFileSync, rmSync, existsSync } from "node:fs";
import { join } from "node:path";
import { execFileSync } from "node:child_process";
import { resolve } from "node:path";

/**
 * Mode detection logic tests.
 *
 * These tests validate the mode detection algorithm by creating temporary
 * device manifest directories and invoking the bash detect_mode function.
 *
 * Mode rules (per D-17/D-18/D-19/D-20):
 *   - SOLO: 0 or 1 ready manifests
 *   - PENDING: total >= 2 but ready < 2
 *   - COLLABORATIVE: 2+ ready manifests
 *
 * Note: execFileSync is used with bash as the executable and the script
 * passed via the -c argument array (no shell interpolation). All paths
 * are derived from import.meta.dirname (hardcoded, no user input).
 */

const repoRoot = resolve(import.meta.dirname, "../..");
const tmpBase = join(repoRoot, ".test-tmp-mode-detect");

function createManifest(
  dir: string,
  platform: string,
  status: "ready" | "offline" = "ready"
): void {
  const manifest = {
    platform,
    hostname: `test-${platform}`,
    initialized: "2026-03-23T09:00:00Z",
    gc_version: "0.1.0",
    dev_branch: `dev/${platform}`,
    status,
  };
  mkdirSync(dir, { recursive: true });
  writeFileSync(join(dir, `${platform}.json`), JSON.stringify(manifest));
}

/**
 * Helper that invokes detect_mode from mode-detect.sh using a temporary
 * devices directory. We override GC_DIR so the script reads manifests
 * from our test directory.
 *
 * Uses execFileSync with bash as the executable and the script passed
 * as a -c argument (no shell interpolation of parameters).
 */
function runDetectMode(testGcDir: string): string {
  // Normalize to forward slashes for bash compatibility on Windows
  const gcDirPosix = testGcDir.replace(/\\/g, "/");
  const repoRootPosix = repoRoot.replace(/\\/g, "/");
  const script = [
    `export GC_DIR="${gcDirPosix}"`,
    `export GC_LOG_LEVEL="ERROR"`,
    `export PLATFORM="windows"`,
    `source "${repoRootPosix}/.ground-control/scripts/config.sh"`,
    `source "${repoRootPosix}/.ground-control/scripts/mode-detect.sh"`,
    `detect_mode`,
  ].join(" && ");

  // Pass script as argument to bash -c (no shell interpolation of testGcDir)
  const result = execFileSync("bash", ["-c", script], {
    cwd: repoRoot,
    encoding: "utf-8",
    timeout: 10000,
  });
  return result.trim();
}

describe("mode detection logic", () => {
  beforeEach(() => {
    mkdirSync(tmpBase, { recursive: true });
  });

  afterEach(() => {
    if (existsSync(tmpBase)) {
      rmSync(tmpBase, { recursive: true, force: true });
    }
  });

  it("returns SOLO when no devices directory exists", () => {
    const gcDir = join(tmpBase, "no-devices");
    mkdirSync(gcDir, { recursive: true });
    const mode = runDetectMode(gcDir);
    expect(mode).toBe("SOLO");
  });

  it("returns SOLO when one manifest with status ready", () => {
    const gcDir = join(tmpBase, "one-ready");
    createManifest(join(gcDir, "devices"), "windows", "ready");
    const mode = runDetectMode(gcDir);
    expect(mode).toBe("SOLO");
  });

  it("returns COLLABORATIVE when two manifests both ready", () => {
    const gcDir = join(tmpBase, "two-ready");
    createManifest(join(gcDir, "devices"), "windows", "ready");
    createManifest(join(gcDir, "devices"), "macos", "ready");
    const mode = runDetectMode(gcDir);
    expect(mode).toBe("COLLABORATIVE");
  });

  it("returns PENDING when two manifests, one ready one offline", () => {
    const gcDir = join(tmpBase, "one-offline");
    createManifest(join(gcDir, "devices"), "windows", "ready");
    createManifest(join(gcDir, "devices"), "macos", "offline");
    const mode = runDetectMode(gcDir);
    expect(mode).toBe("PENDING");
  });

  it("returns COLLABORATIVE when three manifests, two ready one offline", () => {
    const gcDir = join(tmpBase, "three-mixed");
    createManifest(join(gcDir, "devices"), "windows", "ready");
    createManifest(join(gcDir, "devices"), "macos", "ready");
    createManifest(join(gcDir, "devices"), "linux", "offline");
    const mode = runDetectMode(gcDir);
    expect(mode).toBe("COLLABORATIVE");
  });

  it("returns SOLO when devices directory is empty (no .json files)", () => {
    const gcDir = join(tmpBase, "empty-devices");
    mkdirSync(join(gcDir, "devices"), { recursive: true });
    const mode = runDetectMode(gcDir);
    expect(mode).toBe("SOLO");
  });
});
