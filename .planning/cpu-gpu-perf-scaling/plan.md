# CPU/GPU Performance & Auto-Detectable Visual Scaling

## Measured Baseline (16 Cars, Web 60 Hz Profile)

Four headless profiling passes (`Godot 4.4.1`, native x86_64 on i5-6600K + GTX 1060 6GB; single-threaded WebAssembly GDScript runs roughly ~6–10× slower than native, modeled at **~8×** below against a **16.67 ms** 60 FPS frame budget):

| Subsystem | Native (ms/f) | Est. Web WASM (~8×) | Share | Key Finding |
|---|---:|---:|---:|---|
| `_step_active_simulation` | 2.027 ms | ~16.2 ms | 73% | Dominates CPU; alone exceeds 60 FPS budget in WASM |
| `_update_camera_frame` | 0.519–0.561 ms | ~4.3 ms | 19% | Slow across all 6 camera modes due to `Object.get()` reflection |
| `CarMeshBuilder.update_pack` | 0.177 ms (interp) / 0.084 ms (no-interp) | ~1.4 ms | 6% | 53% is quaternion `slerp` + 64 wheel transforms/frame |
| `_sort_racers_in_place` | 0.053 ms | ~0.4 ms | 2% | Small |
| `ParticlePool.step` (typical / 256 max) | 0.006 / 0.097 ms | 0.05 / ~0.8 ms | <1% | Tiny at idle; spikes during splashes/confetti |
| `OverSeaEnvironment` + `Track` + `FX` + `Sound` | ~0.075 ms | ~0.6 ms | <3% | Already light |
| **Total per frame (16 cars)** | **~2.85 ms** | **~22.8 ms (~44 FPS)** | **100%** | CPU-bound in WASM while strong GPU sits near idle |

Additional measured hotspots:

- **Airborne `TrackPhysics` spike:** Grounded 16-car substep = `0.526 ms` (`pack_metrics` 0.128, `susp_pose` 0.098, `sample_fast` 0.081, `probe_scalars` 0.077, `lateral_rail` 0.071, `lat_bounds` 0.037, `hazards` 0.034). When cars go airborne, `TrackPhysics` jumps **3.5× to `1.873 ms/substep`** (~15 ms in WASM) due to nearest-track search + 10-point `CAR_BODY_POINTS` loops in `airborne_physics.gd`.
- **AI decimation bypassed on Web 60 Hz:** `simulation_step.gd` line 371 checks `params.sub_dt >= 0.012`, which is always `true` at Web's 60 Hz (`sub_dt = 0.0167`). In Pursuit, AI alone reaches **40% of substep time**.
- **Round-reset freeze:** `TrackChunkRenderer.setup_course()` takes **134–138 ms native** (**~1.1 s frozen in WASM**) building 8 chunks synchronously despite `_pending_chunk_slices` draining already existing.

**Targets after Phase 1 + Phase 2:**
- 16-car Web `< 1.0 ms/f` native (`< 8 ms/f` est. WASM, locked 60 FPS).
- Round-reset spike `< 35 ms` native.
- Android TV ≤ 50 draw calls / locked 60 FPS on `Low (TV)` / `Medium`.
- PC and strong mobile GPUs visibly utilized on `High` / `Ultra GPU` with seamless auto-detect + Settings toggle.

## Confirmed Decisions

1. **Web FPS Cap Default:** Default Web pacing cap is **60 FPS** (`FPS_CAP_60 = 60`), with a Settings toggle allowing `30 FPS`, `60 FPS`, and `Uncapped` (`0`). `?maxfps=0` remains supported as a URL override.
2. **`Ultra GPU` Mode Visuals:** Maximize visual fidelity on strong PC/mobile GPUs while keeping `Low (TV)` and `Medium` on the fast `unshaded` MatCap path:
   - Real-time directional shadows (2048 atlas, soft shadow filtering, `_shadow_proxy_mm` + chunk shadow casting, plus a dedicated lit shadow-receiving track/prop shader path enabled **only** when `shadows_enabled` is true).
   - HDR glow/bloom (including daytime glint highlights).
   - Max-detail ocean (`env_detail_level = 3`, 64×64 subdivision, crisp dual-ripple caustics & sparkle).
   - Enhanced clearcoat/fresnel/specular car paint.
   - Higher 3D resolution scale (up to `1.25×` / DPR up to `2.0`).
   - MSAA enabled where supported (native desktop + guarded WebGL2 `ultra`).
3. **Tier C Contingency:** Gated behind Phase 3's real-hardware benchmark. If GDScript physics in WASM still saturates a CPU core or exceeds budget, implement a **C++ (`godot-cpp`) GDExtension** targeting single-threaded Emscripten WASM (zero COOP/COEP headers required) + Android ARM64/ARMv7 `.so`, behind a `SimBackendAdapter` with transparent GDScript fallback.

## Location & Model-Tier Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  4  |   7   |     3      | **14** |
|  LOCAL   |  0  |   1   |     0      | **1** |

*(Phase 4 / Tier C accounts for 2 `pro` tasks [`T-13`, `T-14`] and 1 `flash_lite` task [`T-15`], executed only if Phase 3 fails its Go/No-Go gate.)*

---

## Phase 1: Tier A — CPU Hotspot Elimination & GPU Offload

### Wave 1.1: Eliminate Hot-Loop CPU Waste (Camera, AI Cadence, Physics)

- [T-01] Remove `Object.get()` reflection from `CameraDirector` & `CameraModes` - **[CLOUD] [flash]**
  Add typed `StartingGrid.GridRacerState` / `SimTypes.RacerStateData` fast paths to `CameraDirector.is_racer_camera_excluded()`, `read_racer_kinematics()`, `read_bool()`, `read_float()`, and `CameraModes._read_string_prop()` / `_read_int_prop()` in `tv-godot/src/camera/camera_director.gd` and `tv-godot/src/camera/camera_modes.gd`. Collapse `compute_lead_group_target()`'s repeated exclusion/kinematics passes over `sorted_racers` into a single pass using pre-allocated scratch arrays (zero per-frame heap allocations).
  Verify with `./docker/godot-android/run-tests.sh` (specifically `test_camera.gd`) and confirm `_update_camera_frame` drops from ~0.54 ms to `< 0.08 ms` native.

- [T-02] Profile-driven deterministic AI tick decimation on Web - **[CLOUD] [flash]**
  Add `ai_tick_divider: int` to `tv-godot/src/rendering/render_quality_profile.gd` (`2` on native 120 Hz → 60 Hz AI; `2` or `3` on Web 60 Hz → 20–30 Hz AI) and plumb through `ShowDirector` → `SimulationStep`. Replace the `params.sub_dt >= 0.012` guard in `tv-godot/src/core/physics/simulation_step.gd` line 371 with staggered deterministic decimation `(ai_cache._ai_tick_counter + i) % divider == 0` so AI work spreads evenly across ticks with zero frame spikes, stays strictly keyed to the fixed-step counter (never visual frames), and resets on `ShowDirector.reset_round`.
  Add/update a headless invariance test in `tv-godot/tests/test_physics.gd` and run `./docker/godot-android/run-tests.sh` confirming zero regressions in cutout/pursuit tests.

- [T-03] Optimize `TrackPhysics` & `AirbornePhysics` hot loops - **[CLOUD] [pro]**
  In `tv-godot/src/core/physics/rigid_body.gd` and `tv-godot/src/core/physics/track_physics.gd`:
  1. Add hint-accelerated `RigidBody.sample_track_scalars_fast_into(course, s, out_sample, hint_lo)` and use it for the 10 m straightness lookahead probe (replacing unhinted binary search every substep).
  2. Reuse the already-sampled `hint_lo` and skip redundant `get_broken_side_mask` / `compute_lateral_bounds_into` calls when `racer.s` did not cross a hazard boundary.
  3. In `tv-godot/src/core/physics/airborne_physics.gd`, add a fast bounding-sphere/height early-out before the 10-point `CAR_BODY_POINTS` loops in `_collide_side_rails()` and `min_body_y` (only scan all 10 points when within 0.85 m of deck/floor/rail bounds), and pass per-racer `sample_hints[i]` into `find_nearest_track_s` instead of a shared scalar `nearest_sample_lo` that thrashing across 16 cars defeats.
  Verify with full `./docker/godot-android/run-tests.sh` (`test_physics.gd`, `test_track.gd`, `test_rules.gd`, `test_finales.gd`) and benchmark confirming airborne 16-car `TrackPhysics` drops by ≥ 40% with identical test invariants.

### Wave 1.2: GPU-Offload Visual Loops, Progressive Track Build & Web FPS Cap

- [T-04] GPU vertex-shader wheel spin & flame flicker + lean `MultiMesh` updates - **[CLOUD] [flash]**
  1. Pass per-car `wheel_spin` in `INSTANCE_CUSTOM.g` of `_wheels_mm` and rotate wheel vertices around local X inside `tv-godot/src/rendering/models/car_wheel.gdshader`, removing per-frame `Basis(Vector3.RIGHT, w_spin)` multiplications from `tv-godot/src/rendering/models/car_mesh_builder.gd`.
  2. Move exhaust flame length pulse (`sin(visual_time * 34.0 + id * 1.7)`) into a lightweight `car_flame.gdshader` vertex shader.
  3. Skip quaternion `slerp` when `interp_alpha >= 0.999` or when chassis orientation delta is negligible, and track `_slot_hidden: PackedByteArray` to avoid redundant `set_instance_transform` writes on already-hidden slots (matching `OverSeaEnvironment`).
  Verify with `./docker/godot-android/run-tests.sh` (`test_materials.gd`) and `./docker/godot-android/build-web.sh`.

- [T-05] Offload `ParticlePool` simulation from CPU to GPU - **[CLOUD] [flash]**
  Preserve `tv-godot/src/rendering/particles/particle_pool.gd`'s exact public emit API (`emit_splash`, `emit_trough_spray`, `emit_spark`, `emit_wall_sparks`, `emit_landing_dust`, `emit_confetti`, `apply_quality_profile`, `clear`) and single-draw-call `MultiMeshInstance3D` architecture, while moving ballistic integration (`p = p0 + v0*t - 0.5*g*t²`, velocity-aligned stretch, size fade, and expiry collapse) into a new `particle_ballistic.gdshader` vertex shader driven by a single `visual_time` uniform + static spawn params encoded at emit time (`Transform3D` + `COLOR` + `INSTANCE_CUSTOM`). Reduces `ParticlePool.step(dt)` from 256 per-frame CPU updates to O(1) (1 uniform write/frame) on both WebGL2 and Mobile Vulkan without `GPUParticles3D` WebGL2 transform-feedback quirks.
  Verify with `./docker/godot-android/run-tests.sh` and confirm `ParticlePool.step()` is `< 0.005 ms` at 256 active particles.

- [T-06] Progressive chunk streaming on round reset (`TrackChunkRenderer`) - **[CLOUD] [flash]**
  In `tv-godot/src/rendering/track/track_chunk_renderer.gd`, build the first `INITIAL_SYNC_CHUNKS = 2` (or 3 for short courses) synchronously inside `setup_course()`, and enqueue remaining chunks into the existing `_pending_chunk_slices` queue (draining 1 chunk/frame via `_drain_pending_chunk_budget(1)` in `update_visuals()`). Keep an opt-in synchronous flag (`build_all_sync: bool`) for headless preview captures (`tv-godot/tests/capture_previews.gd`).
  Verify with `./docker/godot-android/run-tests.sh` (`test_track.gd`, `test_world_matrix.gd`) and benchmark confirming `setup_course()` drops from ~135 ms to ~35–45 ms native (~70% reset-freeze reduction).

- [T-07] Default 60 FPS pacing cap on Web (`TvPerfScaler` + `main.gd`) - **[CLOUD] [flash_lite]**
  Update `tv-godot/src/ui/tv_perf_scaler.gd` to support `FPS_CAP_SMOOTH_30 = 30`, `FPS_CAP_60 = 60`, and `FPS_CAP_OFF = 0`. In `tv-godot/src/main.gd`, default embedded Web mode to `FPS_CAP_60` (instead of uncapped `0`) unless overridden by saved user preference or `?maxfps=0`, preventing 120–240 Hz desktop monitors from multiplying WASM CPU load by 2–4×.
  Verify with `./docker/godot-android/run-tests.sh` (`test_web_bridge.gd`).

---

## Phase 2: Tier B — Auto-Detectable 2-Axis GPU Visual Tiers & Seamless Toggle

### Wave 2.1: Decoupled GPU Visual Tier + CPU Budget & Strong-GPU Visuals

- [T-08] Decouple GPU Visual Tier vs. CPU Simulation Budget in `RenderQualityProfile` - **[CLOUD] [flash]**
  Refactor `tv-godot/src/rendering/render_quality_profile.gd` so `for_level()` / `from_tier_name()` cleanly separates:
  - **GPU Visual Tier** (`tv-low`, `medium`, `high`, `ultra`): controls `render_scale`, `msaa_3d`, `shadows_enabled`, `directional_shadow_atlas_size`, `shadow_max_distance`, `glow_enabled`, `clearcoat_enabled`, `env_detail_level` (`0..3`), `force_opaque_track`, `particle_budget_scale`, and `rich_shading_enabled`.
  - **CPU Simulation Budget** (`cpu_profile`: `"web-light"` vs `"native-full"`, auto-selected from `OS.has_feature("web")`, independently overridable): controls `physics_hz`, `max_physics_substeps`, `ai_tick_divider`, `max_active_cars`, and default `fps_cap` (`60` on `web-light`, `0` or display-paced on `native-full`).
  - **GPU Adapter Auto-Detect:** Expand `is_low_end_tv_hardware()` with `is_high_end_desktop_gpu(adapter_name)` (detecting NVIDIA GeForce/RTX/GTX, AMD Radeon RX, Apple M-series, Intel Arc, flagship Adreno 7xx/8xx) so Web on PC/strong mobile auto-selects `ultra` (or `high` on integrated/mobile) + `web-light` CPU, while Android TV auto-selects `tv-low`/`medium` GPU + `native-full` CPU.
  Add unit tests for profile matrix resolution in `tv-godot/tests/` and run `./docker/godot-android/run-tests.sh`.

- [T-09] Enable maximum visual fidelity on `high` / `ultra` GPU tiers - **[CLOUD] [pro]**
  Wire `ultra` (and upgraded `high` on non-TV) GPU features cleanly behind `RenderQualityProfile` flags so Android TV (`tv-low`/`medium`) stays untouched on the fast `unshaded` MatCap path:
  1. **Real-time directional shadows:** Enable `shadows_enabled = true`, `directional_shadow_atlas_size = 2048`, `shadow_max_distance = 110.0`, and soft shadow filtering on `ultra` (and `1024` / `85.0` on desktop `high`). Activate the already-built `_shadow_proxy_mm` in `tv-godot/src/rendering/models/car_mesh_builder.gd` and track shadow casting on chunks. Because `unshaded` shaders ignore Godot shadow maps, add a dedicated lit/shadow-receiving track & prop shader path (e.g. `track_surface_opaque_lit.gdshader` / shadow-enabled variant) activated **only** when `shadows_enabled` is true so car shadows visibly ground onto the track.
  2. **HDR Glow/Bloom & Sky/Ocean Polish:** Enable subtle HDR bloom on `high`/`ultra` (including daytime glint highlights on `ultra`), bump `env_detail_level = 3` (64×64 ocean subdivision, sharper dual-ripple caustics & sparkle), enhance car clearcoat/fresnel/specular response, and allow `render_scale = 1.0–1.25` (DPR up to `2.0` on desktop `ultra`).
  3. **MSAA:** Keep `MSAA_2X` on native desktop `high`/`ultra` and enable guarded `MSAA_2X` on WebGL2 `ultra` (falling back safely if WebGL2 driver flags fallback).
  Verify with `./docker/godot-android/run-tests.sh` (`test_materials.gd`), `./docker/godot-android/render-preview.sh`, and `./docker/godot-android/build-web.sh`.

### Wave 2.2: Cross-Runtime Contract, Live Telemetry & Seamless Settings Toggle

- [T-10] Extend Bridge, Storage & Diagnostics Contracts for `ultra` Tier, FPS Cap & CPU Timing - **[CLOUD] [flash]**
  Update in lockstep:
  - Web/contracts: `contracts/web-bridge.md`, `src/types/index.ts`, `src/storage/localStore.ts`, `src/rendering/graphicsProfile.ts`, `src/godot/godotBridge.ts`, `src/godot/useGodotBridgeSync.ts`
  - Godot: `tv-godot/src/web/web_bridge.gd`, `tv-godot/src/web/web_bridge_controller.gd`, `tv-godot/src/app/device_prefs.gd`, `tv-godot/src/ui/tv_perf_scaler.gd`
  Add `'ultra'` to `GraphicsQuality` / `QualityMode` / `VALID_QUALITY_MODES`, add `setFpsCap(cap: number)` bridge command (`0 | 30 | 60`, defaulting Web to `60` and allowing `0` uncapped), and include lightweight rolling `simMs`, `visMs`, `substeps`, `gpuTier`, and `cpuBudget` fields in the 2 Hz `diagnostics` event (sampled via `Time.get_ticks_usec()` only when emitting diagnostics, zero allocations).
  Update unit tests in `src/godot/__tests__/` and `tv-godot/tests/test_web_bridge.gd`; run `npm run lint`, `npm test`, `npm run build`, and `./docker/godot-android/run-tests.sh`.

- [T-11] Seamless Settings UI Toggle (Web Studio + Android TV Perf Bar) - **[CLOUD] [flash_lite]**
  Update `src/ui/controls/GraphicsQualityControl.tsx`, `src/ui/settings/DisplayPerformanceSection.tsx`, `src/ui/settings/DiagnosticsCard.tsx`, and `tv-godot/src/ui/perf_profiler_overlay.gd`:
  - Expose 4 clean tiers (`Low (TV)`, `Medium`, `High`, `Ultra GPU`) plus `Auto` button (canonically in Settings → Display & Performance per `.instructions/Settings.md`).
  - Add a compact **Frame Rate Cap** selector (`60 FPS` default / `30 FPS` / `Uncapped`) in Settings → Display & Performance.
  - Display live **CPU Sim ms / Visual ms** and active **CPU Budget (`Web-Light` / `Native`)** inside `DiagnosticsCard` so CPU vs. GPU load is immediately readable.
  Verify with `npm run lint`, `npm test`, `npm run build`, and `./docker/godot-android/run-tests.sh`.

---

## Phase 3: Live Verification & Tier C Decision Gate

### Wave 3.1: Real-Hardware Profiling Gate

- [T-12] Full Web & Native Benchmark + Go/No-Go Decision for Tier C - **[LOCAL] [flash]**
  Rebuild Web export (`./docker/godot-android/build-web.sh`), re-run the Docker headless profiler to record before/after native ms across all 5 benchmarks, and verify live in desktop Chrome/Firefox (i5-6600K + GTX 1060 6GB) with System Monitor + in-app `DiagnosticsCard`:
  1. Confirm hardware WebGL2 (`NVIDIA GeForce GTX 1060`) is active (not SwiftShader/llvmpipe).
  2. Measure 16-car `race` and `pursuit` FPS, CPU core %, GPU %, and round-reset stutter across `Low (TV)` → `Ultra GPU` toggles and `60 FPS` vs `Uncapped`.
  3. **Gate criterion:**
     - **PASS (skip/cancel Phase 4):** 16-car Web locks 60 FPS with `simMs + visMs < 8 ms` and no single-core CPU overrun.
     - **FAIL (proceed to Phase 4 / Tier C):** 16-car Web still exceeds 10–12 ms/f CPU or saturates a core under worst-case Pursuit/Stunt runs.

---

## Phase 4: Tier C (Contingency) — Compiled C++ GDExtension Physics Core

*(Executed ONLY if Phase 3's Go/No-Go gate shows GDScript physics in WASM is still CPU-bound.)*

### Wave 4.1: GDExtension Toolchain Spike & Pure-Core Port

- [T-13] Toolchain & Backend Spike (`godot-cpp` GDExtension) - **[CLOUD] [pro]**
  Set up a C++ `godot-cpp` GDExtension build inside `docker/godot-android/` targeting **single-threaded Emscripten `wasm32`** (zero COOP/COEP headers required; `variant/extensions_support=true`) and **Android NDK** (`arm64-v8a` + `armeabi-v7a`).
  Produce a minimal `libplayhouse_sim` proof-of-concept that loads cleanly in headless Godot tests and Web export with zero console errors.

- [T-14] Port Pure-Core Physics Hot Loop behind `SimBackendAdapter` - **[CLOUD] [pro]**
  Port `TrackGeometry.sample_track_fast`, `TrackPhysics.step_grid_racer_physics`, `AirbornePhysics.step_airborne_physics`, `Collisions.resolve_pack_collisions`, and `SpatialIndex` into `tv-godot/gdext/playhouse_sim/` using flat packed structs (`PackedFloat32Array` state buffer matching `SimulationStep.StateBuffer`). Wire `SimulationStep` through a clean `SimBackendAdapter` that calls the compiled GDExtension when loaded and transparently falls back to GDScript if absent.
  Verify full parity across `tv-godot/tests/test_physics.gd`, `test_track.gd`, `test_rules.gd`, and `test_finales.gd` on both backends, confirming ≥ 5–10× substep speedup.

### Wave 4.2: Packaging, Parity & Documentation

- [T-15] CI/Docker Export Integration & Docs Update - **[CLOUD] [flash_lite]**
  Update `tv-godot/export_presets.cfg`, `docker/godot-android/build-web.sh`, `docker/godot-android/build-apk.sh`, `.instructions/Godot.md`, `.instructions/Knowledgebase.md`, and `contracts/web-bridge.md` to document the compiled simulation backend, quality tiers, FPS cap, and verification steps.
  Verify with `npm run lint`, `npm test`, `npm run build`, `./docker/godot-android/run-tests.sh`, and `./docker/godot-android/build-web.sh`.
