# task-discovery — Claude Code skill

A Claude Code skill that runs a structured discovery process before any implementation work. Instead of jumping straight into code, it analyzes blast radius, asks targeted questions, decomposes the task into focused parallel agents, and launches them in waves.

Works for: new features, bug fixes, refactors, flow changes, DB schema changes, multi-file integrations.  
Skips automatically for: read-only requests, single-line fixes, conceptual questions, deploy commands.

## What it does

1. **Context scan** — reads only what's needed to ask non-obvious questions
2. **Impact analysis** — queries the dependency graph to find which files and flows will be affected (requires code-review-graph MCP, optional)
3. **Discovery interview** — asks 3–4 targeted questions per batch until the spec is unambiguous
4. **Decomposition** — breaks the task into small agents (2–5 files each), resolves file conflicts, assigns parallel vs. sequential order
5. **Safety checkpoint** — saves git hash, runs `tsc --noEmit` before any agent touches code
6. **Wave execution** — launches parallel agents simultaneously, checks TypeScript after each wave, passes structured summaries between waves
7. **Graph rebuild** — incremental update of the dependency graph after all changes (if MCP available)

## Install

```bash
git clone https://github.com/operhueper/task-discovery
cd task-discovery
./install.sh
```

The script:
- copies `SKILL.md` to `~/.claude/skills/task-discovery/`
- installs `code-review-graph` MCP into `~/.local/venvs/crg/` (Python 3.10+ required)
- wires the MCP into `~/.claude/settings.json` (global) or your project's `.mcp.json`

### Requirements

- [Claude Code](https://claude.ai/code) CLI
- Python 3.10+ (for code-review-graph MCP)
- `jq` — only needed for global MCP registration (`brew install jq`)

The skill works without the MCP — impact analysis steps are skipped gracefully.

## Usage

Invoke manually:

```
/task-discovery
```

Or just describe a task — the skill auto-triggers on feature requests, bug fixes, and refactors based on its description in `SKILL.md`.

## How questions work

The skill asks questions in your language. It never uses file names, function names, or technical identifiers in questions — only behavior and mechanics. You answer in plain terms; the spec gets written from your answers.

## Agent output format

Internal agent summaries use Russian labels (`ГОТОВО / ИЗМЕНЕНО / ПЕРЕДАТЬ ДАЛЬШЕ`). This is a known limitation for non-Russian setups — an i18n pass is planned.

## License

MIT
