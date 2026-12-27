# Plan: Design Studio Simplification

## Goal & Confirmed Decisions

Replace the current 4-pillar **Design Studio** tabs (`Stage`, `Event`, `Toy Box`, `Camera`) — removing only the high-level pickers that already exist in **Pick & Play** (`ToyboxDeck`) and the **Play HUD** — with a single unified, power-user **Design Studio** drawer built around the current **Tuning Lab** (`StudioTuningLabPanel`) and retaining **all** advanced/Studio-only controls. Keep the **"Design Studio"** name and hide it behind a single toggleable Settings option (off by default).

### Confirmed Decisions

1. **Zero dropped advanced controls** — organize the drawer into a single unified `ScrollContainer` (no nested scroll containers, no 4-pillar tab bar) of consistent collapsible accordion sections:
   - **Expanded by default (Tuning Lab core):**
     1. **Physics Calibration** — all 19 raw physics sliders/toggles (120ms debounced `ShowDirector.set_physics_config`)
     2. **Visual & Lighting Calibration** — all 9 shader/lighting sliders **+** the 3 **Custom Colors** (`Track Color`, `Ocean Color`, `Sky Color` pickers + `Reset Colors to Theme`), all routed through the same canonical 120ms debounced `set_physics_config` path
     3. **Live Pack Nudge & Reset** — `Drop`, `Rail Kick`, `Speed Pulse`, and `Reset Tuning to Profile`
   - **Collapsed by default (advanced scene & rig overrides):**
     4. **Custom Track Pieces** — 10 piece sliders (`Slopes`..`Broken Track`), exact `Length` (`100m`–`1000m`), `Elevation Profile` (`Any` + catalog elevations), + `Reset` (175ms debounced structural rebuild)
     5. **Event Rules & Finale Config** — dynamic controls from `EventMeta.tunables` / `default_rule_config` and `FinaleMeta.default_finale_config` (175ms debounced structural rebuild)
     6. **Custom Camera & Drive Camera** — `Anchor`, `Motion`, 6 custom camera axis sliders (`Side Offset`, `Height`, `Distance`, `FOV`, `Orbit Speed`, `Look Ahead`), `Reset Rig`, + `Drive Camera` (`Close` / `Far` / `Hood`) (live non-structural edits)
     7. **Sirens & Emergency Lights** — `Siren Mode` (`Off` / `Smart` / `On`) + `Emergency Lights` toggle (live non-structural edits)
     8. **Pillar Locks & Roll** — 4 lock chips (`Stage`, `Event`, `Toy Box`, `Camera`) + `Roll Unlocked` using `SurpriseMix.apply_surprise_mix(...)`
2. **Keep Drawer Footers:**
   - Keep the **Seed Bar** (current seed `#`, `Lock Seed`, `Replay`, custom seed input + `Apply`).
   - Keep the **Save / Save As / JSON / Publish** bar (plus `PublishModal`, also used by Garage).
3. **Remove Only Duplicated Pick & Play / HUD Pickers:**
   - Remove the 4 old pillar panels (`StudioStagePanel`, `StudioEventPanel`, `StudioToyboxPanel`, `StudioCameraPanel` + `.gd.uid` files) whose top-level pickers (Stage, Time of Day, Look Theme, Event Type, Finale, Track Style presets, Car Pack + 3D Garage + Car Count, Physics Profile, Sound Pack, Playback Speed, Camera Mode chips, Drive Mode chips) already live in Pick & Play and the Play HUD.
4. **Toggle & Conditional Visibility (`DevicePrefs` + `SettingsInterfaceTab` + `PlayHud` + `DeckScenesTab` + `HostUiShell`):**
   - Reuse the `Settings → Interface` parent/power-user toggle, cleanly renaming `advancedTuningUnlocked` → `designStudioEnabled` (default `false`), labeled **"Enable Design Studio"**.
   - **Bottom bar (`PlayHud`)**: Show `"Design Studio"` (`_btn_studio`) **only** when enabled (and controls are visible); re-wire horizontal focus neighbors whenever toggled.
   - **Pick & Play → Scenes (`DeckScenesTab`)**: Show `"Customize in Studio"` on scene cards **only** when enabled; tighten card height (`250px` vs `294px`) when hidden; update the `My Scenes` empty-state hint accordingly.
   - **Navigation safety (`HostUiShell`)**: Block `open_surface(SURFACE_DESIGN_STUDIO)` while disabled, and if toggled off while `SURFACE_DESIGN_STUDIO` is active or underneath another surface (e.g. Settings), strip it from `_nav_stack` and hide the panel so Back never returns to a disabled Studio.

## Task Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  0  |   9   |     4      | **13** |
|  LOCAL   |  0  |   0   |     0      | **0** |

---

## Phase 1: Settings Toggle & Visibility Gating

### Wave 1.1: Device Preference & Settings UI

- [T-01] Rename pref to `designStudioEnabled` in `DevicePrefs` - **[CLOUD] [flash_lite]**
  In `tv-godot/src/app/device_prefs.gd`, rename `KEY_ADVANCED_TUNING_UNLOCKED` to `KEY_DESIGN_STUDIO_ENABLED = "designStudioEnabled"`, and rename `get_advanced_tuning_unlocked` / `set_advanced_tuning_unlocked` to `get_design_studio_enabled(fallback: bool = false) -> bool` and `set_design_studio_enabled(enabled: bool) -> bool`. Update `tv-godot/tests/test_user_library_store.gd` to assert the renamed getters/setters and reload persistence.

- [T-02] Update Settings toggle copy and signals for Design Studio - **[CLOUD] [flash]**
  In `tv-godot/src/ui/settings/settings_interface_tab.gd`, rename signal `advanced_tuning_changed(unlocked: bool)` to `design_studio_enabled_changed(enabled: bool)`, wire `_design_studio_row` to `DevicePrefs.get_design_studio_enabled` / `set_design_studio_enabled`, and update card subtitle, warning banner, toggle label (`"Enable Design Studio"`), and toast copy to describe enabling Design Studio in the bottom bar and scene cards for power-user physics, lighting, track, camera, and rule tuning. In `tv-godot/src/ui/settings/settings_modal_overlay.gd`, relay `design_studio_enabled_changed` to `_host_shell.notify_design_studio_enabled_changed(enabled)`.

### Wave 1.2: HUD, Pick & Play, and Shell Gating

- [T-03] Gate Design Studio button in `PlayHud` bottom bar - **[CLOUD] [flash]**
  In `tv-godot/src/ui/host/play_hud.gd`, add `var _studio_enabled: bool = false` and `func set_studio_enabled(enabled: bool) -> void`. Start `_btn_studio.visible = false` in `_build_bottom_action_bar()`. In both `set_studio_enabled()` and `set_controls_visible()`, set `_btn_studio.visible = _controls_visible and _studio_enabled` and call `_wire_action_bar_focus()` when `_studio_enabled` changes so focus wrapping cleanly excludes `_btn_studio` while hidden.

- [T-04] Gate `"Customize in Studio"` on `DeckScenesTab` and wire through `ToyboxDeck` - **[CLOUD] [flash]**
  In `tv-godot/src/ui/host/deck_scenes_tab.gd`, add `var _studio_enabled: bool = false` and `func set_studio_enabled(enabled: bool) -> void` (rebuilding grid if changed). In `_build_scene_card()`, only add the `"Customize in Studio"` button when `_studio_enabled` is true, and adjust card `custom_minimum_size.y` (`294.0` when enabled, `250.0` when disabled). Update `_resolve_empty_message()` for `"my_scenes"` to reflect whether Design Studio is enabled. In `tv-godot/src/ui/host/toybox_deck.gd`, accept `device_prefs` in `bind_runtime()`, initialize `_scenes_tab.set_studio_enabled(device_prefs.get_design_studio_enabled(false))`, and expose `set_design_studio_enabled(enabled: bool)` forwarding to `_scenes_tab`.

- [T-05] Enforce Design Studio gating and nav-stack cleanup in `HostUiShell` and `main.gd` - **[CLOUD] [flash]**
  In `tv-godot/src/ui/host/host_ui_shell.gd`:
  - Rename `advanced_tuning_changed` / `_advanced_tuning_unlocked` / `notify_advanced_tuning_changed` to `design_studio_enabled_changed` / `_design_studio_enabled` / `notify_design_studio_enabled_changed(enabled: bool)`.
  - In `bind_runtime(ctx)`, read `_device_prefs.get_design_studio_enabled(false)` and sync `_play_hud.set_studio_enabled(_design_studio_enabled)` and mounted panels.
  - Guard `open_surface(SURFACE_DESIGN_STUDIO, ...)` and `_on_hud_studio_pressed()` with `if not _design_studio_enabled: return`.
  - In `notify_design_studio_enabled_changed(enabled: bool)`: sync `_play_hud.set_studio_enabled(enabled)`, forward `set_design_studio_enabled` / `notify_design_studio_enabled_changed` to mounted panels, and when `not enabled`, strip `SURFACE_DESIGN_STUDIO` from `_nav_stack` (calling `close_surface()` if active, or erasing its entry and hiding the panel if underneath another surface like Settings).
  In `tv-godot/src/main.gd`: update startup notification to `notify_design_studio_enabled_changed`, and remove the dead `_studio_drawer.open_garage_requested` connection and `_on_studio_open_garage_requested()`.

---

## Phase 2: Unified Power-User Design Studio Drawer

### Wave 2.1: Shared Accordion & Modular Studio Sections

- [T-06] Create shared collapsible section helper `StudioAccordion` - **[CLOUD] [flash_lite]**
  Create `tv-godot/src/ui/studio/studio_accordion.gd` (`class_name StudioAccordion extends RefCounted`) providing `static func make_section(title: String, accent: Color, expanded: bool, scroll: ScrollContainer = null, on_toggled: Callable = Callable()) -> Dictionary` returning `{"panel", "header", "body"}` with the Bright Playful Toybox collapsible panel styling (`▼`/`▶` indicator, `FocusHelper.ensure_visible_on_focus`) and `static func make_compact_slider(...)` so all Design Studio sections share one clean visual language without duplicating boilerplate.

- [T-07] Adapt `StudioTuningLabPanel` for single-scroll mounting and integrate Custom Colors - **[CLOUD] [flash]**
  In `tv-godot/src/ui/studio/studio_tuning_lab_panel.gd`:
  - Replace the internal `ScrollContainer` with a root `VBoxContainer` (`set_scroll_container(scroll: ScrollContainer)` for `ensure_visible_on_focus`) so `DesignStudioDrawer` owns one unified scroll area with zero nested scroll conflicts.
  - Reuse `StudioAccordion.make_section(...)` for **Physics Calibration**, **Visual & Lighting Calibration**, and **Live Pack Nudge & Reset** (all expanded by default).
  - Add the 3 **Custom Colors** (`Track Color`, `Ocean Color`, `Sky Color` `ColorPickerButton` rows + `Reset Colors to Theme`) inside **Visual & Lighting Calibration**, routing color changes through the existing 120ms `_queue_tuning_patch()` canonical `set_physics_config` path and keeping `Reset Colors to Theme` separate from `Reset Tuning to Profile`.
  - Expose public `func flush_pending_edits() -> void` calling `_flush_pending_patch()`.
  - Update the top banner copy so it fits cleanly inside `"Design Studio"` (e.g., `"Power-User Studio — Live physics, visuals, track, rules, camera & seed controls."`).

- [T-08] Extract `StudioTrackEventSection` (Custom Track Pieces + Event Rules & Finale Config) - **[CLOUD] [flash]**
  Create `tv-godot/src/ui/studio/studio_track_event_section.gd` (`class_name StudioTrackEventSection extends VBoxContainer`) emitting `scene_edited(next_scene: SceneTypes.SceneData, structural: bool)`:
  - Builds two collapsed-by-default `StudioAccordion` sections:
    1. **Custom Track Pieces**: 10 piece sliders (`Slopes`, `Straights`, `Hills`, `Jumps`, `Loops`, `Turns`, `Helixes`, `Narrowings`, `Holes`, `Broken Track`), exact `Length` slider (`100m`–`1000m`, step `10`), `Elevation Profile` chips (`Any` + catalog elevations), and `Reset` button. Editing any piece/length/elevation sets `overrides["customTrack"]` and `trackStyleId = "custom"` and emits `scene_edited(next, true)`.
    2. **Event Rules & Finale Config**: Dynamic controls derived from `EventMeta.tunables` / `default_rule_config` and `FinaleMeta.default_finale_config` (`int`, `float`, `bool`, `enum`/`select`), emitting `scene_edited(next, true)`.
  - Exposes `refresh(scene: SceneTypes.SceneData, catalog: SceneCatalogLoader.SceneCatalogData)` and `set_scroll_container(scroll: ScrollContainer)`.

- [T-09] Extract `StudioCameraExtrasSection` (Custom Camera, Drive Camera, Sirens & Pillar Locks) - **[CLOUD] [flash]**
  Create `tv-godot/src/ui/studio/studio_camera_extras_section.gd` (`class_name StudioCameraExtrasSection extends VBoxContainer`) emitting `scene_edited(next_scene: SceneTypes.SceneData, structural: bool)`, `drive_camera_changed(drive_cam: String)`, and `roll_unlocked_requested(locked_pillars: Dictionary)`:
  - Builds three collapsed-by-default `StudioAccordion` sections:
    1. **Custom Camera & Drive Camera**: `Anchor` chips (`Pack`, `Lead Car`, `Player`, `Track Side`), `Motion` chips (`Follow`, `Orbit`, `Pass By`), 6 axis sliders (`Side Offset`, `Height`, `Distance`, `FOV`, `Orbit Speed`, `Look Ahead`), `Reset Rig` button (auto-switches `cameraMode` to `"custom"` on edit), plus `Drive Camera` chips (`Close`, `Far`, `Hood`).
    2. **Sirens & Emergency Lights**: `Siren Mode` chips (`Off`, `Smart`, `On`) and `Emergency Lights` toggle.
    3. **Pillar Locks & Roll**: 4 lock toggle chips (`Stage`, `Event`, `Toy Box`, `Camera`) and `Roll Unlocked` button emitting `roll_unlocked_requested(_locked_pillars.duplicate())`.
  - Exposes `refresh(scene: SceneTypes.SceneData, drive_cam: String)` and `set_scroll_container(scroll: ScrollContainer)`.

### Wave 2.2: Assemble `DesignStudioDrawer` & Delete Obsolete Pillar Panels

- [T-10] Refactor `DesignStudioDrawer` to assemble unified scrollable drawer with Seed Bar and Save/Publish footer - **[CLOUD] [flash]**
  In `tv-godot/src/ui/studio/design_studio_drawer.gd`:
  - Remove the 5-tab bar (`TAB_*`, `TAB_SPECS`, `_tab_buttons`, `_tab_row_controls`), `_pillar_bar`, `"Roll All"` header button, `open_garage_requested` signal, and the 4 old pillar panel references.
  - Keep: docked right-side `480px` panel, header (`"Design Studio"` + Close button), **Seed Bar** (`Seed #`, `Lock Seed`, `Replay`, custom seed + `Apply`), **Save As** inline row, **Save / Save As / JSON / Publish** footer, `PublishModal`, and the 175ms debounced structural rebuild timer (`REBUILD_DEBOUNCE_SEC`).
  - Create one unified `ScrollContainer` body mounting in order: `StudioTuningLabPanel`, `StudioTrackEventSection`, and `StudioCameraExtrasSection` (passing the shared `ScrollContainer` to each).
  - Wire signals: `StudioTrackEventSection.scene_edited` → `_on_scene_edited` (structural debounce), `StudioCameraExtrasSection.scene_edited` → `_on_scene_edited` (non-structural live apply), `StudioCameraExtrasSection.drive_camera_changed` → `_director.set_drive_camera_mode` + `_device_prefs.save_drive_camera_mode`, `StudioCameraExtrasSection.roll_unlocked_requested` → `SurpriseMix.apply_surprise_mix(...)` + `_commit_scene_immediately`.
  - Flush both `_tuning_panel.flush_pending_edits()` and `_flush_pending_structural_rebuild()` before Save, Save As, Export JSON, Publish, Replay/Apply Seed, and `on_surface_closed()`.

- [T-11] Delete the 4 obsolete pillar panel scripts and `.uid` files - **[CLOUD] [flash_lite]**
  Remove:
  - `tv-godot/src/ui/studio/studio_stage_panel.gd` and `.gd.uid`
  - `tv-godot/src/ui/studio/studio_event_panel.gd` and `.gd.uid`
  - `tv-godot/src/ui/studio/studio_toybox_panel.gd` and `.gd.uid`
  - `tv-godot/src/ui/studio/studio_camera_panel.gd` and `.gd.uid`
  Verify with `rg` that zero references remain anywhere in `tv-godot/`.

---

## Phase 3: Verification & Documentation Sync

### Wave 3.1: Smoke Tests, Headless Suite, Web Export & Docs

- [T-12] Update `test_host_ui_smoke.gd` and run full verification - **[CLOUD] [flash]**
  In `tv-godot/tests/test_host_ui_smoke.gd`:
  - Assert that with `designStudioEnabled == false`: `PlayHud.get_action_button("studio").visible == false`, `DeckScenesTab` scene cards omit `"Customize in Studio"`, and `shell.open_surface(HostUiShell.SURFACE_DESIGN_STUDIO)` does not open Studio.
  - Enable via `device_prefs.set_design_studio_enabled(true)` + `shell.notify_design_studio_enabled_changed(true)`: assert bottom-bar `"studio"` button becomes visible, `DeckScenesTab` shows `"Customize in Studio"`, and `shell.open_surface(HostUiShell.SURFACE_DESIGN_STUDIO)` opens `DesignStudioDrawer` mounting `StudioTuningLabPanel`, `StudioTrackEventSection`, `StudioCameraExtrasSection`, Seed Bar, and Save/Publish footer.
  - Test disabling Design Studio while `SURFACE_SETTINGS` sits above `SURFACE_DESIGN_STUDIO` in `_nav_stack`: `handle_back()` pops `SURFACE_SETTINGS` directly to `SURFACE_TOYBOX_DECK` (skipping the stripped `SURFACE_DESIGN_STUDIO`).
  - Run `./docker/godot-android/run-tests.sh` (or `./scripts/gis-godot.sh test` if Docker is unavailable), confirm exit code 0 with zero `SCRIPT ERROR` / `Parse Error` lines, and rebuild Web export (`./docker/godot-android/build-web.sh` or `./scripts/gis-godot.sh build-web`).

- [T-13] Sync `.instructions/Settings.md` with simplified Design Studio surface - **[CLOUD] [flash_lite]**
  Update `.instructions/Settings.md` so the surface placement table reflects the current Godot Host UI (Play HUD bottom bar, Pick & Play overlay, Settings-toggled power-user Design Studio drawer, Settings modal, 3D Garage) rather than the legacy 4-pillar `Workshop` + `?dev=1` Dev Lab wording.
