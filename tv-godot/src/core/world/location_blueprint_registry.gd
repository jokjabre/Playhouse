class_name LocationBlueprintRegistry extends RefCounted
## Pure RefCounted registry mapping locationId -> LocationSpatialBlueprint factory.
## Provides graceful fallback to "over-sea" and dynamic FinishPadSlot synthesis for open worlds.

const DEFAULT_LOCATION_ID: String = "over-sea"

var _factories: Dictionary[String, Callable] = {}


func _init() -> void:
	register_blueprint(DEFAULT_LOCATION_ID, Callable(OverSeaBlueprint, &"create"))


func register_blueprint(location_id: String, factory: Callable) -> void:
	var clean_id := location_id.strip_edges().to_lower()
	if clean_id.is_empty() or not factory.is_valid():
		return
	_factories[clean_id] = factory


func has_blueprint(location_id: String) -> bool:
	return _factories.has(location_id.strip_edges().to_lower())


func resolve_location_id(location_id: String) -> String:
	var clean_id := location_id.strip_edges().to_lower()
	if _factories.has(clean_id):
		return clean_id
	return DEFAULT_LOCATION_ID


func get_blueprint(location_id: String) -> LocationBlueprint.LocationSpatialBlueprint:
	var resolved := resolve_location_id(location_id)
	var fn: Callable = _factories.get(resolved, Callable())
	if fn.is_valid():
		var built: Variant = fn.call()
		if built is LocationBlueprint.LocationSpatialBlueprint:
			return built as LocationBlueprint.LocationSpatialBlueprint
	return OverSeaBlueprint.create()


func list_location_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in _factories.keys():
		out.append(str(k))
	out.sort()
	return out


## Synthesizes a FinishPadSlot directly at the end of an open-world course so
## any adaptive finish rig (water canister, hotwheels shelf, podium) has an exact mount point.
static func create_dynamic_finish_pad(
	course: SimTypes.TrackCourseData,
	floor_y: float = 0.0,
	supports_natural_drop: bool = true
) -> LocationBlueprint.FinishPadSlot:
	var slot := LocationBlueprint.FinishPadSlot.new()
	slot.id = "dynamic-finish-pad"
	slot.floor_y = floor_y
	slot.supports_natural_drop = supports_natural_drop
	if course == null or course.samples.is_empty():
		return slot
	var last_smp: SimTypes.TrackSampleData = course.samples[course.samples.size() - 1]
	var fwd_xz := Vector3(last_smp.tangent.x, 0.0, last_smp.tangent.z)
	if fwd_xz.length_squared() < 1e-6:
		fwd_xz = Vector3.RIGHT
	else:
		fwd_xz = fwd_xz.normalized()
	slot.entry_pos = last_smp.pos
	slot.entry_yaw = atan2(fwd_xz.z, fwd_xz.x)
	var pad_center := Vector3(
		last_smp.pos.x + fwd_xz.x * 12.0,
		floor_y,
		last_smp.pos.z + fwd_xz.z * 12.0
	)
	var half_size := Vector3(14.0, 14.0, 14.0)
	slot.pad_bounds = AABB(pad_center - Vector3(half_size.x, 0.0, half_size.z), Vector3(half_size.x * 2.0, half_size.y, half_size.z * 2.0))
	return slot
