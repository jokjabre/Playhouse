# Checkpoint — `native-gpu-streaming` (Phase 1)

- **Last Completed Wave:** Wave 1.2 (`T-03`–`T-05`)
- **Last Completed Task:** `T-05` — Implemented `webrtc_session.{hpp,cpp}` (`libdatachannel v0.22.5`, H.264/Opus RTP, `control`/`drive` DataChannels, raw LAN IPv4 ICE filtering `.local`, PLI IDR callback, single-viewer replacement), `http_signal_server.{hpp,cpp}` (embedded POSIX HTTP/1.1 `/api/stream/*` signaling + CORS + optional static `dist/`), `lan_discovery.{hpp,cpp}` (1 Hz UDP broadcast beacon port `9481` + `_playhouse._tcp.local` mDNS responder), and `tests/test_transport.cpp`.
- **Previous Tasks in Wave:**
  - `T-03` — Scaffolded `tv-godot/gdext/playhouse_stream/` (`CMakeLists.txt`, desktop-only `playhouse_stream.gdextension`, `playhouse_stream_server.{hpp,cpp}`, `register_types.{hpp,cpp}`), pure C++20 `stream_protocol_core.{hpp,cpp}` + `tests/test_core.cpp`, and headless GDScript smoke test `tv-godot/tests/test_stream_gdext_smoke.gd`.
  - `T-04` — Implemented `video_encoder.{hpp,cpp}` (bounded 2-slot frame ring, `sws_scale`, FFmpeg auto-probe `h264_nvenc` → `h264_vaapi` → `h264_qsv` → `libx264`, 0 B-frames, IDR-on-demand, `auto` RTT/loss adaptation) and `audio_encoder.{hpp,cpp}` (48 kHz stereo `libopus`, `RESTRICTED_LOWDELAY`, 20 ms, 128 kbps) + `tests/test_encoders.cpp`.

## Modified / Created Files (Wave 1.2)

- Created: `tv-godot/gdext/playhouse_stream/CMakeLists.txt`
- Created: `tv-godot/gdext/playhouse_stream/playhouse_stream.gdextension`
- Created: `tv-godot/gdext/playhouse_stream/src/stream_protocol_core.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/src/video_encoder.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/src/audio_encoder.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/src/webrtc_session.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/src/http_signal_server.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/src/lan_discovery.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/src/playhouse_stream_server.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/src/register_types.{hpp,cpp}`
- Created: `tv-godot/gdext/playhouse_stream/tests/test_core.cpp`
- Created: `tv-godot/gdext/playhouse_stream/tests/test_encoders.cpp`
- Created: `tv-godot/gdext/playhouse_stream/tests/test_transport.cpp`
- Created: `tv-godot/tests/test_stream_gdext_smoke.gd`
- Modified: `.planning/PLAN-REGISTRY.md`

## Last Verification Commands & Results

- `g++ -std=c++20 -Wall -Wextra -Werror stream_protocol_core.cpp tests/test_core.cpp -pthread && /tmp/test_stream_core` — **PASS**
- `g++ -std=c++20 -Wall -Wextra -Werror -fsyntax-only http_signal_server.cpp lan_discovery.cpp` — **PASS**
- `bash scripts/gis-godot.sh test` — **PASS** (`14 file(s), 30495 assertion(s), 0 failure(s)`; expected non-fatal `GDExtension dynamic library not found` log while `.so` is unbuilt, zero `SCRIPT ERROR` / `Parse Error`)
- `bash scripts/gis-godot.sh build-web` — **PASS** (`public/godot/playhouse.{html,js,wasm,pck}` rebuilt; exit 0)
- Full CMake build (`libplayhouse_stream.linux.x86_64.so`, `test_encoders`, `test_transport`) — **skipped / unverified** (cloud sandbox lacks `cmake`, FFmpeg/Opus dev libs, `godot-cpp`, and `libdatachannel`; must be built inside `docker/pc-host`)

## Next Task

- **Wave 1.3 / `T-06`** — Wire async viewport capture, audio tap & `--headless` Host mode in `tv-godot/` (waiting for user push & approval to continue).

## Notes / Blockers

- Cloud sandbox has `DOCKER=NO` and no git repo, so rolling WIP commit and `docker/pc-host` CMake compilation were skipped.
- `video_encoder.cpp`, `audio_encoder.cpp`, `webrtc_session.cpp`, `playhouse_stream_server.cpp`, `register_types.cpp`, `test_encoders.cpp`, and `test_transport.cpp` are **unverified** until compiled against FFmpeg/Opus/`libdatachannel`/`godot-cpp` in `docker/pc-host`.
- Note for Wave 1.3 (`T-08`): exclude `gdext/playhouse_stream/src/*` and `tests/*` from Web/Android export presets so C++ sources aren't packed into Web `.pck`.
