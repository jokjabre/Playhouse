# Playhouse Android Receiver (`com.playhouse.receiver`)

Standalone, zero-Godot, zero-WebView Kotlin Android Receiver APK targeting both 32-bit (`armeabi-v7a`) and 64-bit (`arm64-v8a`) Android TVs, tablets, and phones (`minSdk 24`, `targetSdk 34`).

## Build

```bash
./docker/godot-android/build-receiver-apk.sh
```

Produces signed universal APK `playhouse-receiver.apk` at the repo root (using the same persistent `ANDROID_KEYSTORE_*` env vars/secrets described in `.instructions/AndroidRelease.md`).

## In-App Updates

On launch, `HostPickerActivity` silently checks the rolling GitHub Release at `releases/tags/receiver-latest` (`build-receiver-apk.yml`), comparing `versionCode` (falling back to semver if absent). When a newer build is found, a banner appears with an **Install Update** button that streams `playhouse-receiver.apk` into internal cache (`cacheDir/updates/`), verifies the APK header/size, prompts for unknown-app install permission if required on API 26+, and hands off to Android's package installer via `FileProvider`. A header button also allows manual update checks.

In-place upgrades require both builds to be signed with the same persistent `ANDROID_KEYSTORE_*` keystore and an incrementing `versionCode`.

## Verification Status
- `unverified` until compiled via Docker/Gradle and exercised live on real Android hardware (`K07PRO` 32-bit tablet / Android TV). Live GitHub download and package-installer handoff are also `unverified`.
