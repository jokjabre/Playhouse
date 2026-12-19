class_name AiTactics extends RefCounted
## Pure RefCounted zero-GC AI tactics dispatcher keyed by GridRacerState.role_id.
## Supports built-in roles ("racer", "show-solo", "cop", "evader", "drifter") and
## custom role extensions via register_role().

static var _role_handlers: Dictionary[String, Callable] = {}
static var _lookahead_sample: SimTypes.TrackSampleData = null
static var _initialized: bool = false


static func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_lookahead_sample = SimTypes.TrackSampleData.new()
	_role_handlers = {
		"racer": Callable(AiTactics, &"_tactic_neutral"),
		"show-solo": Callable(AiTactics, &"_tactic_neutral"),
		"cop": Callable(AiTactics, &"_tactic_cop"),
		"evader": Callable(AiTactics, &"_tactic_evader"),
		"drifter": Callable(AiTactics, &"_tactic_drifter"),
	}


static func register_role(role_id: String, handler: Callable) -> void:
	_ensure_initialized()
	var clean_id := role_id.strip_edges().to_lower()
	if clean_id.is_empty() or not handler.is_valid():
		return
	_role_handlers[clean_id] = handler


static func has_role(role_id: String) -> bool:
	_ensure_initialized()
	return _role_handlers.has(role_id.strip_edges().to_lower())


static func compute_input_into(
	racer: SimTypes.RacerStateData,
	course: SimTypes.TrackCourseData,
	all_racers: Array,
	dt: float,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	out_input: SimTypes.ControlInputData
) -> SimTypes.ControlInputData:
	_ensure_initialized()
	var res := out_input if out_input != null else SimTypes.ControlInputData.new()
	res.steer = 0.0
	res.tuck = false
	res.brake = false
	res.throttle = 0.0
	res.air_pitch = 0.0
	res.drive_mode = "auto"

	var gr := racer as StartingGrid.GridRacerState
	if gr == null or gr.finished or gr.waiting_to_start or gr.airborne or gr.in_ocean or gr.in_water:
		return res

	var role: String = gr.role_id
	var fn: Callable = _role_handlers.get(role, Callable())
	if fn.is_valid():
		fn.call(gr, course, all_racers, dt, spatial_index, res)
	return res


static func _tactic_neutral(
	_racer: StartingGrid.GridRacerState,
	_course: SimTypes.TrackCourseData,
	_all_racers: Array,
	_dt: float,
	_spatial_index: SpatialIndex.TrackSpatialIndex,
	_out_input: SimTypes.ControlInputData
) -> void:
	# Preserves 100% legacy auto-pilot neutrality so TrackPhysics edge-avoidance drives classic race/show packs.
	pass


static func _tactic_cop(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	all_racers: Array,
	_dt: float,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	out_input: SimTypes.ControlInputData
) -> void:
	var loop_len: float = spatial_index.loop_length if spatial_index != null else (
		course.total_length if (course != null and course.is_closed_loop) else 0.0
	)
	var target: StartingGrid.GridRacerState = null
	var best_dist: float = INF

	if racer.target_racer_index >= 0 and racer.target_racer_index < all_racers.size():
		var cand := all_racers[racer.target_racer_index] as StartingGrid.GridRacerState
		if _is_valid_pursuit_target(racer, cand):
			target = cand
			best_dist = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))

	if target == null:
		for i in range(all_racers.size()):
			var cand := all_racers[i] as StartingGrid.GridRacerState
			if not _is_valid_pursuit_target(racer, cand):
				continue
			var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
			if ds_abs < best_dist:
				best_dist = ds_abs
				target = cand
				racer.target_racer_index = i

	if target == null:
		return

	var ds: float = SpatialIndex.signed_s_delta(racer.s, target.s, loop_len)
	var lat_diff: float = target.lateral - racer.lateral
	# Steer aggressively into target's lane to perform PIT/ram maneuvers.
	if absf(lat_diff) > 0.04:
		out_input.steer = clampf(lat_diff * 1.45, -1.0, 1.0)
	elif absf(ds) < 3.5:
		# Side-bump nudge toward nearest edge when already aligned closely.
		var push_sign: float = 1.0 if target.lateral >= 0.0 else -1.0
		out_input.steer = push_sign * 0.65

	# Tuck/boost when closing from behind.
	if ds > 1.2 and ds < 36.0:
		out_input.tuck = true


static func _tactic_evader(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	all_racers: Array,
	_dt: float,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	out_input: SimTypes.ControlInputData
) -> void:
	var loop_len: float = spatial_index.loop_length if spatial_index != null else (
		course.total_length if (course != null and course.is_closed_loop) else 0.0
	)
	var nearest_cop: StartingGrid.GridRacerState = null
	var best_dist: float = 16.0

	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer or cand.role_id != "cop":
			continue
		if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated:
			continue
		var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
		if ds_abs < best_dist:
			best_dist = ds_abs
			nearest_cop = cand

	if nearest_cop == null:
		return

	var half_w: float = course.track_half_width if course != null else 2.8
	var safe_limit: float = maxf(0.4, half_w - 0.55)
	var away_sign: float = 1.0 if (racer.lateral >= nearest_cop.lateral) else -1.0
	var desired_lat: float
	if away_sign > 0.0:
		desired_lat = minf(safe_limit, maxf(racer.lateral + 0.85, nearest_cop.lateral + 1.85))
	else:
		desired_lat = maxf(-safe_limit, minf(racer.lateral - 0.85, nearest_cop.lateral - 1.85))
	if absf(desired_lat - racer.lateral) < 0.2 and absf(racer.lateral) > safe_limit * 0.8:
		# Pinned near rail — juke back toward the opposite lane.
		desired_lat = -signf(racer.lateral) * safe_limit * 0.65
	out_input.steer = clampf((desired_lat - racer.lateral) * 1.25, -1.0, 1.0)
	out_input.tuck = best_dist < 10.0


static func _tactic_drifter(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	_all_racers: Array,
	_dt: float,
	_spatial_index: SpatialIndex.TrackSpatialIndex,
	out_input: SimTypes.ControlInputData
) -> void:
	if course == null or course.samples.is_empty():
		return
	var look_s: float = racer.s + clampf(racer.speed * 0.45, 5.0, 14.0)
	TrackGeometry.sample_track_at_s_into(course, look_s, _lookahead_sample)
	var curv: float = _lookahead_sample.curvature_lateral
	var half_w: float = maxf(1.2, _lookahead_sample.half_width - 0.65)
	if absf(curv) > 0.008:
		# Flick nose cleanly into upcoming corner while keeping room inside track boundaries.
		var corner_steer: float = clampf(curv * 20.0, -1.0, 1.0)
		var edge_guard: float = -clampf(racer.lateral / half_w, -1.0, 1.0) * 0.35
		out_input.steer = clampf(corner_steer + edge_guard, -1.0, 1.0)
	else:
		# Gentle centering sway on straightaways.
		out_input.steer = clampf(-racer.lateral * 0.35, -0.45, 0.45)


static func _is_valid_pursuit_target(
	cop: StartingGrid.GridRacerState,
	cand: StartingGrid.GridRacerState
) -> bool:
	if cand == null or cand == cop:
		return false
	if cand.role_id == "cop" or cand.team_id == cop.team_id and cand.role_id != "evader":
		return false
	if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
		return false
	return true
