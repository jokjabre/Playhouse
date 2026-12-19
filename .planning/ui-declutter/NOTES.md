# Task T0.1 Baseline Snapshot

Date: 2026-12-19
Status: SUCCESS

## Verification Results
- `npm run lint`: PASS
- `npm test`: PASS (26 tests passed)
- `npm run build`: PASS (built successfully)

## File Line Counts
- `src/ui/hud/RaceHud.tsx`: 937 lines
- `src/App.tsx`: 914 lines
- `src/ui/menus/ShowsPanel.tsx`: 389 lines
- `src/ui/studio/CameraDirectorTab.tsx`: 310 lines
- `src/ui/studio/FleetTab.tsx`: 256 lines
- `src/ui/studio/LookAndSoundTab.tsx`: 217 lines
- `src/ui/studio/PackBuilder.tsx`: 273 lines
- `src/ui/studio/PhysicsTab.tsx`: 132 lines
- `src/ui/studio/RecorderBar.tsx`: 140 lines
- `src/ui/studio/SceneComposerSection.tsx`: 368 lines
- `src/ui/studio/SeedLockControl.tsx`: 144 lines
- `src/ui/studio/SliderGroup.tsx`: 48 lines
- `src/ui/studio/StudioInspector.tsx`: 244 lines
- `src/ui/studio/TrackTab.tsx`: 179 lines
- `src/ui/remote/TvDevicesModal.tsx`: 230 lines

## T1.1 — Create `SettingsModal` from `TvDevicesModal`
- **Model tier:** `pro`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Created `src/ui/settings/{SettingsModal,DisplayPerformanceSection,InterfaceSection,DevicesSection,GetAppSection,ResetSection}.tsx`; updated `src/App.tsx`, `src/ui/menus/ShowsPanel.tsx`, `src/ui/studio/LookAndSoundTab.tsx`, `src/ui/studio/StudioInspector.tsx`; deleted `src/ui/remote/TvDevicesModal.tsx`.
- **Deviations:** None (`RaceHud` still calls `onOpenTvModal` wired to `handleOpenSettings('devices')` until T1.3/W2; keyboard shortcuts verified against `src/rendering/inputController.ts`).

## T1.2 — FPS relocation
- **Model tier:** `flash`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Created `src/ui/hud/useRenderDiagnostics.ts`, `src/ui/hud/fpsPinPreference.ts`, `src/ui/hud/PinnedFpsBadge.tsx`, `src/ui/settings/DiagnosticsCard.tsx`; updated `src/App.tsx` (Set-based `diagListenersRef`), `src/ui/hud/RaceHud.tsx` (removed `fpsSlot`), `src/ui/settings/DisplayPerformanceSection.tsx`, `src/ui/settings/SettingsModal.tsx`; deleted `src/ui/hud/FpsCounter.tsx`.
- **Deviations:** None (`PinnedFpsBadge` also hides during `cleanRecordingMode`).

## T1.3 — Gear button + status dots
- **Model tier:** `flash`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Created `src/ui/hud/useLowFpsWarning.ts`; updated `src/ui/hud/RaceHud.tsx` (replaced `hud-tv-button` with `hud-settings-button`, added `hud-settings-remote-dot` and `hud-settings-perf-dot`, removed `hud-remote-paired-indicator`), `src/App.tsx` (wired `useLowFpsWarning`).
- **Deviations:** None.

## T2.1 — Decompose `RaceHud.tsx`
- **Model tier:** `pro`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green; `RaceHud.tsx` 945 → 183 lines)
- **Changes:** Created `src/ui/hud/{useTouchSteering.ts,useIsDesktop.ts,hudStyles.ts,HudLeftCorner.tsx,HudRibbon.tsx,HudRightCorner.tsx,CapturePopover.tsx}`; refactored `src/ui/hud/RaceHud.tsx`.
- **Deviations:** Removed 3 unused optional props (`simMode`, `onOpenDrawer`, `onPause`) from `RaceHudProps` (zero callers).

## T2.2 — New corner/ribbon arrangement
- **Model tier:** `pro`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Created `src/ui/hud/CameraSplitButton.tsx`; updated `src/types/index.ts` (`UiTier = 'live' | 'lineup' | 'workshop' | 'garage'`), `src/ui/hud/{HudLeftCorner,HudRibbon,HudRightCorner,CapturePopover,RaceHud}.tsx`, `src/App.tsx` (renamed handlers & updated all `'shows'`/`'inspector'` references).
- **Deviations:** None (`hud-garage-button` hidden when `driveMode === 'auto'`; mobile `< md` fallback buttons kept until W5).

## T3.1 — Lineup drawer shell + Library tab
- **Model tier:** `pro`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green; 1 transient timing flake in `godotBridge.test.ts` on first run passed cleanly on rerun)
- **Changes:** Created `src/ui/lineup/{LineupDrawer.tsx,LibraryTab.tsx}`; updated `src/App.tsx`, `src/ui/community/CommunityBrowser.tsx`, `src/ui/settings/{DevicesSection.tsx,SettingsModal.tsx}`; deleted `src/ui/menus/ShowsPanel.tsx`.
- **Deviations:** None (`CommunityBrowser` non-compact grid switched from `md:grid-cols-2` to `grid-cols-1` to fit 480px drawer).

## T3.2 — Now Playing rows
- **Model tier:** `pro`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Created `src/ui/lineup/{NowPlayingTab.tsx,LineupRow.tsx,surpriseMix.ts}` and `src/ui/controls/{scenePickerHelpers.ts,LocationPicker.tsx,RaceTypePicker.tsx,FinishTypePicker.tsx,TrackStylePicker.tsx,CarCountStepper.tsx,DriveModePicker.tsx,TimeOfDayPicker.tsx,VisualThemePicker.tsx,AudioSirensControl.tsx,PhysicsStylePicker.tsx}`; updated `src/ui/lineup/LineupDrawer.tsx` (default tab `'now'`), `src/App.tsx`, `src/ui/controls/VisualsControl.tsx`, `src/ui/studio/{SceneComposerSection,TrackTab,FleetTab,LookAndSoundTab,PhysicsTab}.tsx`.
- **Deviations:** None (`StudioInspector` tabs kept compiling via re-composed pickers until W4 deletes/trims them).

## T3.3 — Modified indicator & Save
- **Model tier:** `flash`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Created `src/ui/controls/ShowSaveBar.tsx`; updated `src/ui/lineup/LineupDrawer.tsx` (`lineup-footer` with `ShowSaveBar`), `src/App.tsx` (`baselineShow`, `stripVolatile`, `isModified`).
- **Deviations:** Extracted `ShowSaveBar` into `src/ui/controls/ShowSaveBar.tsx` for clean reuse in W4 Workshop header.

## T4.1 — Rename & restructure inspector → Workshop
- **Model tier:** `pro`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Moved `src/ui/studio/*.tsx` → `src/ui/workshop/` (`StudioInspector.tsx` → `WorkshopDrawer.tsx`), created `src/ui/workshop/TabContextHeader.tsx`, exported `WorkshopTabId = 'track' | 'cars' | 'physics' | 'look' | 'camera'`, wired `ShowSaveBar` + Lineup deep-links (`handleOpenLineupRow`) in `src/App.tsx`, `LineupDrawer.tsx`, `NowPlayingTab.tsx`.
- **Deviations:** None.

## T4.2 — Trim Workshop tabs to edit-only
- **Model tier:** `flash`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Created `src/ui/workshop/LookTab.tsx`; trimmed `src/ui/workshop/{TrackTab,FleetTab,PhysicsTab,CameraDirectorTab,WorkshopDrawer}.tsx` and `src/App.tsx`; deleted `src/ui/workshop/{LookAndSoundTab,SceneComposerSection,RecorderBar}.tsx`.
- **Deviations:** None.

## T5.1 — Mobile layout (< 768 px)
- **Model tier:** `flash`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green; Playwright Chromium screenshots verified at `375x667` and `768x1024`)
- **Changes:** Created `src/ui/hud/{HudMobileRibbon.tsx,HudOverflowSheet.tsx}` and 6 screenshots in `.planning/ui-declutter/screenshots/`; updated `src/ui/hud/{hudStyles.ts,HudRightCorner.tsx,RaceHud.tsx,HudRibbon.tsx,CameraSplitButton.tsx}`, `src/ui/settings/SettingsModal.tsx`, `src/ui/lineup/LineupDrawer.tsx`, `src/ui/workshop/WorkshopDrawer.tsx`.
- **Deviations:** None.

## T5.2 — Docs
- **Model tier:** `flash_lite`
- **Result:** PASS (`npm run lint`, `npm test` 26/26, `npm run build` green)
- **Changes:** Updated `docs/settings-glossary.md` (§2 surfaces, §2.1 placement rule, §3 New Home column).
- **Deviations:** None.

## T5.3 — Final verification
- **Date:** 2026-12-19
- **Verification Results:**
  - `npm run lint`: PASS (`tsc --noEmit`)
  - `npm test`: PASS (26/26 passed across `showPresets.test.ts`, `godotBridge.test.ts`, `firestoreRest.test.ts`)
  - `npm run build`: PASS (`vite build` + PWA precache 34 entries / 872.87 KiB)
  - `grep -rn "'shows'\|'inspector'\|StudioInspector\|ShowsPanel\|TvDevicesModal\|fpsSlot" src`: PASS (0 matches, exit 1)
  - `git diff --stat db31705..HEAD -- src/ui/remote/RemoteControllerView.tsx contracts/ src/godot/godotBridge.ts src/storage/ src/cloud/ tv-godot/`: PASS (completely empty)
- **Playwright Headless Smoke Test (`vite preview`, `1280x720`):**
  - App load (`hud-lineup-button`, `hud-workshop-button`, `hud-settings-button` visible): PASS (note: `cleanTvView` defaults to `true`, so if >5s elapses without pointer activity the HUD auto-hides with `data-hud-hidden="true"` and wakes on `pointermove`)
  - Open & close Lineup (`hud-lineup-button` → `lineup-close`): PASS
  - Open & close Workshop (`hud-workshop-button` → `workshop-close`): PASS
  - Open & close Settings (`hud-settings-button` → `settings-close`): PASS
  - `Escape` closes topmost overlay (Lineup, Workshop, Settings): PASS
  - Uncaught `pageerror`s: 0 (`[]`)
  - React/JS console errors: 0 (pre-existing `public/godot/playhouse.js` / `playhouse.pck` WASM engine booted in headless Chromium and logged pre-existing Godot/WebGL messages: `editor/movie_writer/*` & `PhysicsServer3D/2D` dummy warnings, GDScript `Image.create()` parse/compile errors in `res://src/ui/qr_matrix.gd:88` / `res://src/app/shader_warmup.gd:58` / `res://src/main.gd:0`, and Chromium WebGL `GPU stall due to ReadPixels` warnings).

## T5.4 — Human visual sign-off
- **Result:** APPROVED (all waves flipped to `done` in `.planning/PLAN-REGISTRY.md`).
- **Follow-up tweak:** Removed the `Loaded "<preset>"` status banner in `src/ui/lineup/LibraryTab.tsx` (now clears any prior status message instead of shifting layout).
