# T07: Unified 5-Tab Desktop Studio Inspector (`StudioInspector`)

- **Recommended Executing Agent:** `pro`
- **Execution Environment:** **Google AI Studio** (pure TypeScript/React)
- **Wave:** 2 (can run in parallel with T04, T05, T06, T08)
- **Dependencies:** T01, T02

## Objective

Create the unified right-side **Desktop Studio Inspector** (`src/ui/studio/StudioInspector.tsx`) and its refactored tab components (`FleetTab.tsx`, updated `TrackAndPackTab.tsx` → `TrackTab.tsx`, `PhysicsTab.tsx`, `VisualsTab.tsx` → `LookAndSoundTab.tsx`, `CameraDirectorTab.tsx`) so **every configuration option has exactly one home** with zero duplication across tabs.

## Scope & Exact Changes

1. **Create `src/ui/studio/StudioInspector.tsx`:**
   - Right docked panel (`fixed inset-y-0 right-0 z-30 w-full md:w-[420px]`), dark glass surface (`rgba(15, 23, 42, 0.94)`), `role="dialog" aria-label="Studio Inspector" data-testid="studio-inspector"`.
   - **Compact Header:** Title ("Studio Inspector"), active show name subtitle, Close button (`X`, `data-tv-autofocus="true"`).
   - **5-Tab Icon Rail (`InspectorTabId = 'fleet' | 'track' | 'physics' | 'look' | 'camera'`):**
     - `Fleet` (Car/Users icon)
     - `Track` (Route icon)
     - `Physics` (Gauge icon)
     - `Look` (Palette icon)
     - `Camera` (Camera icon)
   - **No crowded global quick-action bar or duplicated RecorderBar** bolted onto the top of every tab! Each tool lives in its exact logical tab (Nudge Pack → Physics; Recorder/Framing → Camera + Top Toolbar).

2. **Tab 1 — `src/ui/studio/FleetTab.tsx` (NEW):**
   - **Start Mode:** Pack Race vs One-by-One.
   - **Car Count:** `1..16` stepper (`- / +` + numeric badge).
   - **Driving Mode & Garage:** Auto / Simple / Expert selector (with concise control hints for Simple & Expert) + always-visible "Open Garage (Customize My Car)" button.
   - **Car Pack / Fleet Presets:** `FleetPicker` (using the fixed a11y markup from T01; clicking "Edit Pack" scrolls/expands the Pack Builder right below it!).
   - **Custom Pack Builder:** `PackBuilder` right inside FleetTab (finally reunited with `FleetPicker`!).

3. **Tab 2 — `src/ui/studio/TrackTab.tsx` (Refactored from `TrackAndPackTab.tsx`):**
   - **Track Seed & Replay:** `SeedLockControl` (moved here from `ShowTab`).
   - **Track Style:** `COURSE_PRESETS` 2-column grid + `CustomTrackSliders` when `trackStyleId === 'custom'`.
   - **Track Geometry:** `SliderGroup` with `TRACK_SLIDERS` (Lanes `1..10`, Side Rail Height, Rail Vault Threshold).
   - **Clear Translucent Plastic:** 3 toggles (Track Deck, Loops, Side Rails).
   - *(PackBuilder removed from here since it now lives in `FleetTab`.)*

4. **Tab 3 — `src/ui/studio/PhysicsTab.tsx` (Enhanced):**
   - **Pack Nudge Test Bar:** Compact 3-button row (`Hop`, `Bump`, `Boost`) calling `onNudgePack` — moved here from the old `StudioDrawer` header so it lives next to the physics sliders it tests!
   - **Quick Physics Styles:** `BUILTIN_PHYSICS_PRESETS` 2-column grid.
   - **Slider Groups:** `Speed & Playback`, `Mass & Bounce`, `Grip & Stability`.

5. **Tab 4 — `src/ui/studio/LookAndSoundTab.tsx` (Enhanced from `VisualsTab.tsx`):**
   - **Time of Day:** Day / Sunset / Night pills (using shared `applyLightingTheme` from T01).
   - **Visual Themes, Scene Colors & Lighting/Material Sliders:** `VisualsControl` (with debounced color pickers from T02).
   - **Audio & Sirens Section:**
     - Sound Pack (`Plastic Toy`, `Die-Cast Metal`, `Real Cars`).
     - Emergency Lights switch (`ON / OFF`) + Siren Mode (`Off`, `Smart`, `Always`) — with a subtle helper note if the current fleet has no emergency vehicles.
   - **Graphics Quality:** `GraphicsQualityControl` (`Low (TV)`, `Medium`, `High`, `Auto`).

6. **Tab 5 — `src/ui/studio/CameraDirectorTab.tsx` (Enhanced):**
   - **7 Camera Modes** (`1–7`).
   - **Custom Camera Rig** (Anchor, Motion, X/Y/Z Axes + Quick Angles, FOV, Look-Ahead, Orbit Speed, Reset Rig).
   - **Capture & Framing Section** (bottom card): Embeds `RecorderBar` (Viewport Framing `Fill / 16:9 / 9:16`, `Clean Mode (H)`, `Record (J)`).

## Constraints

- Zero feature removal; zero duplicated controls across the 5 tabs.
- Presentation-only React components (`AGENTS.md` §1).
- Do NOT delete `QuickDrawer.tsx` or `StudioDrawer.tsx` yet (that happens in `T09` once `App.tsx` is wired).

## Acceptance Criteria

- All 5 tabs render cleanly inside `StudioInspector` with clear visual hierarchy and zero duplication.
- Every single setting from `docs/settings-glossary.md` §3.2–§3.6 is accounted for.
- `npm run lint`, `npm test`, and `npm run build` pass.
