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
 * Device manifest schema.
 * Each device writes a manifest to .ground-control/devices/{platform}.json
 * during bootstrap. Used for mode detection (Solo/Pending/Collaborative).
 * Per D-16: { platform, hostname, initialized, gc_version, dev_branch, status }
 */
export const DeviceManifestSchema = z.object({
  platform: z.enum(["windows", "macos", "linux"]),
  hostname: z.string().min(1),
  initialized: z.string().datetime(),
  gc_version: z.string(),
  dev_branch: z.string(),
  status: z.enum(["ready", "offline"]).default("ready"),
});

export type DeviceManifest = z.infer<typeof DeviceManifestSchema>;

/**
 * Team lead configuration.
 * Controls timeout and max turn limits for each teammate type.
 */
export const TeamLeadConfigSchema = z.object({
  developer_timeout_seconds: z.number().min(60).default(900),
  auditor_timeout_seconds: z.number().min(60).default(300),
  researcher_timeout_seconds: z.number().min(60).default(300),
  developer_max_turns: z.number().min(10).default(200),
  auditor_max_turns: z.number().min(5).default(50),
  researcher_max_turns: z.number().min(5).default(50),
});

export type TeamLeadConfig = z.infer<typeof TeamLeadConfigSchema>;

/**
 * Bootstrap configuration.
 * Controls operational mode detection.
 * Per D-17/D-18/D-19/D-20: Solo, Pending, Collaborative modes.
 */
export const BootstrapConfigSchema = z.object({
  mode: z.enum(["solo", "pending", "collaborative"]).default("solo"),
});

export type BootstrapConfig = z.infer<typeof BootstrapConfigSchema>;

/**
 * Lock file schema.
 * Validates the contents of .planning/shared-lock.json.
 * Per D-02: { owner, type, created, ttl_minutes, files, reason }
 */
export const LockFileSchema = z.object({
  owner: z.string().min(1),
  type: z.enum(["autonomous", "human"]),
  created: z.string().datetime(),
  ttl_minutes: z.number().min(1),
  files: z.array(z.string()),
  reason: z.string(),
});

export type LockFile = z.infer<typeof LockFileSchema>;

/**
 * Lock configuration schema.
 * Configurable TTL values for the shared code lock protocol.
 * Per D-04: autonomous=15min, human=4h, inactivity=10min defaults.
 */
export const LockConfigSchema = z.object({
  autonomous_ttl_minutes: z.number().min(5).default(15),
  human_ttl_minutes: z.number().min(30).default(240),
  inactivity_timeout_minutes: z.number().min(5).default(10),
});

export type LockConfig = z.infer<typeof LockConfigSchema>;

/**
 * Audit configuration schema.
 * Controls cross-platform audit behavior.
 */
export const AuditConfigSchema = z.object({
  max_commits_per_audit: z.number().min(1).default(50),
});

export type AuditConfig = z.infer<typeof AuditConfigSchema>;

/**
 * Knowledge vault configuration.
 * Controls staleness thresholds, archival timing, and restructure triggers.
 * Per D-15, D-17: configurable vault lifecycle parameters.
 */
export const VaultConfigSchema = z.object({
  enabled: z.boolean().default(true),
  stale_days: z.number().min(1).default(30),
  archive_days: z.number().min(1).default(90),
  restructure_threshold: z.number().min(2).default(5),
});

export type VaultConfig = z.infer<typeof VaultConfigSchema>;

/**
 * Feedback configuration.
 * Controls issue intake and autonomous triage behavior.
 */
export const FeedbackConfigSchema = z.object({
  enabled: z.boolean().default(true),
  github_repo: z.string().optional(),
  auto_triage: z.boolean().default(true),
  triage_timeout_seconds: z.number().min(10).default(60),
});

export type FeedbackConfig = z.infer<typeof FeedbackConfigSchema>;

/**
 * Validation configuration.
 * Controls visual diff thresholds, UAT queue limits, and baseline storage.
 */
export const ValidationConfigSchema = z.object({
  enabled: z.boolean().default(true),
  visual_diff_threshold: z.number().min(0).max(1).default(0.02),
  uat_queue_threshold: z.number().min(1).default(5),
  baselines_dir: z.string().default('.ground-control/visual-baselines'),
});

export type ValidationConfig = z.infer<typeof ValidationConfigSchema>;

/**
 * UAT queue item schema.
 * Each item represents something that needs human verification.
 * Per D-18: items collected in .ground-control/uat-queue.json.
 */
export const UatItemSchema = z.object({
  id: z.string().min(1),
  description: z.string().min(1),
  type: z.enum(["functional", "visual", "interaction", "integration"]),
  source: z.string(),
  platform: z.enum(["windows", "macos", "linux", "all"]),
  created: z.string().datetime(),
  status: z.enum(["pending", "passed", "failed"]).default("pending"),
  failureReason: z.string().optional(),
  issueNumber: z.number().optional(),
});

export type UatItem = z.infer<typeof UatItemSchema>;

export const UatQueueSchema = z.array(UatItemSchema);
export type UatQueue = z.infer<typeof UatQueueSchema>;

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
    team_lead: TeamLeadConfigSchema.default({}),
    bootstrap: BootstrapConfigSchema.default({}),
    lock: LockConfigSchema.default({}),
    audit: AuditConfigSchema.default({}),
    vault: VaultConfigSchema.default({}),
    feedback: FeedbackConfigSchema.default({}),
    validation: ValidationConfigSchema.default({}),
  })
  .default({});

export type GcConfig = z.infer<typeof GcConfigSchema>;
