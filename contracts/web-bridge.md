# Playhouse Web Bridge Contract (`window.PlayhouseGodot` ↔ `window.onPlayhouseGodotEvent`)

This document defines the runtime JavaScript ↔ GDScript (`JavaScriptBridge`) contract (v5) shared between:
- **React Web Studio Host (`src/godot/`):** `godotBridge.ts` and `GodotViewport.tsx` running inside the root PWA
- **Godot 4.4 Web/WASM Engine (`tv-godot/`):** `src/web/web_bridge.gd` and `src/main.gd` exported via the single-threaded Web template

Together with [`scene.schema.json`](../tv-godot/assets/contracts/scene.schema.json), [`scene-catalog.json`](../tv-godot/assets/contracts/scene-catalog.json), and [`remote-protocol.md`](./remote-protocol.md), this contract enables **One Render Engine ("Godot Everywhere")**: a single `tv-godot/` codebase powers both Android TV (Mobile Vulkan APK) and the PC/Mobile Web Studio (WebGL2 `<canvas>`).

---

## 1. Runtime Architecture & Hosting Requirements

```text
┌──────────────────────────────────────────────────────────────────────┐
│                     Root React PWA (src/)                            │
│  App.tsx · ScenesOverlay · WorkshopDrawer · GarageDrawer             │
│  GodotViewport.tsx ──▶ GodotBridgeClient (src/godot/godotBridge.ts)  │
└───────────────┬──────────────────────────────────▲───────────────────┘
                │ window.PlayhouseGodot.<fn>(...)  │ window.onPlayhouseGodotEvent(type, payloadJson)
┌───────────────▼──────────────────────────────────┴───────────────────┐
│                 Godot 4.4 Web Engine (public/godot/)                 │
│  playhouse.html · playhouse.js · playhouse.wasm · playhouse.pck      │
│  tv-godot/src/web/web_bridge.gd ──▶ main.gd · ShowDirector · Audio   │
└──────────────────────────────────────────────────────────────────────┘
```

### 1.1 Single-Threaded WebGL2 & No-`COOP`/`COEP` Requirement
- Godot Web exports are built using the **single-threaded (`web_nothreads`)** template (`variant/thread_support=false`, `variant/extensions_support=false`, `progressive_web_app/ensure_cross_origin_isolation_headers=false` in `tv-godot/export_presets.cfg`).
- The engine renders using **`gl_compatibility` (WebGL2)** into a host-mounted `<canvas>` element (`html/canvas_resize_policy=2` / host-managed responsive sizing, preserving frame capture compatibility for `MediaRecorder`).
- **No cross-origin isolation headers required:** Static hosts such as GitHub Pages, Vite `dev`/`preview`, and third-party Firebase/CDN assets work without `COOP`/`COEP` HTTP headers.
- Generated Web engine artifacts live in `public/godot/` (gitignored; produced by `./docker/godot-android/build-web.sh` or `./scripts/gis-godot.sh build-web`):
  - `playhouse.html`
  - `playhouse.js`
  - `playhouse.wasm`
  - `playhouse.pck`

### 1.2 Phone Remote (`/?remote=CODE`) Exclusion (Mandatory)
- When the PWA opens in Phone Remote controller mode (`/?remote=<CODE>`), the app renders **only** the lightweight React/Firestore `RemoteControllerView`.
- **Hard Rule:** `/?remote=CODE` sessions **MUST NEVER** fetch `playhouse.js`, download `playhouse.wasm` / `playhouse.pck`, mount `GodotViewport`, or initialize `window.PlayhouseGodot`. Static JSON imports from `@contracts/*` are permitted.

---

## 2. React → Godot Commands (`window.PlayhouseGodot`)

When running on Web (`OS.has_feature("web")`), Godot registers a global JavaScript object at `window.PlayhouseGodot` during `WebBridge` initialization.

### 2.1 TypeScript Interface

```ts
export interface PlayhouseGodotApi {
  loadScene(sceneJson: string): void;
  setSceneCombo(comboJson: string): void;
  setPaused(paused: boolean): void;
  nextScene(): void;
  shuffleTrack(): void;
  setCameraMode(mode: string): void;
  setCustomCamera(rigJson: string): void;
  setLightingMode(mode: string): void;
  setSirenMode(mode: string, lightsEnabled?: boolean): void;
  pulseSiren(): void;
  setSimSpeed(speed: number): void;
  setMuted(muted: boolean): void;
  setSoundPack(packId: string): void;
  loadWavClip(packId: string, clipKey: string, base64Wav: string): void;
  setQualityMode(quality: string): void;
  setFpsCap(cap: number): void;
  setEmbeddedMode(embedded: boolean): void;
  setDriveMode(mode: string): void;
  setDriveInput(steer: number, throttle: number, brake: boolean, airPitch: number): void;
  setPhysicsConfig(physicsJson: string): void;
  setAutoVariety(enabled: boolean): void;
  enterGarage(carJson: string, viewJson?: string): void;
  updateGarageCar(carJson: string): void;
  setGarageView(viewJson: string): void;
  pulseGarageSiren(emergencyGear?: string): void;
  exitGarage(): void;
  nudgePack(kind: string): void;
  setCameraPointer(orbitAngle: number, zoomOffset: number): void;
}
```

### 2.2 Method Specifications & Sanitization Rules

| Method | Parameters | Valid Values / Constraints | Godot Behavior |
| :--- | :--- | :--- | :--- |
| **`loadScene`** | `sceneJson: string` | JSON string of either a v5 `Scene` object (per `tv-godot/assets/contracts/scene.schema.json`) or a wrapped export envelope `{ "app": "playhouse-scene", "version": 5, "scene": Scene }`. | Parses JSON via `SceneLoader.parse_scene_json`, resolves `toyBox` + `physicsProfile` + `lookTheme` + `overrides`, applies `EnvelopeResolver`, loads into `ShowDirector.load_scene(...)`, and emits `stateChanged`. |
| **`setSceneCombo`** | `comboJson: string` | JSON string containing any non-empty subset of `{ stageId?, lighting?, eventId?, finaleId?, ruleConfig?, finaleConfig? }`. | Atomically updates the active scene's Stage, Event, and/or Finale axes on `ShowDirector.set_scene_combo(...)`, performs a single round rebuild, and emits `stateChanged`. |
| **`setPaused`** | `paused: boolean` | `true` \| `false` | Calls `ShowDirector.pause()` when `true` or `ShowDirector.resume()` when `false`; emits `stateChanged`. |
| **`nextScene`** | *(none)* | — | Advances to the next scene in the catalog (`ShowDirector.next_scene()`, respecting `autoVariety`); emits `stateChanged`. |
| **`shuffleTrack`** | *(none)* | — | Clears `lockedSeed` and generates a fresh procedural track (`ShowDirector.shuffle_track()`); emits `stateChanged`. |
| **`setCameraMode`** | `mode: string` | Canonical: `"auto"` (display label **Auto**) \| `"tv"` \| `"chase"` \| `"front"` \| `"flyby"` \| `"hood"` \| `"custom"`. | Updates `ShowDirector.set_camera_mode(...)` and emits `stateChanged`. |
| **`setCustomCamera`** | `rigJson: string` | JSON string of `CustomCameraRig` (full or partial; clamped to `scene.schema.json` ranges, see §2.3). | Merges sanitized rig fields into the active scene's `custom_camera` (with active values as fallback for omitted keys), activates cleanly when `cameraMode == "custom"`, and emits `stateChanged`. |
| **`setLightingMode`** | `mode: string` | `"day"` \| `"sunset"` \| `"night"` | Updates `ShowDirector.set_lighting_mode(mode)` (sky, sun, ocean, and vehicle lights) and emits `stateChanged`. |
| **`setSirenMode`** | `mode: string`, `lightsEnabled?: boolean` | `mode`: `"off"` \| `"smart"` \| `"continuous"`. `lightsEnabled`: optional `boolean` (omit / `undefined` / `null` to keep current lightbar setting). | Calls `ShowDirector.set_siren_mode(mode, lightsEnabled)` and emits `stateChanged`. |
| **`pulseSiren`** | *(none)* | — | Triggers a short emergency siren & lightbar flash burst (`ShowDirector.pulse_siren()`). |
| **`setSimSpeed`** | `speed: number` | Finite number clamped to **`[0.25, 1.5]`** (default `1.0`; `BASE_TIME_SCALE = 0.78` baked into `SimulationStep.compute_sim_dt`). | Updates `ShowDirector.set_sim_speed(clamped)` and emits `stateChanged`. |
| **`setMuted`** | `muted: boolean` | `true` \| `false` | Sets `SoundEngine` mute state (`SoundEngine.set_muted(muted)`) and emits `stateChanged`. |
| **`setSoundPack`** | `packId: string` | Catalog sound pack ID (`"plastic-toy"` \| `"diecast-metal"` \| `"real-cars"`). | Switches the pre-baked WAV bank via `ShowDirector.set_sound_pack(packId)` / `SoundEngine.set_sound_pack(...)` live without rebuilding the track, and emits `stateChanged`. |
| **`loadWavClip`** | `packId: string`, `clipKey: string`, `base64Wav: string` | Valid `packId`, clip key in `SoundPackRegistry.ALL_CLIP_KEYS`, base64-encoded PCM RIFF/WAVE bytes. | Decodes the WAV clip via `AudioStreamWAV.load_from_buffer` and swaps it live in `SoundPackRegistry` / `SoundEngine` without rebuilding the track. |
| **`setQualityMode`** | `quality: string` | `"auto"` \| `"tv-low"` \| `"medium"` \| `"high"` \| `"ultra"` | Updates `ShowDirector` / `TvPerfScaler` rendering profile (`"auto"` enables adaptive scaling; explicit tiers lock the profile) and emits `stateChanged`. |
| **`setFpsCap`** | `cap: number` | `0` (uncapped) \| `30` \| `60` (Web defaults to `60`; values normalized via `TvPerfScaler.normalize_fps_cap`). | Sets `TvPerfScaler.set_fps_cap(cap)` / `Engine.max_fps` live to pace CPU/WASM frame rate. |
| **`setEmbeddedMode`** | `embedded: boolean` | `true` \| `false` (**auto-enabled as `true` on Web** at startup) | When `true`, hides TV-only 10-foot UI (`PresentationHud`, `ScenePickerOverlay`, `QrOverlay`) and disables TV-only keyboard/gamepad shortcuts so React Studio owns all controls. Emits `stateChanged`. |
| **`setDriveMode`** | `mode: string` | `"auto"` \| `"simple"` \| `"expert"` (`"simple"` is default for standalone APK) | Switches `ShowDirector.drive_mode` between AI autopilot (`"auto"`), steer-only driving (`"simple"`), and PC expert driving (`"expert"`). Clears active drive input and emits `stateChanged`. |
| **`setDriveInput`** | `steer: number`, `throttle: number`, `brake: boolean`, `airPitch: number` | `steer` clamped to `[-1, 1]`, `throttle` clamped to `[0, 1]`, `brake` boolean, `airPitch` clamped to `[-1, 1]` | Hot-path input update writing directly into `ShowDirector`'s pre-allocated `ControlInputData` with zero allocations and without emitting `stateChanged`. |
| **`setPhysicsConfig`** | `physicsJson: string` | JSON string of `PhysicsConfig` (full or partial; uses single `clearTrack` and `simSpeed` `0.25..1.5`, sanitized via `SceneLoader`). | Updates the active resolved physics and live track/car/environment visuals (`visuals_changed`) without rebuilding the course or resetting the race. |
| **`setAutoVariety`** | `enabled: boolean` | `true` \| `false` | Updates `ShowDirector.set_auto_variety(enabled)` and emits `stateChanged`. |
| **`enterGarage`** | `carJson: string`, `viewJson?: string` | `carJson`: valid JSON `CarCustomization` / `CustomFleetSlot` object (using `emergencyGear`). `viewJson` (optional): JSON `GarageViewOptions`. | Tears down active race world nodes/audio, mounts `GarageShowroom` at `(0,0,0)` with dark glass (`#0F1B2E`), renders the single showcase car, and emits `stateChanged` (`inGarage: true`). |
| **`updateGarageCar`** | `carJson: string` | Valid JSON `CarCustomization` / `CustomFleetSlot` object. | While in Garage, swaps the showcase car mesh, paint/livery/cosmetic wheels/emergencyGear live without leaving the Showroom. Ignored outside Garage. |
| **`setGarageView`** | `viewJson: string` | JSON `GarageViewOptions` subset (`lightingMode`: `"day"` \| `"night"`, `cameraPreset`: `"three-quarter"` \| `"side"` \| `"top"` \| `"rear"`, `autoSpin`: `boolean`, `lightsActive`: `boolean`, `orbitYaw`: finite `number`, `orbitPitch`: `[0.14, 1.35]`, `zoomDist`: `[2.2, 6.8]`, `viewportBiasX`/`viewportBiasY`: `[-0.35, 0.35]`). | Updates showroom lighting, camera orbit/zoom/preset/framing bias, auto-spin, and emergency lightbar toggle on the hot path without rebuilding the car. Ignored outside Garage. |
| **`pulseGarageSiren`** | `emergencyGear?: string` | Optional `"police"` \| `"fire"` \| `"ambulance"` \| `"hazard"` \| `"none"` (defaults to active showcase car's `emergencyGear`). | Unlocks audio and triggers a short 2s matching siren test pulse inside the Garage. Ignored when `"none"`/`"hazard"` or outside Garage. |
| **`exitGarage`** | *(none)* | — | Tears down `GarageShowroom`, emits `stateChanged` (`inGarage: false`), and builds a fresh round from the active `Scene`. |
| **`nudgePack`** | `kind: string` | `"drop"` \| `"rail-kick"` \| `"speed-pulse"` | Applies a live Hop, rail Bump, or Boost impulse to active racers without restarting the round. |
| **`setCameraPointer`** | `orbitAngle: number`, `zoomOffset: number` | Finite numbers clamped to orbit `[-4π, 4π]` and zoom `[-12, 18]` | Hot-path custom-camera drag-orbit and scroll-zoom update passed into `CameraModes` without emitting `stateChanged`. |

### 2.3 `CustomCameraRig` Field Bounds (`setCustomCamera`)
Matching `$defs.CustomCameraRig` in [`scene.schema.json`](../tv-godot/assets/contracts/scene.schema.json):

| Field | Type | Allowed Values / Range | Default |
| :--- | :--- | :--- | :--- |
| `anchor` | `string` | `"pack"` \| `"lead-car"` \| `"player-car"` \| `"track-side"` | `"pack"` |
| `motion` | `string` | `"follow"` \| `"orbit"` \| `"pass-by"` | `"follow"` |
| `side` | `number` | `-18.0 .. 18.0` (meters) | `8.5` |
| `height` | `number` | `1.5 .. 24.0` (meters) | `7.5` |
| `back` | `number` | `-16.0 .. 24.0` (meters) | `6.5` |
| `fov` | `number` | `28.0 .. 78.0` (degrees) | `46.0` |
| `orbitSpeed` | `number` | `-2.0 .. 2.0` (rad/s) | `0.45` |
| `lookAhead` | `number` | `0.0 .. 18.0` (meters) | `3.0` |

---

## 3. Godot → React Events (`window.onPlayhouseGodotEvent`)

Godot emits lifecycle, state, telemetry, and round-completion events by invoking the global callback installed by the React bridge host:

```ts
export type PlayhouseGodotEventType =
  | 'ready'
  | 'stateChanged'
  | 'diagnostics'
  | 'hudTelemetry'
  | 'roundFinished';

declare global {
  interface Window {
    PlayhouseGodot?: PlayhouseGodotApi;
    onPlayhouseGodotEvent?: (type: PlayhouseGodotEventType, payloadJson: string) => void;
  }
}
```

Every invocation passes **`type`** (string event discriminator) and **`payloadJson`** (a valid JSON object string).

### 3.1 `ready`
Emitted **once** when Godot `main.gd` and `WebBridge` finish boot initialization and `window.PlayhouseGodot` is ready to receive calls.

```json
{
  "version": "5.0.0",
  "embedded": true,
  "renderer": "gl_compatibility",
  "activeSceneId": "builtin-tv-rainbow",
  "activeSceneName": "Rainbow Ocean Splash"
}
```

### 3.2 `stateChanged`
Emitted immediately after `ready` and whenever mirrored playback or presentation state changes.

```json
{
  "activeSceneId": "builtin-tv-rainbow",
  "activeSceneName": "Rainbow Ocean Splash",
  "stageId": "over-sea",
  "eventId": "race",
  "finaleId": "water-splash",
  "activeFinaleBinding": "native",
  "paused": false,
  "cameraMode": "tv",
  "lightingMode": "day",
  "sirenMode": "smart",
  "emergencyLightsEnabled": true,
  "simSpeed": 1.0,
  "muted": false,
  "soundPack": "plastic-toy",
  "qualityMode": "auto",
  "driveMode": "auto",
  "embedded": true,
  "inGarage": false
}
```

| Field | Type | Values / Range | Description |
| :--- | :--- | :--- | :--- |
| `activeSceneId` | `string` | Non-empty string | Active `Scene.id`. |
| `activeSceneName` | `string` | Non-empty string | Active `Scene.name`. |
| `stageId` | `string` | Catalog stage ID (default `"over-sea"`) | Active scene Stage ID. |
| `eventId` | `string` | Catalog event ID (`"race"` \| `"show"` \| `"circuit"` \| `"endless"` \| `"pursuit"`) | Active Event ID. |
| `finaleId` | `string` | Catalog finale ID (`"water-splash"` \| `"photoshoot-stop"` \| `"shelf-slot"` \| `"none"`) | Active Finale ID. |
| `activeFinaleBinding` | `string` | `"native"` \| `"adaptive"` \| `"none"` | Resolved binding between active `stageId` capabilities and `finaleId`. |
| `paused` | `boolean` | `true` \| `false` | Whether simulation stepping is paused. |
| `cameraMode` | `string` | `"auto"` \| `"tv"` \| `"chase"` \| `"front"` \| `"flyby"` \| `"hood"` \| `"custom"` | Active canonical camera mode. |
| `lightingMode` | `string` | `"day"` \| `"sunset"` \| `"night"` | Active lighting mode. |
| `sirenMode` | `string` | `"off"` \| `"smart"` \| `"continuous"` | Active siren mode. |
| `emergencyLightsEnabled` | `boolean` | `true` \| `false` | Whether emergency lightbars flash. |
| `simSpeed` | `number` | `0.25 .. 1.5` | Normalized playback speed multiplier (`1.0` = normal). |
| `muted` | `boolean` | `true` \| `false` | Whether `SoundEngine` is muted. |
| `soundPack` | `string` | Catalog sound pack ID | Active pre-baked sound pack identifier. |
| `qualityMode` | `string` | `"auto"` \| `"tv-low"` \| `"medium"` \| `"high"` \| `"ultra"` | Active graphics quality setting. |
| `driveMode` | `string` | `"auto"` \| `"simple"` \| `"expert"` | Active driving mode. |
| `embedded` | `boolean` | `true` \| `false` | Whether embedded Studio UI suppression is active. |
| `inGarage` | `boolean` | `true` \| `false` | Whether the 3D Garage Showroom scene is currently active. |

### 3.3 `diagnostics` (~2 Hz)
Emitted on a **~0.5 second interval (~2 Hz)** on Web:

```json
{
  "fps": 60,
  "drawCalls": 28,
  "triangles": 18420,
  "canvasWidth": 1280,
  "canvasHeight": 720,
  "simMs": 1.4,
  "visMs": 0.5,
  "substeps": 1,
  "gpuTier": "ultra",
  "cpuBudget": "web-light"
}
```

### 3.3.1 `hudTelemetry` (~4 Hz)
Emitted on a **~0.25 second interval (~4 Hz)** during active gameplay (skipped inside Garage Showroom) using pre-allocated dictionaries:

```json
{
  "hud": ["lap-counter", "group-status"],
  "eventId": "circuit",
  "lapCurrent": 2,
  "lapTotal": 3,
  "countdownSec": 0,
  "leaderScore": 0,
  "aliveCount": 6,
  "totalCount": 6,
  "groupStatus": {}
}
```

### 3.4 `roundFinished`
Emitted when a non-endless round finishes (`ShowDirector.round_finished`), carrying `RaceSnapshot` (`src/types/index.ts` / `SimTypes.RaceSnapshotData`):

```json
{
  "courseId": "proc-mixed-104729",
  "courseName": "Grand Ocean Drop",
  "playerRank": 1,
  "totalRacers": 6,
  "playerFinishTime": 28.42,
  "personalBestTime": 28.42,
  "isNewBest": true,
  "topSpeedKmh": 186,
  "peakGForce": 3.4,
  "standings": [
    {
      "id": "racer-0",
      "name": "Twin-Mill",
      "isPlayer": true,
      "paintHex": "#E87A3E",
      "finished": true,
      "finishTime": 28.42,
      "progress": 1.0,
      "topSpeedKmh": 186
    }
  ]
}
```

---

## 4. Lifecycle, Pre-Ready Queueing & Resilience Rules

### 4.1 Pre-Ready Command Queueing (React Host)
1. React installs `window.onPlayhouseGodotEvent` **before** starting the Godot engine loader.
2. Any command invoked on `GodotBridgeClient` before `ready` arrives MUST be buffered in a FIFO command queue (preserving exact invocation order, e.g., `setEmbeddedMode(true)` followed by `loadScene(...)` and `setMuted(...)`).
3. Once `ready` fires (and `window.PlayhouseGodot` is verified present), the React bridge drains and executes all queued commands sequentially in FIFO order, then transitions to direct passthrough calls.
4. On `dispose()` / unmount, the bridge clears pending queued commands and detaches listeners cleanly.

### 4.2 Pre-Ready Safety & Non-Web Targets (Godot)
- When `OS.has_feature("web")` is `false` (Android TV APK, desktop editor, or headless GDScript tests), `WebBridge` MUST **never** touch `JavaScriptBridge` unless an explicit test mock transport is injected; all bridge emissions become safe no-ops.

### 4.3 Invalid-Input Resilience (Both Sides)
- **Malformed JSON:** Invalid JSON strings passed to `loadScene(sceneJson)`, `setSceneCombo(comboJson)`, `setCustomCamera(rigJson)`, or `window.onPlayhouseGodotEvent(type, payloadJson)` MUST be caught/ignored safely without resetting active state or throwing.
- **Wrong types / non-finite numbers:** Ignore non-string modes, non-boolean flags, `NaN`, `Infinity`, or non-object JSON roots.
- **Out-of-range numbers:** Clamp `simSpeed` to `[0.25, 1.5]` and all `CustomCameraRig` / `PhysicsConfig` dimensions to `scene.schema.json` ranges.
- **Unknown enum strings:** Ignore unrecognized enum values or unknown `onPlayhouseGodotEvent` event types so additive extensions remain compatible.
