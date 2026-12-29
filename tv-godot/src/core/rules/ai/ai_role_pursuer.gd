class_name AiRolePursuer extends RefCounted
## Pure RefCounted relentless tactical pursuer/cop AI role.
## Runs at full aggression from tick 0:
##   - Coordinated 2-cop pincer sandwiches (opposite flank, fixed sign)
##   - Wall-pin clamping (holds pressure without overshooting)
##   - 2-phase rear-quarter PIT maneuvers (align -> snap through)
##   - Aggressive rolling roadblock / brake-checks
##   - Dive-bombs and decisive zero-friendly-fire ally separation/passing

const MANEUVER_INTERCEPT: int = 0
const MANEUVER_PIT: int = 1
const MANEUVER_BRAKE_CHECK: int = 2
const MANEUVER_BLOCK: int = 3
const MANEUVER_DIVE_BOMB: int = 4


static func evaluate(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	var racer := ctx.racer
	var all_racers := ctx.all_racers
	var loop_len := ctx.loop_len
	var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters) if ctx.course != null else 1.0
	var heat := RuleTypes.get_heat_profile(4)
	var bounds := AiSteering.sample_safe_bounds(ctx, racer.s + 2.0, 0.52)
	var target: StartingGrid.GridRacerState = _pick_target(racer, all_racers, loop_len, heat)
	if target == null:
		racer.ai_maneuver = MANEUVER_INTERCEPT
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	var ds: float = SpatialIndex.signed_s_delta(racer.s, target.s, loop_len)
	var lat_diff: float = target.lateral - racer.lateral
	var ally := _find_flanking_ally(racer, target, all_racers, loop_len)
	var target_near_wall: bool = (target.lateral - bounds.x < 1.25) or (bounds.y - target.lateral < 1.25)

	if _try_brake_check(racer, target, ds, lat_diff, bounds, heat, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	if _try_close_quarters_maneuver(racer, target, ally, ds, lat_diff, bounds, target_near_wall, car_scale, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	if _try_dive_bomb(racer, target, ds, bounds, heat, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	_evaluate_intercept(ctx, target, ds, bounds, out_input)
	_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)


static func _try_brake_check(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ds: float,
	lat_diff: float,
	bounds: Vector2,
	heat: RuleTypes.PursuitHeatProfile,
	out_input: SimTypes.ControlInputData
) -> bool:
	if not AiTactics.flags.pursuer_brake_check:
		return false
	if ds >= -0.45 or ds <= -5.5 or absf(lat_diff) >= 1.85:
		return false
	racer.ai_maneuver = MANEUVER_BRAKE_CHECK
	var goal_lat: float = clampf(target.lateral + target.lateral_vel * 0.16, bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.80, 0.36, 3.6, 0.84)
	var pulse_phase: float = fposmod(racer.s * 0.14 + float(absi(racer.id.hash()) % 7) * 0.19, 1.0)
	if absf(lat_diff) < 0.95 and racer.speed > 10.0 and (ds > -2.6 or pulse_phase < heat.brake_check_duty):
		out_input.brake = true
	return true


static func _try_close_quarters_maneuver(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ally: StartingGrid.GridRacerState,
	ds: float,
	lat_diff: float,
	bounds: Vector2,
	target_near_wall: bool,
	car_scale: float,
	out_input: SimTypes.ControlInputData
) -> bool:
	if not AiTactics.flags.pursuer_close_quarters:
		return false
	if ds < -2.5 or ds > 4.6 or absf(lat_diff) >= 3.8:
		return false

	var mid: float = (bounds.x + bounds.y) * 0.5
	var goal_lat: float = clampf(target.lateral, bounds.x, bounds.y)

	# 1. Coordinated 2-cop pincer sandwich: take the OPPOSITE flank from ally.
	if ally != null:
		racer.ai_maneuver = MANEUVER_BLOCK
		var opp_side: float = -1.0 if ally.lateral >= target.lateral else 1.0
		goal_lat = clampf(target.lateral + opp_side * (0.78 * car_scale), bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.85, 0.38, 4.0, 0.86)
		if ds < -0.35 and racer.speed > target.speed + 2.0:
			out_input.brake = true
		elif ds > 0.05:
			out_input.tuck = true
		return true

	# 2. Wall-pin clamp: hold pressure onto the evader's inside flank against the rail.
	if target_near_wall or target.spin_out_timer > 0.05:
		racer.ai_maneuver = MANEUVER_BLOCK
		var wall_side: float = 1.0 if target.lateral >= mid else -1.0
		goal_lat = clampf(target.lateral - wall_side * (0.50 * car_scale), bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.95, 0.38, 4.2, 0.88)
		if ds < -0.35 and racer.speed > target.speed + 2.0:
			out_input.brake = true
		elif ds > 0.05:
			out_input.tuck = true
		return true

	# 3. True 2-phase rear-quarter PIT maneuver pushing evader toward the nearer rail.
	if ds >= 0.15 and ds <= 4.4:
		racer.ai_maneuver = MANEUVER_PIT
		var pit_side: float = -1.0 if target.lateral >= mid else 1.0
		var side_room: float = (target.lateral - bounds.x) if pit_side < 0.0 else (bounds.y - target.lateral)
		if side_room < 0.9 * car_scale:
			pit_side = -pit_side
		if ds > 1.25:
			# Phase A: align alongside target's rear quarter.
			goal_lat = clampf(target.lateral + pit_side * (0.82 * car_scale), bounds.x, bounds.y)
			out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.65, 0.36, 3.8, 0.82)
		else:
			# Phase B: snap decisively through the rear quarter to spin out the target.
			goal_lat = clampf(target.lateral - pit_side * (0.55 * car_scale), bounds.x, bounds.y)
			out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 2.40, 0.38, 4.8, 0.96)
		out_input.tuck = true
		return true

	# 4. Side-by-side squeeze / blocking fallback.
	racer.ai_maneuver = MANEUVER_BLOCK
	goal_lat = clampf(target.lateral + target.lateral_vel * 0.12, bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.65, 0.36, 3.8, 0.82)
	if ds > 0.05:
		out_input.tuck = true
	return true


static func _try_dive_bomb(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ds: float,
	bounds: Vector2,
	heat: RuleTypes.PursuitHeatProfile,
	out_input: SimTypes.ControlInputData
) -> bool:
	if not AiTactics.flags.pursuer_dive_bomb:
		return false
	if heat.dive_bomb_chance <= 0.001 or ds <= 2.0 or ds >= 18.0:
		return false
	var bucket: int = int(floor(racer.s / 24.0))
	if AiSteering.deterministic_roll01(racer, bucket) >= heat.dive_bomb_chance:
		return false
	racer.ai_maneuver = MANEUVER_DIVE_BOMB
	var dive_lead_lat: float = clampf(target.lateral + target.lateral_vel * 0.14, bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, dive_lead_lat, 1.50, 0.36, 3.8, 0.80)
	out_input.tuck = true
	return true


static func _evaluate_intercept(
	ctx: AiContext,
	target: StartingGrid.GridRacerState,
	ds: float,
	bounds: Vector2,
	out_input: SimTypes.ControlInputData
) -> void:
	if not AiTactics.flags.pursuer_intercept:
		return
	var racer := ctx.racer
	racer.ai_maneuver = MANEUVER_INTERCEPT
	var pred_lat: float = clampf(target.lateral + target.lateral_vel * clampf(ds * 0.022, 0.0, 0.24), bounds.x, bounds.y)
	if ds > 7.0 and racer.booster_cooldown <= 0.0 and ctx.course != null and not ctx.course.hazards.is_empty():
		var bh := TrackHazards.find_next_hazard_of_kind(ctx.course, racer.s, 28.0, BoosterGateHazard.KIND)
		if bh != null:
			var b_lat: float = (bh.lat_left + bh.lat_right) * 0.5
			if b_lat >= bounds.x and b_lat <= bounds.y and absf(b_lat - pred_lat) < 2.6:
				pred_lat = lerpf(pred_lat, b_lat, 0.65)
	var far_scale: float = clampf(1.0 - (ds - 14.0) / 36.0, 0.45, 1.0)
	var max_lat: float = 3.6 * far_scale
	var max_st: float = 0.80 * far_scale
	var intercept_steer: float = AiSteering.steer_toward_lat(racer, pred_lat, 1.25, 0.36, max_lat, max_st)
	if ds > 4.0:
		var crowd_steer: float = AiSteering.compute_crowd_gap_steer(ctx, target, bounds)
		if absf(crowd_steer) > 0.12:
			intercept_steer = lerpf(intercept_steer, crowd_steer, 0.50)
	out_input.steer = clampf(intercept_steer, -max_st, max_st)
	if ds > 0.8 and ds < 78.0:
		out_input.tuck = true


static func _pick_target(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	loop_len: float,
	_heat: RuleTypes.PursuitHeatProfile
) -> StartingGrid.GridRacerState:
	var n: int = all_racers.size()
	var racer_idx: int = -1
	for j in range(n):
		if all_racers[j] == racer:
			racer_idx = j
			break

	var crowd_penalty_m: float = 12.0
	var best_idx: int = -1
	var best_score: float = INF
	var target: StartingGrid.GridRacerState = null

	for i in range(n):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if not _is_valid_target(racer, cand):
			continue
		var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
		var closer_allies: int = 0
		for j in range(n):
			var ally := all_racers[j] as StartingGrid.GridRacerState
			if ally == null or ally == racer or not RuleTypes.is_pursuer_role(ally.role_id):
				continue
			if ally.eliminated or ally.finished or ally.in_ocean or ally.respawning or ally.waiting_to_start:
				continue
			if ally.target_racer_index != i:
				continue
			var ally_ds_abs: float = absf(SpatialIndex.signed_s_delta(ally.s, cand.s, loop_len))
			if ally_ds_abs < ds_abs - 0.01 or (absf(ally_ds_abs - ds_abs) <= 0.01 and j < racer_idx):
				closer_allies += 1
		var lat_cost: float = absf(cand.lateral - racer.lateral) * 1.6
		var sticky_bonus: float = -10.0 if i == racer.target_racer_index else 0.0
		var score: float = ds_abs + lat_cost + float(closer_allies) * crowd_penalty_m + sticky_bonus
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


static func _apply_friendly_fire_guard(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	loop_len: float,
	bounds: Vector2,
	car_scale: float,
	out_input: SimTypes.ControlInputData
) -> void:
	if not AiTactics.flags.friendly_fire_guard:
		return
	var min_ally_gap: float = 1.25 * car_scale
	var ahead_lat_band: float = 1.15 * car_scale
	var side_lat_band: float = 1.40 * car_scale

	var closest_ahead: StartingGrid.GridRacerState = null
	var closest_ahead_ds: float = 6.5
	var closest_side: StartingGrid.GridRacerState = null
	var closest_side_gap: float = side_lat_band

	for i in range(all_racers.size()):
		var ally := all_racers[i] as StartingGrid.GridRacerState
		if ally == null or ally == racer or not RuleTypes.is_pursuer_role(ally.role_id):
			continue
		if ally.waiting_to_start or ally.in_ocean or ally.in_water or ally.respawning or ally.eliminated or ally.finished:
			continue
		var ds: float = SpatialIndex.signed_s_delta(racer.s, ally.s, loop_len)
		if ds < -2.6 or ds > 7.5:
			continue
		var abs_dlat: float = absf(ally.lateral - racer.lateral)
		if abs_dlat >= 1.85 * car_scale:
			continue
		if ds > 0.35 and ds < closest_ahead_ds and abs_dlat < ahead_lat_band:
			closest_ahead = ally
			closest_ahead_ds = ds
		if ds >= -2.5 and ds <= 2.5 and abs_dlat < closest_side_gap:
			closest_side = ally
			closest_side_gap = abs_dlat

	# Ally ahead in our lane: cleanly steer around on the side with more room.
	if closest_ahead != null:
		var room_r: float = bounds.y - closest_ahead.lateral
		var room_l: float = closest_ahead.lateral - bounds.x
		var pass_dir: float = -1.0 if closest_ahead.lateral > racer.lateral else 1.0
		if pass_dir > 0.0 and room_r < min_ally_gap:
			pass_dir = -1.0
		elif pass_dir < 0.0 and room_l < min_ally_gap:
			pass_dir = 1.0
		var pass_lat: float = clampf(closest_ahead.lateral + pass_dir * min_ally_gap, bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, pass_lat, 1.55, 0.38, 3.6, 0.82)
		if closest_ahead_ds < 2.4:
			out_input.tuck = false

	# Ally side-by-side: enforce hard minimum lateral separation so cops never slam each other.
	if closest_side != null:
		var away: float = -1.0 if closest_side.lateral >= racer.lateral else 1.0
		var sep_lat: float = clampf(closest_side.lateral + away * min_ally_gap, bounds.x, bounds.y)
		var sep_steer: float = AiSteering.steer_toward_lat(racer, sep_lat, 1.75, 0.38, 3.8, 0.86)
		if away > 0.0:
			out_input.steer = maxf(out_input.steer, sep_steer)
		else:
			out_input.steer = minf(out_input.steer, sep_steer)


static func _is_valid_target(
	pursuer: StartingGrid.GridRacerState,
	cand: StartingGrid.GridRacerState
) -> bool:
	if cand == null or cand == pursuer:
		return false
	if RuleTypes.is_pursuer_role(cand.role_id):
		return false
	if pursuer.team_id != 0 and cand.team_id == pursuer.team_id:
		return false
	if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
		return false
	return true
