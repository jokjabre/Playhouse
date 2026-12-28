You are the orchestration agent executing the **Kid's Bedroom Stage & Built-In Scene (`kids-bedroom` / `builtin-bedroom-shelf`)** plan.

Read `.planning/kids-bedroom-stage/plan.md` (treat it as read-only during execution), `.planning/kids-bedroom-stage/stage-kids-bedroom.md`, `.planning/kids-bedroom-stage/scene-bedroom-shelf.md`, `AGENTS.md`, `tv-godot/AGENTS.md`, `.instructions/Godot.md`, `.instructions/Layout.md`, `.instructions/Extending.md`, `.instructions/Finale.md`, and `.instructions/Knowledgebase.md` before starting. Also check `.planning/kids-bedroom-stage/checkpoint.md` if it exists so you can resume cleanly from the last completed task.

Execute the plan phase by phase and wave by wave, in exact order (`Phase 1` → `Wave 1.1`, `Wave 1.2` → `Phase 2` → `Wave 2.1`, `Wave 2.2` → `Phase 3` → `Wave 3.1`, `Wave 3.2` → `Phase 4` → `Wave 4.1`, `Wave 4.2`).

For every task:
- Delegate implementation to a subagent using each task's suggested model tier (`pro`, `flash`, or `flash_lite`) and honor its `[CLOUD]` / `[LOCAL]` tag (all tasks in this plan are `[CLOUD]`).
- Tasks inside the same wave that touch disjoint files may be fanned out in parallel; never start a wave until the previous wave's changes are integrated and consistent.
- Enforce repository rules:
  - Pure `RefCounted` zero-GC 120 Hz simulation in `tv-godot/src/core/` (zero per-frame heap allocations, including `CameraOcclusionProber` and `KidsBedroomEnvironment.update_environment()`).
  - Strict TS ↔ Godot schema v6 parity (`tv-godot/assets/contracts/scene-catalog.json`, `builtin-scenes.json`, `EnvelopeResolver`, `src/storage/scenes.test.ts`).
  - Keep `KidsBedroomBlueprint` as the single coordinate source of truth shared with `KidsBedroomMeshBuilder` so collision volumes, under-obstacle clearances, and the permanent East-wall Collector Shelf align 1:1 with `ScriptedSlotFinale.compute_slot_transform()`.
  - Keep `KidsBedroomEnvironment` batched via `PropBatchHelper` (`0/1/2` detail tiers, ≤ 15 environment draw calls) so total 3D scene draw calls remain strictly `< 50` in `capture_previews.gd`.
  - Respect all `.instructions/Finale.md` invariants (reset per-step outputs in `clear_step_outputs()`, never mutate `SPLASHDOWN_SAFETY_CAP_SEC`, keep `over-sea` `shelf-slot` `adaptive` unchanged).
  - Never label any dormant/new feature verified until it has been exercised live and visually checked.

Maintain `.planning/PLAN-REGISTRY.md` throughout execution:
- Mark each wave `started` when beginning work on it and `finished` when all of its tasks are complete.
- Never delete rows; update statuses only.
- Mark the plan row `done` once all waves are `finished` (or `cancelled` if abandoned).

Cloud / ephemeral sandbox checkpointing:
- Detect the environment using `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`. If Docker is unavailable, assume you are running in a cloud/ephemeral sandbox and checkpoint after **every** completed task:
  1. Flush all edits cleanly to disk with no partial state or stray scratch files.
  2. Overwrite `.planning/kids-bedroom-stage/checkpoint.md` with: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
  3. Trigger/update one rolling snapshot via whichever mechanism the environment supports:
     - Platform snapshot/checkpoint save action (when available).
     - Single rolling WIP commit on `wip/kids-bedroom-stage` (when git is writable; push only if a remote + credentials are configured and authorized — never force-push `main`).
     - Never dump tarballs or duplicate `git diff` patches into the tracked repo tree.
  4. If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
- Delete `.planning/kids-bedroom-stage/checkpoint.md` when the plan finishes (or before the final commit/push).

Verification before finishing Wave 4.2:
- Run `node scripts/check-parity.mjs`, `npm run lint`, `npm test`, and `npm run build` (all exit 0).
- Run `./docker/godot-android/run-tests.sh` (or `./scripts/gis-godot.sh test` if Docker is unavailable), confirming exit code 0 and scanning output for zero `SCRIPT ERROR` or `Parse Error` lines.
- Capture and visually inspect previews of `kids-bedroom` across `day`, `sunset`, and `night`, elevated downhill + grounded circuit, native `shelf-slot`, adaptive `photoshoot-stop` (with permanent background shelf), and adaptive `water-canister` (with permanent background shelf), verifying `< 50` draw calls, window light readability, under-obstacle clearances, and Bayer cutout fade.
- Rebuild the Web export via `./docker/godot-android/build-web.sh` (or `./scripts/gis-godot.sh build-web`).

Before marking the plan `done` in `.planning/PLAN-REGISTRY.md`, check whether the session produced durable, reusable project knowledge. If so, follow `.agents/skills/capture/SKILL.md` to propose candidates and wait for explicit user approval before saving. Skip if nothing qualifies.
