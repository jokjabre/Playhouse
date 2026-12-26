# Checkpoint — `native-gpu-streaming` (Phase 1)

- **Last completed wave:** Wave 1.5 (`T-12`–`T-13`) — finished
- **Wave 1.6 status:** `started` (`T-14` complete, `T-15` pending)
- **Last completed task ID:** `T-14` (**[LOCAL]** — Live End-to-End Benchmark on `i5-6600K` + `GTX 1060 6GB` → `K07PRO` Android Receiver APK)
- **Next task ID:** `T-15` (Phase 1 Relic Sweep, Reference Sync & Verification)

## T-14 Summary & Live Hardware Metrics
- **Environment:** CachyOS Linux (`192.168.0.11`, `docker0` `172.17.0.1`), `i5-6600K`, `NVIDIA GeForce GTX 1060 6GB` (driver `580.196.11`), `K07PRO` (`PK07031125I151889`, `192.168.0.17`, Android 11, `armeabi-v7a`).
- **Builds verified:**
  - `playhouse-pc-host:latest` Docker image built cleanly (`godot 4.4.1`, `libavcodec 60.31.102`, `opus 1.4`, `openssl 3.0.13`, `godot-cpp 4.4`, `libdatachannel v0.22.5`).
  - `playhouse-host-linux-x86_64.tar.gz` (92 MB): `libplayhouse_stream.linux.x86_64.so` statically links `LibDataChannelStatic`, `ZERO_MISSING_LIBS` on CachyOS, `ctest` 3/3 passed (`stream_core`, `stream_encoders`, `stream_transport` in 0.02 s).
  - `playhouse-receiver.apk` (17 MB universal `arm64-v8a` + `armeabi-v7a`, `apksigner` v2 verified), installed on `K07PRO`.
  - `./docker/godot-android/run-tests.sh` (idle): **14/14 files, 30514 assertions, 0 failures**, zero `SCRIPT ERROR` / `Parse Error` (`test_physics.gd`: `148.91 ms`, `0.709 ms/tick`).
  - `npm run build` (`vite build`): **PASS**.
- **Live Hardware Benchmark Results:**
  - **K07PRO Cold Boot:** `608–777 ms` (target `< 3000 ms`).
  - **LAN Auto-Discovery:** Automatic zero-config discovery of `Playhouse PC · 192.168.0.11:9480 · 1920x1080@60 · h264_nvenc · Available`.
  - **GTX 1060 Hardware NVENC:** Active (`encoder: "h264_nvenc"`, `59 FPS` encoded, `2.55 ms` average encode latency, `10%` ENC util, `32–34%` GPU util, `sessionCount: 1`).
  - **PC Host `Ultra GPU` `race`/`pursuit` (over WS `ws://192.168.0.11:9482`):** Locked **165 FPS** (`153 FPS` brief dip on scene load), `24–36` draw calls, `82k–102k` triangles, `simMs: 0.41–0.68 ms`, `visMs: 0.09–0.10 ms`.
  - **K07PRO Playback — BEFORE (`1080p60` + GDScript BGRA loop):** `12.2–27.7 FPS` rendered, `118–133%` CPU (on 400% 4-core scale).
  - **K07PRO Playback — AFTER (`720p60` smart default + FFmpeg SIMD `AV_PIX_FMT_BGRA`):** **`58.3–58.4 FPS` rendered** (`234/234` frames, **`0` EglRenderer drops**, **`2–7 ms` RTT**), hardware **`OMX.sprd.h264.decoder`**, `5.7–6.2 Mbps`, **`4%` GTX 1060 ENC util** (`30%` GPU util), crisp accurate colors, **`192.168.0.11`** shown in Host HUD pill, `120–130%` CPU on 400% 4-core `top` scale (~30–32% total SoC; `OMX.sprd.` runs in `color-format=21` ByteBuffer mode + Opus decode + GLES upload).
  - **Single-Viewer Busy / Replace Dialog:** Verified live on K07PRO (`Host is Busy — Replace?` dialog + clean replacement, zero deadlock).
  - **WebSocket Studio Bridge (`ws://192.168.0.11:9482`):** Verified live via Node WS client (`ready`, `stateChanged`, `diagnostics`, `setQuality`, `loadPreset`).
  - **`--headless` Mode:** Boots cleanly with clear warning about missing Vulkan RenderingDevice while keeping HTTP/WS/audio servers active; `K07PRO` auto-reconnected; clean exit, zero orphans.
  - **Pinned Ports (`9480–9499`):** WebRTC UDP pinned to `9484–9499/udp` (`192.168.0.11:9490`/`9498` verified). LAN-only `ufw` rules applied by user (`9480,9482/tcp`, `9484:9499/udp` from `192.168.0.0/24`).
- **Bugs Found & Fixed During T-14:**
  1. `tv-godot/gdext/playhouse_stream/src/webrtc_session.cpp`: `ClockRate` → `defaultClockRate` for `libdatachannel v0.22.5`.
  2. `tv-godot/gdext/playhouse_stream/CMakeLists.txt`: switched to `LibDataChannel::LibDataChannelStatic`.
  3. `docker/godot-android/build-linux-host.sh`: fixed self-copy `cp -f`, added persistent `playhouse-stream-build` Docker volume, tightened bundled `.so` skip list, added `patchelf --set-rpath '$ORIGIN'` on bundled libs, removed `LD_LIBRARY_PATH` from `run-playhouse-host.sh`.
  4. `docker/godot-android/build-receiver-apk.sh`: fixed `apksigner` path check and verify command.
  5. `tv-godot/gdext/playhouse_stream/src/webrtc_session.{hpp,cpp}`: fixed `mutex_` teardown/replace deadlock via `DetachedSession` + `close_detached()` outside lock; added Unified Plan `mid`/H.264/Opus payload-type matching (`K07PRO` offered `PT 100` on `mid:0`) + `onOpen` keyframe trigger & lifecycle logging; pinned `portRangeBegin=9484..9499`.
  6. `tv-godot/gdext/playhouse_stream/src/video_encoder.{hpp,cpp}` & `stream_protocol_core.{hpp,cpp}` & `playhouse_stream_server.{hpp,cpp}`: set `profile=baseline` for `h264_nvenc` & `libx264`; added `push_bgra_frame()` + `AV_PIX_FMT_BGRA` in FFmpeg `sws_scale` (eliminating GDScript's 2M-iteration `while` loop).
  7. `tv-godot/src/stream/stream_host_controller.gd`: wired `push_bgra_frame()` fast path; prioritized `192.168.`/`10.` over `172.` (`docker0`) in `_detect_display_lan_ip()`.
  8. `apps/android-receiver/app/src/main/java/com/playhouse/receiver/prefs/ReceiverPrefs.kt`: smart device-native default preset (`720p60` on `< 1440px` displays, `1080p60` otherwise).
  9. `apps/android-receiver/app/src/main/java/com/playhouse/receiver/webrtc/WebRtcPlayer.kt`: added `supportedDecoders` and per-second `PlayhouseRx` stats logging (`fps`, `decoderImplementation`, `bitrate`, `dropped`, `rtt`).
  10. `tv-godot/gdext/playhouse_stream/tests/test_transport.cpp`: added `replace: true` Unified Plan regression test.
  11. `contracts/stream-protocol.md`: documented `STREAM_WEBRTC_UDP_PORT_RANGE` (`9484-9499`).

## Unverified Items
- Interactive browser UI checks for `/?watch` and `/?host=ws://192.168.0.11:9482` (Chrome remote debugging was unavailable).
- Live `1080p60` re-check on `K07PRO` *after* removing the GDScript BGRA loop (only `720p60` smart default was re-measured).
- Live couch OSD Manual Drive input (`drive_input_received`) end-to-end.
- Windows PC Host, Android Host hardware streaming, and non-GTX-1060 GPUs.

## Modified Files in Working Tree (uncommitted)
- `.planning/PLAN-REGISTRY.md`
- `.planning/native-gpu-streaming/checkpoint.md`
- `contracts/stream-protocol.md`
- `docker/godot-android/build-linux-host.sh`
- `docker/godot-android/build-receiver-apk.sh`
- `tv-godot/gdext/playhouse_stream/CMakeLists.txt`
- `tv-godot/gdext/playhouse_stream/src/playhouse_stream_server.cpp`
- `tv-godot/gdext/playhouse_stream/src/playhouse_stream_server.hpp`
- `tv-godot/gdext/playhouse_stream/src/stream_protocol_core.cpp`
- `tv-godot/gdext/playhouse_stream/src/stream_protocol_core.hpp`
- `tv-godot/gdext/playhouse_stream/src/video_encoder.cpp`
- `tv-godot/gdext/playhouse_stream/src/video_encoder.hpp`
- `tv-godot/gdext/playhouse_stream/src/webrtc_session.cpp`
- `tv-godot/gdext/playhouse_stream/src/webrtc_session.hpp`
- `tv-godot/gdext/playhouse_stream/tests/test_transport.cpp`
- `tv-godot/src/stream/stream_host_controller.gd`
- `apps/android-receiver/app/src/main/java/com/playhouse/receiver/prefs/ReceiverPrefs.kt`
- `apps/android-receiver/app/src/main/java/com/playhouse/receiver/webrtc/WebRtcPlayer.kt`
