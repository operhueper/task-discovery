#!/usr/bin/env bash
# install.sh — task-discovery skill installer
# Copies the skill into ~/.claude/skills/task-discovery/.

set -euo pipefail

SKILL_NAME="task-discovery"
SKILL_DIR="$HOME/.claude/skills/$SKILL_NAME"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== task-discovery installer ==="
echo ""

mkdir -p "$SKILL_DIR"
cp "$SCRIPT_DIR/SKILL.md" "$SKILL_DIR/SKILL.md"
cp "$SCRIPT_DIR/README.md" "$SKILL_DIR/README.md"
echo "✓ Skill installed → $SKILL_DIR"

echo ""
echo "=== Optional: codegraph MCP ==="
echo ""
if command -v codegraph &>/dev/null; then
  echo "✓ codegraph CLI found. Run 'codegraph init -i' in a project to build its index."
else
  echo "→ codegraph CLI not found."
  echo "  Steps 1–2 (context scan, impact analysis) fall back to Grep/Glob without it."
  echo "  To get structural impact analysis, install codegraph and register it as an MCP"
  echo "  server in ~/.claude/settings.json or your project's .mcp.json."
fi

echo ""
echo "=== Done ==="
echo ""
echo "Restart Claude Code. Then invoke the skill with:"
echo "  /task-discovery"
echo ""
echo "The skill also auto-triggers on any feature request, bug fix, or refactor."
