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
		ctx.course, racer.s, ctx.look_dist, racer.lateral, 0.46
	)
	var urgency: float = safe_info.y
	if urgency <= 0.01:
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
	# without overshooting or launching cars sideways off nearby ramps.
	var urgency_gain: float = lerpf(1.05, 1.55, clampf(1.0 - (nearest_ds - 4.0) / 24.0, 0.0, 1.0))
	var max_lat_spd: float = lerpf(2.4, 3.6, clampf(1.0 - (nearest_ds - 4.0) / 24.0, 0.0, 1.0))
	var target_cut_lv: float = clampf(lat_err * urgency_gain, -max_lat_spd, max_lat_spd)
	out_input.steer = clampf((target_cut_lv - racer.lateral_vel) * 0.55, -0.92, 0.92)
	out_input.tuck = false
	if nearest_ds < 18.0 and absf(lat_err) > 0.28 and racer.speed > 11.0:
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
