---
name: task-discovery
description: Auto-trigger for any feature request, bug fix, refactor, or architectural change. Runs impact analysis + focused discovery interview BEFORE doing any implementation work, then decomposes the task into parallel/sequential agents and launches them automatically. Skip for: "show me X", single-word fixes, conceptual questions, deploy/command requests.
user-invocable: true
model: claude-sonnet-4-6
---

# Task Discovery

Before writing a single line of code or making any plan, run this skill. The goal: understand the blast radius, understand the task, break it into small independent agents, and launch them in waves.

---

## Step 0 — Should I run discovery?

**Skip discovery entirely (proceed directly) when:**
- Read-only request: "show me file X", "what does function Y do", "read X", "print X"
- Single-action fix: "fix typo", "rename var X to Y", "change string A to B", "add import"
- Conceptual/explain: "how does X work", "explain this code", "what is Y"
- Operational: "run deploy", "create commit", "git status", "restart server", "build"

**Run discovery for everything else:** new features, bug fixes, refactors, flow changes, multi-file changes, new integrations, state machine changes, UI/UX changes, DB schema changes.

---

## Step 1 — Context Scan (adaptive)

Before asking questions, decide if you need more codebase context:

- Task touches modules or files you haven't read? Read CLAUDE.md and Glob relevant paths.
- Context is already clear from the conversation? Go straight to Step 2.

Keep the scan minimal — only read what's needed to ask non-obvious questions.

---

## Step 2 — Impact Analysis (code-review-graph MCP)

Before the interview, query the dependency graph to understand what the change will affect. This prevents the core problem: fixing one thing and breaking another.

**Run these MCP calls in sequence:**

1. `get_minimal_context_tool` — pass the files/modules the task is likely to touch. This returns a compact structural summary (~100 tokens).

2. `get_impact_radius_tool` — pass the same files. Returns which other files depend on them and will be affected.

3. `get_affected_flows_tool` — pass the same files. Returns execution flows (e.g. "workout session flow", "onboarding flow") that pass through those files.

**How to use the results:**

- The impact radius tells you which files are in the danger zone. Any agent that touches a file must also check its dependents.
- Affected flows tell you what user-facing behavior could break. Use this to ask better questions in Step 3 and to add constraints in agent prompts.
- If the impact radius is large (10+ files affected), warn the user before proceeding.

**If the MCP server is unavailable** (not running, not configured), skip this step and fall back to manual file-level analysis using Grep/Glob. Do not block on it.

---

## Step 3 — Discovery Interview

Ask **3-4 questions per batch** via `AskUserQuestion`. After each batch, evaluate: can you now write a precise, unambiguous spec for this task?

**One batch** is enough for: single feature, clear scope, no architectural decisions.  
**Two or three batches** for: multiple files, architectural choice, unclear tradeoffs, vague success criteria.

Cover across batches (not all questions need all areas — pick relevant ones):

1. **Scope** — what exactly changes, which behavior
2. **Constraints** — what must NOT be touched, what must be preserved
3. **Edge cases** — special conditions, error states, failure modes
4. **Technical approach** — when multiple valid options exist, which direction
5. **Done criteria** — how will we know the task is complete
6. **Impact awareness** — mention affected flows from Step 2 and ask if those areas need special care

Stop when you can write a spec without guessing any detail.

### Question language rule

All questions must be in plain human language. No code terms, no file names, no function names, no technical identifiers. Describe behavior and mechanics only.

**Wrong:** "Should `workout_sessions.resting_until` be updated atomically with `current_set`?"  
**Right:** "Когда таймер отдыха запускается — должно ли это происходить в одной операции вместе с записью текущего подхода, или по отдельности?"

**Wrong:** "Which handler in `bot/index.ts` should own this logic?"  
**Right:** "Кто должен отвечать за этот шаг — тот же блок, что обрабатывает кнопки тренировки, или отдельный?"

If the user speaks Russian, ask in Russian. Match the user's language always.

---

## Step 4 — Decompose into agents

Break the task into small, focused work units. Prefer more agents over fewer — 8 small agents are better than 2 large ones. Each agent should touch 2-5 files maximum.

**Impact-aware decomposition:** use the blast radius from Step 2 to ensure every affected file is covered by at least one agent. If a file is in the impact radius but not directly modified, add a verification note to the agent that touches its dependency.

**Single-agent threshold:** if the task touches 1-2 files and the impact radius is small (under 5 affected files) — use one agent, skip waves entirely.

**Decomposition rules:**

- **Parallel agents** must work on non-overlapping files. If two agents would edit the same file, merge them into one or make them sequential.
- **Sequential agents** are used when agent B genuinely needs the output of agent A to proceed.
- Each agent must be self-contained — it needs no live communication with other agents.
- Prefer splitting by feature area, not by layer (don't split "write DB query" and "write handler that calls it" into parallel — they conflict).

**Shared file isolation rule:** if multiple agents depend on a shared file (types, constants, interfaces) — that file gets its own agent in wave 1. All agents that use it go in wave 2 or later. Never let two parallel agents touch a shared file.

**File conflict check:** before finalizing decomposition, list all files each agent will touch. If any file appears in two parallel agents — fix it.

---

## Step 5 — Present the plan

Output a dependency table:

| # | Описание | Модель | Зависимости |
|---|----------|--------|-------------|
| 1 | ... | claude-sonnet-4-6 | — (параллельно с #2) |
| 2 | ... | claude-sonnet-4-6 | — (параллельно с #1) |
| 3 | ... | claude-sonnet-4-6 | после #1, #2 |

Then show the impact summary:
> **Зона влияния:** N файлов затронуто, M потоков проходят через изменяемые файлы.
> **Потоки под угрозой:** [list affected flows from Step 2]

Then ask the user for confirmation via `AskUserQuestion`:
> "Готов запустить N агентов: волна 1 — агенты #X, #Y параллельно; волна 2 — агент #Z после них. Запускаем?"

Do not launch until confirmed.

---

## Step 6 — Launch agents in waves

**Before wave 1 — safety checkpoint:**
1. Run `git rev-parse HEAD` and note the hash. Tell the user: "Checkpoint: `<hash>`. If anything breaks, `git reset --hard <hash>` to revert."
2. If the project has TypeScript: run `npx tsc --noEmit` and confirm it passes before proceeding. If it already has errors — stop and tell the user. Do not launch agents into a broken codebase.

**Wave = all parallel agents in a single message** using multiple `Agent` tool calls simultaneously.

For each wave:
1. Send all parallel agents as one message with multiple Agent calls
2. Wait for all to complete
3. Check for failures — if any agent reports an error or didn't produce the required OUTPUT FORMAT block, stop immediately. Do not launch the next wave. Report which agent failed and what it returned.
4. If the project has TypeScript: run `npx tsc --noEmit` after each wave. If it fails — stop, show the errors, ask the user how to proceed. Do not launch the next wave.
5. Collect structured summaries from all agents in the wave
6. Pass relevant `ПЕРЕДАТЬ ДАЛЬШЕ` values into the next wave's `[EXPECTS FROM]`
7. Launch next wave

**Agent prompt structure** (passed directly to Agent tool — no files written):

```
АГЕНТ #N — <one-line description>

[PROJECT CONTEXT]
<Minimal, task-specific context. Only what this agent needs. Stack, relevant conventions, DB schema only if touched. Do NOT paste full CLAUDE.md.>

[IMPACT ZONE]
<Files in the blast radius relevant to this agent. Agent must verify these still work after changes.>

[TASK]
<Precise task. No ambiguity. No overlap with other agents.>
<Explicit list of files this agent is allowed to touch.>

[CONSTRAINTS]
- Do not read or modify files outside the list above
- Return a structured summary at the end (see OUTPUT FORMAT)
- Do not exceed 5 files of context

[DECISIONS]
<Key choices from discovery relevant to this agent.>

[EXPECTS FROM]
<If sequential: exact summary fields from prior agents needed here. Empty if parallel.>

[OUTPUT FORMAT]
End your response with exactly this block:
ГОТОВО: <one sentence what was done>
ИЗМЕНЕНО: <comma-separated list of modified files>
ПЕРЕДАТЬ ДАЛЬШЕ: <anything the next agent needs to know, or "—" if nothing>
```

---

## Step 7 — Collect and pass results

After each wave, extract the `ГОТОВО / ИЗМЕНЕНО / ПЕРЕДАТЬ ДАЛЬШЕ` blocks from each agent's response. Inject the relevant `ПЕРЕДАТЬ ДАЛЬШЕ` values into the next wave's `[EXPECTS FROM]`. Do not pass full agent output — summaries only.

---

## Step 8 — Rebuild graph after all waves complete

After all waves finish successfully, rebuild the code-review-graph so future discovery runs see the updated structure.

1. Collect all modified files from every agent's `ИЗМЕНЕНО` block.
2. Call `build_or_update_graph_tool` with those files to do an incremental update. Pass only the files that changed — not the full repo.
3. After the incremental update, call `run_postprocess_tool` to recompute communities and hub nodes.
4. If `build_or_update_graph_tool` fails or is unavailable, skip silently — do not block the completion report.

Tell the user: "Граф обновлён: N файлов проиндексировано."

---

## Model Selection Rules

Choose per agent based on what that agent does:

- `claude-opus-4-6` — architecture decisions, complex multi-system changes, security-critical code, deep debugging across many files
- `claude-sonnet-4-6` — standard features, bug fixes, refactors, multi-file changes, new integrations
- `claude-haiku-4-5` — single-function changes, trivial fixes, simple lookups, one-file edits

State the reason concretely: "multi-service refactor touching 5 modules" beats "seems complex".
