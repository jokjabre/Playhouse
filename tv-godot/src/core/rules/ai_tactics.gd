class_name AiTactics extends RefCounted
## Pure RefCounted zero-GC AI tactics dispatcher keyed by GridRacerState.role_id.
## Supports built-in roles ("racer", "show-solo", "pursuer", "evader", "drifter",
## "overtaker", "aggressive") plus legacy alias "cop" -> "pursuer".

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
		"neutral": Callable(AiTactics, &"_tactic_neutral"),
		"pursuer": Callable(AiTactics, &"_tactic_pursuer"),
		"cop": Callable(AiTactics, &"_tactic_pursuer"), # Legacy alias
		"evader": Callable(AiTactics, &"_tactic_evader"),
		"drifter": Callable(AiTactics, &"_tactic_drifter"),
		"overtaker": Callable(AiTactics, &"_tactic_overtaker"),
		"aggressive": Callable(AiTactics, &"_tactic_aggressive"),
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
	if gr == null or gr.finished or gr.eliminated or gr.waiting_to_start or gr.airborne or gr.in_ocean or gr.in_water:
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
	pass


static func _tactic_pursuer(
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
	if absf(lat_diff) > 0.04:
		out_input.steer = clampf(lat_diff * 1.45, -1.0, 1.0)
	elif absf(ds) < 3.5:
		var push_sign: float = 1.0 if target.lateral >= 0.0 else -1.0
		out_input.steer = push_sign * 0.65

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
	var nearest_pursuer: StartingGrid.GridRacerState = null
	var best_dist: float = 18.0

	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer:
			continue
		var is_threat := (cand.role_id == "pursuer" or cand.role_id == "cop" or cand.role_id == "aggressive" or (cand.team_id != racer.team_id))
		if not is_threat:
			continue
		if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
			continue
		var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
		if ds_abs < best_dist:
			best_dist = ds_abs
			nearest_pursuer = cand

	if nearest_pursuer == null:
		return

	var safe_min: float = -2.25
	var safe_max: float = 2.25
	if course != null and not course.samples.is_empty():
		var ev_s: float = fposmod(racer.s, course.total_length) if (course.is_closed_loop and course.total_length > 1e-4) else clampf(racer.s, 0.0, course.total_length)
		TrackGeometry.sample_track_at_s_into(course, ev_s, _lookahead_sample)
		var ev_hw: float = maxf(0.4, _lookahead_sample.half_width - 0.55)
		safe_min = _lookahead_sample.width_offset - ev_hw
		safe_max = _lookahead_sample.width_offset + ev_hw
	var mid_lat: float = (safe_min + safe_max) * 0.5
	var half_span: float = maxf(0.35, (safe_max - safe_min) * 0.5)
	var away_sign: float = 1.0 if (racer.lateral >= nearest_pursuer.lateral) else -1.0
	var desired_lat: float
	if away_sign > 0.0:
		desired_lat = minf(safe_max, maxf(racer.lateral + 0.85, nearest_pursuer.lateral + 1.85))
	else:
		desired_lat = maxf(safe_min, minf(racer.lateral - 0.85, nearest_pursuer.lateral - 1.85))
	if absf(desired_lat - racer.lateral) < 0.2 and absf(racer.lateral - mid_lat) > half_span * 0.8:
		desired_lat = mid_lat - signf(racer.lateral - mid_lat) * half_span * 0.65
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
	if course.is_closed_loop and course.total_length > 1e-4:
		look_s = fposmod(look_s, course.total_length)
	TrackGeometry.sample_track_at_s_into(course, look_s, _lookahead_sample)
	var curv: float = _lookahead_sample.curvature_lateral
	var half_w: float = maxf(0.65, _lookahead_sample.half_width - 0.65)
	var rel_lat: float = racer.lateral - _lookahead_sample.width_offset
	if absf(curv) > 0.008:
		var corner_steer: float = clampf(curv * 20.0, -1.0, 1.0)
		var edge_guard: float = -clampf(rel_lat / half_w, -1.0, 1.0) * 0.35
		out_input.steer = clampf(corner_steer + edge_guard, -1.0, 1.0)
	else:
		out_input.steer = clampf(-rel_lat * 0.35, -0.45, 0.45)


static func _tactic_overtaker(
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
	var blocker: StartingGrid.GridRacerState = null
	var best_ds: float = 12.0
	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer:
			continue
		if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
			continue
		var ds: float = SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len)
		if ds < 1.5 or ds >= best_ds:
			continue
		if absf(cand.lateral - racer.lateral) < 1.15:
			best_ds = ds
			blocker = cand

	if blocker == null:
		return

	out_input.tuck = true
	if best_ds < 7.5:
		var safe_min: float = -2.25
		var safe_max: float = 2.25
		if course != null and not course.samples.is_empty():
			var ov_s: float = fposmod(racer.s + 2.5, course.total_length) if (course.is_closed_loop and course.total_length > 1e-4) else clampf(racer.s + 2.5, 0.0, course.total_length)
			TrackGeometry.sample_track_at_s_into(course, ov_s, _lookahead_sample)
			var ov_hw: float = maxf(0.45, _lookahead_sample.half_width - 0.55)
			safe_min = _lookahead_sample.width_offset - ov_hw
			safe_max = _lookahead_sample.width_offset + ov_hw
		var room_right: float = safe_max - blocker.lateral
		var room_left: float = blocker.lateral - safe_min
		var pass_dir: float = 1.0 if room_right >= room_left else -1.0
		var target_lat: float = clampf(blocker.lateral + pass_dir * 1.45, safe_min, safe_max)
		out_input.steer = clampf((target_lat - racer.lateral) * 1.35, -1.0, 1.0)


static func _tactic_aggressive(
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
	var rival: StartingGrid.GridRacerState = null
	var best_dist: float = 6.0
	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer:
			continue
		if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
			continue
		var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
		if ds_abs < best_dist:
			best_dist = ds_abs
			rival = cand

	if rival == null:
		return

	var ds: float = SpatialIndex.signed_s_delta(racer.s, rival.s, loop_len)
	var lat_diff: float = rival.lateral - racer.lateral
	if absf(lat_diff) > 0.06:
		out_input.steer = clampf(lat_diff * 1.35, -1.0, 1.0)
	elif best_dist < 3.0:
		var push_sign: float = 1.0 if rival.lateral >= 0.0 else -1.0
		out_input.steer = push_sign * 0.75
	if ds > 0.5 and ds < 6.0:
		out_input.tuck = true


static func _is_valid_pursuit_target(
	pursuer: StartingGrid.GridRacerState,
	cand: StartingGrid.GridRacerState
) -> bool:
	if cand == null or cand == pursuer:
		return false
	if cand.role_id == "pursuer" or cand.role_id == "cop":
		return false
	if cand.team_id == pursuer.team_id and cand.role_id != "evader":
		return false
	if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
		return false
	return true
