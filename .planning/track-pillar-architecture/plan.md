# Plan: 5-Pillar Track Architecture & Physical Units Standardization

## Goal & Confirmed Decisions

Upgrade **Track** from a partial subset of `toyBox` into a first-class **5th top-level Pillar** (`stage`, `track`, `event`, `finale`, `toyBox`), standardize physical dimensions in **meters** (retiring `trackLanes` as a core setting), clean up legacy config/course/quality relics, and split `TrackMeshBuilder` / `TrackChunkRenderer` behind a drop-in **`TrackRendererProvider` + `TrackProviderRegistry`** seam matching `EnvironmentRegistry` and `FinaleRigRegistry`. Architecture foundation only — no new Track Types or Events (e.g., `country-road`, `aqueduct`) are added in this plan; the existing plastic track migrates cleanly into `ToyPlasticTrackProvider` with zero visual regression.

### Confirmed Decisions

1. **5-Pillar Canonical Scene Contract (`schemaVersion: 6`):**
   - `stage`: `{ id, lighting }`
   - `track`: `{ id, style, length, width, elevation, trackConfig }`
     - `id`: Track Type ID from `scene-catalog.json` `trackTypes[]` (initially `"toy-plastic"`).
     - `style`: `"mixed" | "hill-jumps" | "stunts" | "flow" | "twisty" | "highway" | "custom"`.
     - `length` / `width` / `elevation`: bucket IDs & elevation profile.
     - `trackConfig`: sparse per-track-type config overrides (for `toy-plastic`: `clearTrack`, `trackOpacity`, `trackColor`, `railHeightMeters`).
   - `event`: `{ id, ruleConfig }`
   - `finale`: `{ id, finaleConfig }`
   - `toyBox`: string kit ID, `{ id, ...overrides }`, or inline spec — scoped cleanly to **Cars & Feel** (`fleetId`, `carCount`, `carSize`, `customFleetSlots`, `soundPackId`, `physicsProfileId`, `lookThemeId`, `cameraMode`, `sirenMode`, `emergencyLightsEnabled`, `simSpeed`).
   - `overrides`:
     - `physics`: pure simulation scalars only (no `trackLanes`, `railHeight`, `clearTrack`, `lightingMode`, `simSpeed`, or `visual*`).
     - `visuals`: pure lighting/atmosphere/car-finish overrides (`exposure`, `sunIntensity`, `ambientIntensity`, `reflection`, `carMetalness`, `carRoughness`, `carClearcoat`, `bloom`, `surfaceColor`, `skyColor`).
     - `track`: exact meter & piece overrides (`widthMeters`, `lengthMeters`, `railHeightMeters`, `elevationProfile`, and the 10 piece weights `slopes`..`brokenTrack`).
     - `carWidthMeters`, `customCamera`, `customFleetSlots`, `lockedSeed`, `autoVariety`.
2. **Physical Units Standardized in Meters (Retire `lanes`):**
   - Replace `trackLanes` (`1..10`) everywhere with `widthMeters` (`1.4..16.0 m`, `track_half_width = width_meters * 0.5`).
   - `widthBuckets[]` in `scene-catalog.json` switch from `minLanes/maxLanes/defaultLanes` to `minMeters/maxMeters/defaultMeters` (`single` `1.4..2.8m` def `1.4m`, `narrow` `2.8..5.0m` def `4.2m`, `medium` `5.0..8.4m` def `7.0m`, `wide` `8.4..12.6m` def `9.8m`, `mega` `12.6..16.0m` def `14.0m`).
   - Add canonical `carWidthMeters` (`0.45..1.80 m`, default `0.72 m`, plus `carSizeBuckets[]`: `micro` `0.50m`, `classic` `0.72m`, `big` `1.05m`, `giant` `1.40m`). Uniform scale factor `car_scale = car_width_meters / 0.72` preserves each chassis's native proportions and scales rendering, wheel spin, lateral rail bounds, car-to-car collisions, starting grid spacing/columns, narrowing floors, hazard/AI clearances, and Finale slot clearances.
   - `EnvelopeResolver` enforces `widthMeters >= carWidthMeters * 1.35` (clamping `carWidthMeters` or coercing width non-destructively) so cars can never exceed wall width.
   - Visual lane divider stripes move strictly inside `ToyPlasticTrackProvider` (`round(width_meters / 1.4)` grooves).
3. **Legacy Relic Cleanups Included:**
   - Split `PhysicsConfigData` (pure physics) vs. `VisualsConfigData` (lighting/sky/surface/car finish) vs. `TrackConfig` (track width, rail height, type-specific visuals); remove duplicated `lightingMode`/`simSpeed` from physics; generalize `visualOceanColor` → `surfaceColor`.
   - Retire `TrackCourseData.is_endless_demo` → `course.is_endless()` (`topology == "endless"`).
   - Retire `TrackCourseData.show_ocean_buoys` and hardcoded ocean piers/foam in `TrackMeshBuilder` → drive support anchoring and water markers from `LocationSpatialBlueprint` (`floor_y`, `has_capability("open-water")`) + `FinaleEndcapSpec`.
   - Align `DomainTypes.QUALITY_MODES`, `RenderQualityProfile`, `RemoteRoomState`, `SettingsDisplayTab`, and `RemoteControllerView` to `auto | ultra | high | medium | low` (retiring `"tv-low"`).
   - Deferred items (ocean-named physics state `in_ocean` / `in_water` / `splash_zone`, Web Host 10–15% kill-switch rule, future `RacerRendererRegistry`, stage-aware co-routing) are tracked in `.planning/future-refactorings.md`.
4. **Drop-In `TrackRendererProvider` + `TrackProviderRegistry` Seam:**
   - Extract reusable ribbon/masking/accumulator helpers into `track_mesh_util.gd`.
   - Keep one generic `TrackChunkRenderer` owning chunk pooling, streaming, frustum culling, and dynamic `_PropLayer` MultiMesh layers declared by the active provider.
   - Migrate the current plastic track into `ToyPlasticTrackProvider` (`tv-godot/src/rendering/track/types/toy_plastic_track_provider.gd`) with zero visual regression.
   - Reserve clean `cross_section` (`"flat"` default, extensible for future `"u-channel"` / `"tube"`) and `ceiling_height_meters` (`0.0` = open sky) hooks on `TrackTypeMeta` / `TrackCourseData`.
5. **UI, Remote & Full Templates/Docs Sync:**
   - `DeckTracksTab`: two-section card layout (**Track Type** + **Track Style** with Event & Track Type compatibility badges) + Length / Width (meters) / Elevation chips + Shuffle Track.
   - `DeckPacksTab`: Car Size chips (`Micro / Classic / Big / Giant`) next to Car Count.
   - `DesignStudioDrawer`: update `StudioTuningLabPanel` (pure Physics + Visuals with `Surface Color`), `StudioTrackEventSection` (`Width (m)`, `Rail Height (m)`, `Car Size (m)`, dynamic `trackConfig` tunables, 10 piece sliders), and `StudioCameraExtrasSection` / `SurpriseMix` (5 pillar locks: `Stage`, `Track`, `Event`, `Toy Box`, `Camera`).
   - Update **all** fragment templates (`docs/templates/*`), drafting skills (`.agents/skills/draft/*`), repo instructions (`AGENTS.md`, `tv-godot/AGENTS.md`, `.instructions/*`), `contracts/remote-protocol.md`, `docs/query-parameters.md`, and `scripts/check-parity.mjs`.

## Task Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  3  |  15   |     4      | **22** |
|  LOCAL   |  0  |   0   |     0      | **0** |

---

## Phase 1: Schema v6 Contracts, Catalog & Cross-Runtime Resolvers

### Wave 1.1: Canonical Contracts & Parity Script

- [T-01] Upgrade `scene-catalog.json`, `scene.schema.json`, and `builtin-scenes.json` to v6 (5 pillars + meters) - **[CLOUD] [pro]**
  In `tv-godot/assets/contracts/`:
  - Bump `schemaVersion` to `6` across `scene-catalog.json`, `scene.schema.json`, and `builtin-scenes.json`.
  - In `scene-catalog.json`:
    - Add `trackTypes[]` containing `"toy-plastic"` (`name`, `subtitle`, `badge`, `traits`, `allowedTopologies`, `allowedTrackStyles`, `allowedWidths`, `allowedElevations`, `maxBankDeg`, `crossSection: "flat"`, `defaultRailHeightMeters: 0.87`, `ceilingHeightMeters: 0.0`, `autoCameraBias: {}`, `defaultTrackConfig: { clearTrack: true, trackOpacity: 0.42, trackColor: "#E87A3E" }`, `tunables`).
    - Convert `widthBuckets[]` to meter ranges (`single`, `narrow`, `medium`, `wide`, `mega` with `minMeters`, `maxMeters`, `defaultMeters`).
    - Add `carSizeBuckets[]` (`micro`, `classic`, `big`, `giant` with `widthMeters`, `minMeters`, `maxMeters`).
    - Split `defaults.physics` into `defaults.physics` (pure sim scalars), `defaults.visuals` (lighting/car-finish/`surfaceColor`/`skyColor`), and `defaults.track` (`widthMeters`, `railHeightMeters`, piece weights, `lengthMeters`, `elevationProfile`). Remove `trackLanes`, `railHeight`, `clearTrack`, `lightingMode`, `simSpeed`, and `visual*` from `defaults.physics`.
    - Update `lookThemes[]` to emit `values` matching `defaults.visuals` plus optional `trackVisualHints` (`clearTrack`, `trackOpacity`, `trackColor`).
    - Update `toyBoxes[]` to remove track layout fields (`trackStyleId`, `length`, `width`, `elevation`) and add `carSize: "classic"`.
    - Update `defaults.scene` to 5 pillars (`stage`, `track`, `event`, `finale`, `toyBox`).
  - In `scene.schema.json`: define `TrackRef` (`id`, `style`, `length`, `width`, `elevation`, `trackConfig`), `VisualsConfig` / `PartialVisualsConfig`, `TrackOverrides`, pure `PhysicsConfig`, updated `ToyBoxSpec`, and `carWidthMeters` (`0.45..1.80`).
  - In `builtin-scenes.json`: migrate `factoryScene` and all 9 `builtinScenes` to the 5-pillar v6 shape with explicit `track` blocks and zero `trackLanes` overrides.
  - Update `scripts/check-parity.mjs` to validate `schemaVersion === 6`, `trackTypes[]` IDs on built-in scenes, and absence of stale `trackLanes` / `is_endless_demo` references where applicable.

- [T-02] Update TypeScript types, catalog helpers, and resolvers for v6 - **[CLOUD] [flash]**
  Update `src/types/index.ts`, `src/storage/sceneCatalog.ts`, `src/storage/physicsConfigIo.ts`, `src/storage/envelopeResolver.ts`, `src/storage/sceneResolver.ts`, `src/storage/sceneIo.ts`, and `src/storage/scenes.ts`:
  - Add `TrackTypeMeta`, `TrackRef`, `VisualsConfig`, `CarSizeBucketMeta`, `WidthBucketMeta` (meter fields), and 5-pillar `Scene` / `ResolvedScene`.
  - Extend `resolveSceneEnvelope` to evaluate `TrackTypeMeta` constraints (`allowedTopologies`, `allowedTrackStyles`, `allowedWidths`, `allowedElevations`), coerce `widthMeters` cleanly, and enforce `widthMeters >= carWidthMeters * 1.35`.
  - Update `src/storage/scenes.test.ts` to cover v6 5-pillar resolution, meter width buckets, `carWidthMeters` clamping, `TrackType` envelope coercion, and `physics`/`visuals` split. Run `npm test` and `npm run lint`.

### Wave 1.2: Godot Domain Types, Catalog Loader, Scene Loader & Envelope Resolver

- [T-03] Update Godot `DomainTypes`, `SceneTypes`, `SimTypes`, and `PhysicsConfig` for v6 - **[CLOUD] [flash]**
  - In `tv-godot/src/core/types/domain_types.gd`: align `QUALITY_MODES` to `["auto", "ultra", "high", "medium", "low"]`.
  - In `tv-godot/src/core/types/scene_types.gd`:
    - Add `VisualsConfigData` (`exposure`, `sun_intensity`, `ambient_intensity`, `reflection`, `car_metalness`, `car_roughness`, `car_clearcoat`, `bloom`, `surface_color`, `sky_color`).
    - Slim `PhysicsConfigData` to pure simulation scalars only (remove `track_lanes`, `rail_height`, `clear_track`, `sim_speed`, `lighting_mode`, `visual_*`).
    - Update `CustomTrackData` → include `width_meters`, `rail_height_meters`, `length_meters`, `elevation_profile`, and the 10 piece weights.
    - Update `SceneData` to 5 pillars (`stage_id`, `lighting_mode`, `track_type_id`, `track_style_id`, `track_config`, `length_bucket_id`, `width_bucket_id`, `elevation`, `event_id`, `rule_config`, `finale_id`, `finale_config`, `toy_box`, `car_size_bucket_id`, `car_width_meters`, `visuals: VisualsConfigData`, `physics: PhysicsConfigData`).
    - Add `track_id` to `RemoteRoomStateData`.
  - In `tv-godot/src/core/types/sim_types.gd`: remove `track_lanes`, `is_endless_demo`, and `show_ocean_buoys` from `TrackCourseData`; add `track_type_id`, `track_width_meters`, `rail_height_meters`, `ceiling_height_meters`, `car_width_meters`, and helper `func is_endless() -> bool: return topology == "endless"`.
  - In `tv-godot/src/core/physics/physics_config.gd`: update `clone_config` / `sanitize_existing` / `sanitize_dict` for pure `PhysicsConfigData` plus add `sanitize_visuals` helper (or `VisualsConfig` helper).

- [T-04] Update `SceneCatalogLoader`, `EnvelopeResolver`, `SceneLoader`, and `SurpriseMix` - **[CLOUD] [flash]**
  - In `tv-godot/src/app/scene_catalog_loader.gd`: parse `schemaVersion: 6`, `trackTypes[]` (`TrackTypeMeta` + O(1) lookup), meter-based `WidthBucketMeta`, `CarSizeBucketMeta`, `defaults.visuals`, `defaults.track`, and `LookThemeMeta.track_visual_hints`.
  - In `tv-godot/src/core/rules/envelope_resolver.gd`: mirror TS `resolve_scene_envelope` 1:1 — evaluate `TrackTypeMeta` filters, resolve `width_meters` and `car_width_meters`, enforce `width_meters >= car_width_meters * 1.35`, and expose `is_track_type_allowed(...)` & `is_track_style_allowed_for_track(...)`.
  - In `tv-godot/src/app/scene_loader.gd`: implement v6 resolution pipeline (`defaults -> trackType -> toyBox -> physicsProfile -> lookTheme (gated by trackType tint/clear capabilities) -> overrides -> EnvelopeResolver`), add `update_scene_track(...)`, and preserve clean serialization.
  - In `tv-godot/src/app/surprise_mix.gd`: add `PILLAR_TRACK = "track"` and `roll_track_pillar(...)` (rolling Track Type + compatible Track Style + width/elevation) while removing track style rolling from `roll_toybox_pillar(...)`.

---

## Phase 2: Pure-Core Meter Physics, Track Generation & Car Sizing

### Wave 2.1: Meter-Based Track Generation, Narrowing & Hazards

- [T-05] Migrate `TrackGeometry`, `TrackGenerator`, `TrackCircuitBuilder`, `TrackRouter`, and `EndlessStream` to meters & `TrackTypeMeta` - **[CLOUD] [flash]**
  - Replace `track_lanes` / `LANE_HALF_WIDTH` parameters with `width_meters: float` (`half_width = width_meters * 0.5`) across `track_geometry.gd`, `track_generator.gd`, `track_circuit_builder.gd`, `track_router.gd`, and `endless_stream.gd`.
  - Replace every `is_endless_demo` read/write with `topology == "endless"` / `course.is_endless()`.
  - Honor `TrackTypeMeta` constraints in `TrackGenerator` / `TrackRouter` / `TrackCircuitBuilder` (`max_bank_deg`, disabling loops/gaps when traits exclude them, skipping hazards when `!has_trait("supports-hazards")`).
  - Populate `course.track_type_id`, `course.track_width_meters`, `course.rail_height_meters`, `course.ceiling_height_meters`, and `course.car_width_meters`.

- [T-06] Migrate `TrackNarrowing`, `TrackHazards`, and `StartingGrid` to meters & `carWidthMeters` - **[CLOUD] [flash]**
  - In `tv-godot/src/core/track/track_narrowing.gd`: replace `track_lanes` logic with meter-based narrowing envelopes (minimum narrowed width `maxf(car_width_meters * 1.6, 1.4)`, continuous meter window selection instead of integer lane windows).
  - In `tv-godot/src/core/track/track_hazards.gd` and `tv-godot/src/core/physics/hazard_physics.gd`: replace hardcoded `0.36` car half-width with `car_half_width = course.car_width_meters * 0.5` and meter-scaled cutout widths.
  - In `tv-godot/src/core/entities/starting_grid.gd`: compute grid columns dynamically from `track_width_meters` and `car_width_meters` (`cols = clampi(int(floor(track_width / (car_width * 1.35))), 1, count)`), scale `row_spacing = 1.55 * car_scale` and `single-file` / `split-rows` gaps proportionally, and keep `start_gate_s` clear of back rows.

### Wave 2.2: Meter-Scaled Car Physics, Collisions, AI & Finales

- [T-07] Thread `carWidthMeters` & `railHeightMeters` through `TrackPhysics`, `Collisions`, `AirbornePhysics`, AI, and Finales - **[CLOUD] [pro]**
  - Define canonical constants (`BASE_CAR_WIDTH_M = 0.72`, `BASE_CAR_LENGTH_M = 1.45`, `BASE_CAR_HEIGHT_M = 0.44`) and derive `car_scale = clampf(car_width_meters / BASE_CAR_WIDTH_M, 0.5, 2.6)`.
  - In `tv-godot/src/core/track/track_geometry.gd` (`TrackRailGeometry`): accept `car_roof_h` (`0.44 * car_scale`) instead of hardcoded `CAR_ROOF_H`.
  - In `tv-godot/src/core/physics/track_physics.gd`: read `rail_height` from `course.rail_height_meters`, scale `body_half_width = 0.36 * car_scale` and yaw width expansion `0.32 * car_scale`, scale `wheel_spin += (racer.speed / (0.2 * car_scale)) * dt`, and add optional ceiling clamp when `course.ceiling_height_meters > 0.0`.
  - In `tv-godot/src/core/physics/collisions.gd`: scale `MIN_LATERAL`, `MIN_LONGITUDINAL`, airborne ellipsoid radii `(0.72, 0.46, 1.38) * car_scale`, and `COLLISION_S_WINDOW`.
  - In `tv-godot/src/core/rules/ai/ai_survival.gd` and `ai_steering.gd`: use `car_half_width` for cutout and crowd-gap clearance.
  - In `tv-godot/src/core/finales/scripted_slot_finale.gd`, `assisted_stop_finale.gd`, and `finale_types.gd`: scale slot/pad spacing by `car_scale` and replace `show_ocean_buoys` with `show_water_markers` on `FinaleEndcapSpec`.
  - Keep all 120 Hz hot loops strictly zero-GC.

---

## Phase 3: Drop-In `TrackRendererProvider` Seam & Rendering Updates

### Wave 3.1: Extract Shared Track Geometry Utilities & Provider Interfaces

- [T-08] Extract `TrackMeshUtil` from `TrackMeshBuilder` - **[CLOUD] [flash]**
  Create `tv-godot/src/rendering/track/track_mesh_util.gd` (`class_name TrackMeshUtil extends RefCounted`) holding track-type-agnostic geometry primitives extracted from `track_mesh_builder.gd`:
  - `MeshAccum` (outward-wound CW quad/box/cylinder/ring/plane/ArrayMesh helpers)
  - `split_sample_runs(...)`, `stitch_quad_strip(...)`, `sample_basis(...)`, `scale_basis_local(...)`
  - `compute_trimmed_floor_span(...)`, `should_mask_side_point(...)`, `find_side_boundary_entry(...)`, `lerp_sample_and_rg(...)`, `is_point_inside_course_deck(...)`
  Ensure zero visual/math changes from the existing helpers.

- [T-09] Define `TrackRendererProvider` base class and `TrackProviderRegistry` - **[CLOUD] [flash]**
  Create:
  - `tv-godot/src/rendering/track/track_renderer_provider.gd` (`class_name TrackRendererProvider extends RefCounted`) with typed result classes (`PropLayerSpec`, `ChunkBuildOutput`, `LandmarkBuildOutput`, `SafetyBarrierOutput`) and overridable hooks: `get_track_type_id()`, `setup_materials(course, visuals, track_config, lighting_mode)`, `apply_visuals(visuals, track_config, lighting_mode, course)`, `set_shadow_receiving(enabled)`, `set_force_opaque(force)`, `update_animated(elapsed)`, `get_prop_layer_specs(course, blueprint)`, `build_chunk(course, slice, rail_height_m, blueprint, commit_mesh, parent_circuit, cutout_spur)`, `build_landmarks(course, blueprint)`, `build_safety_barrier(...)`, and `get_surface_material(surface_kind)`.
  - `tv-godot/src/rendering/track/track_provider_registry.gd` (`class_name TrackProviderRegistry extends RefCounted`) registering providers by `track_type_id` with fallback to `"toy-plastic"`, mirroring `EnvironmentRegistry` and `FinaleRigRegistry`.

### Wave 3.2: Migrate `ToyPlasticTrackProvider`, Generic `TrackChunkRenderer` & Car Scaling Renderer

- [T-10] Implement `ToyPlasticTrackProvider` and refactor `TrackChunkRenderer` to be provider-driven - **[CLOUD] [pro]**
  - Create `tv-godot/src/rendering/track/types/toy_plastic_track_provider.gd` (`class_name ToyPlasticTrackProvider extends TrackRendererProvider`) migrating all plastic-track-specific mesh construction (decks, rails, snap-connector pylons, loop clamps, jump lips/beacons, safety fence, start/finish gantries) from `track_mesh_builder.gd` and owning `TrackMaterials` + `TrackHazardMesh` dispatch.
  - Derive plastic visual groove count purely from `roundi(course.track_width_meters / 1.4)` inside `ToyPlasticTrackProvider` / `TrackMaterials`.
  - Replace hardcoded seabed piers, water foam rings, and ocean buoys with `blueprint.floor_y` support heights and `blueprint.has_capability("open-water")` gating (plus `endcap.show_water_markers`).
  - Refactor `tv-godot/src/rendering/track/track_chunk_renderer.gd` to hold a `TrackProviderRegistry`, instantiate dynamic `_PropLayer` MultiMesh nodes from `active_provider.get_prop_layer_specs(course, blueprint)` keyed by `layer_id`, and rebuild prop layers cleanly whenever `track_type_id` or width changes.
  - Remove obsolete monolithic functions from `track_mesh_builder.gd` (or keep a thin compatibility facade only if tests directly call static helpers, migrating tests in Phase 5).

- [T-11] Apply `carWidthMeters` visual scaling in `CarMeshBuilder` and `VisualsConfigData` across rendering - **[CLOUD] [flash]**
  - In `tv-godot/src/rendering/models/car_mesh_builder.gd`: store `_car_scale = clampf(car_width_meters / 0.72, 0.5, 2.6)` in `setup_pack(...)` and apply `_car_scale` to car body, wheels, lightbars, exhaust flames, contact shadows, and shadow proxies in `update_pack(...)` (zero per-frame heap allocations).
  - Update `tv-godot/src/rendering/models/car_materials.gd`, `tv-godot/src/rendering/environment/over_sea_environment.gd`, `tv-godot/src/rendering/environment/lighting_presets.gd`, `tv-godot/src/rendering/environment/environment_provider.gd`, and `tv-godot/src/rendering/render_quality_profile.gd`:
    - Accept `VisualsConfigData` instead of reading `visual_*` off `PhysicsConfigData` (using `visuals.surface_color` for ocean/ground tint).
    - Align `RenderQualityProfile` quality mode mapping with `DomainTypes.QUALITY_MODES` (`auto | ultra | high | medium | low`), retiring the `"tv-low"` string.

---

## Phase 4: Director, Host UI, Design Studio & Phone Remote Wiring

### Wave 4.1: `ShowDirector` & `main.gd` Integration

- [T-12] Wire 5th Pillar (`Track`), `VisualsConfigData`, `carWidthMeters`, and `LocationSpatialBlueprint` in `ShowDirector` & `main.gd` - **[CLOUD] [flash]**
  - In `tv-godot/src/app/show_director.gd`:
    - Update `set_scene_combo(...)` to accept `trackId` / `trackStyleId` / `trackConfig` alongside `stageId`, `eventId`, `finaleId`.
    - Merge `TrackTypeMeta.auto_camera_bias` into `_auto_camera_bias` alongside Stage, Event, and Track Style biases.
    - Split or extend live setters: `set_physics_config(patch)` (pure physics), `set_visuals_config(patch)` (lighting/surface/sky/car finish), and `set_track_config(patch)` (live plastic `clearTrack`/`trackColor`/`trackOpacity` vs. structural `widthMeters`/`railHeightMeters`).
    - Emit `visuals_changed(visuals, track_config, lighting_mode)` and pass `car_width_meters` + `active_blueprint` cleanly into `course_built` / `reset_round`.
    - Publish `trackId` and aligned `graphicsQuality` in `get_remote_room_state()`.
  - In `tv-godot/src/main.gd`: pass `active_blueprint`, `visuals`, `track_config`, and `car_width_meters` to `TrackChunkRenderer`, `CarMeshBuilder`, and `EnvironmentProvider`.

### Wave 4.2: Simple Mode Tabs (`ToyboxDeck`) & Art Badges

- [T-13] Upgrade `DeckTracksTab` for Track Types + Track Styles + Meter Width Chips - **[CLOUD] [flash]**
  In `tv-godot/src/ui/host/deck_tracks_tab.gd` and `tv-godot/src/ui/host/card_art_badge.gd`:
  - Add a **Track Type** card grid above **Track Styles** (mirroring `DeckEventsTab`'s two-section layout) with `CardArtBadge.make_track_type(track_type_id, accent_hex)` previews and active/compatibility badges.
  - Update **Width** bucket chips to display meter-backed `WidthBucketMeta` (`Single 1.4m` .. `Mega 14m`) and update `scene.track` via `SceneLoader.update_scene_track(...)`.
  - Update **Track Styles** compatibility badges to reflect coercion by **either** the active Event or the active Track Type.

- [T-14] Add Car Size chips in `DeckPacksTab` and update `DeckLookTab` for `VisualsConfigData` - **[CLOUD] [flash]**
  - In `tv-godot/src/ui/host/deck_packs_tab.gd`: add a compact **Car Size** chip row (`Micro 0.5m`, `Classic 0.7m`, `Big 1.05m`, `Giant 1.4m`) next to Car Count updating `carSize` / `carWidthMeters`.
  - In `tv-godot/src/ui/host/deck_look_tab.gd`: update Look Theme swatches to read `visuals.sky_color` / `visuals.surface_color` / `track_visual_hints`, clear `overrides.visuals` cleanly on theme selection, and avoid clobbering track-type config when the active Track Type ignores plastic tint/clear flags.

### Wave 4.3: Design Studio, Settings & Phone Remote

- [T-15] Update `StudioTuningLabPanel`, `StudioTrackEventSection`, `StudioCameraExtrasSection`, and `DesignStudioDrawer` - **[CLOUD] [flash]**
  - In `tv-godot/src/ui/studio/studio_tuning_lab_panel.gd`:
    - Remove `trackLanes`, `railHeight`, and `clearTrack` from `PHYSICS_CALIBRATION_ITEMS` (pure simulation sliders only).
    - Route **Visual & Lighting Calibration** sliders and custom colors (`Surface Color`, `Sky Color`) through `ShowDirector.set_visuals_config(...)`.
  - In `tv-godot/src/ui/studio/studio_track_event_section.gd`:
    - Add meter sliders for **Track Width** (`1.4–16.0 m`), **Side Rail Height** (`0.25–1.5 m`), **Car Width** (`0.45–1.80 m`), and dynamic **Track Type Config** tunables (from `TrackTypeMeta.tunables`, e.g. `Clear Plastic`, `Track Opacity`, `Track Color` for `toy-plastic`) above the 10 custom piece sliders + `Length (m)` + `Elevation`.
  - In `tv-godot/src/ui/studio/studio_camera_extras_section.gd`: add the 5th pillar lock chip (**Track**) alongside `Stage`, `Event`, `Toy Box`, and `Camera`.
  - In `tv-godot/src/ui/studio/design_studio_drawer.gd`: ensure pending tuning/visual/track edits flush cleanly before Save/Export/Publish.

- [T-16] Align `SettingsDisplayTab`, `contracts/remote-protocol.md`, and `RemoteControllerView.tsx` - **[CLOUD] [flash]**
  - Update `tv-godot/src/ui/settings/settings_display_tab.gd`, `tv-godot/src/cloud/remote_receiver.gd`, `src/cloud/remoteChannel.ts`, `src/ui/remote/RemoteControllerView.tsx`, and `contracts/remote-protocol.md` (v6):
    - Include `trackId` in `RemoteRoomState` and `set-scene-combo`.
    - Align quality options (`auto`, `ultra`, `high`, `medium`, `low`), removing `"tv-low"`.

---

## Phase 5: Authoring Templates, Docs Sync & Full Verification

### Wave 5.1: Templates, Skills & Instructions Sync

- [T-17] Add `docs/templates/track.template.md` and update all fragment templates & `/draft` skill docs - **[CLOUD] [flash_lite]**
  - Create `docs/templates/track.template.md` covering Track Type identity, traits/capabilities, cross-section (`flat` / future curved) & meter constraints (`allowedWidths`, `maxBankDeg`, `defaultRailHeightMeters`, `ceilingHeightMeters`), material/Look Theme policy, batched `MultiMesh` prop layers, Stage support rules, camera hints / `autoCameraBias`, `defaultTrackConfig` / `tunables`, and propagation checklist.
  - Update ALL sibling templates in `docs/templates/`:
    - `docs/templates/scene.template.md` (5 pillars: Stage, Track, Event, Finale, Toy Box; meter-based width & car size).
    - `docs/templates/toy-box.template.md` (move Track Style notes to `track.template.md`, add `carSize` / `carWidthMeters`, update Look Theme for `VisualsConfig` + `trackVisualHints`).
    - `docs/templates/event.template.md` (add Track Type filter + meter-based Track Width envelope).
    - `docs/templates/stage.template.md` (meter-based `maxWidth`, Track Type compatibility/support notes).
    - `docs/templates/finale.template.md` (note `show_water_markers` and `carWidthMeters` slot clearances).
  - Update `.agents/skills/draft/SKILL.md` and `.agents/skills/draft/add-fragment.md` for the 5-pillar workflow (`Stage`, `Track`, `Event`, `Finale`, `Toy Box`, `Scene`) and `trackTypes[]` propagation gate.

- [T-18] Sync all repo instructions, `AGENTS.md`, and reference docs for schema v6 & `TrackProviderRegistry` - **[CLOUD] [flash_lite]**
  Update `AGENTS.md`, `tv-godot/AGENTS.md`, `.instructions/Layout.md`, `.instructions/Extending.md`, `.instructions/Knowledgebase.md`, `.instructions/Settings.md`, and `docs/query-parameters.md` to reflect:
  - Schema v6 (5 pillars: Stage, Track, Event, Finale, Toy Box)
  - `TrackRendererProvider` / `TrackProviderRegistry` seam & `TrackMeshUtil`
  - Meter-standardized dimensions (`widthMeters`, `lengthMeters`, `railHeightMeters`, `carWidthMeters`; no core `trackLanes`)
  - `PhysicsConfigData` vs. `VisualsConfigData` split
  - Aligned quality mode IDs (`auto | ultra | high | medium | low`)
  Verify zero broken paths/links with `node scripts/check-parity.mjs`.

### Wave 5.2: Tests, Parity, Build & Visual Verification

- [T-19] Update Godot core/contract/rendering/UI unit tests for v6, meters, `carWidthMeters`, and `TrackProviderRegistry` - **[CLOUD] [flash]**
  Update affected tests in `tv-godot/tests/`:
  - `test_remote_and_scenes.gd`, `test_envelope_resolver.gd`, `test_surprise_mix.gd`, `test_garage_and_resolver.gd` (v6 5-pillar serialization/resolution, meter width buckets, `carWidthMeters` coercion, Track pillar lock/roll).
  - `test_track.gd`, `test_physics.gd`, `test_world_routing.gd`, `test_world_matrix.gd` (meter track width, `is_endless()`, `carWidthMeters` grid/collision/rail invariants, `TrackTypeMeta` generation constraints).
  - `test_materials.gd` (verify `TrackProviderRegistry`, `ToyPlasticTrackProvider`, dynamic `_PropLayer` setup/teardown, and open-water gating via `LocationSpatialBlueprint`).
  - `test_host_ui_smoke.gd` (verify `DeckTracksTab` Track Type + Style grids, `DeckPacksTab` Car Size chips, 5 pillar locks in `DesignStudioDrawer`).

- [T-20] Run full Root PWA verification suite - **[CLOUD] [flash_lite]**
  Run and confirm exit 0 with zero errors:
  - `node scripts/check-parity.mjs`
  - `npm run lint`
  - `npm test`
  - `npm run build`

- [T-21] Run full Godot headless test suite and rebuild Web export - **[CLOUD] [flash_lite]**
  Detect Docker (`command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1`) and run:
  - `./docker/godot-android/run-tests.sh` (or `./scripts/gis-godot.sh test`), verifying exit 0 AND scanning output for zero `SCRIPT ERROR` or `Parse Error` lines.
  - `./docker/godot-android/build-web.sh` (or `./scripts/gis-godot.sh build-web`).

- [T-22] Visual regression check on `over-sea` with `ToyPlasticTrackProvider` & varied `carWidthMeters` - **[CLOUD] [flash]**
  Render previews (via `./docker/godot-android/render-preview.sh` when Docker is available, or headless screenshot / Web preview check) confirming `ToyPlasticTrackProvider` renders identically to pre-refactor plastic tracks (clear & solid, piers/foam, hazards, circuit spur cutouts) and that `micro` (`0.5m`) and `giant` (`1.4m`) cars scale cleanly on the grid and track without clipping.
