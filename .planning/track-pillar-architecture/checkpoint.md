# Track Pillar Architecture — Checkpoint

- **Last Completed Task:** `T-07` (Wave 2.2) — Phase 2 COMPLETE. Migrated core vehicle physics, airborne physics, collisions, AI survival/steering, and finale controllers to `course.rail_height_meters`, `course.is_endless()`, `show_water_markers`, `car_roof_h`, optional ceiling clamp, and `car_scale` proportional sizing.
- **Modified Files (`T-07`):**
  - `tv-godot/src/core/physics/track_physics.gd`
  - `tv-godot/src/core/physics/collisions.gd`
  - `tv-godot/src/core/physics/airborne_physics.gd`
  - `tv-godot/src/core/rules/ai/ai_survival.gd`
  - `tv-godot/src/core/rules/ai/ai_steering.gd`
  - `tv-godot/src/core/finales/finale_types.gd`
  - `tv-godot/src/core/finales/finale_controller_registry.gd`
  - `tv-godot/src/core/finales/none_finale.gd`
  - `tv-godot/src/core/finales/water_splash_finale.gd`
  - `tv-godot/src/core/finales/assisted_stop_finale.gd`
  - `tv-godot/src/core/finales/scripted_slot_finale.gd`
- **Last Verification:** `grep` across `tv-godot/src/core/` for `track_lanes|is_endless_demo|show_ocean_buoys|LANE_HALF_WIDTH|CAR_ROOF_H|cfg\.rail_height\b|active_cfg\.rail_height\b` → `CLEAN_ZERO_MATCHES` (exit 0). Godot headless suite remains `skipped` until downstream callers outside `src/core/` finish migrating in Phases 3–5.
- **Next Task:** `T-08` (Phase 3 / Wave 3.1) — Extract shared track geometry utilities and add `TrackRendererProvider` / `TrackProviderRegistry` interfaces.
- **Notes / Blockers:** `NO_DOCKER`, non-git ephemeral sandbox. Phase 2 is complete and paused here waiting for the user to push code and request continuation to Phase 3.
