# Playhouse Android TV APK — Low-End Device Performance Optimization Plan

> **Goal:** Make `tv-godot/` (Android TV APK) run smoothly, consistently, and thermally sustainably on low-end Android TV hardware (Amlogic S905X/W/Y, MediaTek MT9216/MT9602, Realtek RTD2851, Mali-G31 / Mali-450 / PowerVR GE8300 GPUs, quad Cortex-A35/A53 CPUs, 1.5–2 GB RAM) while preserving crisp 10-foot UI and clean visuals on higher-end TVs.
>
> **Core Rule:** **Measure before cutting, and make every stage A/B verifiable.** Stage 0 ships first with zero behavioral changes by default so real device baseline numbers guide the priority of Stages 1–6.

---

## Stage Index & Progress

| Stage | Status | Focus | Primary Bottleneck Addressed |
| :--- | :--- | :--- | :--- |
| **Stage 0** | `[x]` Done | Toggleable TV Perf Profiler & Live A/B Diagnostic Harness | Visibility (GPU vs CPU vs Hitch vs Thermal proof) |
| **Stage 1** | `[x]` Implemented (Re-test TV) | GPU Fillrate, Overdraw, Shaders & Startup Defaults | GPU fragment/fillrate & memory bandwidth |
| **Stage 2** | `[x]` Implemented (Re-test TV) | CPU & GDScript Simulation / Physics Loop | Weak Cortex-A35/A53 single-core CPU (`CPU Sim`) |
| **Stage 3** | `[ ]` Pending | Draw Calls, Batching & Frustum Culling | GPU driver overhead & excess geometry |
| **Stage 4** | `[~]` Partial (`4.3` done) | Hitch, Stutter & Micro-Spike Elimination | Frame-time spikes during spawns, endless chunks & idle polling |
| **Stage 5** | `[ ]` Pending | Frame Pacing, Thermals & Audio Budget | Thermal throttling after 2–5 min & audio crackles |
| **Stage 6** | `[ ]` Pending | APK Packaging & RAM Footprint | Storage, install size, cold boot & 1.5–2 GB RAM pressure |

---

## Stage 0 — Toggleable TV Perf Profiler & Live A/B Diagnostic Harness

**Goal:** Ship an opt-in, zero-overhead-when-off on-screen profiler + live A/B comparison bar in the APK so you can measure baseline vs test modes directly on your TV without needing to remember numbers or "feel" from an older APK.

### Tasks
- [x] **0.1 Pure Ring-Buffer Stats Engine (`tv-godot/src/ui/perf_profiler_stats.gd`):**
  - Pre-allocated fixed-size `PackedFloat32Array` ring buffer (zero per-frame heap allocations).
  - Tracks Instant/Avg/1%-Low FPS, Avg/p95/p99/Max frame time (ms), hitch count (`> 32 ms`), session uptime (for thermal throttle detection), and per-stage CPU times (`Physics/Sim`, `Visuals`, `Events+Audio`, `GDScript Total`, avg substeps/frame).
  - **Pin Baseline (A)** snapshot + live `vs Pin A` delta calculation (`ΔFPS`, `Δms`, `ΔCPU`, `ΔDC`) so A/B comparisons happen side-by-side on screen.
- [x] **0.2 Diagnostic Scale Override (`tv-godot/src/ui/tv_perf_scaler.gd`):**
  - Add `set_diagnostic_scale_override(scale_override: float)` (default `0.0` = disabled/baseline untouched).
  - Allows forcing `0.35x` (GPU fillrate diagnostic), `0.50x`, `0.67x` (~720p on 1080p), or `1.00x` live without changing default auto-scaler behavior.
- [x] **0.3 Toggleable 10-Foot TV Profiler Overlay (`tv-godot/src/ui/perf_profiler_overlay.gd`):**
  - Hidden by default (`Perf: Off`), never shown in embedded Web Studio mode.
  - Throttled ~4 Hz text refresh so HUD rendering itself does not skew measurements.
  - Displays FPS + frame pacing, CPU breakdown, GPU metrics (`DC`, `Tris`, actual `3D WxH`, active tier, MSAA, shadows), device info (renderer, GPU adapter, CPU cores, static RAM), and `vs Pin A` delta row when pinned.
  - Compact D-pad-accessible A/B controls bar: `Scale` (`Auto / 0.35x / 0.50x / 0.67x / 1.00x`), `Quality` (`Auto / High / Medium / TV-Low`), `Pin A / Clear Pin`, `Reset`, `Keep HUD`, and `Turn Off` (which resets temporary scale overrides cleanly).
- [x] **0.4 Wire into HUD, Main Loop & Input (`presentation_hud.gd`, `main.gd`, `project.godot`):**
  - Add `Perf: Off / On` button at the end of `PresentationHud` bottom bar (`BTN_PERF = 7`) plus `tv_perf` hotkey (`F3` / `I`).
  - Bracket `_director.step`, `_update_visual_world`, and `_process_simulation_events + _update_audio_continuous` with `Time.get_ticks_usec()` **only when profiler is enabled**.
  - `Back` button closes the A/B controls bar while keeping the live read-only stats HUD on screen so you can watch/drive/switch shows freely.
- [x] **0.5 Headless Unit & Integration Tests (`tv-godot/tests/test_perf_profiler.gd`):**
  - Verify ring-buffer math, p99/1%-low FPS, baseline pinning deltas, `0.35x` override & reset, HUD toggle/Back behavior, and embedded-mode exclusion.

### How to Measure on Your TV (Stage 0 Protocol)

1. Install the latest **Playhouse Dev** APK (`playhouse-tv-dev.apk` from GitHub Releases `dev-latest` or workflow artifact — installs side-by-side without replacing stable).
2. Press **Down** on the TV remote → navigate right to **`Perf: Off`** → press **OK** (or press `F3` / `I` on a keyboard).
3. **Test 1 — Baseline (Auto) vs `0.35x` GPU Fillrate Test (most important!):**
   - Let the default show (`Rainbow Ocean Splash`, Day, 6 cars) run for **15–20 seconds** on `Scale: Auto`, `Quality: Auto`.
   - Click **`Pin A`** to lock your baseline numbers on screen.
   - Click **`Scale`** once to switch to **`0.35x (GPU)`**, wait **10 seconds**, and read the live numbers + `vs Pin A` delta:
     - **If FPS jumps strongly** (e.g., +15–30 FPS): TV is **GPU fillrate / shader / overdraw bound** → prioritize **Stage 1**.
     - **If FPS barely changes** while `CPU Sim` + `Vis` is high: TV is **CPU / GDScript bound** → prioritize **Stage 2**.
4. **Test 2 — Quality Tiers (`TV-Low` vs `Auto`):**
   - Reset `Scale` to `Auto`, cycle `Quality` to **`TV-Low`**, wait 10 seconds, note `vs Pin A`.
5. **Test 3 — Heaviest Preset & Night Mode:**
   - Press **Back** (keeps live HUD on screen), switch to a heavier preset (8–12 cars or Night lighting), and check FPS + `Max` frame spike ms + `Hitches`.
6. **Test 4 — Thermal Check (Optional):**
   - Leave running for **3–5 minutes** and check whether FPS drops as `Up` timer passes `03:00+`.

---

## Device Benchmark Log

Fill this table with real TV numbers after Stage 0 and after each completed stage:

| Date / Stage | TV Device / GPU / Renderer | Preset & Mode | Scale / Quality | Avg FPS | 1% Low FPS | Avg / p99 / Max ms | CPU (Sim / Vis / Tot ms) | DC / Tris | Hitches / Uptime | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| Baseline Pin A (Stage 0) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.62x` 1190x670) / `ultra-low` | **39.2** | ~20–24 | **25.5** / - / - | ~8.0 / ~0.9 / **9.0** | **59** / ~40k | Steady | Reconstructed from `vs A` deltas; MSAA Off, Shdw Off |
| Stage 0 (`1.00x` 1080p) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `1.00x` (1920x1080) / `ultra-low [auto]` | **16.4** | 7.3 | **61.0** / 136.3 / 136.3 | 27.51 (4.0 sub) / 0.87 / **28.50** | 54 / 41.4k | 33 / `00:02` | Heavy GPU fillrate collapse at native 1080p (`-22.8 FPS vs A`) |
| Stage 0 (`0.67x` 720p) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.67x` (1286x724) / `ultra-low [auto]` | **37.1** | 20.0 | **26.9** / 50.0 / 146.4 | 7.92 (2.4 sub) / 1.01 / **9.07** | 57 / 41.0k | 8 / `00:03` | Early spike max 146.4 ms |
| Stage 0 (`0.50x` 540p) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.50x` (960x540) / `ultra-low [auto]` | **38.2** | 23.3 | **26.2** / 42.9 / 42.9 | 11.35 (2.5 sub) / 0.91 / **12.43** | 50 / 30.9k | 4 / `00:02` | CPU Sim spikes limit FPS even at 540p |
| Stage 0 (`0.35x` TV-Low) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.35x` (672x378) / `ultra-low [tv-low]` | **46.7** | **33.4** | **21.4** / 30.0 / 32.9 | **7.08** (2.0 sub) / **0.85** / **8.06** | 54 / 35.6k | 1 (130 tot) / `01:26` | Steady state (`+7.5 FPS vs A`); **3.5 ms/substep** @ 120 Hz |
| Stage 0 (`0.35x` High) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.35x` (672x378) / `high` | **39.7** | **36.4** | **25.2** / 27.5 / 33.4 | 7.58 (2.4 sub) / 0.93 / **8.65** | 63 / 59.0k | 1 (7 tot) / `00:06` | MSAA 2x + Shadows ON costs ~7 FPS vs TV-Low |
| Stage 0 (`0.35x` Med) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.35x` (672x378) / `balanced [medium]` | **30.2** | 17.4 | **33.1** / 57.5 / 57.5 | 21.96 (3.1 sub) / 0.97 / **23.07** | 59 / 49.1k | 31 / `00:01` | Warmup/transition CPU Sim spike (`00:01`) |
| After Stage 1 + Stage 2 | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto / Auto (and `0.35x` / `TV-Low`) | _TBD_ | _-_ | _-_ | _-_ | _-_ | _-_ | Re-test after installing next Dev APK |

### Stage 0 Sony Bravia TV Diagnosis
1. **Dual GPU + CPU Bottleneck:** `1.00x` (1080p) collapses to **16.4 FPS** while `0.35x` (378p) jumps to **46.7 FPS** — proving **fragment fillrate / overdraw / ocean+track shading** is a major blocker above ~540p–720p.
2. **CPU Simulation Floor (`7.08 ms` / frame):** Even at tiny `0.35x` resolution, `CPU Sim` alone takes **7.08 ms** (2.0 substeps @ 120 Hz = **3.54 ms per physics substep**) and spirals up to **11–28 ms** when falling behind, whereas visual scene updates (`Vis`) are already fast (**0.85–1.01 ms**).
3. **Priority Action Proven:** **Stage 1** (cut fragment shading & opaque-track Early-Z) + **Stage 2** (60 Hz physics on low tiers + single `SpatialIndex` + skip pose interp) target both walls simultaneously.

---

## Stage 1 — GPU Quick Wins (Fillrate, Overdraw, Shaders & Startup Defaults)

**Target:** Biggest single FPS gain on Mali-G31 / Mali-450 / PowerVR / Mali-G52 GPUs by cutting fragment shading work, overdraw, and memory bandwidth.

- [x] **1.1 Hardware-Aware Boot Defaults & Lower Mobile 3D Pixel Ceiling (`render_quality_profile.gd`, `tv_perf_scaler.gd`, `main.gd`):**
  - Inspect `RenderingServer.get_video_adapter_name()` and `OS.get_processor_count()` at startup to start low-end SoCs (`Mali-G31/G52/G57/450/400`, `PowerVR GE83xx`, `<= 4 cores`) directly at `performance` (`level 2`) without recovery back into `High`/`Med`.
  - Add `LOW_END_TV_MAX_3D_PIXELS = 1280 * 720` ceiling on low-end TVs while keeping 2D `CanvasLayer` UI crisp at native TV resolution.
  - Default `msaa_3d = MSAA_DISABLED` on mobile/TV level 0 & 1 (and in `project.godot`).
- [x] **1.2 Zero Out Unused Positional Shadow Atlas (`tv_perf_scaler.gd`, `render_quality_profile.gd`, `lighting_presets.gd`):**
  - Set `vp.positional_shadow_atlas_size = 0` across all tiers and read `directional_shadow_atlas_size` explicitly.
- [x] **1.3 Eliminate Track Alpha-Blend Overdraw on Low Tiers (`track_chunk_renderer.gd`, `render_quality_profile.gd`):**
  - Enforce `force_opaque_track` (`TRANSPARENCY_DISABLED`, `DEPTH_DRAW_OPAQUE_ONLY`, `CULL_BACK`) on `performance` / `ultra-low` so tile GPUs use Early-Z rejection instead of shading ocean + track overlapping pixels; restore desired transparency on `high`/`balanced`.
- [x] **1.4 Dedicated Unshaded Low-Tier Ocean Shader + Low-Poly Quad (`ocean_fast.gdshader`, `over_sea_environment.gd`):**
  - Swap ocean to dedicated `render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled` (`ocean_fast.gdshader`) with `4×4` `PlaneMesh` subdivisions on `env_detail_level == 0` (`24×24` on `balanced`, `48×48` PBR on `high`), and shrink ocean size to `2600m`.
- [x] **1.5 Cheaper Sky Dome Shader & Bounds (`sky_dome.gd`, `sky_dome.gdshader`):**
  - Replace per-fragment `pow(cy, 0.72)` with algebraic `(cy + sqrt(cy)) * 0.5`, guard sun halo/disc math when strength is 0, and tighten `DOME_RADIUS` from `2800.0` to `1250.0` (`extra_cull_margin = 2048.0`).
- [x] **1.6 Tighter Camera Far Clip (`main.gd`, `over_sea_environment.gd`):**
  - Reduce `_camera.far` from `3600.0` to `1400.0` and tighten `SplashRings` `custom_aabb` to `2800m` box.
- [ ] **1.7 Benchmark `gl_compatibility` (GLES3) vs `mobile` (Vulkan) on Target TV (`project.godot`, `export_presets.cfg`):**
  - Test an A/B APK built with `gl_compatibility` on the Bravia TV once Stage 1+2 numbers are verified.

---

## Stage 2 — CPU & GDScript Simulation / Physics Wins

**Target:** Cut main-thread `CPU Sim` GDScript cost in half on quad-core TV CPUs (Bravia baseline: `7.08 ms` / frame @ 120 Hz).

- [x] **2.1 Adaptive 60 Hz Physics Step on Low-End TV Tiers (`fixed_step.gd`, `show_director.gd`, `render_quality_profile.gd`, `main.gd`):**
  - Run `physics_hz = 60.0` on `performance` / `ultra-low` (`120.0` on `high` / `balanced`), cutting per-frame simulation substeps in half (`2.0 sub -> 1.0 sub`) and preventing runaway catch-up (`max_physics_substeps = 4 / 3`).
- [x] **2.2 Audit AI Auto-Pilot Steering Overhead (`driver.gd`, `simulation_step.gd`):**
  - Verified `Driver.compute_auto_pilot_input_into` is already a zero-cost pass-through; lane steering lives inside `TrackPhysics.step_grid_racer_physics` (benefiting directly from 2.1 `60 Hz`).
- [x] **2.3 Build `SpatialIndex` Once Per Substep (`simulation_step.gd`):**
  - Reuse the initial `SpatialIndex` inside `_step_simulation_core()` for `Collisions.resolve_pack_collisions(...)`, rebuilding only when a racer teleported via `just_respawned`.
- [x] **2.4 Skip Unnecessary Pose Interpolation at 60 Hz / Low Tiers (`fixed_step.gd`, `simulation_step.gd`, `show_director.gd`, `render_quality_profile.gd`):**
  - Set `disable_pose_interp = true` on `performance`/`ultra-low`, skipping `capture_racer_poses_into`, `snap_discontinuous_poses_into`, and returning `interp_alpha = 1.0` so both `CarMeshBuilder` and `CameraDirector` skip all `prev_poses` `lerp`/`slerp`/re-orthonormalization.
- [ ] **2.5 Bulk `MultiMesh.buffer` Uploads (`car_mesh_builder.gd`, `particle_pool.gd`):**
  - Deferred (Bravia `Vis` was only `0.85 ms` compared to `7.08 ms` `Sim` + GPU fillrate; tackle if `Vis` > `2 ms` in heavier shows).
- [x] **2.6 Disable Unused Godot Built-In Physics Servers (`main.gd`):**
  - Call `PhysicsServer3D.set_active(false)` and `PhysicsServer2D.set_active(false)` in `_ready()`.
- [ ] **2.7 (Optional Escalation) Native C++ / Rust GDExtension Physics Kernel:**
  - Only if Stage 2 re-test on Bravia TV shows `CPU Sim` still exceeds ~4 ms.

---

## Stage 3 — Draw Calls, Batching & Frustum Culling

**Target:** Keep draw calls well below 30 even with diverse 12-car packs and eliminate wasted off-screen vertex processing.

- [ ] **3.1 Collapse Per-Color Car Paint Draw Calls (`car_mesh_builder.gd`):**
  - Use `MultiMesh.use_colors = true` / `use_custom_data = true` with a lightweight livery shader or `Texture2DArray` so all cars of the same chassis share **one** `MultiMeshInstance3D` draw call regardless of paint/accent hex.
- [ ] **3.2 Single-Surface Low-Poly Wheels (`car_mesh_builder.gd`):**
  - Merge wheel tire + rim into 1 vertex-colored surface (cuts wheel draw calls in half) and drop cylinder radial segments from 16/14 to 10/8 on mobile TV tiers.
- [ ] **3.3 Per-Chunk Static Track Props with Real Tight AABBs (`track_chunk_renderer.gd`):**
  - Replace the 16 km `GLOBAL_PROP_AABB` hack (which disables frustum culling for all 11 prop MultiMeshes) with chunk-owned props or tight per-chunk AABBs.
  - Eliminate full-course prop MultiMesh rebuilds when endless chunks stream in/out.
- [ ] **3.4 Move Per-Frame Prop Animation to Vertex/UV Shaders (`track_chunk_renderer.gd`, `track_materials.gd`, `emergency_parts.gd`):**
  - Animate booster roller spin, booster chevron scroll, and emergency beacon pulse via shader `TIME` uniforms instead of CPU `set_instance_transform` / color loops in `_process`.

---

## Stage 4 — Hitch, Stutter & Micro-Spike Elimination

**Target:** Keep `p99` and `Max` frame times flat — eliminate visible freezes when shows start, presets change, or endless chunks stream.

- [ ] **4.1 Shrink / Pre-Bake / Shader-ize Procedural Textures (`car_livery_texture.gd`, `track_materials.gd`):**
  - Replace 256×256 CPU GDScript pixel loops with 64×64 / 128×128 textures (or procedural shader patterns) and store as `Image.FORMAT_RGB8` where alpha is unused (25% less RAM/upload).
  - Pre-warm or spread generation across frames so `load_preset` never causes a multi-hundred-millisecond freeze.
- [ ] **4.2 Spread Endless Chunk Mesh Rebuilds Across Frames (`track_chunk_renderer.gd`):**
  - Budget at most 1 chunk mesh rebuild per frame and avoid recreating `StandardMaterial3D` / `SurfaceTool` allocations mid-race.
- [x] **4.3 Adaptive Idle Polling Backoff for Firebase Phone Remote (`remote_receiver.gd`, `main.gd`):**
  - Back off Firestore REST polling from `0.75s` to `4.0s` while no phone has connected yet, snapping back to `0.75s` immediately when a phone sends a command (`_client_active = true`). Cuts background TLS/JSON main-thread micro-hitches by ~80%.
- [ ] **4.4 Boot Shader Warmup (`main.gd`):**
  - Pre-compile track, car, particle, and ocean pipelines behind a brief initial frame so the first booster blast, water splash, or night transition doesn't trigger a Vulkan PSO compile stutter.
- [ ] **4.5 Low-Tier Pack Size & Particle Caps (`show_director.gd`, `render_quality_profile.gd`):**
  - Optional `max_cars` cap on `ultra-low` (e.g. cap 12-car stress shows to 6–8 cars on 1.5 GB / ultra-low hardware, toggleable).

---

## Stage 5 — Frame Pacing, Thermals & Audio Tuning

**Target:** Prevent passive-cooled Android TV boxes from overheating and throttling to erratic 22–41 FPS after 3–5 minutes, and stop audio glitches under load.

- [ ] **5.1 Optional 30 FPS Locked "Cool / Smooth 30" Mode (`tv_perf_scaler.gd`, `render_quality_profile.gd`):**
  - On TVs that cannot hold steady 60 FPS even at `ultra-low`, offer a clean `Engine.max_fps = 30` (smooth locked 33.3 ms pacing, ~50% lower SoC heat & power) rather than jittery 38–48 FPS judder.
- [ ] **5.2 Android Audio Buffer & Mixing Optimization (`project.godot`, `sound_engine.gd`, `sound_pack_registry.gd`):**
  - Increase Android `audio/driver/output_latency` to `30–40 ms` to prevent buffer underruns/crackles on slow TV CPUs.
  - Lower procedural WAV sample rate on mobile TV (e.g., `22050 Hz` mono) to halve audio RAM and mixer cost.
  - Skip per-frame pitch/volume updates when muted or gain is `0.0` (avoid redundant `AudioServer` property writes).

---

## Stage 6 — APK Packaging & Memory Footprint

**Target:** Faster installs, smaller storage footprint, lower RAM pressure on 1.5–2 GB TV sticks.

- [ ] **6.1 ABI-Split APKs (`export_presets.cfg`, `.github/workflows/build-tv-apk.yml`, `docker/godot-android/build-apk.sh`):**
  - Produce separate `arm64-v8a` (modern TVs) and `armeabi-v7a` (older 32-bit Android TVs) APKs instead of a single fat APK (~40–50% smaller download/install).
- [ ] **6.2 Stripped Custom Godot 4.4 Android Export Template (Optional):**
  - Compile an export template with unused engine modules disabled (`physics_2d`, `physics_3d`/Jolt/GodotPhysics, `navigation`, `xr`, `openxr`, `webrtc`, `websocket`, `text_server_adv`, etc.) to shrink binary size, cold boot time, and RAM usage.
