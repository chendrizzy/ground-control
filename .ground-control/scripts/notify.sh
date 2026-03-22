#!/usr/bin/env bash
# notify.sh — Cross-platform desktop notification dispatch
#
# Provides gc_notify() with priority tiers:
#   CRITICAL — always sent (even if notifications disabled)
#   WARN     — sent unless notifications disabled
#   INFO     — log only, no desktop notification (per Pitfall 5)
#
# Usage:
#   source config.sh  # or source notify.sh directly
#   gc_notify CRITICAL "Build Failed" "Health check timeout after 30 minutes"
#   gc_notify WARN "Human Detected" "Pausing autonomous development"
#   gc_notify INFO "Cycle Complete" "Cycle 42 finished successfully"

# Source config.sh if not already loaded
[ -n "$GC_DIR" ] || source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/config.sh"

# ── Desktop notification dispatch (internal) ──

_gc_notify_desktop() {
  local title="$1"
  local message="$2"

  case "$(detect_platform)" in
    windows)
      powershell.exe -Command "
        Add-Type -AssemblyName System.Windows.Forms
        \$n = New-Object System.Windows.Forms.NotifyIcon
        \$n.Icon = [System.Drawing.SystemIcons]::Information
        \$n.Visible = \$true
        \$n.ShowBalloonTip(5000, '${title//\'/\'\'}', '${message//\'/\'\'}', 'Info')
        Start-Sleep -Seconds 6
        \$n.Dispose()
      " 2>/dev/null || true
      ;;
    macos)
      osascript -e "display notification \"${message//\"/\\\"}\" with title \"${title//\"/\\\"}\"" 2>/dev/null || true
      ;;
    *)
      # Linux: try notify-send if available
      if command -v notify-send &>/dev/null; then
        notify-send "$title" "$message" 2>/dev/null || true
      fi
      ;;
  esac
}

# ── Public notification function ──

# Sends a notification with priority-based routing.
# Args: PRIORITY TITLE MESSAGE
#   PRIORITY: CRITICAL, WARN, INFO
gc_notify() {
  local priority="$1"
  local title="$2"
  local message="$3"

  # Always log the notification
  gc_log INFO "notify" "$priority: $title - $message"

  # INFO priority: log only, no desktop notification
  if [ "$priority" = "INFO" ]; then
    return 0
  fi

  # Check if notifications are enabled (load if not yet loaded)
  if [ -z "${ENABLED:-}" ]; then
    gc_load_config notifications 2>/dev/null || true
  fi

  # If notifications disabled AND priority is not CRITICAL: skip desktop
  if [ "${ENABLED:-}" = "false" ] && [ "$priority" != "CRITICAL" ]; then
    gc_log DEBUG "notify" "Notifications disabled, skipping desktop notification for $priority"
    return 0
  fi

  # Send desktop notification
  _gc_notify_desktop "$title" "$message"
}
