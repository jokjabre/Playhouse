# Studio / UI Settings Rules

Applies when adding or modifying a Studio/UI setting or control,
or changing React ↔ Godot settings synchronization.

## Placement Rule

Each setting has one canonical home:

- Picked from catalog, Mix Recipe locks & saved in scene → **Pick & Play**
  (full-screen visual picker overlay, `ToyboxDeck`)
- Raw physics, visual/lighting, custom colors, custom track pieces, event/finale rules, custom camera rig, sirens & seeds →
  **Design Studio** (Settings-toggled power-user slide-over drawer, off by default via `designStudioEnabled`)
- Device preference, not in scene → **Settings**
  (gear modal / Settings & Devices modal)
- Play HUD bottom bar → high-frequency live shortcuts only (never the sole home)

Surfaces:

- **Play HUD (`PlayHud`):** 10-foot TV bottom dock with 4 large primary shortcuts (`Shows`, `Pause`, `Next`, `Mute`) plus a compact `More` button opening a quick popover for secondary live controls (`Cam`, `Replay` [tap = same setup on fresh track, hold ~0.55s = Pin Setup], `Speed`, `Drive`, `Prev Race` when history exists, `Siren Pulse` when emergency vehicles exist, plus `Design Studio` when enabled; quiet desktop `F9` shortcut toggles Design Studio without exposing a button on `Pick & Play`), larger top-left scene badge (`Stage`, `Cars`, `Lighting`), and top-right status strip (Remote pill hidden unless active/paired; split **Record** pill + `RecordPopover` when recording is supported on Web or Linux PC Host; Fullscreen & Settings)
- **Full-Screen `Pick & Play` Overlay (`ToyboxDeck`):** 10-foot visual picture-card discovery on `Scenes` (curated starter shows + user/favorite scenes, dynamic hiding of empty filter chips, one-click/OK instant launch, and a quiet `Mix Your Own →` cue instead of the full mix bar) plus a persistent **Live Mix Strip** (active lock chips, `Roll Unlocked`, `Pin Setup`, `Unlock All`, inline `Save Mix`) on the builder tabs: Events, Worlds, Car Packs (unified All: Random → My → Favorites → Built-in, Community separate; Car Size, Car Count, Chassis Lock, and AI Behavior overrides), Tracks (Track Type + Hazards toggle chips + Track Style + meter Width chips + `New Track Seed`), and Look & Feel (`VisualsConfigData` + gated `trackVisualHints`). Picking a concrete option auto-locks it; choosing `Random` unlocks it to roll fresh
- **Power-User `Design Studio` Drawer (`DesignStudioDrawer`):** single-scroll collapsible accordion drawer toggled via `Settings → Interface → Enable Design Studio` (off by default; desktop power users may also toggle it quietly via `F9`); mounts `StudioTuningLabPanel` (pure Physics Calibration routed to `set_physics_config`, Visual & Lighting Calibration + `Surface`/`Sky` colors routed to `set_visuals_config`, Live Pack Nudge & Reset), `StudioTrackEventSection` (meter sliders for Track Width, Side Rail Height, Car Width; dynamic `TrackTypeMeta.tunables`; Custom Track Pieces; Event Rules & Finale Config), `StudioCameraExtrasSection` (Custom Camera & Drive Camera, Sirens & Emergency Lights), plus the Seed Bar and Save / Save As / JSON / Publish footer (saves active `locks` from `ShowDirector.mix_recipe`)
- **Settings & Devices Modal (`SettingsModalOverlay`):** device preferences (including `Enable Design Studio` and aligned quality modes `auto | ultra | high | medium | low`), remote pairing, Auto-Roll Between Rounds (Mix Unlocked Options), Auto-Hide HUD, and streaming status; the Web Portal's **Install Software** hub lives at `src/ui/settings/InstallSoftwareSection.tsx`
- **3D Garage Showroom (`GarageUiOverlay`):** single car & pack editor on spinning turntable with per-car attribute lock/random toggles (`CustomFleetSlot.randomFields`)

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
