# Checkpoint — `native-gpu-streaming` (Phase 1)

- **Last completed wave:** Wave 1.5 (`T-12`–`T-13`) — finished
- **Last completed task ID:** `T-13`
- **Next task ID:** `T-14` (**[LOCAL]** — Live End-to-End Benchmark on `i5-6600K` + `GTX 1060 6GB` → `K07PRO` Android Receiver APK)

## Wave 1.5 Summary (`T-12`–`T-13`)
- **`T-12`:** Upgraded `src/cloud/lanStream.ts` to match `contracts/stream-protocol.md` v1: added Direct Native Host HTTP (`http://<host-ip>:9480/api/stream/*` with `sessionToken`, `replace`, `409 busy`/`replaced`, live `/api/stream/preset`, and `control`/`drive` DataChannels), Web Host signaling via Firestore `remote_rooms` (isolated `streamOffer`/`streamAnswer`/`streamHostIce`/`streamViewerIce`/`streamMeta` fields) with local Vite `/__stream` dev fallback, quality presets (`1080p60`/`720p60`/`auto`), and optional audio track attachment. Updated `src/cloud/index.ts`, added routing tests in `src/cloud/streamProtocol.test.ts`, upgraded `src/app/useLanStreamHost.ts` (preset, optional display audio capture, transport badge, remote `drive` input forwarded to `touchInputRef` in `src/App.tsx`), `src/ui/stream/LanStreamHostCard.tsx`, and `src/ui/stream/StreamReceiverView.tsx` (zero Godot; accepts direct IP:Port or room code, preset selector, audio unmute, busy/replaced overlays, keyboard + touch Drive Mode).
- **`T-13`:** Created `src/ui/settings/softwareDownloads.ts` and `src/ui/settings/InstallSoftwareSection.tsx` (with `CompactApkInstallCard` reused in `RemoteControllerView.tsx`): Hosts (Linux PC Host with `VITE_LINUX_HOST_URL` + copyable launch command, Android Standalone Host APK, plus Windows PC Host & Android Streaming Host marked *Planned*), Guests/Receivers (thin 32/64-bit Android Receiver APK with `VITE_RECEIVER_APK_URL`, built-in Web Receiver `./?watch`), and intact `PWAInstallButton`. Wired into `SettingsModal.tsx` (tab renamed to **Install Software**), added a subtle desktop/tablet top-bar shortcut button in `HudRightCorner.tsx` / `RaceHud.tsx` / `App.tsx`, deleted superseded `src/ui/settings/GetAppSection.tsx` and `src/ui/controls/TvAppDownloadCard.tsx`, and synced `.env.example`, `docs/android-tv-install.md`, and `.instructions/AndroidRelease.md`.

## Modified / Created / Deleted Files (Wave 1.5)
- Created: `src/ui/settings/softwareDownloads.ts`
- Created: `src/ui/settings/InstallSoftwareSection.tsx`
- Modified: `src/cloud/lanStream.ts`
- Modified: `src/cloud/index.ts`
- Modified: `src/cloud/streamProtocol.test.ts`
- Modified: `src/app/useLanStreamHost.ts`
- Modified: `src/ui/stream/LanStreamHostCard.tsx`
- Modified: `src/ui/stream/StreamReceiverView.tsx`
- Modified: `src/ui/settings/DevicesSection.tsx`
- Modified: `src/ui/settings/SettingsModal.tsx`
- Modified: `src/ui/hud/HudRightCorner.tsx`
- Modified: `src/ui/hud/RaceHud.tsx`
- Modified: `src/ui/remote/RemoteControllerView.tsx`
- Modified: `src/App.tsx`
- Modified: `.env.example`
- Modified: `docs/android-tv-install.md`
- Modified: `.instructions/AndroidRelease.md`
- Modified: `.planning/PLAN-REGISTRY.md`
- Modified: `.planning/native-gpu-streaming/checkpoint.md`
- Deleted: `src/ui/settings/GetAppSection.tsx`
- Deleted: `src/ui/controls/TvAppDownloadCard.tsx`

## Last Verification Results
- `node scripts/check-parity.mjs`: **PASS**
- `npm run lint` (`tsc --noEmit`): **PASS**
- `npm test`: **PASS** (47/47)
- `npm run build` (`vite build`): **PASS**
- Static hygiene checks: `STREAM_RECEIVER_ZERO_GODOT_OK`, `CLOUD_ZERO_REACT_OK`, `NO_DANGLING_REFS_OK`
- **Skipped / unverified (cloud sandbox — `DOCKER=NO`, no native libs/hardware/git):**
  - Live WebRTC streaming (Direct Native Host HTTP, Firestore `remote_rooms`, Vite LAN dev)
  - All native/Docker/CMake/Gradle/CI builds from Waves 1.1–1.4
  - `T-14` (`[LOCAL]`) GTX 1060 NVENC → K07PRO tablet end-to-end hardware benchmark

## Notes / Blockers
- Not a git repository in this cloud sandbox; no WIP git commit created (clean disk flush + `checkpoint.md`).
- Stopped cleanly after Wave 1.5 and **before** `T-14` (`[LOCAL]`) as requested by the user.
- Emitted terminal bell (`printf '\a'`) before pausing; note a cloud sandbox terminal may not reach local speakers.
