# Studio / UI Settings Rules

Applies when adding or modifying a Studio/UI setting or control,
or changing React ↔ Godot settings synchronization.

## Placement Rule

Each setting has one canonical home:

- Picked from catalog & saved in show → **Lineup**
  (left panel / modal)
- Hand-tuned (sliders, builders, rigs, seeds) & saved in show →
  **Workshop** (right docked inspector)
- Device preference, not in preset → **Settings**
  (gear modal / TV & Devices modal)
- Ribbon / toolbar → live shortcuts only (never the sole home)

Surfaces:

- **Top Toolbar:** high-frequency live controls & 1-click launchers
- **Shows & Community Panel (Lineup):** preset discovery,
  management, community sharing
- **Studio Inspector / Workshop:** deep show configuration and live
  tuning; tabs: Track, Cars (`FleetTab.tsx`), Physics, Look, Camera
- **Settings & TV / Devices Modal:** device preferences, remote
  pairing, Send to TV, TV Auto-Variety, Auto-Hide HUD, APK download
- **3D Garage Showroom:** custom pack & per-car editing

Do not create a second home for an existing setting.
Consolidate duplicates into the canonical surface instead.

## Wiring & Performance Constraints

- Debounce structural settings before `bridge.loadPreset()` (~160 ms).
  - Keeps React slider UI instant while preventing rebuild storms.
  - Structural inputs include `railHeight`, `trackLanes`, and
    `customTrack` sliders.
  - Wiring lives in `src/godot/useGodotBridgeSync.ts`.
- Debounce color pickers (`COLOR_PICKER_DEBOUNCE_MS = 120 ms` in
  `src/ui/controls/VisualsControl.tsx`) before repainting
  track/scene textures.
  - Cap `_track_tex_cache` (max 24 entries, LRU eviction) in
    `tv-godot/src/rendering/track/track_materials.gd`.
- Use one canonical bridge path per setting; avoid overlapping
  setters back-to-back.
  - Example: `simSpeed` and `lightingMode` must not trigger both
    `setPhysicsConfig()` and `setSimSpeed()` / `setLightingMode()`.
- Siren pulses have one source of truth:
  - `sirenPulseSignal` → `bridge.pulseSiren()`
  - Do not also call `bridge.pulseSiren()` directly.
  - Do not mutate `activeShow.sirenMode = 'continuous'` on a
    conflicting timer.
- Respect quality-tier car caps:
  - `RenderQualityProfile.max_active_cars` caps to 10 (Performance)
    or 8 (Ultra-Low).
- Remove obsolete legacy fields when replacing a contract cleanly
  (update `contracts/`, `src/`, and `tv-godot/` together in one change).

## UX & Settings Discipline

Target audience: kids/toddlers picking visually and parents making
quick setups.

- Prefer curated profiles/themes over raw physics/shader knobs
  (keep dev calibration labs behind `?dev=1`).
- Derive car handling from chassis; avoid hidden stats on cosmetic
  parts or per-car micro-tuning sliders.
- Keep playback speed in clean human multipliers, including
  toddler-friendly slow motion (`0.25×`–`1.5×`).
