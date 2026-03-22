#!/usr/bin/env bash
# platform.sh — Platform abstraction layer for Ground Control
#
# Provides cross-platform wrappers for divergent commands:
#   detect_platform, file_mtime_epoch, file_age_seconds,
#   has_interactive_claude, disk_available_bytes, clean_stale_index_lock
#
# Sourced by config.sh — do not source directly in most cases.

# ── Platform detection ──

detect_platform() {
  case "$OSTYPE" in
    msys*|cygwin*|win32*) echo "windows" ;;
    darwin*)              echo "macos" ;;
    *)                    echo "linux" ;;
  esac
}

# Set PLATFORM at source time (can be overridden via env for testing)
PLATFORM="${PLATFORM:-$(detect_platform)}"

# ── File timestamp utilities ──

# Returns file modification time as epoch seconds
# Args: FILEPATH
# Returns 1 if file doesn't exist
file_mtime_epoch() {
  local filepath="$1"
  [ -f "$filepath" ] || return 1

  case "$(detect_platform)" in
    windows|linux)
      stat -c '%Y' "$filepath" 2>/dev/null
      ;;
    macos)
      # Prefer GNU stat (gstat) if available, fall back to BSD stat
      gstat -c '%Y' "$filepath" 2>/dev/null || stat -f '%m' "$filepath" 2>/dev/null
      ;;
  esac
}

# Returns file age in seconds
# Args: FILEPATH
# Returns 1 if file doesn't exist
file_age_seconds() {
  local filepath="$1"
  local mtime
  mtime=$(file_mtime_epoch "$filepath") || return 1
  local now
  now=$(date +%s)
  echo $(( now - mtime ))
}

# ── Process detection ──

# Returns 0 if an interactive Claude Code session is detected
has_interactive_claude() {
  case "$(detect_platform)" in
    windows)
      tasklist.exe /FI "IMAGENAME eq claude.exe" /NH 2>/dev/null | grep -qi "claude"
      ;;
    macos)
      pgrep -f "claude" >/dev/null 2>&1
      ;;
    linux)
      pgrep -f "claude" >/dev/null 2>&1
      ;;
  esac
}

# ── Disk space ──

# Returns available disk space in bytes for the current directory's partition
disk_available_bytes() {
  local result
  # Try GNU df with -B1 (byte-level output)
  result=$(df -B1 . 2>/dev/null | awk 'NR==2 {print $4}')
  if [ -n "$result" ] && [ "$result" != "0" ]; then
    echo "$result"
    return 0
  fi
  # Fallback for macOS/BSD df (reports in 1K blocks)
  result=$(df -k . 2>/dev/null | awk 'NR==2 {print $4 * 1024}')
  if [ -n "$result" ]; then
    echo "$result"
    return 0
  fi
  return 1
}

# ── Git maintenance ──

# Removes stale .git/index.lock files older than 5 minutes (300 seconds)
# Per D-12: addresses known git bug where index.lock is left behind
clean_stale_index_lock() {
  local lock_file=".git/index.lock"
  [ -f "$lock_file" ] || return 0

  local age
  age=$(file_age_seconds "$lock_file") || return 0

  if (( age > 300 )); then
    # gc_log may not be available if platform.sh is sourced standalone
    if type gc_log &>/dev/null; then
      gc_log WARN "platform" "Removing stale .git/index.lock (age: ${age}s)"
    fi
    rm -f "$lock_file"
  else
    if type gc_log &>/dev/null; then
      gc_log INFO "platform" ".git/index.lock exists but recent (age: ${age}s)"
    fi
  fi
}
