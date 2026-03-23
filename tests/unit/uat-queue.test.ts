import { describe, it, expect } from "vitest";
import {
  UatItemSchema,
  UatQueueSchema,
} from "../../.ground-control/gc-config/schema.js";

const validItem = {
  id: "uat-1234567890-42",
  description: "Verify button alignment on dashboard",
  type: "functional" as const,
  source: "phase-05-plan-04",
  platform: "all" as const,
  created: "2026-03-23T12:00:00.000Z",
  status: "pending" as const,
};

describe("UatItemSchema", () => {
  it("validates a correct item", () => {
    const result = UatItemSchema.parse(validItem);
    expect(result.id).toBe("uat-1234567890-42");
    expect(result.description).toBe("Verify button alignment on dashboard");
    expect(result.type).toBe("functional");
    expect(result.source).toBe("phase-05-plan-04");
    expect(result.platform).toBe("all");
    expect(result.status).toBe("pending");
  });

  it("rejects missing required fields", () => {
    // Missing id
    expect(() =>
      UatItemSchema.parse({ ...validItem, id: undefined })
    ).toThrow();

    // Missing description
    expect(() =>
      UatItemSchema.parse({ ...validItem, description: undefined })
    ).toThrow();

    // Missing type
    expect(() =>
      UatItemSchema.parse({ ...validItem, type: undefined })
    ).toThrow();

    // Missing source
    expect(() =>
      UatItemSchema.parse({ ...validItem, source: undefined })
    ).toThrow();

    // Missing platform
    expect(() =>
      UatItemSchema.parse({ ...validItem, platform: undefined })
    ).toThrow();

    // Missing created
    expect(() =>
      UatItemSchema.parse({ ...validItem, created: undefined })
    ).toThrow();
  });

  it("defaults status to pending when omitted", () => {
    const { status, ...itemWithoutStatus } = validItem;
    const result = UatItemSchema.parse(itemWithoutStatus);
    expect(result.status).toBe("pending");
  });

  it("validates type enum values", () => {
    // Valid types
    for (const t of ["functional", "visual", "interaction", "integration"]) {
      expect(() =>
        UatItemSchema.parse({ ...validItem, type: t })
      ).not.toThrow();
    }

    // Invalid type
    expect(() =>
      UatItemSchema.parse({ ...validItem, type: "other" })
    ).toThrow();
  });

  it("validates platform enum values", () => {
    // Valid platforms
    for (const p of ["windows", "macos", "linux", "all"]) {
      expect(() =>
        UatItemSchema.parse({ ...validItem, platform: p })
      ).not.toThrow();
    }

    // Invalid platform
    expect(() =>
      UatItemSchema.parse({ ...validItem, platform: "unknown" })
    ).toThrow();
  });

  it("validates optional fields", () => {
    // With optional fields
    const withOptional = {
      ...validItem,
      failureReason: "Visual regression detected",
      issueNumber: 42,
    };
    const result = UatItemSchema.parse(withOptional);
    expect(result.failureReason).toBe("Visual regression detected");
    expect(result.issueNumber).toBe(42);

    // Without optional fields
    const withoutOptional = UatItemSchema.parse(validItem);
    expect(withoutOptional.failureReason).toBeUndefined();
    expect(withoutOptional.issueNumber).toBeUndefined();
  });
});

describe("UatQueueSchema", () => {
  it("validates an empty array", () => {
    const result = UatQueueSchema.parse([]);
    expect(result).toEqual([]);
  });

  it("validates an array of valid items", () => {
    const items = [
      validItem,
      {
        ...validItem,
        id: "uat-9999999999-99",
        description: "Check login flow",
        type: "integration" as const,
        platform: "windows" as const,
      },
    ];
    const result = UatQueueSchema.parse(items);
    expect(result).toHaveLength(2);
    expect(result[0].id).toBe("uat-1234567890-42");
    expect(result[1].id).toBe("uat-9999999999-99");
  });

  it("rejects a non-array (single object)", () => {
    expect(() => UatQueueSchema.parse(validItem)).toThrow();
  });
});
