# Phase 2 Orchestrator — Camera Overhaul & Director Studio

## Orchestrator Kickoff Prompt (Copy & Paste to Start Phase 2)

> You are the **Phase 2 Orchestrator** for Playhouse (the repository root).
> Prerequisite: Phase 1 is complete and `npm run lint && npm test && npm run build` passes.
> Read `.planning/phase-2/ORCHESTRATOR.md` in full, then execute Phase 2 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists:
> 1. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (Low → `flash_lite` / low-thinking, Medium → `flash` / medium-thinking, High → `pro` / high-thinking; escalate only if a worker struggles). Use `Workspace: "inherit"` (file ownership is disjoint within every wave).
> 2. Pass each worker the exact path to its `.planning/phase-2/T2.*.md` file and enforce Owned Files / Forbidden Files.
> 3. Run `npm run lint && npm test && npm run build` at every Wave Gate before starting the next wave.

---

## Phase 2 Goal
Deliver the overhauled Camera System (6 predictable built-in modes + composable `CustomCameraRig` saved inside `ShowPreset`s) and the full YouTube Director Studio workflow (Seed Lock & Replay, 16:9 / 9:16 Viewport Framing, Clean Recording Mode, direct hotkeys, and decoupled `MediaRecorder` baseline).

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T2.1` | `T2.1` (`flash_lite`) | Phase 1 | Clean `CameraMode`, `CustomCameraRig` types, `ShowPreset` migration & tests |
| **Wave 2** | `T2.2`, `T2.3`, `T2.5` | `T2.3` (`flash_lite`), `T2.5` (`flash`), `T2.2` (`pro`) | Wave 1 | Camera modes + Custom Rig math, Framing/Seed controller, Decoupled `MediaRecorderEngine` |
| **Wave 3** | `T2.4` | `T2.4` (`flash`) | Wave 2 | Studio Camera Director tab, Seed Lock UI, Recorder/Framing bar |
| **Wave 4** | `T2.6` | `T2.6` (`pro`) | Wave 3 | Wire Custom Rig, Framing, Clean Mode, Hotkeys, and Recorder into `App.tsx` & `RaceViewport.tsx` |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:** `T2.1`: `src/types/index.ts`, `src/storage/showPresets.ts`, `src/storage/showPresetIo.ts`, `src/storage/showPresets.test.ts`
- **Wave 2:**
  - `T2.2`: `src/camera/modes.ts`, `src/camera/director.ts`, `src/camera/index.ts`, `src/camera/modes.test.ts`
  - `T2.3`: `src/rendering/framingController.ts`, `src/rendering/framingController.test.ts`, `src/types/index.ts` *(Wait: only `T2.3` touches `ViewportFraming` — OR put `ViewportFraming` into `T2.1` so Wave 2 has zero overlap on `src/types/index.ts`! Yes—`T2.1` owns `ViewportFraming` in `src/types/index.ts`)*
  - `T2.5`: `src/rendering/recorder/types.ts`, `src/rendering/recorder/mediaRecorderEngine.ts`, `src/rendering/recorder/index.ts`
- **Wave 3:** `T2.4`: `src/ui/studio/CameraDirectorTab.tsx`, `src/ui/studio/SeedLockControl.tsx`, `src/ui/studio/RecorderBar.tsx`, `src/ui/studio/StudioDrawer.tsx`, `src/ui/controls/CameraAxesControl.tsx`
- **Wave 4:** `T2.6`: `src/App.tsx`, `src/rendering/RaceViewport.tsx`, `src/rendering/inputController.ts`, `src/ui/hud/RaceHud.tsx`, `src/ui/hud/FpsCounter.tsx`

> **Orchestrator Note on `package.json`:** Add `src/camera/modes.test.ts` and `src/rendering/framingController.test.ts` to `package.json` `"test"` script at the Wave 2 Gate.

---

## Wave Gate Checklists
- **Wave 1 Gate:** `npm run lint && npm test && npm run build` passes.
- **Wave 2 Gate:** Update `package.json` `"test"` script with `src/camera/modes.test.ts` and `src/rendering/framingController.test.ts`. Run `npm run lint && npm test && npm run build`.
- **Wave 3 Gate:** `npm run lint && npm test && npm run build` passes.
- **Wave 4 Gate (Phase 2 Sign-off):** `npm run lint && npm test && npm run build` passes with 0 errors.
