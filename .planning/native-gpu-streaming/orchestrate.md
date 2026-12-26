Execute Phase 1 of the approved plan at `.planning/native-gpu-streaming/plan.md` wave by wave (`Wave 1.1` through `Wave 1.6`, `T-01`–`T-15`), in order. Treat `plan.md` as read-only during execution.

Follow these rules strictly:
- Stop after Phase 1 completes (`T-15`). Do NOT execute Phase 2 (which requires a dedicated UI rethink & `/draft`), Phase 3, or Phase 4 unless explicitly instructed.
- Use each task's suggested model tier (`pro`, `flash`, or `flash_lite`) when delegating via subagents, and honor its `[CLOUD]` / `[LOCAL]` tag (`T-14` requires real local hardware: GTX 1060 + K07PRO tablet).
- Follow `AGENTS.md`, `tv-godot/AGENTS.md`, and applicable conditional instructions (`.instructions/Godot.md`, `.instructions/Knowledgebase.md`, `.instructions/Extending.md`, `.instructions/Settings.md`, `.instructions/AndroidRelease.md`, `.instructions/Layout.md`).
- Update `.planning/PLAN-REGISTRY.md` when work starts (`started`), when each wave finishes (`finished`), and when Phase 1 ends (`done`).
- When executing in a cloud/ephemeral sandbox (detect with `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1` — if Docker is unavailable, assume a cloud sandbox), checkpoint after each completed task:
  - Flush all edits cleanly to disk with no partial state or stray scratch files.
  - Overwrite `.planning/native-gpu-streaming/checkpoint.md` recording: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
  - Trigger/update one rolling snapshot via whichever mechanism the environment supports (platform checkpoint action if available, or a single rolling WIP commit on `wip/native-gpu-streaming` when git is writable; never force-push `main`, and never dump tarballs or duplicate `git diff` patches into the tracked repo tree).
  - If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
  - Delete `.planning/native-gpu-streaming/checkpoint.md` when Phase 1 finishes (or before the final commit/push).
- During `T-15` (Phase 1 Relic Sweep), remove obvious dead PoC/superseded artifacts, and explicitly pause to ask the user before deleting any borderline items.
- Verify Godot changes using the environment-appropriate suite (`./docker/godot-android/run-tests.sh` or `./scripts/gis-godot.sh test`, scanning output for `SCRIPT ERROR` / `Parse Error`, plus Web export rebuild `build-web`). Verify C++ GDExtension & Android Receiver builds cleanly. Before finishing any root PWA task, run and pass `npm run lint`, `npm test`, and `npm run build`.
- Do not label native/3D/streaming runtime changes as `verified` until exercised live; mark any unexercised platform/branch (such as Windows or untested GPUs) as `unverified` in the final summary.
- Before marking Phase 1 `finished`/`done`, check whether the session produced durable, reusable project knowledge. If so, invoke `.agents/skills/capture/SKILL.md` to propose candidates and wait for user approval before saving. Skip if nothing qualifies.
