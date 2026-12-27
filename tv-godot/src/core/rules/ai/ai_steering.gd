class_name AiSteering extends RefCounted
## Pure RefCounted reusable steering primitives shared by all AI role tactics.
## Zero per-tick heap allocations.


## Critically/overdamped velocity-tracking steering law toward `target_lat`.
## Because lateral accel scales with Heat (20-30 m/s^2 per unit steer) while passive
## lateral damping is only ~2.0/s, raw P-only steering (kd=0) oscillates violently
## (zeta ~ 0.11). Tracking a capped desired lateral velocity eliminates overshoot.
static func steer_toward_lat(
	racer: StartingGrid.GridRacerState,
	target_lat: float,
	kp: float = 1.25,
	kd: float = 0.36,
	max_lat_spd: float = 3.4,
	max_steer: float = 0.82
) -> float:
	var lat_err: float = target_lat - racer.lateral
	var desired_lv: float = clampf(lat_err * kp, -max_lat_spd, max_lat_spd)
	return clampf((desired_lv - racer.lateral_vel) * kd, -max_steer, max_steer)


static func sample_safe_bounds(
	ctx: AiContext,
	s: float,
	edge_margin: float = 0.52
) -> Vector2:
	if ctx.course == null or ctx.course.samples.is_empty():
		return Vector2(-2.25, 2.25)
	var clamped_s: float = (
		fposmod(s, ctx.course.total_length)
		if (ctx.course.is_closed_loop and ctx.course.total_length > 1e-4)
		else clampf(s, 0.0, ctx.course.total_length)
	)
	TrackGeometry.sample_track_scalars_at_s_into(ctx.course, clamped_s, ctx.lookahead_sample)
	var hw: float = maxf(0.45, ctx.lookahead_sample.half_width - edge_margin)
	return Vector2(ctx.lookahead_sample.width_offset - hw, ctx.lookahead_sample.width_offset + hw)


static func deterministic_roll01(racer: StartingGrid.GridRacerState, bucket: int) -> float:
	var h: int = absi(racer.id.hash() ^ (bucket * 0x27D4EB2D))
	return float(h % 1000) / 1000.0


static func compute_crowd_gap_steer(
	ctx: AiContext,
	ignore_target: StartingGrid.GridRacerState,
	bounds: Vector2
) -> float:
	if not AiTactics.flags.crowd_weave:
		return 0.0
	var racer := ctx.racer
	var all_racers := ctx.all_racers
	var loop_len := ctx.loop_len
	var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters) if ctx.course != null else 1.0
	var car_half_w: float = maxf(0.32, ctx.course.car_width_meters * 0.5 + 0.10) if ctx.course != null else 0.46
	var blocker_lat_thresh: float = 1.05 * car_scale
	var probe_gap_thresh: float = 1.15 * car_scale
	var blocker_ahead: bool = false
	var best_blocker_ds: float = 12.0
	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer or cand == ignore_target:
			continue
		if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
			continue
		var ds: float = SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len)
		if ds > 0.6 and ds < best_blocker_ds and absf(cand.lateral - racer.lateral) < blocker_lat_thresh:
			if ds < 4.2 or cand.speed < racer.speed - 0.8:
				blocker_ahead = true
				best_blocker_ds = ds

	if not blocker_ahead:
		return 0.0

	var safe_lo: float = bounds.x
	var safe_hi: float = bounds.y
	if ctx.has_cutouts_ahead:
		var interval := TrackHazards.get_safe_interval_ahead(
			ctx.course, racer.s, ctx.look_dist, racer.lateral, bounds.x, bounds.y, car_half_w
		)
		safe_lo = interval.x
		safe_hi = interval.y
		if safe_hi - safe_lo < 0.15:
			return 0.0

	var span: float = maxf(0.25, safe_hi - safe_lo)
	var best_lat: float = racer.lateral
	var best_cost: float = INF
	var found_clear: bool = false
	var moving_sign: float = 1.0 if racer.lateral_vel > 0.35 else (-1.0 if racer.lateral_vel < -0.35 else 0.0)
	const PROBES: int = 5
	for s_idx in range(PROBES):
		var frac: float = float(s_idx) / float(PROBES - 1)
		var probe_lat: float = safe_lo + frac * span
		var occ_cost: float = 0.0
		for i in range(all_racers.size()):
			var cand := all_racers[i] as StartingGrid.GridRacerState
			if cand == null or cand == racer or cand == ignore_target:
				continue
			if cand.waiting_to_start or cand.in_ocean or cand.in_water or cand.respawning or cand.eliminated or cand.finished:
				continue
			var ds: float = SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len)
			if ds < -1.0 or ds > 14.5:
				continue
			var gap: float = absf(cand.lateral - probe_lat)
			if gap < probe_gap_thresh:
				var long_w: float = 1.0 - maxf(0.0, ds) / 14.5
				occ_cost += (probe_gap_thresh - gap) * (3.2 + long_w * 5.8)
		var move_delta: float = probe_lat - racer.lateral
		var move_cost: float = absf(move_delta) * 1.15
		# Slight hysteresis prevents snapping across the entire road on tiny blocker shifts.
		if moving_sign != 0.0 and move_delta * moving_sign < -0.35:
			move_cost += 0.45
		var total_cost: float = occ_cost + move_cost
		if total_cost < best_cost:
			best_cost = total_cost
			best_lat = probe_lat
			found_clear = true

	if not found_clear:
		return 0.0
	if absf(best_lat - racer.lateral) < 0.08:
		return 0.0
	return steer_toward_lat(racer, best_lat, 1.30, 0.36, 3.0, 0.68)
