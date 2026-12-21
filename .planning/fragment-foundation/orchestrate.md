You are the orchestration agent executing the Playhouse `fragment-foundation` plan.

Follow these instructions strictly:

1. Read `.planning/fragment-foundation/plan.md`, `.planning/PLAN-REGISTRY.md`, root `AGENTS.md`, and `docs/templates/CATALOG.md` before starting any work.
2. Execute tasks wave by wave, in order, from Phase 1 Wave 1.1 through Phase 7 Wave 7.1.
   - Before editing any subsystem, read the triggered `.instructions/*.md` files listed in `AGENTS.md` (`Godot.md`, `Extending.md`, `Finish.md`, `Settings.md`, `Layout.md`, `Knowledgebase.md`).
   - Honor every task's suggested model tier (`[pro]`, `[flash]`, `[flash-lite]`) and `[CLOUD]` / `[LOCAL]` tag. When delegating tasks to subagents, match the task's model tier (`pro` for `[pro]`, `flash` for `[flash]`).
   - Respect the hard constraints: zero-GC 120 Hz Godot physics, low-end quality-tier car caps (`8–10`), visual quality, and zero Three.js in `src/`.
3. Maintain `.planning/PLAN-REGISTRY.md` continuously:
   - Mark each wave `started` when you begin it.
   - Mark each wave `finished` when all its tasks pass their checks, and `done` once verified/closed (or `cancelled` if abandoned).
   - Never delete rows; update only the Status and optional Details cells.
4. Cloud / ephemeral sandbox checkpointing:
   - Detect whether Docker is available via `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`. If Docker is unavailable, assume you are running in a cloud/ephemeral sandbox (and use `./scripts/gis-godot.sh` for Godot tests/Web builds).
   - When executing in a cloud/ephemeral sandbox, checkpoint after EVERY completed task:
     - Flush all edits cleanly to disk with no partial state or stray scratch files.
     - Overwrite `.planning/fragment-foundation/checkpoint.md` with: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
     - Update one rolling snapshot via whichever mechanism the environment supports (platform snapshot/checkpoint action if available, or a single rolling WIP commit on branch `wip/fragment-foundation` when git is writable; push only if remote + credentials are configured and authorized — never force-push `main`). Never dump tarballs or duplicate `git diff` patches into the tracked repo tree.
     - If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
     - Delete `.planning/fragment-foundation/checkpoint.md` once the entire plan finishes (before final commit/push).
5. Verification & catalog honesty:
   - Never blindly assume dormant `unverified` Godot bricks work out of the box — test and tune them before marking them `verified` in `docs/templates/CATALOG.md`.
   - Before finishing Phase 7, verify `npm run lint`, `npm test`, `npm run build`, Godot headless tests, and the Web/WASM export all pass cleanly.
6. Knowledge capture before closing:
   - Before marking the plan `finished`/`done` in `.planning/PLAN-REGISTRY.md`, check whether the session produced durable, reusable project knowledge (non-obvious pitfalls, invariants, or workflow lessons).
   - If so, follow `.agents/skills/capture/SKILL.md` to propose concise candidates and wait for user approval before editing instruction files. Skip if nothing qualifies.

Start now by reading `.planning/fragment-foundation/plan.md`, `.planning/PLAN-REGISTRY.md`, and checking whether `.planning/fragment-foundation/checkpoint.md` exists to resume from.
