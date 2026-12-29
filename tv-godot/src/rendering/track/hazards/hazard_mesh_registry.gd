class_name HazardMeshRegistry extends RefCounted
## Plug-and-play visual handler registry for track hazards rendered inside
## TrackMeshBuilder's existing ArrayMesh accumulators (zero extra draw calls).
##
## Each handler Dictionary contains:
##   "is_broken_side": bool
##   "is_left_broken": bool
##   "get_opening_span": Callable(h: SimTypes.TrackHazardData, s: float) -> Vector2
##   "append_details": Callable(acc, run_samples, rg_pool, h, frame_tmp) -> void

static var _handlers: Dictionary = {}
static var _track_handlers: Dictionary = {}
static var _initialized: bool = false


static func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	register(
		BigHoleHazard.HOLE_KIND,
		Callable(TrackHazardMesh, &"_get_cutout_opening"),
		Callable(TrackHazardMesh, &"_append_edge_fracture_cracks"),
		false,
		false
	)
	register(
		BrokenSideHazard.LEFT_KIND,
		Callable(TrackHazardMesh, &"_get_cutout_opening"),
		Callable(TrackHazardMesh, &"_append_edge_fracture_cracks"),
		true,
		true
	)
	register(
		BrokenSideHazard.RIGHT_KIND,
		Callable(TrackHazardMesh, &"_get_cutout_opening"),
		Callable(TrackHazardMesh, &"_append_edge_fracture_cracks"),
		true,
		false
	)


static func register(
	kind: String,
	get_opening_span: Callable,
	append_details: Callable,
	is_broken_side: bool = false,
	is_left_broken: bool = false
) -> void:
	_ensure_initialized()
	if kind.is_empty():
		return
	_handlers[kind] = {
		"get_opening_span": get_opening_span,
		"append_details": append_details,
		"is_broken_side": is_broken_side,
		"is_left_broken": is_left_broken,
	}


static func register_for_track(
	track_type_id: String,
	kind: String,
	get_opening_span: Callable,
	append_details: Callable,
	is_broken_side: bool = false,
	is_left_broken: bool = false
) -> void:
	_ensure_initialized()
	if track_type_id.is_empty() or kind.is_empty():
		return
	if not _track_handlers.has(track_type_id):
		_track_handlers[track_type_id] = {}
	var per_track := _track_handlers[track_type_id] as Dictionary
	per_track[kind] = {
		"get_opening_span": get_opening_span,
		"append_details": append_details,
		"is_broken_side": is_broken_side,
		"is_left_broken": is_left_broken,
	}


static func get_handler(kind: String) -> Dictionary:
	_ensure_initialized()
	return _handlers.get(kind, {})


static func get_handler_for_track(track_type_id: String, kind: String) -> Dictionary:
	_ensure_initialized()
	if not track_type_id.is_empty() and _track_handlers.has(track_type_id):
		var per_track := _track_handlers[track_type_id] as Dictionary
		if per_track.has(kind):
			return per_track[kind]
	return _handlers.get(kind, {})
