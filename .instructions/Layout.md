# Monorepo Layout & Contracts Parity

| Directory | Purpose | Rules |
|---|---|---|
| `contracts/` | Shared JSON Schema<br>(`show-preset.schema.json`),<br>canonical `builtin-presets.json`,<br>scene catalog (`scene-catalog.json`),<br>serverless Firestore remote protocol<br>(`remote-protocol.md`),<br>JS ↔ Godot Web bridge contract<br>(`web-bridge.md`), and `README.md` | Both runtimes MUST stay aligned<br>with `contracts/`. Keep<br>`src/storage/showPresets.ts`<br>in 1-to-1 parity with<br>`contracts/builtin-presets.json`,<br>and `src/godot/godotBridge.ts`<br>aligned with `contracts/web-bridge.md`. |
| `tv-godot/` | Single Godot 4.4 3D engine<br>powering the native Android TV<br>Mobile Vulkan APK and the<br>Web/WASM (`gl_compatibility`)<br>export (`public/godot/`) | Governed by its own<br>`tv-godot/AGENTS.md`. Never mix<br>GDScript or Godot assets into `src/`. |
| `docker/godot-android/` | Zero-host-install Docker harness<br>for headless Godot tests,<br>Vulkan/OpenGL3 preview rendering,<br>Web/WASM exports (`build-web.sh`),<br>and Android APK builds<br>(`build-apk.sh`) | Used for `tv-godot/` verification<br>and CI. Root PWA tasks must remain<br>testable without Docker via<br>`./scripts/gis-godot.sh`. |
| `scripts/gis-godot.sh` | Ephemeral `/tmp` Godot 4.4.1-stable<br>runner (setup, test, build-web)<br>for no-Docker Linux sandboxes<br>(e.g., Google AI Studio) | Keep Godot binaries/templates<br>strictly inside `/tmp` via<br>`XDG_DATA_HOME=/tmp/godot-xdg`.<br>Never hardcode `/tmp` paths into<br>`tv-godot/export_presets.cfg`,<br>`tv-godot/project.godot`, or `docker/`. |

## Contract Parity Rules

- `contracts/show-preset.schema.json`,
  `contracts/builtin-presets.json`, and
  `contracts/remote-protocol.md` are the source of truth for:
  - preset defaults
  - clamping
  - Firestore REST payloads
- Preserve unknown JSON fields for forward compatibility.
