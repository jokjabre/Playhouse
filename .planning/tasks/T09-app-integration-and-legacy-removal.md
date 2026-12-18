# T09: `App.tsx` Integration, State Wiring & Legacy Drawer Removal

- **Recommended Executing Agent:** `pro`
- **Execution Environment:** **Google AI Studio** (pure TypeScript/React + Node tests)
- **Wave:** 3 (sequential after Wave 2 completes)
- **Dependencies:** T02, T04, T05, T06, T07, T08

## Objective

Wire the new desktop-first UI surfaces (`RaceHud` toolbar, `ShowsPanel`, `StudioInspector`, `TvDevicesModal`, upgraded `GarageDrawer`) into `src/App.tsx`, update `UiTier` / panel state cleanly, verify all keyboard shortcuts, and remove the obsolete `QuickDrawer.tsx`, `StudioDrawer.tsx`, `ShowTab.tsx`, `TrackAndPackTab.tsx`, and `VisualsTab.tsx`.

## Scope & Exact Changes

1. **Update `UiTier` / overlay state in `src/types/index.ts` & `src/App.tsx`:**
   - Replace the old `'drawer' | 'studio'` two-drawer flow with clean, non-overlapping desktop panel states:
     - Keep `UiTier` compatible with `GodotViewport` / `useGodotBridgeSync` (e.g., `'live' | 'shows' | 'inspector' | 'garage'` or keep `'drawer'`/`'studio'` mapped cleanly so `uiTier !== 'live'` still pauses manual driving input and activates spatial navigation). Check all references to `UiTier` across `src/` before renaming!
   - Add `tvModalOpen` boolean state for `TvDevicesModal` (closing cleanly on `Esc` via `handleCloseOverlay` in `App.tsx`, just like `pairModalOpen` and `publishModalOpen`).

2. **Wire all new Top Toolbar callbacks in `src/App.tsx`:**
   - `onOpenShows`: opens `ShowsPanel`.
   - `onOpenInspector` (or toggle): opens/closes `StudioInspector`.
   - `onOpenTvModal`: opens `TvDevicesModal`.
   - `onOpenGarage`: opens `GarageDrawer` directly (1-click, even if `driveMode === 'auto'`).
   - `onCycleSpeed`: cycles `0.55 → 0.80 → 1.05 → 0.55`.
   - `onCycleLighting`: cycles `day → sunset → night → day` using shared `applyLightingTheme` from T01.
   - `onCycleDriveMode`: cycles `auto → simple → expert → auto`.
   - Pass recorder props (`viewportFraming`, `cleanRecordingMode`, `recorderSupported`, `recorderStatus`, `recordedSeconds`, `onChangeFraming`, `onToggleCleanMode`, `onStartRecord`, `onStopRecord`) to `RaceHud` AND `StudioInspector`.
   - Pass `isRemotePaired` and `hasSavedTvCode` so the Top Toolbar TV button and Top-Left status cluster show live connection state.

3. **Keep `RaceHud` visible while side panels are open on Desktop (optional ergonomics check):**
   - On desktop, clicking toolbar buttons while `StudioInspector` or `ShowsPanel` is open feels natural if the toolbar stays accessible (or closes the opposite panel when switching between Shows and Inspector so the center 3D viewport stays wide open!). Ensure `Esc` closes the topmost modal/panel back to `'live'`.

4. **Lazy-load heavy panels (`StudioInspector`, `ShowsPanel`, `TvDevicesModal`, `GarageDrawer`, `PublishShowModal`, `TvPairModal`):**
   - Keep `RemoteRouteApp` (`/?remote=CODE`) 100% isolated from `GodotViewport` and all desktop studio panels (`AGENTS.md` §1 Phone Remote Exclusion).

5. **Remove obsolete legacy files:**
   - Delete `src/ui/menus/QuickDrawer.tsx`
   - Delete `src/ui/studio/StudioDrawer.tsx`
   - Delete `src/ui/studio/ShowTab.tsx` (superseded by `ShowsPanel.tsx`)
   - Delete `src/ui/studio/TrackAndPackTab.tsx` (superseded by `TrackTab.tsx`)
   - Delete `src/ui/studio/VisualsTab.tsx` (superseded by `LookAndSoundTab.tsx`)
   - Verify zero dangling imports across `src/`.

## Verification

Run all three mandatory root PWA checks (`AGENTS.md` §5):
```bash
npm run lint
npm test
npm run build
```

## Acceptance Criteria

- Zero TypeScript, ESLint, or Vite build errors.
- Every feature listed in `docs/settings-glossary.md` §3 is reachable in the running app with zero duplication.
- Keyboard shortcuts (`P`, `R`, `N`, `C`, `1–7`, `H`, `J`, `M`, `S`, `Esc`) all work as expected.
- `/?remote=CODE` bundle still never imports `GodotViewport` or Godot assets.
- All obsolete legacy drawer files are cleanly removed.
