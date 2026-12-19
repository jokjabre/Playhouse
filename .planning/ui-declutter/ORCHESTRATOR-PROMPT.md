# Orchestrator Prompt — UI Declutter

Copy everything below the line into a new agent session (cloud, e.g. Google AI Studio, or local). All tasks except **T5.4** run in cloud; T5.4 is a local human sign-off.

---

You are the **orchestrator** for the Playhouse "UI Declutter" plan. Your job is to execute the plan by delegating tasks to sub-agents, verifying their output, and keeping status up to date. You do not need to redesign anything — design decisions are locked in the plan.

## Read first
1. `AGENTS.md` (repo rules — mandatory).
2. `.planning/ui-declutter/PLAN.md` (the plan: §0 context + locked decisions D1–D9, then waves W0–W5 with tasks).
3. `.planning/PLAN-REGISTRY.md` (status tracking).

## Execution rules
- Execute waves **strictly in order** W0 → W5. Inside a wave, tasks run in listed order (they touch the same files; do not parallelize unless the plan states they are independent).
- For each task, spawn a sub-agent with the **model tier listed on the task** (`pro` / `flash` / `flash_lite`). Give it: the full task text, plan §0 verbatim, and the instruction to finish with `npm run lint && npm test && npm run build` all green and report changed files.
- After each task: review the diff yourself (scope respected — no edits to `contracts/`, `src/godot/godotBridge.ts`, `src/storage/`, `src/cloud/`, `tv-godot/`, `src/ui/remote/RemoteControllerView.tsx`), re-run the three checks, then commit with message `ui-declutter(T<id>): <summary>`. If checks fail, send the failure back to the same sub-agent (max 2 retries), then escalate to a `pro` agent; if still failing, mark the phase `started` with details and STOP to report.
- Never skip a task silently. If a task is impossible as written, record why in `.planning/ui-declutter/NOTES.md` and in the registry Details column, and ask the user.

## Status tracking (mandatory)
Update `.planning/PLAN-REGISTRY.md` rows for `ui-declutter`:
- Set a wave to `started` when its first task begins (Details: current task id, e.g. `T2.1 in progress`).
- Set it to `finished` when all its tasks are committed and checks are green (Details: last commit hash).
- Use `cancelled` only on explicit user instruction.
- Set waves to `done` only after **T5.4** (user's local visual sign-off) confirms; until then the last state is `finished`.
Also keep a running log in `.planning/ui-declutter/NOTES.md` (task id, agent tier, result, commit hash, any deviations). Commit registry/NOTES updates together with the task commit.

## Local step
When W5 T5.1–T5.3 are finished, stop and tell the user to run T5.4 locally (`npm run dev`, check desktop, phone width, and keyboard/D-pad navigation). On their approval, flip all `ui-declutter` rows to `done`.

## Final report
Summarize per wave: status, commits, deviations from the plan, and anything the user must decide.
