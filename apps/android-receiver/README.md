# Playhouse Android Receiver (`com.playhouse.receiver`)

Standalone, zero-Godot, zero-WebView Kotlin Android Receiver APK targeting both 32-bit (`armeabi-v7a`) and 64-bit (`arm64-v8a`) Android TVs, tablets, and phones (`minSdk 24`, `targetSdk 34`).

## Build

```bash
./docker/godot-android/build-receiver-apk.sh
```

Produces signed universal APK `playhouse-receiver.apk` at the repo root (using the same persistent `ANDROID_KEYSTORE_*` env vars/secrets described in `.instructions/AndroidRelease.md`).

## Verification Status
- `unverified` until compiled via Docker/Gradle and exercised live on real Android hardware (`K07PRO` 32-bit tablet / Android TV).
