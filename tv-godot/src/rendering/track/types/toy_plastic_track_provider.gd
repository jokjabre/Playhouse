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
const SURFACE_OIL_SLICK: int = 4

const LAYER_PYLONS: String = "pylons"
const LAYER_PIERS: String = "piers"
const LAYER_FOAM: String = "foam"
const LAYER_JUMP_LIPS: String = "jump_lips"
const LAYER_JUMP_BEACONS: String = "jump_beacons"
const LAYER_BOOSTERS: String = "boosters"
const LAYER_BOOSTER_ARROWS: String = "booster_arrows"
const LAYER_LANE_BOOSTERS: String = "lane_boosters"
const LAYER_LANE_BOOSTER_ARROWS: String = "lane_booster_arrows"
const LAYER_SWEEPER_GANTRIES: String = "sweeper_gantries"
const LAYER_SWEEPER_ARMS: String = "sweeper_arms"
const LAYER_MERGERS: String = "mergers"
const LAYER_LOOP_CLAMPS: String = "loop_clamps"
const LAYER_FENCE_POSTS: String = "fence_posts"
const LAYER_BUOYS: String = "buoys"

const WALL_THICKNESS: float = TrackMeshUtil.WALL_THICKNESS
const FLOOR_THICKNESS: float = TrackMeshUtil.FLOOR_THICKNESS
const RIM_HEIGHT: float = 0.065
const PYLON_SPACING_M: float = 5.25
const PIER_SPACING_M: float = 18.0
const PIER_FOOT_DEPTH: float = 5.5
const SAFETY_FENCE_HEIGHT: float = 1.65
const MAX_BARRIER_IMPACTS: int = 6
const BARRIER_IMPACT_DECAY_SEC: float = 0.65

var _materials: TrackMaterials = null
var _desired_clear_track: bool = false
var _force_opaque: bool = false
var _shadow_receiving: bool = false

# Zero-GC 6-slot barrier impact ring buffer driving safety_barrier.gdshader ripples.
var _impact_pos_int: Array[Vector4] = []
var _impact_age: PackedFloat32Array = PackedFloat32Array()
var _impact_cursor: int = 0
var _impacts_dirty: bool = false


func _init() -> void:
	_impact_pos_int.resize(MAX_BARRIER_IMPACTS)
	_impact_age.resize(MAX_BARRIER_IMPACTS)
	for i in range(MAX_BARRIER_IMPACTS):
		_impact_pos_int[i] = Vector4(0.0, -9999.0, 0.0, 0.0)
		_impact_age[i] = 0.0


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
	if surface_kind == SURFACE_OIL_SLICK:
		return _materials.oil_slick_mat
	return _materials.track_mat


func get_safety_barrier_material(opaque_bars_only: bool) -> Material:
	if _materials == null:
		return null
	return _materials.safety_barrier_opaque_mat if opaque_bars_only else _materials.safety_barrier_mat


func uses_barrier_posts() -> bool:
	return false


func notify_barrier_impact(world_pos: Vector3, _side_sign: float, intensity: float) -> void:
	var clamped_int: float = clampf(intensity, 0.0, 1.0)
	if clamped_int <= 0.05:
		return
	# Coalesce nearby scrapes into the same slot so continuous rail rubs pulse smoothly.
	var best_idx: int = -1
	for i in range(MAX_BARRIER_IMPACTS):
		var cur: Vector4 = _impact_pos_int[i]
		if cur.w <= 0.002:
			continue
		var dx: float = cur.x - world_pos.x
		var dy: float = cur.y - world_pos.y
		var dz: float = cur.z - world_pos.z
		if dx * dx + dy * dy + dz * dz <= 4.84:
			best_idx = i
			break
	if best_idx < 0:
		best_idx = _impact_cursor
		_impact_cursor = (_impact_cursor + 1) % MAX_BARRIER_IMPACTS
		_impact_age[best_idx] = 0.0
	else:
		_impact_age[best_idx] = minf(_impact_age[best_idx], 0.12)
	_impact_pos_int[best_idx] = Vector4(world_pos.x, world_pos.y, world_pos.z, maxf(_impact_pos_int[best_idx].w, clamped_int))
	_impacts_dirty = true


func step_barrier_effects(dt: float) -> void:
	var safe_dt: float = maxf(0.0, dt)
	var decay_step: float = safe_dt / BARRIER_IMPACT_DECAY_SEC
	var any_changed: bool = _impacts_dirty
	for i in range(MAX_BARRIER_IMPACTS):
		var cur: Vector4 = _impact_pos_int[i]
		if cur.w <= 0.0:
			continue
		_impact_age[i] += safe_dt
		var next_w: float = maxf(0.0, cur.w - decay_step)
		if next_w <= 0.002:
			next_w = 0.0
			_impact_age[i] = 0.0
		_impact_pos_int[i] = Vector4(cur.x, cur.y, cur.z, next_w)
		any_changed = true
	if any_changed and _materials != null and _materials.safety_barrier_mat != null:
		var bmat: ShaderMaterial = _materials.safety_barrier_mat
		bmat.set_shader_parameter("impact_0", _impact_pos_int[0])
		bmat.set_shader_parameter("impact_1", _impact_pos_int[1])
		bmat.set_shader_parameter("impact_2", _impact_pos_int[2])
		bmat.set_shader_parameter("impact_3", _impact_pos_int[3])
		bmat.set_shader_parameter("impact_4", _impact_pos_int[4])
		bmat.set_shader_parameter("impact_5", _impact_pos_int[5])
		bmat.set_shader_parameter("impact_ages_0", Vector3(_impact_age[0], _impact_age[1], _impact_age[2]))
		bmat.set_shader_parameter("impact_ages_1", Vector3(_impact_age[3], _impact_age[4], _impact_age[5]))
		_impacts_dirty = false


func get_prop_layer_specs(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> Array[PropLayerSpec]:
	if _materials == null or course == null:
		return []
	var hw: float = course.track_half_width
	var is_open_water: bool = blueprint != null and blueprint.has_capability("open-water")
	var support_style: String = blueprint.support_style if blueprint != null else "default"
	var pier_mesh: ArrayMesh = (
		build_indoor_block_pier_mesh()
		if support_style == "indoor-blocks"
		else build_marine_truss_pier_mesh()
	)
	var specs: Array[PropLayerSpec] = [
		PropLayerSpec.make(LAYER_PYLONS, "GuardrailPylons", build_pylon_clip_mesh(hw), _materials.pylon_clip_mat, true, false, 3.5, 192, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_PIERS, "SkyPiers", pier_mesh, _materials.pier_mat, true, false, 2.0, 48, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_JUMP_LIPS, "JumpLips", build_jump_lip_mesh(hw), _materials.jump_lip_mat, false, false, 3.0, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
		PropLayerSpec.make(LAYER_JUMP_BEACONS, "JumpBeacons", build_jump_beacon_mesh(), _materials.jump_beacon_mat, false, false, 1.5, 32, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
		PropLayerSpec.make(LAYER_BOOSTERS, "MotorizedBoosters", build_booster_housing_mesh(hw), _materials.gantry_mat, true, false, 3.5, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_BOOSTER_ARROWS, "BoosterChevrons", build_booster_chevron_mesh(hw), _materials.booster_chevron_mat, false, false, 3.0, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
		PropLayerSpec.make(LAYER_LANE_BOOSTERS, "LaneBoosterGates", build_lane_booster_gate_mesh(), _materials.gantry_mat, true, false, 3.0, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_LANE_BOOSTER_ARROWS, "LaneBoosterChevrons", build_unit_chevron_mesh(), _materials.booster_chevron_mat, false, false, 3.0, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
		PropLayerSpec.make(LAYER_SWEEPER_GANTRIES, "SweeperGantries", build_sweeper_gantry_mesh(hw), _materials.gantry_mat, true, false, 4.0, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_SWEEPER_ARMS, "SweeperArms", build_sweeper_arm_mesh(), _materials.gantry_mat, false, true, 5.0, 16, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_MERGERS, "TrackMergers", build_merger_collar_mesh(), _materials.gantry_mat, true, false, 2.5, 24, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, 0, false),
		PropLayerSpec.make(LAYER_LOOP_CLAMPS, "LoopClamps", build_unit_box_mesh(), _materials.gantry_mat, true, false, 2.5, 64, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, 0, false),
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
	rail_height_m: float = 0.36,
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
	var oil_acc := TrackMeshUtil.MeshAccum.new()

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
		if run_has_hazards:
			TrackHazardMesh.append_oil_slick_strips(oil_acc, run_samples, rg_pool, course.hazards)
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
	var mat_oil: Material = materials.oil_slick_mat if materials != null else null
	_commit_surface_if_nonempty(mesh, reg_floor, mat_reg_f, SURFACE_REGULAR_FLOOR, result)
	_commit_surface_if_nonempty(mesh, loop_floor, mat_loop_f, SURFACE_LOOP_FLOOR, result)
	_commit_surface_if_nonempty(mesh, reg_rails, mat_reg_r, SURFACE_REGULAR_RAILS, result)
	_commit_surface_if_nonempty(mesh, loop_rails, mat_loop_r, SURFACE_LOOP_RAILS, result)
	_commit_surface_if_nonempty(mesh, oil_acc, mat_oil, SURFACE_OIL_SLICK, result)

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
	var sgn: float = -1.0 if is_left else 1.0
	const FLANGE_OUT: float = 0.042
	const CHANNEL_IN: float = 0.018
	const BEAD_OUT: float = 0.022

	# Outer sculpted Hot Wheels wall: bottom snap-flange skirt -> recessed channel -> rounded top bead.
	var outer_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_base: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else (rg.right_wall_x + WALL_THICKNESS)
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var h: float = maxf(0.08, y_top - y_bot)
		var y_flange: float = y_bot + h * 0.24
		var y_channel: float = y_bot + h * 0.62
		var y_bead: float = maxf(y_bot + 0.04, y_top - minf(RIM_HEIGHT, h * 0.26))
		var nrm: Vector3 = rg.flat_right * sgn
		var v_coord: float = smp.s * 0.25

		var skirt_col := Color(0.84 * sec_ao, 0.84 * sec_ao, 0.84 * sec_ao, 1.0)
		var chan_col := Color(0.76 * sec_ao, 0.76 * sec_ao, 0.76 * sec_ao, 1.0)
		var bead_col := Color(1.0 * minf(1.0, sec_ao * 1.05), 0.94 * minf(1.0, sec_ao * 1.05), 0.88 * minf(1.0, sec_ao * 1.05), 1.0)

		var p0 := smp.pos + rg.flat_right * (x_base + sgn * FLANGE_OUT) + rg.flat_up * y_bot
		var p1 := smp.pos + rg.flat_right * (x_base + sgn * FLANGE_OUT) + rg.flat_up * y_flange
		var p2 := smp.pos + rg.flat_right * (x_base - sgn * CHANNEL_IN) + rg.flat_up * y_channel
		var p3 := smp.pos + rg.flat_right * (x_base + sgn * BEAD_OUT) + rg.flat_up * y_bead
		var p4 := smp.pos + rg.flat_right * (x_base + sgn * (BEAD_OUT * 0.45)) + rg.flat_up * y_top

		var n_chan := (nrm + rg.flat_up * 0.14).normalized()
		var n_bead := (nrm + rg.flat_up * 0.36).normalized()
		if is_left:
			acc.push_vertex(p0, nrm, Vector2(0.0, v_coord), skirt_col)
			acc.push_vertex(p1, nrm, Vector2(0.24, v_coord), skirt_col)
			acc.push_vertex(p2, n_chan, Vector2(0.58, v_coord), chan_col)
			acc.push_vertex(p3, n_bead, Vector2(0.84, v_coord), bead_col)
			acc.push_vertex(p4, n_bead, Vector2(1.0, v_coord), bead_col)
		else:
			acc.push_vertex(p4, n_bead, Vector2(1.0, v_coord), bead_col)
			acc.push_vertex(p3, n_bead, Vector2(0.84, v_coord), bead_col)
			acc.push_vertex(p2, n_chan, Vector2(0.58, v_coord), chan_col)
			acc.push_vertex(p1, nrm, Vector2(0.24, v_coord), skirt_col)
			acc.push_vertex(p0, nrm, Vector2(0.0, v_coord), skirt_col)
	TrackMeshUtil.stitch_quad_strip(acc, outer_start, n, 5)

	# Rounded top bead crest (catches continuous glossy specular ribbon along curves & loops).
	var top_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_l: float = (rg.left_wall_x - WALL_THICKNESS - BEAD_OUT * 0.45) if is_left else (rg.right_wall_x - BEAD_OUT * 0.35)
		var x_r: float = (rg.left_wall_x + BEAD_OUT * 0.35) if is_left else (rg.right_wall_x + WALL_THICKNESS + BEAD_OUT * 0.45)
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var x_mid: float = (x_l + x_r) * 0.5
		var rim_ao: float = minf(1.0, sec_ao * 1.06)
		var rim_col := Color(1.0 * rim_ao, 0.94 * rim_ao, 0.89 * rim_ao, 1.0)
		var v_coord: float = smp.s * 0.25
		var top_off := smp.pos + rg.flat_up * y_top
		acc.push_vertex(top_off + rg.flat_right * x_l, (rg.flat_up - rg.flat_right * 0.28).normalized(), Vector2(0.0, v_coord), rim_col)
		acc.push_vertex(top_off + rg.flat_right * x_mid + rg.flat_up * 0.022, rg.flat_up, Vector2(0.5, v_coord), rim_col)
		acc.push_vertex(top_off + rg.flat_right * x_r, (rg.flat_up + rg.flat_right * 0.28).normalized(), Vector2(1.0, v_coord), rim_col)
	TrackMeshUtil.stitch_quad_strip(acc, top_start, n, 3)

	# Inner guide wall: subtle deck cove fillet -> smooth angled wall -> flared inner bead lip.
	var inner_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_inner: float = rg.left_wall_x if is_left else rg.right_wall_x
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var h: float = maxf(0.08, y_top - y_bot)
		var y_cove: float = y_bot + minf(0.06, h * 0.22)
		var y_rim: float = maxf(y_cove + 0.02, y_top - minf(RIM_HEIGHT, h * 0.26))
		var in_sgn: float = -sgn
		var nrm: Vector3 = rg.flat_right * in_sgn
		var v_coord: float = smp.s * 0.25

		var cove_col := Color(0.84 * sec_ao, 0.84 * sec_ao, 0.84 * sec_ao, 1.0)
		var wall_col := Color(0.94 * sec_ao, 0.94 * sec_ao, 0.94 * sec_ao, 1.0)
		var rim_col := Color(1.0 * minf(1.0, sec_ao * 1.04), 0.93 * minf(1.0, sec_ao * 1.04), 0.87 * minf(1.0, sec_ao * 1.04), 1.0)

		var b0 := smp.pos + rg.flat_right * (x_inner + in_sgn * 0.030) + rg.flat_up * y_bot
		var b1 := smp.pos + rg.flat_right * x_inner + rg.flat_up * y_cove
		var b2 := smp.pos + rg.flat_right * x_inner + rg.flat_up * y_rim
		var b3 := smp.pos + rg.flat_right * (x_inner + in_sgn * (BEAD_OUT * 0.35)) + rg.flat_up * y_top
		var n_cove := (nrm + rg.flat_up * 0.50).normalized()
		var n_lip := (nrm + rg.flat_up * 0.22).normalized()

		if is_left:
			acc.push_vertex(b3, n_lip, Vector2(1.0, v_coord), rim_col)
			acc.push_vertex(b2, nrm, Vector2(0.78, v_coord), wall_col)
			acc.push_vertex(b1, n_cove, Vector2(0.22, v_coord), cove_col)
			acc.push_vertex(b0, n_cove, Vector2(0.0, v_coord), cove_col)
		else:
			acc.push_vertex(b0, n_cove, Vector2(0.0, v_coord), cove_col)
			acc.push_vertex(b1, n_cove, Vector2(0.22, v_coord), cove_col)
			acc.push_vertex(b2, nrm, Vector2(0.78, v_coord), wall_col)
			acc.push_vertex(b3, n_lip, Vector2(1.0, v_coord), rim_col)
	TrackMeshUtil.stitch_quad_strip(acc, inner_start, n, 4)

	# Bottom edge sealing the snap-flange skirt to the floor deck.
	var bot_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i] * 0.78
		var x_l: float = (rg.left_wall_x - WALL_THICKNESS - FLANGE_OUT) if is_left else rg.right_wall_x
		var x_r: float = rg.left_wall_x if is_left else (rg.right_wall_x + WALL_THICKNESS + FLANGE_OUT)
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var bot_col := Color(sec_ao, sec_ao, sec_ao, 1.0)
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
	var boosters := result.get_or_create_batch(LAYER_BOOSTERS)
	var booster_arrows := result.get_or_create_batch(LAYER_BOOSTER_ARROWS)
	var lane_boosters := result.get_or_create_batch(LAYER_LANE_BOOSTERS)
	var lane_booster_arrows := result.get_or_create_batch(LAYER_LANE_BOOSTER_ARROWS)
	var sweeper_gantries := result.get_or_create_batch(LAYER_SWEEPER_GANTRIES)
	var sweeper_arms := result.get_or_create_batch(LAYER_SWEEPER_ARMS)
	var mergers := result.get_or_create_batch(LAYER_MERGERS)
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
				if TrackHazards.get_broken_side_mask(course.hazards, s_cursor) != 0:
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

	# 2. Jump takeoff lip hazard markers, twin beacon posts, and landing catch-guide beacons.
	for i in range(s_idx0, s_idx1):
		if not samples[i].is_gap and samples[i + 1].is_gap:
			var lip := samples[i]
			var b: Basis = TrackMeshUtil.sample_basis(lip)
			var lip_pos: Vector3 = lip.pos + lip.normal * 0.035 - lip.tangent * 0.65
			jump_lips.append_item(Transform3D(b, lip_pos))
			for side in [-1.0, 1.0]:
				var post_pos: Vector3 = lip.pos + lip.right * (side * (hw + 0.24)) + lip.normal * 0.42 - lip.tangent * 0.35
				jump_beacons.append_item(Transform3D(b, post_pos))
		elif samples[i].is_gap and not samples[i + 1].is_gap:
			var land := samples[i + 1]
			var lb: Basis = TrackMeshUtil.sample_basis(land)
			for side in [-1.0, 1.0]:
				var land_post: Vector3 = land.pos + land.right * (side * (land.half_width + 0.30)) + land.normal * 0.36 + land.tangent * 0.55
				jump_beacons.append_item(Transform3D(lb, land_post))

	# 2b. Motorized twin-wheel boosters placed at stunt_floor_speed entry zones.
	var last_booster_s: float = -999.0
	for i in range(s_idx0, s_idx1):
		var cur_s := samples[i]
		if cur_s.is_gap or cur_s.is_loop or cur_s.stunt_floor_speed <= 0.0:
			continue
		var prev_has_floor: bool = i > 0 and samples[i - 1].stunt_floor_speed > 0.0
		if not prev_has_floor and cur_s.s - last_booster_s >= 22.0 and cur_s.s > 8.0:
			var blocked: bool = not course.hazards.is_empty() and TrackHazards.get_broken_side_mask(course.hazards, cur_s.s) != 0
			if not blocked:
				var bb: Basis = TrackMeshUtil.sample_basis(cur_s)
				var w_ratio: float = clampf(cur_s.half_width / maxf(0.1, hw), 0.35, 2.2)
				if absf(w_ratio - 1.0) > 0.02:
					bb = TrackMeshUtil.scale_basis_local(bb, Vector3(w_ratio, 1.0, 1.0))
				var bp: Vector3 = cur_s.pos + cur_s.right * cur_s.width_offset
				boosters.append_item(Transform3D(bb, bp), Color("#2563EB"), true)
				booster_arrows.append_item(Transform3D(bb, bp + cur_s.normal * 0.032))
				last_booster_s = cur_s.s

	# 2b-ii. Plug-and-play 1-lane clip-on booster_gate hazards.
	for h in course.hazards:
		if h.kind != BoosterGateHazard.KIND or h.side == 0:
			continue
		var s_mid: float = (h.s_start + h.s_end) * 0.5
		if s_mid < slice.s_start or s_mid >= slice.s_end:
			continue
		TrackGeometry.sample_track_at_s_into(course, s_mid, smp_scratch)
		if smp_scratch.is_gap or smp_scratch.is_loop:
			continue
		var gb: Basis = TrackMeshUtil.sample_basis(smp_scratch)
		var lane_w: float = maxf(0.8, h.lat_right - h.lat_left)
		var seg_len: float = maxf(1.0, h.s_end - h.s_start)
		var lat_center: float = (h.lat_left + h.lat_right) * 0.5
		var gate_b: Basis = gb if h.side < 0 else Basis(-gb.x, gb.y, -gb.z)
		var x_sc: float = clampf(lane_w / 1.45, 0.85, 1.20)
		gate_b = TrackMeshUtil.scale_basis_local(gate_b, Vector3(x_sc, 1.0, 1.0))
		var edge_lat: float = (smp_scratch.width_offset - smp_scratch.half_width) if h.side < 0 else (smp_scratch.width_offset + smp_scratch.half_width)
		var rail_edge_pos: Vector3 = smp_scratch.pos + smp_scratch.right * edge_lat
		lane_boosters.append_item(Transform3D(gate_b, rail_edge_pos), Color("#2563EB"), true)
		var chev_b: Basis = TrackMeshUtil.scale_basis_local(gb, Vector3(lane_w * 0.86, 1.0, seg_len * 0.90))
		var chev_pos: Vector3 = smp_scratch.pos + smp_scratch.right * lat_center + smp_scratch.normal * 0.028
		lane_booster_arrows.append_item(Transform3D(chev_b, chev_pos))

	# 2b-iii. Plug-and-play deterministic playset sweeper_gate gantries & oscillating bumper arms.
	for h in course.hazards:
		if h.kind != SweeperGateHazard.KIND:
			continue
		var s_mid: float = (h.s_start + h.s_end) * 0.5
		if s_mid < slice.s_start or s_mid >= slice.s_end:
			continue
		TrackGeometry.sample_track_at_s_into(course, s_mid, smp_scratch)
		if smp_scratch.is_gap or smp_scratch.is_loop:
			continue
		var sb: Basis = TrackMeshUtil.sample_basis(smp_scratch)
		var deck_center: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
		var g_ratio: float = clampf(smp_scratch.half_width / maxf(0.1, hw), 0.35, 2.2)
		var gantry_b: Basis = TrackMeshUtil.scale_basis_local(sb, Vector3(g_ratio, 1.0, 1.0)) if absf(g_ratio - 1.0) > 0.01 else sb
		sweeper_gantries.append_item(Transform3D(gantry_b, deck_center), Color("#1D4ED8"), true)
		var ht: float = SweeperGateHazard.get_half_travel(h)
		var freq: float = SweeperGateHazard.get_freq(h)
		var arm_w: float = SweeperGateHazard.get_arm_width(h)
		var corridor_mid: float = (h.lat_left + h.lat_right) * 0.5
		var arm_base_pos: Vector3 = deck_center + smp_scratch.right * corridor_mid
		sweeper_arms.append_item(Transform3D(sb, arm_base_pos), Color.WHITE, false, Color(ht, freq, h.phase, arm_w), true)

	# 2c. Molded Y-merger / choke bumper collars at narrowing transition entries & exits.
	var last_merger_s: float = -999.0
	for i in range(s_idx0 + 1, s_idx1):
		var prev_s := samples[i - 1]
		var cur_s := samples[i]
		if cur_s.is_gap or cur_s.is_loop or prev_s.is_gap:
			continue
		var ds_m: float = maxf(0.05, cur_s.s - prev_s.s)
		var taper_rate: float = absf(cur_s.half_width - prev_s.half_width) / ds_m
		if taper_rate > 0.08 and cur_s.s - last_merger_s >= 14.0:
			var mb: Basis = TrackMeshUtil.sample_basis(cur_s)
			var mp: Vector3 = cur_s.pos + cur_s.right * cur_s.width_offset
			for side in [-1.0, 1.0]:
				var edge_p: Vector3 = mp + cur_s.right * (side * (cur_s.half_width + 0.14)) + cur_s.normal * 0.16
				mergers.append_item(Transform3D(mb, edge_p), Color("#F59E0B"), true)
			last_merger_s = cur_s.s

	# 3. Sculpted loop base cradles, twin angled A-frame struts & apex clamp collar.
	var l0: int = clampi(slice.loop_start_index, 0, course.loops.size())
	var l1: int = clampi(slice.loop_end_index, l0, course.loops.size())
	for li in range(l0, l1):
		var lp := course.loops[li]
		TrackGeometry.sample_track_at_s_into(course, lp.s_start, smp_scratch)
		var b: Basis = TrackMeshUtil.sample_basis(smp_scratch)
		var local_shift: float = -lp.lateral_shift
		var span_x: float = absf(local_shift) + hw * 2.0 + 1.8

		var base_b := TrackMeshUtil.scale_basis_local(b, Vector3(span_x, 0.34, 3.8))
		var base_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (-0.30)
		loop_clamps.append_item(Transform3D(base_b, base_p), Color("#1E3A8A"), true)

		var strut_h: float = lp.radius * 2.0 + 0.32
		for brace_z in [-0.75, 0.75]:
			var tilt := Basis(Vector3.RIGHT, 0.09 if brace_z < 0.0 else -0.09)
			var strut_b := TrackMeshUtil.scale_basis_local(b * tilt, Vector3(0.28, strut_h, 0.28))
			var strut_p: Vector3 = smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (lp.radius - 0.08) + b.z * brace_z
			loop_clamps.append_item(Transform3D(strut_b, strut_p), Color("#2563EB"), true)

		var top_b := TrackMeshUtil.scale_basis_local(b, Vector3(absf(local_shift) + 1.15, 0.30, 0.95))
		var top_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (lp.radius * 2.0 + 0.24)
		loop_clamps.append_item(Transform3D(top_b, top_p), Color("#F59E0B"), true)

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
	var first_pier_s: float = maxf(3.0, ceil((slice.s_start - 1e-4) / PIER_SPACING_M) * PIER_SPACING_M)
	var pier_end: float = slice.s_end - 0.5 if course.is_endless() else minf(slice.s_end, course.total_length - 12.0)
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
	# Authentic chunky Hot Wheels snap-fit C-clamp track joiner with latch tabs.
	var acc := TrackMeshUtil.MeshAccum.new()
	var clip_blue := Color("#1D4ED8")
	var jaw_dark := Color("#1E3A8A")
	var latch_accent := Color("#38BDF8")
	acc.add_box(Vector3(0.0, -0.19, 0.0), Vector3(hw * 2.0 + 0.48, 0.15, 0.58), clip_blue)
	acc.add_box(Vector3(0.0, -0.27, 0.0), Vector3(hw * 1.4, 0.06, 0.36), jaw_dark)
	for side in [-1.0, 1.0]:
		acc.add_box(Vector3(side * (hw + 0.22), 0.04, 0.0), Vector3(0.16, 0.36, 0.44), clip_blue)
		acc.add_box(Vector3(side * (hw + 0.28), 0.12, 0.0), Vector3(0.10, 0.22, 0.26), latch_accent)
		acc.add_box(Vector3(side * (hw + 0.20), -0.09, 0.0), Vector3(0.22, 0.14, 0.52), jaw_dark)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_pier_column_mesh() -> ArrayMesh:
	return build_marine_truss_pier_mesh()


static func build_marine_truss_pier_mesh() -> ArrayMesh:
	# Structured marine truss pylon with structural collar bands, cross-bracing & pontoon foot.
	var acc := TrackMeshUtil.MeshAccum.new()
	var steel := Color("#4E739E")
	var collar := Color("#1E3A5F")
	var cap := Color("#64748B")
	acc.add_cylinder(0.24, 0.36, 1.0, 8, steel, Transform3D.IDENTITY, false)
	for h_off in [-0.30, 0.0, 0.30]:
		acc.add_box(Vector3(0.0, h_off, 0.0), Vector3(0.68, 0.045, 0.68), collar)
	acc.add_cylinder(0.46, 0.38, 0.06, 8, cap, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.47, 0.0)), true)
	acc.add_cylinder(0.56, 0.62, 0.08, 8, collar, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.46, 0.0)), true)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_indoor_block_pier_mesh() -> ArrayMesh:
	# Charming toy-scale stacked wooden alphabet/building blocks + track clamp cradle for indoor rooms.
	var acc := TrackMeshUtil.MeshAccum.new()
	var birch := Color("#E2C396")
	var red_block := Color("#D94A3D")
	var blue_block := Color("#2B6CB0")
	var yellow_block := Color("#EAB308")
	var cradle := Color("#1D4ED8")
	acc.add_box(Vector3(0.0, -0.375, 0.0), Vector3(0.86, 0.25, 0.86), red_block)
	acc.add_box(Vector3(0.0, -0.125, 0.0), Vector3(0.76, 0.25, 0.76), birch)
	acc.add_box(Vector3(0.0, 0.125, 0.0), Vector3(0.70, 0.25, 0.70), blue_block)
	acc.add_box(Vector3(0.0, 0.34, 0.0), Vector3(0.64, 0.18, 0.64), yellow_block)
	acc.add_box(Vector3(0.0, 0.465, 0.0), Vector3(0.78, 0.07, 0.56), cradle)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_booster_housing_mesh(hw: float) -> ArrayMesh:
	# Iconic Hot Wheels twin-wheel motorized power booster pods straddling the rails.
	var acc := TrackMeshUtil.MeshAccum.new()
	var body_blue := Color("#1D4ED8")
	var pod_slate := Color("#1E293B")
	var roller_foam := Color("#F59E0B")
	var trim_cyan := Color("#38BDF8")
	for side in [-1.0, 1.0]:
		var sx: float = side * (hw + 0.42)
		acc.add_box(Vector3(sx, 0.42, 0.0), Vector3(0.68, 0.82, 2.25), body_blue)
		acc.add_box(Vector3(sx, 0.86, 0.0), Vector3(0.54, 0.14, 1.95), trim_cyan)
		acc.add_box(Vector3(sx - side * 0.24, 0.34, 0.0), Vector3(0.30, 0.58, 1.35), pod_slate)
		# Spinning foam booster roller silhouette inside housing.
		acc.add_cylinder(0.28, 0.28, 0.52, 12, roller_foam, Transform3D(Basis.IDENTITY, Vector3(sx - side * 0.32, 0.34, 0.0)), true)
	# Sleek low side stabilizer beam underneath track.
	acc.add_box(Vector3(0.0, -0.26, 0.0), Vector3(hw * 2.0 + 1.45, 0.18, 1.60), pod_slate)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_booster_chevron_mesh(hw: float) -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_plane_xz(hw * 1.45, 3.8, Color.WHITE, 0.0, false)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_unit_chevron_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	acc.add_plane_xz(1.0, 1.0, Color.WHITE, 0.0, false)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_lane_booster_gate_mesh() -> ArrayMesh:
	# 1-lane clip-on Hot Wheels motorized booster gate.
	# Origin sits at the outer rail edge: +X outside rail, -X inward across the boost lane.
	# Symmetric front-to-back in Z so 180-deg Y rotation (det = +1) mirrors cleanly onto either rail.
	var acc := TrackMeshUtil.MeshAccum.new()
	var body_blue := Color("#1D4ED8")
	var pod_slate := Color("#0F172A")
	var cap_amber := Color("#F59E0B")
	var trim_cyan := Color("#38BDF8")
	var led_gold := Color("#FACC15")

	# Outer clip-on motor housing & under-rail clamp jaw.
	acc.add_box(Vector3(0.42, 0.34, 0.0), Vector3(0.62, 0.68, 2.25), body_blue)
	acc.add_box(Vector3(0.42, 0.72, 0.0), Vector3(0.48, 0.10, 1.88), cap_amber)
	acc.add_box(Vector3(0.73, 0.42, 0.0), Vector3(0.06, 0.12, 1.72), trim_cyan)
	acc.add_box(Vector3(0.18, -0.03, 0.0), Vector3(0.76, 0.32, 2.04), pod_slate)
	# Outer cooling vent slats for tactile mechanical silhouette.
	for vz in [-0.56, 0.0, 0.56]:
		acc.add_box(Vector3(0.73, 0.24, vz), Vector3(0.06, 0.18, 0.30), pod_slate)

	# Twin spinning-style flywheel drums peeking into the rail slot.
	for rz in [-0.52, 0.52]:
		acc.add_cylinder(0.28, 0.28, 0.46, 12, cap_amber, Transform3D(Basis.IDENTITY, Vector3(0.06, 0.32, rz)), true)
		acc.add_cylinder(0.30, 0.30, 0.08, 12, trim_cyan, Transform3D(Basis.IDENTITY, Vector3(0.06, 0.52, rz)), true)

	# Sleek lower overhead cantilever speed-gate arch (clears monster trucks; open over adjacent lanes).
	acc.add_box(Vector3(0.34, 0.90, 0.0), Vector3(0.20, 0.44, 0.46), body_blue)
	acc.add_box(Vector3(-0.48, 1.14, 0.0), Vector3(1.66, 0.14, 0.48), body_blue)
	acc.add_box(Vector3(-0.48, 1.22, 0.0), Vector3(1.48, 0.05, 0.28), cap_amber)
	acc.add_box(Vector3(-0.48, 1.06, 0.0), Vector3(1.48, 0.05, 0.22), trim_cyan)
	acc.add_box(Vector3(-0.48, 1.05, 0.0), Vector3(1.32, 0.035, 0.07), led_gold)
	acc.add_box(Vector3(-1.31, 1.14, 0.0), Vector3(0.12, 0.18, 0.54), cap_amber)

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_sweeper_gantry_mesh(hw: float) -> ArrayMesh:
	# Overhead playset gantry straddling outside both track rails for oscillating sweeper arms.
	var acc := TrackMeshUtil.MeshAccum.new()
	var body_blue := Color("#1D4ED8")
	var pod_slate := Color("#0F172A")
	var warn_yellow := Color("#FACC15")
	var beacon_red := Color("#EF4444")
	var beam_span: float = (hw + 0.48) * 2.0
	for side in [-1.0, 1.0]:
		var sx: float = side * (hw + 0.36)
		acc.add_box(Vector3(sx, -0.05, 0.0), Vector3(0.56, 0.34, 0.90), pod_slate)
		acc.add_box(Vector3(sx, 0.86, 0.0), Vector3(0.36, 1.72, 0.48), body_blue)
		acc.add_box(Vector3(sx, 1.74, 0.0), Vector3(0.46, 0.14, 0.56), warn_yellow)
		acc.add_box(Vector3(sx, 1.88, 0.0), Vector3(0.28, 0.18, 0.32), beacon_red)
	# Overhead slide rail beam + yellow caution trim strip.
	acc.add_box(Vector3(0.0, 1.66, 0.0), Vector3(beam_span, 0.22, 0.38), pod_slate)
	acc.add_box(Vector3(0.0, 1.80, 0.0), Vector3(beam_span - 0.16, 0.06, 0.26), warn_yellow)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_sweeper_arm_mesh() -> ArrayMesh:
	# Unit-width (1.0 along X) striped red/yellow playset bumper suspended from the gantry slide rail.
	var acc := TrackMeshUtil.MeshAccum.new()
	var warn_red := Color("#EF4444")
	var warn_yellow := Color("#FACC15")
	var pod_slate := Color("#1E293B")
	# Five alternating bright vertical warning stripes across X = [-0.5..+0.5].
	for st in range(5):
		var sx: float = -0.40 + float(st) * 0.20
		var col: Color = warn_red if (st & 1) == 0 else warn_yellow
		acc.add_box(Vector3(sx, 0.43, 0.0), Vector3(0.20, 0.70, 0.58), col)
	# Dark rubber end caps framing bumper silhouette.
	for side in [-1.0, 1.0]:
		acc.add_box(Vector3(side * 0.51, 0.43, 0.0), Vector3(0.04, 0.62, 0.52), pod_slate)
	# Suspension post & overhead trolley carriage anchored to the gantry rail at y = 1.66.
	acc.add_box(Vector3(0.0, 1.14, 0.0), Vector3(0.18, 0.76, 0.22), pod_slate)
	acc.add_box(Vector3(0.0, 1.58, 0.0), Vector3(0.42, 0.18, 0.44), pod_slate)
	acc.add_box(Vector3(0.0, 1.49, 0.0), Vector3(0.44, 0.05, 0.46), warn_yellow)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_merger_collar_mesh() -> ArrayMesh:
	var acc := TrackMeshUtil.MeshAccum.new()
	var amber := Color("#F59E0B")
	var dark := Color("#1E293B")
	acc.add_box(Vector3(0.0, 0.18, 0.0), Vector3(0.28, 0.44, 0.92), amber)
	acc.add_box(Vector3(0.0, 0.43, 0.0), Vector3(0.32, 0.09, 0.96), dark)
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
	acc.add_plane_xz(hw * 1.92, 1.55, Color.WHITE, 0.0, false)
	# Molded side wing flares framing the stunt launch lip.
	for side in [-1.0, 1.0]:
		acc.add_box(Vector3(side * (hw + 0.14), 0.16, 0.0), Vector3(0.22, 0.34, 1.65), Color("#F59E0B"))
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
	var slate := Color("#334155")
	var accent_blue := Color("#1D4ED8")
	var accent_orange := Color("#F97316")
	var trim_silver := Color("#CBD5E1")
	var start_s: float = course.start_gate_s if course.start_gate_s > 0.0 else 12.6
	TrackGeometry.sample_track_at_s_into(course, start_s, smp)
	var start_xf := Transform3D(TrackMeshUtil.sample_basis(smp), smp.pos)

	# Chunky Hot Wheels spring-loaded drop-gate launcher towers & recessed light pod bar.
	for side in [-1.0, 1.0]:
		gantry_acc.add_box(Vector3(side * (hw + 0.38), 0.18, 0.0), Vector3(0.62, 0.38, 0.78), accent_blue, start_xf)
		gantry_acc.add_box(Vector3(side * (hw + 0.32), 1.35, 0.0), Vector3(0.36, 2.55, 0.46), slate, start_xf)
		gantry_acc.add_box(Vector3(side * (hw + 0.48), 1.45, 0.0), Vector3(0.10, 2.05, 0.28), accent_orange, start_xf)
	gantry_acc.add_box(Vector3(0.0, 2.55, 0.0), Vector3(hw * 2.0 + 1.15, 0.68, 0.56), slate, start_xf)
	gantry_acc.add_box(Vector3(0.0, 2.93, 0.0), Vector3(hw * 2.0 + 1.25, 0.14, 0.64), accent_orange, start_xf)
	gantry_acc.add_box(Vector3(0.0, 2.22, 0.0), Vector3(hw * 2.0 + 0.52, 0.10, 0.36), trim_silver, start_xf)

	var lamp_spacing: float = minf(0.85, maxf(0.45, hw * 0.45))
	for l in range(3):
		var local_p := Vector3(float(l - 1) * lamp_spacing, 2.55, -0.30)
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
				gantry_acc.add_box(Vector3(side * (arch_hw + 0.42), 0.20, 0.0), Vector3(0.68, 0.42, 0.84), accent_blue, arch_xf)
				gantry_acc.add_box(Vector3(side * (arch_hw + 0.36), 1.65, 0.0), Vector3(0.40, 3.35, 0.50), slate, arch_xf)
				gantry_acc.add_box(Vector3(side * (arch_hw + 0.58), 3.35, 0.0), Vector3(0.18, 0.72, 0.56), accent_orange, arch_xf)
			gantry_acc.add_box(Vector3(0.0, 3.58, 0.0), Vector3(arch_hw * 2.0 + 1.35, 0.16, 0.62), trim_silver, arch_xf)
			gantry_acc.add_box(Vector3(0.0, 2.42, 0.0), Vector3(arch_hw * 2.0 + 1.15, 0.14, 0.58), accent_orange, arch_xf)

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
	# Sleek single low top lip bar in ultra-low opaque fallback mode (no 3-wire cage).
	_append_opaque_fence_bar_strip(acc, run_samples, rg_pool, is_left, 0.0, 0.09, Color(0.54, 0.88, 1.0, 1.0))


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
		var guard_v: float = clampf(smp.left_guard_intensity if is_left else smp.right_guard_intensity, 0.0, 1.0)
		var g_col := Color(guard_v, 0.0, 0.0, 1.0)
		acc.push_vertex(base_p + rg.flat_up * y_bot, -rg.flat_right, Vector2(u_coord, 0.0), g_col)
		acc.push_vertex(base_p + rg.flat_up * y_top, -rg.flat_right, Vector2(u_coord, 1.0), g_col)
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
		var guard_v: float = clampf(smp.left_guard_intensity if is_left else smp.right_guard_intensity, 0.0, 1.0)
		var g_col := Color(guard_v, 0.0, 0.0, 1.0)
		acc.push_vertex(base_p + rg.flat_up * y_top, rg.flat_right, Vector2(u_coord, 1.0), g_col)
		acc.push_vertex(base_p + rg.flat_up * y_bot, rg.flat_right, Vector2(u_coord, 0.0), g_col)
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
	rail_height_m: float = 0.36,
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

	# ToyPlasticTrackProvider uses an impact-reactive force field without stanchion posts.
	result.post_transforms.clear()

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
