class_name AiRolePursuer extends RefCounted
## Pure RefCounted relentless tactical pursuer/cop AI role.
## Runs at full aggression from tick 0:
##   - High-speed intercept chase with streamline tuck and turbo bursts
##   - High-force rear rams to disbalance targets
##   - Pass-and-side-ram: clears the lane and slows down strongly when ahead, then slams sideways as target passes
##   - Dive-bombs and decisive zero-friendly-fire ally separation/passing

const MANEUVER_INTERCEPT: int = 0
const MANEUVER_SIDE_RAM: int = 1
const MANEUVER_WAIT_PASS: int = 2
const MANEUVER_BLOCK: int = 3
const MANEUVER_DIVE_BOMB: int = 4
const MANEUVER_REAR_RAM: int = 5

# Legacy compatibility aliases
const MANEUVER_PIT: int = MANEUVER_SIDE_RAM
const MANEUVER_BRAKE_CHECK: int = MANEUVER_WAIT_PASS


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
		out_input.brake = false
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	var ds: float = SpatialIndex.signed_s_delta(racer.s, target.s, loop_len)
	var lat_diff: float = target.lateral - racer.lateral
	var ally := _find_flanking_ally(racer, target, all_racers, loop_len)

	# 0. Post-hit recovery window OR respecting racer recovery grace: open a small gap and skip tuck/ramming.
	if racer.ai_maneuver_cooldown > 0.0 or target.chase_recovery_grace_timer > 0.0:
		_evaluate_post_hit_recovery(ctx, target, ds, bounds, car_scale, out_input)
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	# 1. Racer is passing alongside: strike hard into their side to flip them over.
	if _try_side_ram(ctx, racer, target, ally, ds, lat_diff, bounds, car_scale, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	# 2. Cop is in front: clear the lane and slow down strongly to stay on target.
	if _try_wait_for_pass(ctx, racer, target, ds, lat_diff, bounds, loop_len, car_scale, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	# 3. Cop is close behind: deliver high-force rear ram to disbalance the racer.
	if _try_rear_ram(racer, target, ds, lat_diff, bounds, car_scale, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	# 4. Long-range dive bomb opportunity.
	if _try_dive_bomb(racer, target, ds, bounds, heat, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)
		return

	# 5. Relentless pursuit chase with streamline tuck and turbo bursts.
	_evaluate_intercept(ctx, target, ds, bounds, out_input)
	_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, car_scale, out_input)


static func _evaluate_post_hit_recovery(
	ctx: AiContext,
	target: StartingGrid.GridRacerState,
	ds: float,
	bounds: Vector2,
	car_scale: float,
	out_input: SimTypes.ControlInputData
) -> void:
	var racer := ctx.racer
	racer.ai_maneuver = MANEUVER_INTERCEPT
	out_input.tuck = false
	racer.booster_fx_timer = 0.0

	var sep_side: float = 1.0 if racer.lateral >= target.lateral else -1.0
	var room_side: float = (bounds.y - target.lateral) if sep_side > 0.0 else (target.lateral - bounds.x)
	var wall_bias: float = LabTuning.wall_escape_bias if LabTuning.active else 0.0
	var min_room: float = (1.3 + 0.55 * wall_bias) * car_scale
	if room_side < min_room:
		sep_side = -sep_side
	var sep_dist: float = (1.85 + 0.35 * wall_bias) * car_scale
	var recover_lat: float = clampf(target.lateral + sep_side * sep_dist, bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, recover_lat, 1.45, 0.36, 3.2, 0.78)

	var unsafe_track: bool = ctx.lookahead_sample.is_loop or ctx.lookahead_sample.is_gap
	if not unsafe_track and absf(ds) < 3.8 * car_scale and racer.speed > target.speed - 0.8:
		out_input.brake = true
	else:
		out_input.brake = false


static func _try_side_ram(
	ctx: AiContext,
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ally: StartingGrid.GridRacerState,
	ds: float,
	lat_diff: float,
	bounds: Vector2,
	car_scale: float,
	out_input: SimTypes.ControlInputData
) -> bool:
	if not AiTactics.flags.pursuer_close_quarters:
		return false
	# Tight alongside / passing overlap window so cops ahead transition promptly into wait-for-pass.
	if ds < -1.25 * car_scale or ds > 1.65 * car_scale or absf(lat_diff) >= 3.4 * car_scale:
		return false

	racer.ai_maneuver = MANEUVER_SIDE_RAM
	out_input.brake = false

	# Attack towards the racer's side
	var strike_dir: float = 1.0 if target.lateral >= racer.lateral else -1.0
	# If ally is on the other flank, hold opposite flank for sandwich
	if ally != null and ally.lateral > target.lateral and strike_dir > 0.0:
		strike_dir = -1.0
	elif ally != null and ally.lateral < target.lateral and strike_dir < 0.0:
		strike_dir = 1.0

	# Pre-strike telegraph wind-up: pull slightly wide with a brief flare so viewers anticipate the hit.
	if LabTuning.active and LabTuning.cop_telegraph_sec > 0.01:
		var wall_bias_t: float = LabTuning.wall_escape_bias
		var open_side: float = 1.0 if (bounds.y - target.lateral) >= (target.lateral - bounds.x) else -1.0
		if racer.chase_telegraph_timer > 0.0:
			var wind_lat: float = clampf(target.lateral + racer.chase_telegraph_side * (1.75 * car_scale), bounds.x, bounds.y)
			out_input.steer = AiSteering.steer_toward_lat(racer, wind_lat, 1.85, 0.38, 3.8, 0.85)
			out_input.tuck = false
			out_input.brake = false
			return true
		elif racer.ai_maneuver_timer <= 0.0:
			racer.chase_telegraph_timer = LabTuning.cop_telegraph_sec
			racer.chase_telegraph_side = open_side if wall_bias_t > 0.25 else -strike_dir
			racer.ai_maneuver_timer = LabTuning.cop_telegraph_sec + 0.65
			racer.booster_fx_timer = maxf(racer.booster_fx_timer, 0.28)
			racer.just_boosted = maxf(racer.just_boosted, 0.55)
			LabTuning.telegraph_count += 1
			var start_wind_lat: float = clampf(target.lateral + racer.chase_telegraph_side * (1.75 * car_scale), bounds.x, bounds.y)
			out_input.steer = AiSteering.steer_toward_lat(racer, start_wind_lat, 1.85, 0.38, 3.8, 0.85)
			out_input.tuck = false
			out_input.brake = false
			return true

	# Steer with maximum authority through the racer's flank to destabilize and flip them
	var cop_agg: float = LabTuning.cop_aggression if LabTuning.active else 1.0
	var strike_lat: float = clampf(target.lateral + strike_dir * (0.55 * car_scale), bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, strike_lat, 2.85 * cop_agg, 0.40, 5.5 * cop_agg, minf(1.0, cop_agg))

	# Match target pace when edging ahead alongside so the cop stays glued to the target's door
	# instead of shooting past toward the finish line.
	if ds < -0.20 * car_scale:
		out_input.tuck = false
		racer.booster_fx_timer = 0.0
		var safe_to_slow: bool = not ctx.lookahead_sample.is_loop and not ctx.lookahead_sample.is_gap
		if safe_to_slow and racer.speed > target.speed + 1.8 and absf(lat_diff) >= 0.80 * car_scale:
			out_input.brake = true
	else:
		out_input.tuck = true
	return true


static func _try_wait_for_pass(
	ctx: AiContext,
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ds: float,
	lat_diff: float,
	bounds: Vector2,
	loop_len: float,
	car_scale: float,
	out_input: SimTypes.ControlInputData
) -> bool:
	if not AiTactics.flags.pursuer_wait_pass:
		return false
	# Trigger whenever the cop is ahead of its target (no short cutoff on sprints so the cop never
	# races ahead to the finish line; cap on closed loops so a full-lap gap can wrap instead).
	if ds >= -0.35 * car_scale:
		return false
	if loop_len > 1e-4 and ds < -minf(90.0, loop_len * 0.40):
		return false

	racer.ai_maneuver = MANEUVER_WAIT_PASS
	out_input.tuck = false
	racer.booster_fx_timer = 0.0

	var ahead_dist: float = -ds
	var in_target_lane: bool = absf(lat_diff) < 1.35 * car_scale

	# Clear the racer's lane so the racer can pass freely without blocking
	if in_target_lane:
		var room_l: float = target.lateral - bounds.x
		var room_r: float = bounds.y - target.lateral
		var clear_side: float = 1.0 if room_r > room_l else -1.0
		var wait_lat: float = clampf(target.lateral + clear_side * (1.55 * car_scale), bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, wait_lat, 2.05, 0.38, 4.5, 0.92)
	else:
		# Already in adjacent flank: hold position ready to strike on the side as racer passes
		var ready_side: float = 1.0 if racer.lateral >= target.lateral else -1.0
		var ready_lat: float = clampf(target.lateral + ready_side * (1.28 * car_scale), bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, ready_lat, 1.70, 0.36, 3.8, 0.84)

	# Strongly slow down to let the target catch up and pass, without ever brake-checking
	# directly in front of the racer's nose when close.
	var blocking_nose: bool = ahead_dist < 4.0 * car_scale and absf(lat_diff) < 1.05 * car_scale
	var unsafe_track: bool = ctx.lookahead_sample.is_loop or ctx.lookahead_sample.is_gap
	var wait_t: float = clampf((ahead_dist - 1.0 * car_scale) / (12.0 * car_scale), 0.0, 1.0)
	var wait_brake_scale: float = LabTuning.cop_wait_brake if LabTuning.active else 1.0
	var desired_wait_speed: float = maxf(4.5, target.speed * lerpf(0.74, 0.30, wait_t))
	if wait_brake_scale > 0.05 and not blocking_nose and not unsafe_track and racer.speed > desired_wait_speed:
		out_input.brake = true
	else:
		out_input.brake = false
	return true


static func _try_rear_ram(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ds: float,
	_lat_diff: float,
	bounds: Vector2,
	car_scale: float,
	out_input: SimTypes.ControlInputData
) -> bool:
	# Close pursuit behind racer: lock on for high-force rear strike
	if ds <= 1.65 * car_scale or ds > 5.5 * car_scale:
		return false

	racer.ai_maneuver = MANEUVER_REAR_RAM
	out_input.brake = false
	var cop_agg_r: float = LabTuning.cop_aggression if LabTuning.active else 1.0
	var lead_lat: float = clampf(target.lateral + target.lateral_vel * 0.12, bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, lead_lat, 2.20 * cop_agg_r, 0.38, 4.4 * cop_agg_r, clampf(0.90 * cop_agg_r, 0.0, 1.0))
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
	if heat.dive_bomb_chance <= 0.001 or ds <= 5.5 or ds >= 18.0:
		return false
	var bucket: int = int(floor(racer.s / 24.0))
	if AiSteering.deterministic_roll01(racer, bucket) >= heat.dive_bomb_chance:
		return false
	racer.ai_maneuver = MANEUVER_DIVE_BOMB
	out_input.brake = false
	var dive_lead_lat: float = clampf(target.lateral + target.lateral_vel * 0.14, bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, dive_lead_lat, 1.60, 0.36, 4.0, 0.84)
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
	out_input.brake = false

	var pred_lat: float = clampf(target.lateral + target.lateral_vel * clampf(ds * 0.022, 0.0, 0.24), bounds.x, bounds.y)
	if ds > 7.0 and racer.booster_cooldown <= 0.0 and ctx.course != null and not ctx.course.hazards.is_empty():
		var bh := TrackHazards.find_next_hazard_of_kind(ctx.course, racer.s, 28.0, BoosterGateHazard.KIND)
		if bh != null:
			var b_lat: float = (bh.lat_left + bh.lat_right) * 0.5
			if b_lat >= bounds.x and b_lat <= bounds.y and absf(b_lat - pred_lat) < 2.6:
				pred_lat = lerpf(pred_lat, b_lat, 0.65)

	var far_scale: float = clampf(1.0 - (ds - 14.0) / 36.0, 0.45, 1.0)
	var max_lat: float = 3.8 * far_scale
	var max_st: float = 0.82 * far_scale
	var intercept_steer: float = AiSteering.steer_toward_lat(racer, pred_lat, 1.35, 0.36, max_lat, max_st)
	if ds > 4.0:
		var crowd_steer: float = AiSteering.compute_crowd_gap_steer(ctx, target, bounds)
		if absf(crowd_steer) > 0.12:
			intercept_steer = lerpf(intercept_steer, crowd_steer, 0.50)
	out_input.steer = clampf(intercept_steer, -max_st, max_st)

	# Relentless chase: streamline tuck when behind
	if ds > 0.4:
		out_input.tuck = true

	# Pursuit turbo burst: actively burst towards target to reach racers faster (only when clearly behind)
	var turbo_scale: float = LabTuning.cop_turbo_strength if LabTuning.active else 1.0
	if (
		turbo_scale > 0.01
		and ds > 5.0
		and ds < 45.0
		and racer.booster_cooldown <= 0.0
		and racer.speed > 8.0
		and not racer.airborne
		and not racer.in_water
		and not racer.in_ocean
	):
		racer.speed = minf(44.0, racer.speed + 4.2 * turbo_scale)
		racer.booster_cooldown = 2.4 / clampf(turbo_scale, 0.35, 2.5)
		racer.booster_fx_timer = 0.65
		racer.just_boosted = 1.0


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
