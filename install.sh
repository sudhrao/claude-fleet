#!/bin/bash
# Claude Fleet Installer
# Copies fleet files to the correct locations under ~/.claude/
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "🚀 Installing Claude Fleet..."

# ── Pre-checks ──────────────────────────────────────────────────────────────
for cmd in tmux claude python3; do
  if ! command -v "$cmd" &>/dev/null; then
    echo "ERROR: $cmd is not installed."
    exit 1
  fi
done

# ── Create directories ──────────────────────────────────────────────────────
SCRIPTS_DIR="$HOME/.claude/scripts"
MEMORY_DIR="$HOME/.claude/projects/$USER/memory"

mkdir -p "$SCRIPTS_DIR"
mkdir -p "$MEMORY_DIR"

# ── Copy scripts ────────────────────────────────────────────────────────────
cp "$SCRIPT_DIR/scripts/fleet-start.sh" "$SCRIPTS_DIR/fleet-start.sh"
cp "$SCRIPT_DIR/scripts/watchdog.py" "$SCRIPTS_DIR/watchdog.py"
chmod +x "$SCRIPTS_DIR/fleet-start.sh"
chmod +x "$SCRIPTS_DIR/watchdog.py"
echo "  ✓ Scripts → $SCRIPTS_DIR/"

# ── Copy memory files ──────────────────────────────────────────────────────
for f in "$SCRIPT_DIR"/memory/*.md; do
  [ -f "$f" ] && cp "$f" "$MEMORY_DIR/$(basename "$f")"
done
echo "  ✓ Memory → $MEMORY_DIR/"

# ── Copy feedback files ─────────────────────────────────────────────────────
# These go to the project-specific memory directory
# Users can adjust the path if their project memory is elsewhere
FEEDBACK_DIR="$HOME/.claude/projects/$USER/memory"
for f in "$SCRIPT_DIR"/feedback/*.md; do
  [ -f "$f" ] && cp "$f" "$FEEDBACK_DIR/$(basename "$f")"
done
echo "  ✓ Feedback → $FEEDBACK_DIR/"

# ── Install tmux config ────────────────────────────────────────────────────
TMUX_CONF="$HOME/.tmux.conf"
if [ -f "$TMUX_CONF" ]; then
  # Check if fleet config is already present
  if grep -q "Alt- bindings for Claude Fleet" "$TMUX_CONF" 2>/dev/null; then
    echo "  ✓ tmux config already has fleet bindings"
  else
    echo "" >> "$TMUX_CONF"
    cat "$SCRIPT_DIR/config/tmux.conf" >> "$TMUX_CONF"
    echo "  ✓ tmux config appended to $TMUX_CONF"
  fi
else
  cp "$SCRIPT_DIR/config/tmux.conf" "$TMUX_CONF"
  echo "  ✓ tmux config → $TMUX_CONF"
fi

# ── Customize fleet-start.sh paths ──────────────────────────────────────────
echo ""
echo "⚙️  Customize your fleet (edit $SCRIPTS_DIR/fleet-start.sh):"
echo "   FBCODE=  → path to your fbcode directory"
echo "   WWW=     → path to your www directory"
echo ""

# ── Done ────────────────────────────────────────────────────────────────────
echo "🟢 Installation complete!"
echo ""
echo "  Launch fleet:  bash ~/.claude/scripts/fleet-start.sh"
echo "  Watchdog:      python3 ~/.claude/scripts/watchdog.py status"
echo ""
echo "  Navigation (inside tmux):"
echo "    Alt+n / Alt+p   → next / prev tab"
echo "    Alt+0-6         → jump to tab by number"
echo "    Alt+o           → cycle panes"
echo "    Alt+z           → zoom/unzoom pane"
