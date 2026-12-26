# Playhouse TV (Godot 4.4) Engineering Rules

`tv-godot/` is the single 3D engine for Linux PC Host, Android TV, and Web PWA.
Follow these conventions so the TV client stays modular,
deterministic, headless-testable, and smoothly runnable at 60 FPS
on Android TV hardware.

Project knowledgebase: [.instructions/Knowledgebase.md](../.instructions/Knowledgebase.md).
Read it before designing vehicles/assets, modifying
`CarMeshBuilder` / `car_paint.gdshader` / MultiMesh batching,
importing external 3D models, adding chassis IDs,
or previewing local Web exports.

## 1. Layered Architecture & Dependency Boundaries

Code under `tv-godot/src/` is organized into strict,
single-responsibility layers:

| Layer | Path | Responsibility | Allowed Deps |
|---|---|---|---|
| Core Types | `src/core/types/` | Pure `RefCounted` domain data<br>classes, enums, preset/room schemas | None |
| Core Math | `src/core/math/` | Pure `RefCounted` 3D vector math,<br>interpolation, deterministic PRNG | `core/types` |
| Core Track | `src/core/track/` | Track presets, spline/rail geometry,<br>procedural generator, endless streamer | `core/types`,<br>`core/math` |
| Core Entities | `src/core/entities/` | Vehicle/entity specs, presets,<br>starting grid & standings | `core/types`, `core/math`,<br>`core/track` |
| Core Physics | `src/core/physics/` | Headless simulation, driving controllers,<br>collisions, water/air/track steps | `core/types`, `core/math`,<br>`core/track`, `core/entities` |
| Core World | `src/core/world/` | Pure location spatial blueprints,<br>anchors, obstacles & finish pad slots | `core/types`, `core/math`,<br>`core/track` |
| Core Rules | `src/core/rules/` | Event rule sets, built-in rules,<br>and AI tactics | `core/types`, `core/math`,<br>`core/track`, `core/entities` |
| Core Finales | `src/core/finales/` | Headless finale controllers, registries,<br>and kinematic slot arcs | `core/types`, `core/math`,<br>`core/track`, `core/entities`,<br>`core/world` |
| Camera | `src/camera/` | Pure `RefCounted` camera math &<br>director smoothing (returns transforms/FOV;<br>`main.gd` applies to `Camera3D`) | `core/types`, `core/math`,<br>`core/track`, `core/physics` |
| Rendering | `src/rendering/` | Godot 3D nodes, shaders,<br>`MultiMeshInstance3D`, `ArrayMesh`<br>(`environment/`, `track/`, `models/`,<br>`particles/`, `finales/`, `garage/`) | `core/*`, `camera`,<br>Godot `Node3D` / `RenderingServer` |
| Audio | `src/audio/` | `SoundPackRegistry` pre-baked WAV banks,<br>pooled native `AudioStreamPlayer`<br>SFX & sirens | `core/types`, `core/math`,<br>Godot Audio |
| Cloud | `src/cloud/` | Pure `HTTPRequest` REST client for<br>Firebase Anonymous Auth &<br>Firestore `remote_rooms` | `core/types`,<br>Godot `HTTPRequest` |
| App | `src/app/` | `show_director.gd`, `scene_loader.gd`,<br>pluggable `EventRuleSet` /<br>`FinaleController` registries | `core/*`, `camera`,<br>`rendering`, `audio`, `cloud` |
| Web | `src/web/` | `JavaScriptBridge` adapter (`web_bridge.gd`),<br>`ws_bridge_server.gd` local WS bridge,<br>and web controller matching `contracts/web-bridge.md`<br>and `contracts/stream-protocol.md` | `core/types`, `app`,<br>Godot `JavaScriptBridge` / `WebSocketPeer` |
| Stream | `src/stream/` | Desktop `stream_host_controller.gd`<br>(async viewport capture, audio tap, HUD pill) | `core/types`, `app`,<br>Godot `RenderingDevice` / `AudioServer`,<br>optional `PlayhouseStreamServer` |
| Native GDExtension | `gdext/playhouse_stream/` | Desktop-only C++ FFmpeg H.264/Opus,<br>`libdatachannel` WebRTC, HTTP signaling,<br>mDNS/UDP discovery (optional; absent on Web/Android) | `godot-cpp 4.4`, FFmpeg, Opus,<br>`libdatachannel`, OpenSSL |
| UI | `src/ui/` | 4K-crisp 10-foot presentation UI<br>(Pause/Next, Preset Cards, QR overlay) | `core/types`, `app`,<br>Godot `Control` |

### Hard Rules

- `src/core/types/`, `src/core/math/`, `src/core/track/`,
  `src/core/entities/`, `src/core/physics/`, `src/core/world/`,
  `src/core/rules/`, and `src/core/finales/` MUST be
  100% pure `RefCounted` GDScript.
  - Never import, extend, or reference `Node`, `SceneTree`,
    `RenderingServer`, `PhysicsServer3D`, or `AudioServer`.
  - All core simulation modules must run headlessly in
    `tests/run_tests.gd`.
- `src/camera/` MUST be pure `RefCounted` GDScript.
  - Computes and returns camera transforms and FOV values.
  - `main.gd` (or a thin scene controller) applies those values
    to `Camera3D`.
- `src/ui/` MUST NEVER contain physics math or directly mutate
  simulation state.
  - Dispatch user actions through `src/app/`.
  - Read sanitized snapshots/HUD models.

## 2. TV Performance Budget

Target hardware: Android TV
(Amlogic / MediaTek / Tegra SoCs, 1080p–4K output).

- **Renderer:** Mobile Vulkan
  (`rendering/renderer/rendering_method = "mobile"`).
- **Draw Calls:** Keep scene draw calls < 50 per frame.
  - Batch repeated props, fences, pillars, trees, and particles
    with `MultiMeshInstance3D`.
  - Combine static track geometry into `ArrayMesh` surfaces.
- **Anti-Aliasing & Resolution:**
  - Default project MSAA off (`msaa_3d = 0`); let
    `RenderQualityProfile` enable `Viewport.MSAA_2X` on native desktop
    `high`/`balanced` tiers and keep `Viewport.MSAA_DISABLED`
    on mobile TV, WebGL2 `gl_compatibility`, and `performance`/`ultra-low` tiers.
  - Decouple 4K-crisp UI (`canvas_items` stretch at
    1920x1080 base).
  - Use dynamic 3D viewport resolution scaling
    (`Viewport.scaling_3d_scale`) when frame times approach budget.
- **Zero Per-Frame Allocations in Hot Loops:**
  - Do not allocate new `Array`, `Dictionary`, or `RefCounted`
    objects inside `_physics_process`, `_process`, or core
    simulation `step()` loops.
  - Reuse preallocated buffers, `Packed*Array` scratch storage,
    and value-type `Vector3` / `Basis` / `Transform3D` variables.

## 3. Pluggable Extension Seams & Code Discipline

- **No giant `if / elif / else` chains.**
  - Dispatch extensible behavior through typed handler registries
    (`Dictionary` mapping string IDs to handler `Callable`s or
    `RefCounted` handler instances), with explicit guard clauses
    in individual handlers:
    - `EnvironmentProvider` — world/sky/lighting/water builders
      keyed by `locationId`.
    - `RunModeHandler` — simulation loop modes
      (e.g., standard race, endless, derby) keyed by `runMode`.
    - `FinishHandler` — post-finish / podium / auto-advance
      behavior keyed by `finishMode`.
    - Camera modes — dedicated per-mode `RefCounted`
      functions/handlers keyed by `cameraMode`.
- **Concrete-intent functions:**
  - Keep every function focused on one job.
  - Shallow nesting with early returns.

## Build, Verification & Pitfalls

Pipeline selection, required test runs, headless CLI safety,
and testing policy live in [.instructions/Godot.md](../.instructions/Godot.md).

For finale/camera/Show Mode work, also read
[.instructions/Finale.md](../.instructions/Finale.md).

For `contracts/` parity and preserving unknown JSON fields, see
[.instructions/Layout.md](../.instructions/Layout.md).
