# Playhouse TV (Godot 4.4) Engineering & Maintainability Rules

This document defines the mandatory architecture, performance budget, and code-organization rules for all work inside `tv-godot/`. Every contributor must follow these conventions so the TV client stays modular, deterministic, headless-testable, and smoothly runnable at 60 FPS on Android TV hardware.

> **Project Knowledgebase:** Before designing vehicles/assets, modifying `CarMeshBuilder` / `car_paint.gdshader` / `MultiMesh` batching, importing external 3D models, adding chassis IDs, or previewing local Web exports, read [`../docs/project-knowledgebase.md`](../docs/project-knowledgebase.md).

---

## 1. Layered Architecture & Dependency Boundaries

Code under `tv-godot/src/` is organized into strict, single-responsibility layers:

| Layer | Path | Responsibility | Allowed Dependencies |
| :--- | :--- | :--- | :--- |
| **Core Types** | `src/core/types/` | Pure `RefCounted` domain data classes, enums, and preset/room schemas | None |
| **Core Math** | `src/core/math/` | Pure `RefCounted` 3D vector math, interpolation, deterministic PRNG | `core/types` |
| **Core Track** | `src/core/track/` | Track presets, spline/rail geometry, procedural generator, endless streamer | `core/types`, `core/math` |
| **Core Entities** | `src/core/entities/` | Vehicle/entity specs, presets, starting grid & standings | `core/types`, `core/math`, `core/track` |
| **Core Physics** | `src/core/physics/` | Headless simulation, driving controllers, collisions, water/air/track steps | `core/types`, `core/math`, `core/track`, `core/entities` |
| **Camera** | `src/camera/` | Pure `RefCounted` camera math & director smoothing (returns transforms/FOV; `main.gd` applies to `Camera3D`) | `core/types`, `core/math`, `core/track`, `core/physics` |
| **Rendering** | `src/rendering/` | Godot 3D nodes, shaders, `MultiMeshInstance3D`, `ArrayMesh` (`environment/`, `track/`, `models/`, `particles/`) | `core/*`, `camera`, Godot `Node3D`/`RenderingServer` |
| **Audio** | `src/audio/` | `SoundPackRegistry` pre-baked WAV banks, pooled native `AudioStreamPlayer` SFX & sirens | `core/types`, `core/math`, Godot Audio |
| **Cloud** | `src/cloud/` | Pure `HTTPRequest` REST client for Firebase Anonymous Auth & Firestore `remote_rooms` | `core/types`, Godot `HTTPRequest` |
| **App** | `src/app/` | `show_director.gd`, `preset_loader.gd`, pluggable `RunModeHandler` / `FinishHandler` registries | `core/*`, `camera`, `rendering`, `audio`, `cloud` |
| **UI** | `src/ui/` | 4K-crisp 10-foot presentation UI (Pause/Next, Preset Cards, QR overlay) | `core/types`, `app`, Godot `Control` |

### Hard Rules
- **`src/core/types/`, `src/core/math/`, `src/core/track/`, `src/core/entities/`, and `src/core/physics/` MUST be 100% pure `RefCounted` GDScript.** They must **NEVER** import, extend, or reference `Node`, `SceneTree`, `RenderingServer`, `PhysicsServer3D`, or `AudioServer`. All core simulation modules must run headlessly in `tests/run_tests.gd`.
- **`src/camera/` MUST be pure `RefCounted` GDScript.** It computes and returns camera transforms and FOV values; `main.gd` (or a thin scene controller) applies those values to `Camera3D`.
- **`src/ui/` MUST NEVER contain physics math** or directly mutate simulation state; dispatch user actions through `src/app/` and read sanitized snapshots/HUD models.

---

## 2. TV Performance Budget

Target hardware is Android TV (Amlogic / MediaTek / Tegra SoCs, 1080p–4K output):

- **Renderer:** Mobile Vulkan (`rendering/renderer/rendering_method = "mobile"`).
- **Draw Calls:** Keep scene draw calls **< 50 per frame**. Batch repeated props, fences, pillars, trees, and particles with `MultiMeshInstance3D` and combine static track geometry into `ArrayMesh` surfaces.
- **Anti-Aliasing & Resolution:** Use **4x in-tile MSAA** (`msaa_3d = 2`) with decoupled 4K-crisp UI (`canvas_items` stretch at 1920x1080 base) and dynamic 3D viewport resolution scaling (`Viewport.scaling_3d_scale`) when frame times approach budget.
- **Zero Per-Frame Allocations in Hot Loops:** Do **not** allocate new `Array`, `Dictionary`, or `RefCounted` objects inside `_physics_process`, `_process`, or core simulation `step()` loops. Reuse preallocated buffers, `Packed*Array` scratch storage, and value-type `Vector3` / `Basis` / `Transform3D` variables.

---

## 3. Pluggable Extension Seams & Code Discipline

- **No giant `if / elif / else` chains:** Dispatch extensible behavior through typed handler registries (`Dictionary` mapping string IDs to handler `Callable`s or `RefCounted` handler instances), with explicit guard clauses in individual handlers:
  - `EnvironmentProvider` — world/sky/lighting/water builders keyed by `locationId`.
  - `RunModeHandler` — simulation loop modes (e.g., standard race, endless, derby) keyed by `runMode`.
  - `FinishHandler` — post-finish / podium / auto-advance behavior keyed by `finishMode`.
  - Camera modes — dedicated per-mode `RefCounted` functions/handlers keyed by `cameraMode`.
- **Concrete-intent functions:** Keep every function focused on one job with shallow nesting and early returns.
- **Contract parity:** Keep `contracts/show-preset.schema.json`, `contracts/builtin-presets.json`, and `contracts/remote-protocol.md` as the source of truth for preset defaults, clamping, and Firestore REST payloads. Preserve unknown JSON fields for forward compatibility.

---

## 4. Build Pipelines & Required Verification

### Pipeline Selection
Before running Godot commands, detect the environment with `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`:

| Environment | Detection | Commands |
| :--- | :--- | :--- |
| **Local / GitHub Actions (Docker)** | `docker info` succeeds | `./docker/godot-android/run-tests.sh`, `./docker/godot-android/render-preview.sh`, `./docker/godot-android/build-web.sh`, `./docker/godot-android/build-apk.sh` |
| **No-Docker Linux Sandbox (e.g., Google AI Studio)** | `docker info` fails / unavailable | `./scripts/gis-godot.sh setup`, `./scripts/gis-godot.sh test`, `./scripts/gis-godot.sh build-web` |

**Zero-Clash Guardrails for `scripts/gis-godot.sh`:**
- Keep Godot `4.4.1-stable` binaries and templates strictly inside `/tmp` via `XDG_DATA_HOME=/tmp/godot-xdg` (never hardcode `/tmp` paths into `tv-godot/export_presets.cfg`, `tv-godot/project.godot`, or `docker/`).
- Never commit `public/godot/` or `tv-godot/.godot/`.

### Required Verification & Essential-Only Testing Policy
Before concluding any task in `tv-godot/`, run the headless test suite for your environment (`./docker/godot-android/run-tests.sh` or `./scripts/gis-godot.sh test`) and confirm it exits `0`.

Only create or update `tv-godot/tests/test_<module>.gd` (exposing `func run_tests(assert_fn: Callable) -> void`) when your change touches:
1. **Cross-Runtime Contracts & Serialization Boundaries** (`preset_loader.gd`, `web_bridge.gd`, Firestore typed-value serialization, or `contracts/` parity).
2. **Headless Simulation Invariants** (`src/core/physics/` or `src/core/track/` invariants where regressions cause silent simulation bugs).

**Skip unit testing** for UI/HUD/navigation, camera feel, manual driving feel, audio/WAV loaders, update checkers, performance budgets, and trivial math/entity getters.

> **Headless CLI Hang Safeguard:** Never invoke `godot --headless` ad-hoc without `--quit`, `--script`, `--import`, or `--export-release` and a `timeout` wrapper. Unsupported flags (such as `--install-android-build-template`) are ignored by Godot 4.4 and cause `main.tscn` to boot and run indefinitely. Use the wrapped scripts in `docker/godot-android/` or `scripts/gis-godot.sh`, which enforce `GODOT_TIMEOUT_SEC` bounds.

---

## 5. Non-Obvious Pitfalls & Lessons Learned

- **Always scan `gis-godot.sh test` output for `SCRIPT ERROR:` lines (not just exit code `0`):** In Godot 4.4 GDScript, a runtime error inside a test function (such as writing a nonexistent property on a `RefCounted` class) aborts the rest of that function without failing the runner's exit code if prior assertions passed. Treat any `SCRIPT ERROR` or `Parse Error` in test logs as a failure.
- **Always reset per-step finish outputs in `FinishRuntimeContext.clear_step_outputs()`:** Transient per-step flags (such as `camera_cue_active` and `camera_exclude_finished_racers`) must be cleared every step before early returns; otherwise a previous car's finish cue (especially in Show Mode) stays latched forever on the finish prop.
- **Gate finish camera handoff & Show Mode countdown on `FinishController.is_racer_finish_animation_done()`:** Measure distance to the closest still-racing car (`FINISH_PROXIMITY_KEEP_M`) or start `show_next_car_timer` only after the active finisher's animation/settle finishes. When returning to racing cameras, exclude settled finishers across **every** camera mode (including `custom` anchors and `water_blend`) so finished cars never hijack follow cameras.
- **Shape finish track geometry via `FinishController.get_endcap_spec()` & approach enclosed props from their open front:** Do not hardcode finish props at ocean `y = 0` or point Bezier control points behind `-target_fwd` (which clips through shelf dividers/backwalls). Use `get_endcap_spec()` to attach runways/kickers directly at the finish line and route enclosed-slot arcs through an open-air front portal (`KinematicArcHelper.evaluate_front_entry_slot_arc`).
- **Do not mutate `SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC`:** Legacy invariants in `tests/test_physics.gd` assert exact `11.0s` splashdown cap timing. To pace finish hold timers while trailing cars are still racing, scale `finish_hold_timer` accumulation inside `FinishController` subclasses instead.

