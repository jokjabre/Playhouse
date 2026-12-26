| Plan | Phase / Wave | Status | Details |
|---|---|---|---|
| Garage Redesign, AI Roles & Custom Car Packs | | | `.planning/garage-redesign/` — WYSIWYG Roll Look, catalog-driven preferred AI roles, turntable transitions, local named packs & Community Car Packs |
| | Phase 1 / Wave 1.1: Single-Source Contract | finished | `aiRoles[]`, drop `slotModes`, TS & Godot types/loaders |
| | Phase 1 / Wave 1.2: Role-Aware Cast & Turntable Transition | finished | `preferred_role` in `envelope_resolver.gd`, turntable slide cue |
| | Phase 2 / Wave 2.1: Local Car Pack Library | finished | `carPacks.ts`, tests, `FleetPicker.tsx` integration |
| | Phase 3 / Wave 3.1: Garage Shell, Top Bar & Navigation | finished | `GarageTopBar`, `GarageNavOverlay`, `GarageRosterStrip` |
| | Phase 3 / Wave 3.2: Streamlined Editor & App Wiring | finished | `GarageDrawer`, `garageOptions`, draft/save/cancel/transition in `App.tsx` |
| | Phase 4 / Wave 4.1: Community Car Packs | finished | `communityPacks.ts`, `PublishPackModal`, `CommunityBrowser` tab |
| | Phase 5 / Wave 5.1: Docs, Verification & Polish | done | Reference updates, lint/test/build, mark live 3D `unverified` |
| | | | |
| CPU/GPU Performance & Auto-Detectable Visual Scaling | | | `.planning/cpu-gpu-perf-scaling/` — Tier A CPU cuts & GPU offload, Tier B 2-axis auto-detect + `Ultra GPU` + 60/30/Uncapped FPS cap, Phase 3 gate, Tier C C++ GDExtension contingency |
| | Phase 1 / Wave 1.1: Hot-Loop CPU Waste (Camera, AI, Physics) | finished | `T-01`–`T-03` |
| | Phase 1 / Wave 1.2: GPU Offload, Progressive Track & Web FPS Cap | finished | `T-04`–`T-07` |
| | Phase 2 / Wave 2.1: 2-Axis Profile & Ultra GPU Visuals | finished | `T-08`–`T-09` |
| | Phase 2 / Wave 2.2: Bridge Contracts & Settings Toggle | finished | `T-10`–`T-11` |
| | Phase 3 / Wave 3.1: Real-Hardware Profiling Gate [LOCAL] | done | `T-12` PASS on GTX 1060 6GB + i5-6600K (16-car race `Ultra GPU` 7.30 ms / 92.7 FPS uncapped; pursuit 16 cars 59.3 FPS / 80.3 FPS uncapped; peak CPU core 61.8%; shuffle hitch 91 ms) |
| | Phase 4 / Wave 4.1: Tier C C++ GDExtension Spike & Core Port (Contingency) | cancelled | Skipped — Phase 3 Go/No-Go gate passed |
| | Phase 4 / Wave 4.2: Tier C Packaging, Parity & Docs (Contingency) | cancelled | Skipped — Phase 3 Go/No-Go gate passed |
| | | | |
| Single Real-Car Audio Upgrade | | | `.planning/real-audio-upgrade/` — Queued after `cpu-gpu-perf-scaling`; single real WAV bank, strip toy/metal packs, ffmpeg slice/prep script, dual-layer RPM + SFX |
| | Phase 1 / Wave 1.1: Strip soundPack from Contracts, Loaders & Bridge | not started | `T-01`–`T-02` |
| | Phase 1 / Wave 1.2: Remove Sound Pack Pickers from UI & TV HUD | not started | `T-03` |
| | Phase 2 / Wave 2.1: Single Real WAV Bank Loader & Asset Curation [LOCAL] | not started | `T-04`–`T-05` (includes ffmpeg prep/slicing script) |
| | Phase 2 / Wave 2.2: Multi-Layer Engine & One-Shot Mixing | not started | `T-06` |
| | Phase 3 / Wave 3.1: Parity, PCK Size & Live Listening Check [LOCAL] | not started | `T-07` |
| | | | |
| Native GPU Streaming Architecture & Unified Host Roadmap | | | `.planning/native-gpu-streaming/` — Linux PC native GPU Host (NVENC/VA-API + WebRTC + mDNS), thin 32/64-bit Kotlin Android Receiver APK, Install Software hub, Phase 1 relic sweep; Phases 2–4 deferred milestones |
| | Phase 1 / Wave 1.1: Streaming Protocol Contract & Native Build Toolchain | finished | `T-01`–`T-02` |
| | Phase 1 / Wave 1.2: playhouse_stream C++ GDExtension (GPU Encode, WebRTC, mDNS) | finished | `T-03`–`T-05` |
| | Phase 1 / Wave 1.3: Native Godot Host Integration, WS Bridge & Linux Packaging | finished | `T-06`–`T-08` |
| | Phase 1 / Wave 1.4: Thin Native Android 32/64-bit Receiver APK | finished | `T-09`–`T-11` |
| | Phase 1 / Wave 1.5: Web Host Signaling Upgrade & Install Software Hub | finished | `T-12`–`T-13` |
| | Phase 1 / Wave 1.6: Live Hardware Verification [LOCAL] & Interactive Relic Sweep | done | `T-14` live GTX 1060 NVENC → K07PRO `720p60` `58.4 FPS` / `2–7 ms` RTT; `T-15` relic sweep & reference sync |
| | Phase 2: Unified Godot Host UI & React-Studio Retirement | done | Completed in `.planning/unified-godot-host-ui/` — live-verified on Linux PC Host (`h264_nvenc` → `K07PRO` `1280×720@60` & Chrome `/?watch` `1920×1080@60` `12.2 Mbps` `0 drop`), Chrome `/` + `/?install` + `/?remote` + `/?play` (0 errors, WASM isolated to `/?play`); Android Standalone APK on device & Windows `unverified` |
| | Phase 3: Android Host Hardware Streaming | not started | Deferred milestone — Android MediaCodec HW encode in `playhouse_stream` |
| | Phase 4: Windows PC Host CI & Packaging | not started | Deferred milestone — Windows CI/MSVC packaging when testable |
| | | | |
| Unified Godot Host UI & React-Studio Retirement | | | `.planning/unified-godot-host-ui/` — Bright Playful Toybox UI in Godot (6-group Play Deck + Deep Design Studio + gated Tuning Lab + 3D Garage + Unified Settings + `user://` Library & Community parity) & React-Studio / Bridge retirement into an ultra-thin static Web Portal |
| | Phase 1 / Wave 1.1: Toybox Visual System, `user://` Library & Cloud Community Parity | finished | `T-01`–`T-03` |
| | Phase 1 / Wave 1.2: Host UI Shell, Play HUD & Default Simple Mode (Toybox Deck) | finished | `T-04`–`T-06` |
| | Phase 2 / Wave 2.1: Deep Design Studio Drawer & Settings-Gated Advanced Tuning Lab | finished | `T-07`–`T-08` |
| | Phase 2 / Wave 2.2: Native 3D Garage Showroom, Unified Settings & Main Scene Integration | finished | `T-09`–`T-11` |
| | Phase 3 / Wave 3.1: Ultra-Thin Static Web Portal & Legacy Retirement | finished | `T-12`–`T-13` |
| | Phase 3 / Wave 3.2: Real-Hardware Live Verification [LOCAL] & Phase 2 Relic Sweep | done | `T-14`–`T-15` complete (live Linux PC Host → `K07PRO` & Chrome `/?watch`/`/`/`/?install`/`/?remote`/`/?play` verified; minor visual polish notes logged; Android Standalone APK on device & Windows `unverified`) |
