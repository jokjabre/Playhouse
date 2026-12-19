# Repository Engineering & Maintainability Rules

This document defines the mandatory architecture and code-organization rules for all future work in this repository under the unified **One Render Engine ("Godot Everywhere")** architecture. **`tv-godot/` (Godot 4.4)** is the single 3D simulation, track, vehicle, audio, and rendering engine for both **Android TV** (Native Mobile Vulkan APK) and the **PC/Mobile Web Studio PWA** (Single-threaded WebAssembly + WebGL2 `<canvas>` via `src/godot/`).

## 1. Layered Architecture & Dependency Boundaries

Code in the root React PWA (`src/`) is organized into strict, single-responsibility layers:

| Layer | Path | Responsibility | Allowed Dependencies |
| :--- | :--- | :--- | :--- |
| **Types** | `src/types/` | Pure TypeScript domain interfaces and unions | None |
| **Entities** | `src/entities/` | Vehicle/fleet preset metadata, car customization specs & palettes | `types` |
| **Storage** | `src/storage/` | Built-in show/physics/course presets, config sanitization/JSON IO, `localStorage` persistence | `types`, `entities` |
| **Cloud** | `src/cloud/` | Firebase Firestore community presets & TV remote channel | `types`, `storage`, `firebase` |
| **Viewport Utilities** | `src/rendering/` | Pure Web viewport helpers: `recorder/` (`MediaRecorder`), `framingController.ts`, `inputController.ts`, `varietyDirector.ts`, `graphicsProfile.ts` | `types`, `storage`, `ui/navigation` |
| **Godot Web Host** | `src/godot/` | Typed JS ↔ Godot bridge (`godotBridge.ts`, `godotWasmLoader.ts`) and `<canvas>` host (`GodotViewport.tsx`) | `types`, `rendering`, `react` (`GodotViewport.tsx` only) |
| **UI** | `src/ui/` | React overlays (`hud/`, `menus/`, `studio/`, `garage/`, `controls/`, `navigation/`, `community/`, `remote/`) | `types`, `entities`, `storage`, `cloud`, `rendering` (types/helpers), `react` |

### Hard Rules
- **Zero Three.js anywhere in `src/`:** Do not add `three` or duplicate 3D rendering/physics simulation in TypeScript. All 3D worlds, vehicles, tracks, physics, cameras, and sound effects live in **`tv-godot/`**.
- **`types/`, `entities/`, `storage/`, `cloud/`, and `src/godot/godotBridge.ts` must NEVER import `react`.** Domain data, bridge contracts, and cloud logic must remain 100% headless and testable in Node (`npm test`).
- **Phone Remote (`/?remote=CODE`) Exclusion:** `RemoteControllerView` and the `/?remote=` route must NEVER import `GodotViewport`, load `playhouse.js`, or download any Godot WebAssembly/PCK assets.
- **UI components (`src/ui/`) must stay presentation-only** and communicate with the 3D engine exclusively through `src/App.tsx` → `src/godot/GodotViewport.tsx` → `window.PlayhouseGodot`.

## 2. Function & File Discipline

- **Concrete-intent functions:** Every function must do one clear job with shallow nesting and early returns. Split long functions into named helpers so a human can read the top-level flow like an outline.
- **No giant `if / else if / else` chains:** Dispatch mode-specific behavior through dedicated functions with explicit guard clauses or typed handler maps.
- **No monolithic files:** Keep files focused and split sub-features into dedicated modules before a file grows unwieldy.
- **Keep `godotBridge.ts` queue-safe and fault-tolerant:** Buffer commands before `ready` in FIFO order, handle malformed JSON safely, and report explicit load/error states when `public/godot/playhouse.js` is absent.

## 3. How to Extend Playhouse

- **Consult [`docs/project-knowledgebase.md`](docs/project-knowledgebase.md) BEFORE making changes** whenever a task involves:
  - Choosing a design path for new vehicles, 3D assets, or visual/rendering features.
  - Working with the Godot 4.4 engine (`tv-godot/`), shaders (`car_paint.gdshader`), `MultiMesh` batching, or external `.glb`/3D model imports.
  - Adding or modifying a vehicle chassis or cross-runtime contract fields across `tv-godot/`, `contracts/`, and `src/`.
  - Exporting, previewing, or verifying local Godot Web builds (`public/godot/`, `scripts/gis-godot.sh`, headless browser checks).
- **New 3D location, run mode, finish mode, vehicle chassis, track piece, camera mode, or audio effect:** Implement once in **`tv-godot/`** (following `tv-godot/AGENTS.md`) and expose configuration fields through `contracts/show-preset.schema.json` and `contracts/web-bridge.md` so both Android TV and the Web Studio PWA gain the feature together.
- **New Studio / Remote UI control or preset:** Add schema/preset definitions in `contracts/builtin-presets.json` and `src/storage/`, wire commands through `src/godot/godotBridge.ts` + `tv-godot/src/web/web_bridge.gd`, and add React controls in `src/ui/`.

## 4. Monorepo Layout & Cross-Runtime Boundaries

In addition to the root PC/Mobile PWA (`src/`), this repository contains three companion directories:

| Directory | Purpose | Rules |
| :--- | :--- | :--- |
| **`contracts/`** | Shared JSON Schema (`show-preset.schema.json`), canonical `builtin-presets.json`, serverless Firestore remote protocol (`remote-protocol.md`), and JS ↔ Godot Web bridge contract (`web-bridge.md`). | Both runtimes MUST stay aligned with `contracts/`. Keep `src/storage/showPresets.ts` in 1-to-1 parity with `contracts/builtin-presets.json` and `src/godot/godotBridge.ts` aligned with `contracts/web-bridge.md`. |
| **`tv-godot/`** | Single Godot 4.4 3D engine powering both the native Android TV Mobile Vulkan APK and the Web/WASM (`gl_compatibility`) export (`public/godot/`). | Governed by its own **`tv-godot/AGENTS.md`**. Never mix GDScript or Godot assets into `src/`. |
| **`docker/godot-android/`** | Zero-host-install Docker harness for headless Godot tests, Vulkan/OpenGL3 preview rendering, Web/WASM exports (`build-web.sh`), and Android APK builds (`build-apk.sh`). | Used for `tv-godot/` verification and CI; root PWA tasks must remain testable without Docker via `./scripts/gis-godot.sh`. |
| **`scripts/gis-godot.sh`** | Ephemeral `/tmp` Godot `4.4.1-stable` runner (`setup`, `test`, `build-web`) for no-Docker Linux sandboxes (e.g., Google AI Studio). | Keep Godot binaries/templates strictly inside `/tmp` via `XDG_DATA_HOME=/tmp/godot-xdg`; never hardcode `/tmp` paths into `tv-godot/export_presets.cfg`, `tv-godot/project.godot`, or `docker/`. |

### Godot Pipeline Auto-Detection
Check `command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`: if Docker is available, use `./docker/godot-android/*`; otherwise use `./scripts/gis-godot.sh` (see `tv-godot/AGENTS.md` §4).

## 5. Testing Policy & Required Verification

### Essential-Only Testing Policy
Only create or update unit tests when your change touches one of these two boundaries:
1. **Cross-Runtime Contracts & Serialization Boundaries:** Changes to `contracts/`, `src/storage/showPresets.ts`, `src/godot/godotBridge.ts`, or shared JSON/bridge schemas where TypeScript and Godot must stay aligned without a shared compiler.
2. **Headless Simulation Invariants:** Changes to pure-core physics or track generation in `tv-godot/` (see `tv-godot/AGENTS.md` §4).

**Skip unit testing** for UI components, navigation, mocked cloud/Firebase/HTTP/browser APIs, recorder wrappers, camera/driving feel, audio helpers, and trivial getters/helpers—verify those via `npm run lint`, `npm run build`, and manual/visual checks instead.

### Required Verification
Before concluding any root PWA task, run and verify all three checks pass:
```bash
npm run lint
npm test
npm run build
```
When changing anything inside `tv-godot/`, also run `./scripts/gis-godot.sh test` (checking output for any `SCRIPT ERROR:` lines, not just exit code `0`), rebuild the Web export (`./scripts/gis-godot.sh build-web`), and review **`tv-godot/AGENTS.md` §5** for finish-system, camera-handoff, and headless-test pitfalls.

