import { describe, it, expect } from "vitest";
import { execSync } from "node:child_process";
import { resolve } from "node:path";
import {
  DeviceManifestSchema,
  TeamLeadConfigSchema,
  BootstrapConfigSchema,
  GcConfigSchema,
} from "../../.ground-control/gc-config/schema.js";

describe("DeviceManifestSchema", () => {
  const validManifest = {
    platform: "windows" as const,
    hostname: "DEV-PC",
    initialized: "2026-03-23T09:00:00Z",
    gc_version: "0.1.0",
    dev_branch: "dev/windows",
    status: "ready" as const,
  };

  it("parses valid manifest with all fields", () => {
    const result = DeviceManifestSchema.parse(validManifest);
    expect(result.platform).toBe("windows");
    expect(result.hostname).toBe("DEV-PC");
    expect(result.initialized).toBe("2026-03-23T09:00:00Z");
    expect(result.gc_version).toBe("0.1.0");
    expect(result.dev_branch).toBe("dev/windows");
    expect(result.status).toBe("ready");
  });

  it("defaults status to 'ready' when omitted", () => {
    const { status, ...withoutStatus } = validManifest;
    const result = DeviceManifestSchema.parse(withoutStatus);
    expect(result.status).toBe("ready");
  });

  it("rejects missing platform field", () => {
    const { platform, ...withoutPlatform } = validManifest;
    expect(() => DeviceManifestSchema.parse(withoutPlatform)).toThrow();
  });

  it("rejects empty hostname", () => {
    expect(() =>
      DeviceManifestSchema.parse({ ...validManifest, hostname: "" })
    ).toThrow();
  });

  it("rejects invalid status value 'unknown'", () => {
    expect(() =>
      DeviceManifestSchema.parse({ ...validManifest, status: "unknown" })
    ).toThrow();
  });
});

describe("TeamLeadConfigSchema", () => {
  it("parses empty object with all defaults", () => {
    const result = TeamLeadConfigSchema.parse({});
    expect(result.developer_timeout_seconds).toBe(900);
    expect(result.auditor_timeout_seconds).toBe(300);
    expect(result.researcher_timeout_seconds).toBe(300);
    expect(result.developer_max_turns).toBe(200);
    expect(result.auditor_max_turns).toBe(50);
    expect(result.researcher_max_turns).toBe(50);
  });
});

describe("BootstrapConfigSchema", () => {
  it("defaults mode to 'solo'", () => {
    const result = BootstrapConfigSchema.parse({});
    expect(result.mode).toBe("solo");
  });
});

describe("Extended GcConfigSchema", () => {
  it("parses empty object and includes team_lead and bootstrap sections with defaults", () => {
    const result = GcConfigSchema.parse({});
    expect(result.team_lead).toBeDefined();
    expect(result.team_lead.developer_timeout_seconds).toBe(900);
    expect(result.team_lead.auditor_timeout_seconds).toBe(300);
    expect(result.bootstrap).toBeDefined();
    expect(result.bootstrap.mode).toBe("solo");
  });
});

describe("gc-config CLI extensions", () => {
  const repoRoot = resolve(import.meta.dirname, "../..");
  const gcConfigPath = resolve(
    repoRoot,
    ".ground-control/gc-config/index.ts"
  );

  // Note: execSync used here with hardcoded paths only (no user input),
  // safe for test harness. Matches existing pattern in gc-config.test.ts.
  it("outputs KEY=VALUE lines for team_lead section including DEVELOPER_TIMEOUT_SECONDS=900", () => {
    const stdout = execSync(
      `npx tsx "${gcConfigPath}" get team_lead`,
      { cwd: repoRoot, encoding: "utf-8", timeout: 15000 },
    );

    const lines = stdout.trim().split(/\r?\n/);
    expect(lines).toContain("DEVELOPER_TIMEOUT_SECONDS=900");
    expect(lines).toContain("AUDITOR_TIMEOUT_SECONDS=300");
    expect(lines).toContain("RESEARCHER_TIMEOUT_SECONDS=300");
    expect(lines).toContain("DEVELOPER_MAX_TURNS=200");
    expect(lines).toContain("AUDITOR_MAX_TURNS=50");
    expect(lines).toContain("RESEARCHER_MAX_TURNS=50");
  });

  it("outputs KEY=VALUE lines for bootstrap section including MODE='solo'", () => {
    const stdout = execSync(
      `npx tsx "${gcConfigPath}" get bootstrap`,
      { cwd: repoRoot, encoding: "utf-8", timeout: 15000 },
    );

    const lines = stdout.trim().split(/\r?\n/);
    expect(lines).toContain("MODE='solo'");
  });
});
