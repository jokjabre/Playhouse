# Engine & Contracts Reference

Operational constraints, rendering contracts, cross-runtime checklists,
and runtime quirks for AI agents working on Playhouse.

Consult before designing new vehicles/assets, modifying `tv-godot/`
rendering or batching, extending cross-runtime schemas,
or previewing Web exports.

## 1. Design Decisions & Vehicle Geometry Contract

### Standard Vehicle Envelope & Coordinate Frame

All vehicle chassis MUST conform to the shared diecast coordinate frame
and footprint unless a deliberate archetype exception
(e.g., `monster-truck`) is warranted:

- **Axes:** `+Z` forward, `+Y` up, `+X` left,
  centered at `X = 0`, wheels resting on `Y = 0`.
- **Footprint:**
  - Width `0.54–0.66 m` (`X`)
  - Length `1.32–1.40 m` (`Z`)
  - Height `0.50–0.72 m` (`Y`)
- **Standard wheel anchor constants**
  (`tv-godot/src/rendering/models/car_mesh_builder.gd`):
  - `WHEEL_HALF_TRACK_X = 0.31`
  - `WHEEL_FRONT_Z = 0.41`
    (center `Y = 0.165`, `monster-truck = 0.225`)
  - `WHEEL_REAR_Z = -0.40`
    (center `Y = 0.180`, `monster-truck = 0.235`,
    rear scale `1.08x`)
- **Rule:** Keep wheel arches, nose, tail, and roof aligned to this
  envelope so shared wheels, headlights, taillights, exhaust flames,
  contact shadows, and roof lightbars attach cleanly without adding
  per-chassis branches inside `update_pack()`.

### Triangle & Performance Budget for Vehicles

- Target hardware: Android TV (Mobile Vulkan, 60 FPS)
  and WebGL2 (`gl_compatibility`), packs of up to 16 cars.
- Keep per-chassis mesh complexity low:
  hundreds to ~1–2k triangles max across paint + hardware.
- Never ship un-decimated high-poly models into the batched pack renderer.

## 2. Engine Quirks & Batching Architecture (`tv-godot/`)

### Unified Single-Pass MultiMesh per Chassis (`CarMeshBuilder`)

Every chassis is cached once in `CarChassisCatalog._chassis_cache`
(`car_chassis_catalog.gd`) as a single unified single-surface
`ArrayMesh` (`paint_mesh`) and rendered pack-wide via
`MultiMeshInstance3D` (1 draw call per unique chassis, regardless of
car count, color, livery, sunroof, or lighting):

- Body paint, accent hardware, dark trim, chrome, tinted glass,
  optional sunroof, headlights, and taillights are merged into
  `paint_mesh` with `ARRAY_COLOR = Color.WHITE` and material IDs
  tagged in `ARRAY_TEX_UV2`:
  - `UV2.x`:
    `0` paint, `1` accent, `2` dark trim, `3` chrome,
    `4` glass, `5` headlight, `6` taillight
  - `UV2.y`: `1.0` for optional sunroof vertices
    (collapsed in the vertex shader when `has_sunroof == false`),
    `0.0` otherwise

### `car_paint.gdshader` & Shared Atlas Contract

`car_paint.gdshader` is `unshaded` and uses two one-time startup
textures from `CarLiveryAtlas`:

- `128×128` Studio MatCap reflection LUT
- Mipmapped `1024×128` livery mask & sRGB color atlases
  with 4 px tile gutters

**Per-instance inputs** (populated in `CarMeshBuilder.setup_pack` /
`update_pack`):

- `COLOR.rgb`: linear base paint color (`paint_hex`)
- `COLOR.a`: dynamic brake factor
  (`0.0` cruise, `1.0` braking) driving taillight HDR glow
- `INSTANCE_CUSTOM.rgb`: linear accent color (`accent_hex`)
- `INSTANCE_CUSTOM.a`:
  `(livery_index + (has_sunroof ? 8 : 0) + tint_bucket * 16) / 256.0`
  - Integer range `0..127`
  - `tint_bucket ∈ [0..7]` indexes the 8-color linear window
    tint LUT (`lookup_tint_lut`) for batched racing packs

**Exact Showroom window tint override:**

- `use_exact_window_tint` (`0.0` in racing packs,
  `1.0` in `GarageShowroom`)
- `exact_window_tint` (`source_color`)

These allow the 3D Garage turntable to preview arbitrary RGB window
tints directly while racing packs keep 1-draw-call `MultiMesh`
batching via `tint_bucket`.

**Required UV layout on body paint vertices:**

- Top/hood/roof faces use top-down planar UVs:
  - `u = clamp((x + 0.36) / 0.72, 0.02, 0.98)`
  - `v = clamp((0.70 - z) / 1.40, 0.0, 1.0)`
- Vertical side-door faces (`|normal.x| > 0.72`) unwrap height
  `Y ∈ [0.13, 0.63]` into the outer U bands
  (`[0.02..0.16]` / `[0.84..0.98]`) so police badges and ambulance
  side crosses render unstretched.

**Vertical underbody AO coupling:**

- The shader bakes vertical AO using
  `smoothstep(0.11, 0.34, VERTEX.y)`.
- Shifting chassis geometry vertically outside `Y = 0.11..0.34`
  alters rocker/body shading.

### Pack-Wide Shared Wheels & 1-Draw-Call Emergency Lightbars

- All `4 * N` wheels across the pack render in one
  `MultiMeshInstance3D` (`_wheels_mm`) using `car_wheel.gdshader`:
  - `COLOR.rgb` = linear rim color
  - `INSTANCE_CUSTOM.r = wheel_style_id / 4.0`
    - `0` chrome-5spoke
    - `1` gold-mesh
    - `2` aero-disc
    - `3` redline with crimson tire sidewall ring
- All emergency roof lightbars across all 4 lightbar kinds render
  in one `MultiMeshInstance3D` (`PackLightbars`) using GPU-strobed
  `car_lightbar.gdshader`:
  - `COLOR.rgb` = left lens
  - `COLOR.a` = per-car phase offset
  - `INSTANCE_CUSTOM.rgb` = right lens
  - `INSTANCE_CUSTOM.a` = double-pulse flag
- Do NOT introduce per-chassis wheel meshes or non-uniform wheelbase
  overrides unless strictly required.
  - Per-chassis branching inside `update_pack()` adds hot-loop
    overhead and breaks wheel-well consistency.

### External 3D Model Import Constraints (`.glb` vs `.fbx`)

If an external 3D model is ever required:

- **Format:** Require `.glb` (glTF 2.0).
  - Never rely on raw `.fbx` in Godot 4.4 headless pipelines.
  - Pre-process in Blender/Python to:
    - Orient (`+Z` forward, `+Y` up)
    - Scale to the standard vehicle envelope
    - Decimate triangles
    - Tag material IDs into `UV2` (with `Color.WHITE` vertex color)
    - Bake top/side UVs onto paint surfaces
- **Surface sanitization quirk:**
  - Godot's glTF importer produces meshes with multiple surfaces,
    extra vertex attributes, tangents, or embedded materials that
    conflict with `CarMeshBuilder`'s `MultiMesh` + `material_override`
    pipeline.
  - Always extract and rebuild a clean single-surface `ArrayMesh`
    containing only:
    - `ARRAY_VERTEX`
    - `ARRAY_NORMAL`
    - `ARRAY_TEX_UV`
    - `ARRAY_TEX_UV2`
    - `ARRAY_COLOR`
    - `ARRAY_INDEX`

### Track Sampling & Narrowing Bounds Parity

- When adding or changing a field on `SimTypes.TrackSampleData`, update all
  sampling/copy helpers together:
  - `TrackGeometry.copy_sample_into`
  - `TrackGeometry.sample_track_at_s_into`
  - `RigidBody.sample_track_fast_into`
  - `TrackMeshBuilder._lerp_sample_and_rg` (if it affects geometry)
- `RigidBody.sample_track_fast_into` writes into reused scratch instances;
  omitting a field leaves it zero or stale from a previous racer/tick.
- Compute lateral wall clamp bounds through
  `TrackGeometry.compute_lateral_bounds_into(...)` in `TrackPhysics`
  (pre-advance and post-advance after `racer.s` moves) and in
  `Collisions._sync_adjusted_grounded_racer`.
- In post-advance pose sync, call `RigidBody.sample_track_fast_into` rather
  than `sample_track_frame_into` whenever re-clamping lateral position, since
  `sample_track_frame_into` skips `half_width`, `width_offset`, `bank_angle`,
  and `is_loop`.

### Track Surface Shading & Broken-Side Hazard Parity

- On textured track floor decks (`use_tex = 1.0`), `vtx_color.rgb` multiplies
  `albedo_tex`, and `COLOR.a` drives `v_stress = (1.0 - COLOR.a) * use_tex`
  in `track_surface_opaque.gdshader` and `track_surface_clear.gdshader`
  (blending toward pale bent plastic in `track_surface_common.gdshaderinc`).
  Keep `COLOR.a = 1.0` on intact floor vertices; rails (`use_tex = 0.0`) are
  gated off so their existing `0.44..0.65` vertex alpha stays unaffected.
- Any feature that removes a track side edge (e.g., `broken_left` /
  `broken_right`) must mask all three layers together:
  - Guardrails (`TrackHazardMesh.append_rails_with_hazards`)
  - Support pylons (`TrackMeshBuilder._collect_chunk_props`)
  - Upper safety barrier & posts (`TrackMeshBuilder._append_fence_side_masked`
    and `_append_fence_posts_at_sample_masked`, covering both translucent
    ribbon and opaque-bar modes)
- Keep boundary lookups inclusive on `[lo_s, hi_s]`
  (`TrackHazards.find_broken_edge_s`) so cut guardrails and fences meet
  `s_start` / `s_end` flush when a sample lands on a hazard boundary.
- Keep `TrackHazardMesh.append_floor_with_hazards` flushing consecutive
  intact spans through `TrackMeshBuilder._append_closed_floor_run` rather
  than emitting unshared per-quad strips across untouched road.

## 3. Cross-Runtime Extension Checklists

### Adding or Modifying a Vehicle Chassis ID

TypeScript and GDScript share no compiler.
Any change to `ChassisId` MUST update all 12 touchpoints in lockstep:

**Godot**

- `tv-godot/src/core/types/domain_types.gd`
  — `CHASSIS_IDS`
- `tv-godot/src/core/entities/car_spec.gd`
  — `CHASSIS_SPEC_TABLE`
- `tv-godot/src/core/entities/car_presets.gd`
  — `CHASSIS_METADATA`
  (+ `RIVAL_PRESET_DICTS` if rival)
- `tv-godot/src/rendering/models/emergency_parts.gd`
  — `LIGHTBAR_ANCHORS`, `HEADLIGHT_OFFSETS`
  (+ builder if emergency)
- `tv-godot/src/rendering/models/car_chassis_catalog.gd`
  — `_chassis_builders` + geometry builder

**Contract**

- `tv-godot/assets/contracts/scene.schema.json`
  — `$defs.CustomFleetSlot.properties.chassis.enum`

**Web**

- `src/types/index.ts` — `ChassisId`
- `src/entities/carSpec.ts` — `CHASSIS_SPEC_TABLE`
- `src/entities/carPresets.ts`
  — `CHASSIS_IDS` (+ `RIVAL_PRESETS` if rival)
- `src/storage/sceneCatalog.ts` — single-source `SCENE_CATALOG` (no hardcoded `VALID_CHASSIS`)

**Web UI**

- `src/ui/garage/garageOptions.ts`
  — `RACER_CHASSIS_OPTIONS` / `SPECIALTY_CHASSIS_OPTIONS` /
  `QUICK_ADD_VEHICLES`
- `src/ui/garage/GarageDrawer.tsx`
  — `CHASSIS_LABELS` (+ quick-add buttons if desired)

## 4. Build, Preview & Sandbox Quirks

### Local Godot Web Resolution (`public/godot/`)

- `src/godot/godotBridge.ts` loads WebAssembly assets from
  `./godot/` (`public/godot/`) by default, or from an explicit
  `baseUrl` option when passed directly.
  - There is no remote env-var fallback.
- `public/godot/` is gitignored and absent by default.
  - Editing `tv-godot/` alone has zero visible effect in the Web
    preview until you export locally:
    - `./scripts/gis-godot.sh build-web`
    - `./docker/godot-android/build-web.sh`
- Never commit `public/godot/`.

### Ephemeral `/tmp` Godot Toolchain (`scripts/gis-godot.sh`)

- In no-Docker Linux sandboxes, `scripts/gis-godot.sh` installs
  Godot `4.4.1-stable` and Web export templates into:
  - `/tmp/godot-bin`
  - `/tmp/godot-xdg` (`XDG_DATA_HOME`)
- Sandbox container resets wipe `/tmp`.
  - Before running Godot tests or Web exports, check
    `test -x /tmp/godot-bin/godot`.
  - Re-run `bash scripts/gis-godot.sh setup` if missing.

### Headless Browser & Software WebGL2 Caution

- Running the full Godot WebGL2 `<canvas>` inside headless Chromium
  (Playwright) executes on CPU SwiftShader and can saturate or hang
  the sandbox container if left open or repeatedly reloaded.
- **Verification strategy:**
  - Verify `tv-godot/` simulation, track, contract, and mesh
    invariants first with the headless Godot test suite:
Generate images with Nano Banana 3    - `bash scripts/gis-godot.sh test` (or
      `./docker/godot-android/run-tests.sh`)
    - Runs in seconds with no GPU
  - Keep any Playwright browser verification minimal.
  - Avoid prolonged 3D canvas loops.
  - Always close sessions immediately (`playwright-cli close-all`).
- **Software SwiftShader `MultiMeshInstance3D` drop quirk (verified):**
  - Under headless Chromium ANGLE Vulkan SwiftShader WebGL2
    (`gl_compatibility`), instanced `MultiMeshInstance3D` batches
    using `use_colors` + `use_custom_data` (`CarBody_*`,
    `PackWheels` — stride 64 with `GL_UNSIGNED_INT` attrib 15) can
    intermittently drop entire batches or frames with zero GL or
    console errors, while `PackShadowProxy` (stride 48, no attrib 15)
    still renders.
  - Verified as a SwiftShader/ANGLE issue rather than a shader, mesh,
    or `bufferSubData` bug: the exact same build passes with zero
    drops in desktop Godot 4.4.1 `opengl3` (Mesa llvmpipe), real GPU
    WebGL2 ANGLE Vulkan, and real GPU WebGL2 ANGLE OpenGL ES 3.2;
    buffer dumps confirmed valid orthonormal matrices and packed
    half-float values, and neither buffer orphaning (`gl.bufferData`)
    nor `gl.finish()` prevented the drop under SwiftShader.
  - Do NOT remove `MultiMesh` batching or `use_custom_data` to work
    around SwiftShader. Verify geometry/rendering via headless Godot
    tests, `PREVIEW_RENDER_DRIVER=opengl3 ./docker/godot-android/render-preview.sh`,
    and spot-checks on real GPU hardware.

## 5. World Building Prop Pipeline & Full-Engine Policy

### Full Standard Godot 4.4.1 Templates During Development

- `docker/godot-android/build-web.sh` and
  `docker/godot-android/build-apk.sh` default to full standard
  Godot 4.4.1 export templates during World Building.
  - This keeps all engine modules (`gltf`, `godot_physics_3d`,
    `noise`, `webp`, `raycast`) available without restriction.
- Keep `docker/godot-android/stripped-templates/custom.py` intact
  for the post-World-Building re-strip audit.
- Set `PLAYHOUSE_USE_STRIPPED_TEMPLATES=1` only after re-auditing
  active modules and rebuilding stripped templates.

### Hybrid Procedural + `.glb` Prop Authoring (`PropBatchHelper`)

- Author architectural room shells and track-aligned terrain as
  merged procedural `ArrayMesh` geometry
  (`PropBatchHelper.build_merged_box_mesh()`).
- Repeated scenery/clutter as 1-draw-call `MultiMeshInstance3D`
  batches (`PropBatchHelper.create_multimesh_batch()`).
- Hero landmarks as low-poly `.glb` / `.tscn` assets under
  `tv-godot/assets/props/<category>/<name>.glb`.
- Load hero props via
  `PropBatchHelper.instantiate_prop(path, true)` so every imported
  `MeshInstance3D` surface automatically receives
  `res://src/rendering/shaders/world_prop.gdshader` (preserving
  albedo color/texture, vertex color, roughness, and metallic)
  and inherits F5 camera sightline see-through cutouts automatically.
- Wire every `EnvironmentProvider` into standardized
  `RenderQualityProfile.env_detail_level` tiers via
  `PropBatchHelper.apply_detail_tier(...)`:
  - `0 = tv-low`
  - `1 = medium`
  - `2 = high`

**Target Budgets:**

- `< 50` total draw calls/frame on Android TV
  - `<= 16` location environment
  - `<= 4` adaptive finish rig
- `<= 45k` location triangles on `high`
  - `<= 25k` medium
  - `<= 12k` tv-low
- Zero per-frame heap allocations inside `update_environment()` /
  `update_rig()`
