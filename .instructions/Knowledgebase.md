# Engine & Contracts Reference

High-level architectural reasoning, rendering contracts, and runtime
quirks for AI agents working on Playhouse.

Because the project is in active pre-production, avoid treating exact
dimensions, budgets, counts, or shader packing constants here as fixed
truth—read the referenced source files for current values.

## 1. Vehicle Geometry & Performance Principles

### Shared Envelope & Coordinate Frame

All vehicle chassis conform to a single shared coordinate frame,
footprint, and standard wheel-anchor layout (unless a deliberate
archetype exception warrants otherwise). Keeping wheel arches, nose,
tail, and roof aligned to this envelope lets shared wheels, headlights,
taillights, exhaust flames, contact shadows, and roof lightbars attach
cleanly without per-chassis branches inside `CarMeshBuilder.update_pack()`.
Pack-level `carWidthMeters` scaling (`clampf(car_width_meters / 0.72, 0.5, 2.6)`)
is applied uniformly in `CarMeshBuilder` without per-frame heap allocations.

### Model Complexity & Host Headroom

Native hosts run on capable PC and mobile hardware (streaming to thin
TV receivers), so legacy Android TV low-poly ceilings no longer apply.
Richer geometry, shaders, and visual effects are welcome; only avoid
needlessly bloated, un-decimated raw meshes inside batched multi-car
packs when they add zero visual gain.

### Non-Coplanar Layering & Wheel-Arch Clearance

- Derive shared lower parts (underbody rocker skirt, front splitter, rear
  diffuser) from `body_width` and step them apart in X, Y, and Z rather
  than reusing identical hardcoded widths or lengths — coplanar faces
  z-fight across chassis that share the helper (`CarChassisCatalog`,
  `EmergencyParts`).
- Size wheel-arch flares directly from `CarMeshBuilder`'s actual wheel
  centers and radii so inner arcs stay clear of the tire tread; omit
  arches on low-slung bodies whose tires rise taller than the hood/deck.

## 2. Engine Quirks & Batching Architecture (`tv-godot/`)

### Unified Single-Pass MultiMesh per Chassis (`CarMeshBuilder`)

Every chassis is cached once in `CarChassisCatalog._chassis_cache`
(`car_chassis_catalog.gd`) as a single-surface `ArrayMesh` and rendered
pack-wide via `MultiMeshInstance3D` (one draw call per unique chassis
regardless of car count, color, livery, sunroof, or lighting).

- Body paint, accent hardware, dark trim, chrome, glass, optional
  sunroof, headlights, and taillights are merged into one mesh with
  neutral vertex color and material IDs / optional-part flags encoded in
  `UV2` so the shader can branch or collapse optional geometry without
  splitting draw calls.

### Car Paint Shaders (`car_paint_lit.gdshader` / `car_paint.gdshader`) & Shared Atlas Contract

`CarMeshBuilder` and `CarMaterials` swap between lit PBR shaders
(`car_paint_lit.gdshader`, `car_wheel_lit.gdshader`) when
`RenderQualityProfile.pbr_cars_enabled` is active and unshaded fallbacks
(`car_paint.gdshader` using a studio MatCap LUT, `car_wheel.gdshader`),
sharing mipmapped livery mask/color atlases from `CarLiveryAtlas`. Keep
uniforms and per-instance data packing identical across each
lit/unshaded pair so runtime quality swaps remain seamless.

- **Per-instance data** carries base paint, dynamic brake glow factor,
  accent color, and packed livery / sunroof / window-tint bucket fields
  so racing packs stay fully batched.
- **Showroom override:** `GarageShowroom` uses shader override uniforms
  to preview arbitrary exact window tints on the turntable without
  breaking LUT-based batching in racing packs.
- **UV layout:** Top/hood/roof faces use top-down planar UVs while
  vertical side doors unwrap into outer U bands so decals (badges,
  crosses) stay unstretched.
- **Underbody AO coupling:** Vertical AO is baked in the shader from
  local height, so shifting chassis geometry vertically changes
  rocker/body shading.

### Pack-Wide Shared Wheels & Emergency Lightbars

- All wheels across the pack render in one `MultiMeshInstance3D` using
  `car_wheel_lit.gdshader` / `car_wheel.gdshader` with per-instance rim color and wheel style ID.
- All emergency roof lightbars render in one `MultiMeshInstance3D`
  using GPU-strobed `car_lightbar.gdshader` with per-instance lens
  colors, phase offset, and strobe pattern flag.
- Standard racers share one pack-wide `CarWheels` `MultiMeshInstance3D`;
  specialty `.glb` chassis with an embedded `"Wheel"` node use a
  per-chassis `CarWheels_<cid>` batch whose routing is precomputed in
  `setup_pack()` (never string-branch by chassis inside `update_pack()`).
  Keep the shared wheelbase/axle envelope consistent across chassis.

### WebGL2 / GLES3 Shader Varying Budget, Linking & Warmup

- Pack custom spatial shader varyings tightly into `vec4` channels and
  reuse Godot's built-in `COLOR` / `UV2` varyings instead of declaring
  separate per-field varyings; keep lit shaders free of unused
  shader-include helpers and uniforms, and configure shadow-casting
  `DirectionalLight3D` nodes with `SHADOW_ORTHOGONAL` on WebGL2/GLES3
  (`gl_compatibility` in `LightingPresets`) and in `GarageShowroom`
  (capable Vulkan tiers in `LightingPresets` use cascaded splits).
  Strict ANGLE/WebGL2 backends enforce tight varying limits that
  headless SwiftShader hides, failing with `SceneShaderGLES3` program
  link errors.
- **ANGLE D3D11/Metal `glLinkProgram` hazards:** Real browsers on
  Windows/macOS translate GLSL to HLSL/MSL during `glLinkProgram` and
  can fail with an empty `SceneShaderGLES3` link log even when
  `glCompileShader` and headless SwiftShader succeed. In custom
  `.gdshader` / `.gdshaderinc` files, keep material uniforms as `float`
  (avoid `int` uniforms in `MaterialUniforms`), keep `texture()`
  lookups in uniform control flow inside `fragment()` rather than
  divergent branches or helper functions, and avoid `out` parameters or
  passing `mat4` built-ins by value to helper functions.
- Keep `ShaderWarmup.start()` in lockstep with every custom `.gdshader`
  (including lit shadow-receiving, particle, and flame variants) so
  preset or quality switches do not stall mid-race and WebGL2 smoke
  checks exercise every shader link path at boot.

### External 3D Model Import Constraints (`.glb` vs `.fbx`)

- Require `.glb` (glTF 2.0); never rely on raw `.fbx` in Godot
  headless pipelines.
- Pre-process external models to match the shared coordinate frame,
  envelope, `UV2` material tagging, and top/side UV layout.
- **Surface sanitization quirk:** Godot's glTF importer emits multiple
  surfaces, tangents, or embedded materials that conflict with
  `CarMeshBuilder`'s `MultiMesh` + `material_override` pipeline.
  Always rebuild a clean single-surface `ArrayMesh` containing only
  the vertex attributes the shader expects (`VERTEX`, `NORMAL`, `UV`,
  `UV2`, `COLOR`, `INDEX`).
- **Exported PCK `.glb` loading quirk:** Load `.glb` assets at runtime
  via `ResourceLoader.load()` first (`PackedScene` / `Mesh`), falling
  back to `FileAccess` + `GLTFDocument` only for unimported loose files.
  Godot's export packer bundles imported `.scn` resources into `.pck`
  and omits the raw `.glb`, so `FileAccess.file_exists()` silently fails
  in exported Linux Host, Android, and Web builds (see
  `GlbChassisLoader`).
- **Two `scripts/prep-car-glb.py` workflows (`--mode racer` vs `--mode specialty`):**
  - `--mode racer` (default) strips textures, wheels, interiors, antennas,
    and cop gear (both named and geometric roof lightbars / front pushbars)
    and re-projects top/side livery UVs so any model becomes a customizable
    Garage racer.
  - `--mode specialty` preserves original UVs, keeps cop gear (pushbars,
    roof lightbars), embeds a cleaned albedo texture (with repeatable
    `--patch-rect [src<N>:]x0,y0,x1,y1[,#RRGGBB]` healing for badges/plates;
    `src<N>:` applies at native source resolution before atlas packing),
    supports `--mat-map SUBSTR=STROBE_AUTO` for split left/right strobe
    surfaces, and auto-bakes a pixel-exact RGB strobe mask (`R`=left,
    `G`=right) into `emissiveTexture` (while still excluding rear
    taillights). Passing `--extract-wheel` embeds a centered, normalized
    Front-Left wheel as a second `"Wheel"` node that `GlbChassisLoader`
    splits out for per-chassis `CarWheels_<cid>` batching in
    `CarMeshBuilder` using `use_baked_wheel` in
    `car_wheel_lit.gdshader` / `car_wheel.gdshader`.
    `GlbChassisLoader.load_chassis_asset()` +
    `CarChassisCatalog.has_integrated_strobes()` suppress `LightbarRig`'s
    bolted-on generic roof bar on integrated-strobe chassis while keeping
    phase-locked `PackSirenGlow` ground bounce active.
- **External `.glb` license & provenance gate:** Only ship genuine
  commercial-safe `CC-BY` original models under `tv-godot/assets/models/`.
  Reject both `CC-BY-NC` / `NC-SA` models and re-uploaded commercial game
  rips carrying fake `CC-BY` tags (recognizable from game-engine rip
  hierarchies such as detach/damage LOD shells, shattered-window variants,
  or baked headlight-beam glow quads), as well as un-decimated high-poly
  showcase meshes. Keep raw downloads in gitignored `.temp/models/`.
- **Opaque shader & specialty atlas hygiene (`scripts/prep-car-glb.py`):**
  Because Playhouse's car paint shaders are opaque, skip floating
  `alphaMode=BLEND` headlight lens covers (which otherwise occlude glowing
  headlight geometry behind them) and unwanted floating badge/plate decal
  quads (which render as opaque boxes, waste specialty atlas tiles, and can
  trigger false strobe-mask hits on colored plate text). Always inspect
  `--dump-texture` output and a live Vulkan render via `CarMeshBuilder`
  before finalizing a chassis.

### Track Sampling & Narrowing Bounds Parity

- When adding or changing a field on `SimTypes.TrackSampleData`, update
  all sampling/copy helpers together:
  - `TrackGeometry.copy_sample_into`
  - `TrackGeometry.sample_track_at_s_into`
  - `TrackGeometry.sample_track_scalars_at_s_into`
  - `RigidBody.sample_track_fast_into`
  - `TrackMeshUtil.lerp_sample_and_rg` (if it affects geometry)
- `RigidBody.sample_track_fast_into` writes into reused scratch
  instances; omitting a field leaves it zero or stale from a previous
  racer/tick.
- Compute lateral wall clamp bounds through
  `TrackGeometry.compute_lateral_bounds_into(...)` in both pre-advance
  and post-advance steps (`TrackPhysics`,
  `Collisions._sync_adjusted_grounded_racer`).
- In post-advance pose sync, call `RigidBody.sample_track_fast_into`
  rather than `sample_track_frame_into` whenever re-clamping lateral
  position, since `sample_track_frame_into` skips width/bank/loop
  fields.
- Prefer `TrackGeometry.sample_track_scalars_at_s_into` over
  `sample_track_at_s_into` in AI, hazard, and physics queries that only
  read scalar fields (`half_width`, `width_offset`, `bank_angle`,
  `curvature_lateral`, `is_gap`, `is_loop`) so hot loops skip
  unnecessary 3D frame `Vector3` interpolation and normalization.

### Blueprint-Driven Track Elevation & Post-Pass Smoothing Invariant

- Keep location elevation envelopes on `LocationSpatialBlueprint`
  (`max_track_y` / `max_scenic_track_y`) and drive `TrackGenerator`'s
  vertical drop budget from the passed blueprint rather than altering
  the unconstrained `blueprint == null` baseline; default `null`
  blueprints to `OverSeaBlueprint.create()` inside
  `TrackGenerator.resolve_course()` so live gameplay and
  `resolve_course` parity share the scenic envelope while direct
  `generate_course(..., null)` physics/rules test fixtures stay
  deterministic.
- Avoid post-pass spline position smoothing on `TrackRouter` or
  `TrackCircuitBuilder` output, because shifting authored spline
  samples breaks finale docking yaw and closed-loop seam banking.

### Broadcast Camera Occlusion & Location-First Design Intent

- **Two-tier occlusion (`CourseCameraNetwork` vs. `CameraOcclusionProber`):**
  Enforce `OCCLUDER_AVOID` hero architecture (such as the bedroom bed
  mattress) at station planning time in `CourseCameraNetwork` rather
  than making `CameraOcclusionProber` refuse to fade registered
  `blocks_camera` props when a live sightline intersects them. Keep
  `CameraOcclusionProber` as the runtime safety net for any
  intersecting occluder (including chase/follow/custom transitions),
  while `CourseCameraNetwork` prefers viewpoints clear of
  `OCCLUDER_AVOID` volumes and tolerant of `OCCLUDER_ALLOW_DITHER`
  props (such as bed legs).
- **Location-first TV broadcast & car focus (`BroadcastDirector` / `BroadcastStoryTracker`):**
  Default Host viewing (`auto`) favors location-anchored TV broadcast
  angles (`CourseCameraNetwork` stations, smooth pacing, and sparse
  cross-pack jumps) over zoomed-in fast drone/chase framing, because
  the host runs unattended on a TV. Locking a car via `CarFocusStrip`
  (`focused_racer_id` / `set-focus-racer`) biases
  `BroadcastStoryTracker` and active camera solvers around that car
  without forcing a switch to chase mode; clicking the focused car
  again returns to automatic story tracking.

### Track Surface Shading & Broken-Side Hazard Parity

- On textured track floor decks, vertex alpha drives stress shading in
  `tv-godot/src/rendering/track/track_surface_opaque.gdshader` and
  `track_surface_clear.gdshader` (rails are gated off so their
  translucency stays unaffected). Keep intact floor vertices at full
  alpha.
- **Clear-track depth writes:** Godot ignores `depth_draw_opaque` on
  spatial shaders that assign `ALPHA` in `fragment()`. On closed,
  multi-sided translucent meshes like `track_surface_clear.gdshader`,
  use `depth_draw_always` instead of `depth_draw_never` so underside and
  side faces cannot overdraw across the top deck on curved angles.
- Any feature that removes a track side edge must mask all three layers
  together inside the active `TrackRendererProvider` (e.g., `ToyPlasticTrackProvider`):
  - Guardrails (`TrackHazardMesh.append_rails_with_hazards` on open
    runs, plus `TrackMeshUtil.append_closed_rails_run_masked` and
    `find_side_boundary_entry` on circuits and cutout spurs)
  - Support pylons (`TrackRendererProvider.collect_chunk_props` gated by `LocationSpatialBlueprint.floor_y` and `has_capability("open-water")`)
  - Upper safety barrier & posts
    (`TrackMeshUtil.append_fence_side_masked`,
    `append_fence_posts_at_sample_masked`)
- Keep boundary lookups inclusive (`TrackHazards.find_broken_edge_s`)
  so cut guardrails and fences meet hazard boundaries flush.
- Flush consecutive intact floor spans through
  `TrackMeshUtil.append_closed_floor_run` rather than emitting
  unshared per-quad strips across untouched road.
- Dispatch track rendering through `TrackProviderRegistry` (no `if / elif`
  chains in `TrackChunkRenderer`); prop layers are instantiated dynamically
  from `active_provider.get_prop_layer_specs(course, blueprint)`.

### Cutout Hazard Avoidance Invariants (`TrackHazards`, `AiSurvival`)

- Never treat all cutouts inside `look_dist` as a flat simultaneous
  wall: `TrackHazards.find_safe_corridor_ahead` and
  `_sweep_active_cutouts` must prioritize clearing the nearest cutout
  first (strong longitudinal weighting and high sweep penalty for
  crossing any nearer/adjacent cutout the car is currently clear of).
- When a car is already inside the nearest blocking cutout's padded
  span and both sides have a clear lane, enforce lateral reachability
  (accounting for `lateral_vel` via `AiSurvival`) so a far cutout
  entering `look_dist` never causes the car to reverse back across
  the entire near cutout instead of exiting the nearby safe edge.
- Skip that reachability guard whenever either side of the nearest
  cutout is blocked by the road edge, so cars pinned against a
  wall-adjacent cutout are not trapped on the blocked side.
- Scope the envelope query in `find_safe_corridor_ahead` to the end
  of the nearest cutout (`first_cut_end_ds`) rather than the full
  `look_dist`; otherwise a narrowing further down the road shrinks
  the envelope early, erasing a safe lane next to the near cutout
  and forcing cars across the hole.

### AI Lateral Steering & Tactical Stability Invariants

- Route AI lateral target tracking through critically-damped velocity
  tracking (`AiSteering.steer_toward_lat`) rather than proportional-only
  steering; lateral steer acceleration scales with Heat
  (`steer_authority_scale`) while passive lateral damping stays low, so
  undamped proportional gains oscillate and launch cars into guardrails.
- Avoid discontinuous threshold cliffs across `AiSurvival`,
  `AiRolePursuer`, `AiRoleEvader`, and `TrackPhysics` lateral damping:
  use smooth ramps/bumpers so layers never fight in binary limit-cycle
  chatter or snap cars on crossing a hard distance boundary.
- Keep `AiRolePursuer._pick_target` acyclic and lane-aware (count only
  closer allies with a deterministic index tie-break, and include
  lateral distance cost) so trailing pursuers never force a closer
  pursuer to abandon its lane and weave across the track.
- Keep `AiRoleEvader` dodge targets bounded to a clearance relative to
  the threat rather than a moving offset from `racer.lateral`, and gate
  `AiSteering.compute_crowd_gap_steer` on actually closing on
  slower/bumper-close traffic to prevent unprovoked straightaway
  weaving.
- Use `AiTactics.flags` (`FeatureFlags`) to attach/detach individual
  survival and role layers when isolating driving regressions
  headlessly.

## 3. Adding or Modifying a Vehicle Chassis ID

`tv-godot/assets/contracts/scene-catalog.json` is the single source of
truth for chassis metadata, tags, physics, and defaults (enforced by
`node scripts/check-parity.mjs`). Keep these in lockstep:

- **Contract:** `tv-godot/assets/contracts/scene-catalog.json`
  (`chassis[]`) and `tv-godot/assets/contracts/scene.schema.json`
  (`CustomFleetSlot.properties.chassis.enum`)
- **Godot:** `car_presets.gd` (`CHASSIS_LIGHTBAR_ANCHORS`),
  `emergency_parts.gd` (`LIGHTBAR_ANCHORS`, `HEADLIGHT_OFFSETS`, plus
  builder if emergency), and `car_chassis_catalog.gd`
  (`_chassis_builders` + geometry builder)
- **Web:** `src/types/index.ts` (`ChassisId` union)

Derived TS and GDScript modules read directly from
`scene-catalog.json` and need no separate edits.

## 4. Build, Preview & Sandbox Quirks

### Local Godot Web Resolution (`public/godot/`)

- `src/godot/godotWasmLoader.ts` / `src/godot/WebHostCanvas.tsx` load WebAssembly assets from `./godot/`
  by default (no remote fallback).
- `public/godot/` is gitignored and absent by default, so editing
  `tv-godot/` has no visible effect in the Web preview until exported
  locally (`./scripts/gis-godot.sh build-web` or
  `./docker/godot-android/build-web.sh`). Never commit `public/godot/`.

### Ephemeral `/tmp` Godot Toolchain (`scripts/gis-godot.sh`)

- In no-Docker Linux sandboxes, `scripts/gis-godot.sh` installs Godot
  and Web export templates into `/tmp`, which container resets wipe.
  Check for the binary and re-run `bash scripts/gis-godot.sh setup` if
  missing.

### Headless Browser & Software WebGL2 Caution

- Running the full Godot WebGL2 `<canvas>` in headless Chromium
  executes on CPU SwiftShader and can saturate or hang the container.
  Verify `tv-godot/` simulation, track, contract, and mesh invariants
  first with the headless Godot test suite (`scripts/gis-godot.sh test`
  or `docker/godot-android/run-tests.sh`), keep Playwright checks
  minimal, and close sessions immediately.
- **Software SwiftShader `MultiMeshInstance3D` drop quirk:** Under
  headless Chromium ANGLE Vulkan SwiftShader WebGL2, instanced
  `MultiMeshInstance3D` batches using per-instance colors and custom
  data can intermittently drop batches or frames with zero GL/console
  errors. Confirmed as a SwiftShader/ANGLE issue (not a shader, mesh,
  or buffer-upload bug). Do NOT remove `MultiMesh` batching or
  `use_custom_data` to work around SwiftShader; verify rendering via
  headless tests, desktop/OpenGL3 preview renders, and real GPU checks.

### Single-Threaded Web (WASM) CPU Budget & Fixed-Step Invariance

- Single-threaded Godot WebAssembly executes GDScript much slower than
  native builds; running high physics tick rates with generous
  `max_physics_substeps` triggers a fixed-step spiral of death at
  elevated `simSpeed` even when WebGL draw cost is negligible.
- Keep Web profiles in `RenderQualityProfile` on lower `physics_hz` and
  tight `max_physics_substeps`, relying on `FixedStep` +
  `CarMeshBuilder` pose interpolation for smooth high-Hz rendering.
- Key any AI tick decimation in `SimulationStep` strictly to the
  deterministic fixed-step counter (never visual frame boundaries) and
  reset it on round reset (`ShowDirector.reset_round`) so fixed-step
  FPS invariance stays exact.

### Android Threading & Physical Viewport Scaling Quirks

- **Android `thread_model` crash:** Godot 4.4's Android
  `DisplayServer` does not support the separate render thread
  (`rendering/driver/threads/thread_model=2`) and crashes on startup
  (`SIGSEGV`). Keep the default thread model and use
  `WorkerThreadPool` on pure `RefCounted` physics passes instead
  (gated off on Web and single-core hosts), keeping cross-racer reads
  isolated to snapshot arrays inside `SpatialIndex`.
- **Physical size under `canvas_items` stretch:**
  `Viewport.get_visible_rect().size` reports the logical base size
  rather than the physical window buffer. When computing
  `Viewport.scaling_3d_scale` pixel ceilings or logging 3D dimensions
  in `TvPerfScaler` / `PerfProfilerOverlay`, use
  `DisplayServer.window_get_size()` (when non-headless and valid) so
  low-resolution Android devices are neither over-downscaled nor
  misreported.
- **Toybox UI font axes & focus wiring (`ToyboxTheme`, `ToyboxWidgets`):**
  In Godot 4.4 GDScript, `TextServer.name_to_tag()` is non-static and
  fails to parse when called on the class directly — specify variable
  font axes in `FontVariation.variation_opentype` via integer OpenType
  axis tags instead. Guard `Control.get_path()` calls inside
  focus-neighbor wiring helpers (`FocusHelper`) with `is_inside_tree()`
  so controls built during `_init()` do not emit tree errors before
  entering the `SceneTree`.
- **Deferred deck refreshes & scroll-on-focus (`ToyboxDeck`, `FocusHelper`):**
  Defer `ScrollContainer.ensure_control_visible` inside focus-follow
  helpers (`FocusHelper.ensure_visible_on_focus`), reset scroll to the
  top when rebuilding card grids, and re-run `focus_initial()` after
  any `call_deferred` post-open refresh so pre-layout header shifts do
  not clip the top card row or wipe the initial TV focus ring.
- **Web tooltips & icon glyphs (`ToyboxWidgets.ToyTooltip`, `tv-godot/assets/icons/`):**
  In Godot 4.4 Web release builds, native `Control.tooltip_text` spawns
  an embedded `PopupPanel` on `root:<Window>` whose teardown triggers an
  engine-internal `tree_exited` disconnect error, and Web WASM has no
  system fallback font for symbol glyphs missing from `Nunito[wght].ttf`.
  Use `ToyboxWidgets.ToyTooltip.attach(...)` instead of `tooltip_text`,
  and SVG icons in `tv-godot/assets/icons/` instead of Unicode symbols.
- **Global hotkey guard around text inputs (`main.gd._input`):**
  Because `main.gd._input()` runs before GUI controls consume keystrokes,
  keep keyboard shortcut dispatch (`_hotkey_handlers`) gated on
  `_is_text_input_focused()` (`LineEdit` / `TextEdit`) so typing in
  search, seed, or rename inputs never triggers playback or navigation
  shortcuts.
- **SceneTree lifecycle & `HTTPRequest` guards (`StreamHostController`, `GodotHttpTransport`, `main.gd`):**
  Never spawn `HTTPRequest` children or fire async network teardown
  calls inside `_exit_tree()` (pass `notify_signaling = false` to
  `StreamHostController.stop_host()` on tree exit) — Godot locks parent
  nodes while tearing down children, causing `add_child()` failures and
  `ERR_UNCONFIGURED` (`!is_inside_tree()`). Keep `GodotHttpTransport`
  (`firebase_rest_client.gd`) guarded on `is_inside_tree()` and
  `not is_queued_for_deletion()` (freeing rejected request nodes), and
  defer startup HTTP calls (such as update checks in `main.gd`) out of
  `_ready()`.

## 5. World Building Prop Pipeline & Export Templates

### Full Standard Templates During Development

- `docker/godot-android/build-web.sh` and
  `docker/godot-android/build-apk.sh` default to full standard Godot
  export templates during active development so all engine modules stay
  available.
- Keep `docker/godot-android/stripped-templates/custom.py` intact for a
  later re-strip audit; opt in with `PLAYHOUSE_USE_STRIPPED_TEMPLATES=1`
  only after re-auditing active modules and rebuilding templates.

### Hybrid Procedural + `.glb` Prop Authoring (`PropBatchHelper`)

- Author architectural room shells and track-aligned terrain as merged
  procedural `ArrayMesh` geometry, repeated scenery/clutter as
  `MultiMeshInstance3D` batches, and hero landmarks as `.glb`
  / `.tscn` assets under `tv-godot/assets/props/`.
- Load hero props via `PropBatchHelper.instantiate_prop(...)` so
  imported surfaces automatically receive `world_prop.gdshader` and
  inherit camera sightline see-through cutouts.
- Wire every `EnvironmentProvider` into `RenderQualityProfile` detail
  tiers via `PropBatchHelper.apply_detail_tier(...)` and avoid
  per-frame heap allocations inside `update_environment()` /
  `update_rig()`.
