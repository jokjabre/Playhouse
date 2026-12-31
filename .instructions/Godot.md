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

## Web Host Launcher (`src/godot/WebHostCanvas.tsx`)

The React Studio and JS↔Godot bridge have been retired; `/?play` boots the unified Godot `HostUiShell` directly via `src/godot/godotWasmLoader.ts`.

- Probe `./godot/playhouse.js` safely before loading
- Report explicit WebGL2, missing-asset, and runtime error states
- Install the headless `src/godot/webRecorderHost.ts` adapter (`window.__playhouseWebRecorder`) before `playhouse.js` loads so Godot's Record menu drives `MediaRecorder`, `Fill` / `16:9` / `9:16` canvas framing (`canvasResizePolicy: 0`), and WebAudio master tapping
- Never import `WebHostCanvas.tsx` from Portal, Remote, or Receiver routes

## Godot Pipeline Auto-Detection

Run `./scripts/detect-env.sh` to separate **host environment** (`PLAYHOUSE_ENV`: `local | ci | cloud`)
from **Docker daemon state** (`PLAYHOUSE_DOCKER`: `running | stopped | missing`):

- `PLAYHOUSE_GODOT_PIPELINE=docker` (`PLAYHOUSE_DOCKER=running`):
  - `./docker/godot-android/run-tests.sh`
  - `./docker/godot-android/render-preview.sh`
  - `./docker/godot-android/build-web.sh`
  - `./docker/godot-android/build-apk.sh`
  - `./docker/godot-android/build-receiver-apk.sh`
  - `./docker/godot-android/build-linux-host.sh` (uses `docker/pc-host/` image `playhouse-pc-host`)
- `PLAYHOUSE_GODOT_PIPELINE=gis-godot` (`PLAYHOUSE_DOCKER=stopped` on a local machine, or `missing` in a cloud sandbox):
  - `./scripts/gis-godot.sh setup`
  - `./scripts/gis-godot.sh test`
  - `./scripts/gis-godot.sh build-web`
- A local workstation with Docker stopped is still `PLAYHOUSE_ENV=local` — **not** a cloud sandbox. Do not trigger cloud checkpointing or `scripts/setup-cloud-env.sh` unless `PLAYHOUSE_ENV=cloud`.

### Zero-Clash Guardrails (`scripts/gis-godot.sh`)

- Keep Godot 4.4.1-stable binaries and templates strictly inside
  `/tmp` via `XDG_DATA_HOME=/tmp/godot-xdg`.
  - Never hardcode `/tmp` paths into
    `tv-godot/export_presets.cfg`, `tv-godot/project.godot`, or `docker/`.
- Never commit `public/godot/`, `tv-godot/.godot/`, or `tv-godot/gdext/playhouse_stream/bin/`.

### Cross-Runtime Asset Packaging

- Godot's `res://` packer cannot include files outside `tv-godot/`,
  and external symlinks break on Windows and exports.
- Avoid `res://../` paths, symlinks, or duplicated copies for shared
  data; place single-source cross-runtime assets in `tv-godot/assets/`
  and import them directly from TypeScript/Vite (static JSON does not
  bundle Godot WASM/JS/PCK).

## Required Verification

For single-line verification across checks (writing full details and
failure highlights to the gitignored `.temp/logs/verify.log`), prefer
`./scripts/verify.sh --quick` by default (tests and parity only, without
rebuilding exports). Use `./scripts/verify.sh` or `--all` only when an export
or native host build is explicitly needed.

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

- Rebuild the Web export (`./scripts/gis-godot.sh build-web` or
  `./docker/godot-android/build-web.sh`) after every change to `tv-godot/**` so
  the live preview (`/?play` and `/?lab`) stays current.
- Do **not** rebuild native exports (`build-linux-host.sh`, `build-apk.sh`,
  `build-receiver-apk.sh`) unless the export itself is required to test the
  change or the user explicitly asks.
- For finale/camera/Show Mode work, review `.instructions/Finale.md`.

### Essential-Only Testing Policy

Only create or update `tv-godot/tests/test_<module>.gd`
(exposing `func run_tests(assert_fn: Callable) -> void`)
when a change touches:

- Cross-Runtime Contracts & Serialization Boundaries:
  - `scene_loader.gd`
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

### Native Streaming Host (`playhouse_stream` / `StreamHostController`)

- Always detach and close `libdatachannel` `PeerConnection` / `DataChannel` / `Track` objects **outside** mutexes (`DetachedSession` + `close_detached()` in `webrtc_session.cpp`) to avoid callback deadlocks on viewer replacement.
- Match incoming Unified Plan offer `mid` values and dynamic H.264/Opus payload types (preferring Constrained Baseline `packetization-mode=1` for broad mobile HW decode) rather than hardcoding `video`/`audio` or static payload types.
- Link `libdatachannel` statically (`LibDataChannel::LibDataChannelStatic`), set `$ORIGIN/lib:$ORIGIN` RPATH strictly on `libplayhouse_stream.linux.<target>.x86_64.so` (and `$ORIGIN` on bundled `lib/*.so*`) — **not** on `playhouse-host.x86_64` itself — and never export `LD_LIBRARY_PATH` in `run-playhouse-host.sh`, so container font/system libs do not shadow host Vulkan, GPU, glibc, or fontconfig libraries.
- Match `-DGODOTCPP_TARGET` to the Godot export target (`template_release` for release exports, `template_debug` for debug/editor) in a target-scoped CMake build directory, and map `linux.debug.x86_64` / `linux.release.x86_64` in `tv-godot/gdext/playhouse_stream/playhouse_stream.gdextension` to distinct target-suffixed binaries (`libplayhouse_stream.linux.<target>.x86_64.so`): `godot-cpp` toggles `Memory::DATA_OFFSET` allocator prepadding on `DEBUG_ENABLED` (defaulting to `template_debug` even under `CMAKE_BUILD_TYPE=Release`), so a target mismatch corrupts heap headers and aborts (`SIGABRT` / `free(): invalid size`) during `ClassDB` teardown.
- Convert `BGRA` viewport readbacks in C++/FFmpeg `sws_scale` via `push_bgra_frame()` rather than per-pixel GDScript loops.
- `PlayhouseVideoRecorder` (in `tv-godot/gdext/playhouse_stream/`) provides native desktop FFmpeg file recording (`MP4` H.264+AAC / `WebM` VP8/VP9+Opus, cropped in `sws_scale` for `Fill` / `16:9` / `9:16`) driven by `ViewportRecorderController` to `~/Videos/Playhouse/`, guarded behind `ClassDB.class_exists(&"PlayhouseVideoRecorder")`.
- Source `docker/godot-android/gdext-guard.sh` (`playhouse_disable_stream_gdext` / `playhouse_restore_stream_gdext` on `EXIT`) in every non-PC-Host Godot CLI wrapper (`build-web.sh`, `build-apk.sh`, `run-tests.sh`, `render-preview.sh`, `scripts/gis-godot.sh`), and clear `gdext/playhouse_stream/.gdignore` before `--import` in `build-linux-host.sh`: Godot autoloads visible `.gdextension` manifests and `.godot/extension_list.cfg` on startup, so a compiled `playhouse_stream` `.so` built in `playhouse-pc-host` fails to `dlopen` in the lean `playhouse-godot-android` image or on hosts with different FFmpeg/Opus SONAMEs.

### Headless CLI Hang Safeguard

- Never invoke `godot --headless` ad-hoc without:
  - `--quit`, `--script`, `--import`, or `--export-release`
  - a timeout wrapper
- Unsupported flags (e.g. `--install-android-build-template`) are
  ignored by Godot 4.4 and cause `main.tscn` to boot and run
  indefinitely.
- Use the wrapped scripts in `docker/godot-android/` or
  `scripts/gis-godot.sh`, which enforce `GODOT_TIMEOUT_SEC` bounds.

### 3D Diorama & Thumbnail Framing

- `ThumbnailFraming.build_staged_racers_for_window()` must clamp lateral
  racer offsets to `0.0` on narrow single-lane courses (`half_width <= 1.35m`),
  ensuring cars stay centered inside single-file chutes or troughs without
  fanning out or clipping sidewalls.
