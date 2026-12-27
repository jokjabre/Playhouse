# Studio / UI Settings Rules

Applies when adding or modifying a Studio/UI setting or control,
or changing React ↔ Godot settings synchronization.

## Placement Rule

Each setting has one canonical home:

- Picked from catalog & saved in scene → **Pick & Play**
  (full-screen visual picker overlay, `ToyboxDeck`)
- Raw physics, visual/lighting, custom colors, custom track pieces, event/finale rules, custom camera rig, sirens, pillar locks & seeds →
  **Design Studio** (Settings-toggled power-user slide-over drawer, off by default via `designStudioEnabled`)
- Device preference, not in scene → **Settings**
  (gear modal / Settings & Devices modal)
- Play HUD bottom bar → high-frequency live shortcuts only (never the sole home)

Surfaces:

- **Play HUD Bottom Bar (`PlayHud`):** high-frequency live controls & 1-click launchers (`Pick & Play`, `Pause`, `Next`, `Shuffle`, `Cam`, `Speed`, `Drive`, plus `Design Studio` when enabled)
- **Full-Screen `Pick & Play` Overlay (`ToyboxDeck`):** visual card discovery across Scenes, Events, Worlds, Car Packs, Tracks, Look & Feel, vibe filters, community sharing, and Surprise Mix
- **Power-User `Design Studio` Drawer (`DesignStudioDrawer`):** single-scroll collapsible accordion drawer toggled via `Settings → Interface → Enable Design Studio` (off by default); mounts `StudioTuningLabPanel` (Physics Calibration, Visual & Lighting Calibration + Custom Colors, Live Pack Nudge & Reset), `StudioTrackEventSection` (Custom Track Pieces, Event Rules & Finale Config), `StudioCameraExtrasSection` (Custom Camera & Drive Camera, Sirens & Emergency Lights, Pillar Locks & Roll), plus the Seed Bar and Save / Save As / JSON / Publish footer
- **Settings & Devices Modal (`SettingsModalOverlay`):** device preferences (including `Enable Design Studio`), remote pairing, TV Auto-Variety, Auto-Hide HUD, and streaming status; the Web Portal's **Install Software** hub lives at `src/ui/settings/InstallSoftwareSection.tsx`
- **3D Garage Showroom (`GarageUiOverlay`):** single car & pack editor on spinning turntable

Do not create a second home for an existing setting.
Consolidate duplicates into the canonical surface instead.

## Wiring & Performance Constraints

- Debounce structural rebuilds and color edits in the Godot Host UI so sliders
  stay instant without triggering rebuild storms; keep `_track_tex_cache`
  bounded with LRU eviction in
  `tv-godot/src/rendering/track/track_materials.gd`.
- Use one canonical `ShowDirector` setter per setting; avoid overlapping
  setters back-to-back.
- Siren pulses have one source of truth through `ShowDirector`. Do not mutate
  `sirenMode` on a conflicting timer.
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
