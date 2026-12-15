# Playhouse — One Render Engine ("Godot Everywhere") Plan

> **Goal:** Eliminate duplicate 3D rendering and simulation work by making **`tv-godot/` (Godot 4.4)** the **single 3D engine** for both **Android TV** (Native Mobile Vulkan APK) and **PC/Mobile Web Studio** (Single-threaded WebAssembly + WebGL2 `<canvas>` inside the React PWA). Every new location, run mode, finish behavior, vehicle casting, or visual effect is built **once** in Godot and ships everywhere.
>
> **Phone Remote (`/?remote=CODE`):** Remains 100% pure lightweight React/HTML and **never** downloads or initializes Godot WASM.

---

## 1. Prerequisites & Current Status

- **Plan 0**, **Plan 1**, and **Plan 2** are complete (`contracts/`, `docker/godot-android/`, `tv-godot/`, and the upgraded root PWA Remote / "Send to TV" flow are in place).
- Two minor cleanups from Plan 1 are folded directly into **Wave A1 (`L1`)** and **Wave B4 (`G4`)** below:
  1. `tv-godot/export_presets.cfg` currently has `package/show_in_android_tv=false` (flipped to `true` in `L1`).
  2. Legacy `android-tv/` WebView wrapper is still present (retired in `G4`).

---

## 2. Single-Engine Architecture & JS ↔ Godot Bridge

```text
                       ┌──────────────────────────────────────┐
                       │      tv-godot/ (Godot 4.4 Core)      │
                       │  Physics · Track · Cars · Env · Audio│
                       └──────────┬────────────────┬──────────┘
                                  │                │
         ┌────────────────────────▼──┐          ┌──▼─────────────────────────┐
         │  Android TV APK Export    │          │  Web / WASM Export         │
         │  Mobile Vulkan · 4x MSAA  │          │  gl_compatibility (WebGL2) │
         │  10-foot HUD/Presets/QR   │          │  Embedded Mode (No TV HUD) │
         └───────────────────────────┘          └──────────────┬─────────────┘
                                                               │
                                                ┌──────────────▼─────────────┐
                                                │   Root React PWA (src/)    │
                                                │  GodotViewport.tsx         │
                                                │  Studio · Recorder · Cloud │
                                                │  (Phone Remote skips WASM) │
                                                └────────────────────────────┘
```

### Bridge Contract (`contracts/web-bridge.md`)
- **React → Godot (`window.PlayhouseGodot`):**
  - `loadPreset(presetJson: string)`
  - `setPaused(paused: boolean)`
  - `nextShow()`
  - `shuffleTrack()`
  - `setCameraMode(mode: string)` / `setCustomCamera(rigJson: string)`
  - `setLightingMode(mode: string)`
  - `setSirenMode(mode: string, lightsEnabled: boolean)` / `pulseSiren()`
  - `setSimSpeed(speed: number)`
  - `setMuted(muted: boolean)`
  - `setEmbeddedMode(embedded: boolean)` — hides TV-only 10-foot `PresentationHud`, `PresetPickerOverlay`, and `QrOverlay` when running inside the React Studio shell.
- **Godot → React (`window.onPlayhouseGodotEvent(type, payloadJson)`):**
  - `ready`
  - `stateChanged` (active preset id/name, paused, cameraMode, lightingMode, sirenMode, simSpeed)
  - `diagnostics` (`fps`, `drawCalls`, `triangles`, `canvasWidth`, `canvasHeight`)
  - `roundFinished`

---

## 3. Local vs. Google AI Studio (GIS) Split Summary

| Track | Where to Run | Scope | Can Run in Parallel? |
| :--- | :--- | :--- | :--- |
| **Part A — Local Track (`L1`–`L4`)** | **Local (w/ Docker)** | Godot Web export templates in Docker, WebGL2 shader/lighting parity, `JavaScriptBridge` inside `tv-godot/`, GitHub Actions unified build | Yes — `L1`–`L3` can start immediately |
| **Part B — GIS Track (`G1`–`G4`)** | **Google AI Studio *(or Local)*** | `src/godot/` TS bridge + GIS mock fallback, `GodotViewport.tsx` + `MediaRecorder` hookup, `App.tsx` wiring, retiring duplicate Three.js & `android-tv/` | `G1`–`G3` can start immediately; `G4` waits for end-to-end sign-off |

---

## 4. Part A — LOCAL Track (Requires Docker + Godot 4.4.1)

### Local Orchestrator Kickoff Prompt (Copy & Paste Locally)

> You are the **Local Orchestrator** for Playhouse's **One Render Engine** migration (`.planning/ONE-RENDER-ENGINE-PLAN.md`, **Part A**). Run **locally** where Docker is available.
> Read `tv-godot/AGENTS.md`, `contracts/README.md`, and Part A of `.planning/ONE-RENDER-ENGINE-PLAN.md`, then execute **Wave A1 → Wave A2 → Wave A3** strictly wave-by-wave:
> 1. Do NOT touch `src/ui/` or `src/cloud/`. Focus only on `docker/godot-android/`, `tv-godot/`, `contracts/web-bridge.md`, `.gitignore`, and `.github/workflows/`.
> 2. Launch parallel tasks within each wave using the suggested tier (`flash_lite`, `flash`, `pro`), enforcing disjoint Owned Files.
> 3. Run `./docker/godot-android/run-tests.sh` at every Wave Gate and verify both Vulkan and WebGL2 (`opengl3`) previews before advancing.

### Wave Dependency Graph (Part A)

| Wave | Tasks (Parallel) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave A1** | `L1`, `L2` | `L1` (`pro`), `L2` (`pro`) | Plans 0–2 | Docker Web templates + `build-web.sh` + `export_presets.cfg` + `contracts/web-bridge.md`; WebGL2 (`opengl3`) vs Vulkan visual/shader parity audit |
| **Wave A2** | `L3` | `L3` (`pro`) | Wave A1 | `tv-godot/src/web/web_bridge.gd` (`JavaScriptBridge`) + embedded Studio mode in `main.gd` + `test_web_bridge.gd` |
| **Wave A3** | `L4` | `L4` (`flash`) | Wave A2 | Update `.github/workflows/deploy.yml` & `.github/workflows/tv-godot-ci.yml` for unified Godot Web + APK CI |

### Part A Task Specifications & File Ownership

- **`L1` — Docker Web Templates, Export Preset, TV Leanback Fix & Bridge Contract** (`pro`, Wave A1)
  - **Owned Files:** `docker/godot-android/Dockerfile`, `docker/godot-android/build-web.sh`, `tv-godot/export_presets.cfg`, `.gitignore`, `contracts/web-bridge.md`
  - **Spec:**
    1. Update `docker/godot-android/Dockerfile` to also extract `templates/web_nothreads_*` from `Godot_v${GODOT_VERSION}-stable_export_templates.tpz` into `/root/.local/share/godot/export_templates/${GODOT_VERSION}.stable/`.
    2. Create `docker/godot-android/build-web.sh` exporting single-threaded Web/WASM (`godot --headless --path /workspace/tv-godot --export-release "Web" /workspace/public/godot/playhouse.html`) with no `COOP/COEP` requirement.
    3. Update `tv-godot/export_presets.cfg`:
       - Fix `[preset.0]` (`"Android TV"`): set `package/show_in_android_tv=true`.
       - Add `[preset.1]` (`"Web"`, `platform="Web"`): `variant/thread_support=false`, `html/canvas_resize_policy=2`, `vram_texture_compression/for_desktop=true`, `vram_texture_compression/for_mobile=true`.
    4. Add `public/godot/` to `.gitignore` (generated at build/CI time, not committed as binary blobs).
    5. Create `contracts/web-bridge.md` formalizing `window.PlayhouseGodot` and `window.onPlayhouseGodotEvent` payloads.
  - **Verify:** `docker build -t playhouse-godot-android docker/godot-android` exits `0` and verifies `web_nothreads_release.zip` exists in templates.

- **`L2` — WebGL2 (`gl_compatibility`) Visual & Shader Parity Audit** (`pro`, Wave A1)
  - **Owned Files:** `tv-godot/src/rendering/environment/ocean.gdshader`, `tv-godot/src/rendering/environment/lighting_presets.gd`, `tv-godot/src/rendering/track/track_materials.gd`, `tv-godot/src/rendering/models/car_mesh_builder.gd`
  - **Spec:**
    1. Run `./docker/godot-android/render-preview.sh` with both `PREVIEW_RENDER_DRIVER=vulkan` (Android TV target) and `PREVIEW_RENDER_DRIVER=opengl3` (WebGL2 `gl_compatibility` target).
    2. Inspect PNG outputs and fix any `ocean.gdshader` precision/built-in differences, ACES tonemap/exposure differences, translucent track alpha sorting, or clearcoat fallback behavior so WebGL2 matches Vulkan cleanly.
  - **Verify:** `./docker/godot-android/run-tests.sh` passes and both Vulkan + OpenGL3 preview renders succeed with zero shader warnings/errors.

- **`L3` — Godot Web JS Bridge & Embedded Studio Mode** (`pro`, Wave A2)
  - **Owned Files:** `tv-godot/src/web/web_bridge.gd`, `tv-godot/tests/test_web_bridge.gd`, `tv-godot/src/main.gd`
  - **Spec:**
    1. Create `tv-godot/src/web/web_bridge.gd` implementing `contracts/web-bridge.md` via `JavaScriptBridge` when `OS.has_feature("web")` is true (100% no-op safe on Android TV and headless tests, with an injectable mock bridge for unit testing).
    2. Update `tv-godot/src/main.gd` to wire `WebBridge`:
       - Support `setEmbeddedMode(true)` (auto-enabled on Web or via bridge call) to hide TV-only `PresentationHud`, `PresetPickerOverlay`, and `QrOverlay` so React Studio owns the UI.
       - Forward all `window.PlayhouseGodot` commands directly to `ShowDirector` and `SoundEngine`.
       - Emit `ready`, `stateChanged`, `diagnostics` (~2 Hz), and `roundFinished` events to JS.
    3. Create `tv-godot/tests/test_web_bridge.gd` verifying command parsing, embedded mode toggle, and event emission headlessly.
  - **Verify:** `./docker/godot-android/run-tests.sh` passes `test_web_bridge.gd` + all prior suites; `./docker/godot-android/build-web.sh` produces `public/godot/playhouse.js` and `public/godot/playhouse.wasm`.

- **`L4` — GitHub Actions Unified Web + APK Pipeline** (`flash`, Wave A3)
  - **Owned Files:** `.github/workflows/deploy.yml`, `.github/workflows/tv-godot-ci.yml`
  - **Spec:**
    1. Update `.github/workflows/deploy.yml` to build/cache `playhouse-godot-android` and run `./docker/godot-android/build-web.sh` before `npm run build` so GitHub Pages always deploys the matching Godot Web engine inside `dist/godot/`.
    2. Update `.github/workflows/tv-godot-ci.yml` to run both `./docker/godot-android/run-tests.sh` and `./docker/godot-android/build-web.sh` on PRs/pushes touching `tv-godot/**` or `docker/godot-android/**`.
  - **Verify:** Validate both workflow YAML files parse cleanly and run `./docker/godot-android/run-tests.sh` + `./docker/godot-android/build-web.sh`.

---

## 5. Part B — GOOGLE AI STUDIO (GIS) Track (Pure TypeScript / React PWA)

### GIS Orchestrator Kickoff Prompt (Copy & Paste in Google AI Studio or Locally)

> You are the **GIS PWA Orchestrator** for Playhouse's **One Render Engine** migration (`.planning/ONE-RENDER-ENGINE-PLAN.md`, **Part B**).
> Read `AGENTS.md`, `contracts/web-bridge.md` (or `.planning/ONE-RENDER-ENGINE-PLAN.md` §2), and Part B of `.planning/ONE-RENDER-ENGINE-PLAN.md`, then execute **Wave B1 → Wave B2 → Wave B3** (hold **Wave B4** until Local Part A + GIS Part B are both verified end-to-end):
> 1. Do NOT touch `tv-godot/` or `docker/`. Work ONLY in the root PWA (`src/`, `package.json`, `AGENTS.md`).
> 2. Keep `/?remote=CODE` (Phone Remote) 100% free of Godot WASM loading.
> 3. Run `npm run lint && npm test && npm run build` at every Wave Gate before starting the next wave.

### Wave Dependency Graph (Part B)

| Wave | Tasks (Parallel) | Suggested Tiers | Depends On | Summary |
| :--- | :--- | :--- | :--- | :--- |
| **Wave B1** | `G1` | `G1` (`flash`) | Plan 2 (`L1` optional if reading `contracts/web-bridge.md`) | `src/godot/godotBridge.ts` + GIS mock fallback + unit tests |
| **Wave B2** | `G2` | `G2` (`pro`) | Wave B1 | `src/godot/GodotViewport.tsx` + `MediaRecorder` `getCanvas()` hookup + `VITE_GODOT_WEB_BASE_URL` support |
| **Wave B3** | `G3` | `G3` (`pro`) | Wave B2 | Wire `GodotViewport` into `src/App.tsx` (preserving Studio, Recorder, Framing, Community & Remote) |
| **Wave B4** | `G4` | `G4` (`flash_lite`) | Part A + Wave B3 verified | Retire duplicate Three.js 3D code, duplicate TS sim, `three` dep, and legacy `android-tv/` |

### Part B Task Specifications & File Ownership

- **`G1` — TypeScript Godot Bridge & GIS Mock Fallback** (`flash`, Wave B1)
  - **Owned Files:** `src/godot/godotBridge.ts`, `src/godot/godotBridge.test.ts` (and `package.json` `"test"` script)
  - **Spec:**
    1. Implement typed `GodotBridgeClient` matching `contracts/web-bridge.md` (`loadGodotWebEngine(canvas, baseUrl)`, pre-ready command queue, `subscribeEvents`, `dispose`).
    2. Probe `baseUrl/playhouse.js` (default `./godot/`, overridable via `import.meta.env.VITE_GODOT_WEB_BASE_URL`). When running inside Google AI Studio without local WASM (`404` / unavailable), fall back gracefully to a lightweight mock bridge emitting `ready` + synthetic `diagnostics` so React Studio UI & controls remain testable in GIS.
  - **Verify:** `npm run lint && npm test && npm run build` passes with new `godotBridge.test.ts` tests.

- **`G2` — `GodotViewport.tsx` & `MediaRecorder` Canvas Integration** (`pro`, Wave B2)
  - **Owned Files:** `src/godot/GodotViewport.tsx`
  - **Spec:**
    1. Mount a full-bleed `<canvas>` (respecting `ViewportFraming`: `fill`, `16:9`, `9:16`) and initialize `GodotBridgeClient` lazily—ONLY rendered when not in `?remote=` mode.
    2. Sync React props (`showPreset`, `paused`, `cameraMode`, `customCamera`, `lightingMode`, `sirenMode`, `emergencyLightsEnabled`, `simSpeed`, `muted`) to `bridge` commands cleanly without re-creating the engine.
    3. Expose the exact `ViewportRecorderHandle` interface (`getCanvas: () => HTMLCanvasElement | null`, `startRecording`, `stopRecording`, etc.) using `createMediaRecorderEngine` on the Godot WebGL2 `<canvas>` so video recording works identically.
    4. Render a clean loading progress overlay while WASM initializes, or a clear "GIS Preview Mode (No local WASM — set `VITE_GODOT_WEB_BASE_URL` or run `build-web.sh`)" banner when in mock fallback.
  - **Verify:** `npm run lint && npm test && npm run build` passes.

- **`G3` — Wire `GodotViewport` into `src/App.tsx`** (`pro`, Wave B3)
  - **Owned Files:** `src/App.tsx`
  - **Spec:**
    1. Lazy-load `GodotViewport` as the default 3D viewport in `src/App.tsx` (keep an optional `?engine=three` fallback query param during validation until Wave B4).
    2. Ensure `QuickDrawer`, `StudioDrawer`, `RecorderBar`, `FramingController`, `CommunityBrowser`, `PublishShowModal`, `TvPairModal`, 1-click "Send to TV", and `RemoteControllerView` (`/?remote=`) all work seamlessly.
    3. Ensure `/?remote=` never loads `GodotViewport` or any WASM.
  - **Verify:** `npm run lint && npm test && npm run build` passes; `/?remote=TEST12` bundle stays lightweight.

- **`G4` — Retire Duplicate Three.js Engine & Legacy `android-tv/`** (`flash_lite`, Wave B4 — **Run only after Part A + Wave B3 are verified end-to-end**)
  - **Owned Files:** `package.json`, `AGENTS.md`, `src/App.tsx`, `src/rendering/` (remove Three.js renderer/models/track/environment), `src/physics/` + `src/track/` + `src/camera/` (remove duplicate TS sim if no longer needed by PWA), `android-tv/` (delete legacy WebView wrapper).
  - **Spec:**
    1. Remove `three` and `@types/three` from `package.json` and delete superseded Three.js rendering modules (keeping `src/rendering/recorder/` and `src/rendering/framingController.ts` or moving them under `src/godot/` / `src/ui/`).
    2. Delete `android-tv/` legacy WebView wrapper.
    3. Update `AGENTS.md` and `package.json` `"test"` script to reflect the unified **Godot Everywhere** architecture.
  - **Verify:** `npm install && npm run lint && npm test && npm run build` passes cleanly with zero `three` imports left in `src/`.

---

## 6. Wave Gate Checklists

- **Local Part A Sign-Off:**
  - `./docker/godot-android/run-tests.sh` passes all suites including `test_web_bridge.gd`.
  - `./docker/godot-android/render-preview.sh` passes under both `vulkan` and `opengl3`.
  - `./docker/godot-android/build-web.sh` emits `public/godot/playhouse.js` + `public/godot/playhouse.wasm`.
  - `./docker/godot-android/build-apk.sh` emits signed `playhouse-tv.apk` with `show_in_android_tv=true`.
- **GIS Part B Sign-Off:**
  - `npm run lint && npm test && npm run build` passes with 0 errors.
  - Live browser preview with `public/godot/` renders identical 3D scenes to the Android TV APK and records cleanly via `RecorderBar`.
  - `/?remote=CODE` loads zero Godot WASM.
