# Playhouse Android TV APK — Low-End Device Performance Optimization Plan

> **Goal:** Make `tv-godot/` (Android TV APK) run smoothly, consistently, and thermally sustainably on low-end Android TV hardware (Amlogic S905X/W/Y, MediaTek MT9216/MT9602, Realtek RTD2851, Mali-G31 / Mali-450 / PowerVR GE8300 GPUs, quad Cortex-A35/A53 CPUs, 1.5–2 GB RAM) while preserving crisp 10-foot UI and clean visuals on higher-end TVs.
>
> **Core Rule:** **Measure before cutting, and make every stage A/B verifiable.** Stage 0 ships first with zero behavioral changes by default so real device baseline numbers guide the priority of Stages 1–6.

---

## Stage Index & Progress

| Stage | Status | Focus | Primary Bottleneck Addressed |
| :--- | :--- | :--- | :--- |
| **Stage 0** | `[x]` Done | Toggleable TV Perf Profiler & Live A/B Diagnostic Harness | Visibility (GPU vs CPU vs Hitch vs Thermal proof) |
| **Stage 1** | `[ ]` Pending | GPU Fillrate, Overdraw, Shaders & Startup Defaults | GPU fragment/fillrate & memory bandwidth |
| **Stage 2** | `[ ]` Pending | CPU & GDScript Simulation / Physics Loop | Weak Cortex-A35/A53 single-core CPU |
| **Stage 3** | `[ ]` Pending | Draw Calls, Batching & Frustum Culling | GPU driver overhead & excess geometry |
| **Stage 4** | `[ ]` Pending | Hitch, Stutter & Micro-Spike Elimination | Frame-time spikes during spawns, endless chunks & idle polling |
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
| Baseline (Stage 0) | _TBD_ | Default (Day, 6 cars) | Auto / Auto | _-_ | _-_ | _-_ | _-_ | _-_ | _-_ | |
| Stage 0 (`0.35x` test) | _TBD_ | Default (Day, 6 cars) | 0.35x / Auto | _-_ | _-_ | _-_ | _-_ | _-_ | _-_ | |
| Stage 0 (`TV-Low`) | _TBD_ | Default (Day, 6 cars) | Auto / TV-Low | _-_ | _-_ | _-_ | _-_ | _-_ | _-_ | |
| Stage 0 (Heavy/Night) | _TBD_ | Heavy / Night | Auto / Auto | _-_ | _-_ | _-_ | _-_ | _-_ | _-_ | |
| After Stage 1 | _TBD_ | Default (Day, 6 cars) | Auto / Auto | _-_ | _-_ | _-_ | _-_ | _-_ | _-_ | |
| After Stage 2 | _TBD_ | Default (Day, 6 cars) | Auto / Auto | _-_ | _-_ | _-_ | _-_ | _-_ | _-_ | |
| After Stage 3 | _TBD_ | Default (Day, 6 cars) | Auto / Auto | _-_ | _-_ | _-_ | _-_ | _-_ | _-_ | |

---

## Stage 1 — GPU Quick Wins (Fillrate, Overdraw, Shaders & Startup Defaults)

**Target:** Biggest single FPS gain on Mali-G31 / Mali-450 / PowerVR GPUs by cutting fragment shading work, overdraw, and memory bandwidth.

- [ ] **1.1 Hardware-Aware Boot Defaults & Lower Mobile 3D Pixel Ceiling (`render_quality_profile.gd`, `tv_perf_scaler.gd`):**
  - Inspect `RenderingServer.get_video_adapter_name()` and `OS.get_processor_count()` at startup to start low-end SoCs directly at `performance` / `ultra-low` instead of stuttering for 5–12s at level 0.
  - Lower `MOBILE_TV_MAX_3D_PIXELS` to **720p (`1280 × 720`)** on low-end TVs (and allow down to `~540p` on `ultra-low`) while keeping 2D `CanvasLayer` UI crisp at native TV resolution.
  - Default `msaa_3d = MSAA_DISABLED` on mobile/TV level 0 (or restrict 2x MSAA to high-end GPUs only); change `project.godot` default accordingly or override cleanly on mobile.
- [ ] **1.2 Zero Out Unused Positional Shadow Atlas (`tv_perf_scaler.gd`, `render_quality_profile.gd`):**
  - Set `vp.positional_shadow_atlas_size = 0` across all tiers (the scene only uses a directional sun light, zero omni/spot shadow casters).
- [ ] **1.3 Eliminate Track Alpha-Blend Overdraw on Low Tiers (`track_materials.gd`, `track_chunk_renderer.gd`):**
  - On `performance` / `ultra-low` (and optionally `balanced`), switch track deck, loops, and guardrails from `TRANSPARENCY_ALPHA` + `DEPTH_DRAW_DISABLED` to **opaque (`TRANSPARENCY_DISABLED`, `DEPTH_DRAW_OPAQUE_ONLY`)** so tile GPUs use Early-Z rejection instead of shading ocean + track + shadows multiple times per pixel.
  - Enable `CULL_BACK` on opaque deck/rail geometry where double-sided shading is unnecessary.
- [ ] **1.4 Dedicated Unshaded Low-Tier Ocean Shader + Low-Poly Quad (`over_sea_environment.gd`, `ocean.gdshader`):**
  - Replace PBR `ocean.gdshader` on `env_detail_level == 0` with a separate `render_mode unshaded, fog_disabled` (or lightweight fogged) shader with `mediump` precision and simple analytic gradient + foam (no `specular_schlick_ggx` / PBR lighting pass).
  - Swap the `48×48` subdivided `PlaneMesh` (~4,608 tris) for a `12×12` or `4×4` plane on low tiers (`env_detail_level <= 1`).
- [ ] **1.5 Cheaper Sky Dome Shader (`sky_dome.gd`, `sky_dome.gdshader`):**
  - Precompute sky horizon/zenith gradient in vertex shader (or 1D gradient texture LUT) instead of per-fragment `pow(y, 0.72)`.
  - Skip procedural 3D hash starfield completely in Day/Sunset modes (uniform toggle or separate daytime shader).
- [ ] **1.6 Tighter Camera Far Clip (`main.gd`):**
  - Reduce `_camera.far` from `3600.0` to `~1200.0–1500.0` (just past `fog_depth_end = 1050.0` and the scaled sky dome radius) to improve depth precision and cull distant ocean/terrain fragments.
- [ ] **1.7 Benchmark `gl_compatibility` (GLES3) vs `mobile` (Vulkan) on Target TV (`project.godot`, `export_presets.cfg`):**
  - Test an A/B APK built with `gl_compatibility` on the target low-end TV (many cheap Android TV Vulkan drivers are immature compared to their GLES3 drivers). Keep whichever benchmarks faster and cleaner on real hardware.

---

## Stage 2 — CPU & GDScript Simulation / Physics Wins

**Target:** Cut main-thread GDScript CPU cost in half on quad Cortex-A35 / Cortex-A53 CPUs.

- [ ] **2.1 Adaptive 60 Hz Physics Step on Low-End TV Tiers (`fixed_step.gd`, `show_director.gd`, `render_quality_profile.gd`):**
  - Add profile-driven `physics_hz` (`120.0` on desktop/high, `60.0` on `performance`/`ultra-low` TV tiers). Halves GDScript simulation work per frame immediately while verifying loop-the-loop and jump stability in unit tests.
- [ ] **2.2 Throttle AI Auto-Pilot Steering (`simulation_step.gd`, `driver.gd`):**
  - Cache AI control output per racer and recompute every 3–4 substeps (20–30 Hz instead of 120 Hz). Keep instant reactions for wall/gap overrides if needed.
- [ ] **2.3 Build `SpatialIndex` Once Per Substep (`simulation_step.gd`):**
  - Remove the second full `spatial_index.build(racers)` inside each substep; reuse the initial build (or skip the second separation pass on low tiers).
- [ ] **2.4 Skip Unnecessary Pose Interpolation at 60 Hz / Low Tiers (`fixed_step.gd`, `car_mesh_builder.gd`):**
  - Avoid copying `16` floats/racer and running `lerp` + basis re-orthonormalization every frame when running 1:1 with display refresh on `ultra-low`.
- [ ] **2.5 Bulk `MultiMesh.buffer` Uploads (`car_mesh_builder.gd`, `particle_pool.gd`):**
  - Pack wheel, chassis, and particle transforms into a single pre-allocated `PackedFloat32Array` and push via `multimesh.buffer = ...` instead of looping `set_instance_transform()` / `set_instance_color()` across the GDScript → C++ boundary.
- [ ] **2.6 Disable Unused Godot Built-In Physics Servers (`main.gd` / `project.godot`):**
  - Call `PhysicsServer3D.set_active(false)` and `PhysicsServer2D.set_active(false)` (simulation is 100% custom GDScript; eliminates wasted engine tick overhead).
- [ ] **2.7 (Optional Escalation) Native C++ / Rust GDExtension Physics Kernel:**
  - Only if Stage 0/Stage 2 numbers show `CPU Sim` still exceeds ~4 ms on the target TV after 2.1–2.6.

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
- [ ] **4.3 Adaptive Idle Polling Backoff for Firebase Phone Remote (`remote_receiver.gd`):**
  - Back off Firestore REST polling from `0.75s` to `4.0–5.0s` when no phone has connected yet (or after prolonged idle), snapping back to `0.75s` immediately when a phone connects or sends a command. Cuts background TLS/JSON main-thread micro-hitches by ~80%.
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
