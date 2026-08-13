# task-discovery — Claude Code skill

A Claude Code skill that runs a structured discovery process before any implementation work. Instead of jumping straight into code, it analyzes blast radius, asks targeted questions, decomposes the task into focused parallel agents, and launches them in waves.

Works for: new features, bug fixes, refactors, flow changes, DB schema changes, multi-file integrations.  
Skips automatically for: read-only requests, single-line fixes, conceptual questions, deploy commands.

## What it does

0. **Context budget** — the orchestrator never reads source files, always sets `model` explicitly on agents, and accepts only a three-line summary back from each one
1. **Context scan** — one compact `codegraph_context` call, or nothing if the conversation is already clear
2. **Impact analysis** — `codegraph_impact` for blast radius (max 3 codegraph calls across steps 1–2; falls back to Grep/Glob if `.codegraph/` is missing)
3. **Discovery interview** — asks 3–4 targeted questions per batch, two batches max, until the spec is unambiguous
4. **Decomposition** — breaks the task into small agents (2–5 files each), max 6 per wave and 12 per task, resolves file conflicts, assigns parallel vs. sequential order
5. **Safety checkpoint** — saves git hash, runs `tsc --noEmit` before any agent touches code
6. **Wave execution** — launches parallel agents simultaneously, checks TypeScript after each wave, passes structured summaries between waves

## Install

```bash
git clone https://github.com/operhueper/task-discovery
cd task-discovery
./install.sh
```

The script copies `SKILL.md` and `README.md` into `~/.claude/skills/task-discovery/`. Nothing else —
no MCP servers are installed or registered for you.

### Requirements

- [Claude Code](https://claude.ai/code) CLI
- `codegraph` MCP (optional) — impact analysis degrades to Grep/Glob without it

## Changelog

**v1.1** — impact analysis moved from the `code-review-graph` MCP to `codegraph`. The old server
had to be installed and wired up by the installer, and when it wasn't, every call failed silently
and the post-wave graph rebuild burned two doomed agents per session. That rebuild step is gone —
codegraph's file watcher reindexes on its own. Also added: the Rule 0 context budget, hard agent
count ceilings (6 per wave, 12 per task), a two-batch cap on the interview, and English agent
summary labels (`DONE / CHANGED / PASS FORWARD`) in place of the Russian ones.

**v1.0** — initial release.

## Usage

Invoke manually:

```
/task-discovery
```

Or just describe a task — the skill auto-triggers on feature requests, bug fixes, and refactors based on its description in `SKILL.md`.

## How questions work

The skill asks questions in your language. It never uses file names, function names, or technical identifiers in questions — only behavior and mechanics. You answer in plain terms; the spec gets written from your answers.

## Agent output format

Each agent's entire response is three lines — `DONE / CHANGED / PASS FORWARD` — and nothing else.
This is strict on purpose: verbose agent replies land in the orchestrator's context and are the
main way this skill runs out of room mid-task.

## License

MIT
