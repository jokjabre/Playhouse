# World Building — Foundations Orchestrator

This document coordinates the universal **Foundations** preparation workstreams (**F1–F7**) required before implementing new Locations (Bedroom, Swimming Pool, Garden, Sky Temple), Race Types (Circuit, Pursuit, Drift), or Finish Types (Photoshoot, Victory Drift, Podium, Hot Wheels Shelf, Crash).

Every workstream preserves **100% backward compatibility** with existing Playhouse presets (`over-sea` + `race`/`show` + `ocean-splash`/`endless`) and **One Render Engine ("Godot Everywhere")**.

---

## 1. Platform Policy & Guardrails

1. **Full Godot Engine During Development (Re-Strip After World Building):**
   - Do **not** restrict World Building features based on modules currently disabled in `docker/godot-android/stripped-templates/custom.py` (`godot_physics_3d`, `jolt_physics`, `gltf`, `raycast`, `noise`, `webp`, etc.).
   - Use **full standard Godot 4.4.1 export templates** across Web and Android TV while building Foundations and all World Building content packs (update `build-web.sh` / `build-apk.sh` / CI template selection as needed to use standard templates during this phase).
   - **Post-World-Building Optimization Step:** Once World Building is feature-complete, re-audit actual module usage and regenerate a lean `docker/godot-android/stripped-templates/custom.py` keeping only the modules World Building actively uses.
2. **Headless Core Purity (`tv-godot/AGENTS.md` §1):**
   - Everything under `tv-godot/src/core/` and `tv-godot/src/camera/` remains pure `RefCounted` GDScript with zero `Node`/`SceneTree`/`RenderingServer` dependencies so `./scripts/gis-godot.sh test` runs in seconds without a GPU.
   - Any optional Godot 3D Physics (`RigidBody3D`, `PhysicsServer3D`, raycast probes) lives cleanly in `tv-godot/src/rendering/` (activating `PhysicsServer3D.set_active(true)` on demand only for scenes/finishes that opt in).
3. **Performance & Memory Budgets (`tv-godot/AGENTS.md` §2):**
   - **< 50 draw calls/frame** target on Android TV Mobile Vulkan (60 FPS target).
   - **Zero per-frame heap allocations** in `SimulationStep`, `EventRuleSet`, `AiTactics`, `FinishController`, `CameraModes`, and `EnvironmentProvider.update_environment()`.
   - Keep Web `.pck` lean via shared shaders/palettes and `webp`/low-poly `.glb` props, with `RenderQualityProfile` tiers if any scene needs trimming.
4. **Phone Remote Exclusion (`AGENTS.md` §1):**
   - `/?remote=CODE` never imports `GodotViewport` or downloads Godot WASM/PCK assets.

---

## 2. Workstream Index & Dependency DAG

```text
                        ┌───────────────────────────────────┐
                        │  F1: Contracts & Scene Catalog    │
                        │  (Schema v3, Godot + TS + Bridge) │
                        └─────────────────┬─────────────────┘
                                          │
          ┌───────────────────────────────┼───────────────────────────────┐
          ▼                               ▼                               ▼
┌──────────────────────┐     ┌─────────────────────────┐     ┌─────────────────────────┐
│ F2: Location Spatial │     │ F3: Rule Engine &       │     │ F5: Camera Visibility & │
│ Blueprints, Routing, │     │ Role-Based AI Tactics   │     │ See-Through Occlusion   │
│ Circuits & Spurs     │     │ (120 Hz Core Physics)   │     │ (GPU Cutout + Hints)    │
└──────────┬───────────┘     └────────────┬────────────┘     └────────────┬────────────┘
           │                              │                               │
           └──────────────┬───────────────┘                               │
                          ▼                                               │
           ┌──────────────────────────────┐                               │
           │ F4: 3-Tier Finish System     │                               │
           │ (Natural / Assisted /        │                               │
           │  Scripted + Adaptive Rigs)   │                               │
           └──────────────┬───────────────┘                               │
                          │                                               │
                          ├───────────────────────────────────────────────┤
                          ▼                                               ▼
           ┌──────────────────────────────┐                ┌──────────────────────────┐
           │ F6: Location Asset Pipeline  │                │ F7: Studio Composer UI,  │
           │ (Procedural + Baked .glb &   │                │ Remote & Combinatorial   │
           │  TV/Web Perf Guardrails)     │                │ Smoke Test Harness       │
           └──────────────────────────────┘                └──────────────────────────┘
```

### Recommended Execution Waves

| Wave | Workstreams | Goal | Unblocks |
| :--- | :--- | :--- | :--- |
| **Wave 1** | **F1** | Promote `locationId`, `raceTypeId`, `finishTypeId`, and typed Scene Catalog across `contracts/`, `tv-godot/`, and `src/`. | All downstream workstreams share one canonical schema. |
| **Wave 2** | **F2 + F3 + F5** | Build the three core pillars in parallel: spatial blueprints & circuit/anchor track routing (**F2**), headless 120 Hz `EventRuleSet` + `AiTactics` (**F3**), and GPU sightline camera see-through + camera hints (**F5**). | Core engine can route tracks in rooms, run non-standard race rules, and see through obstacles. |
| **Wave 3** | **F4** | Decouple core physics from hardcoded ocean finish; implement Natural / Assisted / Scripted `FinishController` + adaptive `FinishRigProvider` anchored to F2's `FinishPadSlot`. | Any finish works in any location and on circuits via finish spurs. |
| **Wave 4** | **F6 + F7** | Establish the procedural + pre-baked `.glb` prop pipeline & perf profiler budgets (**F6**), wire the 3-axis Scene Composer in Web Studio / TV / Remote, and add the combinatorial smoke suite (**F7**). | Repository is 100% ready for rapid content creation (Locations, Race Types, Finishes). |

---

## 3. Workstream Summary Table

| ID | File | Core Deliverables | Primary Runtime Scope |
| :--- | :--- | :--- | :--- |
| **F1** | [`F1-contracts-and-scene-composition.md`](./F1-contracts-and-scene-composition.md) | Schema v3 (`locationId`, `raceTypeId`, `finishTypeId`, `ruleConfig`, `finishConfig`), shared `scene-catalog.json`, Godot `PresetTypes`/`PresetLoader`, TS `showPresets`/`godotBridge`, legacy migration. | `contracts/`, `tv-godot/src/core/types/`, `tv-godot/src/app/`, `src/types/`, `src/storage/`, `src/godot/` |
| **F2** | [`F2-location-blueprints-and-spatial-routing.md`](./F2-location-blueprints-and-spatial-routing.md) | `LocationSpatialBlueprint` (envelope, obstacles, anchors, finish pads), obstacle-avoiding procedural `TrackRouter`, closed-loop `Circuit` topology + lap wrapping, circuit finish spurs, `over-sea` blueprint retrofit. | `tv-godot/src/core/world/`, `tv-godot/src/core/track/`, `tv-godot/src/core/physics/` |
| **F3** | [`F3-rule-engine-and-ai-tactics.md`](./F3-rule-engine-and-ai-tactics.md) | `EventRuleSet` interface & registry inside 120 Hz `SimulationStep`, zero-alloc `PhysicsModifierData`, car roles, `AiTactics` dispatcher (replacing `Driver.gd` stub), mode-aware standings & camera focus, `race` & `show` migrated onto new seam. | `tv-godot/src/core/rules/`, `tv-godot/src/core/physics/`, `tv-godot/src/core/entities/`, `tv-godot/src/app/` |
| **F4** | [`F4-finish-system-natural-assisted-scripted.md`](./F4-finish-system-natural-assisted-scripted.md) | Remove hardcoded ocean dive from `TrackPhysics`/`AirbornePhysics`; 3-tier `FinishController` (Natural, Assisted, Scripted) + slot reservation + kinematic arc helper; optional on-demand Godot `PhysicsServer3D` (`FreeBodyBridge`) handoff for chaotic 3D crash/pile-up finishes; `FinishRigProvider` registry (native binding vs. adaptive pad prop). | `tv-godot/src/core/finishes/`, `tv-godot/src/core/physics/`, `tv-godot/src/rendering/finishes/`, `tv-godot/src/app/` |
| **F5** | [`F5-camera-visibility-and-see-through-occlusion.md`](./F5-camera-visibility-and-see-through-occlusion.md) | Global shader uniforms (`u_cam_pos`, `u_focus_pos`, `u_cutout_radius`), shared `sightline_cutout.gdshaderinc` + `world_prop.gdshader` (4×4 Bayer screen-door opaque cutout), inward room shell convention, optional Godot 3D raycast whole-prop occluder fade, `LocationCameraHints` in `CameraModes`, finish-zone camera cues. | `tv-godot/src/rendering/shaders/`, `tv-godot/src/rendering/environment/`, `tv-godot/src/camera/`, `tv-godot/src/main.gd` |
| **F6** | [`F6-location-asset-pipeline-and-perf-budgets.md`](./F6-location-asset-pipeline-and-perf-budgets.md) | Full-Godot dev template workflow (native `.glb`/`.tscn` hero props, `FastNoiseLite`, `webp`), automatic `world_prop.gdshader` injection & `MultiMesh` batching helpers, draw-call/triangle/`.pck` budgets, `RenderQualityProfile` tiers, and post-World-Building `custom.py` re-strip audit. | `tv-godot/src/rendering/environment/`, `tv-godot/assets/props/`, `docker/godot-android/`, `docs/project-knowledgebase.md` |
| **F7** | [`F7-studio-ui-remote-and-testing-harness.md`](./F7-studio-ui-remote-and-testing-harness.md) | 3-axis Scene Composer UI (Location × Race Type × Finish Type + Mix/Shuffle) in Web Studio, TV Picker metadata badges, Phone Remote commands, contract parity unit tests, headless spatial/rule/finish invariants, and full combinatorial smoke test runner. | `src/ui/`, `src/cloud/`, `tv-godot/src/ui/`, `tv-godot/tests/`, `src/**/*.test.ts` |

---

## 4. Global Definition of Done (Foundations Complete)

Foundations is declared **complete** when ALL of the following are verified:

1. **Zero Regression on Existing Shows:** All existing built-in presets (`builtin-presets.json`) load, run, splash, loop, and match visual/physics behavior identically through the new abstractions.
2. **No Hardcoded Single-World Assumptions:**
   - `TrackPhysics` and `AirbornePhysics` contain **zero** direct references to `ocean`, `OCEAN_WATER_Y`, or `splash_zone` — all finish/out-of-bounds transitions route through `FinishController` & `LocationSpatialBlueprint`.
   - `ShowDirector` contains **zero** `if location == ...` or `if finish == ...` branches — everything dispatches through typed registries.
3. **Proven Combinatorial Matrix:** At least one reference implementation per structural archetype passes the automated headless combinatorial smoke test:
   - Locations: `over-sea` (open) + a minimal headless `enclosed-test-box` fixture (verifying bounds, obstacles, anchors, finish pads, and see-through).
   - Race Types: `race` (open-ended), `show` (staggered solo), plus headless `circuit` topology invariant test.
   - Finish Types: `ocean-splash` (Natural, native + adaptive canister fallback), `endless` (None), plus headless Assisted & Scripted finish trajectory tests.
4. **All Required Repo Checks Pass:**
   - `npm run lint`
   - `npm test`
   - `npm run build`
   - `./scripts/gis-godot.sh test` (or `./docker/godot-android/run-tests.sh` when Docker is available)
   - Local Web export smoke (`./scripts/gis-godot.sh build-web`) confirms WebGL2 `gl_compatibility` shader compilation (including `world_prop.gdshader` Bayer cutout) with zero console errors.
