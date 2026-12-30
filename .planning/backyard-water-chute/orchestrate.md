Execute `.planning/backyard-water-chute/plan.md` wave by wave, in strict order, treating `plan.md` as read-only. Before starting each task, consult the relevant sibling fragment docs (`stage-backyard.md`, `track-water-chute.md`, `track-slide-run.md`, `scene-builtin-backyard-slide.md`) and reference images under `.planning/backyard-water-chute/refs/`.

Execution rules:
- Track phase/wave progress in `.planning/PLAN-REGISTRY.md`: mark each wave `started` when beginning, `finished` when all its tasks pass verification, and mark the plan `done` once all waves finish (or `cancelled` if aborted).
- Honor each task's `[pro]` / `[flash]` / `[flash_lite]` tier and `[CLOUD]` / `[LOCAL]` tag when delegating work.
- Follow all repository rules in `AGENTS.md`, `.instructions/Godot.md`, `.instructions/Knowledgebase.md`, `.instructions/Finale.md`, and `.instructions/Extending.md`.
- Keep 120 Hz simulation hooks zero-GC, batch repeated props with `MultiMeshInstance3D`, keep custom `.gdshader` uniforms as `float` for WebGL2/ANGLE compatibility and register them in `ShaderWarmup.start()`, preserve `FinaleRuntimeContext.clear_step_outputs()` and untouched `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`, and do not rebuild Godot exports unless explicitly requested.
- Cloud sandbox checkpointing: detect environment with `./scripts/detect-env.sh --value PLAYHOUSE_ENV`. Trigger checkpointing ONLY when it prints `cloud` (a local workstation with Docker stopped is `local`, not `cloud`). When in `cloud`, after each completed task:
  1. Flush all edits cleanly to disk with no partial state or stray scratch files.
  2. Overwrite `.planning/backyard-water-chute/checkpoint.md` recording: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
  3. Trigger/update one rolling snapshot via platform snapshot/checkpoint save action when available, or a single rolling WIP commit on `wip/backyard-water-chute` (push only if remote + credentials are configured and authorized; never force-push `main`; never dump tarballs or duplicate `git diff` patches into the tracked repo tree).
  4. If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
  5. Delete `.planning/backyard-water-chute/checkpoint.md` when the plan finishes (or before the final commit/push).
- Before marking the plan `done`, check whether the session produced durable, reusable project knowledge. If so, invoke `.agents/skills/capture/SKILL.md` to propose candidates and wait for explicit user approval before saving. Skip if nothing qualifies.
