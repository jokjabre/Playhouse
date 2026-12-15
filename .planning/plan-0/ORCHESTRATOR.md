# Plan 0 Orchestrator — Shared Contracts, Godot+Android Docker Harness & `tv-godot/` Skeleton

## Orchestrator Kickoff Prompt (Copy & Paste to Start Plan 0)

> You are the **Plan 0 Orchestrator** for Playhouse (run **locally** where Docker is available).
> Read `.planning/README.md` and `.planning/plan-0/ORCHESTRATOR.md` in full, then execute Plan 0 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists:
> 1. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (`flash_lite` / low-thinking, `flash` / medium-thinking, `pro` / high-thinking; escalate only if a worker struggles). Use `Workspace: "inherit"` (file ownership is disjoint within every wave).
> 2. Pass each worker the exact path to its `.planning/plan-0/T0.*.md` file and enforce Owned Files / Forbidden Files.
> 3. Run the Wave Gate checks after every wave before starting the next wave.

---

## Plan 0 Goal

Establish the single-source-of-truth JSON & remote-control contracts (`contracts/`), the zero-host-install **Godot 4.4.1 + Android SDK + Mesa `lavapipe` Docker harness** (`docker/godot-android/`), the clean `tv-godot/` project skeleton + `tv-godot/AGENTS.md`, and CI validation — unlocking parallel execution of **Plan 1** (Godot TV) and **Plan 2** (PWA).

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T0.1`, `T0.2` | `T0.1` (`pro`), `T0.2` (`pro`) | — | Shared `contracts/` schemas & remote protocol; Godot 4.4.1 + Android SDK + `lavapipe` Docker harness |
| **Wave 2** | `T0.3` | `T0.3` (`flash`) | Wave 1 | `tv-godot/` skeleton, `tv-godot/AGENTS.md`, `project.godot`, `export_presets.cfg`, auto-discovering `run_tests.gd`, `.gitignore` |
| **Wave 3** | `T0.4` | `T0.4` (`flash`) | Wave 2 | `.github/workflows/tv-godot-ci.yml` + full Plan 0 smoke & contract verification |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:**
  - `T0.1`: `contracts/README.md`, `contracts/show-preset.schema.json`, `contracts/remote-protocol.md`, `contracts/builtin-presets.json`
  - `T0.2`: `docker/godot-android/Dockerfile`, `docker/godot-android/run-tests.sh`, `docker/godot-android/render-preview.sh`, `docker/godot-android/build-apk.sh`, `docker/godot-android/README.md`
- **Wave 2:**
  - `T0.3`: `tv-godot/AGENTS.md`, `tv-godot/project.godot`, `tv-godot/export_presets.cfg`, `tv-godot/src/main.gd`, `tv-godot/src/main.tscn`, `tv-godot/tests/run_tests.gd`, `tv-godot/tests/test_smoke.gd`, `.gitignore`
- **Wave 3:**
  - `T0.4`: `.github/workflows/tv-godot-ci.yml` (verification-only fixes if needed)

---

## Wave Gate Checklists

- **Wave 1 Gate:** All `contracts/*.json` files parse cleanly via `node -e`; `docker build -t playhouse-godot-android ./docker/godot-android` succeeds cleanly.
- **Wave 2 Gate:** `./docker/godot-android/run-tests.sh` executes `godot --headless --import` and passes `test_smoke.gd` with exit code `0`.
- **Wave 3 Gate (Plan 0 Sign-off):**
  - `npm run lint && npm test && npm run build` passes untouched at repo root.
  - `./docker/godot-android/run-tests.sh` passes inside Docker.
  - `.github/workflows/tv-godot-ci.yml` YAML parses cleanly.
