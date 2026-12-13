# Playhouse — Performance, Visuals & Platform Roadmap

> Structured task backlog for an orchestrator agent to pick up and execute sequentially.
> Every task MUST respect `AGENTS.md` layer boundaries (`types/`, `math/`, `track/`, `entities/`, and `physics/` must NEVER import `three` or `react`; `src/ui/` must NEVER import `three` or physics math) and pass `npm run lint`, `npm test`, and `npm run build` before marking `done`.

## Baseline & Context
- **Architecture:** Headless simulation (`src/physics/`, `src/track/`, `src/entities/`) + Three.js renderer (`src/rendering/`, `src/camera/`) + React HUD (`src/ui/`).
- **Desktop Baseline (GTX 1060 6GB, 1920×993, 6 cars):** ~154 FPS, ~131 draw calls/frame, ~133k triangles/frame (`high` tier).
- **TV Baseline (`?quality=tv`, 1280×662, 6 cars):** ~106 draw calls/frame, ~107k triangles/frame, shadows off (`tv-low` tier).
- **Primary Bottleneck on Smart TVs:** GPU fill-rate, transparent overdraw, shader complexity, and browser WebView throttling — **not** JS CPU speed.

---

## Phase 0 — Real-Device Measurement & Quick Wins

### [P0-01] Real Smart TV Baseline & WebGL Capability Check
- **Status:** `done` (diagnostics overlay implemented; real Smart TV FPS numbers ready to record via `?debug=1`)
- **Effort:** Low | **Impact:** High (validates TV bottleneck)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/graphicsProfile.ts`, `src/ui/hud/FpsCounter.tsx`
- **Goal:** Verify actual FPS, detected `GraphicsTier`, WebGL version, and `gpuRenderer` string on the target Smart TV browser (`/` and `/?quality=tv`), and optionally expose a compact `?debug=1` overlay showing `tier`, `gpuRenderer`, `canvas.width×height`, and `drawCalls`.
- **AcceptanceCriteria:**
  - Running with `?debug=1` displays the active `tier`, WebGL1/2 status, and backing canvas resolution without affecting normal gameplay or `cleanTvView`.
  - Documented TV FPS readings for default vs `?quality=tv` vs `transparentTrack=false`.
- **Verification:** `npm run lint && npm test && npm run build` + live check with `?debug=1`.

### [P0-02] Configurable Frame-Rate Cap (Power & Frame-Pacing)
- **Status:** `done`
- **Effort:** Very Low | **Impact:** Medium (reduces heat/battery/thermal throttling on TVs & laptops)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/RaceViewport.tsx`, `src/rendering/graphicsProfile.ts`
- **Goal:** Add an optional frame-rate cap (e.g., `60` FPS on `tv-low`/`medium` or via `?maxfps=60`, uncapped on `high` unless configured) in the `requestAnimationFrame` loop using a clean frame-budget accumulator so thermal-constrained devices hold steady 60 FPS without overheating.
- **AcceptanceCriteria:**
  - `?maxfps=60` (and default `tv-low` if desired) paces `renderer.render()` cleanly to ~60 FPS with low frame-time variance.
  - Default `high` tier remains uncapped unless `?maxfps=` is set.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P0-03] Shader Pre-Warm & Zero-Rebuild Transparency Toggle
- **Status:** `done`
- **Effort:** Low | **Impact:** Medium (eliminates first-boost / splash / toggle stutters)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/RaceViewport.tsx`, `src/rendering/particles.ts`, `src/rendering/track/trackMaterials.ts`
- **Goal:** Pre-warm particle, splash ripple, and booster shader programs during initial `renderer.compile()` (by temporarily keeping 1 particle/ripple/flame active during compile or compiling dummy off-screen meshes), and avoid unnecessary `material.needsUpdate = true` shader recompiles when toggling transparency.
- **AcceptanceCriteria:**
  - Zero frame spikes (>25 ms) on first booster trigger, first ocean splash, or live `transparentTrack` toggle.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P0-04] Code-Split Lazy-Loaded Menus & Physics Lab
- **Status:** `done`
- **Effort:** Low | **Impact:** Medium (faster JS parse & startup on slow TV CPUs)
- **DependsOn:** `none`
- **TargetFiles:** `src/App.tsx`, `vite.config.ts`
- **Goal:** Lazy-load `PhysicsLabPanel`, `GarageDrawer`, `ResultsModal`, and `PauseModal` via `React.lazy` + `Suspense` so TVs in watch/race mode only parse the minimal runtime bundle.
- **AcceptanceCriteria:**
  - Main initial JS chunk shrinks noticeably in `npm run build` output; all modals/drawers open without errors.
- **Verification:** `npm run lint && npm test && npm run build`.

---

## Phase 1 — Core Rendering Scalability (Draw Calls & Culling)

### [P1-01] Chunked Track Sections (~100 m Frustum Culling)
- **Status:** `done`
- **Effort:** Low | **Impact:** High (scales to long tracks & obstacles)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/track/trackGeometry.ts`, `src/rendering/track/trackMesh.ts`
- **Goal:** Split regular race tracks (not just Endless Demo) into ~100 m spatial chunks (`buildTrackSectionGeometry` slices) so Three.js frustum-culls off-screen track geometry, clips, boosters, piers, and future obstacles instead of drawing the entire course every frame.
- **AcceptanceCriteria:**
  - Track visuals, lane lines, loop seams, and live `setTransparency()` remain seamless across chunk boundaries.
  - Measured main-pass triangles/draw-calls drop when viewing close-up Chase/Hood/TV angles.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P1-02] Batched / Instanced Same-Chassis Car Rendering
- **Status:** `done`
- **Effort:** Medium | **Impact:** High (12 cars cost ~same draw calls as 3)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/models/carModel.ts`, `src/rendering/RaceViewport.tsx`
- **Goal:** Group cars sharing the same chassis (`apex-proto`, `twin-mill`, `baja-gt`) into shared `InstancedMesh` batches (for body, glass, trim, chrome, wheels) using `setColorAt` / instanced livery attributes, or share geometry buffers across identical castings so 12-car races stay under ~50 car draw calls total.
- **AcceptanceCriteria:**
  - Every car retains individual paint, accent, window tint, livery, sunroof, wheel rotation, suspension squat, and exhaust flames.
  - Draw calls per frame with 12 cars drop by ≥60% vs current ~200+.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P1-03] Distance & Tier LODs for Cars and Track Props
- **Status:** `done`
- **Effort:** Medium | **Impact:** Medium-High
- **DependsOn:** `P1-01`
- **TargetFiles:** `src/rendering/models/carModel.ts`, `src/rendering/track/trackGeometry.ts`, `src/rendering/graphicsProfile.ts`
- **Goal:** Provide a lightweight `THREE.LOD` (or `tv-low` simplified geometry variant) that omits small micro-details (door seams, handles, wing mirrors, spoke crosses) beyond ~35 m or on `tv-low`, cutting vertex and fragment work.
- **AcceptanceCriteria:**
  - Close-up cars (`< 35 m` and Garage) keep full detail; distant cars and `tv-low` reduce triangle count cleanly with zero pop-in artifacts.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P1-04] KTX2 Compressed Textures & Shared Texture Atlases
- **Status:** `done`
- **Effort:** Medium | **Impact:** High on TVs & mobile (VRAM & bandwidth)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/textures.ts`, `src/rendering/track/trackMaterials.ts`, `src/rendering/models/carModel.ts`
- **Goal:** Pack static UI/track/decal textures into shared texture atlases and (where static assets are used) support Basis/KTX2 (`KTX2Loader`) with mipmaps so GPU texture bandwidth drops sharply on memory-constrained TVs.
- **AcceptanceCriteria:**
  - Fewer `bindTexture` calls per frame and lower GPU memory footprint; mipmapping remains sharp at grazing angles.
- **Verification:** `npm run lint && npm test && npm run build`.

---

## Phase 2 — Shader, Lighting & Overdraw Optimization

### [P2-01] Lightweight Custom Shaders for Track Plastic & Ocean
- **Status:** `done`
- **Effort:** Medium | **Impact:** Medium-High on TVs
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/track/trackMaterials.ts`, `src/rendering/environment.ts`
- **Goal:** Replace generic `MeshStandardMaterial` on the full-screen ocean and translucent track deck with lean custom `ShaderMaterial` / `onBeforeCompile` shaders (single-pass Fresnel rim, animated wave normal/foam on ocean, crisp specular highlight on plastic) tailored to our coastal lighting.
- **AcceptanceCriteria:**
  - Visual look matches or improves upon the current translucent orange plastic and turquoise ocean while reducing fragment shader instruction count on `tv-low`/`medium`.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P2-02] Baked Track Ambient Occlusion / Vertex Lighting & Contact-Shadow-Only Mode
- **Status:** `done`
- **Effort:** Medium-High | **Impact:** High (eliminates shadow-map pass when needed)
- **DependsOn:** `P1-01`
- **TargetFiles:** `src/rendering/track/trackGeometry.ts`, `src/rendering/lighting.ts`, `src/rendering/models/carModel.ts`
- **Goal:** Bake subtle rail-corner ambient occlusion into track vertex colors during `buildExtrudedStripGeometry` so the track looks grounded and 3D even when `shadowsEnabled === false` (TV/mobile/adaptive fallback), relying on the crisp per-car contact shadow plane.
- **AcceptanceCriteria:**
  - Track corners, booster arches, and loop interiors retain depth and contrast with `shadowsEnabled: false`.
- **Verification:** `npm run lint && npm test && npm run build`.

---

## Phase 3 — CPU Simulation, Architecture & Caching

### [P3-01] Fixed-Timestep Physics with Visual Interpolation
- **Status:** `done`
- **Effort:** Medium | **Impact:** Medium (deterministic physics regardless of FPS)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/RaceViewport.tsx`, `src/physics/`
- **Goal:** Replace the variable `subSteps = ceil(simDt / 0.018)` loop with a fixed `1/120 s` (or `1/90 s`) accumulator and interpolate car `pos`/`forward`/`up`/`right` between `prevState` and `currState` for rendering.
- **AcceptanceCriteria:**
  - Physics trajectories, jump distances, and loop speeds are identical at 30 FPS, 60 FPS, and 165 FPS.
  - All existing physics unit tests pass.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P3-02] Spatial Hash / Track-`s` Pruning for AI & Pack Collisions
- **Status:** `done`
- **Effort:** Low-Medium | **Impact:** Medium (scales to 12–50+ entities / marbles)
- **DependsOn:** `none`
- **TargetFiles:** `src/physics/collisions.ts`, `src/physics/driver.ts`
- **Goal:** Sort racers by track progress `s` once per step and only test collisions / AI lookahead against neighbors within `|Δs| < 4 m` instead of `O(N²)` all-pairs checks.
- **AcceptanceCriteria:**
  - Identical collision outcomes on `sim.test.ts` and `showMode.test.ts`; linear `O(N)` scaling for large packs.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P3-03] Web Worker Physics Offload (+ Optional OffscreenCanvas)
- **Status:** `done`
- **Effort:** Medium-High | **Impact:** Medium (frees main thread on slow TV CPUs)
- **DependsOn:** `P3-01`
- **TargetFiles:** `src/physics/`, `src/rendering/RaceViewport.tsx`
- **Goal:** Run the headless physics step in a dedicated Web Worker (passing compact `Float32Array` state snapshots back to the main thread) so physics never competes with DOM/compositor work; optionally evaluate `OffscreenCanvas` rendering in a follow-up.
- **AcceptanceCriteria:**
  - Zero `three` or `react` imports in worker/physics modules; seamless fallback if Workers are unavailable.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P3-04] Service Worker Offline Caching (PWA)
- **Status:** `done`
- **Effort:** Low | **Impact:** Low-Medium (instant TV/mobile reloads)
- **DependsOn:** `P0-04`
- **TargetFiles:** `vite.config.ts`, `public/`
- **Goal:** Cache static build assets (`./assets/*`) for instant repeat loads and offline playback on TVs and phones.
- **AcceptanceCriteria:**
  - Repeat page loads serve assets from cache cleanly and respect GitHub Pages `./` base path.
- **Verification:** `npm run lint && npm test && npm run build`.

---

## Phase 4 — Visual Quality Upgrades

### [P4-01] Rounder Procedural Car Bodies (or Blender → Compressed glTF Castings)
- **Status:** `done`
- **Effort:** Low-Medium (procedural) / Medium-High (glTF) | **Impact:** High
- **DependsOn:** `P1-02`
- **TargetFiles:** `src/rendering/models/carModel.ts`, `public/models/` (if glTF)
- **Goal:** Upgrade the 3 car castings (`apex-proto`, `twin-mill`, `baja-gt`) with smoother multi-segment wheel arches, curved fenders, and rounder cabin profiles (either via higher-resolution procedural extrusions/lofts or clean Blender glTF + Draco/Meshopt models with swappable paint/glass/trim/chrome materials).
- **AcceptanceCriteria:**
  - Cars look visibly rounder and closer to real die-cast castings while staying within ~8–12 draw calls per car (or instanced) and keeping full color/livery/tint/sunroof customization.
- **Verification:** `npm run lint && npm test && npm run build` + visual inspection in Garage & Race.

### [P4-02] Batched Track Obstacles & Environmental Props
- **Status:** `todo` (deferred — obstacle types, visuals, and mechanics need further design before adding)
- **Effort:** Medium | **Impact:** High (gameplay & visual variety)
- **DependsOn:** `P1-01`
- **TargetFiles:** `src/track/geometry.ts`, `src/track/generator.ts`, `src/physics/`, `src/rendering/track/`
- **Goal:** Add new obstacles (e.g., chicane pylons, speed rings, banked splitters, moving gates) placed procedurally in `src/track/` with collision/scoring rules in `src/physics/`, and rendered strictly via per-chunk `InstancedMesh` batches in `src/rendering/track/`.
- **AcceptanceCriteria:**
  - Adding 50+ obstacles adds at most 1 draw call per obstacle type per visible chunk.
- **Verification:** `npm run lint && npm test && npm run build` + new unit tests in `src/physics/sim.test.ts`.

### [P4-03] Real Equirectangular HDRI Sky Environment Map
- **Status:** `done`
- **Effort:** Low | **Impact:** Medium (richer chrome & clearcoat reflections)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/lighting.ts`, `public/env/`
- **Goal:** Replace or augment the procedural PMREM gradient with a lightweight compressed coastal HDRI/EXR environment map baked once into `scene.environment` at startup for realistic sky/cloud/horizon reflections on car paint and glass.
- **AcceptanceCriteria:**
  - Zero per-frame cost; noticeable improvement in die-cast clearcoat and chrome highlights.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P4-04] Desktop-Only Post-Processing Pipeline (Bloom + SMAA/FXAA)
- **Status:** `done`
- **Effort:** Medium | **Impact:** Medium-High (desktop polish)
- **DependsOn:** `none`
- **TargetFiles:** `src/rendering/RaceViewport.tsx`, `src/rendering/graphicsProfile.ts`
- **Goal:** Add an optional `EffectComposer` pass enabled **only** on `high` tier (subtle selective bloom on exhaust flames, headlights, booster glow strips, and jump beacons), completely bypassed on `medium` / `tv-low` / `software`.
- **AcceptanceCriteria:**
  - `high` tier remains >100 FPS on GTX 1060-class GPUs; `tv-low` and `medium` incur zero post-processing overhead.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P4-05] Dynamic Effects: Tire Skid Marks, Smoke, Wheel Blur & Ocean Spray
- **Status:** `done`
- **Effort:** Medium | **Impact:** Medium-High
- **DependsOn:** `P0-03`
- **TargetFiles:** `src/rendering/particles.ts`, `src/rendering/models/carModel.ts`, `src/rendering/RaceViewport.tsx`
- **Goal:** Add pooled/instanced tire smoke puffs on hard landings/wall-scrubs, a subtle radial spoke-blur disc on wheels at high speed, and heavier whitewater spray bursts on ocean splashdown.
- **AcceptanceCriteria:**
  - Zero per-frame allocations; bounded instanced pools so particle count never spikes draw calls.
- **Verification:** `npm run lint && npm test && npm run build`.

### [P4-06] Fake Refraction Shader on Clear Plastic Track
- **Status:** `done`
- **Effort:** Medium | **Impact:** Medium
- **DependsOn:** `P2-01`
- **TargetFiles:** `src/rendering/track/trackMaterials.ts`
- **Goal:** Give the clear polycarbonate track option (`transparentTrack`, `transparentLoops`, `transparentRails`) subtle Fresnel edge thickness and background tinting so it reads like molded translucent orange plastic rather than flat alpha blending (gated off on `tv-low`).
- **AcceptanceCriteria:**
  - Clear track edges catch sunlight crisply without hurting `tv-low` FPS.
- **Verification:** `npm run lint && npm test && npm run build`.

---

## Phase 5 — Platform Packaging & Future Physics Engines

### [P5-01] Packaged Android TV / Tizen / webOS App Wrapper (Capacitor / TWA)
- **Status:** `todo`
- **Effort:** Low-Medium | **Impact:** Very High on TVs (bypasses slow built-in TV browsers)
- **DependsOn:** `P0-01`
- **TargetFiles:** `package.json`, `android/` or wrapper config (separate build target)
- **Goal:** Wrap the static Vite build in a lightweight Android TV / Google TV WebView/TWA package (with D-pad remote support already provided by `tvNavigation.ts`) so TVs use a modern hardware-accelerated Chromium/System WebView instead of crippled stock TV browsers.
- **AcceptanceCriteria:**
  - Installs and launches cleanly on Android TV / Google TV with D-pad navigation and 60 FPS target.
- **Verification:** Manual sideload/emulator verification + `npm run build`.

### [P5-02] Optional WebGPU Renderer Backend & Rapier/Wasm Physics (Future Scale)
- **Status:** `todo`
- **Effort:** High | **Impact:** Conditional (only needed for 100+ marbles/rigid bodies)
- **DependsOn:** `P3-03`
- **TargetFiles:** `src/rendering/`, `src/physics/`
- **Goal:**
  1. Evaluate Three.js `WebGPURenderer` (with automatic WebGL2 fallback) once TV/browser support matures.
  2. If future game modes introduce dozens/hundreds of colliding marbles or destructible obstacles, swap the custom physics solver behind `src/physics/` for `@dimforge/rapier3d-compat` (Rust/Wasm) inside the Web Worker.
- **AcceptanceCriteria:**
  - Headless `src/physics/` API contract remains intact and testable in Node (`npm test`).
- **Verification:** `npm run lint && npm test && npm run build`.
