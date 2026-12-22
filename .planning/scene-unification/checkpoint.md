# Scene Unification Checkpoint

- **Last Completed Task**: `T-14` (Phase 4 / Wave 4.2 — Streamlined `3D Garage`, Single Live-Preview 4-Pillar `WorkshopDrawer`, HUD & `App.tsx` v5 Wiring)
- **Phase Status**: Phase 4 complete (Waves 4.1 & 4.2 both `finished`). Paused for user git push & continuation approval before Phase 5.
- **Next Task**: `T-15` (Phase 5 / Wave 5.1 — Unit Tests, Parity Scripts & CI Alignment)

## Summary of Phase 4 Changes (T-12..T-14)
- **T-12 (Wave 4.1 — Scenes & Remote)**:
  - Created `src/ui/scenes/SceneVisualCard.tsx`, `src/ui/scenes/surpriseMix.ts`, `src/ui/scenes/ScenesOverlay.tsx` (full-screen visual grid, Vibe filters, Surprise Mix, Auto-Variety, JSON import/export, Community browser, background paused while open), and `src/ui/remote/RemoteSceneCard.tsx`.
  - Migrated `RemoteControllerView.tsx`, `CommunityBrowser.tsx`, and `PublishShowModal.tsx` to v5 `Scene` / `Finale` contracts; removed legacy lineup/preset components.
- **T-13 (Wave 4.2 — 3D Garage)**:
  - Streamlined `GarageDrawer` / `GarageInspector` to 2 tabs (`Body & Paint`, `Wheels & Emergency`), single `SlotMode` selector (`fixed` | `random-paint` | `random-car` | `random-racer` | `random-emergency`), and unified `emergencyGear`.
  - Deleted `FieldModeToggle.tsx`, `PackBuilder.tsx`, and `FleetTab.tsx`.
- **T-14 (Wave 4.2 — Workshop, Controls, HUD & App)**:
  - Replaced `FinishTypePicker.tsx` with `FinalePicker.tsx`; updated `scenePickerHelpers.ts`, `LocationPicker.tsx`, `RaceTypePicker.tsx`, `TrackStylePicker.tsx`, `CustomTrackSliders.tsx`, `FleetPicker.tsx` (using `resolveFleetBaseRoster`), `VisualThemePicker.tsx` (7 catalog Look Themes + Clear Track badge + 120ms debounced Track Color), `PhysicsStylePicker.tsx` (5 Physics Profiles + `0.25×–1.5×` speed presets), `AudioSirensControl.tsx` (catalog `soundPacks`), `SceneSaveBar.tsx` (with live mini `SceneVisualCard`), and `physicsLab/sliderDefs.ts`.
  - Built 4-pillar `WorkshopDrawer.tsx` (`StageLookSection.tsx`, `EventFinaleSection.tsx`, `ToyBoxSection.tsx`, `CameraDriveSection.tsx`, `PillarHeader.tsx`, `?dev=1`-gated `DevLabSection.tsx`) with per-pillar Roll/Lock and global Roll Unlocked; deleted obsolete `TrackTab.tsx`, `PhysicsTab.tsx`, `LookTab.tsx`, `CameraDirectorTab.tsx`, `TabContextHeader.tsx`, `ShowSaveBar.tsx`, `VisualsControl.tsx`.
  - Updated `RaceHud.tsx`, `HudLeftCorner.tsx` (`Scenes` button), `HudRibbon.tsx`, `HudMobileRibbon.tsx`, `HudOverflowSheet.tsx`, `hudStyles.ts` (`Auto`), and rewrote `src/App.tsx` for v5 `Scene`/`Finale` state, storage, cloud, and Godot bridge wiring.

## Last Verification Commands & Results
- `npx tsc --noEmit` (all non-test `src/` files): **PASS** (`0` errors; remaining errors are strictly inside the 3 pre-Phase-5 test files scheduled for `T-15`: `src/entities/carSlotResolver.test.ts`, `src/godot/godotBridge.test.ts`, `src/storage/showPresets.test.ts`).
- `npm run build` (`compile_applet`): **PASS**.
- `bash ./scripts/gis-godot.sh build-web`: **PASS** (`public/godot/playhouse.js`, `.wasm`, `.pck` exported from Godot 4.4.1-stable; `public/godot/` is gitignored).
- Live Chromium verification (`playwright-cli` at `1440x900` on `http://localhost:3000/?dev=1` and `http://localhost:3000/?remote=TEST99`):
  - **PASS** with **0 console/page errors** and Godot Engine v4.4.1 WebGL 2.0 running live.
  - Verified live 3D Over Sea scene + HUD, `ScenesOverlay` (9 built-in cards, `body[data-state="paused"]` while open, Vibe filters `All=9` / `Police=4`), `WorkshopDrawer` (4 pillars + Dev Lab + Roll/Lock + sticky `SceneSaveBar`), `3D Garage` (2 tabs `Body & Paint` / `Wheels & Emergency`, single `SlotMode`), and Phone Remote (`?remote=TEST99`, 9 visual `RemoteSceneCard`s, zero Godot assets loaded).
  - Visual polish applied from screenshot critique: shortened Workshop header subtitle, prevented Look Theme title truncation, and compacted FleetPicker siren badges so fleet names fit cleanly.

## Notes / Follow-Ups for Phase 5
- Environment is a cloud/ephemeral sandbox (no Docker, no local git repo); using GitHub action button for push checkpointing between phases.
- **Visual note from 3D Garage screenshot (`v3-garage.png`)**: In the Godot 3D Garage showroom (`tv-godot/src/rendering/garage/garage_showroom.gd`), a wheel mesh appeared detached above the car and the car body looked dark charcoal instead of red; inspect & fix during Phase 5 visual smoke pass (`T-19`) if caused by v5 shader/material wiring.
- Ready to begin Phase 5 (`T-15`..`T-19`: TS/Godot unit tests, `check-parity.mjs`, CI workflow, `Finale` template/doc renames, `CATALOG.md` sync, and full verification pass) upon user approval.
