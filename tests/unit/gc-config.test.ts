import { describe, it, expect } from "vitest";
import { execSync } from "node:child_process";
import { resolve } from "node:path";
import {
  SupervisorSchema,
  HumanDetectionSchema,
  NotificationSchema,
  GcConfigSchema,
} from "../../.ground-control/gc-config/schema.js";

describe("gc-config schemas", () => {
  describe("SupervisorSchema", () => {
    it("produces defaults with correct values when parsing empty object", () => {
      const result = SupervisorSchema.parse({});
      expect(result.poll_interval_seconds).toBe(120);
      expect(result.health_timeout_minutes).toBe(30);
      expect(result.max_consecutive_failures).toBe(3);
      expect(result.rate_limit_backoff_base_seconds).toBe(120);
      expect(result.rate_limit_backoff_max_seconds).toBe(1800);
    });

    it("throws ZodError for invalid values", () => {
      expect(() =>
        SupervisorSchema.parse({ poll_interval_seconds: -1 })
      ).toThrow();
    });

    it("rejects poll_interval_seconds below minimum of 30", () => {
      expect(() =>
        SupervisorSchema.parse({ poll_interval_seconds: 10 })
      ).toThrow();
    });

    it("accepts valid custom values", () => {
      const result = SupervisorSchema.parse({
        poll_interval_seconds: 60,
        health_timeout_minutes: 15,
        max_consecutive_failures: 5,
      });
      expect(result.poll_interval_seconds).toBe(60);
      expect(result.health_timeout_minutes).toBe(15);
      expect(result.max_consecutive_failures).toBe(5);
    });
  });

  describe("HumanDetectionSchema", () => {
    it("produces defaults with correct values when parsing empty object", () => {
      const result = HumanDetectionSchema.parse({});
      expect(result.lock_file_ttl_hours).toBe(4);
      expect(result.cooldown_seconds).toBe(300);
      expect(result.short_poll_interval_seconds).toBe(30);
      expect(result.recent_commit_window_minutes).toBe(10);
    });
  });

  describe("NotificationSchema", () => {
    it("produces defaults with enabled=true", () => {
      const result = NotificationSchema.parse({});
      expect(result.enabled).toBe(true);
      expect(result.quiet_hours_start).toBeUndefined();
      expect(result.quiet_hours_end).toBeUndefined();
    });

    it("rejects quiet_hours_start outside 0-23 range", () => {
      expect(() =>
        NotificationSchema.parse({ quiet_hours_start: 25 })
      ).toThrow();
    });
  });

  describe("GcConfigSchema", () => {
    it("produces all nested defaults without error when parsing empty object", () => {
      const result = GcConfigSchema.parse({});
      expect(result.session.poll_interval_seconds).toBe(120);
      expect(result.human_detection.lock_file_ttl_hours).toBe(4);
      expect(result.notifications.enabled).toBe(true);
    });

    it("allows partial override while keeping other defaults", () => {
      const result = GcConfigSchema.parse({
        session: { poll_interval_seconds: 60 },
      });
      expect(result.session.poll_interval_seconds).toBe(60);
      expect(result.session.health_timeout_minutes).toBe(30);
      expect(result.human_detection.cooldown_seconds).toBe(300);
    });
  });
});

describe("gc-config CLI", () => {
  const repoRoot = resolve(import.meta.dirname, "../..");
  const gcConfigPath = resolve(
    repoRoot,
    ".ground-control/gc-config/index.ts"
  );

  it("outputs KEY=VALUE lines for supervisor section including POLL_INTERVAL_SECONDS=120", () => {
    // Use shell:true for cross-platform npx resolution (npx is a .cmd on Windows)
    const stdout = execSync(
      `npx tsx "${gcConfigPath}" get supervisor`,
      { cwd: repoRoot, encoding: "utf-8", timeout: 15000 },
    );

    const lines = stdout.trim().split(/\r?\n/);

    // Each line should be KEY=VALUE format
    for (const line of lines) {
      expect(line).toMatch(/^[A-Z_]+=.+$/);
    }

    // Should contain the specific default value
    expect(lines).toContain("POLL_INTERVAL_SECONDS=120");
    expect(lines).toContain("HEALTH_TIMEOUT_MINUTES=30");
    expect(lines).toContain("MAX_CONSECUTIVE_FAILURES=3");
  });

  it("outputs KEY=VALUE lines for human_detection section", () => {
    const stdout = execSync(
      `npx tsx "${gcConfigPath}" get human_detection`,
      { cwd: repoRoot, encoding: "utf-8", timeout: 15000 },
    );

    const lines = stdout.trim().split(/\r?\n/);
    expect(lines).toContain("LOCK_FILE_TTL_HOURS=4");
    expect(lines).toContain("COOLDOWN_SECONDS=300");
  });

  it("exits with error for unknown section", () => {
    expect(() =>
      execSync(
        `npx tsx "${gcConfigPath}" get nonexistent`,
        { cwd: repoRoot, encoding: "utf-8", timeout: 15000 },
      )
    ).toThrow();
  });
});
