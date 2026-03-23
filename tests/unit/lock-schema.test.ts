import { describe, it, expect } from "vitest";
import {
  LockFileSchema,
  LockConfigSchema,
  AuditConfigSchema,
  GcConfigSchema,
} from "../../.ground-control/gc-config/schema.js";

describe("LockFileSchema", () => {
  const validLock = {
    owner: "windows",
    type: "autonomous" as const,
    created: "2026-03-23T10:00:00Z",
    ttl_minutes: 15,
    files: ["src/shared/utils.ts", "src/shared/types.ts"],
    reason: "Modifying shared utility functions",
  };

  it("parses valid lock file with all fields", () => {
    const result = LockFileSchema.parse(validLock);
    expect(result.owner).toBe("windows");
    expect(result.type).toBe("autonomous");
    expect(result.ttl_minutes).toBe(15);
    expect(result.files).toHaveLength(2);
  });

  it("accepts human lock type", () => {
    const result = LockFileSchema.parse({ ...validLock, type: "human" });
    expect(result.type).toBe("human");
  });

  it("rejects empty owner", () => {
    expect(() => LockFileSchema.parse({ ...validLock, owner: "" })).toThrow();
  });

  it("rejects invalid type value", () => {
    expect(() => LockFileSchema.parse({ ...validLock, type: "bot" })).toThrow();
  });

  it("rejects ttl_minutes less than 1", () => {
    expect(() => LockFileSchema.parse({ ...validLock, ttl_minutes: 0 })).toThrow();
  });

  it("rejects non-datetime created field", () => {
    expect(() => LockFileSchema.parse({ ...validLock, created: "not-a-date" })).toThrow();
  });

  it("accepts empty files array", () => {
    const result = LockFileSchema.parse({ ...validLock, files: [] });
    expect(result.files).toHaveLength(0);
  });

  // LOCK-08: symmetry guarantee -- schema doesn't hardcode platform names
  it("accepts any platform string as owner (symmetry)", () => {
    for (const platform of ["windows", "macos", "linux", "custom-device"]) {
      const result = LockFileSchema.parse({ ...validLock, owner: platform });
      expect(result.owner).toBe(platform);
    }
  });
});

describe("LockConfigSchema", () => {
  it("parses empty object with all defaults (D-04)", () => {
    const result = LockConfigSchema.parse({});
    expect(result.autonomous_ttl_minutes).toBe(15);
    expect(result.human_ttl_minutes).toBe(240);
    expect(result.inactivity_timeout_minutes).toBe(10);
  });

  it("allows overriding TTL values", () => {
    const result = LockConfigSchema.parse({ autonomous_ttl_minutes: 30, human_ttl_minutes: 480 });
    expect(result.autonomous_ttl_minutes).toBe(30);
    expect(result.human_ttl_minutes).toBe(480);
  });

  it("rejects autonomous_ttl below minimum (5)", () => {
    expect(() => LockConfigSchema.parse({ autonomous_ttl_minutes: 2 })).toThrow();
  });

  it("rejects human_ttl below minimum (30)", () => {
    expect(() => LockConfigSchema.parse({ human_ttl_minutes: 10 })).toThrow();
  });
});

describe("AuditConfigSchema", () => {
  it("parses empty object with defaults", () => {
    const result = AuditConfigSchema.parse({});
    expect(result.max_commits_per_audit).toBe(50);
  });

  it("rejects max_commits below 1", () => {
    expect(() => AuditConfigSchema.parse({ max_commits_per_audit: 0 })).toThrow();
  });
});

describe("GcConfigSchema with lock and audit sections", () => {
  it("includes lock section with defaults when omitted", () => {
    const result = GcConfigSchema.parse({});
    expect(result.lock.autonomous_ttl_minutes).toBe(15);
    expect(result.lock.human_ttl_minutes).toBe(240);
    expect(result.lock.inactivity_timeout_minutes).toBe(10);
  });

  it("includes audit section with defaults when omitted", () => {
    const result = GcConfigSchema.parse({});
    expect(result.audit.max_commits_per_audit).toBe(50);
  });

  it("accepts custom lock config in full config", () => {
    const result = GcConfigSchema.parse({ lock: { autonomous_ttl_minutes: 20 } });
    expect(result.lock.autonomous_ttl_minutes).toBe(20);
    expect(result.lock.human_ttl_minutes).toBe(240); // default preserved
  });
});
