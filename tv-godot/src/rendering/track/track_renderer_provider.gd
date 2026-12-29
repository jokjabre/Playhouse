class_name TrackRendererProvider extends RefCounted
## Base interface for drop-in procedural track renderers (e.g. ToyPlasticTrackProvider).
## Each provider owns its surface materials, static/dynamic MultiMesh prop layer definitions,
## chunk mesh building, landmark building, and safety-barrier building.
## TrackChunkRenderer dispatches exclusively through this seam via TrackProviderRegistry.


class PropLayerSpec extends RefCounted:
	var layer_id: String = ""
	var node_name: String = ""
	var mesh: Mesh = null
	var material: Material = null
	var use_colors: bool = false
	var use_custom_data: bool = false
	var pad_radius: float = 1.0
	var initial_cap: int = 16
	var cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var min_env_detail_level: int = 0
	var is_static: bool = false

	static func make(
		p_layer_id: String,
		p_node_name: String,
		p_mesh: Mesh,
		p_material: Material,
		p_use_colors: bool = false,
		p_use_custom_data: bool = false,
		p_pad_radius: float = 1.0,
		p_initial_cap: int = 16,
		p_cast_shadow: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		p_min_env_detail_level: int = 0,
		p_is_static: bool = false
	) -> PropLayerSpec:
		var spec := PropLayerSpec.new()
		spec.layer_id = p_layer_id
		spec.node_name = p_node_name
		spec.mesh = p_mesh
		spec.material = p_material
		spec.use_colors = p_use_colors
		spec.use_custom_data = p_use_custom_data
		spec.pad_radius = p_pad_radius
		spec.initial_cap = p_initial_cap
		spec.cast_shadow = p_cast_shadow
		spec.min_env_detail_level = p_min_env_detail_level
		spec.is_static = p_is_static
		return spec


class PropBatch extends RefCounted:
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var custom_data: Array[Color] = []

	func is_empty() -> bool:
		return transforms.is_empty()

	func append_item(
		xform: Transform3D,
		col: Color = Color.WHITE,
		has_color: bool = false,
		custom: Color = Color.BLACK,
		has_custom: bool = false
	) -> void:
		transforms.append(xform)
		if has_color:
			colors.append(col)
		if has_custom:
			custom_data.append(custom)


class ChunkBuildOutput extends RefCounted:
	var chunk_id: int = 0
	var s_start: float = 0.0
	var s_end: float = 0.0
	var mesh: ArrayMesh = null
	var surface_kinds: PackedInt32Array = PackedInt32Array()
	var surface_arrays: Array[Array] = []
	var aabb: AABB = AABB()
	var props_by_layer: Dictionary[String, PropBatch] = {}

	func get_or_create_batch(layer_id: String) -> PropBatch:
		if not props_by_layer.has(layer_id):
			props_by_layer[layer_id] = PropBatch.new()
		return props_by_layer[layer_id]


class LandmarkBuildOutput extends RefCounted:
	var gantry_mesh: ArrayMesh = null
	var banner_mesh: ArrayMesh = null
	var lamp_mesh: ArrayMesh = null
	var lamp_xforms: Array[Transform3D] = []
	var props_by_layer: Dictionary[String, PropBatch] = {}

	func get_or_create_batch(layer_id: String) -> PropBatch:
		if not props_by_layer.has(layer_id):
			props_by_layer[layer_id] = PropBatch.new()
		return props_by_layer[layer_id]


class SafetyBarrierOutput extends RefCounted:
	var mesh: ArrayMesh = null
	var mesh_arrays: Array = []
	var post_transforms: Array[Transform3D] = []


func get_track_type_id() -> String:
	return "toy-plastic"


func setup_materials(
	_course: SimTypes.TrackCourseData,
	_visuals: SceneTypes.VisualsConfigData,
	_track_config: Dictionary,
	_lighting_mode: String
) -> void:
	pass


func apply_visuals(
	_visuals: SceneTypes.VisualsConfigData,
	_track_config: Dictionary,
	_lighting_mode: String,
	_course: SimTypes.TrackCourseData = null
) -> void:
	pass


func set_shadow_receiving(_enabled: bool) -> void:
	pass


func set_force_opaque(_force: bool) -> void:
	pass


func update_animated(_elapsed: float) -> void:
	pass


func get_prop_layer_specs(
	_course: SimTypes.TrackCourseData,
	_blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> Array[PropLayerSpec]:
	return []


func build_chunk(
	_course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	_rail_height_m: float,
	_blueprint: LocationBlueprint.LocationSpatialBlueprint,
	_commit_mesh: bool = true,
	_parent_circuit: SimTypes.TrackCourseData = null,
	_cutout_spur: SimTypes.TrackCourseData = null
) -> ChunkBuildOutput:
	var out := ChunkBuildOutput.new()
	if slice != null:
		out.chunk_id = slice.id
		out.s_start = slice.s_start
		out.s_end = slice.s_end
	return out


func build_landmarks(
	_course: SimTypes.TrackCourseData,
	_blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> LandmarkBuildOutput:
	return LandmarkBuildOutput.new()


func build_safety_barrier(
	_course: SimTypes.TrackCourseData,
	_slice: SimTypes.TrackChunkSliceData,
	_rail_height_m: float,
	_opaque_bars_only: bool = false,
	_commit_mesh: bool = true,
	_parent_circuit: SimTypes.TrackCourseData = null,
	_cutout_spur: SimTypes.TrackCourseData = null
) -> SafetyBarrierOutput:
	return SafetyBarrierOutput.new()


func get_surface_material(_surface_kind: int) -> Material:
	return null


func get_safety_barrier_material(_opaque_bars_only: bool) -> Material:
	return null


func notify_barrier_impact(_world_pos: Vector3, _side_sign: float, _intensity: float) -> void:
	pass


func step_barrier_effects(_dt: float) -> void:
	pass


func uses_barrier_posts() -> bool:
	return true


func dispose() -> void:
	pass
