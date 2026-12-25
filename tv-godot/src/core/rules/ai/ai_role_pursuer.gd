class_name AiRolePursuer extends RefCounted
## Pure RefCounted pursuer/cop AI role tactic.
## Features target-spreading pursuit, flanking/pinch blocking, rear-quarter PITs,
## brake-checks, Heat-gated dive-bombs, and smooth cop friendly-fire avoidance.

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
	var bounds := AiSteering.sample_safe_bounds(ctx, racer.s + 2.0, 0.52)
	var ally := _find_flanking_ally(racer, target, all_racers, loop_len)
	var target_near_wall: bool = (target.lateral - bounds.x < 1.25) or (bounds.y - target.lateral < 1.25)

	if _try_brake_check(racer, target, ds, lat_diff, bounds, heat, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, out_input)
		return

	if _try_close_quarters_maneuver(racer, target, ally, ds, lat_diff, bounds, target_near_wall, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, out_input)
		return

	if _try_dive_bomb(racer, target, ds, bounds, heat, out_input):
		_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, out_input)
		return

	_evaluate_intercept(ctx, target, ds, bounds, out_input)
	_apply_friendly_fire_guard(racer, all_racers, loop_len, bounds, out_input)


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
	if ds >= -0.55 or ds <= -heat.brake_check_window or absf(lat_diff) >= 1.45:
		return false
	racer.ai_maneuver = MANEUVER_BRAKE_CHECK
	var goal_lat: float = clampf(target.lateral, bounds.x, bounds.y)
	out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.45, 0.36, 3.0, 0.72)
	var pulse_phase: float = fposmod(racer.s * 0.14 + float(absi(racer.id.hash()) % 7) * 0.19, 1.0)
	if absf(lat_diff) < 0.72 and pulse_phase < heat.brake_check_duty and racer.speed > 13.0:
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
	out_input: SimTypes.ControlInputData
) -> bool:
	if not AiTactics.flags.pursuer_close_quarters:
		return false
	if ds < -2.5 or ds > 4.5 or absf(lat_diff) >= 3.6:
		return false
	var goal_lat: float = clampf(target.lateral, bounds.x, bounds.y)
	if ally != null or target_near_wall:
		racer.ai_maneuver = MANEUVER_BLOCK
		var wall_side: float = 1.0 if target.lateral >= (bounds.x + bounds.y) * 0.5 else -1.0
		var box_side: float = wall_side
		if ally != null:
			box_side = -1.0 if ally.lateral >= target.lateral else 1.0
		goal_lat = clampf(target.lateral - box_side * 0.35, bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.65, 0.38, 3.8, 0.80)
	elif absf(lat_diff) >= 1.35:
		racer.ai_maneuver = MANEUVER_BLOCK
		goal_lat = clampf(target.lateral + target.lateral_vel * 0.12, bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.55, 0.36, 3.6, 0.78)
	else:
		racer.ai_maneuver = MANEUVER_PIT
		if absf(lat_diff) <= 0.10:
			var push_sign: float = 1.0 if target.lateral >= (bounds.x + bounds.y) * 0.5 else -1.0
			goal_lat = clampf(target.lateral + push_sign * 0.65, bounds.x, bounds.y)
		out_input.steer = AiSteering.steer_toward_lat(racer, goal_lat, 1.75, 0.38, 3.8, 0.82)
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
	var far_scale: float = clampf(1.0 - (ds - 14.0) / 36.0, 0.35, 1.0)
	var max_lat: float = 3.2 * far_scale
	var max_st: float = 0.72 * far_scale
	var intercept_steer: float = AiSteering.steer_toward_lat(racer, pred_lat, 1.15, 0.36, max_lat, max_st)
	if ds > 4.0:
		var crowd_steer: float = AiSteering.compute_crowd_gap_steer(ctx, target, bounds)
		if absf(crowd_steer) > 0.12:
			intercept_steer = lerpf(intercept_steer, crowd_steer, 0.55)
	out_input.steer = clampf(intercept_steer, -max_st, max_st)
	if ds > 0.8 and ds < 68.0:
		out_input.tuck = true


static func _pick_target(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	loop_len: float,
	heat: RuleTypes.PursuitHeatProfile
) -> StartingGrid.GridRacerState:
	var n: int = all_racers.size()
	var racer_idx: int = -1
	for j in range(n):
		if all_racers[j] == racer:
			racer_idx = j
			break

	var crowd_penalty_m: float = 24.0 if heat.level <= 2 else (14.0 if heat.level == 3 else 7.0)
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
		var lat_cost: float = absf(cand.lateral - racer.lateral) * 1.8
		var sticky_bonus: float = -12.0 if i == racer.target_racer_index else 0.0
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
	out_input: SimTypes.ControlInputData
) -> void:
	if not AiTactics.flags.friendly_fire_guard:
		return
	const LAT_RANGE: float = 1.65
	var steer_push: float = 0.0
	var blocking_ally_ahead: bool = false
	for i in range(all_racers.size()):
		var ally := all_racers[i] as StartingGrid.GridRacerState
		if ally == null or ally == racer or not RuleTypes.is_pursuer_role(ally.role_id):
			continue
		if ally.waiting_to_start or ally.in_ocean or ally.in_water or ally.respawning or ally.eliminated or ally.finished:
			continue
		var ds: float = SpatialIndex.signed_s_delta(racer.s, ally.s, loop_len)
		if ds < -3.0 or ds > 6.2:
			continue
		var dlat: float = ally.lateral - racer.lateral
		var abs_dlat: float = absf(dlat)
		if abs_dlat >= LAT_RANGE:
			continue
		# Smoothstep ramp from 0.0 at 1.65m to 0.55 at 0.70m (no cliff jump, firm close separation).
		var prox: float = clampf((LAT_RANGE - abs_dlat) / 0.95, 0.0, 1.0)
		var lat_w: float = prox * prox * (3.0 - 2.0 * prox)
		var long_w: float = 1.0
		if ds < -1.0:
			long_w = clampf((ds + 3.0) / 2.0, 0.0, 1.0)
		elif ds > 3.6:
			long_w = clampf((6.2 - ds) / 2.6, 0.0, 1.0)
		var away: float = -1.0 if dlat >= 0.0 else 1.0
		# Damp push if already separating laterally.
		var sep_spd: float = (racer.lateral_vel - ally.lateral_vel) * away
		var sep_fade: float = clampf(1.0 - sep_spd / 2.0, 0.15, 1.0)
		# Never shove an ally straight into a guardrail.
		var wall_room: float = (bounds.y - racer.lateral) if away > 0.0 else (racer.lateral - bounds.x)
		var wall_fade: float = clampf(wall_room / 0.85, 0.0, 1.0)
		steer_push += away * lat_w * long_w * sep_fade * wall_fade * 0.55
		if ds > 0.35 and ds < 3.2 and abs_dlat < 0.92:
			blocking_ally_ahead = true

	if absf(steer_push) > 0.01:
		out_input.steer = clampf(out_input.steer + clampf(steer_push, -0.58, 0.58), -0.92, 0.92)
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
