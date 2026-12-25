class_name AiSurvival extends RefCounted
## Pure RefCounted Priority-1 survival layer (cutouts & road narrowings)
## and Priority-3 safety clamping for tactical steering outputs.
## Never peeks at private TrackHazards cache arrays.


static func apply_override(
	ctx: AiContext,
	out_input: SimTypes.ControlInputData
) -> bool:
	if ctx.course == null:
		return false
	var racer := ctx.racer
	var safe_info := TrackHazards.find_safe_corridor_ahead(
		ctx.course, racer.s, ctx.look_dist, racer.lateral, 0.46, racer.lateral_vel
	)
	var urgency: float = safe_info.y
	if urgency <= 0.01:
		# If currently clear of cutouts but sliding sideways toward one ahead, arrest the drift early
		# before the car crosses the cutout margin and runs out of time to recover.
		if ctx.has_cutouts_ahead and absf(racer.lateral_vel) > 0.25:
			var lead_t: float = clampf(0.35 + racer.speed * 0.008, 0.35, 0.60)
			var proj_lat: float = racer.lateral + racer.lateral_vel * lead_t
			var proj_info := TrackHazards.find_safe_corridor_ahead(
				ctx.course, racer.s, ctx.look_dist, proj_lat, 0.46, racer.lateral_vel
			)
			if proj_info.y > 0.01:
				var stop_err: float = racer.lateral - proj_lat
				out_input.steer = clampf(stop_err * 1.4 - racer.lateral_vel * 0.55, -1.0, 1.0)
				out_input.tuck = false
				return true
		return false

	var safe_lat: float = safe_info.x
	var nearest_ds: float = safe_info.z
	var lat_err: float = safe_lat - racer.lateral

	if not ctx.has_cutouts_ahead:
		# Smooth critically-damped narrowing funnel: caps lateral speed so cars
		# glide into narrowings without whipping sideways at 5-6 m/s into neighbors.
		var target_lv: float = clampf(lat_err * 0.90, -2.2, 2.2)
		out_input.steer = clampf((target_lv - racer.lateral_vel) * 0.42, -0.58, 0.58)
		return true

	# Cutout avoidance: critically-damped PD steering locks onto the safe lane
	# and brakes proportionally to lateral weave distance so cars stay maneuverable
	# through dense hole/broken-track sections without dropping into endless loops.
	var proximity: float = clampf(1.0 - (nearest_ds - 4.0) / 26.0, 0.0, 1.0)
	var urgency_gain: float = lerpf(1.6, 3.0, proximity)
	var max_lat_spd: float = lerpf(3.4, 7.2, proximity)
	var target_cut_lv: float = clampf(lat_err * urgency_gain, -max_lat_spd, max_lat_spd)
	out_input.steer = clampf((target_cut_lv - racer.lateral_vel) * 0.90, -1.0, 1.0)
	out_input.tuck = false
	var brake_window: float = clampf(racer.speed * 1.35, 20.0, 38.0)
	var safe_weave_spd: float = clampf(13.5 - absf(lat_err) * 2.2, 5.5, 12.0)
	if nearest_ds < brake_window and absf(lat_err) > 0.22 and racer.speed > safe_weave_spd:
		out_input.brake = true
	elif nearest_ds < 24.0 and ctx.course.samples.size() > 0:
		TrackGeometry.sample_track_at_s_into(ctx.course, racer.s, ctx.lookahead_sample)
		var curv_abs: float = absf(ctx.lookahead_sample.curvature_lateral)
		if curv_abs > 0.012:
			var max_curve_spd: float = sqrt(15.0 / (curv_abs * 0.56))
			if racer.speed > max_curve_spd:
				out_input.brake = true
	return true


static func clamp_steer_to_safe_interval(
	ctx: AiContext,
	out_input: SimTypes.ControlInputData
) -> void:
	if not ctx.has_cutouts_ahead:
		return
	var racer := ctx.racer
	if absf(out_input.steer) < 0.04 and absf(racer.lateral_vel) < 0.15:
		return
	var pred_lat: float = racer.lateral + out_input.steer * 1.45 + racer.lateral_vel * 0.14
	var clamped_lat: float = TrackHazards.clamp_lat_to_safe_interval(
		ctx.course, ctx.racer.s, ctx.look_dist, racer.lateral, pred_lat, 0.46
	)
	if absf(clamped_lat - pred_lat) > 0.08:
		var safe_err: float = clamped_lat - racer.lateral
		out_input.steer = clampf(safe_err * 2.8 - racer.lateral_vel * 0.22, -1.0, 1.0)
