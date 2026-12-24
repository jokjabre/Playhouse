class_name AiRoleStandard extends RefCounted
## Pure RefCounted standard/lightweight AI role tactics:
## neutral, drifter, overtaker, aggressive.


static func evaluate_neutral(_ctx: AiContext, _out_input: SimTypes.ControlInputData) -> void:
	pass


static func evaluate_drifter(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	if ctx.course == null or ctx.course.samples.is_empty():
		return
	var racer := ctx.racer
	var look_s: float = racer.s + clampf(racer.speed * 0.45, 5.0, 14.0)
	if ctx.course.is_closed_loop and ctx.course.total_length > 1e-4:
		look_s = fposmod(look_s, ctx.course.total_length)
	TrackGeometry.sample_track_at_s_into(ctx.course, look_s, ctx.lookahead_sample)
	var curv: float = ctx.lookahead_sample.curvature_lateral
	if absf(curv) > 0.008:
		out_input.steer = clampf(curv * 20.0, -1.0, 1.0)


static func evaluate_overtaker(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	var bounds := AiSteering.sample_safe_bounds(ctx, ctx.racer.s + 2.5, 0.52)
	var crowd_steer: float = AiSteering.compute_crowd_gap_steer(ctx, null, bounds)
	if absf(crowd_steer) > 0.06:
		out_input.steer = crowd_steer
		out_input.tuck = true


static func evaluate_aggressive(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	var racer := ctx.racer
	var all_racers := ctx.all_racers
	var loop_len := ctx.loop_len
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
