# Plan 1 Orchestrator — Native Godot 4 Android TV Presentation App

## Orchestrator Kickoff Prompt (Copy & Paste to Start Plan 1)

> You are the **Plan 1 Orchestrator** for Playhouse TV (`tv-godot/`). Run **locally** where Docker is available.
> Prerequisite: **Plan 0** is complete (`contracts/` exists, `playhouse-godot-android` Docker image builds, `./docker/godot-android/run-tests.sh` passes).
> Read `.planning/README.md`, `tv-godot/AGENTS.md`, `contracts/README.md`, and `.planning/plan-1/ORCHESTRATOR.md` in full, then execute Plan 1 strictly wave-by-wave according to its Wave DAG, File Ownership Matrix, and Wave Gate Checklists:
> 1. Launch all tasks in the wave in parallel using the lowest-cost model tier suited to each task's Complexity (`flash_lite` / low-thinking, `flash` / medium-thinking, `pro` / high-thinking; escalate only if a worker struggles). Use `Workspace: "inherit"` (file ownership is disjoint within every wave).
> 2. Pass each worker the exact path to its `.planning/plan-1/T1.*.md` file and enforce Owned Files / Forbidden Files.
> 3. Run `./docker/godot-android/run-tests.sh` at every Wave Gate (plus `./docker/godot-android/render-preview.sh` from Wave 3 onward) before starting the next wave.

---

## Plan 1 Goal

Build a locked-60 FPS, console-grade **Godot 4.4 (Mobile Vulkan)** native Android TV presentation app under `tv-godot/`:
- **Pure Headless Simulation Parity:** Port Playhouse's deterministic track generator, endless streaming, rigid-body/water/air physics, vehicle fleets, and 7-mode camera director into zero-GC `RefCounted` GDScript.
- **TV Visuals & Audio:** Hardware 4x in-tile MSAA, ACES HDR IBL lighting (Day / Sunset / Night), `< 50` draw calls via `MultiMeshInstance3D` + merged chunk meshes, PBR clearcoat diecast car paint + flashing emergency lightbars, GPU particles, and lock-free DSP audio/sirens.
- **Pluggable Extension Seams:** Typed registries for `EnvironmentProvider`, `RunModeHandler`, and `FinishHandler` so future locations, run modes, and finishes plug in cleanly.
- **Ultra-Lean 4K 10-Foot Presentation UI:** Pause/Play, Next, large visual-preview Preset Cards (D-pad navigable), and scannable QR code paired with the PWA remote via Firestore REST API.

---

## Wave Dependency Graph (DAG)

| Wave | Tasks (Parallel Within Wave) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave 1** | `T1.1` | `T1.1` (`flash_lite`) | Plan 0 | Core `RefCounted` data types, Mulberry32 PRNG, `Vec3` & Frenet math + `test_math.gd` |
| **Wave 2** | `T1.2`, `T1.3`, `T1.5` | `T1.2` (`pro`), `T1.3` (`flash`), `T1.5` (`pro`) | Wave 1 | Track generator/geometry/endless stream; Entities/fleets/grid; Camera director & 7 modes |
| **Wave 3** | `T1.4`, `T1.6`, `T1.8` | `T1.4` (`pro`), `T1.6` (`pro`), `T1.8` (`flash`) | Wave 2 | Full physics & collisions; PBR HDR lighting/sky/ocean + `EnvironmentProvider` seam; GPU particles & DSP audio/sirens |
| **Wave 4** | `T1.7`, `T1.9` | `T1.7` (`pro`), `T1.9` (`flash`) | Wave 3 | Instanced track/trough & PBR diecast car meshes (`<50` draw calls); Show director (`RunMode`/`Finish` seams), preset loader & Firebase REST remote |
| **Wave 5** | `T1.10` | `T1.10` (`flash`) | Wave 4 | 4K 10-foot TV Presentation UI (Pause/Next, Preset Cards, QR Code, Dynamic 3D Scaler) & `main.gd` integration |
| **Wave 6** | `T1.11` | `T1.11` (`pro`) | Wave 5 | Visual PNG audit (`render-preview.sh`), TV perf/draw-call check, signed `playhouse-tv.apk` build & CI/docs cutover |

---

## File Ownership Matrix (Zero Overlap Within Any Wave)

- **Wave 1:**
  - `T1.1`: `tv-godot/src/core/types/domain_types.gd`, `tv-godot/src/core/types/preset_types.gd`, `tv-godot/src/core/types/sim_types.gd`, `tv-godot/src/core/math/deterministic_rng.gd`, `tv-godot/src/core/math/vec3_math.gd`, `tv-godot/tests/test_math.gd`
- **Wave 2:**
  - `T1.2`: `tv-godot/src/core/track/track_presets.gd`, `tv-godot/src/core/track/track_geometry.gd`, `tv-godot/src/core/track/track_generator.gd`, `tv-godot/src/core/track/endless_stream.gd`, `tv-godot/tests/test_track.gd`
  - `T1.3`: `tv-godot/src/core/entities/car_presets.gd`, `tv-godot/src/core/entities/car_spec.gd`, `tv-godot/src/core/entities/fleet_presets.gd`, `tv-godot/src/core/entities/starting_grid.gd`, `tv-godot/tests/test_entities.gd`
  - `T1.5`: `tv-godot/src/camera/camera_director.gd`, `tv-godot/src/camera/camera_modes.gd`, `tv-godot/tests/test_camera.gd`
- **Wave 3:**
  - `T1.4`: `tv-godot/src/core/physics/physics_config.gd`, `tv-godot/src/core/physics/rigid_body.gd`, `tv-godot/src/core/physics/track_physics.gd`, `tv-godot/src/core/physics/airborne_physics.gd`, `tv-godot/src/core/physics/water_physics.gd`, `tv-godot/src/core/physics/collisions.gd`, `tv-godot/src/core/physics/driver.gd`, `tv-godot/src/core/physics/spatial_index.gd`, `tv-godot/src/core/physics/fixed_step.gd`, `tv-godot/src/core/physics/simulation_step.gd`, `tv-godot/tests/test_physics.gd`
  - `T1.6`: `tv-godot/src/rendering/environment/environment_provider.gd`, `tv-godot/src/rendering/environment/environment_registry.gd`, `tv-godot/src/rendering/environment/over_sea_environment.gd`, `tv-godot/src/rendering/environment/ocean.gdshader`, `tv-godot/src/rendering/environment/lighting_presets.gd`
  - `T1.8`: `tv-godot/src/rendering/particles/particle_pool.gd`, `tv-godot/src/audio/sound_engine.gd`, `tv-godot/src/audio/siren_synth.gd`
- **Wave 4:**
  - `T1.7`: `tv-godot/src/rendering/track/track_mesh_builder.gd`, `tv-godot/src/rendering/track/track_materials.gd`, `tv-godot/src/rendering/track/track_chunk_renderer.gd`, `tv-godot/src/rendering/models/car_mesh_builder.gd`, `tv-godot/src/rendering/models/emergency_parts.gd`, `tv-godot/src/rendering/models/car_livery_texture.gd`
  - `T1.9`: `tv-godot/src/app/run_mode_registry.gd`, `tv-godot/src/app/finish_registry.gd`, `tv-godot/src/app/show_director.gd`, `tv-godot/src/app/preset_loader.gd`, `tv-godot/assets/contracts/builtin-presets.json`, `tv-godot/src/cloud/firebase_rest_client.gd`, `tv-godot/src/cloud/remote_receiver.gd`, `tv-godot/tests/test_remote_and_presets.gd`
- **Wave 5:**
  - `T1.10`: `tv-godot/src/ui/qr_matrix.gd`, `tv-godot/src/ui/qr_overlay.gd`, `tv-godot/src/ui/preset_card.gd`, `tv-godot/src/ui/preset_picker_overlay.gd`, `tv-godot/src/ui/presentation_hud.gd`, `tv-godot/src/ui/tv_perf_scaler.gd`, `tv-godot/src/main.gd`, `tv-godot/tests/test_ui_navigation.gd`
- **Wave 6:**
  - `T1.11`: `tv-godot/tests/capture_previews.gd`, `.github/workflows/build-tv-apk.yml`, `docs/android-tv-install.md` (plus targeted bug fixes in `tv-godot/src/` if visual/perf audit finds any)

---

## Wave Gate Checklists

- **Wave 1 Gate:** `./docker/godot-android/run-tests.sh` passes `test_smoke.gd` + `test_math.gd`.
- **Wave 2 Gate:** `./docker/godot-android/run-tests.sh` passes `test_track.gd`, `test_entities.gd`, and `test_camera.gd`.
- **Wave 3 Gate:** `./docker/godot-android/run-tests.sh` passes `test_physics.gd`; environment & particles/audio import with zero shader/script errors.
- **Wave 4 Gate:** `./docker/godot-android/run-tests.sh` passes `test_remote_and_presets.gd`; track/car builders import cleanly.
- **Wave 5 Gate:** `./docker/godot-android/run-tests.sh` passes `test_ui_navigation.gd` and all prior suites.
- **Wave 6 Gate (Plan 1 Sign-off):**
  - `./docker/godot-android/render-preview.sh` emits all 5 PNG previews and visual inspection passes.
  - `./docker/godot-android/build-apk.sh` emits signed `playhouse-tv.apk`.
  - `npm run lint && npm test && npm run build` passes at repo root.
