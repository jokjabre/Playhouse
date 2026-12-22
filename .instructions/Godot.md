# Godot Workflow

Applies when touching `tv-godot/**`, `contracts/**`, `public/godot/**`,
`docker/godot-android/**`, `scripts/gis-godot.sh`, `src/godot/**`,
or doing 3D / vehicle / track / camera / audio / shader / export work.

Engine-level rules live in `tv-godot/AGENTS.md`.
Read it before modifying anything inside `tv-godot/`.

For engine quirks, rendering/vehicle contracts, batching rules,
and build/preview constraints, consult `.instructions/Knowledgebase.md`.

For APK signing, release steps, and GitHub Actions secrets/variables,
see `.instructions/AndroidRelease.md`.

## godotBridge.ts

`src/godot/godotBridge.ts` must stay queue-safe and fault-tolerant.

- FIFO buffer commands before engine ready
- Handle malformed JSON safely
- Report explicit load/error states
  when `public/godot/playhouse.js` is absent

## Godot Pipeline Auto-Detection

Before running Godot commands, detect the environment with
`command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`:

- Local / GitHub Actions (Docker), `docker info` succeeds:
  - `./docker/godot-android/run-tests.sh`
  - `./docker/godot-android/render-preview.sh`
  - `./docker/godot-android/build-web.sh`
  - `./docker/godot-android/build-apk.sh`
- No-Docker Linux Sandbox (`docker info` fails / unavailable):
  - `./scripts/gis-godot.sh setup`
  - `./scripts/gis-godot.sh test`
  - `./scripts/gis-godot.sh build-web`

### Zero-Clash Guardrails (`scripts/gis-godot.sh`)

- Keep Godot 4.4.1-stable binaries and templates strictly inside
  `/tmp` via `XDG_DATA_HOME=/tmp/godot-xdg`.
  - Never hardcode `/tmp` paths into
    `tv-godot/export_presets.cfg`, `tv-godot/project.godot`, or `docker/`.
- Never commit `public/godot/` or `tv-godot/.godot/`.

### Cross-Runtime Asset Packaging

- Godot's `res://` packer cannot include files outside `tv-godot/`,
  and external symlinks break on Windows and exports.
- Avoid `res://../` paths, symlinks, or duplicated copies for shared
  data; place single-source cross-runtime assets in `tv-godot/assets/`
  and import them directly from TypeScript/Vite (static JSON does not
  bundle Godot WASM/JS/PCK).

## Required Verification

Before concluding any task in `tv-godot/`, run the headless test suite
for your environment:

- `./docker/godot-android/run-tests.sh`
- or `./scripts/gis-godot.sh test`

Confirm it exits 0 and scan output for `SCRIPT ERROR` or
`Parse Error` lines, not just exit code 0: in Godot 4.4 GDScript,
a runtime error inside a test function aborts the rest of that
function without failing the runner's exit code if prior
assertions passed.

When changing anything inside `tv-godot/`:

- Rebuild the Web export:
  - `./scripts/gis-godot.sh build-web`
  - or `./docker/godot-android/build-web.sh`
- For finish/camera/Show Mode work, review `.instructions/Finish.md`.

### Essential-Only Testing Policy

Only create or update `tv-godot/tests/test_<module>.gd`
(exposing `func run_tests(assert_fn: Callable) -> void`)
when a change touches:

- Cross-Runtime Contracts & Serialization Boundaries:
  - `preset_loader.gd`
  - `web_bridge.gd`
  - Firestore typed-value serialization
  - `contracts/` parity
- Headless Simulation Invariants:
  - `tv-godot/src/core/physics/` or `tv-godot/src/core/track/` invariants
    where regressions cause silent simulation bugs

Skip unit testing for:

- UI/HUD/navigation
- camera feel
- manual driving feel
- audio/WAV loaders
- update checkers
- performance budgets
- trivial math/entity getters

### Headless CLI Hang Safeguard

- Never invoke `godot --headless` ad-hoc without:
  - `--quit`, `--script`, `--import`, or `--export-release`
  - a timeout wrapper
- Unsupported flags (e.g. `--install-android-build-template`) are
  ignored by Godot 4.4 and cause `main.tscn` to boot and run
  indefinitely.
- Use the wrapped scripts in `docker/godot-android/` or
  `scripts/gis-godot.sh`, which enforce `GODOT_TIMEOUT_SEC` bounds.
