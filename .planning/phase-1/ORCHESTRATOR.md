# Phase 1 Orchestrator — Core Foundation, Unified Show Presets & Emergency Fleets

## Orchestrator Kickoff Prompt (Copy & Paste to Start Phase 1)

> You are the **Phase 1 Orchestrator** for Playhouse (the repository root).
> Read `.planning/phase-1/ORCHESTRATOR.md` in full, then execute Phase 1 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists.
> For each wave:
> 1. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (Low → `flash_lite` / low-thinking, Medium → `flash` / medium-thinking, High → `pro` / high-thinking; escalate only if a worker struggles). Use `Workspace: "inherit"` (file ownership is disjoint within every wave).
> 2. Pass each worker the exact path to its `.planning/phase-1/T1.*.md` file and instruct it to follow ONLY its Owned Files and Exact Specification without modifying Forbidden Files.
> 3. Wait for all workers in the wave to complete.
> 4. Run the Wave Gate command: `npm run lint && npm test && npm run build`.
> 5. If any check fails, fix or re-delegate to the owning worker before starting the next wave.
> Do NOT start Wave `N+1` until Wave `N` passes the Wave Gate cleanly.

---

## Phase 1 Goal
Deliver the 3-tier UI simplification (launch straight into Live Show + Quick Drawer + Director Studio shell), Unified `ShowPreset`s with immutable Factory Reset, Auto Slow-Mo removal & unified `simSpeed`, full-pack splashdown waits & TV Auto-Variety, Emergency/Toy-Box fleets (Police, Fire, Ambulance, Monster/Muscle) with flashing lightbars & Off/Smart/Continuous sirens, and Sunset/Night glowing lighting.

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T1.1` | `T1.1` (`flash`) | — | Domain types, replace `demoTimeScale` → `simSpeed`, remove `slowMo` completely |
| **Wave 2** | `T1.2`, `T1.3`, `T1.4`, `T1.5`, `T1.6` | `T1.3` (`flash_lite`), `T1.2`/`T1.5`/`T1.6` (`flash`), `T1.4` (`pro`) | Wave 1 | Storage `ShowPreset`s, Fleet presets & specs, 3D emergency models/lightbars, Siren audio, Sunset/Night lighting |
| **Wave 3** | `T1.7`, `T1.8`, `T1.9` | `T1.7` (`flash_lite`), `T1.8`/`T1.9` (`flash`) | Wave 2 | Full-pack splashdown + Auto-Variety, Tier 1/2 Live HUD + Quick Drawer, Tier 3 Studio Shell + Pack Builder |
| **Wave 4** | `T1.10` | `T1.10` (`pro`) | Wave 3 | Wire everything in `App.tsx`, `RaceViewport.tsx`, `inputController.ts`, delete legacy UI files |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:**
  - `T1.1`: `src/types/index.ts`, `src/physics/config.ts`, `src/camera/index.ts`, `src/rendering/RaceViewport.tsx`, `src/storage/physicsConfigIo.ts`, `src/storage/physicsPresets.ts`, `src/ui/controls/physicsLab/sliderDefs.ts`, `package.json`, DELETE `src/camera/slowMo.ts`, DELETE `src/camera/slowMo.test.ts`
- **Wave 2:**
  - `T1.2`: `src/storage/showPresets.ts`, `src/storage/showPresetIo.ts`, `src/storage/showPresets.test.ts`, `src/storage/localStore.ts`, `src/storage/physicsPresets.ts`, `src/storage/physicsConfigIo.ts`, `src/storage/index.ts`, `package.json`
  - `T1.3`: `src/entities/fleetPresets.ts`, `src/entities/fleet.test.ts`, `src/entities/carPresets.ts`, `src/entities/carSpec.ts`, `src/entities/startingGrid.ts`, `src/entities/index.ts` *(Wait: `package.json` test script edit for `T1.2`, `T1.3` — Orchestrator adds both test paths to `package.json` at Wave 2 Gate, OR `T1.2` & `T1.3` only create their `*.test.ts` files and Orchestrator runs `tsx --test` + updates `package.json`!)*
  - `T1.4`: `src/rendering/models/emergencyParts.ts`, `src/rendering/models/carModel.ts`, `src/rendering/textures.ts`
  - `T1.5`: `src/audio/soundEngine.ts`
  - `T1.6`: `src/rendering/lighting.ts`, `src/rendering/environment.ts`, `src/rendering/postProcessing.ts`
- **Wave 3:**
  - `T1.7`: `src/rendering/raceFlow.ts`, `src/rendering/varietyDirector.ts`, `src/rendering/raceFlow.test.ts`
  - `T1.8`: `src/ui/hud/RaceHud.tsx`, `src/ui/menus/QuickDrawer.tsx`, `src/ui/controls/FleetPicker.tsx`, `src/ui/controls/ShowPresetList.tsx`
  - `T1.9`: `src/ui/studio/StudioDrawer.tsx`, `src/ui/studio/PackBuilder.tsx`, `src/ui/controls/physicsLab/sliderDefs.ts`
- **Wave 4:**
  - `T1.10`: `src/App.tsx`, `src/rendering/RaceViewport.tsx`, `src/rendering/inputController.ts`, `src/storage/index.ts`, DELETE `src/ui/menus/TitleOverlay.tsx`, DELETE `src/ui/menus/PauseModal.tsx`, DELETE `src/ui/controls/physicsLab/PhysicsLabPanel.tsx`, DELETE `src/ui/controls/physicsLab/PresetsTab.tsx`, DELETE `src/ui/controls/physicsLab/SectionPresetsBlock.tsx`

> **Orchestrator Note on `package.json`:** To avoid parallel edits to `package.json` in Wave 2, `T1.2` and `T1.3` create their `*.test.ts` files without editing `package.json`, and the Orchestrator adds `src/storage/showPresets.test.ts` and `src/entities/fleet.test.ts` to `package.json` `"test"` script at the Wave 2 Gate (and `src/rendering/raceFlow.test.ts` at the Wave 3 Gate).

---

## Wave Gate Checklists

- **Wave 1 Gate:**
  - `src/camera/slowMo.ts` and `src/camera/slowMo.test.ts` are deleted.
  - `npm run lint && npm test && npm run build` passes with 0 errors.
- **Wave 2 Gate:**
  - Add `src/storage/showPresets.test.ts` and `src/entities/fleet.test.ts` to `package.json` `"test"` script.
  - Run `npm run lint && npm test && npm run build` — all tests pass.
- **Wave 3 Gate:**
  - Add `src/rendering/raceFlow.test.ts` to `package.json` `"test"` script.
  - Run `npm run lint && npm test && npm run build` — all tests pass.
- **Wave 4 Gate (Phase 1 Sign-off):**
  - Legacy files (`TitleOverlay.tsx`, `PauseModal.tsx`, `PhysicsLabPanel.tsx`, `PresetsTab.tsx`, `SectionPresetsBlock.tsx`) are deleted.
  - Run `npm run lint && npm test && npm run build` — all checks pass.
  - Verify `grep -rn "slowMo\|demoTimeScale" src/` returns 0 matches.

---

## Failure / Recovery Protocol
- If a worker fails `npm run lint`, inspect the compiler error. If it's inside that worker's Owned Files, send a follow-up `send_message` to that same worker to fix it.
- If a worker modified a Forbidden File, revert that file (`git checkout -- <file>`) and re-instruct the worker to stay within Owned Files.
