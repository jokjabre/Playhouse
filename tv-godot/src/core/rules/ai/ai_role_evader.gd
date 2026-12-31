class_name AiRoleEvader extends RefCounted
## Pure RefCounted evader AI role tactic.
## Scans for nearby threats, escapes away smoothly using critically-damped steering
## while staying comfortably inside guardrails, and weaves around non-threat traffic.


static func evaluate(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	var racer := ctx.racer
	var all_racers := ctx.all_racers
	var loop_len := ctx.loop_len
	var nearest_pursuer: StartingGrid.GridRacerState = null
	var best_dist: float = 11.5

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

	var bounds := AiSteering.sample_safe_bounds(ctx, racer.s + 2.0, 0.58)
	var crowd_steer: float = AiSteering.compute_crowd_gap_steer(ctx, null, bounds)

	if nearest_pursuer == null:
		if absf(crowd_steer) > 0.08:
			out_input.steer = crowd_steer
			out_input.tuck = true
		return

	var raw_dlat: float = racer.lateral - nearest_pursuer.lateral
	var lat_gap: float = absf(raw_dlat)
	var urg_dist: float = clampf(1.0 - (best_dist - 2.0) / 9.5, 0.0, 1.0)
	if lat_gap > 2.4 and best_dist > 4.0:
		if absf(crowd_steer) > 0.10:
			out_input.steer = crowd_steer
		out_input.tuck = best_dist < 11.5
		return

	# Keep a comfortable margin inside the guardrails so dodging never slams the wall.
	var wall_bias: float = LabTuning.wall_escape_bias if LabTuning.active else 0.0
	var mid_lat: float = (bounds.x + bounds.y) * 0.5
	var base_pad: float = 0.60 + 0.55 * wall_bias
	var wall_pad: float = minf(base_pad, maxf(0.0, (bounds.y - bounds.x) * (0.16 + 0.10 * clampf(wall_bias, 0.0, 1.5))))
	var inner_lo: float = bounds.x + wall_pad
	var inner_hi: float = bounds.y - wall_pad

	# Deadzone tie-break when directly in line picks the side with more room to the wall.
	var away_sign: float = 1.0 if raw_dlat >= 0.0 else -1.0
	if lat_gap < 0.18:
		away_sign = 1.0 if (inner_hi - racer.lateral) >= (racer.lateral - inner_lo) else -1.0

	var desired_gap: float = lerpf(1.70, 2.35, urg_dist)
	var desired_lat: float
	if away_sign > 0.0:
		var target_r: float = clampf(nearest_pursuer.lateral + desired_gap, inner_lo, inner_hi)
		desired_lat = maxf(racer.lateral, target_r)
	else:
		var target_l: float = clampf(nearest_pursuer.lateral - desired_gap, inner_lo, inner_hi)
		desired_lat = minf(racer.lateral, target_l)

	# Anticipatory juke when the cop telegraphs a lunge alongside.
	if nearest_pursuer.chase_telegraph_timer > 0.0 and best_dist < 4.5 and (bounds.y - bounds.x) > 2.4:
		var wide_side: float = 1.0 if (inner_hi - nearest_pursuer.lateral) >= (nearest_pursuer.lateral - inner_lo) else -1.0
		desired_lat = clampf(nearest_pursuer.lateral + wide_side * 2.4, inner_lo, inner_hi)

	# When pinned near a wall, peel smoothly back toward center track instead of wall-grinding.
	var pinned_left: bool = (racer.lateral <= inner_lo + 0.35 + 0.30 * wall_bias) and away_sign < 0.0
	var pinned_right: bool = (racer.lateral >= inner_hi - 0.35 - 0.30 * wall_bias) and away_sign > 0.0
	var cop_same_lane: bool = lat_gap < (0.70 + 0.85 * wall_bias)
	if (pinned_left or pinned_right) and (cop_same_lane or wall_bias > 0.25) and best_dist < 6.5 and (bounds.y - bounds.x) > 2.4:
		var escape_lat: float = clampf(mid_lat, inner_lo, inner_hi)
		if ctx.course == null or TrackHazards.is_course_span_clear(ctx.course, racer.s, ctx.look_dist, escape_lat):
			desired_lat = lerpf(racer.lateral, escape_lat, clampf(0.35 + 0.20 * urg_dist + 0.22 * wall_bias, 0.0, 0.92))

	var racer_agg: float = LabTuning.racer_aggression if LabTuning.active else 1.0
	var max_lat_spd: float = lerpf(2.4, 3.6, urg_dist) * racer_agg
	var max_steer: float = clampf((0.78 if best_dist < 3.5 else lerpf(0.42, 0.68, urg_dist)) * racer_agg, 0.0, 1.0)
	var kp: float = lerpf(0.95, 1.40, urg_dist) * racer_agg
	var evade_steer: float = AiSteering.steer_toward_lat(racer, desired_lat, kp, 0.38, max_lat_spd, max_steer)
	if absf(crowd_steer) > 0.22 and best_dist > 3.5:
		out_input.steer = clampf(lerpf(evade_steer, crowd_steer, 0.48), -max_steer, max_steer)
	else:
		out_input.steer = evade_steer
	out_input.tuck = best_dist < 12.0 or racer.chase_escape_boost_timer > 0.0
