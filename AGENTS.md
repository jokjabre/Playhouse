# Repository Engineering & Maintainability Rules

This document defines the mandatory architecture and code-organization rules for all future work in this repository. Every agent and contributor must follow these conventions so the codebase stays modular, readable, and easy to extend (e.g., adding new driving controllers, swapping cars for marbles/bouncy balls, adding obstacles or track pieces, or introducing new camera modes).

## 1. Layered Architecture & Dependency Boundaries

Code is organized into strict, single-responsibility layers under `src/`:

| Layer | Path | Responsibility | Allowed Dependencies |
| :--- | :--- | :--- | :--- |
| **Types** | `src/types/` | Pure TypeScript domain interfaces and unions | None |
| **Math** | `src/math/` | Pure 3D vector math, interpolation, deterministic RNG | `types` |
| **Track** | `src/track/` | Track presets, spline/rail geometry, procedural generator, endless streamer | `types`, `math` |
| **Entities** | `src/entities/` | Vehicle/entity presets, stats/specs, starting grid & standings | `types`, `math`, `track` |
| **Physics** | `src/physics/` | Headless simulation, driving controllers, collisions, water/air/track steps | `types`, `math`, `track`, `entities` |
| **Camera** | `src/camera/` | Camera director smoothing & dedicated per-mode camera handlers | `types`, `math`, `track`, `physics`, `three` |
| **Rendering** | `src/rendering/` | Three.js scene, environment, 3D models, track mesh, particles, input, race flow | `types`, `math`, `track`, `entities`, `physics`, `camera`, `storage`, `audio`, `ui/navigation`, `three` |
| **Audio** | `src/audio/` | Web Audio synthesizer | None |
| **Storage** | `src/storage/` | Built-in presets, config sanitization/JSON IO, `localStorage` persistence | `types`, `track`, `entities`, `physics` |
| **Cloud** | `src/cloud/` | Firebase Firestore community presets & TV remote channel | `types`, `storage`, `firebase` |
| **UI** | `src/ui/` | React overlays (`hud/`, `menus/`, `garage/`, `controls/`, `navigation/`, `community/`, `remote/`) | `types`, `track`, `entities`, `physics`, `storage`, `cloud`, `react` |

### Hard Rules
- **`types/`, `math/`, `track/`, `entities/`, `physics/`, and `cloud/` must NEVER import `three` or `react`.** Simulation, track generation, and cloud layers must remain 100% headless and testable in Node (`npm test`).
- **UI components (`src/ui/`) must NEVER import `three` or contain simulation/physics math.**

## 2. Function & File Discipline

- **Concrete-intent functions:** Every function must do one clear job with shallow nesting and early returns. Split long functions into named helpers so a human can read the top-level flow like an outline.
- **No giant `if / else if / else` chains:** Dispatch mode-specific behavior through dedicated functions, each starting with an explicit guard clause (e.g. `if (ctx.cameraMode !== 'tv') return;`), or a typed handler map. See `src/camera/modes.ts` (`applyTvCamera`, `applyBroadcastCamera`, `applyChaseCamera`, `applyHoodCamera`, `applyOrbitCamera`) as the reference pattern.
- **No monolithic files:** Keep files focused and split sub-features into dedicated modules before a file grows unwieldy (e.g., `src/rendering/RaceViewport.tsx` delegates input, particles, race flow, garage pedestal, track mesh, and camera updates to dedicated modules).
- **Zero per-frame allocations in hot loops:** Reuse module-level scratch vectors/matrices in `src/camera/modes.ts` and `src/rendering/` rather than allocating `new THREE.Vector3()` every frame.

## 3. How to Extend the Simulation

- **New camera mode:** Add the mode ID to `CameraMode` in `src/types/index.ts`, implement a dedicated `apply<Name>Camera(ctx, pose, shared)` function with an early guard clause in `src/camera/modes.ts`, and invoke it from `updateCamera`.
- **New driving controller (AI or manual):** Implement in `src/physics/driver.ts` (or a new controller module under `src/physics/`) returning `ControlInput`.
- **New entity type (e.g., marbles, bouncy balls):** Add entity spec/preset builders in `src/entities/`, physics behavior in `src/physics/`, and a corresponding 3D mesh builder in `src/rendering/models/`.
- **New track pieces or obstacles:** Define segment types and geometry in `src/track/geometry.ts`, procedural placement in `src/track/generator.ts` / `src/track/endlessStream.ts`, and Three.js mesh generation in `src/rendering/track/`.

## 4. Monorepo Layout & Cross-Runtime Boundaries

In addition to the root PC/Mobile PWA (`src/`), this repository contains three companion directories:

| Directory | Purpose | Rules |
| :--- | :--- | :--- |
| **`contracts/`** | Shared JSON Schema (`show-preset.schema.json`), canonical `builtin-presets.json`, and serverless Firestore remote protocol (`remote-protocol.md`). | Both runtimes MUST stay aligned with `contracts/`. Keep `src/storage/showPresets.ts` in 1-to-1 parity with `contracts/builtin-presets.json`. |
| **`tv-godot/`** | Native Godot 4 (Mobile Vulkan) Android TV presentation appliance. | Governed by its own **`tv-godot/AGENTS.md`**. Never mix GDScript or Godot assets into `src/`. |
| **`docker/godot-android/`** | Zero-host-install Docker harness for headless Godot tests, preview rendering, and Android APK builds. | Used only for `tv-godot/` verification and CI; root PWA tasks must not depend on Docker. |

## 5. Required Verification

Before concluding any task, run and verify all three checks pass:
```bash
npm run lint
npm test
npm run build
```
