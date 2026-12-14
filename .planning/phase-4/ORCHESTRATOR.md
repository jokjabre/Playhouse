# Phase 4 Orchestrator — Splashdown Polish, Water Troughs & Deterministic 60fps Recorder

## Orchestrator Kickoff Prompt (Copy & Paste to Start Phase 4)

> You are the **Phase 4 Orchestrator** for Playhouse (the repository root).
> Prerequisite: Phase 3 is complete and `npm run lint && npm test && npm run build` passes.
> Read `.planning/phase-4/ORCHESTRATOR.md` in full, then execute Phase 4 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists:
> 1. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (Low → `flash_lite` / low-thinking, Medium → `flash` / medium-thinking, High → `pro` / high-thinking; escalate only if a worker struggles). Use `Workspace: "inherit"` (file ownership is disjoint within every wave).
> 2. Pass each worker the exact path to its `.planning/phase-4/T4.*.md` file and enforce Owned Files / Forbidden Files.
> 3. Run `npm run lint && npm test && npm run build` at every Wave Gate before starting the next wave.

---

## Phase 4 Goal
Upgrade the visual & gameplay spectacle for toddlers and YouTube thumbnails without sacrificing `tv-low` frame rates:
1. Multi-stage mega splash plumes (`particles.ts`) + floating toy-box splash rings/targets (`splashProps.ts`) + smoother buoyant bobbing (`waterPhysics.ts`).
2. Mid-track shallow water-skim troughs (headless track geometry/physics + shimmering Three.js water strip & rooster-tail spray).
3. Deterministic locked-60fps `WebCodecs` recorder engine plugged behind the Phase 2 `VideoRecorderEngine` interface.
4. `tv-low` GPU draw-call & particle budget audit.

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T4.1`, `T4.2`, `T4.3` | `T4.1` (`flash_lite`), `T4.2`/`T4.3` (`flash`) | Phase 3 | Mega splash plumes; Floating splash targets & buoyancy; Headless water trough geometry & physics |
| **Wave 2** | `T4.4`, `T4.5` | `T4.4` (`flash`), `T4.5` (`pro`) | Wave 1 | Three.js water trough mesh + rooster-tail spray; `WebCodecs` deterministic 60fps recorder engine |
| **Wave 3** | `T4.6` | `T4.6` (`flash`) | Wave 2 | Wire Phase 4 features into `RaceViewport.tsx`, `CustomTrackSliders.tsx`, `RecorderBar.tsx`, `tv-low` perf audit |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:**
  - `T4.1`: `src/rendering/particles.ts`
  - `T4.2`: `src/rendering/splashProps.ts`, `src/physics/waterPhysics.ts`
  - `T4.3`: `src/types/index.ts`, `src/track/geometry.ts`, `src/track/generator.ts`, `src/track/presets.ts`, `src/physics/trackPhysics.ts`, `src/physics/sim.test.ts`
- **Wave 2:**
  - `T4.4`: `src/rendering/track/trackGeometry.ts`, `src/rendering/track/trackMaterials.ts`, `src/rendering/track/trackMesh.ts`
  - `T4.5`: `src/rendering/recorder/webCodecsEngine.ts`, `src/rendering/recorder/index.ts`, `src/rendering/recorder/types.ts`
- **Wave 3:**
  - `T4.6`: `src/rendering/RaceViewport.tsx`, `src/ui/controls/CustomTrackSliders.tsx`, `src/ui/studio/RecorderBar.tsx`, `src/storage/showPresetIo.ts`

---

## Wave Gate Checklists
- **Wave 1 Gate:** `npm run lint && npm test && npm run build` passes.
- **Wave 2 Gate:** `npm run lint && npm test && npm run build` passes.
- **Wave 3 Gate (Phase 4 Sign-off):** `npm run lint && npm test && npm run build` passes with 0 errors.
