class_name AiSurvival extends RefCounted
## Pure RefCounted Priority-1 survival layer (cutouts & road narrowings)
## and Priority-3 smooth magnetic interval clamping for tactical steering outputs.
## Never peeks at private TrackHazards cache arrays.


static func apply_override(
	ctx: AiContext,
	out_input: SimTypes.ControlInputData
) -> bool:
	if ctx.course == null:
		return false
	if not AiTactics.flags.survival_narrowing and not AiTactics.flags.survival_cutout:
		return false
	var racer := ctx.racer
	var car_half_w: float = maxf(0.32, ctx.course.car_width_meters * 0.5 + 0.10)
	var safe_info := TrackHazards.find_safe_corridor_ahead(
		ctx.course, racer.s, ctx.look_dist, racer.lateral, car_half_w, racer.lateral_vel
	)
	if safe_info.y <= 0.01:
		return false

	if not ctx.has_cutouts_ahead:
		if not AiTactics.flags.survival_narrowing:
			return false
		_apply_narrowing_funnel(racer, safe_info.x, out_input)
		return true

	if not AiTactics.flags.survival_cutout:
		return false
	_apply_cutout_avoidance(ctx, safe_info.x, safe_info.z, out_input)
	return true


static func _apply_narrowing_funnel(
	racer: StartingGrid.GridRacerState,
	safe_lat: float,
	out_input: SimTypes.ControlInputData
) -> void:
	# Smooth critically-damped narrowing funnel: glides cars into narrowings
	# without whipping sideways into neighbors or guardrails.
	out_input.steer = AiSteering.steer_toward_lat(racer, safe_lat, 0.90, 0.34, 2.2, 0.58)


static func _apply_cutout_avoidance(
	ctx: AiContext,
	safe_lat: float,
	nearest_ds: float,
	out_input: SimTypes.ControlInputData
) -> void:
	var racer := ctx.racer
	var lat_err: float = safe_lat - racer.lateral
	# Distance-scaled critically-damped steering glides early when a hazard is far
	# ahead (30m+) and escalates smoothly as it approaches.
	var proximity: float = clampf(1.0 - (nearest_ds - 4.0) / 28.0, 0.0, 1.0)
	var urgency_gain: float = lerpf(0.65, 2.4, proximity)
	var max_lat_spd: float = lerpf(1.6, 5.2, proximity)
	var steer_cap: float = lerpf(0.24, 0.95, proximity)
	out_input.steer = AiSteering.steer_toward_lat(racer, safe_lat, urgency_gain, 0.40, max_lat_spd, steer_cap)
	out_input.tuck = false
	var brake_window: float = clampf(racer.speed * 1.35, 20.0, 38.0)
	var safe_weave_spd: float = clampf(13.5 - absf(lat_err) * 2.2, 5.5, 12.0)
	if nearest_ds < brake_window and absf(lat_err) > 0.22 and racer.speed > safe_weave_spd:
		out_input.brake = true
	elif nearest_ds < 24.0 and ctx.course.samples.size() > 0:
		TrackGeometry.sample_track_scalars_at_s_into(ctx.course, racer.s, ctx.lookahead_sample)
		var curv_abs: float = absf(ctx.lookahead_sample.curvature_lateral)
		if curv_abs > 0.012:
			var max_curve_spd: float = sqrt(15.0 / (curv_abs * 0.56))
			if racer.speed > max_curve_spd:
				out_input.brake = true


## Smooth magnetic interval bumper keeping tactical steering inside the contiguous
## cutout-free corridor without any binary flip-flop against role tactics.
static func clamp_steer_to_safe_interval(
	ctx: AiContext,
	out_input: SimTypes.ControlInputData
) -> void:
	if not AiTactics.flags.survival_edge_clamp or not ctx.has_cutouts_ahead:
		return
	var racer := ctx.racer
	if absf(out_input.steer) < 0.03 and absf(racer.lateral_vel) < 0.15:
		return
	var car_half_w: float = maxf(0.32, ctx.course.car_width_meters * 0.5 + 0.10) if ctx.course != null else 0.46
	var bounds := AiSteering.sample_safe_bounds(ctx, racer.s + 2.0, car_half_w)
	var interval := TrackHazards.get_safe_interval_ahead(
		ctx.course, racer.s, ctx.look_dist, racer.lateral, bounds.x, bounds.y, car_half_w
	)
	var safe_lo: float = interval.x
	var safe_hi: float = interval.y
	const BUFFER_M: float = 1.05
	var steer: float = out_input.steer

	# Right safe edge bumper: smoothly cap outward velocity & steer as car nears safe_hi.
	var lead_t: float = clampf(0.28 + racer.speed * 0.006, 0.28, 0.48)
	var room_hi: float = safe_hi - racer.lateral
	if steer > 0.0 or racer.lateral_vel > 0.15:
		var projected_room_hi: float = room_hi - maxf(0.0, racer.lateral_vel) * lead_t
		if projected_room_hi < BUFFER_M:
			var edge_w: float = clampf(1.0 - projected_room_hi / BUFFER_M, 0.0, 1.0)
			var max_right_lv: float = maxf(0.0, room_hi * 1.45)
			var guard_steer: float = clampf((max_right_lv - racer.lateral_vel) * 0.36, -0.78, 0.0)
			if steer > guard_steer:
				steer = lerpf(steer, guard_steer, edge_w)

	# Left safe edge bumper: symmetric smooth cap against safe_lo.
	var room_lo: float = racer.lateral - safe_lo
	if steer < 0.0 or racer.lateral_vel < -0.15:
		var projected_room_lo: float = room_lo - maxf(0.0, -racer.lateral_vel) * lead_t
		if projected_room_lo < BUFFER_M:
			var edge_w_l: float = clampf(1.0 - projected_room_lo / BUFFER_M, 0.0, 1.0)
			var max_left_lv: float = -maxf(0.0, room_lo * 1.45)
			var guard_steer_l: float = clampf((max_left_lv - racer.lateral_vel) * 0.36, 0.0, 0.78)
			if steer < guard_steer_l:
				steer = lerpf(steer, guard_steer_l, edge_w_l)

	out_input.steer = steer
