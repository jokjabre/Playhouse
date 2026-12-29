You are preparing Playhouse's engine and contracts for an upcoming 4-slice visual fidelity and racing AI overhaul.
Your scope is STRICTLY tone-agnostic architectural plumbing, contracts, registries, telemetry pipes, and verification — do NOT redesign visual aesthetics, shaders, procedural meshes, lighting moods, or AI steering heuristics (those will be crafted interactively in follow-up creative slices).

Follow all rules in `AGENTS.md`, `tv-godot/AGENTS.md`, `.instructions/Godot.md`, `.instructions/Knowledgebase.md`, and `.instructions/Layout.md` (zero per-frame allocations in hot loops, pure `RefCounted` in `tv-godot/src/core/`, typed registries with no giant `if/elif` chains, single-source contracts in `tv-godot/assets/contracts/`).

Implement these 5 prep workstreams cleanly:

---

### 1. Track-Tied Hazards Contract, Registry & Studio Gating
Hazards belong to the Track Type (e.g. `toy-plastic` has fall-through holes and sheared broken sides; future tracks like `stone-aqueduct` or `jungle-trail` will have their own hazards).

1. **Canonical Contract (`tv-godot/assets/contracts/scene-catalog.json` & `scene.schema.json`):**
   - Add `supportedHazards: string[]` to each `trackTypes[]` entry. For `toy-plastic`, set:
     `"supportedHazards": ["hole", "broken_left", "broken_right"]`.
   - Keep `schemaVersion: 6` and preserve unknown JSON fields.
   - Update `scripts/check-parity.mjs` to validate that every `trackTypes[]` entry defines an array `supportedHazards` (and any TS types in `src/` that mirror `TrackTypeMeta` stay in sync).

2. **Core Hazard Archetypes & Track Filtering:**
   - On `HazardDef` (`tv-godot/src/core/track/hazards/hazard_def.gd`), add `func get_archetype() -> String` returning `"cutout"` by default (archetype vocabulary: `"cutout"`, `"open_edge"`, `"surface_patch"`, `"obstacle"`). Override `BrokenSideHazard.get_archetype()` to return `"open_edge"` while keeping `is_cutout() == true` for existing physics/AI compatibility.
   - Expose `supported_hazards: PackedStringArray` and `func supports_hazard(hazard_id: String) -> bool` on `SceneCatalogLoader.TrackTypeMeta` (`tv-godot/src/app/scene_catalog_loader.gd`), populated from `scene-catalog.json`.
   - Update `TrackHazards.apply_hazards(...)` (`tv-godot/src/core/track/track_hazards.gd`) to accept an optional `allowed_hazard_ids: PackedStringArray = PackedStringArray()` parameter (empty = allow all, preserving backward compatibility for existing tests; when non-empty, only invoke `HazardDef`s whose `def.id` is in `allowed_hazard_ids`).
   - Pass the active `TrackTypeMeta.supported_hazards` into `TrackHazards.apply_hazards(...)` from `TrackGenerator`, `TrackCircuitBuilder`, `TrackRouter`, and `EndlessStream`.

3. **Provider-Scoped Visual Hazard Registry (`tv-godot/src/rendering/track/hazards/hazard_mesh_registry.gd`):**
   - Keep existing `register(kind, ...)` and `get_handler(kind)` working as the default fallback, and add:
     - `register_for_track(track_type_id: String, kind: String, ...)`
     - `get_handler_for_track(track_type_id: String, kind: String) -> Dictionary` (checks track-specific handler first, falls back to global `kind`).

4. **Design Studio Dynamic Hazard Gating (`tv-godot/src/ui/studio/studio_track_event_section.gd`):**
   - Dynamically hide/disable the `holes` slider if the active `TrackTypeMeta` does not support `"hole"`, and hide/disable `brokenTrack` if it supports neither `"broken_left"` nor `"broken_right"`.

---

### 2. Opaque-By-Default Track Plumbing & Clear-Track Studio Tuck
1. Flip the `clearTrack` default from `true` to `false` in:
   - `tv-godot/assets/contracts/scene-catalog.json` (`trackTypes[toy-plastic].defaultTrackConfig.clearTrack` and `tunables` entry for `clearTrack`)
   - `tv-godot/src/rendering/track/types/toy_plastic_track_provider.gd` (`_desired_clear_track = false` and `track_config.get(..., false)`)
   - `tv-godot/src/rendering/track/track_materials.gd` (`_clear_track = false` and `_init(..., clear_track: bool = false)`)
2. Keep `clearTrack` and `trackOpacity` inside `trackTypes[toy-plastic].tunables` (Design Studio's Track Type Config).
3. In `StudioTrackEventSection._rebuild_track_config()` (`tv-godot/src/ui/studio/studio_track_event_section.gd`), only show the `trackOpacity` slider when `clearTrack` is currently `true` in `_scene.track_config`, and rebuild track config rows when `clearTrack` is toggled so the opacity slider appears/disappears cleanly.
4. Check `tv-godot/assets/contracts/builtin-scenes.json` and any tests that assumed `clearTrack == true` by default; update expectations where appropriate while preserving explicit `clearTrack: true` overrides.

---

### 3. Tone-Agnostic Rendering Quality Capability Flags (`RenderQualityProfile`)
In `tv-godot/src/rendering/render_quality_profile.gd`, add clean boolean/int capability flags per tier so upcoming PBR/IBL/shadow/SSAO work can read them without hardcoding platform checks in shaders or environments:
- `var ibl_enabled: bool = false` (true on `balanced`+, desktop/capable mobile; false on `ultra-low` or software GPU)
- `var cascaded_shadows_enabled: bool = false` (true on `high` & `ultra` when Vulkan / NOT `gl_compatibility` and NOT `is_mobile_tv` low-end)
- `var ssao_enabled: bool = false` (true on `ultra` when Vulkan / NOT `gl_compatibility`)
- `var pbr_track_enabled: bool = false` (true on `balanced`+ when not software GPU; false on `ultra-low`/`performance`)
- `var pbr_cars_enabled: bool = false` (true on `balanced`+ when not software GPU; false on `ultra-low`/`performance`)
Keep existing behavior 100% functional today (do not swap shaders yet — just plumb and unit-test/verify the profile flags cleanly).

---

### 4. TrackRendererProvider Barrier Impact Telemetry Pipe & Optional Posts
Prepare `TrackRendererProvider` and `TrackChunkRenderer` so any track provider can render an impact-reactive boundary (e.g. force-field shimmer on rail hits) without requiring physical fence posts:
1. On `TrackRendererProvider` (`tv-godot/src/rendering/track/track_renderer_provider.gd`), add virtual no-op methods:
   - `func notify_barrier_impact(_world_pos: Vector3, _side_sign: float, _intensity: float) -> void:`
   - `func step_barrier_effects(_dt: float) -> void:`
   - `func uses_barrier_posts() -> bool: return true`
2. In `TrackChunkRenderer` (`tv-godot/src/rendering/track/track_chunk_renderer.gd`):
   - Guard all `FENCE_POST_LAYER_ID` layer lookups/updates cleanly when the active provider returns `uses_barrier_posts() == false` or does not declare a `fence_posts` prop layer spec.
   - Expose `func notify_barrier_impact(world_pos: Vector3, side_sign: float, intensity: float) -> void` and `func step_barrier_effects(dt: float) -> void` forwarding directly to the active `TrackRendererProvider`.
3. In `SimEventFx` (`tv-godot/src/app/sim_event_fx.gd`) and/or `main.gd`, wire rail/wall-scrub impacts (when a grounded racer hits a left/right rail with `wall_scrub > 0.08`) to call `track_chunk_renderer.notify_barrier_impact(racer.pos, side_sign, racer.wall_scrub)` (zero per-frame allocations) and call `track_chunk_renderer.step_barrier_effects(dt)` each visual frame.
4. Add an optional `support_style: String = "default"` field on `LocationBlueprint.LocationSpatialBlueprint` (`tv-godot/src/core/world/location_blueprint.gd`), setting `"marine-pier"` on `OverSeaBlueprint` and `"indoor-blocks"` on `KidsBedroomBlueprint` so providers can adapt underside supports without `if location_id == ...` chains.

---

### 5. Zero-GC AI Personality & Dynamic Car Visual Telemetry Fields
Prepare flat, zero-allocation state fields so Slice 2 (Racing AI) and Slice 3 (Dynamic Car Animations & VFX) drop straight in with zero struct churn:
1. On `StartingGrid.GridRacerState` (`tv-godot/src/core/entities/starting_grid.gd`), add flat scalar fields:
   - AI driver personality & tactical state:
     - `var ai_preferred_line: float = 0.0` (normalized `-1.0..+1.0` lane bias)
     - `var ai_aggression: float = 0.5` (`0.0..1.0`)
     - `var ai_pace_phase: float = 0.0` (radians `0..TAU`)
     - `var ai_pace_freq: float = 0.25` (rad/sec)
     - `var ai_overtake_side: int = 0` (`-1` left, `0` none, `+1` right)
     - `var ai_overtake_commit_timer: float = 0.0`
   - Dynamic vehicle visual state (populated in `TrackPhysics` / `SimulationStep`, read by `CarMeshBuilder` & `SimEventFx`):
     - `var steer_visual_angle: float = 0.0` (smoothed radians, e.g. `-0.45..+0.45`)
     - `var brake_intensity: float = 0.0` (`0.0..1.0`, smoothed from `input.brake`)
     - `var throttle_intensity: float = 0.0` (`0.0..1.0`)
     - `var slip_intensity: float = 0.0` (`0.0..1.0`, derived from lateral velocity / cornering slip)
     - `var wall_scrub_side: int = 0` (`-1` left rail, `0` none, `+1` right rail — set on rail contact in `TrackPhysics._apply_lateral_and_rail_physics` alongside `wall_scrub`)
2. Seed `ai_preferred_line`, `ai_aggression`, `ai_pace_phase`, and `ai_pace_freq` deterministically per racer from `local_rng` inside `StartingGrid.build_starting_grid(...)` (preserving deterministic fixed-step reproducibility).
3. Update `TrackPhysics` (`tv-godot/src/core/physics/track_physics.gd`) to maintain `steer_visual_angle`, `brake_intensity`, `throttle_intensity`, `slip_intensity`, and `wall_scrub_side` cleanly each step with zero heap allocations.
4. Keep existing AI behavior identical for now (`evaluate_neutral` unchanged), so all existing simulation and physics tests remain green.

---

### Verification (Required)
1. Add/update focused headless unit tests ONLY for the contract/core invariants touched:
   - `tv-godot/tests/` verifying `TrackTypeMeta.supported_hazards` filtering in `TrackHazards.apply_hazards`, `HazardDef.get_archetype()`, `clearTrack` default == `false`, and deterministic seeding of `GridRacerState` AI personality fields.
2. Run:
   - `node scripts/check-parity.mjs`
   - `./scripts/verify.sh --quick` (or `./docker/godot-android/run-tests.sh` / `./scripts/gis-godot.sh test` + `npm run lint && npm test && npm run build`)
3. Confirm exit code 0 AND zero `SCRIPT ERROR` or `Parse Error` lines in Godot test output.
4. Update any docs/instructions cited if paths or contract fields changed (`AGENTS.md` rule).
