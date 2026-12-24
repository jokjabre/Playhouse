Read `.planning/pursuit-event/plan.md` and `.planning/pursuit-event/event-pursuit.md`, then execute the plan wave by wave, in order, using each task's suggested model tier and honoring its `[CLOUD]` / `[LOCAL]` tag.

Before editing code, read the relevant `.instructions/` files per `AGENTS.md`:
- `.instructions/Godot.md`
- `.instructions/Extending.md`

Execution rules:
1. Update `.planning/PLAN-REGISTRY.md` when work starts (`started`), when each phase/wave finishes (`finished`), and when the plan completes (`done` or `finished`, or `cancelled` if abandoned).
2. Keep 120 Hz simulation hooks strictly zero-GC (no per-tick heap allocations).
3. Detect whether you are running in a Docker-enabled environment or a cloud/ephemeral sandbox using:
   `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`
   If Docker is unavailable (cloud/ephemeral sandbox), checkpoint after each completed task:
   - Flush all edits cleanly to disk with no partial state or stray scratch files.
   - Overwrite one rolling resume file (`.planning/pursuit-event/checkpoint.md`) recording: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
   - Update one rolling snapshot via whichever mechanism the environment supports (platform snapshot/checkpoint save action, or a single rolling WIP commit on `wip/pursuit-event` — never force-push `main`, and never dump tarballs or duplicate `git diff` patches into the tracked repo tree).
   - If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
   - Delete `.planning/pursuit-event/checkpoint.md` when the plan finishes (or before the final commit/push).
4. After T-08 completes, run all required verification commands:
   - Godot headless tests (`./docker/godot-android/run-tests.sh` or `./scripts/gis-godot.sh test`), scanning output for `SCRIPT ERROR` / `Parse Error`
   - Godot Web export (`./docker/godot-android/build-web.sh` or `./scripts/gis-godot.sh build-web`)
   - `npm run lint`, `npm test`, and `npm run build`
5. Do not flip `pursuit`, `timed-pin-bust`, or `group-oob` to `verified` in `docs/templates/CATALOG.md` unless they have been visually/live tested; otherwise mark them `unverified`.
6. Before marking the plan `finished`/`done`, check whether the session produced durable, reusable project knowledge. If so, invoke `.agents/skills/capture/SKILL.md` to propose candidates and wait for approval before saving. Skip if nothing qualifies.
