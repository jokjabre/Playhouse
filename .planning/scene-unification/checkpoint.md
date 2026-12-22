# Scene Unification Checkpoint

- **Last Completed Task**: `T-11` (Phase 3 / Wave 3.3 — Godot Bridge, Remote Receiver, Main, HUD & Full-Screen TV Visual Scene Picker)
- **Phase Status**: Phase 3 complete (Waves 3.1, 3.2, 3.3 all `finished`). Paused for user git push & continuation approval before Phase 4.
- **Next Task**: `T-12` (Phase 4 / Wave 4.1 — Shared `SceneVisualCard`, Full-Screen `ScenesOverlay`, and Remote Scene Cards)

## Summary of T-11 Changes
- Migrated `tv-godot/src/web/web_bridge.gd` and `tv-godot/src/web/web_bridge_controller.gd` to v5 (`CONTRACT_VERSION = "5.0.0"`, `loadScene`, `nextScene`, `setSceneCombo` with `stageId`/`eventId`/`finaleId`/`finaleConfig`, normalized `simSpeed` `0.25..1.5`, catalog-validated sound packs, `activeFinaleBinding`, `activeSceneId`/`activeSceneName`).
- Migrated `tv-godot/src/cloud/remote_receiver.gd` to `SceneTypes` / `SceneLoader` and `load-scene` sanitization.
- Replaced `tv-godot/src/ui/preset_picker_overlay.gd` and `tv-godot/src/ui/preset_card.gd` (plus `.uid` files) with full-screen 10-foot visual `tv-godot/src/ui/scene_picker_overlay.gd` (vibe/tag filter bar + 3-column D-pad grid + Surprise Mix) and `tv-godot/src/ui/scene_card.gd` (sky/lighting banner, topology & speed badges, fleet swatches with emergency lightbars, finale emblem, `ON AIR` badge).
- Updated `tv-godot/src/ui/presentation_hud.gd` (`scenes_requested`, `BTN_SCENES`, `"Scenes"` & `"Next Scene"` labels, catalog `short_label` sound packs) and `tv-godot/src/ui/perf_profiler_overlay.gd` (`_active_scene_label`).
- Updated `tv-godot/src/main.gd` to `SceneTypes`/`FinaleRigRegistry`/`FinaleRigProvider`/`ScenePickerOverlay`, pausing background playback while the TV Scene Picker is open, keeping pose interpolation enabled in slow-mo (`sim_speed < 0.85`), and using `CarMaterials.DEFAULT_GLASS_TINT_COLOR` in the 3D Garage.
- Fixed stragglers found during headless audit: `tv-godot/src/app/sim_event_fx.gd` (`active_scene`), `tv-godot/src/app/show_director.gd` (catalog sound packs & emergencyGear siren resolution), `tv-godot/src/core/entities/starting_grid.gd` (removed legacy `randomize_car_stats` call).

## Modified / Created / Deleted Files (T-11)
- Modified: `tv-godot/src/web/web_bridge.gd`
- Modified: `tv-godot/src/web/web_bridge_controller.gd`
- Modified: `tv-godot/src/cloud/remote_receiver.gd`
- Modified: `tv-godot/src/main.gd`
- Modified: `tv-godot/src/ui/presentation_hud.gd`
- Modified: `tv-godot/src/ui/perf_profiler_overlay.gd`
- Modified: `tv-godot/src/app/sim_event_fx.gd`
- Modified: `tv-godot/src/app/show_director.gd`
- Modified: `tv-godot/src/core/entities/starting_grid.gd`
- Created: `tv-godot/src/ui/scene_card.gd`
- Created: `tv-godot/src/ui/scene_picker_overlay.gd`
- Deleted: `tv-godot/src/ui/preset_card.gd`, `tv-godot/src/ui/preset_card.gd.uid`, `tv-godot/src/ui/preset_picker_overlay.gd`, `tv-godot/src/ui/preset_picker_overlay.gd.uid`
- Updated: `.planning/PLAN-REGISTRY.md`, `.planning/scene-unification/checkpoint.md`

## Last Verification Command & Result
- `bash scripts/gis-godot.sh setup` → Godot 4.4.1-stable installed to `/tmp/godot-bin/godot`
- `/tmp/godot-bin/godot --headless --path tv-godot -- --smoke-exit` → **PASS** (`EXIT=0`, 0 `SCRIPT ERROR` / `Parse Error`)
- Headless Phase 3 v5 smoke suite (`/tmp/phase3_smoke.gd`, deleted after run) covering `SceneCatalogLoader`, `SceneLoader` (all 9 built-in scenes + factory scene, 0 coercions), `EnvelopeResolver`, `BASE_TIME_SCALE = 0.78`, `ShowDirector` (all scenes, all 4 events/finales, slow-mo/turbo clamps, Garage), `WebBridge`/`WebBridgeController`, `RemoteReceiver`, `ScenePickerOverlay`/`SceneCard` filters & selection, and `PresentationHud` → **PASS** (`EXIT=0`, 0 errors)

## Notes / Blockers
- Environment is a cloud/ephemeral sandbox (no Docker, no local git repo); using GitHub action button for push checkpointing between phases.
- Ready to begin Phase 4 (`T-12`..`T-14`: Web Studio Full-Screen `ScenesOverlay`, `SceneVisualCard`, Remote scene cards, streamlined `3D Garage`, and live-preview 4-pillar `WorkshopDrawer`) upon user approval.
