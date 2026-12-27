# Checkpoint: 5-Pillar Track Architecture & Physical Units Standardization

- **Last completed task:** `T-11` (Wave 3.2 — `CarMeshBuilder` scaling, `VisualsConfigData` rendering & quality mode alignment)
- **Phase 3 status:** `finished` (Wave 3.1 `finished`, Wave 3.2 `finished`)
- **Next task:** `T-12` (Phase 4, Wave 4.1 — `ShowDirector` & `main.gd` integration)
- **Environment:** `NO_DOCKER`, non-git ephemeral sandbox
- **Pause rule:** Paused after Phase 3 — waiting for user push and continuation request before starting Phase 4.

## Modified / Created Files in Phase 3
- Created:
  - `tv-godot/src/rendering/track/track_mesh_util.gd` (`T-08`)
  - `tv-godot/src/rendering/track/track_renderer_provider.gd` (`T-09`)
  - `tv-godot/src/rendering/track/track_provider_registry.gd` (`T-09`)
  - `tv-godot/src/rendering/track/types/toy_plastic_track_provider.gd` (`T-10`)
- Modified:
  - `tv-godot/src/rendering/track/track_materials.gd` (`T-10`)
  - `tv-godot/src/rendering/track/track_hazard_mesh.gd` (`T-10`)
  - `tv-godot/src/rendering/track/track_chunk_renderer.gd` (`T-10`)
  - `tv-godot/src/rendering/track/track_mesh_builder.gd` (`T-10` thin compatibility facade until `T-19`)
  - `tv-godot/src/rendering/models/car_mesh_builder.gd` (`T-11`)
  - `tv-godot/src/rendering/models/car_materials.gd` (`T-11`)
  - `tv-godot/src/rendering/environment/lighting_presets.gd` (`T-11`)
  - `tv-godot/src/rendering/environment/environment_provider.gd` (`T-11`)
  - `tv-godot/src/rendering/environment/over_sea_environment.gd` (`T-11`)
  - `tv-godot/src/rendering/render_quality_profile.gd` (`T-11`)
  - `tv-godot/src/rendering/environment/prop_batch_helper.gd` (doc comment cleanup: `tv-low` → `low`)

## Last Verification
- Static grep check across `tv-godot/src/rendering/` for retired fields (`track_lanes`, `is_endless_demo`, `show_ocean_buoys`, `tv-low`, `visual_*`, `resolve_ocean_color`, `cfg.rail_height`, `physics_config.rail_height`): 0 remaining hits after cleaning `prop_batch_helper.gd:220`.
- Godot headless tests / Web export: `skipped` (no Docker/Godot binary in this sandbox; planned for Phase 5 / user push).

## Notes / Blockers
- `tv-godot/src/main.gd` call sites for `setup_environment`, `setup_course`, `setup_pack`, `apply_lighting`, and `apply_visuals` will be updated in `T-12` (Phase 4, Wave 4.1).
- `tv-godot/src/rendering/track/track_mesh_builder.gd` stays as a thin compatibility facade until `T-19` migrates existing tests.
