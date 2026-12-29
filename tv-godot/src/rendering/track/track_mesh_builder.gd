class_name TrackMeshBuilder extends RefCounted
## Thin compatibility facade delegating shared geometry helpers to TrackMeshUtil
## and plastic-track mesh building to ToyPlasticTrackProvider.
## Retained so existing tests keep compiling until Wave 5.2 (T-19) migrates them.

const SURFACE_REGULAR_FLOOR: int = ToyPlasticTrackProvider.SURFACE_REGULAR_FLOOR
const SURFACE_LOOP_FLOOR: int = ToyPlasticTrackProvider.SURFACE_LOOP_FLOOR
const SURFACE_REGULAR_RAILS: int = ToyPlasticTrackProvider.SURFACE_REGULAR_RAILS
const SURFACE_LOOP_RAILS: int = ToyPlasticTrackProvider.SURFACE_LOOP_RAILS
const SURFACE_OIL_SLICK: int = ToyPlasticTrackProvider.SURFACE_OIL_SLICK

const WALL_THICKNESS: float = TrackMeshUtil.WALL_THICKNESS
const FLOOR_THICKNESS: float = TrackMeshUtil.FLOOR_THICKNESS
const RIM_HEIGHT: float = ToyPlasticTrackProvider.RIM_HEIGHT
const PYLON_SPACING_M: float = ToyPlasticTrackProvider.PYLON_SPACING_M
const PIER_SPACING_M: float = ToyPlasticTrackProvider.PIER_SPACING_M
const SEABED_DEPTH: float = ToyPlasticTrackProvider.PIER_FOOT_DEPTH
const SAFETY_FENCE_HEIGHT: float = ToyPlasticTrackProvider.SAFETY_FENCE_HEIGHT


class ChunkBuildResult extends RefCounted:
	var chunk_id: int = 0
	var s_start: float = 0.0
	var s_end: float = 0.0
	var mesh: ArrayMesh = null
	var surface_kinds: PackedInt32Array = PackedInt32Array()
	var surface_arrays: Array[Array] = []
	var aabb: AABB = AABB()

	var pylon_transforms: Array[Transform3D] = []
	var pylon_colors: Array[Color] = []
	var pier_transforms: Array[Transform3D] = []
	var pier_colors: Array[Color] = []
	var foam_transforms: Array[Transform3D] = []
	var jump_lip_transforms: Array[Transform3D] = []
	var jump_beacon_transforms: Array[Transform3D] = []
	var loop_clamp_transforms: Array[Transform3D] = []
	var loop_clamp_colors: Array[Color] = []


class SafetyBarrierBuildResult extends RefCounted:
	var mesh: ArrayMesh = null
	var mesh_arrays: Array = []
	var post_transforms: Array[Transform3D] = []


static func _default_blueprint_for(course: SimTypes.TrackCourseData) -> LocationBlueprint.LocationSpatialBlueprint:
	if course == null:
		return OverSeaBlueprint.create()
	return LocationBlueprintRegistry.new().get_blueprint(course.location_id)


static func build_chunk_mesh(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	materials: TrackMaterials,
	rail_height: float = 0.36,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null
) -> ChunkBuildResult:
	var bp: LocationBlueprint.LocationSpatialBlueprint = blueprint if blueprint != null else _default_blueprint_for(course)
	var out := ToyPlasticTrackProvider.build_chunk_output(
		course, slice, materials, rail_height, bp, commit_mesh, parent_circuit, cutout_spur
	)
	var res := ChunkBuildResult.new()
	res.chunk_id = out.chunk_id
	res.s_start = out.s_start
	res.s_end = out.s_end
	res.mesh = out.mesh
	res.surface_kinds = out.surface_kinds
	res.surface_arrays = out.surface_arrays
	res.aabb = out.aabb
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_PYLONS):
		var b: TrackRendererProvider.PropBatch = out.props_by_layer[ToyPlasticTrackProvider.LAYER_PYLONS]
		res.pylon_transforms = b.transforms
		res.pylon_colors = b.colors
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_PIERS):
		var b: TrackRendererProvider.PropBatch = out.props_by_layer[ToyPlasticTrackProvider.LAYER_PIERS]
		res.pier_transforms = b.transforms
		res.pier_colors = b.colors
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_FOAM):
		var b: TrackRendererProvider.PropBatch = out.props_by_layer[ToyPlasticTrackProvider.LAYER_FOAM]
		res.foam_transforms = b.transforms
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_JUMP_LIPS):
		var b: TrackRendererProvider.PropBatch = out.props_by_layer[ToyPlasticTrackProvider.LAYER_JUMP_LIPS]
		res.jump_lip_transforms = b.transforms
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_JUMP_BEACONS):
		var b: TrackRendererProvider.PropBatch = out.props_by_layer[ToyPlasticTrackProvider.LAYER_JUMP_BEACONS]
		res.jump_beacon_transforms = b.transforms
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_LOOP_CLAMPS):
		var b: TrackRendererProvider.PropBatch = out.props_by_layer[ToyPlasticTrackProvider.LAYER_LOOP_CLAMPS]
		res.loop_clamp_transforms = b.transforms
		res.loop_clamp_colors = b.colors
	return res


static func build_pylon_clip_mesh(hw: float) -> ArrayMesh:
	return ToyPlasticTrackProvider.build_pylon_clip_mesh(hw)


static func build_pier_column_mesh() -> ArrayMesh:
	return ToyPlasticTrackProvider.build_pier_column_mesh()


static func build_foam_ring_mesh() -> ArrayMesh:
	return ToyPlasticTrackProvider.build_foam_ring_mesh()


static func build_jump_lip_mesh(hw: float) -> ArrayMesh:
	return ToyPlasticTrackProvider.build_jump_lip_mesh(hw)


static func build_jump_beacon_mesh() -> ArrayMesh:
	return ToyPlasticTrackProvider.build_jump_beacon_mesh()


static func build_unit_box_mesh() -> ArrayMesh:
	return ToyPlasticTrackProvider.build_unit_box_mesh()


static func build_fence_post_mesh() -> ArrayMesh:
	return ToyPlasticTrackProvider.build_fence_post_mesh()


static func build_start_and_finish_meshes(
	course: SimTypes.TrackCourseData,
	materials: TrackMaterials,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null
) -> Dictionary:
	var bp: LocationBlueprint.LocationSpatialBlueprint = blueprint if blueprint != null else _default_blueprint_for(course)
	var out := ToyPlasticTrackProvider.build_landmark_output(course, materials, bp, null)
	var buoy_xforms: Array[Transform3D] = []
	var buoy_foam_xforms: Array[Transform3D] = []
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_BUOYS):
		buoy_xforms = out.props_by_layer[ToyPlasticTrackProvider.LAYER_BUOYS].transforms
	if out.props_by_layer.has(ToyPlasticTrackProvider.LAYER_FOAM):
		buoy_foam_xforms = out.props_by_layer[ToyPlasticTrackProvider.LAYER_FOAM].transforms
	return {
		"gantry_mesh": out.gantry_mesh,
		"banner_mesh": out.banner_mesh,
		"lamp_mesh": out.lamp_mesh,
		"lamp_xforms": out.lamp_xforms,
		"buoy_mesh": ToyPlasticTrackProvider.build_buoy_mesh(),
		"buoy_xforms": buoy_xforms,
		"buoy_foam_xforms": buoy_foam_xforms,
	}


static func build_safety_barrier_chunk(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	materials: TrackMaterials,
	rail_height: float = 0.36,
	opaque_bars_only: bool = false,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null
) -> SafetyBarrierBuildResult:
	var out := ToyPlasticTrackProvider.build_safety_barrier_output(
		course, slice, materials, rail_height, opaque_bars_only, commit_mesh, parent_circuit, cutout_spur
	)
	var res := SafetyBarrierBuildResult.new()
	res.mesh = out.mesh
	res.mesh_arrays = out.mesh_arrays
	res.post_transforms = out.post_transforms
	return res


static func _is_point_inside_circuit_deck(
	pt: Vector3,
	parent_circuit: SimTypes.TrackCourseData
) -> bool:
	return TrackMeshUtil.is_point_inside_circuit_deck(pt, parent_circuit, WALL_THICKNESS)
