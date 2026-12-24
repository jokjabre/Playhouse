class_name AiRoleEvader extends RefCounted
## Pure RefCounted evader AI role tactic.
## Scans for nearby threats, escapes away from the nearest threat while
## keeping within the safe corridor, and weaves around non-threat traffic.


static func evaluate(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	var racer := ctx.racer
	var all_racers := ctx.all_racers
	var loop_len := ctx.loop_len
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

	var bounds := AiSteering.sample_safe_bounds(ctx, racer.s + 2.0, 0.56)
	var crowd_steer: float = AiSteering.compute_crowd_gap_steer(ctx, null, bounds)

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
		if ctx.course == null or TrackHazards.is_course_span_clear(ctx.course, racer.s, ctx.look_dist, escape_lat):
			desired_lat = escape_lat
	var evade_steer: float = clampf((desired_lat - racer.lateral) * 1.65, -1.0, 1.0)
	if absf(crowd_steer) > 0.25 and best_dist > 3.5:
		out_input.steer = clampf(lerpf(evade_steer, crowd_steer, 0.55), -1.0, 1.0)
	else:
		out_input.steer = evade_steer
	out_input.tuck = best_dist < 14.0
