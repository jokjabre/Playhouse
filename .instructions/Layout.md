# Monorepo Layout & Contracts Parity

| Directory | Purpose | Rules |
|---|---|---|
| `tv-godot/assets/contracts/` | Single canonical JSON Schema<br>(`scene.schema.json`),<br>canonical `builtin-scenes.json`,<br>and `scene-catalog.json` (v6, 5 pillars, meter units) | Both runtimes share these directly:<br>TS via `@contracts/*` and Godot via<br>`res://assets/contracts/*`. Keep<br>`src/storage/scenes.ts` aligned. |
| `contracts/` | Cross-runtime protocol docs:<br>`remote-protocol.md`,<br>`stream-protocol.md`, and `README.md` | Keep `src/cloud/streamProtocol.ts` / `lanStream.ts`<br>aligned with `contracts/stream-protocol.md`, and<br>`src/cloud/remoteChannel.ts` / `tv-godot/src/cloud/`<br>aligned with `contracts/remote-protocol.md`. |
| `tv-godot/` | Single Godot 4.4 3D engine<br>powering the native Android TV<br>Mobile Vulkan APK, Linux PC Host,<br>and Web/WASM (`gl_compatibility`)<br>export (`public/godot/`) | Governed by its own<br>`tv-godot/AGENTS.md`. Never mix<br>GDScript or Godot assets into `src/`. |
| `docker/godot-android/` | Zero-host-install Docker harness<br>for headless Godot tests,<br>Vulkan/OpenGL3 preview rendering,<br>Web/WASM exports (`build-web.sh`),<br>Android APK builds (`build-apk.sh`),<br>Linux PC Host packaging (`build-linux-host.sh`),<br>and thin Receiver APK builds (`build-receiver-apk.sh`) | Used for `tv-godot/` verification<br>and CI. Root PWA tasks must remain<br>testable without Docker via<br>`./scripts/gis-godot.sh`. |
| `apps/android-receiver/` | Isolated thin universal 32/64-bit Kotlin<br>Android Receiver APK (`playhouse-receiver.apk`) | Zero Godot, zero WebView; hardware<br>`MediaCodec` H.264 + Opus `AudioTrack`<br>implementing `contracts/stream-protocol.md`. |
| `docker/pc-host/` | Companion Docker image extending<br>`playhouse-godot-android` with<br>Linux desktop Godot 4.4.1 templates<br>and C++ GDExtension toolchain<br>(CMake, FFmpeg, Opus, `godot-cpp`,<br>`libdatachannel`) | Keeps Android-only builds lean;<br>used for `playhouse_stream` and<br>Linux PC Host packaging. |
| `scripts/detect-env.sh` | Concrete environment detector<br>separating `PLAYHOUSE_ENV`<br>(`local \| ci \| cloud`) from<br>`PLAYHOUSE_DOCKER` (`running \| stopped \| missing`) | Pure bash; shared by<br>`scripts/verify.sh`,<br>`scripts/persona-snapshot.mjs`,<br>and planning/orchestration workflows. |
| `scripts/gis-godot.sh` | Ephemeral `/tmp` Godot 4.4.1-stable<br>runner (setup, test, build-web)<br>for cloud sandboxes and local hosts<br>when Docker is not running | Keep Godot binaries/templates<br>strictly inside `/tmp` via<br>`XDG_DATA_HOME=/tmp/godot-xdg`.<br>Never hardcode `/tmp` paths into<br>`tv-godot/export_presets.cfg`,<br>`tv-godot/project.godot`, or `docker/`. |

## Contract Parity Rules

- `tv-godot/assets/contracts/scene.schema.json`,
  `tv-godot/assets/contracts/builtin-scenes.json`,
  `tv-godot/assets/contracts/scene-catalog.json`, and
  `contracts/remote-protocol.md` are the source of truth for:
  - preset defaults
  - clamping
  - Firestore REST payloads
- Preserve unknown JSON fields for forward compatibility.
- Keep native PC Host HTTP/WS/WebRTC ports grouped in one narrow LAN range (canonical values in `contracts/stream-protocol.md`) for minimal firewall rules, and default unconfigured Android Receivers based on device screen resolution rather than blindly adopting the Host's advertised preset.
