import { describe, it, expect } from "vitest";
import {
  VaultConfigSchema,
  GcConfigSchema,
} from "../../.ground-control/gc-config/schema.js";

describe("VaultConfigSchema", () => {
  it("parses empty object with all defaults", () => {
    const result = VaultConfigSchema.parse({});
    expect(result.enabled).toBe(true);
    expect(result.stale_days).toBe(30);
    expect(result.archive_days).toBe(90);
    expect(result.restructure_threshold).toBe(5);
  });

  it("allows overriding stale_days while keeping other defaults", () => {
    const result = VaultConfigSchema.parse({ stale_days: 14 });
    expect(result.stale_days).toBe(14);
    expect(result.enabled).toBe(true);
    expect(result.archive_days).toBe(90);
    expect(result.restructure_threshold).toBe(5);
  });

  it("rejects stale_days of 0 (min 1)", () => {
    expect(() => VaultConfigSchema.parse({ stale_days: 0 })).toThrow();
  });

  it("rejects restructure_threshold of 1 (min 2)", () => {
    expect(() =>
      VaultConfigSchema.parse({ restructure_threshold: 1 })
    ).toThrow();
  });
});

describe("GcConfigSchema with vault section", () => {
  it("includes vault section with defaults when omitted", () => {
    const result = GcConfigSchema.parse({});
    expect(result.vault.enabled).toBe(true);
    expect(result.vault.stale_days).toBe(30);
    expect(result.vault.archive_days).toBe(90);
    expect(result.vault.restructure_threshold).toBe(5);
  });

  it("preserves custom vault config", () => {
    const result = GcConfigSchema.parse({ vault: { stale_days: 7 } });
    expect(result.vault.stale_days).toBe(7);
    expect(result.vault.enabled).toBe(true);
    expect(result.vault.archive_days).toBe(90);
    expect(result.vault.restructure_threshold).toBe(5);
  });
});
