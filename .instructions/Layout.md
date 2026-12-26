# Monorepo Layout & Contracts Parity

| Directory | Purpose | Rules |
|---|---|---|
| `tv-godot/assets/contracts/` | Single canonical JSON Schema<br>(`scene.schema.json`),<br>canonical `builtin-scenes.json`,<br>and `scene-catalog.json` (v5) | Both runtimes share these directly:<br>TS via `@contracts/*` and Godot via<br>`res://assets/contracts/*`. Keep<br>`src/storage/scenes.ts` aligned. |
| `contracts/` | Cross-runtime protocol docs:<br>`remote-protocol.md`, `web-bridge.md`,<br>`stream-protocol.md`, and `README.md` | Keep `src/godot/godotBridge.ts` aligned with<br>`contracts/web-bridge.md`, and<br>`src/cloud/streamProtocol.ts` / `lanStream.ts`<br>aligned with `contracts/stream-protocol.md`. |
| `tv-godot/` | Single Godot 4.4 3D engine<br>powering the native Android TV<br>Mobile Vulkan APK, Linux PC Host,<br>and Web/WASM (`gl_compatibility`)<br>export (`public/godot/`) | Governed by its own<br>`tv-godot/AGENTS.md`. Never mix<br>GDScript or Godot assets into `src/`. |
| `docker/godot-android/` | Zero-host-install Docker harness<br>for headless Godot tests,<br>Vulkan/OpenGL3 preview rendering,<br>Web/WASM exports (`build-web.sh`),<br>and Android APK builds<br>(`build-apk.sh`) | Used for `tv-godot/` verification<br>and CI. Root PWA tasks must remain<br>testable without Docker via<br>`./scripts/gis-godot.sh`. |
| `docker/pc-host/` | Companion Docker image extending<br>`playhouse-godot-android` with<br>Linux desktop Godot 4.4.1 templates<br>and C++ GDExtension toolchain<br>(CMake, FFmpeg, Opus, `godot-cpp`,<br>`libdatachannel`) | Keeps Android-only builds lean;<br>used for `playhouse_stream` and<br>Linux PC Host packaging. |
| `scripts/gis-godot.sh` | Ephemeral `/tmp` Godot 4.4.1-stable<br>runner (setup, test, build-web)<br>for no-Docker Linux sandboxes<br>(e.g., Google AI Studio) | Keep Godot binaries/templates<br>strictly inside `/tmp` via<br>`XDG_DATA_HOME=/tmp/godot-xdg`.<br>Never hardcode `/tmp` paths into<br>`tv-godot/export_presets.cfg`,<br>`tv-godot/project.godot`, or `docker/`. |

## Contract Parity Rules

- `tv-godot/assets/contracts/scene.schema.json`,
  `tv-godot/assets/contracts/builtin-scenes.json`,
  `tv-godot/assets/contracts/scene-catalog.json`, and
  `contracts/remote-protocol.md` are the source of truth for:
  - preset defaults
  - clamping
  - Firestore REST payloads
- Preserve unknown JSON fields for forward compatibility.
