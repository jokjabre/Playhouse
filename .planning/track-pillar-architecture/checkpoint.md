# Checkpoint — 5-Pillar Track Architecture & Physical Units Standardization

- **Environment:** `NO_DOCKER` (non-git sandbox — checkpoint file only; no git commits possible)
- **Last Completed Task:** `T-04` — Update `SceneCatalogLoader`, `EnvelopeResolver`, `SceneLoader`, and `SurpriseMix` (**Phase 1 complete — paused for push & continuation**)
- **Modified Files (T-04):**
  - `tv-godot/src/app/scene_catalog_loader.gd` (schema v6, `TrackTypeMeta`, `CarSizeBucketMeta`, meter `WidthBucketMeta`, `DefaultsCatalog.visuals`/`track`/`car_width_meters`, `LookThemeMeta.track_visual_hints`, `clamp_track_width_meters`, `clamp_car_width_meters`, v6 fallback catalog)
  - `tv-godot/src/core/rules/envelope_resolver.gd` (`ResolvedEnvelope` meter/track-type/car-width fields, `is_track_type_allowed`, `is_track_style_allowed_for_track`, updated `is_track_style_allowed`/`is_elevation_allowed`, `width_meters >= car_width_meters * 1.35` clearance invariant)
  - `tv-godot/src/app/scene_loader.gd` (v6 5-pillar resolution pipeline, `track` pillar & `visuals`/`track`/`carWidthMeters` overrides, `update_scene_track`, `apply_lighting_mode_theme` clearing `overrides.visuals`, `clone_scene` & `pick_next_variety_scene` updates)
  - `tv-godot/src/app/surprise_mix.gd` (`PILLAR_TRACK`, `roll_track_pillar`, updated `ALL_PILLARS`, `roll_event_pillar`, `roll_toybox_pillar`, `roll_pillar`, and `_strip_look_color_overrides`)
- **Last Verification:** `node scripts/check-parity.mjs && npm test && npm run lint` → **exit 0** (`Parity OK (v6): 8 chassis IDs aligned, 1 track types, 9 built-in scenes valid, 13 instruction files verified.`; 26/26 tests passed; `tsc --noEmit` clean). Godot headless tests deferred until downstream callers migrate in Phases 2–5.
- **Completed Tasks:** `T-01`, `T-02` (Wave 1.1 `finished`), `T-03`, `T-04` (Wave 1.2 `finished`)
- **Next Task:** `T-05` — Migrate `TrackGeometry`, `TrackGenerator`, `TrackCircuitBuilder`, `TrackRouter`, and `EndlessStream` to meters & `TrackTypeMeta` (Phase 2, Wave 2.1)
- **Notes / Blockers:** Paused after Phase 1 per user instruction. Waiting for user to push code and request continuation to Phase 2.
