#!/usr/bin/env bash
# setup.sh — One-time setup for Shorty sync daemon on a new device
# Run this on each device (Windows and macOS) after cloning the repo

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "════════════════════════════════════════════════"
echo "  SHORTY SYNC DAEMON — SETUP"
echo "════════════════════════════════════════════════"

# ── Detect platform ──
if [[ "$OSTYPE" == "msys" || "$OSTYPE" == "win32" || "$OSTYPE" == "cygwin" ]]; then
  PLATFORM="windows"
  DEV_BRANCH="dev/windows"
else
  PLATFORM="macos"
  DEV_BRANCH="dev/macos"
fi

echo "Platform: $PLATFORM"
echo "Branch:   $DEV_BRANCH"
echo ""

# ── Check dependencies ──
echo "Checking dependencies..."
MISSING=()
command -v git >/dev/null || MISSING+=(git)
command -v gh >/dev/null || MISSING+=("gh (GitHub CLI — https://cli.github.com)")
command -v claude >/dev/null || MISSING+=("claude (Claude Code — https://docs.anthropic.com/en/docs/claude-code)")
command -v python3 >/dev/null || MISSING+=(python3)

if [ ${#MISSING[@]} -gt 0 ]; then
  echo "MISSING:"
  for dep in "${MISSING[@]}"; do
    echo "  - $dep"
  done
  echo ""
  echo "Install missing dependencies and re-run setup."
  exit 1
fi
echo "  All dependencies found"

# ── Verify GitHub CLI auth ──
echo "Checking GitHub CLI authentication..."
if ! gh auth status >/dev/null 2>&1; then
  echo "  GitHub CLI not authenticated. Running: gh auth login"
  gh auth login
fi
echo "  GitHub CLI authenticated"

# ── Create GitHub labels ──
echo "Creating GitHub labels..."
cd "$REPO_ROOT"
for label in "platform:windows" "platform:macos" "audit" "auto-resolved" "critical" "high" "medium" "low"; do
  gh label create "$label" --force 2>/dev/null && echo "  Created: $label" || echo "  Exists: $label"
done

# ── Ensure dev branch exists ──
echo "Setting up branch..."
cd "$REPO_ROOT"
git fetch origin 2>/dev/null

if git show-ref --verify --quiet "refs/remotes/origin/$DEV_BRANCH" 2>/dev/null; then
  git checkout "$DEV_BRANCH" 2>/dev/null || git checkout -b "$DEV_BRANCH" "origin/$DEV_BRANCH"
  echo "  Checked out existing $DEV_BRANCH"
else
  git checkout -b "$DEV_BRANCH" 2>/dev/null || git checkout "$DEV_BRANCH"
  git push -u origin "$DEV_BRANCH"
  echo "  Created and pushed $DEV_BRANCH"
fi

# ── Make scripts executable ──
chmod +x "$SCRIPT_DIR"/*.sh 2>/dev/null || true

echo ""
echo "════════════════════════════════════════════════"
echo "  SETUP COMPLETE"
echo "════════════════════════════════════════════════"
echo ""
echo "To start the autonomous development loop:"
echo ""
echo "  cd $(realpath "$SCRIPT_DIR")"
echo "  ./loop.sh              # continuous mode"
echo "  ./loop.sh --once       # single cycle"
echo "  ./loop.sh --dry-run    # preview"
echo ""
echo "Recommended: run in tmux/screen for persistence:"
echo ""
echo "  tmux new -s shorty"
echo "  ./loop.sh"
echo "  # Ctrl+B, D to detach"
echo ""
