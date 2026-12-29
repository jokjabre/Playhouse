Execute `.planning/pack-pacing-auto-director/plan.md` wave by wave, in strict order, treating `plan.md` as read-only.

Execution rules:
- Track phase/wave progress in `.planning/PLAN-REGISTRY.md`: mark each wave `started` when beginning, `finished` when all its tasks pass verification, and mark the plan `done` once all waves finish (or `cancelled` if aborted).
- Honor each task's `[pro]` / `[flash]` / `[flash_lite]` tier and `[CLOUD]` / `[LOCAL]` tag when delegating work.
- Respect all repository rules in `AGENTS.md`, `.instructions/Godot.md`, `.instructions/Finale.md`, and `.instructions/Settings.md`. Never mutate `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`, always clear per-step finale outputs in `FinaleRuntimeContext.clear_step_outputs()`, and do not rebuild Godot exports unless explicitly requested.
- Cloud sandbox checkpointing: detect environment with `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`. If Docker is unavailable (cloud/ephemeral sandbox such as Google AI Studio), checkpoint after EVERY completed task:
  1. Flush all edits cleanly to disk with no stray scratch files.
  2. Overwrite `.planning/pack-pacing-auto-director/checkpoint.md` with: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
  3. Trigger a platform snapshot/checkpoint save if available, or make a single rolling WIP commit on `wip/pack-pacing-auto-director` (push only if remote/credentials are configured and authorized; never force-push `main`; never dump tarballs or patches into tracked files).
  4. If a task fails or token quota is nearly exhausted, stop cleanly after writing the checkpoint rather than starting the next task.
  5. Delete `.planning/pack-pacing-auto-director/checkpoint.md` once the entire plan completes.
- Before marking the plan `done`, check whether the session uncovered durable, reusable project knowledge; if so, follow `.agents/skills/capture/SKILL.md` to propose candidates and wait for explicit user approval before saving.
