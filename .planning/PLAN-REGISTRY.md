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
| | Phase 1 / Wave 1.1: Hot-Loop CPU Waste (Camera, AI, Physics) | not started | `T-01`–`T-03` |
| | Phase 1 / Wave 1.2: GPU Offload, Progressive Track & Web FPS Cap | not started | `T-04`–`T-07` |
| | Phase 2 / Wave 2.1: 2-Axis Profile & Ultra GPU Visuals | not started | `T-08`–`T-09` |
| | Phase 2 / Wave 2.2: Bridge Contracts & Settings Toggle | not started | `T-10`–`T-11` |
| | Phase 3 / Wave 3.1: Real-Hardware Profiling Gate [LOCAL] | not started | `T-12` (Go/No-Go gate for Tier C) |
| | Phase 4 / Wave 4.1: Tier C C++ GDExtension Spike & Core Port (Contingency) | not started | `T-13`–`T-14` (only if Phase 3 fails) |
| | Phase 4 / Wave 4.2: Tier C Packaging, Parity & Docs (Contingency) | not started | `T-15` (only if Phase 3 fails) |
| | | | |
| Single Real-Car Audio Upgrade | | | `.planning/real-audio-upgrade/` — Queued after `cpu-gpu-perf-scaling`; single real WAV bank, strip toy/metal packs, ffmpeg slice/prep script, dual-layer RPM + SFX |
| | Phase 1 / Wave 1.1: Strip soundPack from Contracts, Loaders & Bridge | not started | `T-01`–`T-02` |
| | Phase 1 / Wave 1.2: Remove Sound Pack Pickers from UI & TV HUD | not started | `T-03` |
| | Phase 2 / Wave 2.1: Single Real WAV Bank Loader & Asset Curation [LOCAL] | not started | `T-04`–`T-05` (includes ffmpeg prep/slicing script) |
| | Phase 2 / Wave 2.2: Multi-Layer Engine & One-Shot Mixing | not started | `T-06` |
| | Phase 3 / Wave 3.1: Parity, PCK Size & Live Listening Check [LOCAL] | not started | `T-07` |
