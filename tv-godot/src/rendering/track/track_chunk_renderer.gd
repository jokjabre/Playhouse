class_name TrackChunkRenderer extends Node3D
## Streams TrackChunkSliceData ArrayMesh nodes onto the scene tree, batches
## guardrail support pylons/ties, piers, boosters, jump markers, and loop clamps
## into global MultiMeshInstance3Ds, and cleanly frees retired behind-pack chunks.

const MIN_KEEP_CHUNKS: int = 3
const EMPTY_PROP_AABB: AABB = AABB(Vector3.ZERO, Vector3.ONE)


class _ChunkRecord extends RefCounted:
	var chunk_id: int = 0
	var s_start: float = 0.0
	var s_end: float = 0.0
	var build_result: TrackMeshBuilder.ChunkBuildResult = null
	var slice: SimTypes.TrackChunkSliceData = null
	var fence_result: TrackMeshBuilder.SafetyBarrierBuildResult = null
	var fence_built: bool = false
	var fence_built_opaque: bool = false


var _materials: TrackMaterials = null
var _course: SimTypes.TrackCourseData = null
var _rail_height: float = 0.87
var _elapsed: float = 0.0
var _cached_prop_hw: float = -1.0
var _quality_profile: RenderQualityProfile = null
var _desired_trans_track: bool = true
var _desired_trans_loops: bool = true
var _desired_trans_rails: bool = true
var _prevent_fall_off_track: bool = true
var _fence_opaque_mode: bool = false

var _chunk_records: Array[_ChunkRecord] = []
var _chunk_ids_map: Dictionary = {}
var _pending_chunk_slices: Array[SimTypes.TrackChunkSliceData] = []
var _pending_chunk_ids: Dictionary = {}

var _chunks_root: Node3D = null
var _merged_surface_insts: Array[MeshInstance3D] = []
var _merged_surface_dirty: PackedByteArray = PackedByteArray()
var _merged_fence_inst: MeshInstance3D = null
var _merged_fence_dirty: bool = true
var _pylons_mm: MultiMeshInstance3D = null
var _piers_mm: MultiMeshInstance3D = null
var _foam_mm: MultiMeshInstance3D = null
var _boosters_mm: MultiMeshInstance3D = null
var _booster_pads_mm: MultiMeshInstance3D = null
var _booster_rollers_mm: MultiMeshInstance3D = null
var _jump_lips_mm: MultiMeshInstance3D = null
var _jump_beacons_mm: MultiMeshInstance3D = null
var _loop_clamps_mm: MultiMeshInstance3D = null
var _fence_posts_mm: MultiMeshInstance3D = null

var _gantry_inst: MeshInstance3D = null
var _banner_inst: MeshInstance3D = null
var _start_lamps_mm: MultiMeshInstance3D = null
var _buoys_mm: MultiMeshInstance3D = null

var _buoy_foam_xforms: Array[Transform3D] = []
var _roller_bases: Array[Transform3D] = []
var _roller_dirs: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	name = "TrackChunkRenderer"


func get_materials() -> TrackMaterials:
	return _materials


func get_active_chunk_count() -> int:
	return _chunk_records.size()


func get_merged_fence_mesh_instance() -> MeshInstance3D:
	return _merged_fence_inst


func get_pending_chunk_count() -> int:
	return _pending_chunk_slices.size()


func get_active_chunk_ids() -> PackedInt32Array:
	var ids := PackedInt32Array()
	ids.resize(_chunk_records.size())
	for i in range(_chunk_records.size()):
		ids[i] = _chunk_records[i].chunk_id
	return ids


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	_quality_profile = profile
	var shadows_on: bool = profile == null or profile.shadows_enabled
	if _gantry_inst != null:
		_gantry_inst.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if shadows_on
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
	if _foam_mm != null and _foam_mm.multimesh != null:
		var allow_foam: bool = profile == null or profile.env_detail_level >= 1
		var vis_count: int = _foam_mm.multimesh.visible_instance_count
		if vis_count < 0:
			vis_count = _foam_mm.multimesh.instance_count
		_foam_mm.visible = allow_foam and vis_count > 0
	if _materials != null:
		_sync_track_transparency_for_profile()
		_refresh_chunk_surface_materials()
	var want_opaque: bool = profile != null and profile.force_opaque_track
	if want_opaque != _fence_opaque_mode:
		_fence_opaque_mode = want_opaque
		if _prevent_fall_off_track:
			for rec in _chunk_records:
				_ensure_chunk_fence(rec)
			_merged_fence_dirty = true
			_rebuild_merged_fence_mesh()


func setup_course(
	course: SimTypes.TrackCourseData,
	physics_config: PresetTypes.PhysicsConfigData = null,
	lighting_mode: String = "day"
) -> void:
	_clear_course_chunks()
	_course = course
	if course == null:
		_hide_all_persistent_nodes()
		return

	var lanes: int = clampi(
		course.track_lanes if course.track_lanes > 0 else roundi(course.track_half_width / 0.7),
		1,
		10
	)
	var track_hex: String = TrackMaterials.DEFAULT_TRACK_HEX
	var trans_track: bool = true
	var trans_loops: bool = true
	var trans_rails: bool = true
	_rail_height = 0.87

	if physics_config != null:
		track_hex = physics_config.visual_track_color if not physics_config.visual_track_color.is_empty() else TrackMaterials.DEFAULT_TRACK_HEX
		trans_track = physics_config.transparent_track
		trans_loops = physics_config.transparent_loops
		trans_rails = physics_config.transparent_rails
		_rail_height = clampf(physics_config.rail_height, 0.25, 1.0)

	_desired_trans_track = trans_track
	_desired_trans_loops = trans_loops
	_desired_trans_rails = trans_rails
	_prevent_fall_off_track = physics_config.prevent_fall_off_track if physics_config != null else true
	_fence_opaque_mode = _quality_profile != null and _quality_profile.force_opaque_track

	if _materials == null:
		_materials = TrackMaterials.new(lanes, track_hex, trans_track, trans_loops, trans_rails)
	else:
		_materials.set_transparency(trans_track, trans_loops, trans_rails)
	_materials.apply_visuals(physics_config, lighting_mode, lanes)
	_sync_track_transparency_for_profile()

	_ensure_scene_nodes(course)
	_build_landmarks(course)

	# Use spatial chunks for BOTH endless and finite courses so Godot frustum-culls
	# off-screen track segments automatically instead of drawing one 400-800m monolith.
	var chunks: Array[SimTypes.TrackChunkSliceData] = TrackGeometry.get_chunks(course)
	if chunks.is_empty():
		chunks = TrackGeometry.build_course_chunks(course)
		TrackGeometry.set_chunks(course, chunks)

	for slice in chunks:
		_add_chunk_internal(course, slice)

	_rebuild_prop_multimeshes()
	set_start_countdown_state(0, false)
	apply_quality_profile(_quality_profile)


func sync_with_course(course: SimTypes.TrackCourseData, max_builds_per_call: int = -1) -> void:
	if course == null or _materials == null:
		return
	_course = course
	var chunks: Array[SimTypes.TrackChunkSliceData] = TrackGeometry.get_chunks(course)
	var wanted_ids: Dictionary = {}
	var changed: bool = false
	var built_now: int = 0

	if max_builds_per_call < 0:
		_pending_chunk_slices.clear()
		_pending_chunk_ids.clear()

	for slice in chunks:
		wanted_ids[slice.id] = true
		if _chunk_ids_map.has(slice.id):
			continue
		if max_builds_per_call < 0 or built_now < max_builds_per_call:
			if _pending_chunk_ids.has(slice.id):
				_remove_pending_slice(slice.id)
			_add_chunk_internal(course, slice)
			built_now += 1
			changed = true
		elif not _pending_chunk_ids.has(slice.id):
			_pending_chunk_slices.append(slice)
			_pending_chunk_ids[slice.id] = true

	if not _pending_chunk_slices.is_empty():
		var p_keep: int = 0
		for pi in range(_pending_chunk_slices.size()):
			var p_slice := _pending_chunk_slices[pi]
			if wanted_ids.has(p_slice.id) and not _chunk_ids_map.has(p_slice.id):
				_pending_chunk_slices[p_keep] = p_slice
				p_keep += 1
			else:
				_pending_chunk_ids.erase(p_slice.id)
		if p_keep < _pending_chunk_slices.size():
			_pending_chunk_slices.resize(p_keep)

	var keep_idx: int = 0
	for i in range(_chunk_records.size()):
		var rec := _chunk_records[i]
		if wanted_ids.has(rec.chunk_id):
			_chunk_records[keep_idx] = rec
			keep_idx += 1
		else:
			_free_chunk_record(rec)
			_chunk_ids_map.erase(rec.chunk_id)
			changed = true

	if keep_idx < _chunk_records.size():
		_chunk_records.resize(keep_idx)

	if changed:
		_rebuild_prop_multimeshes()


func sync_endless_chunks(
	course: SimTypes.TrackCourseData,
	lead_s: float,
	min_keep_s: float = -1.0,
	max_builds_per_call: int = -1
) -> void:
	if course == null or not course.is_endless_demo:
		return
	EndlessStream.advance_endless_course(course, lead_s, min_keep_s)
	sync_with_course(course, max_builds_per_call)


func _remove_pending_slice(chunk_id: int) -> void:
	_pending_chunk_ids.erase(chunk_id)
	for i in range(_pending_chunk_slices.size()):
		if _pending_chunk_slices[i].id == chunk_id:
			_pending_chunk_slices.remove_at(i)
			return


func _drain_pending_chunk_budget(max_builds: int = 1) -> void:
	if max_builds <= 0 or _pending_chunk_slices.is_empty() or _course == null or _materials == null:
		return
	var built: int = 0
	while built < max_builds and not _pending_chunk_slices.is_empty():
		var slice := _pending_chunk_slices[0]
		_pending_chunk_slices.remove_at(0)
		_pending_chunk_ids.erase(slice.id)
		if _chunk_ids_map.has(slice.id):
			continue
		_add_chunk_internal(_course, slice)
		built += 1
	if built > 0:
		_rebuild_prop_multimeshes()


func append_chunk(course: SimTypes.TrackCourseData, slice: SimTypes.TrackChunkSliceData) -> void:
	if course == null or slice == null or _materials == null:
		return
	if _chunk_ids_map.has(slice.id):
		return
	_add_chunk_internal(course, slice)
	_rebuild_prop_multimeshes()


func prune_behind(min_s: float) -> void:
	var dropped: bool = false
	while _chunk_records.size() > MIN_KEEP_CHUNKS and _chunk_records[0].s_end < min_s:
		var old := _chunk_records[0]
		_chunk_records.remove_at(0)
		_chunk_ids_map.erase(old.chunk_id)
		_free_chunk_record(old)
		dropped = true
	if dropped:
		_rebuild_prop_multimeshes()


func prune_chunk_ids(ids: PackedInt32Array) -> void:
	if ids.is_empty():
		return
	var drop_set: Dictionary = {}
	for cid in ids:
		drop_set[cid] = true

	var keep_idx: int = 0
	var dropped: bool = false
	for i in range(_chunk_records.size()):
		var rec := _chunk_records[i]
		if drop_set.has(rec.chunk_id):
			_free_chunk_record(rec)
			_chunk_ids_map.erase(rec.chunk_id)
			dropped = true
		else:
			_chunk_records[keep_idx] = rec
			keep_idx += 1

	if keep_idx < _chunk_records.size():
		_chunk_records.resize(keep_idx)
	if dropped:
		_rebuild_prop_multimeshes()


func apply_visuals(physics_config: PresetTypes.PhysicsConfigData, lighting_mode: String = "day") -> void:
	if _materials == null:
		return
	var next_prevent_fall: bool = _prevent_fall_off_track
	if physics_config != null:
		_desired_trans_track = physics_config.transparent_track
		_desired_trans_loops = physics_config.transparent_loops
		_desired_trans_rails = physics_config.transparent_rails
		next_prevent_fall = physics_config.prevent_fall_off_track
	var lanes: int = _course.track_lanes if (_course != null and _course.track_lanes > 0) else -1
	_materials.apply_visuals(physics_config, lighting_mode, lanes)
	_sync_track_transparency_for_profile()
	_refresh_chunk_surface_materials()
	if next_prevent_fall != _prevent_fall_off_track:
		_prevent_fall_off_track = next_prevent_fall
		for rec in _chunk_records:
			if _prevent_fall_off_track:
				_ensure_chunk_fence(rec)
		if _prevent_fall_off_track:
			_rebuild_prop_multimeshes()
		else:
			if _merged_fence_inst != null:
				_merged_fence_inst.visible = false
			var empty_xforms: Array[Transform3D] = []
			_fill_mm(_fence_posts_mm, empty_xforms, [], 2.0)


func _sync_track_transparency_for_profile() -> void:
	if _materials == null:
		return
	if _quality_profile != null and _quality_profile.force_opaque_track:
		_materials.set_transparency(false, false, false)
	else:
		_materials.set_transparency(_desired_trans_track, _desired_trans_loops, _desired_trans_rails)


func set_start_countdown_state(lit_count: int, all_green: bool = false) -> void:
	if _start_lamps_mm == null or _start_lamps_mm.multimesh == null:
		return
	var mm := _start_lamps_mm.multimesh
	var green_col := Color(0.20, 1.0, 0.45, 1.0)
	var red_on := Color(1.0, 0.22, 0.20, 1.0)
	var red_dim := Color(0.28, 0.06, 0.06, 1.0)
	var lamp_count: int = mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
	for i in range(mini(3, lamp_count)):
		var col: Color = green_col if all_green else (red_on if i < lit_count else red_dim)
		mm.set_instance_color(i, col)


func update_visuals(dt: float, sim_scale: float = 1.0) -> void:
	if _materials == null:
		return
	_drain_pending_chunk_budget(1)
	var safe_dt: float = maxf(0.0, dt)
	_elapsed += safe_dt
	_materials.set_booster_sim_scale(sim_scale)
	_materials.update_animated(_elapsed)


func _clear_course_chunks() -> void:
	for rec in _chunk_records:
		_free_chunk_record(rec)
	_chunk_records.clear()
	_chunk_ids_map.clear()
	_pending_chunk_slices.clear()
	_pending_chunk_ids.clear()
	_buoy_foam_xforms.clear()
	_roller_bases.clear()
	_roller_dirs.resize(0)
	_elapsed = 0.0
	_mark_all_merged_dirty()


func _hide_all_persistent_nodes() -> void:
	if _gantry_inst != null:
		_gantry_inst.visible = false
	if _banner_inst != null:
		_banner_inst.visible = false
	if _merged_fence_inst != null:
		_merged_fence_inst.visible = false
	for s_inst in _merged_surface_insts:
		if s_inst != null:
			s_inst.visible = false
	for inst in [
		_pylons_mm, _piers_mm, _foam_mm, _boosters_mm, _booster_pads_mm,
		_booster_rollers_mm, _jump_lips_mm, _jump_beacons_mm, _loop_clamps_mm,
		_fence_posts_mm, _start_lamps_mm, _buoys_mm,
	]:
		if inst != null:
			inst.visible = false
			if inst.multimesh != null:
				inst.multimesh.visible_instance_count = 0


func teardown() -> void:
	_clear_course_chunks()

	for child in get_children():
		remove_child(child)
		if child.is_inside_tree():
			child.queue_free()
		else:
			child.free()

	_chunks_root = null
	_merged_surface_insts.clear()
	_merged_fence_inst = null
	_pylons_mm = null
	_piers_mm = null
	_foam_mm = null
	_boosters_mm = null
	_booster_pads_mm = null
	_booster_rollers_mm = null
	_jump_lips_mm = null
	_jump_beacons_mm = null
	_loop_clamps_mm = null
	_fence_posts_mm = null
	_gantry_inst = null
	_banner_inst = null
	_start_lamps_mm = null
	_buoys_mm = null
	_materials = null
	_course = null
	_cached_prop_hw = -1.0


func _ensure_scene_nodes(course: SimTypes.TrackCourseData) -> void:
	var hw: float = course.track_half_width
	if _chunks_root == null:
		_chunks_root = Node3D.new()
		_chunks_root.name = "Chunks"
		add_child(_chunks_root)

		var surf_names: Array[String] = [
			"TrackRegularFloor",
			"TrackLoopFloor",
			"TrackRegularRails",
			"TrackLoopRails",
			"TrackWaterTroughs",
		]
		_merged_surface_insts.clear()
		for s_name in surf_names:
			var s_inst := MeshInstance3D.new()
			s_inst.name = s_name
			s_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			s_inst.visible = false
			_chunks_root.add_child(s_inst)
			_merged_surface_insts.append(s_inst)

		_merged_fence_inst = MeshInstance3D.new()
		_merged_fence_inst.name = "SafetyFencesMerged"
		_merged_fence_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_merged_fence_inst.visible = false
		_chunks_root.add_child(_merged_fence_inst)

		_pylons_mm = _create_multimesh_node("GuardrailPylons", TrackMeshBuilder.build_pylon_clip_mesh(hw), _materials.pylon_clip_mat, true)
		_piers_mm = _create_multimesh_node("SkyPiers", TrackMeshBuilder.build_pier_column_mesh(), _materials.pier_mat, true)
		_foam_mm = _create_multimesh_node("PierFoamRings", TrackMeshBuilder.build_foam_ring_mesh(), _materials.foam_ring_mat, false)
		_boosters_mm = _create_multimesh_node("BoosterGates", TrackMeshBuilder.build_booster_gate_mesh(hw, _materials), null, false)
		_booster_pads_mm = _create_multimesh_node("BoosterPads", TrackMeshBuilder.build_booster_pad_mesh(hw), _materials.booster_pad_mat, false)
		_booster_rollers_mm = _create_multimesh_node("BoosterRollers", TrackMeshBuilder.build_roller_mesh(), _materials.booster_roller_mat, false, true)
		_jump_lips_mm = _create_multimesh_node("JumpLips", TrackMeshBuilder.build_jump_lip_mesh(hw), _materials.jump_lip_mat, false)
		_jump_beacons_mm = _create_multimesh_node("JumpBeacons", TrackMeshBuilder.build_jump_beacon_mesh(), _materials.jump_beacon_mat, false)
		_loop_clamps_mm = _create_multimesh_node("LoopClamps", TrackMeshBuilder.build_unit_box_mesh(), _materials.gantry_mat, true)
		_fence_posts_mm = _create_multimesh_node("SafetyFencePosts", TrackMeshBuilder.build_fence_post_mesh(), _materials.fence_post_mat, false)

		_gantry_inst = MeshInstance3D.new()
		_gantry_inst.name = "GateGantries"
		_gantry_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(_gantry_inst)

		_banner_inst = MeshInstance3D.new()
		_banner_inst.name = "FinishBanner"
		_banner_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_banner_inst)

		_start_lamps_mm = _create_multimesh_node("StartLamps", null, _materials.start_light_mat, true)
		_buoys_mm = _create_multimesh_node("SplashBuoys", null, _materials.buoy_mat, false)
		_cached_prop_hw = hw
		return

	# Reuse existing MultiMeshInstance3D nodes across rounds; only regenerate width-dependent
	# meshes when track_half_width actually changes.
	if absf(hw - _cached_prop_hw) > 1e-4:
		_pylons_mm.multimesh.mesh = TrackMeshBuilder.build_pylon_clip_mesh(hw)
		_boosters_mm.multimesh.mesh = TrackMeshBuilder.build_booster_gate_mesh(hw, _materials)
		_booster_pads_mm.multimesh.mesh = TrackMeshBuilder.build_booster_pad_mesh(hw)
		_jump_lips_mm.multimesh.mesh = TrackMeshBuilder.build_jump_lip_mesh(hw)
		_cached_prop_hw = hw


func _create_multimesh_node(
	node_name: String,
	mesh_res: Mesh,
	mat_override: Material,
	use_colors: bool,
	use_custom_data: bool = false
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom_data
	if mesh_res != null:
		mm.mesh = mesh_res
	mm.instance_count = 0

	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	if mat_override != null:
		inst.material_override = mat_override
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = EMPTY_PROP_AABB
	inst.visible = false
	add_child(inst)
	return inst


func _build_landmarks(course: SimTypes.TrackCourseData) -> void:
	var lm: Dictionary = TrackMeshBuilder.build_start_and_finish_meshes(course, _materials)
	_gantry_inst.mesh = lm["gantry_mesh"] as ArrayMesh
	_gantry_inst.visible = true

	var banner_mesh: ArrayMesh = lm["banner_mesh"] as ArrayMesh
	if banner_mesh != null:
		_banner_inst.mesh = banner_mesh
		_banner_inst.visible = true
	else:
		_banner_inst.visible = false

	var lamp_xforms: Array[Transform3D] = lm["lamp_xforms"]
	if _start_lamps_mm.multimesh.mesh == null:
		_start_lamps_mm.multimesh.mesh = lm["lamp_mesh"] as ArrayMesh
	_fill_mm(_start_lamps_mm, lamp_xforms, [])

	var buoy_xforms: Array[Transform3D] = lm["buoy_xforms"]
	_buoy_foam_xforms = lm["buoy_foam_xforms"]
	if _buoys_mm.multimesh.mesh == null:
		_buoys_mm.multimesh.mesh = lm["buoy_mesh"] as ArrayMesh
	_fill_mm(_buoys_mm, buoy_xforms, [])


func _add_chunk_internal(course: SimTypes.TrackCourseData, slice: SimTypes.TrackChunkSliceData) -> void:
	var built: TrackMeshBuilder.ChunkBuildResult = TrackMeshBuilder.build_chunk_mesh(
		course, slice, _materials, _rail_height, false
	)

	var rec := _ChunkRecord.new()
	rec.chunk_id = slice.id
	rec.s_start = slice.s_start
	rec.s_end = slice.s_end
	rec.build_result = built
	rec.slice = slice
	_chunk_records.append(rec)
	_chunk_ids_map[slice.id] = rec
	_mark_chunk_surfaces_dirty(rec)
	if _prevent_fall_off_track:
		_ensure_chunk_fence(rec)
		_merged_fence_dirty = true


func _ensure_chunk_fence(rec: _ChunkRecord) -> void:
	if rec == null or (rec.fence_built and rec.fence_built_opaque == _fence_opaque_mode) or _course == null or rec.slice == null or _chunks_root == null:
		return
	rec.fence_built = true
	rec.fence_built_opaque = _fence_opaque_mode
	rec.fence_result = TrackMeshBuilder.build_safety_barrier_chunk(
		_course, rec.slice, _materials, _rail_height, _fence_opaque_mode, false
	)
	_merged_fence_dirty = true


func _free_chunk_record(rec: _ChunkRecord) -> void:
	if rec == null:
		return
	_mark_chunk_surfaces_dirty(rec)
	if rec.fence_result != null and not rec.fence_result.mesh_arrays.is_empty():
		_merged_fence_dirty = true
	rec.build_result = null
	rec.fence_result = null


func _mark_all_merged_dirty() -> void:
	if _merged_surface_dirty.size() < 5:
		_merged_surface_dirty.resize(5)
	for k in range(_merged_surface_dirty.size()):
		_merged_surface_dirty[k] = 1
	_merged_fence_dirty = true


func _mark_chunk_surfaces_dirty(rec: _ChunkRecord) -> void:
	if rec == null or rec.build_result == null:
		return
	if _merged_surface_dirty.size() < 5:
		_merged_surface_dirty.resize(5)
	var kinds: PackedInt32Array = rec.build_result.surface_kinds
	for i in range(kinds.size()):
		var k: int = kinds[i]
		if k >= 0 and k < _merged_surface_dirty.size():
			_merged_surface_dirty[k] = 1


func _refresh_chunk_surface_materials() -> void:
	if _materials == null:
		return
	for kind in range(_merged_surface_insts.size()):
		var s_inst := _merged_surface_insts[kind]
		if s_inst != null:
			s_inst.material_override = _material_for_surface_kind(kind)


func _material_for_surface_kind(kind: int) -> Material:
	if kind == TrackMeshBuilder.SURFACE_REGULAR_FLOOR:
		return _materials.track_mat
	if kind == TrackMeshBuilder.SURFACE_LOOP_FLOOR:
		return _materials.loop_floor_mat
	if kind == TrackMeshBuilder.SURFACE_REGULAR_RAILS:
		return _materials.rail_mat
	if kind == TrackMeshBuilder.SURFACE_LOOP_RAILS:
		return _materials.loop_rail_mat
	return _materials.water_trough_mat


func _rebuild_prop_multimeshes() -> void:
	var pylon_xfs: Array[Transform3D] = []
	var pylon_cols: Array[Color] = []
	var pier_xfs: Array[Transform3D] = []
	var pier_cols: Array[Color] = []
	var foam_xfs: Array[Transform3D] = []
	var booster_xfs: Array[Transform3D] = []
	var pad_xfs: Array[Transform3D] = []
	var jump_lip_xfs: Array[Transform3D] = []
	var jump_beacon_xfs: Array[Transform3D] = []
	var loop_xfs: Array[Transform3D] = []
	var loop_cols: Array[Color] = []
	var fence_post_xfs: Array[Transform3D] = []

	_roller_bases.clear()
	_roller_dirs.resize(0)

	for rec in _chunk_records:
		var br := rec.build_result
		if br != null:
			pylon_xfs.append_array(br.pylon_transforms)
			pylon_cols.append_array(br.pylon_colors)
			pier_xfs.append_array(br.pier_transforms)
			pier_cols.append_array(br.pier_colors)
			foam_xfs.append_array(br.foam_transforms)
			booster_xfs.append_array(br.booster_transforms)
			pad_xfs.append_array(br.booster_pad_transforms)
			_roller_bases.append_array(br.roller_base_transforms)
			_roller_dirs.append_array(br.roller_spin_dirs)
			jump_lip_xfs.append_array(br.jump_lip_transforms)
			jump_beacon_xfs.append_array(br.jump_beacon_transforms)
			loop_xfs.append_array(br.loop_clamp_transforms)
			loop_cols.append_array(br.loop_clamp_colors)
		if _prevent_fall_off_track and rec.fence_result != null:
			fence_post_xfs.append_array(rec.fence_result.post_transforms)

	for xf in _buoy_foam_xforms:
		foam_xfs.append(xf)

	_fill_mm(_pylons_mm, pylon_xfs, pylon_cols, 3.5)
	_fill_mm(_piers_mm, pier_xfs, pier_cols, 2.0)
	_fill_mm(_foam_mm, foam_xfs, [], 2.0)
	_fill_mm(_boosters_mm, booster_xfs, [], 4.5)
	_fill_mm(_booster_pads_mm, pad_xfs, [], 3.5)
	_fill_mm(_booster_rollers_mm, _roller_bases, [], 1.5, _roller_dirs)
	_fill_mm(_jump_lips_mm, jump_lip_xfs, [], 3.0)
	_fill_mm(_jump_beacons_mm, jump_beacon_xfs, [], 1.5)
	_fill_mm(_loop_clamps_mm, loop_xfs, loop_cols, 2.5)
	_fill_mm(_fence_posts_mm, fence_post_xfs, [], 2.0)

	if _quality_profile != null and _quality_profile.env_detail_level <= 0 and _foam_mm != null:
		_foam_mm.visible = false

	_rebuild_merged_track_meshes()
	_rebuild_merged_fence_mesh()


func _rebuild_merged_track_meshes() -> void:
	if _merged_surface_insts.is_empty() or _materials == null:
		return
	var kind_count: int = _merged_surface_insts.size()
	if _merged_surface_dirty.size() < kind_count:
		_merged_surface_dirty.resize(kind_count)
		_mark_all_merged_dirty()

	var any_dirty: bool = false
	for k in range(kind_count):
		if _merged_surface_dirty[k] != 0:
			any_dirty = true
			break
	if not any_dirty:
		return

	var per_kind_arrays: Array = []
	for _k in range(kind_count):
		var a_list: Array[Array] = []
		per_kind_arrays.append(a_list)

	for rec in _chunk_records:
		var br := rec.build_result
		if br == null:
			continue
		var kinds: PackedInt32Array = br.surface_kinds
		var arrs: Array[Array] = br.surface_arrays
		var n_surfs: int = mini(kinds.size(), arrs.size())
		for s_idx in range(n_surfs):
			var k: int = kinds[s_idx]
			if k >= 0 and k < kind_count and _merged_surface_dirty[k] != 0:
				(per_kind_arrays[k] as Array[Array]).append(arrs[s_idx])

	for k in range(kind_count):
		if _merged_surface_dirty[k] == 0:
			continue
		_merged_surface_dirty[k] = 0
		var s_inst := _merged_surface_insts[k]
		if s_inst == null:
			continue
		var mat: Material = _material_for_surface_kind(k)
		var reuse := s_inst.mesh as ArrayMesh
		var merged := _build_merged_mesh_from_arrays(per_kind_arrays[k] as Array[Array], mat, reuse)
		s_inst.mesh = merged
		s_inst.material_override = mat
		s_inst.visible = merged != null


func _rebuild_merged_fence_mesh() -> void:
	if _merged_fence_inst == null or _materials == null:
		return
	if not _prevent_fall_off_track:
		if _merged_fence_dirty:
			_merged_fence_dirty = false
			if _merged_fence_inst.mesh is ArrayMesh:
				(_merged_fence_inst.mesh as ArrayMesh).clear_surfaces()
			_merged_fence_inst.visible = false
		return
	if not _merged_fence_dirty:
		return
	_merged_fence_dirty = false

	var f_arrays: Array[Array] = []
	for rec in _chunk_records:
		if rec.fence_result != null and not rec.fence_result.mesh_arrays.is_empty():
			f_arrays.append(rec.fence_result.mesh_arrays)
	var mat: Material = _materials.safety_barrier_opaque_mat if _fence_opaque_mode else _materials.safety_barrier_mat
	var reuse := _merged_fence_inst.mesh as ArrayMesh
	var merged := _build_merged_mesh_from_arrays(f_arrays, mat, reuse)
	_merged_fence_inst.mesh = merged
	_merged_fence_inst.visible = merged != null


static func _build_merged_mesh_from_arrays(
	src_arrays: Array[Array],
	mat: Material,
	reuse_mesh: ArrayMesh = null
) -> ArrayMesh:
	var total_v: int = 0
	var total_i: int = 0
	for arr in src_arrays:
		if arr.is_empty():
			continue
		var s_verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var s_indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if s_verts.is_empty() or s_indices.is_empty():
			continue
		total_v += s_verts.size()
		total_i += s_indices.size()

	if total_v == 0 or total_i == 0:
		if reuse_mesh != null:
			reuse_mesh.clear_surfaces()
		return null

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	indices.resize(total_i)

	var v_offset: int = 0
	var i_offset: int = 0
	for arr in src_arrays:
		if arr.is_empty():
			continue
		var s_verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var s_indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		if s_verts.is_empty() or s_indices.is_empty():
			continue
		verts.append_array(s_verts)
		normals.append_array(arr[Mesh.ARRAY_NORMAL])
		uvs.append_array(arr[Mesh.ARRAY_TEX_UV])
		colors.append_array(arr[Mesh.ARRAY_COLOR])
		var idx_count: int = s_indices.size()
		for j in range(idx_count):
			indices[i_offset + j] = s_indices[j] + v_offset
		v_offset += s_verts.size()
		i_offset += idx_count

	var out_arr: Array = []
	out_arr.resize(Mesh.ARRAY_MAX)
	out_arr[Mesh.ARRAY_VERTEX] = verts
	out_arr[Mesh.ARRAY_NORMAL] = normals
	out_arr[Mesh.ARRAY_TEX_UV] = uvs
	out_arr[Mesh.ARRAY_COLOR] = colors
	out_arr[Mesh.ARRAY_INDEX] = indices
	var out_mesh: ArrayMesh = reuse_mesh if reuse_mesh != null else ArrayMesh.new()
	out_mesh.clear_surfaces()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arr)
	if mat != null:
		out_mesh.surface_set_material(0, mat)
	return out_mesh


func _fill_mm(
	inst: MultiMeshInstance3D,
	xforms: Array[Transform3D],
	cols: Array[Color],
	pad_radius: float = 3.0,
	custom_floats: PackedFloat32Array = PackedFloat32Array()
) -> void:
	if inst == null or inst.multimesh == null:
		return
	var mm := inst.multimesh
	var count: int = xforms.size()
	# High-water-mark capacity avoids GPU SSBO reallocation stalls during endless chunk streaming.
	if count > mm.instance_count:
		var next_cap: int = maxi(count, mm.instance_count + maxi(8, mm.instance_count >> 1))
		mm.instance_count = next_cap
	mm.visible_instance_count = count
	inst.visible = count > 0
	if count == 0:
		inst.custom_aabb = EMPTY_PROP_AABB
		return
	var has_cols: bool = mm.use_colors and cols.size() == count
	var has_custom: bool = mm.use_custom_data and custom_floats.size() == count
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	for i in range(count):
		var xf: Transform3D = xforms[i]
		mm.set_instance_transform(i, xf)
		if has_cols:
			mm.set_instance_color(i, cols[i])
		if has_custom:
			mm.set_instance_custom_data(i, Color(custom_floats[i], 0.0, 0.0, 0.0))
		var b: Basis = xf.basis
		var ex: float = (absf(b.x.x) + absf(b.y.x) + absf(b.z.x)) * 0.55 + pad_radius
		var ey: float = (absf(b.x.y) + absf(b.y.y) + absf(b.z.y)) * 0.55 + pad_radius
		var ez: float = (absf(b.x.z) + absf(b.y.z) + absf(b.z.z)) * 0.55 + pad_radius
		var o: Vector3 = xf.origin
		min_v.x = minf(min_v.x, o.x - ex)
		min_v.y = minf(min_v.y, o.y - ey)
		min_v.z = minf(min_v.z, o.z - ez)
		max_v.x = maxf(max_v.x, o.x + ex)
		max_v.y = maxf(max_v.y, o.y + ey)
		max_v.z = maxf(max_v.z, o.z + ez)
	inst.custom_aabb = AABB(min_v, max_v - min_v)
