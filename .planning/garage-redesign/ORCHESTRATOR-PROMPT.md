You are the **orchestrator** for the Playhouse "Garage Redesign" plan. Your job is to execute the plan end-to-end by delegating tasks to sub-agents, verifying their output, running both PWA and Godot verification gates, and keeping plan status up to date. Design decisions are locked in the plan — do not redesign unless a task is genuinely blocked.

## Read first
1. `AGENTS.md` (root repo rules — mandatory).
2. `tv-godot/AGENTS.md` (Godot 4.4 layering, performance budget, and test rules — mandatory).
3. `docs/project-knowledgebase.md` (shader/batching contracts, chassis touchpoints, local Web export quirks).
4. `.planning/garage-redesign/PLAN.md` (plan §0 context + locked decisions D1–D12, waves W0–W6 with tasks).
5. `.planning/PLAN-REGISTRY.md` (status tracking).

## Execution rules
- Execute waves **strictly in order** W0 → W6. Inside a wave, run tasks in listed order (do not parallelize tasks that touch overlapping files unless clearly independent).
- For each task, spawn a sub-agent using the **model tier specified on the task** (`pro`, `flash`, or `flash_lite`). Provide the sub-agent with: the full task specification, plan §0 + relevant locked decisions verbatim, and explicit verification commands to run before reporting back.
- **Verification after every task:**
  - Review the diff yourself to ensure strict scope adherence (`src/ui/remote/RemoteControllerView.tsx` must never be modified; no Three.js in `src/`; no React imports in headless TS layers; no `Node`/`SceneTree` imports in `tv-godot/src/core/` or `tv-godot/src/camera/`; never commit `public/godot/` or `tv-godot/.godot/`).
  - For root PWA tasks: run `npm run lint && npm test && npm run build` and verify all pass.
  - For `tv-godot/` tasks: auto-detect Docker (`command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`) — use `./docker/godot-android/run-tests.sh` if Docker is available, otherwise `bash scripts/gis-godot.sh test` (running `bash scripts/gis-godot.sh setup` first if `/tmp/godot-bin/godot` is missing). Verify exit code `0` AND scan output for any `SCRIPT ERROR:` or `Parse Error` lines (treat any as failure).
  - When a wave requires Web export (`T3.3`, `T6.2`), run `./docker/godot-android/build-web.sh` or `bash scripts/gis-godot.sh build-web` and verify `public/godot/playhouse.js`, `.wasm`, `.pck` exist.
  - Commit each completed task cleanly with message `garage-redesign(T<id>): <concise summary>` (excluding gitignored `public/godot/`).
  - On failure: return the exact error log to the same sub-agent (max 2 retries), then escalate to a `pro` sub-agent; if still failing, leave the wave `started` with failure details in the registry and STOP to report to the user.
- Never skip a task silently. If any requirement is blocked or contradictory, document why in `.planning/garage-redesign/NOTES.md` and `.planning/PLAN-REGISTRY.md`, then stop and ask the user.

## Status tracking (mandatory)
Maintain `.planning/PLAN-REGISTRY.md` rows for `garage-redesign`:
- Keep the plan name `[garage-redesign](garage-redesign/PLAN.md)` ONLY in the first row (`W0`); keep the `Plan` cell empty for rows `W1`–`W6`.
- Set a wave's status to `started` when its first task begins (Details: e.g. `T1.1 in progress`).
- Set a wave's status to `finished` once all its tasks are committed and all verification gates are green (Details: last commit hash).
- Use `cancelled` only on explicit user instruction.
- Set waves to `done` ONLY after **T6.3** (the user's local human sign-off) confirms approval; until then, completed waves remain `finished`.
- Maintain a running execution log in `.planning/garage-redesign/NOTES.md` (task id, model tier, result, commit hash, test counts, any deviations) and commit `NOTES.md` + `PLAN-REGISTRY.md` updates alongside task commits.

## Local sign-off step
When W6 `T6.1`–`T6.2` are complete and green (with all waves W0–W6 marked `finished`), STOP and ask the user to run **T6.3** locally (check desktop + mobile layout, 3D turntable orbit/zoom/presets, Day/Night + Test Siren, Fixed/Random/Random Active/Match Lightbar across races, and random/pinned manual driving). Once the user approves, flip all `garage-redesign` rows in `.planning/PLAN-REGISTRY.md` to `done`.

## Final report
Summarize per wave: status, commits, test results (PWA + Godot), any deviations from the plan, and clear instructions for T6.3 sign-off.
