# Checkpoint — `native-gpu-streaming` (Phase 1)

- **Last completed wave:** Wave 1.4 (`T-09`–`T-11`) — finished
- **Last completed task ID:** `T-11`
- **Next task ID:** `T-12` (Wave 1.5: Web Host Signaling Upgrade & Install Software Hub)

## Wave 1.4 Summary (`T-09`–`T-11`)
- **`T-09`–`T-10`:** Created standalone Kotlin Gradle Android Receiver project at `apps/android-receiver/` (`com.playhouse.receiver`, `minSdk 24`, `targetSdk 34`, `compileSdk 34`, universal `armeabi-v7a` + `arm64-v8a`, zero Godot/WebView, `io.getstream:stream-webrtc-android:1.1.3`, `usesCleartextTraffic="true"`, `LEANBACK_LAUNCHER` + `LAUNCHER`). Implemented `StreamModels.kt`, `ReceiverPrefs.kt`, `LanHostDiscovery.kt` (`NsdManager` `_playhouse._tcp.` + UDP `9481` listener with `MulticastLock`), `StreamSignalingClient.kt` (`/api/stream/{info,offer,ice,preset}` with `X-Session-Token` and `409` handling), `WebRtcPlayer.kt` (H.264 `MediaCodec` → `SurfaceViewRenderer`, low-latency audio, `control`/`drive` DataChannels, `getStats`, ICE reconnect), `HostPickerActivity.kt` (10-foot D-pad + touch host picker, Manual Connect, 1-click reconnect), and `PlayerActivity.kt` (immersive fullscreen video, auto-hiding Couch OSD, 40 Hz `drive` input, busy Replace dialog, replaced banner, toggleable stats pill).
- **`T-11`:** Created `docker/godot-android/build-receiver-apk.sh` (Gradle 8.7 + JDK 17 + Android SDK 34 in `playhouse-godot-android` image, reuses `ANDROID_KEYSTORE_*` env vars with PKCS12 fallback, runs `apksigner verify`) and `.github/workflows/build-receiver-apk.yml` (`rx-v*` / `receiver-v*` tags + `workflow_dispatch`, publishes `playhouse-receiver.apk` to GitHub Releases).

## Modified / Created Files (Wave 1.4)
- Created: `apps/android-receiver/` (`settings.gradle.kts`, `build.gradle.kts`, `gradle.properties`, `README.md`, `app/build.gradle.kts`, `app/proguard-rules.pro`, `app/src/main/AndroidManifest.xml`, 7 Kotlin source files, 13 XML resource/layout/drawable files)
- Created: `docker/godot-android/build-receiver-apk.sh`
- Created: `.github/workflows/build-receiver-apk.yml`
- Modified: `.planning/PLAN-REGISTRY.md`
- Modified: `.planning/native-gpu-streaming/checkpoint.md`

## Last Verification Results
- `chmod +x docker/godot-android/build-receiver-apk.sh && bash -n docker/godot-android/build-receiver-apk.sh`: **PASS**
- Python `xml.etree.ElementTree` check on `apps/android-receiver/app/src/main/**/*.xml`: **PASS** (14 XML files well-formed)
- Static hygiene grep (`godot|WebView|playhouse\.js|\.pck|\.wasm`) in `apps/android-receiver/app/src/main/`: **PASS** (zero matches)
- **Skipped / unverified (cloud sandbox — `DOCKER=NO`, no JDK/Gradle/Android SDK/git):**
  - `docker/godot-android/build-receiver-apk.sh` execution (Kotlin compilation, Gradle build, APK signing & `apksigner verify`, APK size check)
  - `.github/workflows/build-receiver-apk.yml` CI run
  - Live Android TV / K07PRO tablet discovery, HW H.264 decode, OSD, and `drive` input runtime verification

## Notes / Blockers
- Not a git repository in this cloud sandbox; no WIP git commit created (clean disk flush + `checkpoint.md`).
- Emitted terminal bell (`printf '\a'`) before pausing; note a cloud sandbox terminal may not reach local speakers.
- Paused after Wave 1.4 for user push & approval before starting Wave 1.5 (`T-12`–`T-13`).
