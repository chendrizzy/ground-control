import { z } from "zod";

/**
 * Supervisor session configuration.
 * Controls polling intervals, health timeouts, and failure thresholds.
 */
export const SupervisorSchema = z.object({
  poll_interval_seconds: z.number().min(30).default(120),
  health_timeout_minutes: z.number().min(5).default(30),
  max_consecutive_failures: z.number().min(1).default(3),
  rate_limit_backoff_base_seconds: z.number().default(120),
  rate_limit_backoff_max_seconds: z.number().default(1800),
});

export type SupervisorConfig = z.infer<typeof SupervisorSchema>;

/**
 * Human activity detection configuration.
 * Controls lock file TTL, cooldown periods, and detection windows.
 */
export const HumanDetectionSchema = z.object({
  lock_file_ttl_hours: z.number().default(4),
  cooldown_seconds: z.number().min(0).default(300),
  short_poll_interval_seconds: z.number().default(30),
  recent_commit_window_minutes: z.number().default(10),
});

export type HumanDetectionConfig = z.infer<typeof HumanDetectionSchema>;

/**
 * Desktop notification configuration.
 * Controls whether notifications are sent and quiet hours.
 */
export const NotificationSchema = z.object({
  enabled: z.boolean().default(true),
  quiet_hours_start: z.number().min(0).max(23).optional(),
  quiet_hours_end: z.number().min(0).max(23).optional(),
});

export type NotificationConfig = z.infer<typeof NotificationSchema>;

/**
 * Top-level gc.config.json schema.
 * Maps config file sections to their respective schemas.
 *
 * Note: The config file uses "session" as the key name for supervisor settings,
 * matching the design spec schema (D-07).
 */
export const GcConfigSchema = z
  .object({
    session: SupervisorSchema.default({}),
    human_detection: HumanDetectionSchema.default({}),
    notifications: NotificationSchema.default({}),
  })
  .default({});

export type GcConfig = z.infer<typeof GcConfigSchema>;
