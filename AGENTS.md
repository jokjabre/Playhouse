# Repository Rules

tv-godot/ (Godot 4.4) is the single 3D engine for Linux PC Host, Android TV, and Web PWA.
apps/android-receiver/ is the isolated thin universal 32/64-bit Kotlin Android Receiver.
Root PWA (`src/`) is layered TypeScript/React; no 3D/physics logic lives there.

## Hard Rules

- Zero Three.js in `src/`. No duplicate 3D/physics in TypeScript.
- `types/`, `entities/`, `storage/`, `cloud/`,
  `src/godot/godotWasmLoader.ts` must NEVER import react.
  - Headless, testable in Node.
- `RemoteControllerView` / `/?remote=CODE`, `StreamReceiverView` / `/?watch`,
  and `PortalHomeView` / `/` must NEVER
  import `WebHostCanvas`, load `playhouse.js`,
  or download Godot WASM/PCK assets.
- Root PWA (`src/`) has no 3D Studio UI or JS↔Godot bridge:
  - `/?play` boots `WebHostCanvas.tsx` directly with the unified Godot `HostUiShell`.
  - `/?watch` is the zero-Godot Web Receiver; `/?remote=CODE` is the zero-Godot Phone Remote.
- Project is in active pre-release development: prefer cleaner designs
  over legacy compatibility (layers, schemas, presets, UI are all mutable).
  Optimize for **performance** and **visual identity/quality** first.
- Do not label code as `verified` / "ready" just because it exists.
  If a feature or branch (e.g., native vs. adaptive rig, dormant AI role,
  unexposed generator) has not been exercised live, mark it `unverified`
  and note that it must be tested and tuned before relying on it.

## Layer Dependencies (`src/`)

| Layer | Path | Deps |
|---|---|---|
| Types | `src/types/` | None |
| Entities | `src/entities/` | types |
| Storage | `src/storage/` | types, entities |
| Cloud | `src/cloud/` | types, storage |
| Godot Web Host | `src/godot/` | types, appMeta,<br>react (`WebHostCanvas.tsx` only) |
| UI | `src/ui/` | types, entities, storage,<br>cloud, react |

## Function & File Discipline

- One clear job per function; shallow nesting; early returns;
  named helpers so top-level flow reads like an outline.
- No giant `if / else if / else` chains.
  - Dispatch via dedicated functions with guard clauses
    or typed handler maps.
- No monolithic files; split sub-features into dedicated modules.
- If you move, rename, or change behavior of a file, symbol, constant,
  contract, or CI variable cited in `AGENTS.md`, `.instructions/`,
  or `docs/`, update that reference in the same change.
- Whenever any new brick or fragment is added, renamed, or changed (Stage,
  Track Type, Track Style, Event, Finale, Chassis, Fleet, Sound Pack, Physics Profile,
  Look Theme, Toy Box Kit, rule brick, status tag, or backlog item), update
  `tv-godot/assets/contracts/scene-catalog.json` (including its `authoring`
  block when applicable) in the same change.

## Testing & Verification

- Create/update unit tests ONLY when changes touch:
  - `contracts/`, `src/storage/scenes.ts`,
    shared JSON/protocol schemas
    (where TypeScript and Godot have no shared compiler)
  - Pure-core physics/track generation in `tv-godot/`
- Skip tests for UI/navigation/mocked cloud/HTTP/browser/
  recorder/camera/audio/trivial getters/helpers.
  - Verify those via `npm run lint`, `npm run build`,
    manual/visual checks instead.
- Before finishing any root PWA task, run and pass:
  - `npm run lint`
  - `npm test`
  - `npm run build`
- For low-noise local runs across PWA, parity, Godot tests, and builds,
  run `./scripts/verify.sh` (or `--quick` / `--pwa` / `--godot` / `--all`).
  It prints a single `PASS`/`FAIL` line to stdout and overwrites the
  gitignored `.temp/logs/verify.log` with a summary table, failure highlights, and
  full step logs for fast investigation.
- After any change to `tv-godot/**` (or whenever the preview needs updating), rebuild the Web export (`public/godot/` via `./scripts/gis-godot.sh build-web` or `./docker/godot-android/build-web.sh`) so the live preview stays current. Do NOT rebuild native exports (Linux PC Host, Android APK, or Receiver APK) unless strictly required or explicitly requested.

## Knowledge Capture Nudge

After finishing a nontrivial task, if you hit a non-obvious issue
(multiple failed attempts, investigation across several files/commands,
or an undocumented project constraint) that would save future sessions
significant time, ask once:

"Want me to capture that as project knowledge?"

If yes, follow `.agents/skills/capture/SKILL.md`.
Never save without approval. Stay silent if nothing qualifies.

## Conditional Instructions

Read the referenced file when its trigger applies.

- Touching `tv-godot/**`, `contracts/**`, `public/godot/**`,
  `docker/godot-android/**`, `docker/pc-host/**`, `scripts/gis-godot.sh`, `src/godot/**`,
  or any 3D/vehicle/track/camera/audio/shader/export work → `.instructions/Godot.md`
- Designing vehicles/assets, modifying `CarMeshBuilder` /
  `CarChassisCatalog` / `car_paint.gdshader` / MultiMesh batching,
  importing `.glb` models, adding a chassis ID, or previewing local
  Web exports → `.instructions/Knowledgebase.md`
- Adding a feature, preset, Studio/Remote UI control,
  or cross-runtime schema/bridge field → `.instructions/Extending.md`
- Adding or modifying a Studio/UI setting/control,
  or changing React ↔ Godot settings wiring → `.instructions/Settings.md`
- Building, signing, or releasing the Android TV APK or thin Android Receiver APK
  (`apps/android-receiver/**`, `playhouse-receiver.apk`), or configuring
  GitHub Actions secrets/variables → `.instructions/AndroidRelease.md`
- Modifying finale controllers/runtime, finale track geometry,
  Show Mode transitions, finale-camera handoff, or the splashdown
  safety cap → `.instructions/Finale.md`
- Working outside `src/`, or need directory layout
  and contracts parity rules → `.instructions/Layout.md`

If unsure which applies, read the relevant file before acting.
