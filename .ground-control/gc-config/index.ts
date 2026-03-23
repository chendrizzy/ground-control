#!/usr/bin/env npx tsx
/**
 * gc-config CLI helper
 *
 * Reads gc.config.json, validates with Zod schemas, and outputs
 * eval-able KEY=VALUE pairs for bash consumption.
 *
 * Usage:
 *   npx tsx .ground-control/gc-config/index.ts get supervisor
 *   npx tsx .ground-control/gc-config/index.ts get human_detection
 *   npx tsx .ground-control/gc-config/index.ts get notifications
 *
 * In bash:
 *   eval $(npx tsx .ground-control/gc-config/index.ts get supervisor)
 *   echo $POLL_INTERVAL_SECONDS  # => 120
 */

import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { GcConfigSchema, type GcConfig } from "./schema.js";

const VALID_SECTIONS = ["supervisor", "human_detection", "notifications", "team_lead", "bootstrap", "lock", "audit", "vault", "feedback", "validation"] as const;
type SectionName = (typeof VALID_SECTIONS)[number];

/**
 * Maps CLI section names to config object keys.
 * "supervisor" maps to "session" in the config file (per D-05/D-07).
 */
function getSectionData(
  config: GcConfig,
  section: SectionName
): Record<string, unknown> {
  switch (section) {
    case "supervisor":
      return config.session;
    case "human_detection":
      return config.human_detection;
    case "notifications":
      return config.notifications;
    case "team_lead":
      return config.team_lead;
    case "bootstrap":
      return config.bootstrap;
    case "lock":
      return config.lock;
    case "audit":
      return config.audit;
    case "vault":
      return config.vault;
    case "feedback":
      return config.feedback;
    case "validation":
      return config.validation;
  }
}

/**
 * Converts a config section to KEY=VALUE lines suitable for bash eval.
 * Keys are uppercased. String values are quoted. Booleans and numbers are bare.
 */
function toKeyValueLines(data: Record<string, unknown>): string[] {
  const lines: string[] = [];

  for (const [key, value] of Object.entries(data)) {
    const envKey = key.toUpperCase();

    if (value === undefined || value === null) {
      continue;
    }

    if (typeof value === "string") {
      // Quote strings for safe bash eval
      const escaped = value.replace(/'/g, "'\\''");
      lines.push(`${envKey}='${escaped}'`);
    } else if (typeof value === "boolean") {
      lines.push(`${envKey}=${value}`);
    } else {
      lines.push(`${envKey}=${value}`);
    }
  }

  return lines;
}

function main(): void {
  const args = process.argv.slice(2);

  if (args.length < 2 || args[0] !== "get") {
    process.stderr.write(
      "Usage: gc-config get <section>\n" +
        `Valid sections: ${VALID_SECTIONS.join(", ")}\n`
    );
    process.exit(1);
  }

  const sectionArg = args[1];

  if (!VALID_SECTIONS.includes(sectionArg as SectionName)) {
    process.stderr.write(`Unknown section: ${sectionArg}\n`);
    process.exit(1);
  }

  const section = sectionArg as SectionName;

  // Read gc.config.json from cwd (or path override via third arg)
  const configPath = args[2]
    ? resolve(args[2])
    : resolve(process.cwd(), "gc.config.json");

  let rawConfig: unknown = {};

  try {
    const content = readFileSync(configPath, "utf-8");
    rawConfig = JSON.parse(content);
  } catch {
    // Missing file = empty object = all defaults (per D-08)
  }

  // Validate with Zod schema
  let config: GcConfig;
  try {
    config = GcConfigSchema.parse(rawConfig);
  } catch (err) {
    process.stderr.write(`Config validation error: ${String(err)}\n`);
    process.exit(1);
  }

  const data = getSectionData(config, section);
  const lines = toKeyValueLines(data);

  for (const line of lines) {
    process.stdout.write(line + "\n");
  }
}

main();
