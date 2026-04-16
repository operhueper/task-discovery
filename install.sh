#!/usr/bin/env bash
# install.sh — task-discovery skill installer
# Installs the skill into ~/.claude/skills/ and sets up the code-review-graph MCP.

set -euo pipefail

SKILL_NAME="task-discovery"
SKILL_DIR="$HOME/.claude/skills/$SKILL_NAME"
CRG_VENV="$HOME/.local/venvs/crg"
CRG_BIN="$CRG_VENV/bin/code-review-graph"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== task-discovery installer ==="
echo ""

# ── 1. Install skill ──────────────────────────────────────────────────────────

mkdir -p "$SKILL_DIR"
cp "$SCRIPT_DIR/SKILL.md" "$SKILL_DIR/SKILL.md"
echo "✓ Skill installed → $SKILL_DIR"

# ── 2. Check / install code-review-graph MCP ─────────────────────────────────

if [ -f "$CRG_BIN" ]; then
  INSTALLED_VER=$("$CRG_VENV/bin/pip" show code-review-graph 2>/dev/null | awk '/^Version:/ {print $2}')
  echo "✓ code-review-graph already installed (v$INSTALLED_VER)"
else
  echo "→ code-review-graph MCP not found. Installing..."

  # Require python3
  if ! command -v python3 &>/dev/null; then
    echo "✗ python3 not found. Install Python 3.10+ and re-run this script."
    exit 1
  fi

  PYTHON_VERSION=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
  MAJOR=$(echo "$PYTHON_VERSION" | cut -d. -f1)
  MINOR=$(echo "$PYTHON_VERSION" | cut -d. -f2)
  if [ "$MAJOR" -lt 3 ] || { [ "$MAJOR" -eq 3 ] && [ "$MINOR" -lt 10 ]; }; then
    echo "✗ Python $PYTHON_VERSION found, but 3.10+ is required."
    exit 1
  fi

  mkdir -p "$(dirname "$CRG_VENV")"
  python3 -m venv "$CRG_VENV"
  "$CRG_VENV/bin/pip" install --quiet --upgrade pip
  "$CRG_VENV/bin/pip" install --quiet code-review-graph

  INSTALLED_VER=$("$CRG_VENV/bin/pip" show code-review-graph | awk '/^Version:/ {print $2}')
  echo "✓ code-review-graph v$INSTALLED_VER installed → $CRG_VENV"
fi

# ── 3. Wire MCP into Claude Code ─────────────────────────────────────────────

MCP_ENTRY='"code-review-graph": { "command": "'"$CRG_BIN"'", "args": ["serve"], "type": "stdio" }'

GLOBAL_SETTINGS="$HOME/.claude/settings.json"
CURRENT_MCP="$(pwd)/.mcp.json"
IS_PROJECT=false
if [ -f "$(pwd)/package.json" ] || [ -f "$(pwd)/pyproject.toml" ] || [ -f "$(pwd)/Cargo.toml" ]; then
  IS_PROJECT=true
fi

echo ""
echo "=== MCP configuration ==="
echo ""
echo "Where should code-review-graph be registered?"
echo "  1) Globally — ~/.claude/settings.json (all projects)"
if $IS_PROJECT; then
  echo "  2) This project only — $(pwd)/.mcp.json"
fi
echo "  s) Skip — I'll configure it manually"
echo ""
read -r -p "Choice [1/2/s]: " SCOPE

case "$SCOPE" in
  1)
    # Merge into ~/.claude/settings.json
    if ! command -v jq &>/dev/null; then
      echo "✗ jq is required for global install. Run: brew install jq"
      echo "  Then re-run this script, or add manually:"
      echo "  $MCP_ENTRY"
      exit 1
    fi

    if [ ! -f "$GLOBAL_SETTINGS" ]; then
      echo '{}' > "$GLOBAL_SETTINGS"
    fi

    # Check if already present
    if jq -e '.mcpServers["code-review-graph"]' "$GLOBAL_SETTINGS" &>/dev/null; then
      echo "✓ code-review-graph already in $GLOBAL_SETTINGS — not modified."
    else
      TMP=$(mktemp)
      jq --arg bin "$CRG_BIN" \
        '.mcpServers["code-review-graph"] = { "command": $bin, "args": ["serve"], "type": "stdio" }' \
        "$GLOBAL_SETTINGS" > "$TMP" && mv "$TMP" "$GLOBAL_SETTINGS"
      echo "✓ Added to $GLOBAL_SETTINGS (global — affects all projects)"
    fi
    ;;
  2)
    if ! $IS_PROJECT; then
      echo "✗ No project detected in $(pwd). Run from your project root."
      exit 1
    fi
    if [ ! -f "$CURRENT_MCP" ]; then
      printf '{\n  "mcpServers": {\n    %s\n  }\n}\n' "$MCP_ENTRY" > "$CURRENT_MCP"
      echo "✓ .mcp.json created in $(pwd)"
    else
      if ! command -v jq &>/dev/null; then
        echo "⚠  .mcp.json exists but jq is not installed — cannot merge automatically."
        echo "   Add manually: $MCP_ENTRY"
      elif jq -e '.mcpServers["code-review-graph"]' "$CURRENT_MCP" &>/dev/null; then
        echo "✓ code-review-graph already in .mcp.json — not modified."
      else
        TMP=$(mktemp)
        jq --arg bin "$CRG_BIN" \
          '.mcpServers["code-review-graph"] = { "command": $bin, "args": ["serve"], "type": "stdio" }' \
          "$CURRENT_MCP" > "$TMP" && mv "$TMP" "$CURRENT_MCP"
        echo "✓ Merged into $(pwd)/.mcp.json"
      fi
    fi
    ;;
  s|S|*)
    echo "Skipped. Add manually:"
    echo ""
    printf '  In .mcp.json:  { "mcpServers": { %s } }\n' "$MCP_ENTRY"
    printf '  In ~/.claude/settings.json: add the same under "mcpServers" key.\n'
    ;;
esac

echo ""
echo "=== Done ==="
echo ""
echo "Restart Claude Code. Then invoke the skill with:"
echo "  /task-discovery"
echo ""
echo "The skill also auto-triggers on any feature request, bug fix, or refactor."
