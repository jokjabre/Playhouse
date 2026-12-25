class_name AiRolePursuer extends RefCounted
## Pure RefCounted pursuer/cop AI role tactic.
## Features target-spreading pursuit, flanking/pinch blocking, rear-quarter PITs,
## brake-checks, Heat-gated dive-bombs, and strict cop friendly-fire avoidance.

const MANEUVER_INTERCEPT: int = 0
const MANEUVER_PIT: int = 1
const MANEUVER_BRAKE_CHECK: int = 2
const MANEUVER_BLOCK: int = 3
const MANEUVER_DIVE_BOMB: int = 4

static var _ally_target_counts: PackedInt32Array = PackedInt32Array()


static func evaluate(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	var racer := ctx.racer
	var all_racers := ctx.all_racers
	var loop_len := ctx.loop_len
	var heat := RuleTypes.get_heat_profile(racer.ai_heat_level)
	var target: StartingGrid.GridRacerState = _pick_target(racer, all_racers, loop_len, heat)
	if target == null:
		racer.ai_maneuver = MANEUVER_INTERCEPT
		return

	var ds: float = SpatialIndex.signed_s_delta(racer.s, target.s, loop_len)
	var lat_diff: float = target.lateral - racer.lateral
	var bounds := AiSteering.sample_safe_bounds(ctx, racer.s + 2.0, 0.50)
	var ally := _find_flanking_ally(racer, target, all_racers, loop_len)
	var target_near_wall: bool = (target.lateral - bounds.x < 1.25) or (bounds.y - target.lateral < 1.25)

	if _try_brake_check(racer, target, ds, lat_diff, heat, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, out_input)
		return

	if _try_close_quarters_maneuver(racer, target, ally, ds, lat_diff, bounds, target_near_wall, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, out_input)
		return

	if _try_dive_bomb(racer, target, ds, bounds, heat, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, out_input)
		return

	_evaluate_intercept(ctx, target, ds, bounds, out_input)
	_apply_friendly_fire_guard(racer, all_racers, loop_len, out_input)


static func _try_brake_check(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ds: float,
	lat_diff: float,
	heat: RuleTypes.PursuitHeatProfile,
	out_input: SimTypes.ControlInputData
) -> bool:
	if ds >= -0.55 or ds <= -heat.brake_check_window or absf(lat_diff) >= 1.45:
		return false
	racer.ai_maneuver = MANEUVER_BRAKE_CHECK
	out_input.steer = clampf(lat_diff * 2.1, -1.0, 1.0)
	var pulse_phase: float = fposmod(racer.s * 0.14 + float(absi(racer.id.hash()) % 7) * 0.19, 1.0)
	if absf(lat_diff) < 0.72 and pulse_phase < heat.brake_check_duty and racer.speed > 13.0:
		out_input.brake = true
		var cut_sign: float = -1.0 if target.lateral > racer.lateral else 1.0
		if absf(lat_diff) < 0.28:
			out_input.steer = clampf(out_input.steer + cut_sign * 0.42, -1.0, 1.0)
	return true


static func _try_close_quarters_maneuver(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ally: StartingGrid.GridRacerState,
	ds: float,
	lat_diff: float,
	bounds: Vector2,
	target_near_wall: bool,
	out_input: SimTypes.ControlInputData
) -> bool:
	if ds < -2.5 or ds > 4.5 or absf(lat_diff) >= 3.6:
		return false
	var side_sign: float = 1.0 if lat_diff >= 0.0 else -1.0
	if ally != null or target_near_wall:
		racer.ai_maneuver = MANEUVER_BLOCK
		var wall_side: float = 1.0 if target.lateral >= (bounds.x + bounds.y) * 0.5 else -1.0
		var box_side: float = wall_side
		if ally != null:
			box_side = -1.0 if ally.lateral >= target.lateral else 1.0
		var pinch_lat: float = target.lateral - box_side * 0.35
		var pinch_err: float = pinch_lat - racer.lateral
		out_input.steer = clampf(pinch_err * 2.85 + box_side * 0.62, -1.0, 1.0)
	elif absf(lat_diff) >= 1.35:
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
	return true


static func _try_dive_bomb(
	racer: StartingGrid.GridRacerState,
	target: StartingGrid.GridRacerState,
	ds: float,
	bounds: Vector2,
	heat: RuleTypes.PursuitHeatProfile,
	out_input: SimTypes.ControlInputData
) -> bool:
	if heat.dive_bomb_chance <= 0.001 or ds <= 2.0 or ds >= 18.0:
		return false
	var bucket: int = int(floor(racer.s / 24.0))
	if AiSteering.deterministic_roll01(racer, bucket) >= heat.dive_bomb_chance:
		return false
	racer.ai_maneuver = MANEUVER_DIVE_BOMB
	var dive_lead_lat: float = clampf(target.lateral + target.lateral_vel * 0.22, bounds.x, bounds.y)
	out_input.steer = clampf((dive_lead_lat - racer.lateral) * 2.8, -1.0, 1.0)
	out_input.tuck = true
	return true


static func _evaluate_intercept(
	ctx: AiContext,
	target: StartingGrid.GridRacerState,
	ds: float,
	bounds: Vector2,
	out_input: SimTypes.ControlInputData
) -> void:
	var racer := ctx.racer
	racer.ai_maneuver = MANEUVER_INTERCEPT
	var pred_lat: float = clampf(target.lateral + target.lateral_vel * clampf(ds * 0.025, 0.0, 0.35), bounds.x, bounds.y)
	var intercept_steer: float = clampf((pred_lat - racer.lateral) * 1.95, -1.0, 1.0)
	if ds > 4.0:
		var crowd_steer: float = AiSteering.compute_crowd_gap_steer(ctx, target, bounds)
		if absf(crowd_steer) > 0.12:
			intercept_steer = lerpf(intercept_steer, crowd_steer, 0.72)
	out_input.steer = clampf(intercept_steer, -1.0, 1.0)
	if ds > 0.8 and ds < 68.0:
		out_input.tuck = true


static func _pick_target(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	loop_len: float,
	heat: RuleTypes.PursuitHeatProfile
) -> StartingGrid.GridRacerState:
	var n: int = all_racers.size()
	if _ally_target_counts.size() < n:
		_ally_target_counts.resize(n)
	_ally_target_counts.fill(0)
	for j in range(n):
		var ally := all_racers[j] as StartingGrid.GridRacerState
		if ally == null or ally == racer or not RuleTypes.is_pursuer_role(ally.role_id):
			continue
		if ally.eliminated or ally.finished or ally.in_ocean or ally.respawning or ally.waiting_to_start:
			continue
		var t_idx: int = ally.target_racer_index
		if t_idx >= 0 and t_idx < n:
			_ally_target_counts[t_idx] += 1

	var crowd_penalty_m: float = 24.0 if heat.level <= 2 else (14.0 if heat.level == 3 else 7.0)
	var best_idx: int = -1
	var best_score: float = INF
	var target: StartingGrid.GridRacerState = null

	for i in range(n):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if not _is_valid_target(racer, cand):
			continue
		var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len))
		var sticky_bonus: float = -6.0 if i == racer.target_racer_index else 0.0
		var score: float = ds_abs + float(_ally_target_counts[i]) * crowd_penalty_m + sticky_bonus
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


static func _is_valid_target(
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
