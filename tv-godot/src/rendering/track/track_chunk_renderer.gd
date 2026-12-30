class_name TrackChunkRenderer extends Node3D
## Streams TrackChunkSliceData into per-chunk pooled ArrayMesh nodes for true
## frustum culling and single-chunk GPU uploads, and incrementally manages
## provider-declared prop instances inside dynamic MultiMeshInstance3D layers.
## Dispatches all track-type rendering through TrackProviderRegistry.

const MIN_KEEP_CHUNKS: int = 3
const INITIAL_SYNC_CHUNKS: int = 2
const GLOBAL_LANDMARK_CHUNK_ID: int = -1
const SPUR_CHUNK_ID_OFFSET: int = 1_000_000
const EMPTY_PROP_AABB: AABB = AABB(Vector3.ZERO, Vector3.ONE)
const FENCE_POST_LAYER_ID: String = "fence_posts"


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
	var layer_id: String = ""
	var inst: MultiMeshInstance3D = null
	var mm: MultiMesh = null
	var use_colors: bool = false
	var use_custom_data: bool = false
	var pad_radius: float = 3.0
	var initial_cap: int = 16
	var min_env_detail_level: int = 0
	var base_cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var is_static: bool = false
	var allowed: bool = true

	var active_count: int = 0
	var xforms: Array[Transform3D] = []
	var cols: Array[Color] = []
	var customs: Array[Color] = []
	var slot_chunk_ids: PackedInt32Array = PackedInt32Array()
	var slot_local_idx: PackedInt32Array = PackedInt32Array()
	var chunk_slots: Dictionary = {}
	var has_bounds: bool = false
	var bounds_min: Vector3 = Vector3(INF, INF, INF)
	var bounds_max: Vector3 = Vector3(-INF, -INF, -INF)

	func setup(
		node: MultiMeshInstance3D,
		spec: TrackRendererProvider.PropLayerSpec
	) -> void:
		layer_id = spec.layer_id
		inst = node
		mm = node.multimesh if node != null else null
		use_colors = spec.use_colors
		use_custom_data = spec.use_custom_data
		pad_radius = spec.pad_radius
		initial_cap = maxi(1, spec.initial_cap)
		min_env_detail_level = spec.min_env_detail_level
		base_cast_shadow = spec.cast_shadow
		is_static = spec.is_static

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
		customs.clear()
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
		new_customs: Array[Color] = []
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
				var cv: Color = new_customs[i] if has_new_customs else Color.BLACK
				customs[slot] = cv
				mm.set_instance_custom_data(slot, cv)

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
				var moved_cust: Color = customs[last_slot]
				customs[slot] = moved_cust
				mm.set_instance_custom_data(slot, moved_cust)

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
		for i in range(existing_count):
			mm.set_instance_transform(i, xforms[i])
			if use_colors:
				mm.set_instance_color(i, cols[i])
			if use_custom_data:
				mm.set_instance_custom_data(i, customs[i])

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


var _registry: TrackProviderRegistry = TrackProviderRegistry.new()
var _blueprint_registry: LocationBlueprintRegistry = LocationBlueprintRegistry.new()
var _active_provider: TrackRendererProvider = null
var _active_track_type_id: String = ""
var _course: SimTypes.TrackCourseData = null
var _blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var _rail_height_m: float = 0.36
var _elapsed: float = 0.0
var _last_sim_time: float = 0.0
var _cached_prop_hw: float = -1.0
var _cached_open_water: bool = false
var _cached_support_style: String = ""
var _quality_profile: RenderQualityProfile = null
var _prevent_fall_off_track: bool = true
var _fence_opaque_mode: bool = false

var _chunk_records: Array[_ChunkRecord] = []
var _chunk_ids_map: Dictionary = {}
var _pending_chunk_slices: Array[SimTypes.TrackChunkSliceData] = []
var _pending_chunk_ids: Dictionary = {}

var _chunks_root: Node3D = null
var _props_root: Node3D = null
var _track_inst_pool: Array[MeshInstance3D] = []
var _fence_inst_pool: Array[MeshInstance3D] = []

var _prop_layers: Dictionary[String, _PropLayer] = {}
var _all_layers: Array[_PropLayer] = []

var _gantry_inst: MeshInstance3D = null
var _banner_inst: MeshInstance3D = null
var _start_lamps_mm: MultiMeshInstance3D = null


func _init() -> void:
	name = "TrackChunkRenderer"


func get_provider_registry() -> TrackProviderRegistry:
	return _registry


func get_active_provider() -> TrackRendererProvider:
	return _active_provider


func get_materials() -> TrackMaterials:
	if _active_provider is ToyPlasticTrackProvider:
		return (_active_provider as ToyPlasticTrackProvider).get_materials()
	return null


func get_prop_layer_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for k in _prop_layers.keys():
		ids.append(str(k))
	return ids


func has_prop_layer(layer_id: String) -> bool:
	return _prop_layers.has(layer_id)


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
	var shadow_setting := (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if shadows_on
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if _gantry_inst != null:
		_gantry_inst.cast_shadow = shadow_setting
	for layer in _all_layers:
		if layer.inst != null:
			layer.inst.cast_shadow = shadow_setting if layer.base_cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var allow_layer: bool = profile == null or profile.env_detail_level >= layer.min_env_detail_level
		layer.set_allowed(allow_layer)
	for rec in _chunk_records:
		if rec.track_inst != null:
			rec.track_inst.cast_shadow = shadow_setting
	for inst in _track_inst_pool:
		if inst != null:
			inst.cast_shadow = shadow_setting

	var want_opaque: bool = profile != null and profile.force_opaque_track
	var use_pbr: bool = profile != null and (profile.pbr_track_enabled or profile.shadows_enabled)
	if _active_provider != null:
		_active_provider.set_shadow_receiving(use_pbr)
		_active_provider.set_force_opaque(want_opaque)
		_refresh_chunk_surface_materials()
	if want_opaque != _fence_opaque_mode:
		_fence_opaque_mode = want_opaque
		if _prevent_fall_off_track:
			for rec in _chunk_records:
				_ensure_chunk_fence(rec)


func setup_course(
	course: SimTypes.TrackCourseData,
	visuals: SceneTypes.VisualsConfigData = null,
	track_config: Dictionary = {},
	physics_config: SceneTypes.PhysicsConfigData = null,
	lighting_mode: String = "day",
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	build_all_sync: bool = false,
	endcap: FinaleTypes.FinaleEndcapSpec = null
) -> void:
	_clear_course_chunks()
	_course = course
	if course == null:
		_hide_all_persistent_nodes()
		return

	_blueprint = blueprint if blueprint != null else _blueprint_registry.get_blueprint(course.location_id)
	var requested_type: String = _registry.resolve_track_type_id(course.track_type_id)
	var provider_changed: bool = _active_provider == null or requested_type != _active_track_type_id
	if provider_changed:
		if _active_provider != null:
			_active_provider.dispose()
		_active_provider = _registry.create_provider(requested_type)
		_active_track_type_id = _active_provider.get_track_type_id()

	var raw_rail_h: float = float(track_config.get("railHeightMeters", track_config.get("rail_height_meters", course.rail_height_meters)))
	_rail_height_m = clampf(raw_rail_h, SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
	_prevent_fall_off_track = physics_config.prevent_fall_off_track if physics_config != null else true
	_fence_opaque_mode = _quality_profile != null and _quality_profile.force_opaque_track

	_active_provider.set_force_opaque(_fence_opaque_mode)
	_active_provider.setup_materials(course, visuals, track_config, lighting_mode)

	_ensure_scene_nodes(course, provider_changed)
	_build_landmarks(course, endcap)

	var chunks: Array[SimTypes.TrackChunkSliceData] = TrackGeometry.get_chunks(course)
	if chunks.is_empty():
		chunks = TrackGeometry.build_course_chunks(course)
		TrackGeometry.set_chunks(course, chunks)

	var sync_limit: int = chunks.size() if build_all_sync else (3 if chunks.size() <= 4 else INITIAL_SYNC_CHUNKS)
	for ci in range(chunks.size()):
		var slice := chunks[ci]
		if ci < sync_limit:
			_add_chunk_internal(course, slice)
		elif not _pending_chunk_ids.has(slice.id):
			_pending_chunk_slices.append(slice)
			_pending_chunk_ids[slice.id] = true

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
	if course == null or _active_provider == null:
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
	if course == null or not course.is_endless():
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
	if max_builds <= 0 or _pending_chunk_slices.is_empty() or _course == null or _active_provider == null:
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
	if course == null or slice == null or _active_provider == null:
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


func apply_visuals(
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary = {},
	lighting_mode: String = "day",
	physics_config: SceneTypes.PhysicsConfigData = null
) -> void:
	if _active_provider == null:
		return
	var next_prevent_fall: bool = physics_config.prevent_fall_off_track if physics_config != null else _prevent_fall_off_track
	_active_provider.apply_visuals(visuals, track_config, lighting_mode, _course)
	_active_provider.set_force_opaque(_quality_profile != null and _quality_profile.force_opaque_track)
	_refresh_chunk_surface_materials()
	if next_prevent_fall != _prevent_fall_off_track:
		_prevent_fall_off_track = next_prevent_fall
		if _prevent_fall_off_track:
			for rec in _chunk_records:
				_ensure_chunk_fence(rec)
		else:
			if _active_provider.uses_barrier_posts() and _prop_layers.has(FENCE_POST_LAYER_ID):
				_prop_layers[FENCE_POST_LAYER_ID].clear()
			for rec in _chunk_records:
				_release_fence_inst(rec)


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


func notify_barrier_impact(world_pos: Vector3, side_sign: float, intensity: float) -> void:
	if _active_provider != null:
		_active_provider.notify_barrier_impact(world_pos, side_sign, intensity)


func step_barrier_effects(dt: float) -> void:
	if _active_provider != null:
		_active_provider.step_barrier_effects(maxf(0.0, dt))


func update_visuals(dt: float, _sim_scale: float = 1.0, sim_time: float = -1.0) -> void:
	if _active_provider == null:
		return
	if dt > 0.0:
		_drain_pending_chunk_budget(1)
	var safe_dt: float = maxf(0.0, dt)
	_elapsed += safe_dt
	_last_sim_time = sim_time if sim_time >= 0.0 else _elapsed
	_active_provider.update_animated(_elapsed)
	_active_provider.step_barrier_effects(safe_dt)
	_update_sweeper_arms(_last_sim_time)


func compute_sweeper_arm_transform(idx: int, sim_time: float) -> Transform3D:
	var layer: _PropLayer = _prop_layers.get(ToyPlasticTrackProvider.LAYER_SWEEPER_ARMS, null)
	if layer == null or idx < 0 or idx >= layer.active_count or idx >= layer.customs.size():
		return Transform3D.IDENTITY
	var base_xf: Transform3D = layer.xforms[idx]
	var meta: Color = layer.customs[idx]
	var lat: float = SweeperGateHazard.compute_center_lat(meta.r, meta.g, meta.b, sim_time)
	# base_xf.basis.x == -smp.right, so -base_xf.basis.x shifts along +smp.right.
	var shifted_origin: Vector3 = base_xf.origin - base_xf.basis.x * lat
	var arm_basis := Basis(base_xf.basis.x * meta.a, base_xf.basis.y, base_xf.basis.z)
	return Transform3D(arm_basis, shifted_origin)


func _update_sweeper_arms(sim_time: float) -> void:
	var layer: _PropLayer = _prop_layers.get(ToyPlasticTrackProvider.LAYER_SWEEPER_ARMS, null)
	if layer == null or layer.mm == null or layer.active_count <= 0:
		return
	var mm: MultiMesh = layer.mm
	var count: int = mini(layer.active_count, layer.customs.size())
	for i in range(count):
		mm.set_instance_transform(i, compute_sweeper_arm_transform(i, sim_time))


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
	_last_sim_time = 0.0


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
	if _start_lamps_mm != null:
		_start_lamps_mm.visible = false
		if _start_lamps_mm.multimesh != null:
			_start_lamps_mm.multimesh.visible_instance_count = 0


func teardown() -> void:
	_clear_course_chunks()
	_clear_prop_layers()

	for child in get_children():
		remove_child(child)
		if child.is_inside_tree():
			child.queue_free()
		else:
			child.free()

	if _active_provider != null:
		_active_provider.dispose()
		_active_provider = null
	_active_track_type_id = ""
	_chunks_root = null
	_props_root = null
	_track_inst_pool.clear()
	_fence_inst_pool.clear()
	_gantry_inst = null
	_banner_inst = null
	_start_lamps_mm = null
	_course = null
	_blueprint = null
	_cached_prop_hw = -1.0
	_cached_open_water = false


func _clear_prop_layers() -> void:
	if _props_root != null:
		for child in _props_root.get_children():
			_props_root.remove_child(child)
			if child.is_inside_tree():
				child.queue_free()
			else:
				child.free()
	_prop_layers.clear()
	_all_layers.clear()


func _rebuild_prop_layers(course: SimTypes.TrackCourseData) -> void:
	_clear_prop_layers()
	if _active_provider == null or _props_root == null:
		return
	var specs: Array[TrackRendererProvider.PropLayerSpec] = _active_provider.get_prop_layer_specs(course, _blueprint)
	for spec in specs:
		if spec == null or spec.layer_id.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = spec.use_colors
		mm.use_custom_data = spec.use_custom_data
		if spec.mesh != null:
			mm.mesh = spec.mesh
		mm.instance_count = 0

		var inst := MultiMeshInstance3D.new()
		inst.name = spec.node_name if not spec.node_name.is_empty() else spec.layer_id
		inst.multimesh = mm
		if spec.material != null:
			inst.material_override = spec.material
		inst.cast_shadow = spec.cast_shadow
		inst.custom_aabb = EMPTY_PROP_AABB
		inst.visible = false
		_props_root.add_child(inst)

		var layer := _PropLayer.new()
		layer.setup(inst, spec)
		_prop_layers[spec.layer_id] = layer
		_all_layers.append(layer)

	_cached_prop_hw = course.track_half_width
	_cached_open_water = _blueprint != null and _blueprint.has_capability("open-water")
	_cached_support_style = _blueprint.support_style if _blueprint != null else ""


func _ensure_scene_nodes(course: SimTypes.TrackCourseData, provider_changed: bool) -> void:
	var hw: float = course.track_half_width
	var is_open_water: bool = _blueprint != null and _blueprint.has_capability("open-water")
	var support_style: String = _blueprint.support_style if _blueprint != null else ""
	if _chunks_root == null:
		_chunks_root = Node3D.new()
		_chunks_root.name = "Chunks"
		add_child(_chunks_root)

		_props_root = Node3D.new()
		_props_root.name = "PropLayers"
		add_child(_props_root)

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

		var lamp_mm := MultiMesh.new()
		lamp_mm.transform_format = MultiMesh.TRANSFORM_3D
		lamp_mm.use_colors = true
		lamp_mm.instance_count = 0
		_start_lamps_mm = MultiMeshInstance3D.new()
		_start_lamps_mm.name = "StartLamps"
		_start_lamps_mm.multimesh = lamp_mm
		_start_lamps_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_start_lamps_mm.custom_aabb = EMPTY_PROP_AABB
		_start_lamps_mm.visible = false
		add_child(_start_lamps_mm)

		_rebuild_prop_layers(course)
		return

	if provider_changed or absf(hw - _cached_prop_hw) > 1e-4 or is_open_water != _cached_open_water or support_style != _cached_support_style:
		_rebuild_prop_layers(course)


func _build_landmarks(
	course: SimTypes.TrackCourseData,
	endcap: FinaleTypes.FinaleEndcapSpec = null
) -> void:
	var lm: TrackRendererProvider.LandmarkBuildOutput
	if _active_provider is ToyPlasticTrackProvider:
		lm = (_active_provider as ToyPlasticTrackProvider).build_landmarks(course, _blueprint, endcap)
	else:
		lm = _active_provider.build_landmarks(course, _blueprint)

	_gantry_inst.mesh = lm.gantry_mesh
	_gantry_inst.visible = lm.gantry_mesh != null

	if lm.banner_mesh != null:
		_banner_inst.mesh = lm.banner_mesh
		_banner_inst.visible = true
	else:
		_banner_inst.visible = false

	if _start_lamps_mm.multimesh.mesh == null or _active_track_type_id != _course.track_type_id:
		_start_lamps_mm.multimesh.mesh = lm.lamp_mesh
	_fill_static_mm(_start_lamps_mm, lm.lamp_xforms, [])

	for layer in _all_layers:
		layer.remove_chunk(GLOBAL_LANDMARK_CHUNK_ID)
	_apply_prop_batches(GLOBAL_LANDMARK_CHUNK_ID, lm.props_by_layer)


func _apply_prop_batches(
	chunk_id: int,
	props_by_layer: Dictionary[String, TrackRendererProvider.PropBatch]
) -> void:
	for layer_id in props_by_layer.keys():
		if not _prop_layers.has(layer_id):
			continue
		var batch: TrackRendererProvider.PropBatch = props_by_layer[layer_id]
		if batch == null or batch.is_empty():
			continue
		var layer := _prop_layers[layer_id]
		layer.add_instances(chunk_id, batch.transforms, batch.colors, batch.custom_data)
	if props_by_layer.has(ToyPlasticTrackProvider.LAYER_SWEEPER_ARMS):
		_update_sweeper_arms(_last_sim_time)


func _acquire_pooled_mesh_inst(pool: Array[MeshInstance3D], prefix: String) -> MeshInstance3D:
	if not pool.is_empty():
		return pool.pop_back()
	var inst := MeshInstance3D.new()
	inst.name = "%s_%d" % [prefix, _chunks_root.get_child_count()]
	inst.mesh = ArrayMesh.new()
	var cast_shdw: bool = prefix == "TrackChunk" and _quality_profile != null and _quality_profile.shadows_enabled
	inst.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shdw
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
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


func _upload_chunk_track_mesh(rec: _ChunkRecord, built: TrackRendererProvider.ChunkBuildOutput) -> void:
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
		var mat: Material = _active_provider.get_surface_material(kind) if _active_provider != null else null
		if mat != null:
			mesh.surface_set_material(surf_idx, mat)
		valid_kinds.append(kind)
		surf_idx += 1

	rec.surface_kinds = valid_kinds
	inst.visible = surf_idx > 0
	if surf_idx == 0:
		_release_track_inst(rec)


func _upload_chunk_fence_mesh(rec: _ChunkRecord, fence_res: TrackRendererProvider.SafetyBarrierOutput) -> void:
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
	var mat: Material = _active_provider.get_safety_barrier_material(_fence_opaque_mode) if _active_provider != null else null
	if mat != null:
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
	var built: TrackRendererProvider.ChunkBuildOutput = _active_provider.build_chunk(
		course, slice, _rail_height_m, _blueprint, false, parent_circuit, cutout_spur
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
	_apply_prop_batches(cid, built.props_by_layer)
	built.surface_arrays.clear()

	if _prevent_fall_off_track:
		_ensure_chunk_fence(rec)


func _ensure_chunk_fence(rec: _ChunkRecord) -> void:
	var src_course: SimTypes.TrackCourseData = rec.course if (rec != null and rec.course != null) else _course
	if rec == null or src_course == null or rec.slice == null or _chunks_root == null or _active_provider == null:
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
	var fence_res: TrackRendererProvider.SafetyBarrierOutput = _active_provider.build_safety_barrier(
		src_course, rec.slice, _rail_height_m, _fence_opaque_mode, false, parent_circuit, cutout_spur
	)
	rec.fence_built = true
	rec.fence_built_opaque = _fence_opaque_mode
	_upload_chunk_fence_mesh(rec, fence_res)
	if _active_provider.uses_barrier_posts() and _prop_layers.has(FENCE_POST_LAYER_ID):
		var posts_layer := _prop_layers[FENCE_POST_LAYER_ID]
		posts_layer.remove_chunk(rec.chunk_id)
		posts_layer.add_instances(rec.chunk_id, fence_res.post_transforms)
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
	if _active_provider == null:
		return
	for rec in _chunk_records:
		if rec.track_inst == null:
			continue
		var mesh := rec.track_inst.mesh as ArrayMesh
		if mesh == null:
			continue
		var n_surfs: int = mini(mesh.get_surface_count(), rec.surface_kinds.size())
		for s_idx in range(n_surfs):
			var mat: Material = _active_provider.get_surface_material(rec.surface_kinds[s_idx])
			if mat != null:
				mesh.surface_set_material(s_idx, mat)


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
