# Single Real-Car Audio Upgrade

## Prerequisite / Ordering

> **Sequenced strictly AFTER `.planning/cpu-gpu-perf-scaling/` completes** (including its Phase 3 Go/No-Go gate and any Phase 4 work). Do not run in parallel with `cpu-gpu-perf-scaling` so contract/bridge edits never conflict and Phase 3 CPU/GPU benchmarks stay clean.

## Goals & Performance Guardrails

- Replace the 3 procedural sound packs (`plastic-toy`, `diecast-metal`, `real-cars`) and GDScript PCM baking in `tv-godot/src/audio/sound_pack_registry.gd` with **one unified, real recorded car audio bank** (`tv-godot/assets/audio/<clip>.wav`).
- Remove legacy `soundPack` selection from contracts, bridge, Studio UI, Phone Remote, and TV HUD (keeping scenes/UI clean per `AGENTS.md` and `.instructions/Settings.md`; unknown `soundPackId` / `soundPack` keys in older saved JSON are harmlessly ignored).
- Upgrade `SoundEngine` + `SimEventFx` from a single rolling loop to **dual-layer RPM engine crossfade + tire drift squeal + collision/takedown/boost/lap SFX** with pitch jitter and anti-clip cooldowns.
- **CPU / GPU / Size budgets:**
  - **0% GPU** impact.
  - **`< 0.02 ms/f` native** (`< 0.15 ms` est. WASM), faster startup with zero GDScript DSP baking.
  - Mono 16-bit PCM WAV (zero runtime decode CPU in single-threaded WebAssembly).
  - Total raw WAV asset budget **≤ 2.5 MB** in `playhouse.pck`.

## Confirmed Decisions

1. **Audio Prep / Slicing Script (`T-05`):** Include a lightweight `ffmpeg`-based batch-prep script (e.g. `scripts/prep-audio-wavs.sh` or `.mjs` + manifest/checklist) to cut timestamp ranges out of raw multi-sound source files, convert to mono 16-bit PCM WAV (22.05–44.1 kHz), normalize peaks, and apply seamless zero-crossing loop crossfades for continuous beds.
2. **Audio Controls:** Keep the basic 3 controls only (**Mute**, **Emergency Lights**, and **Siren Mode** `Off` / `Smart` / `Always`). Do **not** add a Master Volume slider in this plan.

## Location & Model-Tier Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  0  |   4   |     1      | **5** |
|  LOCAL   |  0  |   1   |     1      | **2** |

---

## Phase 1: Remove Multi-Pack Legacy Plumbing (Contracts, Bridge & UI)

### Wave 1.1: Strip `soundPack` from Contracts, Loaders & Bridge

- [T-01] Remove `soundPacks[]` & `soundPackId` from shared contracts & scene loaders - **[CLOUD] [flash]**
  Remove `soundPacks[]` and `soundPackId` fields from `tv-godot/assets/contracts/scene-catalog.json`, `tv-godot/assets/contracts/scene.schema.json`, `tv-godot/assets/contracts/builtin-scenes.json`, `contracts/web-bridge.md`, `contracts/remote-protocol.md`, and parity checks (`scripts/check-parity.mjs`). Remove `SoundPackId` / `SoundPackMeta` / `soundPackId` from `src/types/index.ts`, `src/storage/sceneCatalog.ts`, `src/storage/sceneIo.ts`, `src/storage/sceneResolver.ts`, `src/storage/index.ts`, `tv-godot/src/core/types/domain_types.gd`, `tv-godot/src/core/types/scene_types.gd`, `tv-godot/src/app/scene_catalog_loader.gd`, `tv-godot/src/app/scene_loader.gd`, and `tv-godot/src/app/show_director.gd` (silently ignoring unknown `soundPackId` / `soundPack` keys if present in older saved JSON).
  Update `src/storage/scenes.test.ts` and `tv-godot/tests/test_remote_and_scenes.gd`, and verify with `node scripts/check-parity.mjs`, `npm test`, and `./docker/godot-android/run-tests.sh`.

- [T-02] Remove `setSoundPack` from React ↔ Godot bridge & simplify dev WAV hot-swap - **[CLOUD] [flash]**
  Remove `setSoundPack` and `soundPack` state fields from `src/godot/godotBridge.ts`, `src/godot/useGodotBridgeSync.ts`, `src/godot/GodotViewport.tsx`, `src/App.tsx`, `src/app/showHelpers.ts`, `src/app/useTvRemoteBridge.ts`, `tv-godot/src/web/web_bridge.gd`, and `tv-godot/src/web/web_bridge_controller.gd`. Simplify `loadWavClip(clipKey, base64Wav)` and `src/godot/devAudioHotSwap.ts` (+ Vite dev audio middleware) to serve flat `tv-godot/assets/audio/<clip>.wav` files directly.
  Update `src/godot/godotBridge.test.ts` and `tv-godot/tests/test_web_bridge.gd`, and verify with `npm run lint`, `npm test`, `npm run build`, and `./docker/godot-android/run-tests.sh`.

### Wave 1.2: Remove Sound Pack Pickers from Studio, Remote & TV HUD

- [T-03] Clean up Sound Pack controls across Studio, Phone Remote & TV HUD - **[CLOUD] [flash_lite]**
  Remove the Sound Pack button grid from `src/ui/controls/AudioSirensControl.tsx` (keeping Emergency Lights & Siren Mode clean) and `src/ui/remote/RemoteControllerView.tsx`, remove `soundPackId` rolling from `src/ui/scenes/surpriseMix.ts` and `src/rendering/varietyDirector.ts`, and remove the Sound Pack cycle button/signal from `tv-godot/src/ui/presentation_hud.gd` and `tv-godot/src/main.gd`.
  Verify with `npm run lint`, `npm run build`, and `./docker/godot-android/run-tests.sh`.

---

## Phase 2: Real Recorded Audio Bank & Upgraded `SoundEngine`

### Wave 2.1: Single Real WAV Bank Loader & Asset Curation

- [T-04] Replace multi-pack procedural synthesizer with lean single-bank WAV loader - **[CLOUD] [flash]**
  Refactor `tv-godot/src/audio/sound_pack_registry.gd` into a lean single-bank loader (without pack IDs or procedural toy/metal bakers) loading from `user://audio/<clip>.wav` → `res://assets/audio/<clip>.wav` via `WavFileLoader` (with minimal silent placeholder `AudioStreamWAV` fallback if a file is absent in headless tests). Remove empty `tv-godot/assets/audio/{plastic-toy,diecast-metal,real-cars}/` directories, and prune the dead real-time PCM methods (`add_block_into`, `next_sample`) from `tv-godot/src/audio/siren_synth.gd` while keeping its smart/cooldown/Doppler state machine.
  Verify with `./docker/godot-android/run-tests.sh` (confirm zero `SCRIPT ERROR` / `Parse Error` lines).

- [T-05] Add batch-prep slicing script & curate real car `.wav` clip set - **[LOCAL] [flash]**
  1. Add a small `ffmpeg`-based batch-prep/slicing script (e.g. `scripts/prep-audio-wavs.sh` or `.mjs` driven by a concise clip manifest/checklist) that cuts start/end ranges from raw multi-sound source files, converts to mono 16-bit PCM WAV (22.05–44.1 kHz), normalizes peaks, and applies seamless zero-crossing loop crossfades for continuous beds.
  2. Source/prepare royalty-free (CC0/licensed) real automotive recordings with the script and place them in `tv-godot/assets/audio/`:
     - **Loops (8):** `engine_low.wav`, `engine_high.wav`, `wind.wav`, `scrub.wav`, `tire_drift.wav`, `siren_police.wav`, `siren_fire.wav`, `siren_ambulance.wav`
     - **One-shots (11):** `jump.wav`, `landing.wav`, `collision.wav`, `takedown.wav`, `splash.wav`, `boost.wav`, `countdown_tick.wav`, `countdown_go.wav`, `lap_chime.wav`, `fanfare_win.wav`, `fanfare_lose.wav`
  3. Confirm total raw WAV size stays **≤ 2.5 MB** and update `tv-godot/assets/audio/README.md` with attribution/licensing notes, clip format specs, and script usage.

### Wave 2.2: Dynamic Multi-Layer Engine & Punchy One-Shot Mixing

- [T-06] Upgrade `SoundEngine` & `SimEventFx` for realistic layered car audio - **[CLOUD] [flash]**
  In `tv-godot/src/audio/sound_engine.gd` and `tv-godot/src/app/sim_event_fx.gd`:
  1. Replace the single `RollLoopPlayer` with dual crossfaded **RPM loops** (`EngineLowPlayer` + `EngineHighPlayer`, driven by speed/acceleration/airborne rev response) plus dedicated `TireDriftPlayer` (driven by `focus.drift_intensity`), `WindLoopPlayer`, `ScrubLoopPlayer`, and `SirenLoopPlayer` (6 loops total — zero-GC with epsilon write gating).
  2. Expand one-shot triggers to cover `collision`, `takedown`, `boost`, and `lap_chime` from `SimulationStep` event buffer slots, with randomized pitch jitter (±6%) and per-event cooldowns (60–120 ms) + 12-channel pool cap so 16-car collisions never clip or spam Web Audio.
  3. Keep `SoundEngine` safe on single-threaded Web (`stop()` instead of `stream_paused = true`).
  Verify with `./docker/godot-android/run-tests.sh` and `./docker/godot-android/build-web.sh`.

---

## Phase 3: Verification, Size Audit & Listening Pass

### Wave 3.1: Parity, PCK Size & Live Audio Check

- [T-07] Full verification, PCK size check & live listening test - **[LOCAL] [flash_lite]**
  Run `node scripts/check-parity.mjs`, `npm run lint`, `npm test`, `npm run build`, `./docker/godot-android/run-tests.sh`, and `./docker/godot-android/build-web.sh`. Verify `public/godot/playhouse.pck` size delta is within the ≤ 2.5 MB budget, update any doc references in `tv-godot/AGENTS.md` / `.instructions/`, and perform a live listening pass on Desktop Web (normal race, Pursuit sirens, drifts, jumps, water splash, 16-car pileup) and Android TV APK.
