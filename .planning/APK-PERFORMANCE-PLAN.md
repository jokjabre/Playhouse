# Playhouse Android TV APK — Low-End Device Performance Optimization Plan

> **Goal:** Make `tv-godot/` (Android TV APK) run smoothly, consistently, and thermally sustainably on low-end Android TV hardware (Amlogic S905X/W/Y, MediaTek MT9216/MT9602, Realtek RTD2851, Mali-G31 / Mali-450 / PowerVR GE8300 GPUs, quad Cortex-A35/A53 CPUs, 1.5–2 GB RAM) while preserving crisp 10-foot UI and clean visuals on higher-end TVs.
>
> **Core Rule:** **Measure before cutting, and make every stage A/B verifiable.** Stage 0 ships first with zero behavioral changes by default so real device baseline numbers guide the priority of Stages 1–6.

---

## Stage Index & Progress

| Stage | Status | Focus | Primary Bottleneck Addressed |
| :--- | :--- | :--- | :--- |
| **Stage 0** | `[x]` Done | Toggleable TV Perf Profiler & Live A/B Diagnostic Harness | Visibility (GPU vs CPU vs Hitch vs Thermal proof) |
| **Stage 1** | `[x]` Done (Vulkan won) | GPU Fillrate, Overdraw, Shaders & Startup Defaults | GPU fragment/fillrate & memory bandwidth |
| **Stage 2** | `[x]` Done | CPU & GDScript Simulation / Physics Loop | Weak Cortex-A35/A53 single-core CPU (`CPU Sim`) |
| **Stage 3** | `[x]` Done | Draw Calls, Batching, Stylized Shaders & Frustum Culling | GPU driver overhead, richer stylized shaders & excess geometry |
| **Stage 4** | `[x]` Done (`4.1`–`4.5`) | Hitch, Stutter & Micro-Spike Elimination | Frame-time spikes during spawns, chunks, shaders, pack stress & polling |
| **Stage 5** | `[x]` Done (`5.1`–`5.2`) | Frame Pacing, Thermals & Audio Budget | Thermal throttling after 2–5 min & audio crackles |
| **Stage 6** | `[~]` `6.1` Done (`6.2` optional) | APK Packaging & RAM Footprint | Storage, install size, cold boot & 1.5–2 GB RAM pressure |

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
| **Stage 1+2** (`Qual: Auto`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.45x` 864x486) / `ultra-low [auto]` | **57.5** | 28.0 | **17.4** / 35.7 / 36.1 | **3.83** (0.8 sub @60Hz) / 0.76 / **4.71** | 62 / 62.5k | 4 / `00:01` | **+18.3 FPS vs Stage 0 baseline**; `0.8 sub @60Hz` |
| **Stage 1+2** (`Scale: 0.67x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.67x` (1286x724) / `performance [auto]` | **56.7** | **52.5** | **17.6** / 19.0 / 19.0 | **2.95** (0.8 sub @60Hz) / 1.00 / **4.05** | 57 / 53.7k | **0** / `00:01` | Crisp 720p locked near 60 FPS (**Hitches: 0**, up from 37.1 FPS) |
| **Stage 1+2** (`Scale: 0.50x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.50x` (960x540) / `performance [auto]` | **58.3** | 40.0 | **17.1** / 25.0 / 25.0 | **4.60** (0.8 sub @60Hz) / 0.76 / **5.48** | 60 / 54.0k | **0** | Smooth 540p (`+1.6 FPS` vs 720p) |
| **Stage 1+2** (`Scale: 0.35x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.35x` (672x378) / `ultra-low [auto]` | **59.5** | **55.4** | **16.8** / 18.1 / 24.9 | **3.51** (0.8 sub @60Hz) / 0.78 / **4.38** | 58 / 60.4k | **0** (5 tot) / `00:54` | **Nearly full 60 FPS ceiling** (`+12.8 FPS` vs Stage 0 `0.35x`) |
| **Stage 1+2** (`Scale: 1.00x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `1.00x` (1920x1080) / `ultra-low [auto]` | **38.0** | 28.8 | **26.3** / 34.7 / 34.7 | **3.04** (1.2 sub @60Hz) / 0.82 / **3.97** | 60 / 54.0k | **0** | **+21.6 FPS** at full 1080p vs Stage 0 `16.4 FPS` |
| **Stage 1+2** (`Qual: TV-Low`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.45x` 864x486) / `ultra-low [tv-low]` | **56.7** | 27.1 | **17.6** / 36.9 / 36.9 | 5.15 (0.8 sub @60Hz) / 0.76 / **6.03** | 58 / 55.5k | 4 / `00:01` | Matches Auto tier (~57 FPS) |
| **Stage 1+2** (`Qual: Med`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.57x` 1088x612) / `balanced [medium]` | **26.3** | 10.0 | **38.1** / 100.0 / 100.0 | 15.19 (3.3 sub @120Hz) / 0.90 / **16.22** | 62 / 55.3k | 15 (24 tot) / `00:03` | `120 Hz` + Shadows ON + full PBR ocean |
| **Stage 1+2** (`Qual: High`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.67x` 1286x724) / `high` | **23.1** | 7.5 | **43.3** / 133.3 / 133.3 | 26.37 (3.8 sub @120Hz) / 0.93 / **27.43** | 63 / 59.3k | 37 / `00:06` | `120 Hz` + Shadows ON + full PBR ocean (`-35.4 FPS vs A`) |
| **Stage 3** (`Pin A / Auto`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.56x` 1075x605) / `ultra-low [auto]` | **54.4** | - | **18.3** / - / - | ~7.2 / ~0.8 / ~8.1 | **48** / - | - | Fluid motion, zero stutter; vs-A reference for Stage 3 |
| **Stage 3** (`Scale: 0.50x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.50x` (960x540) / `performance [auto]` | **58.7** | **44.0** | **17.0** / 22.7 / 27.4 | **5.57** (0.8 sub @60Hz) / 0.79 / **6.51** | 51 / 37.1k | **0** (0 tot) / `00:05` | **Sweet spot:** locked ~59 FPS, `0 hitches`, `DC -10` vs Stage 1+2 |
| **Stage 3** (`Scale: 0.35x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.35x` (672x378) / `performance [auto]` | **57.6** | **45.1** | **17.4** / 22.2 / 23.3 | 7.60 (0.8 sub @60Hz) / 0.75 / **8.47** | 50 / 40.7k | **0** (0 tot) / `00:05` | CPU ceiling (~58 FPS); sharper stylized cars & no pause-snap |
| **Stage 3** (`Scale: 0.67x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `0.67x` (1286x724) / `ultra-low [auto]` | **44.2** | 34.9 | **22.6** / 28.6 / 30.6 | 7.66 (1.1 sub @60Hz) / 0.81 / **8.65** | **46** / **25.6k** | **0** (3 tot) / `00:04` | 2-tap ripple ocean shader hits Mali-G52 fillrate cliff at 720p |
| **Stage 3** (`Scale: 1.00x`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | `1.00x` (1920x1080) / `ultra-low [auto]` | **27.6** | 20.0 | **36.3** / 50.0 / 50.0 | 12.19 (1.7 sub @60Hz) / 0.82 / **13.20** | 47 / 29.1k | 95 (291 tot) / `00:14` | Native 1080p still GPU fragment bound on Mali-G52 |
| **Stage 3** (`Qual: Med`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.67x` 1280x720) / `balanced [medium]` | **27.7** | 20.0 | **36.1** / 50.0 / 116.7 | 12.33 (3.3 sub @120Hz) / 1.02 / **13.54** | **44** / 39.4k | 89 / `00:04` | `120 Hz` + Shadows ON + full ocean (`-26.7 FPS vs A`) |
| **Stage 3** (`Qual: High`) | Sony Bravia / Mali-G52 / `mobile` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.67x` 1280x720) / `high` | **26.3** | 20.4 | **38.1** / 48.9 / 50.0 | 15.04 (3.6 sub @120Hz) / 0.92 / **16.12** | 51 / 35.4k | 120 (204 tot) / `00:08` | `120 Hz` + Shadows ON (`-28.1 FPS vs A`) |

### Stage 0–3 Sony Bravia TV Diagnosis
1. **Dual GPU + CPU Bottleneck:** `1.00x` (1080p) collapses to **16.4–27.6 FPS** while `0.35x–0.50x` holds **57.6–58.7 FPS** — proving **fragment fillrate / ocean+track pixel shading** above ~540p is the main GPU boundary on Mali-G52.
2. **Stage 1 + Stage 2 + Stage 3 Gains:**
   - **Motion smoothness solved:** `0.50x` and `0.35x` ran at **57.6–58.7 FPS (1% Low 44–45, Hitches: 0, max frame 23–27 ms)** with zero pause-and-snap stutter.
   - **Draw calls & tris down:** `DC` dropped from **58–63 → 44–51** and visible triangles dropped from **~41–62k → 25.6–40.7k** while cars look noticeably sharper and richer.
   - **720p fillrate insight:** Adding 2 texture fetches (`ripple_tex`) + `s64` sparkle to `ocean_fast.gdshader` pulled `0.67x` (720p) down from 56.7 → **44.2 FPS**, whereas `0.50x` (540p) stayed at **58.7 FPS** (`0` hitches). Trimming `ocean_fast` to a single ripple sample and/or capping low-end TV Auto around `~540p–576p` (`~0.53x`) keeps Auto locked near **58–60 FPS** while keeping stylized cars & glossy tracks sharp.
   - **Next Candidate Tests:** **Stage 1.7 (`gl_compatibility` / GLES3 A/B test)** to check if GLES3 lowers Mali-G52 driver overhead, or **1-tap `ocean_fast` + `~0.53x` low-end scale** to hold 58+ FPS out of the box in `Auto`.
| **Stage 1.7 (`GLES3 Auto`)** | Sony Bravia / Mali-G52 / `gl_compatibility` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.48x` 922x518) / `ultra-low [auto]` | **59.5** | **55.4** | **16.8** / 18.1 / 25.6 | 5.65 (0.8 sub @60Hz) / 0.78 / **6.61** | 57 / 38.9k | **0** (1 tot) / `00:22` | Smooth once settled (`VRAM 31.6 MB`), but loading lag/freezes |
| **Stage 1.7 (`GLES3 0.50x`)** | Sony Bravia / Mali-G52 / `gl_compatibility` (4c) | Rainbow Ocean Splash (6c Day) | `0.50x` (960x540) / `performance [auto]` | **52.3** | 43.2 | **19.1** / 23.1 / **133.2** | 7.89 (0.8 sub @60Hz) / 0.75 / **8.76** | 53 / 37.1k | 1 / `00:03` | **`-6.4 FPS` slower than Vulkan `0.50x` (`58.7 FPS`)** + `133 ms` GLSL stall |
| **Stage 1.7 (`GLES3 0.35x`)** | Sony Bravia / Mali-G52 / `gl_compatibility` (4c) | Rainbow Ocean Splash (6c Day) | `0.35x` (672x378) / `performance [auto]` | **59.7** | **55.4** | **16.7** / 18.1 / 18.1 | 3.32 (0.8 sub @60Hz) / 0.89 / **4.36** | **39** / 15.9k | **0** / `00:02` | CPU ceiling matches Vulkan (`~60 FPS`) |
| **Stage 1.7 (`GLES3 0.67x`)** | Sony Bravia / Mali-G52 / `gl_compatibility` (4c) | Rainbow Ocean Splash (6c Day) | `0.67x` (1286x724) / `performance [auto]` | **42.7** | 40.9 | **23.4** / 24.8 / 24.8 | 7.28 (1.1 sub @60Hz) / 0.82 / **8.05** | 48 / 36.6k | **0** / `00:02` | **`-1.5 FPS` slower than Vulkan `0.67x` (`44.2 FPS`)** |
| **Stage 1.7 (`GLES3 1.00x`)** | Sony Bravia / Mali-G52 / `gl_compatibility` (4c) | Rainbow Ocean Splash (6c Day) | `1.00x` (1920x1080) / `ultra-low [auto]` | **28.9** | 27.3 | **34.6** / 36.6 / 36.6 | 13.24 (1.6 sub @60Hz) / 0.77 / **14.19** | 47 / 29.7k | 75 / `00:02` | Native 1080p still GPU bound; heavy early stalls |
| **Stage 1.7 (`GLES3 Med`)** | Sony Bravia / Mali-G52 / `gl_compatibility` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.53x` 1024x576) / `balanced [medium]` | **33.7** | 30.9 | **29.7** / 32.3 / 32.3 | 15.71 (2.8 sub @120Hz) / 0.82 / **16.65** | 55 / 36.6k | 1 / `00:01` | 120 Hz + Shadows ON + forced GLSL HDR tonemap post-pass |
| **Stage 1.7 (`GLES3 High`)** | Sony Bravia / Mali-G52 / `gl_compatibility` (4c) | Rainbow Ocean Splash (6c Day) | Auto (`0.53x` 1024x576) / `high` | **30.6** | 20.1 | **32.7** / 49.6 / 49.6 | 14.39 (3.1 sub @120Hz) / 0.87 / **15.49** | 61 / 47.3k | 26 / `00:02` | 120 Hz + Shadows ON + Filmic washout |

### Stage 1.7 A/B Verdict: Vulkan (`mobile`) Wins
- **Keep `renderer/rendering_method.mobile="mobile"` (Vulkan):** On Mali-G52, `gl_compatibility` (GLES3) was slower at `0.50x` (`52.3` vs `58.7 FPS`) and `0.67x` (`42.7` vs `44.2 FPS`), introduced lazy GLSL shader-compile freezes during loads/preset switches (`max 133.2 ms`), and forced an HDR tonemap post-pass. Restored Vulkan while keeping the `1024×576` (`0.53x`) / `0.48x` scale tuning and 1-tap `ocean_fast.gdshader`.
- **Next Target (`Stage 4.2`):** Spread chunk mesh builds across frames and extend boot warmup to all `TrackMaterials` (`StandardMaterial3D` opaque/clear decks, gantry, banner, particles) to eliminate show-load freezes cleanly.

---

## Stage 1 — GPU Quick Wins (Fillrate, Overdraw, Shaders & Startup Defaults)

**Target:** Biggest single FPS gain on Mali-G31 / Mali-450 / PowerVR / Mali-G52 GPUs by cutting fragment shading work, overdraw, and memory bandwidth.

- [x] **1.1 Hardware-Aware Boot Defaults & Lower Mobile 3D Pixel Ceiling (`render_quality_profile.gd`, `tv_perf_scaler.gd`, `main.gd`):**
  - Inspect `RenderingServer.get_video_adapter_name()` and `OS.get_processor_count()` at startup to start low-end SoCs (`Mali-G31/G52/G57/450/400`, `PowerVR GE83xx`, `<= 4 cores`) directly at `performance` (`level 2`) without recovery back into `High`/`Med`.
  - Tuned `LOW_END_TV_MAX_3D_PIXELS = 1024 * 576` (`576p`, `0.533x` on 1080p; `ultra-low = 0.48x`) so low-end TVs hold ~58–60 FPS in `Auto` while keeping 2D `CanvasLayer` UI crisp at native TV resolution.
  - Default `msaa_3d = MSAA_DISABLED` on mobile/TV level 0 & 1 (and in `project.godot`).
- [x] **1.2 Zero Out Unused Positional Shadow Atlas (`tv_perf_scaler.gd`, `render_quality_profile.gd`, `lighting_presets.gd`):**
  - Set `vp.positional_shadow_atlas_size = 0` across all tiers and read `directional_shadow_atlas_size` explicitly.
- [x] **1.3 Eliminate Track Alpha-Blend Overdraw on Low Tiers (`track_chunk_renderer.gd`, `render_quality_profile.gd`):**
  - Enforce `force_opaque_track` (`TRANSPARENCY_DISABLED`, `DEPTH_DRAW_OPAQUE_ONLY`, `CULL_BACK`) on `performance` / `ultra-low` so tile GPUs use Early-Z rejection instead of shading ocean + track overlapping pixels; restore desired transparency on `high`/`balanced`.
- [x] **1.4 Dedicated Unshaded Low-Tier Ocean Shader + Low-Poly Quad (`ocean_fast.gdshader`, `over_sea_environment.gd`):**
  - Swap ocean to dedicated `render_mode unshaded, cull_back, depth_draw_opaque, fog_disabled` (`ocean_fast.gdshader`) with a single scrolling `128×128 RGB8` ripple texture tap (210m fade), `4×4` `PlaneMesh` subdivisions on `env_detail_level == 0`, and `2600m` ocean size.
- [x] **1.5 Cheaper Sky Dome Shader & Bounds (`sky_dome.gd`, `sky_dome.gdshader`):**
  - Replace per-fragment `pow(cy, 0.72)` with algebraic `(cy + sqrt(cy)) * 0.5`, guard sun halo/disc math when strength is 0, and tighten `DOME_RADIUS` from `2800.0` to `1250.0` (`extra_cull_margin = 2048.0`).
- [x] **1.6 Tighter Camera Far Clip (`main.gd`, `over_sea_environment.gd`):**
  - Reduce `_camera.far` from `3600.0` to `1400.0` and tighten `SplashRings` `custom_aabb` to `2800m` box.
- [x] **1.7 Benchmark `gl_compatibility` (GLES3) vs `mobile` (Vulkan) on Target TV (`project.godot`):**
  - Completed A/B benchmark on Bravia (`Mali-G52`): GLES3 scored lower (`52.3` vs `58.7 FPS` at `0.50x`) with lazy GLSL compile freezes (`133 ms`). **Winner: `mobile` (Vulkan)** — restored `renderer/rendering_method.mobile="mobile"`.

---

## Stage 2 — CPU & GDScript Simulation / Physics Wins

**Target:** Cut main-thread `CPU Sim` GDScript cost in half on quad-core TV CPUs (Bravia baseline: `7.08 ms` / frame @ 120 Hz).

- [x] **2.1 Adaptive 60 Hz Physics Step on Low-End TV Tiers (`fixed_step.gd`, `show_director.gd`, `render_quality_profile.gd`, `main.gd`):**
  - Run `physics_hz = 60.0` on `performance` / `ultra-low` (`120.0` on `high` / `balanced`), cutting per-frame simulation substeps in half (`2.0 sub -> 1.0 sub`) and preventing runaway catch-up (`max_physics_substeps = 4 / 3`).
- [x] **2.2 Audit AI Auto-Pilot Steering Overhead (`driver.gd`, `simulation_step.gd`):**
  - Verified `Driver.compute_auto_pilot_input_into` is already a zero-cost pass-through; lane steering lives inside `TrackPhysics.step_grid_racer_physics` (benefiting directly from 2.1 `60 Hz`).
- [x] **2.3 Build `SpatialIndex` Once Per Substep (`simulation_step.gd`):**
  - Reuse the initial `SpatialIndex` inside `_step_simulation_core()` for `Collisions.resolve_pack_collisions(...)`, rebuilding only when a racer teleported via `just_respawned`.
- [x] **2.4 Pose Interpolation Policy at 60 Hz (`fixed_step.gd`, `simulation_step.gd`, `show_director.gd`, `render_quality_profile.gd`):**
  - *Revised after Bravia TV test:* Skipping pose interpolation caused a rhythmic "pause-then-snap" on `0`-substep frames whenever `sim_speed < 1.0` (`0.8 sub @60Hz`). Keep `disable_pose_interp = false` on all tiers (`< 0.1 ms` overhead) and ensure `_cam_interp.interp_alpha` matches `fixed_step.last_alpha` on `0`-substep frames so cars and camera glide smoothly across fractional substeps.
- [ ] **2.5 Bulk `MultiMesh.buffer` Uploads (`car_mesh_builder.gd`, `particle_pool.gd`):**
  - Deferred (Bravia `Vis` was only `0.85 ms` compared to `7.08 ms` `Sim` + GPU fillrate; tackle if `Vis` > `2 ms` in heavier shows).
- [x] **2.6 Disable Unused Godot Built-In Physics Servers (`main.gd`):**
  - Call `PhysicsServer3D.set_active(false)` and `PhysicsServer2D.set_active(false)` in `_ready()`.
- [ ] **2.7 (Optional Escalation) Native C++ / Rust GDExtension Physics Kernel:**
  - Only if Stage 2 re-test on Bravia TV shows `CPU Sim` still exceeds ~4 ms.

---

## Stage 3 — Draw Calls, Batching, Rich Stylized Shaders & Frustum Culling

**Target:** Cut draw calls sharply even with diverse 12-car packs, eliminate off-screen prop waste, and upgrade visual richness (MatCap clearcoat diecast cars, texture-scrolling sparkling ocean, glossy sculpted opaque tracks, crisp 720p low-end TV default) at lower GPU cost.

- [x] **3.1 Collapse Per-Color Car Paint Draw Calls & Stylized Diecast Shader (`car_mesh_builder.gd`, `car_paint.gdshader`):**
  - Collapsed all cars of the same chassis into **one** `MultiMeshInstance3D` using `use_colors = true` (linear paint RGB) + `use_custom_data = true` (linear accent RGB + livery index) driven by unshaded MatCap clearcoat + Fresnel sky-rim + baked vertical AO + GPU vector-sharp procedural liveries (`clean`, `rally-stripes`, `flames`, `checkered`, `police`, `fire-rescue`, `ambulance`). Eliminated per-car 256×256 CPU livery texture loops.
- [x] **3.2 Single-Surface Low-Poly Wheels (`car_mesh_builder.gd`, `car_wheel.gdshader`):**
  - Merged wheel tire + rim into **1 single surface** (`10` radial segments instead of `16/14`) driven by `car_wheel.gdshader` (`UV.x < 0.5` matte rubber, `UV.x >= 0.5` metallic colored rim), halving wheel draw calls and cutting wheel triangles ~35%.
- [x] **3.3 Tight Computed Prop AABBs (`track_chunk_renderer.gd`) + Richer Fast Ocean & Glossy Opaque Track (`ocean_fast.gdshader`, `over_sea_environment.gd`, `track_materials.gd`, `track_mesh_builder.gd`):**
  - Replaced the 16 km `GLOBAL_PROP_AABB` hack with tight computed world AABBs per prop MultiMesh so Godot frustum-culls off-screen prop batches automatically.
  - Added a cached `128×128` `FORMAT_RGB8` seamless dual-scrolling ripple/caustic texture to `ocean_fast.gdshader` for sparkling sun glints while remaining unshaded/opaque, plus glossy toy-plastic sheen & deepened baked vertex crease AO on opaque tracks and fixed crisp 720p (`0.667x`) low-end TV scaling (`ultra-low = 0.56x`, `WARMUP_SEC = 3.0s`).
- [x] **3.4 Move Per-Frame Booster Animation to GPU Shaders (`track_chunk_renderer.gd`, `track_materials.gd`, `booster_pad.gdshader`, `booster_roller.gdshader`):**
  - Moved booster chevron UV scroll and booster roller rotation (`INSTANCE_CUSTOM.x` spin direction) onto GPU `TIME` shaders, removing per-frame CPU `set_instance_transform` roller loops and `uv1_offset` churn.

---

## Stage 4 — Hitch, Stutter & Micro-Spike Elimination

**Target:** Keep `p99` and `Max` frame times flat — eliminate visible freezes when shows start, presets change, or endless chunks stream.

- [x] **4.1 Shrink / Pre-Bake / Shader-ize Procedural Textures (`car_paint.gdshader`, `track_materials.gd`):**
  - Replaced per-car 256×256 CPU livery loops with GPU procedural shader patterns in `car_paint.gdshader`, shrank track deck procedural textures from `256×128 RGBA8` to `128×64 RGB8`, and packed jump lip & finish banner textures into `Image.FORMAT_RGB8`.
- [x] **4.2 Spread Endless Chunk Mesh Rebuilds Across Frames (`track_chunk_renderer.gd`, `main.gd`):**
  - Added bounded per-frame chunk build queue (`sync_with_course(course, 1)` + `_drain_pending_chunk_budget(1)` in `update_visuals()`) so endless streaming builds at most 1 chunk per frame with zero mid-race spikes while keeping synchronous `setup_course()` deterministic.
- [x] **4.3 Adaptive Idle Polling Backoff for Firebase Phone Remote (`remote_receiver.gd`, `main.gd`):**
  - Back off Firestore REST polling from `0.75s` to `4.0s` while no phone has connected yet, snapping back to `0.75s` immediately when a phone sends a command (`_client_active = true`). Cuts background TLS/JSON main-thread micro-hitches by ~80%.
- [x] **4.4 Boot Shader Warmup (`main.gd`):**
  - Stage a tiny 2-frame camera-attached warmup pass during `_ready()` covering all 6 custom `.gdshader` pipelines (`car_paint`, `car_wheel`, `booster_pad`, `booster_roller`, `ocean_fast`, `sky_dome`) PLUS all 6 core `StandardMaterial3D` Vulkan PSO permutations (opaque textured deck, opaque vertex-color MultiMesh, clear alpha deck, transparent alpha MultiMesh, additive flame MultiMesh, and unshaded vertex-color particle MultiMesh) and free it automatically after 2 frames.
- [x] **4.5 Low-Tier Pack Size & Particle Caps (`show_director.gd`, `starting_grid.gd`, `render_quality_profile.gd`, `particle_pool.gd`, `main.gd`):**
  - Added `max_active_cars` per quality tier (`16` High/Balanced, `10` Performance, `8` Ultra-Low) so 6-car presets stay untouched while 12–16-car stress shows stay fast on low-end TVs, and hid idle `ParticlePool` `MultiMeshInstance3D` when zero particles are active.

---

## Stage 5 — Frame Pacing, Thermals & Audio Tuning

**Target:** Prevent passive-cooled Android TV boxes from overheating and throttling to erratic 22–41 FPS after 3–5 minutes, and stop audio glitches under load.

- [x] **5.1 Optional 30 FPS Locked "Cool / Smooth 30" Mode (`tv_perf_scaler.gd`, `perf_profiler_overlay.gd`, `main.gd`):**
  - Added toggleable `Cap: 60 / Cap: 30` (`Engine.max_fps = 30`) on `TvPerfScaler` + `PerfProfilerOverlay` with cap-aware auto-scaler thresholds (`drop < 26 FPS`, `hitch >= 50 ms`) so passive-cooled TVs can run cool and judder-free at locked 30 FPS without falsely triggering quality drops.
- [x] **5.2 Android Audio Buffer & Mixing Optimization (`project.godot`, `sound_engine.gd`, `sound_pack_registry.gd`):**
  - Set `audio/driver/output_latency.android=35` in `project.godot` to prevent buffer underruns/crackles on slow TV CPUs.
  - Confirmed `SoundPackRegistry` already bakes mono WAV banks at `22050 Hz`.
  - Added dirty-checked per-slot pitch/volume caching in `SoundEngine._sync_loop_player()` so muted, paused, silent, or steady-state frames skip redundant `AudioStreamPlayer` property writes.

---

## Stage 6 — APK Packaging & Memory Footprint

**Target:** Faster installs, smaller storage footprint, lower RAM pressure on 1.5–2 GB TV sticks.

- [x] **6.1 ABI-Split APKs (`docker/godot-android/build-apk.sh`, `.github/workflows/build-tv-apk.yml`):**
  - Added `ANDROID_ABI` (`universal` | `arm64-v8a` | `armeabi-v7a`) support to `build-apk.sh` and updated GitHub Actions to build, verify, and publish smaller `-arm64.apk` and `-armv7.apk` APKs alongside the canonical universal `playhouse-tv.apk` / `playhouse-tv-dev.apk` filenames.
- [ ] **6.2 Stripped Custom Godot 4.4 Android Export Template (Optional / Deferred):**
  - Deferred — pure Godot 4.4 stock export templates keep CI fast and zero-maintenance; revisit only if a 1.5 GB RAM TV stick hits OOM.
