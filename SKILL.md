---
name: task-discovery
description: Auto-trigger for any feature request, bug fix, refactor, or architectural change. Runs impact analysis + focused discovery interview BEFORE doing any implementation work, then decomposes the task into parallel/sequential agents and launches them automatically. Skip for: "show me X", single-word fixes, conceptual questions, deploy/command requests.
user-invocable: true
model: claude-sonnet-5
---

# Task Discovery

Before writing a single line of code or making any plan, run this skill. The goal: understand the blast radius, understand the task, break it into small independent agents, and launch them in waves.

---

## Rule 0 — Context budget (read this first)

The orchestrator's context is the scarce resource. Everything below is designed to keep it small. Violating these three rules is what breaks this skill:

1. **Never pass `model` implicitly to `Agent`.** An omitted `model` makes the subagent inherit the parent model — including a 1M-context Opus session, which fails with `Usage credits required for 1M context`. Every `Agent` call MUST set `model` explicitly to one of: `haiku`, `sonnet`, `opus`.
2. **The orchestrator does not read source files.** Use `codegraph_context` / `codegraph_impact` (compact, structural) or delegate the reading to a subagent. Never `Read` a file just to understand it before delegating.
3. **Agents return only their summary block.** No prose, no diffs, no file contents — see OUTPUT FORMAT. A verbose agent response lands in the orchestrator's context and is the single biggest cause of context exhaustion.

Hard ceiling: if the orchestrator has burned more than ~40% of its context before wave 1 launches, stop and tell the user the task needs to be split into separate sessions.

---

## Step 0 — Should I run discovery?

**Skip discovery entirely (proceed directly) when:**
- Read-only request: "show me file X", "what does function Y do", "read X", "print X"
- Single-action fix: "fix typo", "rename var X to Y", "change string A to B", "add import"
- Conceptual/explain: "how does X work", "explain this code", "what is Y"
- Operational: "run deploy", "create commit", "git status", "restart server", "build"

**Run discovery for everything else:** new features, bug fixes, refactors, flow changes, multi-file changes, new integrations, state machine changes, UI/UX changes, DB schema changes.

---

## Step 1 — Context Scan (adaptive, cheap)

Only if the task touches modules you don't already understand from the conversation:

- One `codegraph_context` call with the task description. This is the primary move — it composes search + node + callers + callees in a single compact call.
- If codegraph is not initialized in this repo, fall back to `Glob` for paths only. Do not `Read` files here.

If the conversation already makes the scope clear, skip straight to Step 3.

---

## Step 2 — Impact Analysis (codegraph)

Understand what the change will affect before interviewing. This prevents the core problem: fixing one thing and breaking another.

1. `codegraph_impact` on the symbols/files the task is likely to touch → blast radius: what breaks if this changes.
2. `codegraph_callers` on the same, only if impact was ambiguous.

**How to use the results:**

- The impact radius tells you which files are in the danger zone. Any agent that touches a file must also check its dependents.
- Use it to ask sharper questions in Step 3 and to fill each agent's `[IMPACT ZONE]`.
- If the impact radius is large (10+ files affected), warn the user before proceeding.

**Budget:** at most 3 codegraph calls total across Steps 1–2. If that isn't enough to scope the task, the task is too big — say so and propose splitting it.

**If codegraph is not initialized** (`.codegraph/` missing), skip this step and fall back to `Grep`/`Glob` at path level. Do not block on it, and do not offer to build the index mid-task.

---

## Step 3 — Discovery Interview

Ask **3-4 questions per batch** via `AskUserQuestion`. After each batch, evaluate: can you now write a precise, unambiguous spec for this task?

**One batch** is enough for: single feature, clear scope, no architectural decisions.
**Two batches max.** If two batches still leave you guessing, the task is under-specified at the concept level — say that to the user instead of running a third batch.

Cover across batches (not all questions need all areas — pick relevant ones):

1. **Scope** — what exactly changes, which behavior
2. **Constraints** — what must NOT be touched, what must be preserved
3. **Edge cases** — special conditions, error states, failure modes
4. **Technical approach** — when multiple valid options exist, which direction
5. **Done criteria** — how will we know the task is complete
6. **Impact awareness** — mention affected areas from Step 2 and ask if those need special care

Stop when you can write a spec without guessing any detail.

### Question language rule

All questions must be in plain human language. No code terms, no file names, no function names, no technical identifiers. Describe behavior and mechanics only.

**Wrong:** "Should `workout_sessions.resting_until` be updated atomically with `current_set`?"
**Right:** "Когда таймер отдыха запускается — должно ли это происходить в одной операции вместе с записью текущего подхода, или по отдельности?"

**Wrong:** "Which handler in `bot/index.ts` should own this logic?"
**Right:** "Кто должен отвечать за этот шаг — тот же блок, что обрабатывает кнопки тренировки, или отдельный?"

If the user speaks Russian, ask in Russian. Match the user's language always.

### Orchestrator language rules

**User-facing output (questions, confirmations, status, summaries, impact reports):** always in Russian.
**Agent prompts (everything inside the Agent tool call):** always in English. This reduces token usage since agents process English more efficiently.

---

## Step 4 — Decompose into agents

Break the task into small, focused work units. Each agent should touch 2-5 files maximum.

**Agent count ceiling: 6 per wave, 12 per task.** More agents than that means the orchestrator spends its context on coordination instead of the task. If the work genuinely needs more, deliver it in phases across separate sessions.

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
| 1 | ... | sonnet | — (параллельно с #2) |
| 2 | ... | sonnet | — (параллельно с #1) |
| 3 | ... | sonnet | после #1, #2 |

Then show the impact summary:
> **Зона влияния:** N файлов затронуто.
> **Под угрозой:** [list affected areas from Step 2]

Then ask the user for confirmation via `AskUserQuestion`:
> "Готов запустить N агентов: волна 1 — агенты #X, #Y параллельно; волна 2 — агент #Z после них. Запускаем?"

Do not launch until confirmed.

---

## Step 6 — Launch agents in waves

**Before wave 1 — safety checkpoint:**
1. Run `git rev-parse HEAD`. If it succeeds, tell the user: "Checkpoint: `<hash>`. Откат: `git reset --hard <hash>`." If the directory is not a git repo, say so in one line and continue — do not block, do not offer to run `git init`.
2. If the project has TypeScript: run `npx tsc --noEmit` and confirm it passes before proceeding. If it already has errors — stop and tell the user. Do not launch agents into a broken codebase.

**Wave = all parallel agents in a single message** using multiple `Agent` tool calls simultaneously. Every call sets `model` explicitly (Rule 0).

For each wave:
1. Send all parallel agents as one message with multiple Agent calls
2. Wait for all to complete
3. Check for failures — if any agent reports an error or didn't produce the required OUTPUT FORMAT block, stop immediately. Do not launch the next wave. Report which agent failed and what it returned.
4. If the project has TypeScript: run `npx tsc --noEmit` after each wave. If it fails — stop, show the errors, ask the user how to proceed. Do not launch the next wave.
5. Collect the summary blocks from all agents in the wave
6. Pass relevant `PASS FORWARD` values into the next wave's `[EXPECTS FROM]`
7. Launch next wave

**Agent prompt structure** (passed directly to Agent tool — no files written):

```
AGENT #N — <one-line description>

[PROJECT CONTEXT]
<Minimal, task-specific context. Only what this agent needs. Stack, relevant conventions, DB schema only if touched. Do NOT paste full CLAUDE.md.>

[IMPACT ZONE]
<Files in the blast radius relevant to this agent. Agent must verify these still work after changes.>

[TASK]
<Precise task. No ambiguity. No overlap with other agents.>
<Explicit list of files this agent is allowed to touch.>

[CONSTRAINTS]
- Do not read or modify files outside the list above
- Do not exceed 5 files of context
- Do not spawn subagents of your own

[DECISIONS]
<Key choices from discovery relevant to this agent.>

[EXPECTS FROM]
<If sequential: exact summary fields from prior agents needed here. Empty if parallel.>

[OUTPUT FORMAT]
Your entire response must be exactly these three lines and nothing else — no preamble,
no explanation, no code, no diffs. Anything beyond this block wastes the orchestrator's context.
DONE: <one sentence what was done>
CHANGED: <comma-separated list of modified files>
PASS FORWARD: <anything the next agent needs to know, or "—" if nothing>
```

---

## Step 7 — Collect results and report

After each wave, read the `DONE / CHANGED / PASS FORWARD` blocks. Inject the relevant `PASS FORWARD` values into the next wave's `[EXPECTS FROM]`.

After the final wave, report to the user in Russian: what was done, which files changed, and the rollback checkpoint. Then stop — the task is done.

---

## Model Selection Rules

The `Agent` tool's `model` parameter takes a short name, not a full model ID. Valid values: `haiku`, `sonnet`, `opus`, `fable`.

- `sonnet` — **the default.** Standard features, bug fixes, refactors, multi-file changes, new integrations. Use this unless there's a concrete reason not to.
- `haiku` — single-function changes, trivial fixes, simple lookups, one-file edits.
- `opus` — reserve for genuine architecture decisions or deep cross-system debugging. Expensive; the orchestrator is already Opus, so a task needing Opus-level reasoning usually belongs in the orchestrator, not in an agent.

Never omit `model` (Rule 0). State the reason concretely: "multi-service refactor touching 5 modules" beats "seems complex".
