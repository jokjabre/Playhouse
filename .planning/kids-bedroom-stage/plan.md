# Plan: Kid's Bedroom Stage & Built-In Scene (`kids-bedroom` / `builtin-bedroom-shelf`)

## Goal & Confirmed Decisions

Implement Playhouse's first enclosed indoor Stage — **Kid's Bedroom (`kids-bedroom`)** — and its companion curated built-in Scene — **Bedroom Shelf Dash (`builtin-bedroom-shelf`)** — following the approved fragment specs in `.planning/kids-bedroom-stage/stage-kids-bedroom.md` and `.planning/kids-bedroom-stage/scene-bedroom-shelf.md`.

### Confirmed Decisions

1. **Fully Enclosed Toy-Scale Bedroom (`96m × 42m × 80m`):**
   - Complete 4-wall + ceiling interior (`x: -48..+48`, `y: 0..42`, `z: -40..+40`, `floor_y = 0.0`, `min_track_y = 0.8`, `max_track_y = 26.0`) using inward-facing `cull_back` shell faces so wall-grazing cameras never clip opaque backsides.
   - Framed open double-casement window aperture (`x: -22..+22`, `y: 12..34`) cut into the `-Z` background wall revealing `SkyDome` + stylized exterior silhouettes (treetops/rooftops), paired with a single outside `DirectionalLight3D` aligned through the window plus translucent sunbeam/moonbeam light shafts and a projected floor light-patch across `day`, `sunset`, and `night`.
2. **Permanent Native Collector Shelf (`collector-shelf`) & Reusable Non-Specific Capabilities:**
   - Promote all 5 environment-agnostic capabilities (`indoor`, `ceiling`, `aperture-lit`, `under-obstacle`, `collector-shelf`) to `tv-godot/assets/contracts/scene-catalog.json`.
   - Set `shelf-slot.nativeCapability = "collector-shelf"` in `scene-catalog.json` and `ScriptedSlotFinale.get_native_capability()`.
   - `KidsBedroomEnvironment` **always** renders the wall-mounted 4×4 Collector Shelf on the East wall aligned 1:1 with `ScriptedSlotFinale.compute_slot_transform()`. When `finale == "shelf-slot"`, it resolves `binding == "native"` (`ShelfSlotFinaleRig` emits 0 duplicate cabinet geometry); when any other finale (`photoshoot-stop`, `water-splash`, `none`) is active, the wall shelf remains mounted in the background with decorative static display pieces while adaptive rigs sit on the separate open `bedroom-floor-pad`. `over-sea` keeps `shelf-slot` `adaptive` unchanged.
3. **Under-Obstacle & Elevation-Aware Routing (`maxWidth: "wide"` `9.8m`):**
   - Elevated start anchors (furniture tops/ledges) for `downhill` runs; grounded floor starts for `flat` / `rolling` sprints and closed circuits.
   - Tracks route around floor toys/obstacles and duck underneath `bed-mattress` (`6.5m` tall, `36m × 20m` clear span) and `study-desk-top` (`11.0m` tall, `21m` clear span), with multi-pass vertical indoor routing supporting `long` (`440m+`) sprints so `Pursuit` works cleanly alongside `race`, `show`, and `circuit` (`endless` stays auto-excluded).
4. **Sightline Cutout & Performance Budget:**
   - Wire `CameraOcclusionProber` into `EnvironmentProvider` / `main.gd` and implement 4×4 Bayer screen-door dither fade on `u_prop_fade` in `world_prop.gdshader` for occludable furniture (`bed-mattress`, `study-desk-top`, `study-chair`, `bookshelf-unit`, `floor-blocks`).
   - Keep `KidsBedroomEnvironment` batched via `PropBatchHelper` (`0/1/2` detail tiers, zero per-frame allocations, ≤ 15 env draw calls so total 3D scene draw calls stay well under `capture_previews.gd`'s 50-draw-call ceiling).
5. **Curated Built-In Scene (`builtin-bedroom-shelf`):**
   - Add `Bedroom Shelf Dash` (`kids-bedroom` day + `toy-plastic` mixed medium wide downhill + `race` + native `shelf-slot` + `rainbow-classic` with `auto` camera) to `tv-godot/assets/contracts/builtin-scenes.json`.

## Task Summary

| Location | pro | flash | flash_lite | total |
| :------: | :-: | :---: | :--------: | :---: |
|  CLOUD   |  3  |   8   |     1      | **12** |
|  LOCAL   |  0  |   0   |     0      | **0** |

---

## Phase 1: Contracts, Capabilities & Spatial Blueprint Core

### Wave 1.1: Canonical Contracts & Cross-Runtime Parity

- [T-01] Register `kids-bedroom`, promote capabilities, wire `collector-shelf` native capability, and add `builtin-bedroom-shelf` - **[CLOUD] [flash]**
  - In `tv-godot/assets/contracts/scene-catalog.json`:
    - Append `kids-bedroom` to `stages[]` with `category: "enclosed"`, `capabilities: ["indoor", "ceiling", "aperture-lit", "under-obstacle", "collector-shelf"]`, `defaultLighting: "day"`, `allowedTopologies: ["sprint", "circuit"]`, `allowedElevations: ["downhill", "rolling", "flat"]`, `maxWidth: "wide"`, `recommendedFinales: ["shelf-slot", "photoshoot-stop", "water-splash", "none"]`, `autoCameraBias: {"tv": 1.15, "chase": 1.25, "front": 0.9, "flyby": 1.1, "hood": 1.15, "orbit": 0.75, "loop-crane": 0.65}`, and `tags: ["indoor", "bedroom", "enclosed", "aperture-lit", "cozy", "toy-scale"]`.
    - Update `finales[]` entry `"shelf-slot"` to set `"nativeCapability": "collector-shelf"`.
  - In `tv-godot/assets/contracts/builtin-scenes.json`: append `"builtin-bedroom-shelf"` (`Bedroom Shelf Dash`) matching `.planning/kids-bedroom-stage/scene-bedroom-shelf.md`.
  - Update `src/storage/scenes.test.ts` and `tv-godot/tests/test_envelope_resolver.gd` to cover `kids-bedroom` envelope coercion (`endless` excluded, `mega` coerced to `wide`, `pursuit`/`circuit`/`race`/`show` allowed, `shelf-slot` native on `kids-bedroom` and adaptive on `over-sea`, `water-splash` adaptive on `kids-bedroom`, `builtin-bedroom-shelf` zero-coercion resolution).
  - Verify with `node scripts/check-parity.mjs`, `npm run lint`, `npm test`, and `npm run build`.

### Wave 1.2: Blueprint Extensions & `KidsBedroomBlueprint`

- [T-02] Add elevation-aware start filtering and finale-aware pad filtering to `LocationBlueprint` - **[CLOUD] [flash]**
  - In `tv-godot/src/core/world/location_blueprint.gd`:
    - Add `elevation_tags: PackedStringArray = PackedStringArray()` to `PoseAnchor` (optional param on `PoseAnchor.make(...)` defaulting to empty) plus `matches_elevation(elevation_profile: String) -> bool` (`"downhill"` matches `"elevated"`, `"flat"` / `"rolling"` matches `"grounded"`, empty matches any).
    - Add `preferred_finale_ids: PackedStringArray = PackedStringArray()` to `FinalePadSlot` (optional param on `FinalePadSlot.make(...)` defaulting to empty) plus `matches_finale(finale_id: String) -> bool` (empty matches any).
    - Add helper methods on `LocationSpatialBlueprint`: `pick_matching_start_anchors(elevation_profile: String) -> Array[PoseAnchor]` and `pick_matching_finale_pads(finale_id: String) -> Array[FinalePadSlot]` (falling back to full arrays if no tagged match exists).

- [T-03] Implement `KidsBedroomBlueprint` and register in `LocationBlueprintRegistry` - **[CLOUD] [flash]**
  - Create `tv-godot/src/core/world/kids_bedroom_blueprint.gd` (`class_name KidsBedroomBlueprint extends RefCounted`) exposing `static func create() -> LocationBlueprint.LocationSpatialBlueprint` and shared dimension/coordinate constants so `KidsBedroomMeshBuilder` consumes the exact same geometry coordinates (zero drift between collision volumes and rendered furniture):
    - `world_bounds`: `AABB(Vector3(-48.0, 0.0, -40.0), Vector3(96.0, 42.0, 80.0))`, `floor_y = 0.0`, `min_track_y = 0.8`, `max_track_y = 26.0`, `out_of_bounds_y = -2.0`, `is_enclosed = true`.
    - `capabilities`: `["indoor", "ceiling", "aperture-lit", "under-obstacle", "collector-shelf"]`.
    - `obstacles`: `bed-mattress` (`y: 6.5..12.5`), 4× `bed-leg` (`y: 0..6.5`), `bed-headboard`, `study-desk-top` (`y: 11.0..13.0`), `study-desk-pedestal`, `study-desk-leg`, `study-chair` (seat/backrest + base), `bookshelf-unit`, `nightstand`, `toy-chest`, `collector-shelf-wall` (`x: +42..+47`, `y: 4.5..17.5`, `z: +4..+24`), and `floor-blocks-a` / `floor-blocks-b`.
    - `anchors`: `under-bed-tunnel` (`y: 1.4m`), `under-desk-pass` (`y: 1.6m`), and `rug-chicane` (`y: 1.4m`), all verified clear of solid legs with `>= 5.0m` vertical clearance.
    - `start_anchors`: elevated starts (`desk-top-start` at `y: 14.2m`, `bookshelf-ledge-start` at `y: 17.5m`, tagged `["elevated"]`) and grounded floor starts (`rug-west-start` / `south-floor-start` at `y: 1.6..2.4m`, tagged `["grounded"]`).
    - `finale_pads`:
      - `bedroom-native-shelf-pad` (`preferred_finale_ids: ["shelf-slot"]`, `entry_yaw = 0.0` facing `+X` into the East-wall Collector Shelf, `entry_gap = 9.5m`, `local_width = 19.0m`, `local_depth = 15.0m`, `floor_y = 4.45m`, aligned 1:1 with `ScriptedSlotFinale.compute_slot_transform()`).
      - `bedroom-floor-pad` (`preferred_finale_ids: ["photoshoot-stop", "water-splash", "none"]`, `floor_y = 0.0`, `local_width = 18.0m`, `local_depth = 18.0m`, open South-East floor clear of bed, desk, and wall shelf).
    - `camera_hints`: `distance_scale = 0.78`, `height_scale = 0.75`, `min_cam_y = 1.8`, `max_cam_y = 35.0`, `allow_outside_bounds = false`, `camera_bounds_aabb = AABB(Vector3(-45.5, 1.8, -37.5), Vector3(91.0, 37.0, 75.0))`, `sightline_cutout_enabled = true`, `sightline_cutout_radius = 3.0`.
  - Register `"kids-bedroom"` in `tv-godot/src/core/world/location_blueprint_registry.gd` `_init()`.

---

## Phase 2: Routed Indoor Track Generation & Native Collector Shelf Finale

### Wave 2.1: Upgrade `TrackRouter` & `TrackCircuitBuilder` for Enclosed Under-Obstacle Routing

- [T-04] Upgrade `TrackRouter` & `TrackGenerator` forwarding for length budgets, elevation starts, finale pads, endcaps, and multi-pass under-obstacle routing - **[CLOUD] [pro]**
  - Update `tv-godot/src/core/track/track_generator.gd` and `tv-godot/src/app/show_director.gd` to forward `min_length`, `max_length`, `elevation_profile`, and `finale_id` (from `active_resolved_envelope.finale_id`) into `TrackRouter.build_routed_course(...)` and `TrackCircuitBuilder.build_circuit(...)` (with safe defaults so legacy callers don't break).
  - In `tv-godot/src/core/track/track_router.gd`:
    - Select `start_pose` using `blueprint.pick_matching_start_anchors(elevation_profile)` so `downhill` picks elevated launches and `flat` / `rolling` pick grounded launches.
    - Select `finale_pad` using `blueprint.pick_matching_finale_pads(finale_id)` so `shelf-slot` always targets `bedroom-native-shelf-pad` and adaptive finales target `bedroom-floor-pad`.
    - Add a generic under-obstacle detour candidate in `_build_detour_candidates()` whenever `obs.get_bottom_y() >= bp.min_track_y + CLEARANCE_HEIGHT_M + 0.6` (reusable across bedrooms, forest arches, bridges, etc.).
    - Honor `min_length` / `max_length` (including `long` `440m+` for `Pursuit`): when the single-pass route falls short of `target_length`, insert deterministic multi-pass vertical waypoints (e.g., upper-deck sweep over clear zones descending back through under-obstacle portals) maintaining `>= SELF_CROSS_MIN_DZ_M` (`2.8m`) vertical clearance at XZ overlaps and 100% obstacle/bounds clearance.
    - Respect `endcap` on the final approach before `finale_pad.entry_pos`: append a smooth `kicker` launch ramp with `approach_boost_speed` for `ENDCAP_KICKER` (`shelf-slot`), a level `runway` approach for `ENDCAP_RUNWAY` (`photoshoot-stop`), or a downward `chute` for `ENDCAP_CHUTE` (`water-splash`).
    - Keep `over-sea` (`uses_spatial_routing() == false`) 100% untouched.

- [T-05] Upgrade `TrackCircuitBuilder` enclosed obstacle clearance, under-obstacle station placement, and finale-pad spur routing - **[CLOUD] [pro]**
  - In `tv-godot/src/core/track/track_circuit_builder.gd`:
    - Accept optional `finale_id: String = ""` on `build_circuit(...)` and select the matching `FinalePadSlot` via `bp.pick_matching_finale_pads(finale_id)` in `_attach_finale_spur()`.
    - When `bp.uses_spatial_routing()` is true:
      - Anchor enclosed circuit stations through grounded `LandmarkAnchor`s (such as `under-bed-tunnel`, `under-desk-pass`, `rug-chicane`) and clear room perimeter corridors so closed loops naturally pass underneath elevated obstacles instead of intersecting solid supports.
      - Validate **intermediate B-spline samples** (not only control stations) against `bp.is_point_clear(pos, half_width, CLEARANCE_HEIGHT_M)`; iteratively nudge/subdivide any intruding span clear while preserving C1/C2 closed-loop smoothness and safe turning radii.
      - Route the finale spur (`_build_spur_course`) using `TrackRouter._route_pose_to_pose(...)` when `bp.uses_spatial_routing()` is true (with `endcap` kicker/runway shaping) so enclosed circuit finale spurs never clip obstacles on the way to `bedroom-native-shelf-pad` or `bedroom-floor-pad`.

### Wave 2.2: Native `shelf-slot` Binding & Enclosed Finale Camera Clamping

- [T-06] Wire native `collector-shelf` binding in `ScriptedSlotFinale` / `ShelfSlotFinaleRig` and verify indoor finale camera bounds - **[CLOUD] [flash]**
  - In `tv-godot/src/core/finales/scripted_slot_finale.gd`: change `get_native_capability()` to return `"collector-shelf"`.
  - In `tv-godot/src/rendering/finales/shelf_slot_finale_rig.gd`: in `setup_rig()`, return early (emitting 0 geometry, `_draw_call_estimate = 0`) when `binding == FinaleTypes.BINDING_NATIVE` so the permanent bedroom wall shelf serves natively with zero duplicate geometry. Keep `binding == FinaleTypes.BINDING_ADAPTIVE` unchanged for `over-sea`.
  - Audit `ScriptedSlotFinale`, `AssistedStopFinale`, and `WaterSplashFinale` camera cue positions (`finale_camera_pos`) against enclosed `camera_bounds_aabb` (`CameraModes` already clamps `_target_pose.cam` and `pose_out.position` to `camera_bounds_aabb`; confirm `finale_camera_pos` stays well inside the room on the open side of the shelf/pad with unobstructed sightlines and preserve all `.instructions/Finale.md` invariants including `clear_step_outputs()` and `SPLASHDOWN_SAFETY_CAP_SEC`).

---

## Phase 3: Kid's Bedroom 3D Environment, Window Lighting & Sightline Cutout

### Wave 3.1: Bayer Sightline Cutout & `CameraOcclusionProber` Integration

- [T-07] Implement 4×4 Bayer screen-door dither cutout in `world_prop.gdshader` and wire `CameraOcclusionProber` hook into `EnvironmentProvider` & `main.gd` - **[CLOUD] [flash]**
  - In `tv-godot/src/rendering/shaders/world_prop.gdshader`: when `u_prop_fade < 0.995`, compute a 4×4 Bayer threshold from `ivec2(FRAGCOORD.xy) & 3` and `discard` fragments where `u_prop_fade < threshold`. Keep the shader strictly opaque (no `TRANSPARENCY_ALPHA`) for zero alpha-sorting artifacts on Mobile Vulkan and WebGL2.
  - In `tv-godot/src/rendering/environment/environment_provider.gd`: add virtual `func update_camera_occlusion(_dt: float, _cam_pos: Vector3, _focus_pos: Vector3) -> void: pass`.
  - In `tv-godot/src/main.gd`: inside `_update_visual_world(dt, pose)`, call `_environment.update_camera_occlusion(dt, pose.position, pose.look_at)` when `_environment != null`. Verify zero per-frame heap allocations.

### Wave 3.2: Modular Bedroom Geometry, Permanent Collector Shelf & Window Light Shafts

- [T-08] Create modular bedroom geometry, furniture, clutter, and permanent Collector Shelf builder (`kids_bedroom_mesh_builder.gd`) - **[CLOUD] [pro]**
  - Create `tv-godot/src/rendering/environment/kids_bedroom_mesh_builder.gd` (`class_name KidsBedroomMeshBuilder extends RefCounted`) referencing `KidsBedroomBlueprint` constants directly so every visual piece matches its `ObstacleVolume` / `FinalePadSlot` 1:1. Keep functions small and single-purpose:
    - `build_room_shell_mesh()` — 1 merged vertex-colored `ArrayMesh` (inward-facing `cull_back` 4 walls with framed open `-Z` double-casement window aperture + mullions + sill + baseboard + ceiling + planked warm honey-oak floor + woven color-block play rug).
    - `build_exterior_vista_mesh()` — 1 merged `ArrayMesh` outside `-Z` behind the window (stylized layered treetops and distant neighborhood roofline silhouette framing the live `SkyDome`).
    - `build_occludable_furniture_meshes()` — returns a `Dictionary[String, ArrayMesh]` keyed by blueprint obstacle ID (`"bed-mattress"` including lofted legs, headboard, quilt & pillows; `"study-desk-top"` including legs, drawer pedestal, desk books & monitor; `"study-chair"`; `"bookshelf-unit"`; `"floor-blocks-a"` / `"floor-blocks-b"`) so each occludable prop gets its own `world_prop.gdshader` `ShaderMaterial` bound to `CameraOcclusionProber`.
    - `build_static_decor_mesh()` — 1 merged `ArrayMesh` for non-occluding wall-flush props (`nightstand` base, `toy-chest`, framed wall posters).
    - `build_permanent_collector_shelf_meshes(native_pad: LocationBlueprint.FinalePadSlot, lighting_mode: String)` — builds the East-wall 4×4 Collector Shelf cabinet (`ArrayMesh`) + unshaded LED strips (`ArrayMesh`) aligned 1:1 with `ScriptedSlotFinale.compute_slot_transform(native_pad, idx)`, PLUS a toggleable `background_display_mesh` (decorative miniature parked cars & trophies inside select cubbies) shown only when `finale != "shelf-slot"`.
    - `build_clutter_multimesh()` — 1 `MultiMeshInstance3D` (via `PropBatchHelper.create_multimesh_batch`) batching small floor toy blocks/books scaled by `PropBatchHelper.apply_detail_tier()`.
    - `build_window_light_shafts_mesh()` and `build_night_emissive_mesh()` — translucent sunbeam/moonbeam shaft prisms + soft floor light-patch quad, plus unshaded warm bedside lampshade and headboard/window fairy string lights.

- [T-09] Implement `KidsBedroomEnvironment` with background window lighting and register in `EnvironmentRegistry` - **[CLOUD] [flash]**
  - Create `tv-godot/src/rendering/environment/kids_bedroom_environment.gd` (`class_name KidsBedroomEnvironment extends EnvironmentProvider`):
    - Build & manage `WorldEnvironment`, `SkyDome`, single `DirectionalLight3D`, `CameraOcclusionProber`, and all nodes returned by `KidsBedroomMeshBuilder`.
    - Orient `DirectionalLight3D` outside the `-Z` window wall shining diagonally into the room per lighting mode:
      - `day`: crisp morning sky `#9CD0F5`, warm-white sunbeam `#FFF6E5`, soft cool bounce `#D9E8F7`, warm practical lamps off.
      - `sunset`: golden-amber sky `#F49D6E`, low-angle warm beam `#FFB06B`, peach bounce, bedside nightstand lamp softly glowing.
      - `night`: deep starry indigo sky `#0F1B3D` (`star_intensity = 0.90`), cool moonlight beam `#A8C7FF`, cozy dim ambient fill, warm bedside lamp `#FFBE6B` + fairy/star string lights glowing, collector shelf cyan LED glow active.
    - Detect active finale mode during `setup_environment(course, lighting_mode, visuals)` (checking whether `course.finale_pad != null and course.finale_pad.id == "bedroom-native-shelf-pad"`) to hide the decorative background cubby toys when `shelf-slot` is active and display them when `photoshoot-stop` / `water-splash` / `none` is active.
    - Register all occludable furniture `ObstacleVolume`s + `ShaderMaterial`s into `CameraOcclusionProber` and step it zero-GC in `update_camera_occlusion()`.
    - Honor `apply_quality_profile()` (`PropBatchHelper.apply_detail_tier()`, light-shaft visibility, shadow settings) and keep total environment draw calls ≤ 15.
  - Register `"kids-bedroom"` in `tv-godot/src/rendering/environment/environment_registry.gd` `_init()`.

---

## Phase 4: Host UI Polish & Comprehensive Verification

### Wave 4.1: Stage Card Art & UI Polish

- [T-10] Add procedural `kids-bedroom` world card art to `CardArtBadge` - **[CLOUD] [flash_lite]**
  - In `tv-godot/src/ui/host/card_art_badge.gd`: refactor `_draw_world` to dispatch through a typed stage handler map (`"over-sea"` → `_draw_world_over_sea`, `"kids-bedroom"` → `_draw_world_kids_bedroom`, default fallback to `_draw_world_over_sea`).
  - Implement `_draw_world_kids_bedroom` showing cozy bedroom walls, framed background window with `day`/`sunset`/`night` sky & orb/stars, diagonal translucent light beam, lofted bed & wall collector-shelf silhouettes, and a sweeping orange track ribbon ducking under the bed.

### Wave 4.2: Headless Tests, Visual Preview Audit & Web Export

- [T-11] Add headless Godot unit tests for `KidsBedroomBlueprint`, under-obstacle routing, circuits, native shelf binding, and camera occlusion - **[CLOUD] [flash]**
  - Update `tv-godot/tests/test_world_routing.gd`, `tv-godot/tests/test_world_matrix.gd`, and `tv-godot/tests/test_finales.gd`:
    - Test `kids-bedroom` sprint courses across multiple seeds (`downhill` elevated start, `flat`/`rolling` grounded start, `long` `Pursuit` `440m+` at `wide` `9.8m`) and `circuit` courses: assert every sample stays inside `world_bounds`, clears all solid `ObstacleVolume`s, routes beneath `bed-mattress` / `study-desk-top`, and docks onto `bedroom-native-shelf-pad` for `shelf-slot` vs. `bedroom-floor-pad` for `photoshoot-stop` / `water-splash`.
    - Test `FinaleControllerRegistry.resolve_binding()` & `ShelfSlotFinaleRig`: assert `shelf-slot` resolves `"native"` on `kids-bedroom` (0 duplicate draw calls) and `"adaptive"` on `over-sea`; assert `water-splash` resolves `"adaptive"` on `kids-bedroom` (`WaterCanisterFinaleRig` inside `bedroom-floor-pad`).
    - Test `CameraOcclusionProber` against `KidsBedroomBlueprint` furniture obstacles (fades when segment hits `bed-mattress`/`study-desk-top`, restores when unobstructed).
  - Run `./docker/godot-android/run-tests.sh` (or `./scripts/gis-godot.sh test`) and verify exit 0 with zero `SCRIPT ERROR` or `Parse Error` lines.

- [T-12] Full cross-runtime verification, visual preview audit across lighting & finales, and Web export rebuild - **[CLOUD] [flash]**
  - Run `node scripts/check-parity.mjs`, `npm run lint`, `npm test`, and `npm run build` (all exit 0).
  - Run `./docker/godot-android/render-preview.sh` (and a targeted `kids-bedroom` preview capture covering `day` / `sunset` / `night`, elevated downhill + grounded circuit, native `shelf-slot`, adaptive `photoshoot-stop` with background shelf, and adaptive `water-canister` with background shelf): inspect rendered PNGs via `read_file` to verify window light source readability, under-obstacle routing clarity, Bayer cutout fade, camera bounds, and `< 50` draw calls.
  - Rebuild Web export via `./docker/godot-android/build-web.sh` (or `./scripts/gis-godot.sh build-web`).
  - Re-run headless Godot test suite after any final tuning tweaks and confirm clean exit 0.
