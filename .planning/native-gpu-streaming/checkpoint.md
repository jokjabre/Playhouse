# Checkpoint — `native-gpu-streaming` (Phase 1)

- **Last Completed Wave:** Wave 1.1 (`T-01`–`T-02`)
- **Last Completed Task:** `T-02` — Added companion `docker/pc-host/Dockerfile` and `docker/pc-host/README.md` extending `playhouse-godot-android` with Godot 4.4.1 Linux desktop export templates (`linux_release.x86_64`, `linux_debug.x86_64`), C++ GDExtension toolchain (`cmake`, `ninja-build`, `g++`, `pkg-config`, `patchelf`, FFmpeg/Opus/OpenSSL dev libs), and cached pinned `godot-cpp` (`4.4`) + `libdatachannel` (`v0.22.5`).
- **Previous Task:** `T-01` — Authored canonical `contracts/stream-protocol.md` (v1), linked it from `contracts/README.md` and `.instructions/Layout.md`, added headless TS parsers/types/tests (`src/cloud/streamProtocol.ts`, `src/cloud/streamProtocol.test.ts`), and added WS Studio bridge envelope helpers + unit test in `tv-godot/src/web/web_bridge.gd` and `tv-godot/tests/test_web_bridge.gd`.

## Modified / Created Files

- Created: `contracts/stream-protocol.md`
- Created: `src/cloud/streamProtocol.ts`
- Created: `src/cloud/streamProtocol.test.ts`
- Created: `docker/pc-host/Dockerfile`
- Created: `docker/pc-host/README.md`
- Modified: `contracts/README.md`
- Modified: `.instructions/Layout.md`
- Modified: `src/cloud/index.ts`
- Modified: `package.json`
- Modified: `tv-godot/src/web/web_bridge.gd`
- Modified: `tv-godot/tests/test_web_bridge.gd`
- Modified: `.planning/PLAN-REGISTRY.md`

## Last Verification Commands & Results

- `node scripts/check-parity.mjs` — **PASS**
- `npm run lint` — **PASS**
- `npm test` — **PASS** (`44/44`)
- `npm run build` — **PASS** (`vite build`, `dist/` built cleanly)
- `bash scripts/gis-godot.sh test` — **PASS** (`13 file(s), 30489 assertion(s), 0 failure(s)`, no `SCRIPT ERROR` / `Parse Error`)
- `bash scripts/gis-godot.sh build-web` — **PASS** (`public/godot/playhouse.{html,js,wasm,pck}` rebuilt)
- `docker build -t playhouse-pc-host docker/pc-host` — **skipped / unverified** (`DOCKER=NO` in cloud sandbox; must be built & verified on a Docker-enabled host/CI)

## Next Task

- **Wave 1.2 / `T-03`** — Scaffold `tv-godot/gdext/playhouse_stream/` GDExtension & GDScript API (waiting for user push & approval to continue).

## Notes / Blockers

- Cloud sandbox has no Docker daemon (`DOCKER=NO`) and is not a git repository, so rolling WIP git commit could not be performed automatically; checkpoint state is flushed cleanly to disk.
- `docker/pc-host/Dockerfile` build and `godot-cpp` / `libdatachannel` fetches are **unverified** until run with Docker.
- `scripts/gis-godot.sh` lacked `+x` bit; invoked via `bash scripts/gis-godot.sh`.
