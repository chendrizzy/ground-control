#!/usr/bin/env bash
# config.sh — Shared configuration, constants, logging, and utility functions
#
# This is the primary module sourced by all Ground Control bash scripts.
# It provides:
#   - Directory and file path constants
#   - Structured logging (gc_log)
#   - Config loading from gc.config.json via gc-config helper (gc_load_config)
#   - Directory setup (gc_ensure_dirs)
#   - Log rotation (rotate_logs)
#
# Usage in other scripts:
#   source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/config.sh"

# ── Constants ──

GC_DIR="${GC_DIR:-.ground-control}"
SCRIPTS_DIR="$GC_DIR/scripts"
LOGS_DIR="$GC_DIR/logs"
STATE_FILE="$GC_DIR/human-state.json"
LOCK_FILE=".human-active"
GC_COMMITTER="gc-daemon"
GC_LOG_LEVEL="${GC_LOG_LEVEL:-WARN}"

# ── Logging ──

# Converts log level name to numeric value for comparison
# ERROR=0, WARN=1, INFO=2, DEBUG=3
_gc_log_level_num() {
  case "$1" in
    ERROR) echo 0 ;;
    WARN)  echo 1 ;;
    INFO)  echo 2 ;;
    DEBUG) echo 3 ;;
    *)     echo 1 ;; # default to WARN
  esac
}

# Structured logging function
# Args: LEVEL MODULE MESSAGE...
# Format: [ISO-8601] [PLATFORM] [MODULE] [LEVEL] MESSAGE
# Per D-23: structured format with platform and module tags
# Per D-24: level filtering based on GC_LOG_LEVEL
gc_log() {
  local level="$1"
  local module="$2"
  shift 2
  local message="$*"

  # Level filtering: only output if message level <= configured level
  local msg_level_num
  msg_level_num=$(_gc_log_level_num "$level")
  local cfg_level_num
  cfg_level_num=$(_gc_log_level_num "$GC_LOG_LEVEL")

  if (( msg_level_num > cfg_level_num )); then
    return 0
  fi

  local timestamp
  timestamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ')

  local log_line="[$timestamp] [$PLATFORM] [$module] [$level] $message"

  # Ensure log directory exists
  mkdir -p "$LOGS_DIR"

  # Write to log file and stderr
  echo "$log_line" >> "$LOGS_DIR/supervisor.log"
  echo "$log_line" >&2
}

# ── Config loading ──

# Loads a config section from gc.config.json via the gc-config Node.js helper.
# Per D-05: eval $(node gc-config get <section>)
# Per D-06: config loaded once at cycle start, cached as shell variables
# Per D-08: missing config falls back to defaults
#
# Args: SECTION (supervisor, human_detection, notifications)
gc_load_config() {
  local section="$1"

  # Try loading via Node.js gc-config helper
  local config_output
  config_output=$(npx tsx "$GC_DIR/gc-config/index.ts" get "$section" 2>/dev/null)

  if [ $? -ne 0 ] || [ -z "$config_output" ]; then
    gc_log WARN "config" "Failed to load config section $section, using defaults"
    return 1
  fi

  # Evaluate the KEY=VALUE output into shell variables
  eval "$config_output"
}

# ── Directory setup ──

# Ensures required Ground Control directories exist
gc_ensure_dirs() {
  mkdir -p "$LOGS_DIR"
  mkdir -p "$GC_DIR"
}

# ── Log rotation ──

# Removes log files older than 7 days
# Per D-25: keep 7 days of logs
rotate_logs() {
  find "$LOGS_DIR" -name "*.log" -mtime +7 -delete 2>/dev/null || true
  find "$LOGS_DIR" -name "cycle-*.json" -mtime +7 -delete 2>/dev/null || true
}

# ── Source platform abstraction ──
# All consumers of config.sh also get platform functions
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/platform.sh"
