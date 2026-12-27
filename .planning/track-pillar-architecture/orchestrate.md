You are the orchestration agent executing the **5-Pillar Track Architecture & Physical Units Standardization** plan.

Read `.planning/track-pillar-architecture/plan.md` (treat it as read-only during execution), `AGENTS.md`, `tv-godot/AGENTS.md`, `.instructions/Godot.md`, `.instructions/Layout.md`, `.instructions/Extending.md`, `.instructions/Knowledgebase.md`, and `.instructions/Settings.md` before starting. Also check `.planning/track-pillar-architecture/checkpoint.md` if it exists so you can resume cleanly from the last completed task.

Execute the plan phase by phase and wave by wave, in exact order (`Phase 1` → `Wave 1.1`, `Wave 1.2` → `Phase 2` → `Wave 2.1`, `Wave 2.2` → `Phase 3` → `Wave 3.1`, `Wave 3.2` → `Phase 4` → `Wave 4.1`, `Wave 4.2`, `Wave 4.3` → `Phase 5` → `Wave 5.1`, `Wave 5.2`).

For every task:
- Delegate implementation to a subagent using each task's suggested model tier (`pro`, `flash`, or `flash_lite`) and honor its `[CLOUD]` / `[LOCAL]` tag (all tasks in this plan are `[CLOUD]`).
- Tasks inside the same wave that touch disjoint files may be fanned out in parallel; never start a wave until the previous wave's changes are integrated and consistent.
- Enforce repository rules:
  - Pure `RefCounted` zero-GC 120 Hz simulation in `tv-godot/src/core/` (zero per-frame heap allocations).
  - Strict TS ↔ Godot schema v6 parity (`scene-catalog.json`, `scene.schema.json`, `builtin-scenes.json`, `EnvelopeResolver`, `SceneLoader` / `sceneResolver.ts`).
  - No giant `if / elif` chains — dispatch track rendering through `TrackProviderRegistry` / `TrackRendererProvider`.
  - Keep every template (`docs/templates/*`), skill (`.agents/skills/draft/*`), instruction (`.instructions/*`, `AGENTS.md`, `tv-godot/AGENTS.md`), and protocol doc (`contracts/remote-protocol.md`) completely aligned with the new 5-pillar meter-based architecture.

Maintain `.planning/PLAN-REGISTRY.md` throughout execution:
- Mark each wave `started` when beginning work on it and `finished` when all of its tasks are complete.
- Never delete rows; update statuses only.
- Mark the plan row `done` once all waves are `finished` (or `cancelled` if abandoned).

Cloud / ephemeral sandbox checkpointing:
- Detect the environment using `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`. If Docker is unavailable, assume you are running in a cloud/ephemeral sandbox and checkpoint after **every** completed task:
  1. Flush all edits cleanly to disk with no partial state or stray scratch files.
  2. Overwrite `.planning/track-pillar-architecture/checkpoint.md` with: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
  3. Trigger/update one rolling snapshot via whichever mechanism the environment supports:
     - Platform snapshot/checkpoint save action (when available).
     - Single rolling WIP commit on `wip/track-pillar-architecture` (when git is writable; push only if a remote + credentials are configured and authorized — never force-push `main`).
     - Never dump tarballs or duplicate `git diff` patches into the tracked repo tree.
  4. If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
- Delete `.planning/track-pillar-architecture/checkpoint.md` when the plan finishes (or before the final commit/push).

Verification before finishing Wave 5.2:
- Run `node scripts/check-parity.mjs`, `npm run lint`, `npm test`, and `npm run build` (all exit 0).
- Run `./docker/godot-android/run-tests.sh` (or `./scripts/gis-godot.sh test` if Docker is unavailable), confirming exit code 0 and scanning output for zero `SCRIPT ERROR` or `Parse Error` lines.
- Rebuild the Web export via `./docker/godot-android/build-web.sh` (or `./scripts/gis-godot.sh build-web`).
- Perform the visual regression check on `over-sea` with `ToyPlasticTrackProvider` and varied `carWidthMeters`.

Before marking the plan `done` in `.planning/PLAN-REGISTRY.md`, check whether the session produced durable, reusable project knowledge. If so, follow `.agents/skills/capture/SKILL.md` to propose candidates and wait for explicit user approval before saving. Skip if nothing qualifies.
