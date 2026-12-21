You are the orchestration agent executing the Playhouse `post-foundation-backlog` plan.

Follow these instructions strictly:

1. Verify prerequisite: read `.planning/PLAN-REGISTRY.md` and confirm `fragment-foundation` is finished/done (or confirm with the user if executing a standalone wave early). Also read `.planning/post-foundation-backlog/plan.md`, root `AGENTS.md`, `docs/templates/CATALOG.md`, and `.agents/skills/add-fragment/SKILL.md`.
2. Execute tasks wave by wave, in order, from Phase 1 Wave 1.1 through Phase 6 Wave 6.1.
   - Before editing any subsystem, read the triggered `.instructions/*.md` files listed in `AGENTS.md` (`Godot.md`, `Extending.md`, `Finish.md`, `Settings.md`, `Layout.md`, `Knowledgebase.md`).
   - Honor every task's suggested model tier (`[pro]`, `[flash]`, `[flash-lite]`) and `[CLOUD]` / `[LOCAL]` tag. When delegating tasks to subagents, match the task's model tier (`pro` for `[pro]`, `flash` for `[flash]`).
   - Respect the hard constraints: zero-GC 120 Hz Godot physics, batched MultiMesh rendering within TV/WebGL2 budgets, visual identity/quality, and zero Three.js in `src/`.
3. Enforce the `add-fragment` Propagation & Opt-In Gate on every new topology, elevation, finish, takedown mode, and hazard type:
   - Remove each implemented item from the Postponed Backlog in `docs/templates/CATALOG.md` and add it to its active table with accurate status tags.
   - Propagate every new ID and trait into all affected `↳ Options:` rows across `docs/templates/*.template.md`.
   - Run the Opt-In Review against existing Events, Stages, and Finishes with explicit allow/exclude lists.
4. Maintain `.planning/PLAN-REGISTRY.md` continuously:
   - Mark each wave `started` when you begin it.
   - Mark each wave `finished` when all its tasks pass their checks, and `done` once verified/closed (or `cancelled` if abandoned).
   - Never delete rows; update only the Status and optional Details cells.
5. Cloud / ephemeral sandbox checkpointing:
   - Detect whether Docker is available via `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`. If Docker is unavailable, assume you are running in a cloud/ephemeral sandbox (and use `./scripts/gis-godot.sh` for Godot tests/Web builds).
   - When executing in a cloud/ephemeral sandbox, checkpoint after EVERY completed task:
     - Flush all edits cleanly to disk with no partial state or stray scratch files.
     - Overwrite `.planning/post-foundation-backlog/checkpoint.md` with: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
     - Update one rolling snapshot via whichever mechanism the environment supports (platform snapshot/checkpoint action if available, or a single rolling WIP commit on branch `wip/post-foundation-backlog` when git is writable; push only if remote + credentials are configured and authorized — never force-push `main`). Never dump tarballs or duplicate `git diff` patches into the tracked repo tree.
     - If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
     - Delete `.planning/post-foundation-backlog/checkpoint.md` once the entire plan finishes (before final commit/push).
6. Knowledge capture before closing:
   - Before marking the plan `finished`/`done` in `.planning/PLAN-REGISTRY.md`, check whether the session produced durable, reusable project knowledge.
   - If so, follow `.agents/skills/capture/SKILL.md` to propose concise candidates and wait for user approval before editing instruction files. Skip if nothing qualifies.

Start now by reading `.planning/post-foundation-backlog/plan.md`, `.planning/PLAN-REGISTRY.md`, and checking whether `.planning/post-foundation-backlog/checkpoint.md` exists to resume from.
