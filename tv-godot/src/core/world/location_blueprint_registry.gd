class_name LocationBlueprintRegistry extends RefCounted
## Pure RefCounted registry mapping locationId -> LocationSpatialBlueprint factory.
## Provides graceful fallback to "over-sea" and dynamic FinalePadSlot synthesis for open worlds.

const DEFAULT_LOCATION_ID: String = "over-sea"

var _factories: Dictionary[String, Callable] = {}


func _init() -> void:
	register_blueprint(DEFAULT_LOCATION_ID, Callable(OverSeaBlueprint, &"create"))
	register_blueprint(KidsBedroomBlueprint.LOCATION_ID, Callable(KidsBedroomBlueprint, &"create"))
	register_blueprint(BackyardBlueprint.LOCATION_ID, Callable(BackyardBlueprint, &"create"))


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


## Synthesizes a FinalePadSlot directly at the end of an open-world course so
## any finale rig (water canister, hotwheels shelf, photoshoot podium) attaches
## directly past the finale line at the elevation and footprint declared by its FinaleEndcapSpec.
static func create_dynamic_finale_pad(
	course: SimTypes.TrackCourseData,
	floor_y: float = 0.0,
	supports_natural_drop: bool = true,
	endcap: FinaleTypes.FinaleEndcapSpec = null
) -> LocationBlueprint.FinalePadSlot:
	var slot := LocationBlueprint.FinalePadSlot.new()
	slot.id = "dynamic-finale-pad"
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
	var right_xz := Vector3(-fwd_xz.z, 0.0, fwd_xz.x)

	var pad_floor_y: float = floor_y
	var pad_w: float = maxf(20.0, last_smp.half_width * 2.0 + 6.0)
	var pad_d: float = 20.0
	var pad_h: float = 14.0
	var entry_gap: float = 2.0

	if endcap != null:
		entry_gap = maxf(0.0, endcap.pad_entry_gap)
		pad_w = maxf(endcap.pad_width, last_smp.half_width * 2.0 + 4.0)
		pad_d = maxf(8.0, endcap.pad_depth)
		pad_h = maxf(8.0, endcap.pad_height)
		if endcap.pad_floor_mode == FinaleTypes.PAD_FLOOR_TRACK_LIP:
			pad_floor_y = last_smp.pos.y
		elif endcap.pad_floor_mode == FinaleTypes.PAD_FLOOR_TRACK_LIP_SHELF:
			pad_floor_y = maxf(floor_y, last_smp.pos.y - 1.35)
		else:
			pad_floor_y = floor_y

	slot.entry_pos = last_smp.pos
	slot.entry_yaw = atan2(fwd_xz.z, fwd_xz.x)
	slot.floor_y = pad_floor_y
	slot.local_width = pad_w
	slot.local_depth = pad_d
	slot.entry_gap = entry_gap

	var center_dist: float = entry_gap + pad_d * 0.5
	var pad_center := Vector3(
		last_smp.pos.x + fwd_xz.x * center_dist,
		pad_floor_y,
		last_smp.pos.z + fwd_xz.z * center_dist
	)
	var half_w: float = pad_w * 0.5
	var half_d: float = pad_d * 0.5
	var ext_x: float = absf(fwd_xz.x) * half_d + absf(right_xz.x) * half_w
	var ext_z: float = absf(fwd_xz.z) * half_d + absf(right_xz.z) * half_w
	slot.pad_bounds = AABB(
		Vector3(pad_center.x - ext_x, pad_floor_y, pad_center.z - ext_z),
		Vector3(ext_x * 2.0, pad_h, ext_z * 2.0)
	)
	return slot
