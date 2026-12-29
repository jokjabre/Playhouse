class_name ToyPlasticTrackProvider extends TrackRendererProvider
## Default TrackRendererProvider rendering classic translucent/opaque snap-together
## plastic toy tracks: decks, loops, guardrails, snap-connector pylons, support piers,
## open-water foam rings & buoys, jump lips/beacons, loop clamps, safety fences, and
## start/finish gantries. Owns TrackMaterials and dispatches hazards via TrackHazardMesh.

const TRACK_TYPE_ID: String = "toy-plastic"

const SURFACE_REGULAR_FLOOR: int = 0
const SURFACE_LOOP_FLOOR: int = 1
const SURFACE_REGULAR_RAILS: int = 2
const SURFACE_LOOP_RAILS: int = 3

const LAYER_PYLONS: String = "pylons"
const LAYER_PIERS: String = "piers"
const LAYER_FOAM: String = "foam"
const LAYER_JUMP_LIPS: String = "jump_lips"
const LAYER_JUMP_BEACONS: String = "jump_beacons"
const LAYER_LOOP_CLAMPS: String = "loop_clamps"
const LAYER_FENCE_POSTS: String = "fence_posts"
const LAYER_BUOYS: String = "buoys"

const WALL_THICKNESS: float = TrackMeshUtil.WALL_THICKNESS
const FLOOR_THICKNESS: float = TrackMeshUtil.FLOOR_THICKNESS
const RIM_HEIGHT: float = 0.055
const PYLON_SPACING_M: float = 5.25
const PIER_SPACING_M: float = 18.0
const PIER_FOOT_DEPTH: float = 5.5
const SAFETY_FENCE_HEIGHT: float = 1.65

var _materials: TrackMaterials = null
var _desired_clear_track: bool = false
var _force_opaque: bool = false
var _shadow_receiving: bool = false


func get_track_type_id() -> String:
	return TRACK_TYPE_ID


func get_materials() -> TrackMaterials:
	return _materials


func setup_materials(
	course: SimTypes.TrackCourseData,
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary,
	lighting_mode: String
) -> void:
	var width_m: float = course.track_width_meters if (course != null and course.track_width_meters > 0.0) else ((course.track_half_width * 2.0) if course != null else 9.8)
	var lanes: int = TrackMaterials.derive_visual_lanes(width_m)
	var track_hex: String = str(track_config.get("trackColor", track_config.get("track_color", TrackMaterials.DEFAULT_TRACK_HEX)))
	if track_hex.is_empty():
		track_hex = TrackMaterials.DEFAULT_TRACK_HEX
	var clear_track: bool = bool(track_config.get("clearTrack", track_config.get("clear_track", false)))
	_desired_clear_track = clear_track

	if _materials == null:
		_materials = TrackMaterials.new(lanes, track_hex, clear_track and not _force_opaque)
	else:
		_materials.set_clear_track(clear_track and not _force_opaque)
	_materials.set_shadow_receiving(_shadow_receiving)
	_materials.apply_visuals(visuals, track_config, lighting_mode, lanes)
	_sync_transparency()


func apply_visuals(
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary,
	lighting_mode: String,
	course: SimTypes.TrackCourseData = null
) -> void:
	if _materials == null:
		setup_materials(course, visuals, track_config, lighting_mode)
		return
	if track_config.has("clearTrack") or track_config.has("clear_track"):
		_desired_clear_track = bool(track_config.get("clearTrack", track_config.get("clear_track", _desired_clear_track)))
	var lanes: int = -1
	if course != null:
		var width_m: float = course.track_width_meters if course.track_width_meters > 0.0 else course.track_half_width * 2.0
		lanes = TrackMaterials.derive_visual_lanes(width_m)
	_materials.apply_visuals(visuals, track_config, lighting_mode, lanes)
	_sync_transparency()


func set_shadow_receiving(enabled: bool) -> void:
	_shadow_receiving = enabled
	if _materials != null:
		_materials.set_shadow_receiving(enabled)


func set_force_opaque(force: bool) -> void:
	_force_opaque = force
	_sync_transparency()


func _sync_transparency() -> void:
	if _materials == null:
		return
	_materials.set_clear_track(false if _force_opaque else _desired_clear_track)


func update_animated(elapsed: float) -> void:
	if _materials != null:
		_materials.update_animated(elapsed)


func get_surface_material(surface_kind: int) -> Material:
	if _materials == null:
		return null
	if surface_kind == SURFACE_REGULAR_FLOOR:
		return _materials.track_mat
	if surface_kind == SURFACE_LOOP_FLOOR:
		return _materials.loop_floor_mat
	if surface_kind == SURFACE_REGULAR_RAILS:
		return _materials.rail_mat
	if surface_kind == SURFACE_LOOP_RAILS:
		return _materials.loop_rail_mat
	return _materials.track_mat


func get_safety_barrier_material(opaque_bars_only: bool) -> Material:
	if _materials == null:
		return null
	return _materials.safety_barrier_opaque_mat if opaque_bars_only else _materials.safety_barrier_mat


func get_prop_layer_specs(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> Array[PropLayerSpec]:
	if _materials == null or course == null:
		return []
	var hw: float = course.track_half_width
	var is_open_water: bool = blueprint != null and blueprint.has_capability("open-water")
	var specs: Array[PropLayerSpec] = [
		PropLayerSpec.make(LAYER_PYLONS, "GuardrailPylons", build_pylon_clip_mesh(hw), _materials.pylon_clip_mat, true, false, 3.5, 192, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_PIERS, "SkyPiers", build_pier_column_mesh(), _materials.pier_mat, true, false, 2.0, 48, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_JUMP_LIPS, "JumpLips", build_jump_lip_mesh(hw), _materials.jump_lip_mat, false, false, 3.0, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
		PropLayerSpec.make(LAYER_JUMP_BEACONS, "JumpBeacons", build_jump_beacon_mesh(), _materials.jump_beacon_mat, false, false, 1.5, 32, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
		PropLayerSpec.make(LAYER_LOOP_CLAMPS, "LoopClamps", build_unit_box_mesh(), _materials.gantry_mat, true, false, 2.5, 64, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
		PropLayerSpec.make(LAYER_FENCE_POSTS, "SafetyFencePosts", build_fence_post_mesh(), _materials.fence_post_mat, false, false, 2.0, 256, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
	]
	if is_open_water:
		specs.append(
			PropLayerSpec.make(LAYER_FOAM, "PierFoamRings", build_foam_ring_mesh(), _materials.foam_ring_mat, false, false, 2.0, 48, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 1, false)
		)
		specs.append(
			PropLayerSpec.make(LAYER_BUOYS, "SplashBuoys", build_buoy_mesh(), _materials.buoy_mat, false, false, 3.0, 8, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, true)
		)
	return specs


func build_chunk(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	rail_height_m: float,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null
) -> ChunkBuildOutput:
	return build_chunk_output(
		course, slice, _materials, rail_height_m, blueprint, commit_mesh, parent_circuit, cutout_spur
	)


func build_landmarks(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinaleTypes.FinaleEndcapSpec = null
) -> LandmarkBuildOutput:
	return build_landmark_output(course, _materials, blueprint, endcap)


func build_safety_barrier(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	rail_height_m: float,
	opaque_bars_only: bool = false,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null
) -> SafetyBarrierOutput:
	return build_safety_barrier_output(
		course, slice, _materials, rail_height_m, opaque_bars_only, commit_mesh, parent_circuit, cutout_spur
	)


func dispose() -> void:
	_materials = null


static func build_chunk_output(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	materials: TrackMaterials,
	rail_height_m: float = 0.87,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null
) -> ChunkBuildOutput:
	var result := ChunkBuildOutput.new()
	result.chunk_id = slice.id
	result.s_start = slice.s_start
	result.s_end = slice.s_end

	var mesh: ArrayMesh = ArrayMesh.new() if commit_mesh else null
	result.mesh = mesh
	if course == null or course.samples.is_empty():
		return result

	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var s_idx0: int = clampi(slice.sample_start_index, 0, samples.size() - 1)
	var s_idx1: int = clampi(slice.sample_end_index, s_idx0, samples.size() - 1)
	if s_idx1 - s_idx0 < 1:
		return result

	var width_m: float = course.track_width_meters if course.track_width_meters > 0.0 else course.track_half_width * 2.0
	var visual_lanes: int = TrackMaterials.derive_visual_lanes(width_m)
	var floor_steps: int = visual_lanes * 2 if visual_lanes <= 2 else visual_lanes
	var wall_h: float = clampf(rail_height_m, SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
	var rg_pool: Array[TrackGeometry.TrackRailGeometry] = []
	var floor_under_arr := PackedFloat32Array()
	var sec_ao_arr := PackedFloat32Array()

	var reg_floor := TrackMeshUtil.MeshAccum.new()
	var loop_floor := TrackMeshUtil.MeshAccum.new()
	var reg_rails := TrackMeshUtil.MeshAccum.new()
	var loop_rails := TrackMeshUtil.MeshAccum.new()

	var sub_runs: Array[Dictionary] = TrackMeshUtil.split_sample_runs(samples, s_idx0, s_idx1, course.is_closed_loop)
	for sub in sub_runs:
		var is_loop: bool = bool(sub["is_loop"])
		var run_samples: Array[SimTypes.TrackSampleData] = sub["samples"]
		var cap_start: bool = bool(sub["cap_start"])
		var cap_end: bool = bool(sub["cap_end"])
		var floor_acc: TrackMeshUtil.MeshAccum = loop_floor if is_loop else reg_floor
		var rail_acc: TrackMeshUtil.MeshAccum = loop_rails if is_loop else reg_rails

		_precompute_run_geometry(run_samples, wall_h, rg_pool, floor_under_arr, sec_ao_arr)
		var run_has_hazards: bool = (
			not is_loop
			and not course.hazards.is_empty()
			and TrackHazards.has_hazard_in_range(course.hazards, run_samples[0].s, run_samples[run_samples.size() - 1].s)
		)
		if parent_circuit != null:
			_append_closed_floor_run_masked(
				floor_acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, floor_steps, cap_end, parent_circuit
			)
		elif run_has_hazards:
			TrackHazardMesh.append_floor_with_hazards(
				floor_acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, floor_steps, cap_start, cap_end, course.hazards
			)
		else:
			append_closed_floor_run(floor_acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, floor_steps, cap_start, cap_end)
		if parent_circuit != null or cutout_spur != null:
			_append_closed_rails_run_masked(
				rail_acc, run_samples, rg_pool, sec_ao_arr, cap_start, cap_end, wall_h, course, parent_circuit, cutout_spur
			)
		elif run_has_hazards:
			TrackHazardMesh.append_rails_with_hazards(
				rail_acc, run_samples, rg_pool, sec_ao_arr, cap_start, cap_end, course.hazards, wall_h
			)
		else:
			append_closed_rails_run(rail_acc, run_samples, rg_pool, sec_ao_arr, cap_start, cap_end)

	var mat_reg_f: Material = materials.track_mat if materials != null else null
	var mat_loop_f: Material = materials.loop_floor_mat if materials != null else null
	var mat_reg_r: Material = materials.rail_mat if materials != null else null
	var mat_loop_r: Material = materials.loop_rail_mat if materials != null else null
	_commit_surface_if_nonempty(mesh, reg_floor, mat_reg_f, SURFACE_REGULAR_FLOOR, result)
	_commit_surface_if_nonempty(mesh, loop_floor, mat_loop_f, SURFACE_LOOP_FLOOR, result)
	_commit_surface_if_nonempty(mesh, reg_rails, mat_reg_r, SURFACE_REGULAR_RAILS, result)
	_commit_surface_if_nonempty(mesh, loop_rails, mat_loop_r, SURFACE_LOOP_RAILS, result)

	_collect_chunk_props(course, slice, samples, s_idx0, s_idx1, result, blueprint, parent_circuit)
	return result


static func _precompute_run_geometry(
	run_samples: Array[SimTypes.TrackSampleData],
	wall_h: float,
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array
) -> void:
	var n: int = run_samples.size()
	while rg_pool.size() < n:
		rg_pool.append(TrackGeometry.TrackRailGeometry.new())
	if floor_under_arr.size() < n:
		floor_under_arr.resize(n)
	if sec_ao_arr.size() < n:
		sec_ao_arr.resize(n)

	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		TrackGeometry.compute_track_rail_geometry_into(smp, wall_h, rg)
		floor_under_arr[i] = FLOOR_THICKNESS / maxf(0.6, cos(rg.bank_angle))
		sec_ao_arr[i] = TrackMeshUtil.sample_section_ao(smp)


static func _commit_surface_if_nonempty(
	mesh: ArrayMesh,
	acc: TrackMeshUtil.MeshAccum,
	mat: Material,
	surface_kind: int,
	result: ChunkBuildOutput
) -> void:
	if acc.is_empty():
		return
	var arrays: Array = acc.build_arrays()
	if arrays.is_empty():
		return
	if mesh != null:
		var surf_idx: int = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mat != null:
			mesh.surface_set_material(surf_idx, mat)
	result.surface_kinds.append(surface_kind)
	result.surface_arrays.append(arrays)
	if result.aabb.size == Vector3.ZERO and result.aabb.position == Vector3.ZERO:
		result.aabb = acc.aabb
	else:
		result.aabb = result.aabb.merge(acc.aabb)


static func append_closed_floor_run(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array,
	floor_steps: int,
	cap_start: bool,
	cap_end: bool
) -> void:
	var n: int = run_samples.size()
	var top_cols: int = floor_steps + 3
	var inv_floor_steps: float = 1.0 / float(floor_steps)

	# 1. Top driving surface (left -> right, +flat_right cross tangent = +flat_up).
	var top_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var v_coord: float = smp.s * 0.25
		var outer_ao: float = 0.88 * sec_ao
		var outer_col := Color(outer_ao, outer_ao, outer_ao, 1.0)

		var p_left_outer := smp.pos + rg.flat_right * (rg.left_wall_x - WALL_THICKNESS) + rg.flat_up * (rg.left_floor_y - 0.005)
		acc.push_vertex(p_left_outer, rg.flat_up, Vector2(0.02, v_coord), outer_col)

		for k in range(floor_steps + 1):
			var frac: float = float(k) * inv_floor_steps
			var edge_dist: float = minf(frac, 1.0 - frac)
			var corner_ao: float = (0.82 if edge_dist < 0.01 else (0.94 if edge_dist < 0.26 else 1.0)) * sec_ao
			var lx: float = lerpf(rg.left_wall_x, rg.right_wall_x, frac)
			var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, frac)
			var pt := smp.pos + rg.flat_right * lx + rg.flat_up * ly
			acc.push_vertex(pt, rg.flat_up, Vector2(0.2 + 0.6 * frac, v_coord), Color(corner_ao, corner_ao, corner_ao, 1.0))

		var p_right_outer := smp.pos + rg.flat_right * (rg.right_wall_x + WALL_THICKNESS) + rg.flat_up * (rg.right_floor_y - 0.005)
		acc.push_vertex(p_right_outer, rg.flat_up, Vector2(0.98, v_coord), outer_col)
	TrackMeshUtil.stitch_quad_strip(acc, top_start, n, top_cols)

	# 2. Right outer edge (top -> bottom, -flat_up cross tangent = +flat_right).
	var right_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var floor_under: float = floor_under_arr[i]
		var sec_ao: float = sec_ao_arr[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var rx: float = rg.right_wall_x + WALL_THICKNESS
		var pt_top := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - 0.005)
		var pt_bot := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - floor_under)
		acc.push_vertex(pt_top, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
		acc.push_vertex(pt_bot, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
	TrackMeshUtil.stitch_quad_strip(acc, right_start, n, 2)

	# 3. Bottom underside (right -> left, -flat_right cross tangent = -flat_up).
	var bot_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var floor_under: float = floor_under_arr[i]
		var sec_ao: float = sec_ao_arr[i] * 0.78
		var v_coord: float = smp.s * 0.25
		var bot_col := Color(sec_ao, sec_ao, sec_ao, 1.0)
		var p_r := smp.pos + rg.flat_right * (rg.right_wall_x + WALL_THICKNESS) + rg.flat_up * (rg.right_floor_y - floor_under)
		var p_l := smp.pos + rg.flat_right * (rg.left_wall_x - WALL_THICKNESS) + rg.flat_up * (rg.left_floor_y - floor_under)
		acc.push_vertex(p_r, -rg.flat_up, Vector2(0.12, v_coord), bot_col)
		acc.push_vertex(p_l, -rg.flat_up, Vector2(0.02, v_coord), bot_col)
	TrackMeshUtil.stitch_quad_strip(acc, bot_start, n, 2)

	# 4. Left outer edge (bottom -> top, +flat_up cross tangent = -flat_right).
	var left_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var floor_under: float = floor_under_arr[i]
		var sec_ao: float = sec_ao_arr[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var lx: float = rg.left_wall_x - WALL_THICKNESS
		var pt_bot := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - floor_under)
		var pt_top := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - 0.005)
		acc.push_vertex(pt_bot, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
		acc.push_vertex(pt_top, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
	TrackMeshUtil.stitch_quad_strip(acc, left_start, n, 2)

	if cap_start:
		append_rect_end_cap(acc, run_samples[0], rg_pool[0], floor_under_arr[0], true)
	if cap_end:
		append_rect_end_cap(acc, run_samples[n - 1], rg_pool[n - 1], floor_under_arr[n - 1], false)


static func _append_trimmed_floor_subrun(
	acc: TrackMeshUtil.MeshAccum,
	seg_samples: Array[SimTypes.TrackSampleData],
	seg_rgs: Array[TrackGeometry.TrackRailGeometry],
	seg_under: PackedFloat32Array,
	seg_ao: PackedFloat32Array,
	seg_lx: PackedFloat32Array,
	seg_rx: PackedFloat32Array,
	floor_steps: int,
	cap_end: bool
) -> void:
	var n: int = seg_samples.size()
	if n < 2:
		return
	var cols: int = floor_steps + 1
	var inv_steps: float = 1.0 / float(floor_steps)

	var top_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var sec_ao: float = seg_ao[i]
		var v_coord: float = smp.s * 0.25
		var tl: float = seg_lx[i]
		var tr: float = seg_rx[i]
		var full_span: float = maxf(1e-4, rg.right_wall_x - rg.left_wall_x)
		for k in range(cols):
			var local_frac: float = float(k) * inv_steps
			var lx: float = lerpf(tl, tr, local_frac)
			var wall_frac: float = clampf((lx - rg.left_wall_x) / full_span, 0.0, 1.0)
			var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, wall_frac)
			var u_coord: float = clampf(0.2 + 0.6 * ((lx - rg.left_wall_x) / full_span), 0.02, 0.98)
			var edge_dist: float = minf(wall_frac, 1.0 - wall_frac)
			var corner_ao: float = (0.86 if edge_dist < 0.02 else (0.94 if edge_dist < 0.24 else 1.0)) * sec_ao
			var pt := smp.pos + rg.flat_right * lx + rg.flat_up * ly
			acc.push_vertex(pt, rg.flat_up, Vector2(u_coord, v_coord), Color(corner_ao, corner_ao, corner_ao, 1.0))
	TrackMeshUtil.stitch_quad_strip(acc, top_start, n, cols)

	var right_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var floor_under: float = seg_under[i]
		var sec_ao: float = seg_ao[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var rx: float = seg_rx[i]
		var wall_frac: float = clampf((rx - rg.left_wall_x) / maxf(1e-4, rg.right_wall_x - rg.left_wall_x), 0.0, 1.0)
		var ry: float = lerpf(rg.left_floor_y, rg.right_floor_y, wall_frac)
		var pt_top := smp.pos + rg.flat_right * rx + rg.flat_up * (ry - 0.005)
		var pt_bot := smp.pos + rg.flat_right * rx + rg.flat_up * (ry - floor_under)
		acc.push_vertex(pt_top, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
		acc.push_vertex(pt_bot, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
	TrackMeshUtil.stitch_quad_strip(acc, right_start, n, 2)

	var bot_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var floor_under: float = seg_under[i]
		var sec_ao: float = seg_ao[i] * 0.78
		var v_coord: float = smp.s * 0.25
		var bot_col := Color(sec_ao, sec_ao, sec_ao, 1.0)
		var lx: float = seg_lx[i]
		var rx: float = seg_rx[i]
		var full_span: float = maxf(1e-4, rg.right_wall_x - rg.left_wall_x)
		var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, clampf((lx - rg.left_wall_x) / full_span, 0.0, 1.0))
		var ry: float = lerpf(rg.left_floor_y, rg.right_floor_y, clampf((rx - rg.left_wall_x) / full_span, 0.0, 1.0))
		var p_r := smp.pos + rg.flat_right * rx + rg.flat_up * (ry - floor_under)
		var p_l := smp.pos + rg.flat_right * lx + rg.flat_up * (ly - floor_under)
		acc.push_vertex(p_r, -rg.flat_up, Vector2(0.12, v_coord), bot_col)
		acc.push_vertex(p_l, -rg.flat_up, Vector2(0.02, v_coord), bot_col)
	TrackMeshUtil.stitch_quad_strip(acc, bot_start, n, 2)

	var left_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var floor_under: float = seg_under[i]
		var sec_ao: float = seg_ao[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var lx: float = seg_lx[i]
		var wall_frac: float = clampf((lx - rg.left_wall_x) / maxf(1e-4, rg.right_wall_x - rg.left_wall_x), 0.0, 1.0)
		var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, wall_frac)
		var pt_bot := smp.pos + rg.flat_right * lx + rg.flat_up * (ly - floor_under)
		var pt_top := smp.pos + rg.flat_right * lx + rg.flat_up * (ly - 0.005)
		acc.push_vertex(pt_bot, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
		acc.push_vertex(pt_top, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
	TrackMeshUtil.stitch_quad_strip(acc, left_start, n, 2)

	if cap_end:
		append_rect_end_cap(acc, seg_samples[n - 1], seg_rgs[n - 1], seg_under[n - 1], false)


static func _append_closed_floor_run_masked(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array,
	floor_steps: int,
	cap_end: bool,
	parent_circuit: SimTypes.TrackCourseData
) -> void:
	var n: int = run_samples.size()
	var seg_samples: Array[SimTypes.TrackSampleData] = []
	var seg_rgs: Array[TrackGeometry.TrackRailGeometry] = []
	var seg_under := PackedFloat32Array()
	var seg_ao := PackedFloat32Array()
	var seg_lx := PackedFloat32Array()
	var seg_rx := PackedFloat32Array()

	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var span := TrackMeshUtil.compute_trimmed_floor_span(smp, rg, parent_circuit, WALL_THICKNESS)
		if span.z > 0.5:
			seg_samples.append(smp)
			seg_rgs.append(rg)
			seg_under.append(floor_under_arr[i])
			seg_ao.append(sec_ao_arr[i])
			seg_lx.append(span.x)
			seg_rx.append(span.y)
		elif seg_samples.size() >= 2:
			_append_trimmed_floor_subrun(acc, seg_samples, seg_rgs, seg_under, seg_ao, seg_lx, seg_rx, floor_steps, false)
			seg_samples.clear()
			seg_rgs.clear()
			seg_under.clear()
			seg_ao.clear()
			seg_lx.clear()
			seg_rx.clear()
		else:
			seg_samples.clear()
			seg_rgs.clear()
			seg_under.clear()
			seg_ao.clear()
			seg_lx.clear()
			seg_rx.clear()

	if seg_samples.size() >= 2:
		_append_trimmed_floor_subrun(acc, seg_samples, seg_rgs, seg_under, seg_ao, seg_lx, seg_rx, floor_steps, cap_end)


static func append_rect_end_cap(
	acc: TrackMeshUtil.MeshAccum,
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	floor_under: float,
	is_start: bool
) -> void:
	var lx: float = rg.left_wall_x - WALL_THICKNESS
	var rx: float = rg.right_wall_x + WALL_THICKNESS
	var tl := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - 0.005)
	var tr := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - 0.005)
	var br := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - floor_under)
	var bl := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - floor_under)
	var nrm: Vector3 = -smp.tangent if is_start else smp.tangent
	var col := Color(0.84, 0.84, 0.84, 1.0)
	var i_tl: int = acc.push_vertex(tl, nrm, Vector2(0.02, 0.0), col)
	var i_tr: int = acc.push_vertex(tr, nrm, Vector2(0.14, 0.0), col)
	var i_br: int = acc.push_vertex(br, nrm, Vector2(0.14, 0.2), col)
	var i_bl: int = acc.push_vertex(bl, nrm, Vector2(0.02, 0.2), col)
	if is_start:
		acc.push_quad_cw(i_bl, i_tl, i_tr, i_br)
	else:
		acc.push_quad_cw(i_br, i_tr, i_tl, i_bl)


static func append_closed_rails_run(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	sec_ao_arr: PackedFloat32Array,
	cap_start: bool,
	cap_end: bool
) -> void:
	append_single_rail_run(acc, run_samples, rg_pool, sec_ao_arr, true, cap_start, cap_end)
	append_single_rail_run(acc, run_samples, rg_pool, sec_ao_arr, false, cap_start, cap_end)


static func _append_closed_rails_run_masked(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	sec_ao_arr: PackedFloat32Array,
	cap_start: bool,
	cap_end: bool,
	wall_h: float,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData
) -> void:
	for is_left in [true, false]:
		var n: int = run_samples.size()
		var seg_samples: Array[SimTypes.TrackSampleData] = []
		var seg_rgs: Array[TrackGeometry.TrackRailGeometry] = []
		var seg_ao := PackedFloat32Array()
		var prev_masked: bool = false
		var seg_cap_start: bool = cap_start

		for i in range(n):
			var smp := run_samples[i]
			var rg := rg_pool[i]
			var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
			var y_pos: float = rg.left_floor_y if is_left else rg.right_floor_y
			var world_p := smp.pos + rg.flat_right * x_pos + rg.flat_up * y_pos
			var broken_here: bool = (
				course != null
				and not course.hazards.is_empty()
				and TrackHazards.is_side_broken_at(course.hazards, smp.s, is_left)
			)
			var masked: bool = broken_here or TrackMeshUtil.should_mask_side_point(world_p, is_left, course, parent_circuit, cutout_spur, WALL_THICKNESS)

			if not masked:
				if i > 0 and prev_masked:
					var bnd := TrackMeshUtil.find_side_boundary_entry(
						run_samples[i - 1], smp, true, is_left, wall_h, false, course, parent_circuit, cutout_spur, WALL_THICKNESS
					)
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					seg_ao.append(float(bnd["ao"]))
					seg_cap_start = true
				elif seg_samples.is_empty():
					seg_cap_start = cap_start and i == 0
				seg_samples.append(smp)
				seg_rgs.append(rg)
				seg_ao.append(sec_ao_arr[i])
			else:
				if i > 0 and not prev_masked and not seg_samples.is_empty():
					var bnd := TrackMeshUtil.find_side_boundary_entry(
						run_samples[i - 1], smp, false, is_left, wall_h, false, course, parent_circuit, cutout_spur, WALL_THICKNESS
					)
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					seg_ao.append(float(bnd["ao"]))
					if seg_samples.size() >= 2:
						append_single_rail_run(acc, seg_samples, seg_rgs, seg_ao, is_left, seg_cap_start, true)
				seg_samples.clear()
				seg_rgs.clear()
				seg_ao.clear()
			prev_masked = masked

		if seg_samples.size() >= 2:
			append_single_rail_run(acc, seg_samples, seg_rgs, seg_ao, is_left, seg_cap_start, cap_end)


static func append_single_rail_run(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	sec_ao_arr: PackedFloat32Array,
	is_left: bool,
	cap_start: bool,
	cap_end: bool
) -> void:
	var n: int = run_samples.size()

	# Outer vertical face.
	var outer_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_outer: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else (rg.right_wall_x + WALL_THICKNESS)
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var y_rim: float = maxf(y_bot + 0.04, y_top - RIM_HEIGHT)
		var nrm: Vector3 = -rg.flat_right if is_left else rg.flat_right
		var v_coord: float = smp.s * 0.25

		var wall_col := Color(0.90 * sec_ao, 0.90 * sec_ao, 0.90 * sec_ao, 0.44)
		var rim_col := Color(0.95 * sec_ao, 0.88 * sec_ao, 0.82 * sec_ao, 1.0)
		var base_p := smp.pos + rg.flat_right * x_outer

		if is_left:
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
		else:
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
	TrackMeshUtil.stitch_quad_strip(acc, outer_start, n, 3)

	# Top rim crest.
	var top_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_l: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else rg.right_wall_x
		var x_r: float = rg.left_wall_x if is_left else (rg.right_wall_x + WALL_THICKNESS)
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var rim_ao: float = minf(1.0, sec_ao * 1.04)
		var rim_col := Color(1.0 * rim_ao, 0.93 * rim_ao, 0.87 * rim_ao, 1.0)
		var v_coord: float = smp.s * 0.25
		var top_off := smp.pos + rg.flat_up * y_top
		acc.push_vertex(top_off + rg.flat_right * x_l, rg.flat_up, Vector2(0.0, v_coord), rim_col)
		acc.push_vertex(top_off + rg.flat_right * x_r, rg.flat_up, Vector2(1.0, v_coord), rim_col)
	TrackMeshUtil.stitch_quad_strip(acc, top_start, n, 2)

	# Inner vertical face.
	var inner_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_inner: float = rg.left_wall_x if is_left else rg.right_wall_x
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var y_rim: float = maxf(y_bot + 0.04, y_top - RIM_HEIGHT)
		var nrm: Vector3 = rg.flat_right if is_left else -rg.flat_right
		var v_coord: float = smp.s * 0.25

		var wall_col := Color(0.92 * sec_ao, 0.92 * sec_ao, 0.92 * sec_ao, 0.44)
		var rim_col := Color(0.95 * sec_ao, 0.88 * sec_ao, 0.82 * sec_ao, 1.0)
		var base_p := smp.pos + rg.flat_right * x_inner

		if is_left:
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
		else:
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
	TrackMeshUtil.stitch_quad_strip(acc, inner_start, n, 3)

	# Bottom edge.
	var bot_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i] * 0.78
		var x_l: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else rg.right_wall_x
		var x_r: float = rg.left_wall_x if is_left else (rg.right_wall_x + WALL_THICKNESS)
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var bot_col := Color(sec_ao, sec_ao, sec_ao, 0.50)
		var v_coord: float = smp.s * 0.25
		var bot_off := smp.pos + rg.flat_up * y_bot
		acc.push_vertex(bot_off + rg.flat_right * x_r, -rg.flat_up, Vector2(1.0, v_coord), bot_col)
		acc.push_vertex(bot_off + rg.flat_right * x_l, -rg.flat_up, Vector2(0.0, v_coord), bot_col)
	TrackMeshUtil.stitch_quad_strip(acc, bot_start, n, 2)

	if cap_start:
		_append_rail_end_cap(acc, run_samples[0], rg_pool[0], is_left, true)
	if cap_end:
		_append_rail_end_cap(acc, run_samples[n - 1], rg_pool[n - 1], is_left, false)


static func _append_rail_end_cap(
	acc: TrackMeshUtil.MeshAccum,
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	is_left: bool,
	is_start: bool
) -> void:
	var x_l: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else rg.right_wall_x
	var x_r: float = rg.left_wall_x if is_left else (rg.right_wall_x + WALL_THICKNESS)
	var y_b: float = rg.left_floor_y if is_left else rg.right_floor_y
	var y_t: float = rg.left_top_y if is_left else rg.right_top_y
	var tl := smp.pos + rg.flat_right * x_l + rg.flat_up * y_t
	var tr := smp.pos + rg.flat_right * x_r + rg.flat_up * y_t
	var br := smp.pos + rg.flat_right * x_r + rg.flat_up * y_b
	var bl := smp.pos + rg.flat_right * x_l + rg.flat_up * y_b
	var nrm: Vector3 = -smp.tangent if is_start else smp.tangent
	var col := Color(0.90, 0.90, 0.90, 0.65)
	var i_tl: int = acc.push_vertex(tl, nrm, Vector2(0.0, 0.0), col)
	var i_tr: int = acc.push_vertex(tr, nrm, Vector2(1.0, 0.0), col)
	var i_br: int = acc.push_vertex(br, nrm, Vector2(1.0, 1.0), col)
	var i_bl: int = acc.push_vertex(bl, nrm, Vector2(0.0, 1.0), col)
	if is_start:
		acc.push_quad_cw(i_bl, i_tl, i_tr, i_br)
	else:
		acc.push_quad_cw(i_br, i_tr, i_tl, i_bl)


static func _collect_chunk_props(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	samples: Array[SimTypes.TrackSampleData],
	s_idx0: int,
	s_idx1: int,
	result: ChunkBuildOutput,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	parent_circuit: SimTypes.TrackCourseData = null
) -> void:
	var hw: float = course.track_half_width
	var smp_scratch := SimTypes.TrackSampleData.new()
	var is_open_water: bool = blueprint != null and blueprint.has_capability("open-water")
	var base_floor_y: float = blueprint.floor_y if blueprint != null else course.floor_y
	var pier_foot_y: float = base_floor_y - (PIER_FOOT_DEPTH if is_open_water else 0.25)

	var pylons := result.get_or_create_batch(LAYER_PYLONS)
	var piers := result.get_or_create_batch(LAYER_PIERS)
	var foam := result.get_or_create_batch(LAYER_FOAM) if is_open_water else null
	var jump_lips := result.get_or_create_batch(LAYER_JUMP_LIPS)
	var jump_beacons := result.get_or_create_batch(LAYER_JUMP_BEACONS)
	var loop_clamps := result.get_or_create_batch(LAYER_LOOP_CLAMPS)

	# 1. Guardrail support pylons / snap-connector ties (half-open [s_start, s_end)).
	var first_pylon_s: float = maxf(3.0, ceil((slice.s_start - 1e-4) / PYLON_SPACING_M) * PYLON_SPACING_M)
	var pylon_limit_s: float = slice.s_end - 0.5 if course.is_endless() else minf(slice.s_end, course.total_length - 2.0)
	var s_cursor: float = first_pylon_s
	var tie_idx: int = 0
	while s_cursor < pylon_limit_s - 1e-4:
		TrackGeometry.sample_track_at_s_into(course, s_cursor, smp_scratch)
		if not smp_scratch.is_gap:
			var pylon_blocked: bool = false
			if parent_circuit != null:
				var p_l: Vector3 = smp_scratch.pos + smp_scratch.right * (smp_scratch.width_offset - smp_scratch.half_width - 0.30)
				var p_r: Vector3 = smp_scratch.pos + smp_scratch.right * (smp_scratch.width_offset + smp_scratch.half_width + 0.30)
				pylon_blocked = (
					TrackMeshUtil.is_point_inside_course_deck(smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset, parent_circuit, WALL_THICKNESS + 0.25)
					or TrackMeshUtil.is_point_inside_course_deck(p_l, parent_circuit, WALL_THICKNESS + 0.25)
					or TrackMeshUtil.is_point_inside_course_deck(p_r, parent_circuit, WALL_THICKNESS + 0.25)
				)
			if not pylon_blocked and not course.hazards.is_empty():
				if (
					TrackHazards.get_broken_side_mask(course.hazards, s_cursor) != 0
					or TrackHazards.has_hole_in_range(course.hazards, s_cursor - 0.45, s_cursor + 0.45)
				):
					pylon_blocked = true
			if not pylon_blocked:
				var b: Basis = TrackMeshUtil.sample_basis(smp_scratch)
				var width_ratio: float = clampf(smp_scratch.half_width / maxf(0.1, hw), 0.15, 2.5)
				if absf(width_ratio - 1.0) > 0.01:
					b = TrackMeshUtil.scale_basis_local(b, Vector3(width_ratio, 1.0, 1.0))
				var tie_pos: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
				var col := Color("#5C85BC") if (tie_idx % 2 == 0) else Color("#4C74AA")
				pylons.append_item(Transform3D(b, tie_pos), col, true)
				tie_idx += 1
		s_cursor += PYLON_SPACING_M

	# 2. Jump takeoff lip hazard markers & twin beacon posts.
	for i in range(s_idx0, s_idx1):
		if not samples[i].is_gap and samples[i + 1].is_gap:
			var lip := samples[i]
			var b: Basis = TrackMeshUtil.sample_basis(lip)
			var lip_pos: Vector3 = lip.pos + lip.normal * 0.035 - lip.tangent * 0.65
			jump_lips.append_item(Transform3D(b, lip_pos))
			for side in [-1.0, 1.0]:
				var post_pos: Vector3 = lip.pos + lip.right * (side * (hw + 0.24)) + lip.normal * 0.42 - lip.tangent * 0.35
				jump_beacons.append_item(Transform3D(b, post_pos))

	# 3. Loop base clamps & vertical struts (batched into single unit-box MultiMesh).
	var l0: int = clampi(slice.loop_start_index, 0, course.loops.size())
	var l1: int = clampi(slice.loop_end_index, l0, course.loops.size())
	for li in range(l0, l1):
		var lp := course.loops[li]
		TrackGeometry.sample_track_at_s_into(course, lp.s_start, smp_scratch)
		var b: Basis = TrackMeshUtil.sample_basis(smp_scratch)
		var local_shift: float = -lp.lateral_shift
		var span_x: float = absf(local_shift) + hw * 2.0 + 1.4

		var base_b := TrackMeshUtil.scale_basis_local(b, Vector3(span_x, 0.28, 3.4))
		var base_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (-0.28)
		loop_clamps.append_item(Transform3D(base_b, base_p), Color("#3C689C"), true)

		var strut_h: float = lp.radius * 2.0 + 0.28
		var strut_b := TrackMeshUtil.scale_basis_local(b, Vector3(0.32, strut_h, 0.32))
		var strut_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (lp.radius - 0.1)
		loop_clamps.append_item(Transform3D(strut_b, strut_p), Color("#3C689C"), true)

		var top_b := TrackMeshUtil.scale_basis_local(b, Vector3(absf(local_shift) + 0.85, 0.24, 0.65))
		var top_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (lp.radius * 2.0 + 0.22)
		loop_clamps.append_item(Transform3D(top_b, top_p), Color("#D4A93D"), true)

		if not course.is_endless():
			var pier_top_y: float = smp_scratch.pos.y - 0.35
			if pier_top_y > base_floor_y + 0.2:
				var pier_h: float = maxf(0.5, pier_top_y - pier_foot_y)
				var pier_p := Vector3(
					smp_scratch.pos.x + b.x.x * (local_shift * 0.5),
					pier_top_y - pier_h * 0.5,
					smp_scratch.pos.z + b.x.z * (local_shift * 0.5)
				)
				piers.append_item(Transform3D(Basis.from_scale(Vector3(1.15, pier_h, 1.15)), pier_p), Color("#3C689C"), true)
				if foam != null:
					foam.append_item(Transform3D(Basis.from_scale(Vector3(1.4, 1.0, 1.4)), Vector3(pier_p.x, base_floor_y + 0.06, pier_p.z)))

	# 4. Support piers driven by blueprint.floor_y (foam rings gated on open-water capability).
	if not course.is_endless():
		var first_pier_s: float = maxf(3.0, ceil((slice.s_start - 1e-4) / PIER_SPACING_M) * PIER_SPACING_M)
		var pier_end: float = minf(slice.s_end, course.total_length - 12.0)
		var ps: float = first_pier_s
		while ps < pier_end - 1e-4:
			TrackGeometry.sample_track_at_s_into(course, ps, smp_scratch)
			if not smp_scratch.is_gap and not smp_scratch.is_loop:
				var deck_center: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
				var pier_blocked: bool = (
					parent_circuit != null
					and TrackMeshUtil.is_point_inside_course_deck(deck_center, parent_circuit, 1.8)
				)
				var top_y: float = deck_center.y - FLOOR_THICKNESS - 0.28
				if not pier_blocked and top_y >= base_floor_y + 0.35:
					pier_blocked = _is_pier_column_blocked_by_lower_deck(
						deck_center, top_y, base_floor_y, course, ps
					)
				if not pier_blocked and top_y >= base_floor_y + 0.35:
					var total_h: float = top_y - pier_foot_y
					var col_pos := Vector3(deck_center.x, top_y - total_h * 0.5, deck_center.z)
					piers.append_item(Transform3D(Basis.from_scale(Vector3(1.0, total_h, 1.0)), col_pos), Color("#4E739E"), true)
					if foam != null:
						foam.append_item(Transform3D(Basis.IDENTITY, Vector3(deck_center.x, base_floor_y + 0.06, deck_center.z)))
			ps += PIER_SPACING_M


static func _is_pier_column_blocked_by_lower_deck(
	deck_center: Vector3,
	top_y: float,
	floor_y: float,
	course: SimTypes.TrackCourseData,
	self_s: float
) -> bool:
	if course == null or course.samples.is_empty():
		return false
	var all_samples: Array[SimTypes.TrackSampleData] = course.samples
	var n: int = all_samples.size()
	for i in range(0, n, 2):
		var smp := all_samples[i]
		if absf(smp.s - self_s) < 10.0:
			continue
		if smp.is_gap or smp.pos.y >= top_y - 0.05 or smp.pos.y <= floor_y - 0.6:
			continue
		var dx: float = deck_center.x - smp.pos.x
		var dz: float = deck_center.z - smp.pos.z
		var max_r: float = absf(smp.width_offset) + smp.half_width + 1.35
		if dx * dx + dz * dz <= max_r * max_r:
			return true
	return false


static func build_pylon_clip_mesh(hw: float) -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	var clip_col := Color("#5C85BC")
	var brace_col := Color("#476E9E")
	acc.add_box(Vector3(0.0, -0.17, 0.0), Vector3(hw * 2.0 + 0.38, 0.16, 0.44), clip_col)
	for side in [-1.0, 1.0]:
		acc.add_box(Vector3(side * (hw + 0.19), 0.16, 0.0), Vector3(0.11, 0.54, 0.24), brace_col)
		acc.add_box(Vector3(side * (hw + 0.24), -0.05, 0.0), Vector3(0.16, 0.18, 0.34), clip_col)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_pier_column_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_cylinder(0.25, 0.37, 1.0, 8, Color.WHITE, Transform3D.IDENTITY, false)
	acc.add_cylinder(0.36, 0.32, 0.045, 8, Color(0.24, 0.34, 0.46), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.478, 0.0)), true)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_foam_ring_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_ring(0.45, 0.96, 16, Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_jump_lip_mesh(hw: float) -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_plane_xz(hw * 1.85, 1.35, Color.WHITE, 0.0, false)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_jump_beacon_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_box(Vector3.ZERO, Vector3(0.16, 0.78, 0.20), Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_unit_box_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_buoy_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_cylinder(0.85, 0.95, 0.65, 14, Color("#F8FAFC"), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, 0.0)), true)
	acc.add_cylinder(0.02, 0.68, 1.25, 14, Color("#D46732"), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.10, 0.0)), true)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_landmark_output(
	course: SimTypes.TrackCourseData,
	materials: TrackMaterials,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	endcap: FinaleTypes.FinaleEndcapSpec = null
) -> LandmarkBuildOutput:
	var out := LandmarkBuildOutput.new()
	if course == null or course.samples.is_empty():
		out.gantry_mesh = ArrayMesh.new()
		out.lamp_mesh = ArrayMesh.new()
		return out

	var hw: float = course.track_half_width
	var smp := SimTypes.TrackSampleData.new()
	var gantry_acc := TrackMeshUtil.MeshAccum.new()
	var slate := Color("#475569")
	var start_s: float = course.start_gate_s if course.start_gate_s > 0.0 else 12.6
	TrackGeometry.sample_track_at_s_into(course, start_s, smp)
	var start_xf := Transform3D(TrackMeshUtil.sample_basis(smp), smp.pos)

	for side in [-1.0, 1.0]:
		gantry_acc.add_box(Vector3(side * (hw + 0.30), 1.25, 0.0), Vector3(0.32, 2.7, 0.40), slate, start_xf)
	gantry_acc.add_box(Vector3(0.0, 2.55, 0.0), Vector3(hw * 2.0 + 0.90, 0.60, 0.46), slate, start_xf)

	var lamp_spacing: float = minf(0.85, maxf(0.45, hw * 0.45))
	for l in range(3):
		var local_p := Vector3(float(l - 1) * lamp_spacing, 2.55, -0.25)
		out.lamp_xforms.append(Transform3D(start_xf.basis, start_xf * local_p))

	var is_open_water: bool = blueprint != null and blueprint.has_capability("open-water")
	var want_water_markers: bool = is_open_water and (endcap.show_water_markers if endcap != null else true)

	if not course.is_endless():
		var arch_course: SimTypes.TrackCourseData = course
		var should_draw_finale_arch: bool = true
		if course.is_closed_loop:
			if course.finale_spur != null and not course.finale_spur.samples.is_empty():
				arch_course = course.finale_spur
			else:
				should_draw_finale_arch = false
		var arch_hw: float = hw
		if should_draw_finale_arch:
			var arch_inset: float = clampf(arch_course.finale_arch_inset, 0.4, maxf(0.4, arch_course.total_length - 2.0))
			var arch_s: float = maxf(2.0, arch_course.total_length - arch_inset)
			TrackGeometry.sample_track_at_s_into(arch_course, arch_s, smp)
			arch_hw = maxf(arch_course.track_half_width, smp.half_width)
			var arch_xf := Transform3D(TrackMeshUtil.sample_basis(smp), smp.pos)
			for side in [-1.0, 1.0]:
				gantry_acc.add_box(Vector3(side * (arch_hw + 0.34), 1.60, 0.0), Vector3(0.36, 3.4, 0.44), slate, arch_xf)

			var banner_acc := TrackMeshUtil.MeshAccum.new()
			banner_acc.add_box(Vector3(0.0, 3.0, 0.0), Vector3(arch_hw * 2.0 + 1.05, 1.02, 0.48), Color.WHITE, arch_xf)
			out.banner_mesh = ArrayMesh.new()
			banner_acc.commit_to_mesh(out.banner_mesh, materials.checkered_mat if materials != null else null)

		if want_water_markers and course.splash_zone != null:
			var sz := course.splash_zone
			var side_x: float = -sz.entry_forward.z
			var side_z: float = sz.entry_forward.x
			var buoy_span: float = maxf(6.2, arch_hw + 4.8)
			var buoy_y: float = sz.water_level
			var buoys := out.get_or_create_batch(LAYER_BUOYS)
			var foam := out.get_or_create_batch(LAYER_FOAM)
			for side in [-1.0, 1.0]:
				var bx: float = sz.center.x + side_x * side * buoy_span + sz.entry_forward.x * 1.5
				var bz: float = sz.center.z + side_z * side * buoy_span + sz.entry_forward.z * 1.5
				buoys.append_item(Transform3D(Basis.IDENTITY, Vector3(bx, buoy_y, bz)))
				foam.append_item(Transform3D(Basis.from_scale(Vector3(1.65, 1.0, 1.65)), Vector3(bx, buoy_y + 0.06, bz)))

	out.gantry_mesh = ArrayMesh.new()
	gantry_acc.commit_to_mesh(out.gantry_mesh, materials.gantry_mat if materials != null else null)

	out.lamp_mesh = ArrayMesh.new()
	var lamp_acc := TrackMeshUtil.MeshAccum.new()
	lamp_acc.add_cylinder(0.16, 0.16, 0.14, 12, Color.WHITE, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), true)
	lamp_acc.commit_to_mesh(out.lamp_mesh, materials.start_light_mat if materials != null else null)

	return out


static func build_fence_post_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_box(Vector3(0.0, 0.04, 0.0), Vector3(0.13, 0.10, 0.16), Color("#334155"))
	acc.add_box(Vector3(0.0, SAFETY_FENCE_HEIGHT * 0.5, 0.0), Vector3(0.08, SAFETY_FENCE_HEIGHT, 0.09), Color("#64748B"))
	acc.add_box(Vector3(0.0, SAFETY_FENCE_HEIGHT * 0.55, 0.0), Vector3(0.11, 0.07, 0.11), Color("#475569"))
	acc.add_box(Vector3(0.0, SAFETY_FENCE_HEIGHT + 0.02, 0.0), Vector3(0.12, 0.09, 0.12), Color("#7DD3FC"))
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func _append_opaque_fence_bar_strip(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool,
	h_lo: float,
	h_hi: float,
	col: Color
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	var start_neg: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_base: float = rg.left_top_y if is_left else rg.right_top_y
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_lo), -rg.flat_right, Vector2(u_coord, 0.0), col)
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_hi), -rg.flat_right, Vector2(u_coord, 1.0), col)
	TrackMeshUtil.stitch_quad_strip(acc, start_neg, n, 2)

	var start_pos: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_base: float = rg.left_top_y if is_left else rg.right_top_y
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_hi), rg.flat_right, Vector2(u_coord, 1.0), col)
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_lo), rg.flat_right, Vector2(u_coord, 0.0), col)
	TrackMeshUtil.stitch_quad_strip(acc, start_pos, n, 2)


static func _append_opaque_fence_bars(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool
) -> void:
	_append_opaque_fence_bar_strip(acc, run_samples, rg_pool, is_left, SAFETY_FENCE_HEIGHT - 0.11, SAFETY_FENCE_HEIGHT, Color(0.88, 0.96, 1.0, 1.0))
	_append_opaque_fence_bar_strip(acc, run_samples, rg_pool, is_left, SAFETY_FENCE_HEIGHT * 0.66 - 0.032, SAFETY_FENCE_HEIGHT * 0.66 + 0.032, Color(0.68, 0.90, 1.0, 1.0))
	_append_opaque_fence_bar_strip(acc, run_samples, rg_pool, is_left, SAFETY_FENCE_HEIGHT * 0.33 - 0.032, SAFETY_FENCE_HEIGHT * 0.33 + 0.032, Color(0.62, 0.86, 0.98, 1.0))


static func _append_fence_ribbon_strip(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	var start_neg: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_bot: float = (rg.left_top_y if is_left else rg.right_top_y) - 0.02
		var y_top: float = (rg.left_top_y if is_left else rg.right_top_y) + SAFETY_FENCE_HEIGHT
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * y_bot, -rg.flat_right, Vector2(u_coord, 0.0), Color.WHITE)
		acc.push_vertex(base_p + rg.flat_up * y_top, -rg.flat_right, Vector2(u_coord, 1.0), Color.WHITE)
	TrackMeshUtil.stitch_quad_strip(acc, start_neg, n, 2)

	var start_pos: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_bot: float = (rg.left_top_y if is_left else rg.right_top_y) - 0.02
		var y_top: float = (rg.left_top_y if is_left else rg.right_top_y) + SAFETY_FENCE_HEIGHT
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * y_top, rg.flat_right, Vector2(u_coord, 1.0), Color.WHITE)
		acc.push_vertex(base_p + rg.flat_up * y_bot, rg.flat_right, Vector2(u_coord, 0.0), Color.WHITE)
	TrackMeshUtil.stitch_quad_strip(acc, start_pos, n, 2)


static func _append_single_fence_post(
	out_xforms: Array[Transform3D],
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	is_left: bool
) -> void:
	var b := Basis(-rg.flat_right, rg.flat_up, smp.tangent).orthonormalized()
	var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
	var y_top: float = rg.left_top_y if is_left else rg.right_top_y
	out_xforms.append(Transform3D(b, smp.pos + rg.flat_right * x_pos + rg.flat_up * y_top))


static func _append_fence_posts_at_sample(
	out_xforms: Array[Transform3D],
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry
) -> void:
	_append_single_fence_post(out_xforms, smp, rg, true)
	_append_single_fence_post(out_xforms, smp, rg, false)


static func _append_fence_side_masked(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool,
	opaque_bars_only: bool,
	wall_h: float,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData,
	out_post_xforms: Array[Transform3D]
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	var has_broken: bool = (
		course != null
		and not course.hazards.is_empty()
		and TrackHazards.has_broken_side_in_range(course.hazards, run_samples[0].s, run_samples[n - 1].s)
	)
	if parent_circuit == null and cutout_spur == null and not has_broken:
		if opaque_bars_only:
			_append_opaque_fence_bars(acc, run_samples, rg_pool, is_left)
		else:
			_append_fence_ribbon_strip(acc, run_samples, rg_pool, is_left)
		return

	var seg_samples: Array[SimTypes.TrackSampleData] = []
	var seg_rgs: Array[TrackGeometry.TrackRailGeometry] = []
	var prev_masked: bool = false
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_base: float = rg.left_top_y if is_left else rg.right_top_y
		var world_p := smp.pos + rg.flat_right * x_pos + rg.flat_up * y_base
		var broken_here: bool = has_broken and TrackHazards.is_side_broken_at(course.hazards, smp.s, is_left)
		var circuit_masked: bool = (
			(parent_circuit != null or cutout_spur != null)
			and TrackMeshUtil.should_mask_side_point(world_p, is_left, course, parent_circuit, cutout_spur, WALL_THICKNESS)
		)
		var masked: bool = broken_here or circuit_masked
		if not masked:
			if i > 0 and prev_masked:
				var bnd: Dictionary = _resolve_fence_boundary_entry(
					run_samples[i - 1], smp, true, is_left, wall_h, course, parent_circuit, cutout_spur, has_broken
				)
				if not bnd.is_empty():
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					if has_broken and TrackHazards.is_side_broken_at(course.hazards, run_samples[i - 1].s, is_left):
						_append_single_fence_post(out_post_xforms, bnd["smp"], bnd["rg"], is_left)
			seg_samples.append(smp)
			seg_rgs.append(rg)
		else:
			if i > 0 and not prev_masked and not seg_samples.is_empty():
				var bnd: Dictionary = _resolve_fence_boundary_entry(
					run_samples[i - 1], smp, false, is_left, wall_h, course, parent_circuit, cutout_spur, has_broken
				)
				if not bnd.is_empty():
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					if broken_here:
						_append_single_fence_post(out_post_xforms, bnd["smp"], bnd["rg"], is_left)
				if seg_samples.size() >= 2:
					if opaque_bars_only:
						_append_opaque_fence_bars(acc, seg_samples, seg_rgs, is_left)
					else:
						_append_fence_ribbon_strip(acc, seg_samples, seg_rgs, is_left)
			seg_samples.clear()
			seg_rgs.clear()
		prev_masked = masked
	if seg_samples.size() >= 2:
		if opaque_bars_only:
			_append_opaque_fence_bars(acc, seg_samples, seg_rgs, is_left)
		else:
			_append_fence_ribbon_strip(acc, seg_samples, seg_rgs, is_left)


static func _resolve_fence_boundary_entry(
	smp_prev: SimTypes.TrackSampleData,
	smp_cur: SimTypes.TrackSampleData,
	prev_masked: bool,
	is_left: bool,
	wall_h: float,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData,
	has_broken: bool
) -> Dictionary:
	if has_broken:
		var edge_s: float = TrackHazards.find_broken_edge_s(course.hazards, smp_prev.s, smp_cur.s, is_left)
		if edge_s >= 0.0:
			var ds: float = smp_cur.s - smp_prev.s
			var t: float = clampf((edge_s - smp_prev.s) / ds, 0.0, 1.0) if ds > 1e-4 else 0.5
			return TrackMeshUtil.lerp_sample_and_rg(smp_prev, smp_cur, t, wall_h)
	if parent_circuit != null or cutout_spur != null:
		return TrackMeshUtil.find_side_boundary_entry(
			smp_prev, smp_cur, prev_masked, is_left, wall_h, true, course, parent_circuit, cutout_spur, WALL_THICKNESS
		)
	return {}


static func _append_fence_posts_at_sample_masked(
	out_xforms: Array[Transform3D],
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData
) -> void:
	var has_broken: bool = course != null and not course.hazards.is_empty()
	if parent_circuit == null and cutout_spur == null and not has_broken:
		_append_fence_posts_at_sample(out_xforms, smp, rg)
		return
	var b := Basis(-rg.flat_right, rg.flat_up, smp.tangent).orthonormalized()
	var left_x: float = rg.left_wall_x - WALL_THICKNESS * 0.5
	var right_x: float = rg.right_wall_x + WALL_THICKNESS * 0.5
	var left_p := smp.pos + rg.flat_right * left_x + rg.flat_up * rg.left_top_y
	var right_p := smp.pos + rg.flat_right * right_x + rg.flat_up * rg.right_top_y
	var left_broken: bool = has_broken and TrackHazards.is_side_broken_at(course.hazards, smp.s, true)
	var right_broken: bool = has_broken and TrackHazards.is_side_broken_at(course.hazards, smp.s, false)
	if not left_broken and not TrackMeshUtil.should_mask_side_point(left_p, true, course, parent_circuit, cutout_spur, WALL_THICKNESS):
		out_xforms.append(Transform3D(b, left_p))
	if not right_broken and not TrackMeshUtil.should_mask_side_point(right_p, false, course, parent_circuit, cutout_spur, WALL_THICKNESS):
		out_xforms.append(Transform3D(b, right_p))


static func build_safety_barrier_output(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	materials: TrackMaterials,
	rail_height_m: float = 0.87,
	opaque_bars_only: bool = false,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null
) -> SafetyBarrierOutput:
	var result := SafetyBarrierOutput.new()
	if course == null or course.samples.is_empty() or slice == null:
		return result

	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var s_idx0: int = clampi(slice.sample_start_index, 0, samples.size() - 1)
	var s_idx1: int = clampi(slice.sample_end_index, s_idx0, samples.size() - 1)
	if s_idx1 - s_idx0 < 1:
		return result

	var wall_h: float = clampf(rail_height_m, SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
	var rg_pool: Array[TrackGeometry.TrackRailGeometry] = []
	var floor_under_arr := PackedFloat32Array()
	var sec_ao_arr := PackedFloat32Array()
	var acc := TrackMeshUtil.MeshAccum.new()

	var sub_runs: Array[Dictionary] = TrackMeshUtil.split_sample_runs(samples, s_idx0, s_idx1)
	for sub in sub_runs:
		var run_samples: Array[SimTypes.TrackSampleData] = sub["samples"]
		var cap_start: bool = bool(sub["cap_start"])
		var cap_end: bool = bool(sub["cap_end"])
		var n: int = run_samples.size()
		if n < 2:
			continue

		_precompute_run_geometry(run_samples, wall_h, rg_pool, floor_under_arr, sec_ao_arr)
		_append_fence_side_masked(acc, run_samples, rg_pool, true, opaque_bars_only, wall_h, course, parent_circuit, cutout_spur, result.post_transforms)
		_append_fence_side_masked(acc, run_samples, rg_pool, false, opaque_bars_only, wall_h, course, parent_circuit, cutout_spur, result.post_transforms)

		var s_first: float = run_samples[0].s
		var s_last: float = run_samples[n - 1].s
		if cap_start:
			_append_fence_posts_at_sample_masked(result.post_transforms, run_samples[0], rg_pool[0], course, parent_circuit, cutout_spur)

		var next_post_s: float = maxf(3.0, ceil((s_first - 1e-4) / PYLON_SPACING_M) * PYLON_SPACING_M)
		for i in range(n):
			var smp := run_samples[i]
			if smp.s + 1e-4 < next_post_s:
				continue
			while next_post_s <= smp.s + 1e-4:
				next_post_s += PYLON_SPACING_M
			if cap_start and smp.s - s_first < 1.2:
				continue
			if cap_end and s_last - smp.s < 1.2:
				continue
			_append_fence_posts_at_sample_masked(result.post_transforms, smp, rg_pool[i], course, parent_circuit, cutout_spur)

		if cap_end:
			_append_fence_posts_at_sample_masked(result.post_transforms, run_samples[n - 1], rg_pool[n - 1], course, parent_circuit, cutout_spur)

	if not acc.is_empty():
		var arrays: Array = acc.build_arrays()
		result.mesh_arrays = arrays
		if commit_mesh and not arrays.is_empty():
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if materials != null:
				var mat: Material = materials.safety_barrier_opaque_mat if opaque_bars_only else materials.safety_barrier_mat
				mesh.surface_set_material(0, mat)
			result.mesh = mesh

	return result
