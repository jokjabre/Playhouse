Execute the approved plan at `.planning/garage-redesign/plan.md` wave by wave, in order. Treat `plan.md` as read-only during execution.

Follow these rules strictly:
- Use each task's suggested model tier (`pro`, `flash`, or `flash_lite`) when delegating via subagents, and honor its `[CLOUD]` / `[LOCAL]` tag.
- Follow `AGENTS.md` and any applicable conditional instructions (`.instructions/Godot.md`, `.instructions/Extending.md`, `.instructions/Settings.md`, `.instructions/Knowledgebase.md`, `.instructions/Layout.md`).
- Update `.planning/PLAN-REGISTRY.md` when work starts (`started`), when each phase/wave finishes (`finished`), and when the whole plan ends (`done` or `cancelled`).
- When executing in a cloud/ephemeral sandbox (detect with `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1` — if Docker is unavailable, assume a cloud sandbox), checkpoint after each completed task:
  - Flush all edits cleanly to disk with no partial state or stray scratch files.
  - Overwrite `.planning/garage-redesign/checkpoint.md` recording: last completed task ID + summary, modified files, last verification command + result (or `skipped`), next task ID, and any notes/blockers.
  - Trigger/update one rolling snapshot via whichever mechanism the environment supports (platform checkpoint action if available, or a single rolling WIP commit on `wip/garage-redesign` when git is writable; never force-push `main`, and never dump tarballs or duplicate `git diff` patches into the tracked repo tree).
  - If a task fails or token quota appears close, stop cleanly after finishing the checkpoint instead of starting the next task.
  - Delete `.planning/garage-redesign/checkpoint.md` when the plan finishes (or before the final commit/push).
- Before finishing root PWA tasks, run and pass `npm run lint`, `npm test`, and `npm run build`.
- Do not label Godot 3D/runtime changes as `verified` until exercised live; mark them `unverified` in the final summary.
- Before marking the plan `finished`/`done`, check whether the session produced durable, reusable project knowledge. If so, invoke `.agents/skills/capture/SKILL.md` to propose candidates and wait for user approval before saving. Skip if nothing qualifies.
