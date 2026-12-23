class_name TrackChunkRenderer extends Node3D
## Streams TrackChunkSliceData into per-chunk pooled ArrayMesh nodes for true
## frustum culling and single-chunk GPU uploads, and incrementally manages
## prop instances inside high-water-mark global MultiMeshInstance3Ds.

const MIN_KEEP_CHUNKS: int = 3
const GLOBAL_LANDMARK_CHUNK_ID: int = -1
const SPUR_CHUNK_ID_OFFSET: int = 1_000_000
const EMPTY_PROP_AABB: AABB = AABB(Vector3.ZERO, Vector3.ONE)


class _ChunkRecord extends RefCounted:
	var chunk_id: int = 0
	var s_start: float = 0.0
	var s_end: float = 0.0
	var slice: SimTypes.TrackChunkSliceData = null
	var course: SimTypes.TrackCourseData = null
	var track_inst: MeshInstance3D = null
	var surface_kinds: PackedInt32Array = PackedInt32Array()
	var fence_inst: MeshInstance3D = null
	var fence_built: bool = false
	var fence_built_opaque: bool = false


class _PropLayer extends RefCounted:
	var inst: MultiMeshInstance3D = null
	var mm: MultiMesh = null
	var use_colors: bool = false
	var use_custom_data: bool = false
	var pad_radius: float = 3.0
	var initial_cap: int = 16
	var allowed: bool = true

	var active_count: int = 0
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	var customs: PackedFloat32Array = PackedFloat32Array()
	var slot_chunk_ids: PackedInt32Array = PackedInt32Array()
	var slot_local_idx: PackedInt32Array = PackedInt32Array()
	var chunk_slots: Dictionary = {}
	var has_bounds: bool = false
	var bounds_min: Vector3 = Vector3(INF, INF, INF)
	var bounds_max: Vector3 = Vector3(-INF, -INF, -INF)

	func setup(
		node: MultiMeshInstance3D,
		p_use_colors: bool,
		p_use_custom_data: bool,
		p_pad_radius: float,
		p_initial_cap: int
	) -> void:
		inst = node
		mm = node.multimesh if node != null else null
		use_colors = p_use_colors
		use_custom_data = p_use_custom_data
		pad_radius = p_pad_radius
		initial_cap = maxi(1, p_initial_cap)

	func set_allowed(p_allowed: bool) -> void:
		allowed = p_allowed
		sync_visibility()

	func sync_visibility() -> void:
		if inst == null:
			return
		inst.visible = allowed and active_count > 0

	func clear() -> void:
		active_count = 0
		xforms.clear()
		cols.clear()
		customs.resize(0)
		slot_chunk_ids.resize(0)
		slot_local_idx.resize(0)
		chunk_slots.clear()
		has_bounds = false
		bounds_min = Vector3(INF, INF, INF)
		bounds_max = Vector3(-INF, -INF, -INF)
		if mm != null:
			mm.visible_instance_count = 0
		if inst != null:
			inst.custom_aabb = EMPTY_PROP_AABB
			inst.visible = false

	func add_instances(
		chunk_id: int,
		new_xfs: Array[Transform3D],
		new_cols: Array[Color] = [],
		new_customs: PackedFloat32Array = PackedFloat32Array()
	) -> void:
		if mm == null or inst == null:
			return
		var n: int = new_xfs.size()
		if n == 0:
			return

		var prev_count: int = active_count
		var needed: int = prev_count + n
		_ensure_capacity(needed, prev_count)

		var has_new_cols: bool = use_colors and new_cols.size() == n
		var has_new_customs: bool = use_custom_data and new_customs.size() == n

		var owned: PackedInt32Array = chunk_slots.get(chunk_id, PackedInt32Array())
		var owned_base: int = owned.size()
		owned.resize(owned_base + n)

		xforms.resize(needed)
		if use_colors:
			cols.resize(needed)
		if use_custom_data:
			customs.resize(needed)
		slot_chunk_ids.resize(needed)
		slot_local_idx.resize(needed)

		for i in range(n):
			var slot: int = prev_count + i
			var xf: Transform3D = new_xfs[i]
			xforms[slot] = xf
			slot_chunk_ids[slot] = chunk_id
			slot_local_idx[slot] = owned_base + i
			owned[owned_base + i] = slot
			mm.set_instance_transform(slot, xf)

			if use_colors:
				var c: Color = new_cols[i] if has_new_cols else Color.WHITE
				cols[slot] = c
				mm.set_instance_color(slot, c)
			if use_custom_data:
				var cv: float = new_customs[i] if has_new_customs else 0.0
				customs[slot] = cv
				mm.set_instance_custom_data(slot, Color(cv, 0.0, 0.0, 0.0))

			_expand_bounds(xf)

		chunk_slots[chunk_id] = owned
		active_count = needed
		mm.visible_instance_count = active_count
		inst.custom_aabb = AABB(bounds_min, bounds_max - bounds_min)
		sync_visibility()

	func remove_chunk(chunk_id: int) -> bool:
		if mm == null or inst == null or not chunk_slots.has(chunk_id):
			return false
		var doomed: PackedInt32Array = chunk_slots[chunk_id]
		chunk_slots.erase(chunk_id)
		var d_count: int = doomed.size()
		if d_count == 0:
			return false

		for di in range(d_count):
			var slot: int = doomed[di]
			if slot < 0 or slot >= active_count:
				continue
			if slot_chunk_ids[slot] != chunk_id:
				continue

			while active_count > 0 and slot_chunk_ids[active_count - 1] == chunk_id:
				active_count -= 1
			if slot >= active_count:
				continue

			var last_slot: int = active_count - 1
			active_count -= 1

			var moved_cid: int = slot_chunk_ids[last_slot]
			var moved_local: int = slot_local_idx[last_slot]
			var moved_xf: Transform3D = xforms[last_slot]

			xforms[slot] = moved_xf
			slot_chunk_ids[slot] = moved_cid
			slot_local_idx[slot] = moved_local
			mm.set_instance_transform(slot, moved_xf)

			if use_colors:
				var moved_col: Color = cols[last_slot]
				cols[slot] = moved_col
				mm.set_instance_color(slot, moved_col)
			if use_custom_data:
				var moved_cust: float = customs[last_slot]
				customs[slot] = moved_cust
				mm.set_instance_custom_data(slot, Color(moved_cust, 0.0, 0.0, 0.0))

			if chunk_slots.has(moved_cid):
				var moved_arr: PackedInt32Array = chunk_slots[moved_cid]
				if moved_local >= 0 and moved_local < moved_arr.size():
					moved_arr[moved_local] = slot
					chunk_slots[moved_cid] = moved_arr

		while active_count > 0 and slot_chunk_ids[active_count - 1] == chunk_id:
			active_count -= 1

		xforms.resize(active_count)
		if use_colors:
			cols.resize(active_count)
		if use_custom_data:
			customs.resize(active_count)
		slot_chunk_ids.resize(active_count)
		slot_local_idx.resize(active_count)
		mm.visible_instance_count = active_count
		_recompute_bounds()
		sync_visibility()
		return true

	func _ensure_capacity(needed: int, existing_count: int) -> void:
		if needed <= mm.instance_count:
			return
		var prev_cap: int = mm.instance_count
		var next_cap: int = maxi(needed, maxi(initial_cap, prev_cap + maxi(8, prev_cap >> 1)))
		mm.instance_count = next_cap
		# Resizing MultiMesh.instance_count resets the GPU buffer in Godot 4; restore live slots once.
		for i in range(existing_count):
			mm.set_instance_transform(i, xforms[i])
			if use_colors:
				mm.set_instance_color(i, cols[i])
			if use_custom_data:
				mm.set_instance_custom_data(i, Color(customs[i], 0.0, 0.0, 0.0))

	func _expand_bounds(xf: Transform3D) -> void:
		var b: Basis = xf.basis
		var ex: float = (absf(b.x.x) + absf(b.y.x) + absf(b.z.x)) * 0.55 + pad_radius
		var ey: float = (absf(b.x.y) + absf(b.y.y) + absf(b.z.y)) * 0.55 + pad_radius
		var ez: float = (absf(b.x.z) + absf(b.y.z) + absf(b.z.z)) * 0.55 + pad_radius
		var o: Vector3 = xf.origin
		if not has_bounds:
			has_bounds = true
			bounds_min = Vector3(o.x - ex, o.y - ey, o.z - ez)
			bounds_max = Vector3(o.x + ex, o.y + ey, o.z + ez)
		else:
			bounds_min.x = minf(bounds_min.x, o.x - ex)
			bounds_min.y = minf(bounds_min.y, o.y - ey)
			bounds_min.z = minf(bounds_min.z, o.z - ez)
			bounds_max.x = maxf(bounds_max.x, o.x + ex)
			bounds_max.y = maxf(bounds_max.y, o.y + ey)
			bounds_max.z = maxf(bounds_max.z, o.z + ez)

	func _recompute_bounds() -> void:
		has_bounds = false
		if active_count == 0:
			bounds_min = Vector3(INF, INF, INF)
			bounds_max = Vector3(-INF, -INF, -INF)
			inst.custom_aabb = EMPTY_PROP_AABB
			return
		for i in range(active_count):
			_expand_bounds(xforms[i])
		inst.custom_aabb = AABB(bounds_min, bounds_max - bounds_min)


var _materials: TrackMaterials = null
var _course: SimTypes.TrackCourseData = null
var _rail_height: float = 0.87
var _elapsed: float = 0.0
var _cached_prop_hw: float = -1.0
var _quality_profile: RenderQualityProfile = null
var _desired_clear_track: bool = true
var _prevent_fall_off_track: bool = true
var _fence_opaque_mode: bool = false

var _chunk_records: Array[_ChunkRecord] = []
var _chunk_ids_map: Dictionary = {}
var _pending_chunk_slices: Array[SimTypes.TrackChunkSliceData] = []
var _pending_chunk_ids: Dictionary = {}

var _chunks_root: Node3D = null
var _track_inst_pool: Array[MeshInstance3D] = []
var _fence_inst_pool: Array[MeshInstance3D] = []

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

var _pylons_layer: _PropLayer = null
var _piers_layer: _PropLayer = null
var _foam_layer: _PropLayer = null
var _boosters_layer: _PropLayer = null
var _booster_pads_layer: _PropLayer = null
var _booster_rollers_layer: _PropLayer = null
var _jump_lips_layer: _PropLayer = null
var _jump_beacons_layer: _PropLayer = null
var _loop_clamps_layer: _PropLayer = null
var _fence_posts_layer: _PropLayer = null
var _all_layers: Array[_PropLayer] = []

var _gantry_inst: MeshInstance3D = null
var _banner_inst: MeshInstance3D = null
var _start_lamps_mm: MultiMeshInstance3D = null
var _buoys_mm: MultiMeshInstance3D = null


func _init() -> void:
	name = "TrackChunkRenderer"


func get_materials() -> TrackMaterials:
	return _materials


func get_active_chunk_count() -> int:
	return _chunk_records.size()


func get_chunk_fence_mesh_instance(index: int = 0) -> MeshInstance3D:
	if index < 0 or index >= _chunk_records.size():
		return null
	return _chunk_records[index].fence_inst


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
	var shadows_on: bool = profile != null and profile.shadows_enabled
	if _gantry_inst != null:
		_gantry_inst.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if shadows_on
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
	if _foam_layer != null:
		var allow_foam: bool = profile == null or profile.env_detail_level >= 1
		_foam_layer.set_allowed(allow_foam)
	if _materials != null:
		_sync_track_transparency_for_profile()
		_refresh_chunk_surface_materials()
	var want_opaque: bool = profile != null and profile.force_opaque_track
	if want_opaque != _fence_opaque_mode:
		_fence_opaque_mode = want_opaque
		if _prevent_fall_off_track:
			for rec in _chunk_records:
				_ensure_chunk_fence(rec)


func setup_course(
	course: SimTypes.TrackCourseData,
	physics_config: SceneTypes.PhysicsConfigData = null,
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
	var clear_track: bool = true
	_rail_height = 0.87

	if physics_config != null:
		track_hex = physics_config.visual_track_color if not physics_config.visual_track_color.is_empty() else TrackMaterials.DEFAULT_TRACK_HEX
		clear_track = physics_config.clear_track
		_rail_height = clampf(physics_config.rail_height, 0.25, 1.0)

	_desired_clear_track = clear_track
	_prevent_fall_off_track = physics_config.prevent_fall_off_track if physics_config != null else true
	_fence_opaque_mode = _quality_profile != null and _quality_profile.force_opaque_track

	if _materials == null:
		_materials = TrackMaterials.new(lanes, track_hex, clear_track)
	else:
		_materials.set_clear_track(clear_track)
	_materials.apply_visuals(physics_config, lighting_mode, lanes)
	_sync_track_transparency_for_profile()

	_ensure_scene_nodes(course)
	_build_landmarks(course)

	# Each spatial chunk owns a pooled MeshInstance3D so Godot frustum-culls
	# off-screen track segments and streams single chunks with zero merge stalls.
	var chunks: Array[SimTypes.TrackChunkSliceData] = TrackGeometry.get_chunks(course)
	if chunks.is_empty():
		chunks = TrackGeometry.build_course_chunks(course)
		TrackGeometry.set_chunks(course, chunks)

	for slice in chunks:
		_add_chunk_internal(course, slice)

	# Render the attached finale spur ramp/branch so cars visibly drive from the circuit to the finale pad.
	if course.finale_spur != null and not course.finale_spur.samples.is_empty():
		var spur: SimTypes.TrackCourseData = course.finale_spur
		var spur_chunks: Array[SimTypes.TrackChunkSliceData] = TrackGeometry.get_chunks(spur)
		if spur_chunks.is_empty():
			spur_chunks = TrackGeometry.build_course_chunks(spur)
			TrackGeometry.set_chunks(spur, spur_chunks)
		for spur_slice in spur_chunks:
			_add_chunk_internal(spur, spur_slice, SPUR_CHUNK_ID_OFFSET + spur_slice.id)

	set_start_countdown_state(0, false)
	apply_quality_profile(_quality_profile)


func sync_with_course(course: SimTypes.TrackCourseData, max_builds_per_call: int = -1) -> void:
	if course == null or _materials == null:
		return
	_course = course
	var chunks: Array[SimTypes.TrackChunkSliceData] = TrackGeometry.get_chunks(course)
	var wanted_ids: Dictionary = {}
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
		if wanted_ids.has(rec.chunk_id) or rec.chunk_id >= SPUR_CHUNK_ID_OFFSET:
			_chunk_records[keep_idx] = rec
			keep_idx += 1
		else:
			_release_chunk_record(rec)
			_chunk_ids_map.erase(rec.chunk_id)

	if keep_idx < _chunk_records.size():
		_chunk_records.resize(keep_idx)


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


func append_chunk(course: SimTypes.TrackCourseData, slice: SimTypes.TrackChunkSliceData) -> void:
	if course == null or slice == null or _materials == null:
		return
	if _chunk_ids_map.has(slice.id):
		return
	_add_chunk_internal(course, slice)


func prune_behind(min_s: float) -> void:
	while _chunk_records.size() > MIN_KEEP_CHUNKS and _chunk_records[0].s_end < min_s:
		var old := _chunk_records[0]
		_chunk_records.remove_at(0)
		_chunk_ids_map.erase(old.chunk_id)
		_release_chunk_record(old)


func prune_chunk_ids(ids: PackedInt32Array) -> void:
	if ids.is_empty():
		return
	var drop_set: Dictionary = {}
	for cid in ids:
		drop_set[cid] = true

	var keep_idx: int = 0
	for i in range(_chunk_records.size()):
		var rec := _chunk_records[i]
		if drop_set.has(rec.chunk_id):
			_release_chunk_record(rec)
			_chunk_ids_map.erase(rec.chunk_id)
		else:
			_chunk_records[keep_idx] = rec
			keep_idx += 1

	if keep_idx < _chunk_records.size():
		_chunk_records.resize(keep_idx)


func apply_visuals(physics_config: SceneTypes.PhysicsConfigData, lighting_mode: String = "day") -> void:
	if _materials == null:
		return
	var next_prevent_fall: bool = _prevent_fall_off_track
	if physics_config != null:
		_desired_clear_track = physics_config.clear_track
		next_prevent_fall = physics_config.prevent_fall_off_track
	var lanes: int = _course.track_lanes if (_course != null and _course.track_lanes > 0) else -1
	_materials.apply_visuals(physics_config, lighting_mode, lanes)
	_sync_track_transparency_for_profile()
	_refresh_chunk_surface_materials()
	if next_prevent_fall != _prevent_fall_off_track:
		_prevent_fall_off_track = next_prevent_fall
		if _prevent_fall_off_track:
			for rec in _chunk_records:
				_ensure_chunk_fence(rec)
		else:
			if _fence_posts_layer != null:
				_fence_posts_layer.clear()
			for rec in _chunk_records:
				_release_fence_inst(rec)


func _sync_track_transparency_for_profile() -> void:
	if _materials == null:
		return
	if _quality_profile != null and _quality_profile.force_opaque_track:
		_materials.set_clear_track(false)
	else:
		_materials.set_clear_track(_desired_clear_track)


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
	if dt > 0.0:
		_drain_pending_chunk_budget(1)
	var safe_dt: float = maxf(0.0, dt)
	_elapsed += safe_dt
	_materials.set_booster_sim_scale(sim_scale)
	_materials.update_animated(_elapsed)


func _clear_course_chunks() -> void:
	for rec in _chunk_records:
		_release_track_inst(rec)
		_release_fence_inst(rec)
	_chunk_records.clear()
	_chunk_ids_map.clear()
	_pending_chunk_slices.clear()
	_pending_chunk_ids.clear()
	for layer in _all_layers:
		layer.clear()
	_elapsed = 0.0


func _hide_all_persistent_nodes() -> void:
	if _gantry_inst != null:
		_gantry_inst.visible = false
	if _banner_inst != null:
		_banner_inst.visible = false
	for inst in _track_inst_pool:
		inst.visible = false
	for inst in _fence_inst_pool:
		inst.visible = false
	for layer in _all_layers:
		layer.clear()
	for inst in [_start_lamps_mm, _buoys_mm]:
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
	_track_inst_pool.clear()
	_fence_inst_pool.clear()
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
	_pylons_layer = null
	_piers_layer = null
	_foam_layer = null
	_boosters_layer = null
	_booster_pads_layer = null
	_booster_rollers_layer = null
	_jump_lips_layer = null
	_jump_beacons_layer = null
	_loop_clamps_layer = null
	_fence_posts_layer = null
	_all_layers.clear()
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

		_pylons_layer = _make_prop_layer(_pylons_mm, true, false, 3.5, 192)
		_piers_layer = _make_prop_layer(_piers_mm, true, false, 2.0, 48)
		_foam_layer = _make_prop_layer(_foam_mm, false, false, 2.0, 48)
		_boosters_layer = _make_prop_layer(_boosters_mm, false, false, 4.5, 16)
		_booster_pads_layer = _make_prop_layer(_booster_pads_mm, false, false, 3.5, 16)
		_booster_rollers_layer = _make_prop_layer(_booster_rollers_mm, false, true, 1.5, 32)
		_jump_lips_layer = _make_prop_layer(_jump_lips_mm, false, false, 3.0, 16)
		_jump_beacons_layer = _make_prop_layer(_jump_beacons_mm, false, false, 1.5, 32)
		_loop_clamps_layer = _make_prop_layer(_loop_clamps_mm, true, false, 2.5, 64)
		_fence_posts_layer = _make_prop_layer(_fence_posts_mm, false, false, 2.0, 256)
		_all_layers = [
			_pylons_layer,
			_piers_layer,
			_foam_layer,
			_boosters_layer,
			_booster_pads_layer,
			_booster_rollers_layer,
			_jump_lips_layer,
			_jump_beacons_layer,
			_loop_clamps_layer,
			_fence_posts_layer,
		]

		_gantry_inst = MeshInstance3D.new()
		_gantry_inst.name = "GateGantries"
		_gantry_inst.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if (_quality_profile != null and _quality_profile.shadows_enabled)
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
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


func _make_prop_layer(
	node: MultiMeshInstance3D,
	use_colors: bool,
	use_custom_data: bool,
	pad_radius: float,
	initial_cap: int
) -> _PropLayer:
	var layer := _PropLayer.new()
	layer.setup(node, use_colors, use_custom_data, pad_radius, initial_cap)
	return layer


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
	_fill_static_mm(_start_lamps_mm, lamp_xforms, [])

	var buoy_xforms: Array[Transform3D] = lm["buoy_xforms"]
	if _buoys_mm.multimesh.mesh == null:
		_buoys_mm.multimesh.mesh = lm["buoy_mesh"] as ArrayMesh
	_fill_static_mm(_buoys_mm, buoy_xforms, [])

	var buoy_foam_xforms: Array[Transform3D] = lm["buoy_foam_xforms"]
	if _foam_layer != null:
		_foam_layer.remove_chunk(GLOBAL_LANDMARK_CHUNK_ID)
		if not buoy_foam_xforms.is_empty():
			_foam_layer.add_instances(GLOBAL_LANDMARK_CHUNK_ID, buoy_foam_xforms)


func _acquire_pooled_mesh_inst(pool: Array[MeshInstance3D], prefix: String) -> MeshInstance3D:
	if not pool.is_empty():
		return pool.pop_back()
	var inst := MeshInstance3D.new()
	inst.name = "%s_%d" % [prefix, _chunks_root.get_child_count()]
	inst.mesh = ArrayMesh.new()
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visible = false
	_chunks_root.add_child(inst)
	return inst


func _release_track_inst(rec: _ChunkRecord) -> void:
	if rec == null or rec.track_inst == null:
		return
	var inst := rec.track_inst
	rec.track_inst = null
	inst.visible = false
	_track_inst_pool.append(inst)


func _release_fence_inst(rec: _ChunkRecord) -> void:
	if rec == null or rec.fence_inst == null:
		return
	var inst := rec.fence_inst
	rec.fence_inst = null
	rec.fence_built = false
	inst.visible = false
	_fence_inst_pool.append(inst)


func _upload_chunk_track_mesh(rec: _ChunkRecord, built: TrackMeshBuilder.ChunkBuildResult) -> void:
	var kinds: PackedInt32Array = built.surface_kinds
	var arrs: Array[Array] = built.surface_arrays
	var n_surfs: int = mini(kinds.size(), arrs.size())
	var valid_kinds := PackedInt32Array()

	var inst: MeshInstance3D = rec.track_inst
	if n_surfs == 0:
		if inst != null:
			_release_track_inst(rec)
		rec.surface_kinds = valid_kinds
		return

	if inst == null:
		inst = _acquire_pooled_mesh_inst(_track_inst_pool, "TrackChunk")
		rec.track_inst = inst

	var mesh := inst.mesh as ArrayMesh
	if mesh == null:
		mesh = ArrayMesh.new()
		inst.mesh = mesh
	mesh.clear_surfaces()

	var surf_idx: int = 0
	for i in range(n_surfs):
		var arr: Array = arrs[i]
		if arr.is_empty():
			continue
		var kind: int = kinds[i]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(surf_idx, _material_for_surface_kind(kind))
		valid_kinds.append(kind)
		surf_idx += 1

	rec.surface_kinds = valid_kinds
	inst.visible = surf_idx > 0
	if surf_idx == 0:
		_release_track_inst(rec)


func _upload_chunk_fence_mesh(rec: _ChunkRecord, fence_res: TrackMeshBuilder.SafetyBarrierBuildResult) -> void:
	if fence_res == null or fence_res.mesh_arrays.is_empty():
		if rec.fence_inst != null:
			var empty_inst := rec.fence_inst
			rec.fence_inst = null
			empty_inst.visible = false
			_fence_inst_pool.append(empty_inst)
		return

	var inst: MeshInstance3D = rec.fence_inst
	if inst == null:
		inst = _acquire_pooled_mesh_inst(_fence_inst_pool, "FenceChunk")
		rec.fence_inst = inst

	var mesh := inst.mesh as ArrayMesh
	if mesh == null:
		mesh = ArrayMesh.new()
		inst.mesh = mesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fence_res.mesh_arrays)
	var mat: Material = _materials.safety_barrier_opaque_mat if _fence_opaque_mode else _materials.safety_barrier_mat
	mesh.surface_set_material(0, mat)
	inst.visible = true


func _add_chunk_internal(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	chunk_id_override: int = -1
) -> void:
	var cid: int = chunk_id_override if chunk_id_override >= 0 else slice.id
	var is_spur_chunk: bool = course != _course and _course != null and _course.is_closed_loop
	var parent_circuit: SimTypes.TrackCourseData = _course if is_spur_chunk else null
	var cutout_spur: SimTypes.TrackCourseData = (
		course.finale_spur
		if (not is_spur_chunk and course != null and course.is_closed_loop and course.finale_spur != null and not course.finale_spur.samples.is_empty())
		else null
	)
	var built: TrackMeshBuilder.ChunkBuildResult = TrackMeshBuilder.build_chunk_mesh(
		course, slice, _materials, _rail_height, false, parent_circuit, cutout_spur
	)

	var rec := _ChunkRecord.new()
	rec.chunk_id = cid
	rec.s_start = slice.s_start
	rec.s_end = slice.s_end
	rec.slice = slice
	rec.course = course
	_chunk_records.append(rec)
	_chunk_ids_map[cid] = rec

	_upload_chunk_track_mesh(rec, built)
	if rec.track_inst != null:
		rec.track_inst.position = Vector3(0.0, -0.008 if is_spur_chunk else 0.0, 0.0)
	_add_chunk_props(cid, built)
	built.surface_arrays.clear()

	if _prevent_fall_off_track:
		_ensure_chunk_fence(rec)


func _add_chunk_props(chunk_id: int, built: TrackMeshBuilder.ChunkBuildResult) -> void:
	if built == null:
		return
	if _pylons_layer != null:
		_pylons_layer.add_instances(chunk_id, built.pylon_transforms, built.pylon_colors)
	if _piers_layer != null:
		_piers_layer.add_instances(chunk_id, built.pier_transforms, built.pier_colors)
	if _foam_layer != null:
		_foam_layer.add_instances(chunk_id, built.foam_transforms)
	if _boosters_layer != null:
		_boosters_layer.add_instances(chunk_id, built.booster_transforms)
	if _booster_pads_layer != null:
		_booster_pads_layer.add_instances(chunk_id, built.booster_pad_transforms)
	if _booster_rollers_layer != null:
		_booster_rollers_layer.add_instances(chunk_id, built.roller_base_transforms, [], built.roller_spin_dirs)
	if _jump_lips_layer != null:
		_jump_lips_layer.add_instances(chunk_id, built.jump_lip_transforms)
	if _jump_beacons_layer != null:
		_jump_beacons_layer.add_instances(chunk_id, built.jump_beacon_transforms)
	if _loop_clamps_layer != null:
		_loop_clamps_layer.add_instances(chunk_id, built.loop_clamp_transforms, built.loop_clamp_colors)


func _ensure_chunk_fence(rec: _ChunkRecord) -> void:
	var src_course: SimTypes.TrackCourseData = rec.course if (rec != null and rec.course != null) else _course
	if rec == null or src_course == null or rec.slice == null or _chunks_root == null:
		return
	if rec.fence_built and rec.fence_built_opaque == _fence_opaque_mode:
		return
	var is_spur_chunk: bool = src_course != _course and _course != null and _course.is_closed_loop
	var parent_circuit: SimTypes.TrackCourseData = _course if is_spur_chunk else null
	var cutout_spur: SimTypes.TrackCourseData = (
		src_course.finale_spur
		if (not is_spur_chunk and src_course.is_closed_loop and src_course.finale_spur != null and not src_course.finale_spur.samples.is_empty())
		else null
	)
	var fence_res: TrackMeshBuilder.SafetyBarrierBuildResult = TrackMeshBuilder.build_safety_barrier_chunk(
		src_course, rec.slice, _materials, _rail_height, _fence_opaque_mode, false, parent_circuit, cutout_spur
	)
	rec.fence_built = true
	rec.fence_built_opaque = _fence_opaque_mode
	_upload_chunk_fence_mesh(rec, fence_res)
	if _fence_posts_layer != null:
		_fence_posts_layer.remove_chunk(rec.chunk_id)
		_fence_posts_layer.add_instances(rec.chunk_id, fence_res.post_transforms)
	fence_res.mesh_arrays.clear()


func _release_chunk_record(rec: _ChunkRecord) -> void:
	if rec == null:
		return
	var cid: int = rec.chunk_id
	_release_track_inst(rec)
	_release_fence_inst(rec)
	for layer in _all_layers:
		layer.remove_chunk(cid)


func _refresh_chunk_surface_materials() -> void:
	if _materials == null:
		return
	for rec in _chunk_records:
		if rec.track_inst == null:
			continue
		var mesh := rec.track_inst.mesh as ArrayMesh
		if mesh == null:
			continue
		var n_surfs: int = mini(mesh.get_surface_count(), rec.surface_kinds.size())
		for s_idx in range(n_surfs):
			mesh.surface_set_material(s_idx, _material_for_surface_kind(rec.surface_kinds[s_idx]))


func _material_for_surface_kind(kind: int) -> Material:
	if kind == TrackMeshBuilder.SURFACE_REGULAR_FLOOR:
		return _materials.track_mat
	if kind == TrackMeshBuilder.SURFACE_LOOP_FLOOR:
		return _materials.loop_floor_mat
	if kind == TrackMeshBuilder.SURFACE_REGULAR_RAILS:
		return _materials.rail_mat
	if kind == TrackMeshBuilder.SURFACE_LOOP_RAILS:
		return _materials.loop_rail_mat
	return _materials.track_mat


func _fill_static_mm(
	inst: MultiMeshInstance3D,
	xforms: Array[Transform3D],
	cols: Array[Color],
	pad_radius: float = 3.0
) -> void:
	if inst == null or inst.multimesh == null:
		return
	var mm := inst.multimesh
	var count: int = xforms.size()
	if count > mm.instance_count:
		mm.instance_count = maxi(count, mm.instance_count + maxi(8, mm.instance_count >> 1))
	mm.visible_instance_count = count
	inst.visible = count > 0
	if count == 0:
		inst.custom_aabb = EMPTY_PROP_AABB
		return
	var has_cols: bool = mm.use_colors and cols.size() == count
	var min_v := Vector3(INF, INF, INF)
	var max_v := Vector3(-INF, -INF, -INF)
	for i in range(count):
		var xf: Transform3D = xforms[i]
		mm.set_instance_transform(i, xf)
		if has_cols:
			mm.set_instance_color(i, cols[i])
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
