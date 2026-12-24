class_name AiTactics extends RefCounted
## Pure RefCounted zero-GC AI tactics dispatcher keyed by GridRacerState.role_id.
## Supports built-in roles ("racer", "show-solo", "pursuer", "evader", "drifter",
## "overtaker", "aggressive") plus legacy alias "cop" -> "pursuer".
## Features target-spreading pursuit AI, rear-quarter PITs, brake-checks, sideways
## boxing/roadblocks, Heat-gated dive-bombs, strict cop friendly-fire avoidance,
## and crowd gap-wiggling / shoulder-pass steering.

const MANEUVER_INTERCEPT: int = 0
const MANEUVER_PIT: int = 1
const MANEUVER_BRAKE_CHECK: int = 2
const MANEUVER_BLOCK: int = 3
const MANEUVER_DIVE_BOMB: int = 4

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

	if gr.ai_maneuver_timer > 0.0:
		gr.ai_maneuver_timer = maxf(0.0, gr.ai_maneuver_timer - dt)
	if gr.ai_maneuver_cooldown > 0.0:
		gr.ai_maneuver_cooldown = maxf(0.0, gr.ai_maneuver_cooldown - dt)

	var look_dist: float = clampf(16.0 + racer.speed * 0.65, 18.0, 44.0)
	# Priority 1: Survival (cutouts & road narrowings). Zero mixing with tactics.
	if _apply_survival_override(gr, course, look_dist, res):
		return res

	# Priority 2: Role tactics (pursuit, evade, drift, traffic weaving).
	var role: String = gr.role_id
	var fn: Callable = _role_handlers.get(role, Callable())
	if fn.is_valid():
		fn.call(gr, course, all_racers, dt, spatial_index, res)

	# Priority 3: Keep resulting tactical steering strictly inside the safe contiguous lane.
	if TrackHazards._active_cutouts.size() > 0:
		_clamp_steer_to_safe_interval(gr, course, look_dist, res)
	return res


static func _apply_survival_override(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	look_dist: float,
	out_input: SimTypes.ControlInputData
) -> bool:
	if course == null:
		return false
	var safe_info := TrackHazards.find_safe_corridor_ahead(course, racer.s, look_dist, racer.lateral, 0.46)
	var urgency: float = safe_info.y
	if urgency <= 0.01:
		return false
	var safe_lat: float = safe_info.x
	var nearest_ds: float = safe_info.z
	var lat_err: float = safe_lat - racer.lateral
	# Velocity-damped steering locks onto the safe lane without overshooting into the next edge/hole.
	out_input.steer = clampf(lat_err * 3.4 - racer.lateral_vel * 0.28, -1.0, 1.0)
	out_input.tuck = false
	if nearest_ds < 18.0 and absf(lat_err) > 0.28 and racer.speed > 11.0:
		out_input.brake = true
	elif nearest_ds < 24.0 and course.samples.size() > 0:
		TrackGeometry.sample_track_at_s_into(course, racer.s, _lookahead_sample)
		var curv_abs: float = absf(_lookahead_sample.curvature_lateral)
		if curv_abs > 0.012:
			var max_curve_spd: float = sqrt(15.0 / (curv_abs * 0.56))
			if racer.speed > max_curve_spd:
				out_input.brake = true
	return true


static func _clamp_steer_to_safe_interval(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	look_dist: float,
	out_input: SimTypes.ControlInputData
) -> void:
	if course == null or course.hazards.is_empty():
		return
	if absf(out_input.steer) < 0.04 and absf(racer.lateral_vel) < 0.15:
		return
	var pred_lat: float = racer.lateral + out_input.steer * 1.45 + racer.lateral_vel * 0.14
	var clamped_lat: float = TrackHazards.clamp_lat_to_safe_interval(
		course, racer.s, look_dist, racer.lateral, pred_lat, 0.46
	)
	if absf(clamped_lat - pred_lat) > 0.08:
		var safe_err: float = clamped_lat - racer.lateral
		out_input.steer = clampf(safe_err * 2.8 - racer.lateral_vel * 0.22, -1.0, 1.0)


static func _tactic_neutral(
	_racer: StartingGrid.GridRacerState,
	_course: SimTypes.TrackCourseData,
	_all_racers: Array,
	_dt: float,
	_spatial_index: SpatialIndex.TrackSpatialIndex,
	_out_input: SimTypes.ControlInputData
) -> void:
	pass



static func _sample_safe_bounds(
	course: SimTypes.TrackCourseData,
	s: float,
	edge_margin: float = 0.52
) -> Vector2:
	if course == null or course.samples.is_empty():
		return Vector2(-2.25, 2.25)
	var clamped_s: float = (
		fposmod(s, course.total_length)
		if (course.is_closed_loop and course.total_length > 1e-4)
		else clampf(s, 0.0, course.total_length)
	)
	TrackGeometry.sample_track_at_s_into(course, clamped_s, _lookahead_sample)
	var hw: float = maxf(0.45, _lookahead_sample.half_width - edge_margin)
	return Vector2(_lookahead_sample.width_offset - hw, _lookahead_sample.width_offset + hw)


static func _deterministic_roll01(racer: StartingGrid.GridRacerState, bucket: int) -> float:
	var h: int = absi(racer.id.hash() ^ (bucket * 0x27D4EB2D))
	return float(h % 1000) / 1000.0


static func _pick_pursuer_target(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	loop_len: float,
	heat: RuleTypes.PursuitHeatProfile
) -> StartingGrid.GridRacerState:
	# Lower crowding penalty at high Heat so units spread first, then swarm remaining runners.
	var crowd_penalty_m: float = 24.0 if heat.level <= 2 else (14.0 if heat.level == 3 else 7.0)
	var best_idx: int = -1
	var best_score: float = INF
	var target: StartingGrid.GridRacerState = null

	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if not _is_valid_pursuit_target(racer, cand):
			continue
		var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
		var assigned_cops: int = 0
		for j in range(all_racers.size()):
			var ally := all_racers[j] as StartingGrid.GridRacerState
			if ally == null or ally == racer or not RuleTypes.is_pursuer_role(ally.role_id):
				continue
			if ally.eliminated or ally.finished or ally.in_ocean or ally.respawning or ally.waiting_to_start:
				continue
			if ally.target_racer_index == i:
				assigned_cops += 1
		var sticky_bonus: float = -6.0 if i == racer.target_racer_index else 0.0
		var score: float = ds_abs + float(assigned_cops) * crowd_penalty_m + sticky_bonus
		if score < best_score:
			best_score = score
			best_idx = i
			target = cand

	racer.target_racer_index = best_idx
	return target


static func _find_flanking_ally(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	all_racers: Array,
	loop_len: float
) -> StartingGrid.GridRacerState:
	for i in range(all_racers.size()):
		var ally := all_racers[i] as StartingGrid.GridRacerState
		if ally == null or ally == racer or not RuleTypes.is_pursuer_role(ally.role_id):
			continue
		if ally.waiting_to_start or ally.in_ocean or ally.in_water or ally.respawning or ally.eliminated or ally.finished:
			continue
		var ds_t: float = absf(SpatialIndex.signed_s_delta(ally.s, target.s, loop_len))
		if ds_t < 4.5 and absf(ally.lateral - target.lateral) < 3.2:
			return ally
	return null


static func _apply_cop_friendly_fire_guard(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	loop_len: float,
	out_input: SimTypes.ControlInputData
) -> void:
	var steer_push: float = 0.0
	var blocking_ally_ahead: bool = false
	for i in range(all_racers.size()):
		var ally := all_racers[i] as StartingGrid.GridRacerState
		if ally == null or ally == racer or not RuleTypes.is_pursuer_role(ally.role_id):
			continue
		if ally.waiting_to_start or ally.in_ocean or ally.in_water or ally.respawning or ally.eliminated or ally.finished:
			continue
		var ds: float = SpatialIndex.signed_s_delta(racer.s, ally.s, loop_len)
		if ds < -2.6 or ds > 5.8:
			continue
		var dlat: float = ally.lateral - racer.lateral
		if absf(dlat) >= 1.55:
			continue
		var away: float = -1.0 if dlat >= 0.0 else 1.0
		var prox: float = 1.0 - absf(dlat) / 1.55
		var long_w: float = 1.0 if (ds >= -1.2 and ds <= 3.6) else 0.55
		steer_push += away * (0.65 + prox * 1.15) * long_w
		if ds > 0.35 and ds < 3.2 and absf(dlat) < 0.92:
			blocking_ally_ahead = true

	if absf(steer_push) > 0.05:
		out_input.steer = clampf(out_input.steer + steer_push, -1.0, 1.0)
	if blocking_ally_ahead:
		out_input.tuck = false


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
	var heat := RuleTypes.get_heat_profile(racer.ai_heat_level)
	var target: StartingGrid.GridRacerState = _pick_pursuer_target(racer, all_racers, loop_len, heat)
	if target == null:
		racer.ai_maneuver = MANEUVER_INTERCEPT
		return

	var ds: float = SpatialIndex.signed_s_delta(racer.s, target.s, loop_len)
	var lat_diff: float = target.lateral - racer.lateral
	var bounds := _sample_safe_bounds(course, racer.s + 2.0, 0.50)
	var ally := _find_flanking_ally(racer, target, all_racers, loop_len)
	var target_near_wall: bool = (target.lateral - bounds.x < 1.25) or (bounds.y - target.lateral < 1.25)

	# 1. Brake-check when directly ahead of the evader inside the maneuver window.
	if ds < -0.55 and ds > -heat.brake_check_window and absf(lat_diff) < 1.45:
		racer.ai_maneuver = MANEUVER_BRAKE_CHECK
		out_input.steer = clampf(lat_diff * 2.1, -1.0, 1.0)
		var pulse_phase: float = fposmod(racer.s * 0.14 + float(absi(racer.id.hash()) % 7) * 0.19, 1.0)
		if absf(lat_diff) < 0.72 and pulse_phase < heat.brake_check_duty and racer.speed > 13.0:
			out_input.brake = true
			# Subtle sideways cut during brake-check to deny clean slipstream escape.
			var cut_sign: float = -1.0 if target.lateral > racer.lateral else 1.0
			if absf(lat_diff) < 0.28:
				out_input.steer = clampf(out_input.steer + cut_sign * 0.42, -1.0, 1.0)
		_apply_cop_friendly_fire_guard(racer, all_racers, loop_len, out_input)
		return

	# 2. Rear-quarter PIT / adjacent-lane cut-off slam when evader is alongside or passing.
	if ds >= -2.5 and ds <= 4.5 and absf(lat_diff) < 3.6:
		var side_sign: float = 1.0 if lat_diff >= 0.0 else -1.0
		if ally != null or target_near_wall:
			racer.ai_maneuver = MANEUVER_BLOCK
			var wall_side: float = 1.0 if target.lateral >= (bounds.x + bounds.y) * 0.5 else -1.0
			var box_side: float = wall_side
			if ally != null:
				box_side = -1.0 if ally.lateral >= target.lateral else 1.0
			# Aim onto the target's opposite flank to pinch against the barrier or partner cruiser.
			var pinch_lat: float = target.lateral - box_side * 0.35
			var pinch_err: float = pinch_lat - racer.lateral
			out_input.steer = clampf(pinch_err * 2.85 + box_side * 0.62, -1.0, 1.0)
		elif absf(lat_diff) >= 1.35:
			# Evader is abreast or overtaking in an adjacent lane: immediately cut across to intercept.
			racer.ai_maneuver = MANEUVER_BLOCK
			var lead_cut_lat: float = clampf(target.lateral + target.lateral_vel * 0.14, bounds.x, bounds.y)
			out_input.steer = clampf((lead_cut_lat - racer.lateral) * 2.95 + side_sign * 0.35, -1.0, 1.0)
		else:
			racer.ai_maneuver = MANEUVER_PIT
			if absf(lat_diff) > 0.08:
				out_input.steer = clampf(lat_diff * 2.75, -1.0, 1.0)
			else:
				var push_sign: float = 1.0 if target.lateral >= (bounds.x + bounds.y) * 0.5 else -1.0
				out_input.steer = push_sign * 0.94
		if ds > 0.05:
			out_input.tuck = true
		_apply_cop_friendly_fire_guard(racer, all_racers, loop_len, out_input)
		return

	# 3. Splash of mayhem: occasional aggressive diagonal dive-bomb at higher Heat levels.
	var want_dive: bool = false
	if heat.dive_bomb_chance > 0.001 and ds > 2.0 and ds < 18.0:
		var bucket: int = int(floor(racer.s / 24.0))
		want_dive = _deterministic_roll01(racer, bucket) < heat.dive_bomb_chance
	if want_dive:
		racer.ai_maneuver = MANEUVER_DIVE_BOMB
		var dive_lead_lat: float = clampf(target.lateral + target.lateral_vel * 0.22, bounds.x, bounds.y)
		out_input.steer = clampf((dive_lead_lat - racer.lateral) * 2.8, -1.0, 1.0)
		out_input.tuck = true
		_apply_cop_friendly_fire_guard(racer, all_racers, loop_len, out_input)
		return

	# 4. Standard high-speed intercept: predict slight target lateral drift & weave around non-target traffic.
	racer.ai_maneuver = MANEUVER_INTERCEPT
	var pred_lat: float = clampf(target.lateral + target.lateral_vel * clampf(ds * 0.025, 0.0, 0.35), bounds.x, bounds.y)
	var intercept_steer: float = clampf((pred_lat - racer.lateral) * 1.95, -1.0, 1.0)
	if ds > 4.0:
		var crowd_steer: float = _compute_crowd_gap_steer(racer, target, course, all_racers, loop_len, bounds)
		if absf(crowd_steer) > 0.12:
			intercept_steer = lerpf(intercept_steer, crowd_steer, 0.72)
	out_input.steer = clampf(intercept_steer, -1.0, 1.0)
	if ds > 0.8 and ds < 68.0:
		out_input.tuck = true

	_apply_cop_friendly_fire_guard(racer, all_racers, loop_len, out_input)


static func _compute_crowd_gap_steer(
	racer: StartingGrid.GridRacerState,
	ignore_target: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	all_racers: Array,
	loop_len: float,
	bounds: Vector2
) -> float:
	var blocker_ahead: bool = false
	var best_blocker_ds: float = 13.5
	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer or cand == ignore_target:
			continue
		if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
			continue
		var ds: float = SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len)
		if ds > 0.6 and ds < best_blocker_ds and absf(cand.lateral - racer.lateral) < 1.05:
			blocker_ahead = true
			best_blocker_ds = ds

	if not blocker_ahead:
		return 0.0

	var haz_look: float = clampf(16.0 + racer.speed * 0.65, 18.0, 44.0)
	var safe_lo: float = bounds.x
	var safe_hi: float = bounds.y
	if course != null and not course.hazards.is_empty() and TrackHazards._active_cutouts.size() > 0:
		var interval := TrackHazards.get_safe_interval_ahead(course, racer.s, haz_look, racer.lateral, bounds.x, bounds.y, 0.46)
		safe_lo = interval.x
		safe_hi = interval.y
		if safe_hi - safe_lo < 0.15:
			return 0.0

	var span: float = maxf(0.25, safe_hi - safe_lo)
	var best_lat: float = racer.lateral
	var best_cost: float = INF
	var found_clear: bool = false
	const PROBES: int = 5
	for s_idx in range(PROBES):
		var frac: float = float(s_idx) / float(PROBES - 1)
		var probe_lat: float = safe_lo + frac * span
		var occ_cost: float = 0.0
		for i in range(all_racers.size()):
			var cand := all_racers[i] as StartingGrid.GridRacerState
			if cand == null or cand == racer or cand == ignore_target:
				continue
			if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
				continue
			var ds: float = SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len)
			if ds < -1.0 or ds > 14.5:
				continue
			var gap: float = absf(cand.lateral - probe_lat)
			if gap < 1.15:
				var long_w: float = 1.0 - maxf(0.0, ds) / 14.5
				occ_cost += (1.15 - gap) * (3.2 + long_w * 5.8)
		var move_cost: float = absf(probe_lat - racer.lateral) * 0.42
		var total_cost: float = occ_cost + move_cost
		if total_cost < best_cost:
			best_cost = total_cost
			best_lat = probe_lat
			found_clear = true

	if not found_clear:
		return 0.0
	var delta: float = best_lat - racer.lateral
	if absf(delta) < 0.08:
		return 0.0
	return clampf(delta * 1.95, -1.0, 1.0)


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
	var best_dist: float = 20.0

	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer:
			continue
		var is_threat := (
			RuleTypes.is_pursuer_role(cand.role_id)
			or cand.role_id == "aggressive"
			or cand.team_id != racer.team_id
		)
		if not is_threat:
			continue
		if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
			continue
		var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
		if ds_abs < best_dist:
			best_dist = ds_abs
			nearest_pursuer = cand

	var bounds := _sample_safe_bounds(course, racer.s + 2.0, 0.56)
	var crowd_steer: float = _compute_crowd_gap_steer(racer, null, course, all_racers, loop_len, bounds)

	if nearest_pursuer == null:
		if absf(crowd_steer) > 0.1:
			out_input.steer = crowd_steer
			out_input.tuck = true
		return

	var mid_lat: float = (bounds.x + bounds.y) * 0.5
	var half_span: float = maxf(0.35, (bounds.y - bounds.x) * 0.5)
	var away_sign: float = 1.0 if (racer.lateral >= nearest_pursuer.lateral) else -1.0
	var desired_lat: float
	if away_sign > 0.0:
		desired_lat = minf(bounds.y, maxf(racer.lateral + 1.0, nearest_pursuer.lateral + 2.15))
	else:
		desired_lat = maxf(bounds.x, minf(racer.lateral - 1.0, nearest_pursuer.lateral - 2.15))
	if absf(desired_lat - racer.lateral) < 0.25 and absf(racer.lateral - mid_lat) > half_span * 0.78:
		var escape_lat: float = mid_lat - signf(racer.lateral - mid_lat) * half_span * 0.72
		if course == null or TrackHazards.is_course_span_clear(course, racer.s, clampf(16.0 + racer.speed * 0.65, 18.0, 44.0), escape_lat):
			desired_lat = escape_lat
	var evade_steer: float = clampf((desired_lat - racer.lateral) * 1.65, -1.0, 1.0)
	if absf(crowd_steer) > 0.25 and best_dist > 3.5:
		out_input.steer = clampf(lerpf(evade_steer, crowd_steer, 0.55), -1.0, 1.0)
	else:
		out_input.steer = evade_steer
	out_input.tuck = best_dist < 14.0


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
	if absf(curv) > 0.008:
		out_input.steer = clampf(curv * 20.0, -1.0, 1.0)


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
	var bounds := _sample_safe_bounds(course, racer.s + 2.5, 0.52)
	var crowd_steer: float = _compute_crowd_gap_steer(racer, null, course, all_racers, loop_len, bounds)
	if absf(crowd_steer) > 0.06:
		out_input.steer = crowd_steer
		out_input.tuck = true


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
	var best_dist: float = 8.5
	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer:
			continue
		if RuleTypes.are_pursuer_teammates(racer, cand):
			continue
		if cand.team_id != 0 and cand.team_id == racer.team_id:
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
		out_input.steer = clampf(lat_diff * 1.85, -1.0, 1.0)
	elif best_dist < 3.5:
		var push_sign: float = 1.0 if rival.lateral >= 0.0 else -1.0
		out_input.steer = push_sign * 0.85
	if ds > 0.4 and ds < 8.5:
		out_input.tuck = true


static func _is_valid_pursuit_target(
	pursuer: StartingGrid.GridRacerState,
	cand: StartingGrid.GridRacerState
) -> bool:
	if cand == null or cand == pursuer:
		return false
	if RuleTypes.is_pursuer_role(cand.role_id):
		return false
	if cand.team_id == pursuer.team_id and cand.role_id != "evader":
		return false
	if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
		return false
	return true
