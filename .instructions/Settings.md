# Studio / UI Settings Rules

Applies when adding or modifying a Studio/UI setting or control,
or changing React ↔ Godot settings synchronization.

## Placement Rule

Each setting has one canonical home:

- Picked from catalog & saved in scene → **Scenes**
  (full-screen visual picker)
- Hand-tuned (4 Pillars, Roll/Lock, chips, seeds) & saved in scene →
  **Workshop** (slide-over live-preview drawer)
- Device preference, not in scene → **Settings**
  (gear modal / TV & Devices modal)
- Ribbon / toolbar → live shortcuts only (never the sole home)

Surfaces:

- **Top Toolbar:** high-frequency live controls & 1-click launchers
- **Full-Screen `Scenes` Picker:** visual card discovery,
  vibe filters, community sharing, Surprise Mix
- **Live-Preview `Workshop` Drawer:** 4-pillar configuration
  (Stage & Look, Event & Finale, Toy Box, Camera & Drive)
  plus `?dev=1`-gated Dev Lab
- **Settings & TV / Devices Modal:** device preferences, remote
  pairing, Send to TV, TV Auto-Variety, Auto-Hide HUD, **Install Software** hub
  (`src/ui/settings/InstallSoftwareSection.tsx`) and local WS Studio bridge (`?host=ws://`)
- **3D Garage Showroom:** single car & pack editor on spinning turntable

Do not create a second home for an existing setting.
Consolidate duplicates into the canonical surface instead.

## Wiring & Performance Constraints

- Debounce structural settings before `bridge.loadPreset()` so React
  sliders stay instant without triggering rebuild storms
  (`src/godot/useGodotBridgeSync.ts`).
- Debounce color pickers (`src/ui/controls/VisualThemePicker.tsx`)
  before repainting track/scene textures, and keep `_track_tex_cache`
  bounded with LRU eviction in
  `tv-godot/src/rendering/track/track_materials.gd`.
- Use one canonical bridge path per setting; avoid overlapping
  setters back-to-back (e.g., `simSpeed` and `lightingMode` must not
  trigger both `setPhysicsConfig()` and their dedicated setters).
- Siren pulses have one source of truth:
  `sirenPulseSignal` → `bridge.pulseSiren()`. Do not call
  `bridge.pulseSiren()` directly elsewhere or mutate `sirenMode` on a
  conflicting timer.
- Respect `RenderQualityProfile.max_active_cars` tier caps.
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
  toddler-friendly slow motion.
