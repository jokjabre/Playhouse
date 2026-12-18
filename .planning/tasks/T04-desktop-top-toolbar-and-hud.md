# T04: Desktop Floating Top Toolbar & Unified HUD (`RaceHud` + `FpsCounter`)

- **Recommended Executing Agent:** `flash`
- **Execution Environment:** **Google AI Studio** (pure TypeScript/React)
- **Wave:** 2 (can run in parallel with T05, T06, T07, T08)
- **Dependencies:** T01

## Objective

Redesign `src/ui/hud/RaceHud.tsx` into a calm, desktop-first 3-zone floating toolbar (with clean `< md` mobile collapse), add a compact Capture Popover for 1-click desktop recording/framing, and fix the `FpsCounter` ↔ `hud-remote-paired-indicator` top-left overlap bug (`Finding #7`).

## Scope & Exact Changes

1. **Fix Top-Left Status Cluster overlap (`Finding #7`):**
   - Update `src/ui/hud/FpsCounter.tsx` (or expose an inline/slot prop or sibling layout) so the FPS pill and the `hud-remote-paired-indicator` badge render side-by-side in a shared top-left flex row instead of colliding at `fixed top-3 left-3`.
   - Keep `FpsCounter`'s isolated React state so 500 ms FPS updates still never re-render `App`.

2. **Redesign `src/ui/hud/RaceHud.tsx` as a Desktop-First 3-Zone Top Bar:**
   - Preserve full-screen left/right touch steering logic (`driveMode !== 'auto'`), `cleanRecordingMode` full-hide, and `cleanTvView` auto-hide (`hideBar`) behavior.
   - **Left Zone:** Reserved space for FPS + Remote Paired pill (do not overlap).
   - **Center Zone (Desktop `hidden md:flex` floating pill):**
     - **Active Show Button** (`data-testid="hud-show-badge"`): Opens **Shows & Community Panel** (`onOpenShows`).
     - **Playback Controls:** Play/Pause (`isPaused`, `onTogglePause`), Restart (`onRestart`), New Track (`data-testid="hud-new-track"`, `onShuffleTrack`).
     - **Speed Quick-Cycle Pill:** Shows current speed (`0.55× / 0.80× / 1.05×` or exact `simSpeed.toFixed(2)×`) and cycles through Slow / Normal / Fast on click (`onCycleSpeed`).
     - **Lighting Quick-Cycle Pill:** Shows Sun/Sunset/Moon icon + label and cycles `day → sunset → night` (`onCycleLighting`).
     - **Drive Mode Pill + Garage Shortcut:** Cycles `Auto / Simple / Expert` (`onCycleDriveMode`) + dedicated Garage icon button (`onOpenGarage`, always visible on desktop, highlighted when driving!).
   - **Right Zone (Tool Launcher Rail):**
     - **Camera Cycle Button** (`data-testid="hud-camera-cycle"`): Cycles camera mode (shows short label).
     - **Siren Cycle Button** (`data-testid="hud-siren-cycle"`): Shown when `hasEmergencyVehicles` is true.
     - **Mute Toggle** (`data-testid="hud-mute-toggle"`).
     - **Record & Capture Control** (Desktop):
       - 1-click Record / Stop button (`data-testid="hud-record-button"`) with live red dot + elapsed timer when recording.
       - Small chevron/settings trigger opening a compact **Capture Popover** (`Fill / 16:9 / 9:16` framing + `Clean Mode (H)` toggle).
     - **TV & Devices Button** (`data-testid="hud-tv-button"`): Opens `TvDevicesModal` (shows green indicator dot when remote is paired or TV code saved).
     - **Inspector Toggle Button** (`data-testid="hud-menu-button"`): Opens/closes the right-side `StudioInspector`.
   - **Mobile Fallback (`< md`):** Keep top bar uncluttered (Show Badge, Shuffle, Camera, Mute, Inspector Menu button); center quick-pills remain accessible inside the Inspector/Shows sheets.

3. **Keep `RaceHudProps` backward-friendly where practical** (or cleanly typed for `T09` integration — note that `App.tsx` will be wired in `T09`, so make any new props optional with sensible defaults so `npm run build` stays green right after `T04`!).

## Constraints

- Strictly presentation-only (`src/ui/` rules in `AGENTS.md`).
- Keep `pointer-events-none` on the root HUD container and `pointer-events-auto` on interactive clusters so canvas orbit-drag works seamlessly everywhere else.
- Maintain `data-hud-controls="true"` so touch steering ignores HUD taps.

## Acceptance Criteria

- Top-left FPS and Remote Paired badge never overlap.
- Desktop (`>= 768px`) displays the clean 3-zone toolbar with 1-click access to Shows, Transport, Speed, Lighting, Drive/Garage, Camera, Siren, Mute, Record/Capture Popover, TV & Devices, and Inspector.
- Mobile (`< 768px`) stays compact without wrapping into multiple cluttered rows.
- `npm run lint`, `npm test`, and `npm run build` pass.
