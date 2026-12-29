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

	var late_reaction: bool = false
	if (
		ctx.all_racers.size() > 1
		and not RuleTypes.is_pursuer_role(racer.role_id)
		and racer.role_id != "show-solo"
	):
		var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters)
		var skill_norm: float = clampf((racer.ai_skill - 0.88) / 0.14, 0.0, 1.0)
		var has_side_pressure: bool = false
		for i in range(ctx.all_racers.size()):
			var cand := ctx.all_racers[i] as StartingGrid.GridRacerState
			if cand == null or cand == racer:
				continue
			if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
				continue
			var ds_abs: float = absf(SpatialIndex.signed_s_delta(racer.s, cand.s, ctx.loop_len))
			if ds_abs < 2.6 and absf(cand.lateral - racer.lateral) < 1.35 * car_scale:
				has_side_pressure = true
				break
		var hz_bucket: int = int(floor((racer.s + safe_info.z) / 22.0))
		var roll: float = AiSteering.deterministic_roll01(racer, hz_bucket ^ 0x51A3)
		var mistake_chance: float = lerpf(0.06, 0.22, racer.ai_aggression * 0.70 + (1.0 - skill_norm) * 0.30) + (0.12 if has_side_pressure else 0.0)
		if roll < mistake_chance:
			if safe_info.z > lerpf(7.0, 12.5, 1.0 - racer.ai_aggression):
				return false
			late_reaction = true

	_apply_cutout_avoidance(ctx, safe_info.x, safe_info.z, out_input, late_reaction)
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
	out_input: SimTypes.ControlInputData,
	late_reaction: bool = false
) -> void:
	var racer := ctx.racer
	var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters)
	var car_half_w: float = maxf(0.32, ctx.course.car_width_meters * 0.5 + 0.10)
	var target_lat: float = safe_lat

	# Stagger drivers across the safe shoulder and shift 2-wide around cars ahead.
	var bounds := AiSteering.sample_safe_bounds(ctx, racer.s + 2.0, car_half_w)
	var seg := TrackHazards.get_safe_interval_ahead(
		ctx.course, racer.s, ctx.look_dist, safe_lat, bounds.x, bounds.y, car_half_w
	)
	var seg_lo: float = seg.x
	var seg_hi: float = seg.y
	var seg_w: float = seg_hi - seg_lo
	if seg_w > 1.0:
		target_lat = clampf(
			safe_lat + racer.ai_preferred_line * minf(0.85, seg_w * 0.32),
			seg_lo,
			seg_hi
		)
		var occupy_thresh: float = 0.95 * car_scale
		for i in range(ctx.all_racers.size()):
			var cand := ctx.all_racers[i] as StartingGrid.GridRacerState
			if cand == null or cand == racer:
				continue
			if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
				continue
			var ds: float = SpatialIndex.signed_s_delta(racer.s, cand.s, ctx.loop_len)
			if ds > 0.6 and ds < 8.5 and absf(cand.lateral - target_lat) < occupy_thresh:
				var room_r: float = seg_hi - target_lat
				var room_l: float = target_lat - seg_lo
				var shift_dir: float = 1.0 if room_r >= room_l else -1.0
				target_lat = clampf(target_lat + shift_dir * occupy_thresh, seg_lo, seg_hi)
				break

	var lat_err: float = target_lat - racer.lateral
	# Early confident glide that smoothly escalates without last-second snapping.
	var proximity: float = clampf(1.0 - (nearest_ds - 6.0) / 36.0, 0.0, 1.0)
	var urgency_gain: float = lerpf(0.95, 2.15, proximity)
	var max_lat_spd: float = lerpf(2.2, 4.6, proximity)
	var steer_cap: float = lerpf(0.46, 0.90, proximity) * (0.74 if late_reaction else 1.0)
	out_input.steer = AiSteering.steer_toward_lat(racer, target_lat, urgency_gain, 0.40, max_lat_spd, steer_cap)
	out_input.tuck = false

	if late_reaction:
		return
	var caution: float = clampf(1.0 - racer.ai_aggression, 0.0, 1.0)
	if nearest_ds < 14.0 and absf(lat_err) > 0.80 and racer.speed > lerpf(19.5, 14.5, caution):
		out_input.brake = true
	elif nearest_ds < 16.0 and ctx.course.samples.size() > 0:
		TrackGeometry.sample_track_scalars_at_s_into(ctx.course, racer.s, ctx.lookahead_sample)
		var curv_abs: float = absf(ctx.lookahead_sample.curvature_lateral)
		if curv_abs > 0.020:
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
	const BUFFER_M: float = 0.78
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
