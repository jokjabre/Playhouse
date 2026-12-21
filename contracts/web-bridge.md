# Playhouse Web Bridge Contract (`window.PlayhouseGodot` ↔ `window.onPlayhouseGodotEvent`)

This document defines the runtime JavaScript ↔ GDScript (`JavaScriptBridge`) contract shared between:
- **React Web Studio Host (`src/godot/`):** `godotBridge.ts` and `GodotViewport.tsx` running inside the root PWA
- **Godot 4.4 Web/WASM Engine (`tv-godot/`):** `src/web/web_bridge.gd` and `src/main.gd` exported via the single-threaded Web template

Together with [`show-preset.schema.json`](./show-preset.schema.json) and [`remote-protocol.md`](./remote-protocol.md), this contract enables **One Render Engine ("Godot Everywhere")**: a single `tv-godot/` codebase powers both Android TV (Mobile Vulkan APK) and the PC/Mobile Web Studio (WebGL2 `<canvas>`).

---

## 1. Runtime Architecture & Hosting Requirements

```text
┌──────────────────────────────────────────────────────────────────────┐
│                     Root React PWA (src/)                            │
│  App.tsx · QuickDrawer · StudioDrawer · RecorderBar (MediaRecorder)  │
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
- The engine renders using **`gl_compatibility` (WebGL2)** into a host-mounted `<canvas>` element (`html/canvas_resize_policy=2` / host-managed responsive sizing, preserving `preserveDrawingBuffer` or frame capture compatibility for `MediaRecorder`).
- **No cross-origin isolation headers required:** Because `SharedArrayBuffer` / pthreads are disabled, static hosts such as **GitHub Pages**, Vite `dev`/`preview`, and third-party Firebase/CDN assets work **without** `Cross-Origin-Opener-Policy` (`COOP`) or `Cross-Origin-Embedder-Policy` (`COEP`) HTTP headers.
- Generated Web engine artifacts live in `public/godot/` (gitignored; produced by `./docker/godot-android/build-web.sh` or CI):
  - `playhouse.html`
  - `playhouse.js`
  - `playhouse.wasm`
  - `playhouse.pck`

### 1.2 Phone Remote (`/?remote=CODE`) Exclusion (Mandatory)
- When the PWA opens in Phone Remote controller mode (`/?remote=<CODE>`), the app renders **only** the lightweight React/Firestore `RemoteControllerView`.
- **Hard Rule:** `/?remote=CODE` sessions **MUST NEVER** fetch `playhouse.js`, download `playhouse.wasm` / `playhouse.pck`, mount `GodotViewport`, or initialize `window.PlayhouseGodot`.

---

## 2. React → Godot Commands (`window.PlayhouseGodot`)

When running on Web (`OS.has_feature("web")`), Godot registers a global JavaScript object at `window.PlayhouseGodot` during `WebBridge` initialization.

### 2.1 TypeScript Interface

```ts
export interface PlayhouseGodotApi {
  loadPreset(presetJson: string): void;
  setSceneCombo(comboJson: string): void;
  setPaused(paused: boolean): void;
  nextShow(): void;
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
  setEmbeddedMode(embedded: boolean): void;
  setDriveMode(mode: string): void;
  setDriveInput(steer: number, throttle: number, brake: boolean, airPitch: number): void;
  setPhysicsConfig(physicsJson: string): void;
  setAutoVariety(enabled: boolean): void;
  enterGarage(carJson: string, viewJson?: string): void;
  updateGarageCar(carJson: string): void;
  setGarageView(viewJson: string): void;
  pulseGarageSiren(sirenKind?: string): void;
  exitGarage(): void;
  nudgePack(kind: string): void;
  setCameraPointer(orbitAngle: number, zoomOffset: number): void;
}
```

### 2.2 Method Specifications & Sanitization Rules

| Method | Parameters | Valid Values / Constraints | Godot Behavior |
| :--- | :--- | :--- | :--- |
| **`loadPreset`** | `presetJson: string` | JSON string of either a raw `ShowPreset` object (per `show-preset.schema.json`) or a wrapped export envelope `{ "app": "playhouse-show", "version": 1, "preset": ShowPreset }`. | Parses JSON via `PresetLoader.parse_preset_json`, clamps/sanitizes all known fields, preserves unknown extension fields, applies to `ShowDirector.load_preset(...)`, and emits `stateChanged`. |
| **`setSceneCombo`** | `comboJson: string` | JSON string containing any non-empty subset of `{ locationId?, raceTypeId?, finishTypeId?, ruleConfig?, finishConfig? }`. | Atomically updates the active preset's scene composition axes on `ShowDirector.set_scene_combo(...)` (syncing legacy `startMode`), performs a single round rebuild, and emits `stateChanged`. |
| **`setPaused`** | `paused: boolean` | `true` \| `false` | Calls `ShowDirector.pause()` when `true` or `ShowDirector.resume()` when `false`; emits `stateChanged`. |
| **`nextShow`** | *(none)* | — | Advances to the next preset in the catalog (`ShowDirector.next_show()`, respecting `autoVariety`); emits `stateChanged`. |
| **`shuffleTrack`** | *(none)* | — | Clears `lockedSeed` and generates a fresh procedural track (`ShowDirector.shuffle_track()`); emits `stateChanged`. |
| **`setCameraMode`** | `mode: string` | Canonical: `"auto"` \| `"tv"` \| `"chase"` \| `"front"` \| `"flyby"` \| `"hood"` \| `"custom"`. Legacy aliases migrated automatically (see §2.3). | Migrates legacy names if needed, updates `ShowDirector.set_camera_mode(...)` (and `customCamera` when migrating `"spin"`/`"orbit"`), and emits `stateChanged`. |
| **`setCustomCamera`** | `rigJson: string` | JSON string of `CustomCameraRig` (full or partial; clamped to `show-preset.schema.json` ranges, see §2.4). | Merges sanitized rig fields into `active_preset.custom_camera` (with active values as fallback for omitted keys), activates cleanly when `cameraMode == "custom"`, and emits `stateChanged`. |
| **`setLightingMode`** | `mode: string` | `"day"` \| `"sunset"` \| `"night"` | Updates `ShowDirector.set_lighting_mode(mode)` (sky, sun, ocean, and vehicle lights) and emits `stateChanged`. |
| **`setSirenMode`** | `mode: string`, `lightsEnabled?: boolean` | `mode`: `"off"` \| `"smart"` \| `"continuous"`. `lightsEnabled`: optional `boolean` (omit / `undefined` / `null` to keep current lightbar setting). | Calls `ShowDirector.set_siren_mode(mode, lightsEnabled)` and emits `stateChanged`. |
| **`pulseSiren`** | *(none)* | — | Triggers a short emergency siren & lightbar flash burst (`ShowDirector.pulse_siren()`). |
| **`setSimSpeed`** | `speed: number` | Finite number clamped to **`[0.35, 1.4]`**. | Updates `ShowDirector.set_sim_speed(clamped)` (`active_preset.sim_speed` and `physics.sim_speed`) and emits `stateChanged`. |
| **`setMuted`** | `muted: boolean` | `true` \| `false` | Sets `SoundEngine` mute state (`SoundEngine.set_muted(muted)`) and emits `stateChanged`. |
| **`setSoundPack`** | `packId: string` | `"plastic-toy"` \| `"diecast-metal"` \| `"real-cars"` | Switches the pre-baked WAV bank via `ShowDirector.set_sound_pack(packId)` / `SoundEngine.set_sound_pack(...)` live without rebuilding the track, and emits `stateChanged`. |
| **`loadWavClip`** | `packId: string`, `clipKey: string`, `base64Wav: string` | Valid `packId`, clip key in `SoundPackRegistry.ALL_CLIP_KEYS`, base64-encoded PCM RIFF/WAVE bytes | Decodes the WAV clip via `AudioStreamWAV.load_from_buffer` and swaps it live in `SoundPackRegistry` / `SoundEngine` without rebuilding the track. Used for dev hot-swap and runtime overrides. |
| **`setQualityMode`** | `quality: string` | `"auto"` \| `"tv-low"` \| `"medium"` \| `"high"` | Updates `ShowDirector` / `TvPerfScaler` rendering profile (`"auto"` enables adaptive scaling; explicit tiers lock the profile) and emits `stateChanged`. |
| **`setEmbeddedMode`** | `embedded: boolean` | `true` \| `false` (**auto-enabled as `true` on Web** at startup) | When `true`, hides TV-only 10-foot UI (`PresentationHud`, `PresetPickerOverlay`, `QrOverlay`) and disables TV-only keyboard/gamepad shortcuts (`tv_pause`, `tv_next`, `tv_presets`, `tv_qr`, D-pad HUD wake, double-back exit hint) so React Studio owns all controls. Emits `stateChanged`. |
| **`setDriveMode`** | `mode: string` | `"auto"` \| `"simple"` \| `"expert"` (`"simple"` is default for standalone APK) | Switches `ShowDirector.drive_mode` between AI autopilot (`"auto"`), steer-only driving (`"simple"`, auto-regulated speed, no tucking, no auto-steer to middle), and PC expert driving (`"expert"`, auto-regulated pack speed + Shift boost + Space brake, manual steering/mid-air yaw rotation, manual mid-air pitch via `airPitch`, and no auto-steer or auto-leveling). Clears active drive input and emits `stateChanged`. |
| **`setDriveInput`** | `steer: number`, `throttle: number`, `brake: boolean`, `airPitch: number` | `steer` clamped to `[-1, 1]`, `throttle` clamped to `[0, 1]`, `brake` boolean, `airPitch` clamped to `[-1, 1]` | Hot-path input update writing directly into `ShowDirector`'s pre-allocated `ControlInputData` with zero allocations and without emitting `stateChanged`. In `"simple"` mode only `steer` is applied; in `"expert"` mode `steer` (track steering / mid-air yaw), `throttle` (Shift boost), `brake` (Space brake), and `airPitch` (mid-air nose pitch) are applied. |
| **`setPhysicsConfig`** | `physicsJson: string` | JSON string of `PhysicsConfig` (full or partial; sanitized via `PresetLoader._sanitize_physics`) | Updates `active_preset.physics` and live track/car/environment visuals (`visuals_changed`) without rebuilding the course or resetting the race. |
| **`setAutoVariety`** | `enabled: boolean` | `true` \| `false` | Updates `ShowDirector.set_auto_variety(enabled)` and emits `stateChanged`. |
| **`enterGarage`** | `carJson: string`, `viewJson?: string` | `carJson`: valid JSON `CarCustomization` object. `viewJson` (optional): JSON `GarageViewOptions` (`lightingMode`, `cameraPreset`, `autoSpin`, `lightsActive`, `orbitYaw`, `orbitPitch`, `zoomDist`, `viewportBiasX`, `viewportBiasY`). | Completely abandons the active race, tears down all race world nodes/audio, mounts `GarageShowroom` at `(0,0,0)` with exact RGB window tint, renders the single showcase car, and emits `stateChanged` (`inGarage: true`). |
| **`updateGarageCar`** | `carJson: string` | Valid JSON `CarCustomization` object | While in Garage, swaps the showcase car mesh, paint/livery/wheels/lightbar, and exact window tint live without leaving the Showroom. Ignored outside Garage. |
| **`setGarageView`** | `viewJson: string` | JSON `GarageViewOptions` subset (`lightingMode`: `"day"` \| `"night"`, `cameraPreset`: `"three-quarter"` \| `"side"` \| `"top"` \| `"rear"`, `autoSpin`: `boolean`, `lightsActive`: `boolean`, `orbitYaw`: finite `number`, `orbitPitch`: clamped `[0.14, 1.35]`, `zoomDist`: clamped `[2.2, 6.8]`, `viewportBiasX`/`viewportBiasY`: clamped `[-0.35, 0.35]`) | Updates showroom lighting, camera orbit/zoom/preset/framing bias, auto-spin, and emergency lightbar toggle on the hot path without rebuilding the car. Ignored outside Garage. |
| **`pulseGarageSiren`** | `sirenKind?: string` | Optional `"police"` \| `"fire"` \| `"ambulance"` \| `"none"` (defaults to active showcase car's `sirenKind`) | Unlocks audio and triggers a short 2s emergency siren test pulse inside the Garage. Ignored when `"none"` or outside Garage. |
| **`exitGarage`** | *(none)* | — | Tears down `GarageShowroom`, restores per-car LUT window tinting, emits `stateChanged` (`inGarage: false`), and builds a brand-new race from the active `ShowPreset`. |
| **`nudgePack`** | `kind: string` | `"drop"` \| `"rail-kick"` \| `"speed-pulse"` | Applies a live Hop, rail Bump, or Boost impulse to active racers with accompanying sound/boost particles without restarting the round. |
| **`setCameraPointer`** | `orbitAngle: number`, `zoomOffset: number` | Finite numbers clamped to orbit `[-4π, 4π]` and zoom `[-12, 18]` | Hot-path custom-camera drag-orbit and scroll-zoom update passed into `CameraModes` without emitting `stateChanged`. |

### 2.3 Legacy `cameraMode` Migration Rules
Both React and Godot MUST migrate legacy v1 camera names deterministically on `loadPreset` and `setCameraMode`:

| Legacy Input | Canonical `cameraMode` | Accompanying `customCamera` Patch |
| :--- | :--- | :--- |
| `"action"` | `"auto"` | *(none)* |
| `"broadcast"` | `"tv"` | *(none)* |
| `"spin"` | `"custom"` | `{ motion: "orbit", orbitSpeed: 0.45 }` |
| `"orbit"` | `"custom"` | `{ motion: "orbit", orbitSpeed: 0.0 }` |

### 2.4 `CustomCameraRig` Field Bounds (`setCustomCamera`)
Matching `$defs.CustomCameraRig` in [`show-preset.schema.json`](./show-preset.schema.json):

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

Every invocation passes **`type`** (string event discriminator) and **`payloadJson`** (a valid JSON object string). Passing serialized JSON avoids cross-runtime JS proxy object retention issues across Godot's `JavaScriptBridge`.

### 3.1 `ready`
Emitted **once** when Godot `main.gd` and `WebBridge` finish boot initialization and `window.PlayhouseGodot` is ready to receive calls.

```json
{
  "version": "1.0.0",
  "embedded": true,
  "renderer": "gl_compatibility",
  "activePresetId": "builtin-tv-rainbow",
  "activePresetName": "Rainbow Ocean Splash"
}
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `version` | `string` | Engine / bridge contract version identifier (e.g. `"1.0.0"`). |
| `embedded` | `boolean` | Initial embedded Studio mode flag (`true` on Web by default). |
| `renderer` | `string` | Active Godot rendering method (e.g. `"gl_compatibility"` on WebGL2, `"mobile"` on Vulkan). |
| `activePresetId` | `string` | ID of the initial loaded `ShowPreset`. |
| `activePresetName` | `string` | Display name of the initial loaded `ShowPreset`. |

### 3.2 `stateChanged`
Emitted immediately after `ready` and whenever mirrored playback or presentation state changes (via `window.PlayhouseGodot` calls, preset changes, auto-variety transitions, or remote commands).

```json
{
  "activePresetId": "builtin-tv-rainbow",
  "activePresetName": "Rainbow Ocean Splash",
  "locationId": "over-sea",
  "raceTypeId": "race",
  "finishTypeId": "water-splash",
  "activeFinishBinding": "native",
  "paused": false,
  "cameraMode": "tv",
  "lightingMode": "day",
  "sirenMode": "smart",
  "emergencyLightsEnabled": true,
  "simSpeed": 0.78,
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
| `activePresetId` | `string` | Non-empty string | Active `ShowPreset.id`. |
| `activePresetName` | `string` | Non-empty string | Active `ShowPreset.name`. |
| `locationId` | `string` | Catalog stage ID (default `"over-sea"`) | Active scene stage ID. |
| `raceTypeId` | `string` | Catalog event ID (`"race"` \| `"show"` \| `"circuit"` \| `"endless"`) | Active event rule type ID. |
| `finishTypeId` | `string` | Catalog finish ID (`"water-splash"` \| `"photoshoot-stop"` \| `"shelf-slot"` \| `"none"`) | Active finish type ID. |
| `activeFinishBinding` | `string` | `"native"` \| `"adaptive"` \| `"none"` | Resolved binding between active `locationId` capabilities and `finishTypeId` (`"native"` when stage natively supports it, `"adaptive"` when using an adaptive finish rig, `"none"` when finish is `"none"`). |
| `paused` | `boolean` | `true` \| `false` | Whether simulation stepping is paused. |
| `cameraMode` | `string` | `"auto"` \| `"tv"` \| `"chase"` \| `"front"` \| `"flyby"` \| `"hood"` \| `"custom"` | Active canonical camera mode. |
| `lightingMode` | `string` | `"day"` \| `"sunset"` \| `"night"` | Active lighting preset. |
| `sirenMode` | `string` | `"off"` \| `"smart"` \| `"continuous"` | Active siren mode. |
| `emergencyLightsEnabled` | `boolean` | `true` \| `false` | Whether emergency lightbars flash. |
| `simSpeed` | `number` | `0.35 .. 1.4` | Active simulation speed multiplier. |
| `muted` | `boolean` | `true` \| `false` | Whether `SoundEngine` is muted. |
| `soundPack` | `string` | `"plastic-toy"` \| `"diecast-metal"` \| `"real-cars"` | Active pre-baked sound pack identifier. |
| `qualityMode` | `string` | `"auto"` \| `"tv-low"` \| `"medium"` \| `"high"` | Active graphics quality setting. |
| `driveMode` | `string` | `"auto"` \| `"simple"` \| `"expert"` | Active driving mode (`"simple"` default on APK, `"auto"` default on Web Studio). |
| `embedded` | `boolean` | `true` \| `false` | Whether embedded Studio UI suppression is active. |
| `inGarage` | `boolean` | `true` \| `false` | Whether the 3D Garage Showroom scene is currently active (race torn down). |

### 3.3 `diagnostics` (~2 Hz)
Emitted on a **~0.5 second interval (~2 Hz)** while running on Web so the React Studio HUD / debug overlay can display real-time frame and geometry telemetry without per-frame bridge overhead.

```json
{
  "fps": 60,
  "drawCalls": 28,
  "triangles": 18420,
  "canvasWidth": 1280,
  "canvasHeight": 720
}
```

| Field | Type | Description |
| :--- | :--- | :--- |
| `fps` | `number` | Smoothed frames per second (`Engine.get_frames_per_second()`). |
| `drawCalls` | `number` | Integer frame draw calls (`RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)`). |
| `triangles` | `number` | Integer primitives/triangles rendered in frame (`RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)`). |
| `canvasWidth` | `number` | Current Godot viewport/canvas pixel width. |
| `canvasHeight` | `number` | Current Godot viewport/canvas pixel height. |

### 3.3.1 `hudTelemetry` (~4 Hz)
Emitted on a **~0.25 second interval (~4 Hz)** during active gameplay (skipped inside Garage Showroom) using pre-allocated dictionaries on Godot so React Studio can render event HUD cues (`lap-counter`, `countdown`, `score-feed`, `group-status`) without per-frame allocations.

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
Emitted when a non-endless round finishes (`ShowDirector.round_finished`), carrying the exact `RaceSnapshot` schema (`src/types/index.ts` / `SimTypes.RaceSnapshotData`):

```json
{
  "courseId": "proc-anything-104729",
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
      "name": "Twin Mill",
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

| Field | Type | Description |
| :--- | :--- | :--- |
| `courseId` | `string` | Completed course identifier. |
| `courseName` | `string` | Human-readable course title. |
| `playerRank` | `number` | 1-based rank of the player/spotlight car. |
| `totalRacers` | `number` | Total cars on the starting grid (`1..16`). |
| `playerFinishTime` | `number` | Finish elapsed time in seconds. |
| `personalBestTime` | `number \| null` | Best recorded finish time, or `null` if untracked by Godot (React host may merge local personal-best persistence). |
| `isNewBest` | `boolean` | Whether this run set a new personal best. |
| `topSpeedKmh` | `number` | Scale km/h top speed reached by the player/spotlight car. |
| `peakGForce` | `number` | Peak G-force experienced during the run. |
| `scoringMode` | `string?` | Optional active event scoring mode (`"race-order"`, `"survival"`, `"points"`, etc.). |
| `standings` | `Array<StandingEntry>` | Ordered standings list containing `id`, `name`, `isPlayer`, `paintHex`, `finished`, `finishTime`, `progress` (`0..1`), `topSpeedKmh`, plus optional `score`, `eliminated`, `teamId`, and `finishReason`. |

---

## 4. Lifecycle, Pre-Ready Queueing & Resilience Rules

### 4.1 Pre-Ready Command Queueing (React Host)
Because Godot WASM (`playhouse.wasm` + `playhouse.pck`) downloads and boots asynchronously after `<canvas>` mount:
1. React installs `window.onPlayhouseGodotEvent` **before** starting the Godot engine loader.
2. Any command invoked on `GodotBridgeClient` before `ready` arrives MUST be buffered in a FIFO command queue (preserving exact invocation order, e.g., `setEmbeddedMode(true)` followed by `loadPreset(...)` and `setMuted(...)`).
3. Once `ready` fires (and `window.PlayhouseGodot` is verified present), the React bridge drains and executes all queued commands sequentially in FIFO order, then transitions to direct passthrough calls.
4. On `dispose()` / unmount, the bridge clears pending queued commands and detaches listeners cleanly without throwing if WASM shut down mid-boot.

### 4.2 Pre-Ready Safety & Non-Web Targets (Godot)
- When `OS.has_feature("web")` is `false` (Android TV APK, desktop editor, or headless GDScript tests), `WebBridge` MUST **never** touch `JavaScriptBridge` unless an explicit test mock transport is injected; all bridge emissions become safe no-ops.
- When `OS.has_feature("web")` is `true`, if `window.onPlayhouseGodotEvent` is not yet registered at emission time, `WebBridge` logs once or skips safely without raising script errors.

### 4.3 Invalid-Input Resilience (Both Sides)
Receivers on **both** sides of the bridge MUST treat external inputs as untrusted and never crash or corrupt active simulation state:
- **Malformed JSON:** Invalid JSON strings passed to `loadPreset(presetJson)`, `setCustomCamera(rigJson)`, or `window.onPlayhouseGodotEvent(type, payloadJson)` MUST be caught/ignored safely without resetting the current preset or throwing an uncaught exception.
- **Wrong types / non-finite numbers:** Ignore non-string modes, non-boolean flags, `NaN`, `Infinity`, or non-object JSON roots.
- **Out-of-range numbers:** Clamp `simSpeed` to `[0.35, 1.4]` and all `CustomCameraRig` dimensions to `show-preset.schema.json` ranges.
- **Unknown enum strings:** Ignore unrecognized `lightingMode`, `sirenMode`, `cameraMode` (after checking legacy camera aliases), or unknown `onPlayhouseGodotEvent` event `type` discriminators so future additive extensions remain backwards-compatible.
- **Null / missing `PlayhouseGodot`:** If `window.PlayhouseGodot` is missing when React attempts a flush (e.g., torn-down iframe/canvas or failed engine boot), degrade cleanly without throwing.
