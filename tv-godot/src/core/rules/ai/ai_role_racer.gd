class_name AiRoleRacer extends RefCounted
## Pure RefCounted zero-GC individual racing AI role.
## Combines:
##   - Single-pass 3-4 probe lookahead Outside -> Inside Apex -> Track-Out racing lines
##   - S-chicane straightening & bank easing blended with driver personality
##   - Slipstream stalking -> committed slingshot overtaking with hysteresis
##   - Wheel-to-wheel side-by-side racing room (2-wide / 3-wide)
##   - Subtle defensive apex cover for aggressive leaders
## All lateral output is routed through critically-damped AiSteering.steer_toward_lat.


static func evaluate(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	_evaluate_racer(ctx, out_input, false)


static func evaluate_overtaker(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	_evaluate_racer(ctx, out_input, true)


static func evaluate_show_solo(ctx: AiContext, out_input: SimTypes.ControlInputData) -> void:
	if ctx.course == null or ctx.course.samples.is_empty():
		return
	var racer := ctx.racer
	var course := ctx.course
	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
	var wall_margin: float = 0.52 * car_scale
	var car_half_w: float = maxf(0.32, course.car_width_meters * 0.5 + 0.10)
	var spd: float = maxf(8.0, racer.speed)
	var smp := ctx.lookahead_sample

	TrackGeometry.sample_track_scalars_at_s_into(course, _wrap_s(course, racer.s + 2.0), smp)
	var hw0: float = smp.half_width
	var off0: float = smp.width_offset
	var curv0: float = smp.curvature_lateral
	var bank0: float = smp.bank_angle
	var loop0: bool = smp.is_loop

	TrackGeometry.sample_track_scalars_at_s_into(course, _wrap_s(course, racer.s + clampf(spd * 0.38, 7.0, 14.0)), smp)
	var curv1: float = smp.curvature_lateral
	var bank1: float = smp.bank_angle
	var loop1: bool = smp.is_loop

	TrackGeometry.sample_track_scalars_at_s_into(course, _wrap_s(course, racer.s + clampf(spd * 0.80, 16.0, 26.0)), smp)
	var curv2: float = smp.curvature_lateral

	var usable_hw: float = maxf(0.25, hw0 - wall_margin)
	var safe_lo: float = off0 - usable_hw
	var safe_hi: float = off0 + usable_hw
	var ideal_lat: float = _compute_ideal_line(
		course, racer, off0, usable_hw, safe_lo, safe_hi, curv0, bank0, loop0, curv1, bank1, loop1, curv2, out_input, smp
	)
	if ctx.has_cutouts_ahead:
		var interval := TrackHazards.get_safe_interval_ahead(
			course, racer.s, ctx.look_dist, racer.lateral, safe_lo, safe_hi, car_half_w
		)
		safe_lo = interval.x
		safe_hi = interval.y
	ideal_lat = clampf(ideal_lat, safe_lo, safe_hi)

	out_input.steer = AiSteering.steer_toward_lat(racer, ideal_lat, 0.90, 0.38, 2.0, 0.52)
	if out_input.brake:
		out_input.tuck = false


static func _wrap_s(course: SimTypes.TrackCourseData, s: float) -> float:
	if course.is_closed_loop and course.total_length > 1e-4:
		return fposmod(s, course.total_length)
	return clampf(s, 0.0, course.total_length)


static func _compute_ideal_line(
	course: SimTypes.TrackCourseData,
	racer: StartingGrid.GridRacerState,
	off0: float,
	usable_hw: float,
	lo_lat: float,
	hi_lat: float,
	curv0: float,
	bank0: float,
	loop0: bool,
	curv1: float,
	bank1: float,
	loop1: bool,
	curv2: float,
	out_input: SimTypes.ControlInputData,
	smp: SimTypes.TrackSampleData
) -> float:
	if loop0 or loop1:
		var loop_lat: float = off0 + racer.ai_preferred_line * usable_hw * 0.25
		return clampf(loop_lat, lo_lat, hi_lat)

	var near_curv: float = curv0 * 0.45 + curv1 * 0.55
	var apex_strength: float = clampf((absf(near_curv) - 0.006) / 0.042, 0.0, 1.0)
	var apex_dir: float = 1.0 if near_curv > 0.0 else -1.0
	var apex_norm: float = apex_dir * apex_strength * (0.72 + 0.16 * racer.ai_skill)

	var setup_strength: float = 0.0
	var setup_norm: float = 0.0
	if absf(near_curv) < 0.014 and absf(curv2) > 0.012:
		var spd: float = maxf(8.0, racer.speed)
		TrackGeometry.sample_track_scalars_at_s_into(course, _wrap_s(course, racer.s + clampf(spd * 1.30, 26.0, 40.0)), smp)
		var curv3: float = smp.curvature_lateral
		setup_strength = clampf((absf(curv2) - 0.012) / 0.045, 0.0, 1.0) * (1.0 - clampf(absf(near_curv) / 0.016, 0.0, 1.0))
		var setup_dir: float = -1.0 if curv2 > 0.0 else 1.0
		setup_norm = setup_dir * setup_strength * 0.58
		if curv2 * curv3 < -0.00015:
			setup_norm *= 0.35

	var bank_ease: float = 1.0 - clampf((absf(bank0) - 0.18) / 0.9, 0.0, 0.25)
	var corner_w: float = clampf(maxf(apex_strength, setup_strength), 0.0, 1.0)
	var straight_lat: float = clampf(racer.lateral, lo_lat, hi_lat)
	var ideal_lat: float = straight_lat
	if corner_w > 1e-4:
		var corner_norm: float = (apex_norm + setup_norm) * bank_ease + racer.ai_preferred_line * 0.22
		var corner_lat: float = off0 + clampf(corner_norm, -0.88, 0.88) * usable_hw
		ideal_lat = lerpf(straight_lat, corner_lat, corner_w)

	if absf(curv1) > 0.045 and absf(bank1) < 0.22 and racer.speed > 26.5 and racer.ai_aggression < 0.65 and racer.draft_slingshot_timer <= 0.0:
		out_input.brake = true

	return ideal_lat


static func _evaluate_racer(
	ctx: AiContext,
	out_input: SimTypes.ControlInputData,
	is_overtaker: bool
) -> void:
	if ctx.course == null or ctx.course.samples.is_empty():
		return
	var racer := ctx.racer
	var course := ctx.course
	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
	var wall_margin: float = 0.52 * car_scale
	var car_half_w: float = maxf(0.32, course.car_width_meters * 0.5 + 0.10)
	var spd: float = maxf(8.0, racer.speed)
	var smp := ctx.lookahead_sample

	# 1. Single-pass lookahead scalar probes (3 probes normally, 4th only for S-chicane setup)
	TrackGeometry.sample_track_scalars_at_s_into(course, _wrap_s(course, racer.s + 2.0), smp)
	var hw0: float = smp.half_width
	var off0: float = smp.width_offset
	var curv0: float = smp.curvature_lateral
	var bank0: float = smp.bank_angle
	var loop0: bool = smp.is_loop

	TrackGeometry.sample_track_scalars_at_s_into(course, _wrap_s(course, racer.s + clampf(spd * 0.38, 7.0, 14.0)), smp)
	var curv1: float = smp.curvature_lateral
	var bank1: float = smp.bank_angle
	var loop1: bool = smp.is_loop

	TrackGeometry.sample_track_scalars_at_s_into(course, _wrap_s(course, racer.s + clampf(spd * 0.80, 16.0, 26.0)), smp)
	var curv2: float = smp.curvature_lateral
	var near_curv: float = curv0 * 0.45 + curv1 * 0.55

	var usable_hw: float = maxf(0.25, hw0 - wall_margin)
	var safe_lo: float = off0 - usable_hw
	var safe_hi: float = off0 + usable_hw
	var in_loop: bool = loop0 or loop1
	var ideal_lat: float = _compute_ideal_line(
		course, racer, off0, usable_hw, safe_lo, safe_hi, curv0, bank0, loop0, curv1, bank1, loop1, curv2, out_input, smp
	)

	# 2. Cutout-safe corridor
	if ctx.has_cutouts_ahead:
		var interval := TrackHazards.get_safe_interval_ahead(
			course, racer.s, ctx.look_dist, racer.lateral, safe_lo, safe_hi, car_half_w
		)
		safe_lo = interval.x
		safe_hi = interval.y
	ideal_lat = clampf(ideal_lat, safe_lo, safe_hi)

	var target_lat: float = ideal_lat
	var assertive: bool = false

	# 3. Single-pass pack scan (zero-GC)
	var all_racers := ctx.all_racers
	var loop_len: float = ctx.loop_len
	var blocker: StartingGrid.GridRacerState = null
	var blocker_ds: float = 13.5
	var draft_target: StartingGrid.GridRacerState = null
	var draft_ds: float = 11.5
	var side_left: StartingGrid.GridRacerState = null
	var side_left_gap: float = 2.0 * car_scale
	var side_right: StartingGrid.GridRacerState = null
	var side_right_gap: float = 2.0 * car_scale
	var attacker_behind: StartingGrid.GridRacerState = null
	var attacker_ds: float = -7.0

	for i in range(all_racers.size()):
		var cand := all_racers[i] as StartingGrid.GridRacerState
		if cand == null or cand == racer:
			continue
		if (
			cand.waiting_to_start
			or cand.in_ocean
			or cand.in_water
			or cand.respawning
			or cand.eliminated
			or cand.finished
			or cand.airborne
		):
			continue
		var ds: float = SpatialIndex.signed_s_delta(racer.s, cand.s, loop_len)
		if ds > 0.6 and ds < blocker_ds:
			var near_my_lat: bool = absf(cand.lateral - racer.lateral) < 1.10 * car_scale
			var near_ideal: bool = absf(cand.lateral - ideal_lat) < 0.95 * car_scale
			if near_my_lat or near_ideal:
				blocker = cand
				blocker_ds = ds
		if ds > 2.2 and ds < draft_ds and absf(cand.lateral - racer.lateral) < 2.0 * car_scale and cand.speed <= racer.speed + 2.8:
			draft_target = cand
			draft_ds = ds
		if ds >= -2.3 and ds <= 2.3:
			var lat_gap: float = absf(cand.lateral - racer.lateral)
			if cand.lateral < racer.lateral and lat_gap < side_left_gap:
				side_left = cand
				side_left_gap = lat_gap
			elif cand.lateral > racer.lateral and lat_gap < side_right_gap:
				side_right = cand
				side_right_gap = lat_gap
		if ds >= -7.0 and ds <= -1.0 and ds > attacker_ds and cand.speed > racer.speed + 0.6:
			attacker_behind = cand
			attacker_ds = ds

	# 4. Tactical passing & defense decision
	var min_side_gap: float = maxf(0.88, course.car_width_meters * 1.32)
	var pass_offset: float = maxf(1.25 * car_scale, min_side_gap + 0.30)
	var can_pass: bool = AiTactics.flags.racer_line_and_passing and not in_loop and (safe_hi - safe_lo) >= min_side_gap * 1.4

	if can_pass:
		if racer.ai_overtake_commit_timer > 0.0 and racer.ai_overtake_side != 0:
			if blocker != null and blocker_ds < 11.5:
				var side_f: float = float(racer.ai_overtake_side)
				var room: float = (safe_hi - blocker.lateral) if side_f > 0.0 else (blocker.lateral - safe_lo)
				if room < min_side_gap * 0.90:
					racer.ai_overtake_commit_timer = 0.0
					racer.ai_overtake_side = 0
				else:
					target_lat = clampf(blocker.lateral + side_f * pass_offset, safe_lo, safe_hi)
					out_input.tuck = true
					assertive = true
			else:
				racer.ai_overtake_commit_timer = maxf(0.0, racer.ai_overtake_commit_timer - ctx.dt * 2.0)
				if racer.ai_overtake_commit_timer <= 0.0:
					racer.ai_overtake_side = 0
		elif blocker != null:
			var closing_spd: float = racer.speed - blocker.speed
			var pop_range: float = 6.8 if (is_overtaker or racer.ai_aggression > 0.65) else 4.8
			var should_pop: bool = (
				blocker_ds <= pop_range
				or (closing_spd > 0.5 and blocker_ds < 9.5)
				or (racer.draft_slingshot_timer > 0.05 and blocker_ds < 10.5)
			)
			if should_pop:
				var chosen_side: int = _choose_overtake_side(
					ctx, blocker, safe_lo, safe_hi, pass_offset, min_side_gap, near_curv, curv2
				)
				if chosen_side != 0:
					racer.ai_overtake_side = chosen_side
					racer.ai_overtake_commit_timer = lerpf(0.90, 1.35, 1.0 - racer.ai_aggression * 0.35)
					target_lat = clampf(blocker.lateral + float(chosen_side) * pass_offset, safe_lo, safe_hi)
					out_input.tuck = true
					assertive = true
			elif blocker_ds < 11.5:
				target_lat = clampf(lerpf(ideal_lat, blocker.lateral, 0.72), safe_lo, safe_hi)
				out_input.tuck = true
		elif attacker_behind != null and racer.ai_aggression > 0.55 and (absf(curv1) > 0.012 or absf(curv2) > 0.015):
			var def_curv: float = curv1 if absf(curv1) > 0.012 else curv2
			var def_side: float = 1.0 if def_curv > 0.0 else -1.0
			var def_lat: float = clampf(ideal_lat + def_side * (0.45 * car_scale), safe_lo, safe_hi)
			target_lat = lerpf(ideal_lat, def_lat, 0.65)
			out_input.tuck = true
		else:
			if draft_target != null and absf(near_curv) < 0.016:
				target_lat = clampf(lerpf(ideal_lat, draft_target.lateral, 0.30), safe_lo, safe_hi)
				out_input.tuck = true
			elif (
				absf(curv0) < 0.010
				and absf(curv1) < 0.012
				and racer.speed > 17.5
				and (racer.draft_slingshot_timer > 0.0 or (absf(curv2) < 0.010 and racer.ai_aggression > 0.45))
			):
				out_input.tuck = true

	# 4b. Personality-weighted 1-lane booster_gate contesting
	if racer.ai_overtake_commit_timer <= 0.0:
		var boost_res := _try_contest_booster(ctx, safe_lo, safe_hi, blocker, draft_target, is_overtaker, car_scale)
		if boost_res.y > 0.0:
			target_lat = lerpf(target_lat, boost_res.x, boost_res.y)
			out_input.tuck = true
			assertive = true

	# 4c. Personality-varied oil_slick routing (runs before side-by-side pack pushing)
	target_lat = _try_route_around_oil_slick(ctx, target_lat, safe_lo, safe_hi, car_scale)

	# 4d. Arrival-time gap prediction around oscillating sweeper_gate bumpers
	var sw_res := _try_dodge_sweeper_gate(ctx, target_lat, safe_lo, safe_hi, car_scale)
	if sw_res.y > 0.0:
		target_lat = lerpf(target_lat, sw_res.x, sw_res.y)
		assertive = assertive or sw_res.y > 0.6

	# 5. Side-by-side wheel-to-wheel room enforcement
	if side_left != null and side_right != null:
		target_lat = clampf((side_left.lateral + side_right.lateral) * 0.5, safe_lo, safe_hi)
	elif side_left != null:
		target_lat = minf(safe_hi, maxf(target_lat, side_left.lateral + min_side_gap))
	elif side_right != null:
		target_lat = maxf(safe_lo, minf(target_lat, side_right.lateral - min_side_gap))

	target_lat = clampf(target_lat, safe_lo, safe_hi)

	# 6. Critically-damped steering output
	if assertive:
		out_input.steer = AiSteering.steer_toward_lat(racer, target_lat, 1.40, 0.38, 3.4, 0.78)
	else:
		out_input.steer = AiSteering.steer_toward_lat(racer, target_lat, 1.10, 0.38, 2.6, 0.68)

	if out_input.brake:
		out_input.tuck = false


static func _choose_overtake_side(
	ctx: AiContext,
	blocker: StartingGrid.GridRacerState,
	safe_lo: float,
	safe_hi: float,
	pass_offset: float,
	min_side_gap: float,
	near_curv: float,
	curv2: float
) -> int:
	var racer := ctx.racer
	var all_racers := ctx.all_racers
	var loop_len: float = ctx.loop_len
	var car_scale: float = TrackGeometry.car_scale_for_width(ctx.course.car_width_meters)
	var occ_thresh: float = 1.15 * car_scale
	var corner_curv: float = near_curv if absf(near_curv) > 0.008 else curv2
	var corner_side: float = 0.0
	if absf(corner_curv) > 0.008:
		corner_side = 1.0 if corner_curv > 0.0 else -1.0

	var best_side: int = 0
	var best_score: float = -INF

	for side_idx in range(2):
		var side: int = -1 if side_idx == 0 else 1
		var side_f: float = float(side)
		var room: float = (blocker.lateral - safe_lo) if side < 0 else (safe_hi - blocker.lateral)
		if room < min_side_gap * 0.95:
			continue
		var cand_lat: float = clampf(blocker.lateral + side_f * pass_offset, safe_lo, safe_hi)
		var occ_penalty: float = 0.0
		for i in range(all_racers.size()):
			var other := all_racers[i] as StartingGrid.GridRacerState
			if other == null or other == racer or other == blocker:
				continue
			if (
				other.waiting_to_start
				or other.in_ocean
				or other.in_water
				or other.respawning
				or other.eliminated
				or other.finished
				or other.airborne
			):
				continue
			var ds: float = SpatialIndex.signed_s_delta(racer.s, other.s, loop_len)
			if ds < -1.5 or ds > 12.0:
				continue
			var gap: float = absf(other.lateral - cand_lat)
			if gap < occ_thresh:
				var long_w: float = 1.0 - maxf(0.0, ds) / 12.0
				occ_penalty += (occ_thresh - gap) * (3.5 + long_w * 4.5)

		var inside_bonus: float = 0.0
		if corner_side != 0.0 and side_f == corner_side:
			inside_bonus = 0.8 + 0.8 * racer.ai_aggression
		var offset_delta: float = (racer.lateral - blocker.lateral) * side_f
		var offset_bonus: float = clampf(offset_delta * 0.45, -0.35, 0.55)
		var room_bonus: float = minf(1.2, room * 0.25)
		var score: float = room_bonus + inside_bonus + offset_bonus - occ_penalty
		if score > best_score:
			best_score = score
			best_side = side

	return best_side


static func _try_contest_booster(
	ctx: AiContext,
	safe_lo: float,
	safe_hi: float,
	blocker: StartingGrid.GridRacerState,
	draft_target: StartingGrid.GridRacerState,
	is_overtaker: bool,
	car_scale: float
) -> Vector2:
	var racer := ctx.racer
	if racer.booster_cooldown > 0.0 or ctx.course.hazards.is_empty():
		return Vector2.ZERO
	var look_d: float = clampf(maxf(8.0, racer.speed) * 1.45, 16.0, 36.0)
	var bh := TrackHazards.find_next_hazard_of_kind(ctx.course, racer.s, look_d, BoosterGateHazard.KIND)
	if bh == null:
		return Vector2.ZERO
	var boost_lat: float = (bh.lat_left + bh.lat_right) * 0.5
	if boost_lat < safe_lo - 0.15 or boost_lat > safe_hi + 0.15:
		return Vector2.ZERO
	boost_lat = clampf(boost_lat, safe_lo, safe_hi)
	var lat_dist: float = absf(boost_lat - racer.lateral)
	var want: float = (
		0.42
		+ 0.68 * racer.ai_aggression
		+ (0.24 if (is_overtaker or blocker != null or draft_target != null) else 0.0)
		- lat_dist * 0.08
	)
	if blocker != null and absf(blocker.lateral - boost_lat) < 0.85 * car_scale and racer.ai_aggression < 0.45:
		want -= 0.45
	var roll: float = AiSteering.deterministic_roll01(racer, int(bh.s_start) ^ 0xB057)
	if roll > want:
		return Vector2.ZERO
	var prox: float = clampf(1.0 - (maxf(0.0, bh.s_start - racer.s) - 6.0) / 26.0, 0.35, 1.0)
	return Vector2(boost_lat, prox)


static func _try_route_around_oil_slick(
	ctx: AiContext,
	target_lat: float,
	safe_lo: float,
	safe_hi: float,
	car_scale: float
) -> float:
	var racer := ctx.racer
	if ctx.course.hazards.is_empty() or racer.slick_timer > 0.0:
		return target_lat
	var look_d: float = clampf(maxf(8.0, racer.speed) * 1.35, 14.0, 32.0)
	var oh := TrackHazards.find_next_hazard_of_kind(ctx.course, racer.s, look_d, OilSlickHazard.KIND)
	if oh == null:
		return target_lat
	var pad: float = 0.42 * car_scale
	if target_lat < oh.lat_left - pad or target_lat > oh.lat_right + pad:
		return target_lat
	var skill_norm: float = clampf((racer.ai_skill - 0.88) / 0.14, 0.0, 1.0)
	var avoid_prob: float = clampf(0.95 - 0.52 * racer.ai_aggression + 0.14 * skill_norm, 0.30, 1.0)
	var roll: float = AiSteering.deterministic_roll01(racer, int(oh.s_start) ^ 0x0115)
	if roll > avoid_prob:
		return target_lat
	var left_lat: float = oh.lat_left - pad
	var right_lat: float = oh.lat_right + pad
	var can_left: bool = left_lat >= safe_lo
	var can_right: bool = right_lat <= safe_hi
	var escape_lat: float = target_lat
	if can_left and can_right:
		escape_lat = left_lat if absf(racer.lateral - left_lat) <= absf(racer.lateral - right_lat) else right_lat
	elif can_left:
		escape_lat = left_lat
	elif can_right:
		escape_lat = right_lat
	else:
		return target_lat
	var prox: float = clampf(1.0 - (maxf(0.0, oh.s_start - racer.s) - 4.0) / 22.0, 0.45, 1.0)
	return lerpf(target_lat, escape_lat, prox)


static func _try_dodge_sweeper_gate(
	ctx: AiContext,
	target_lat: float,
	safe_lo: float,
	safe_hi: float,
	car_scale: float
) -> Vector2:
	var racer := ctx.racer
	if ctx.course.hazards.is_empty():
		return Vector2.ZERO
	var look_d: float = clampf(maxf(8.0, racer.speed) * 1.55, 16.0, 42.0)
	var sh := TrackHazards.find_next_hazard_of_kind(ctx.course, racer.s, look_d, SweeperGateHazard.KIND)
	if sh == null:
		return Vector2.ZERO
	var ds: float = sh.s_start - racer.s
	if ctx.loop_len > 0.0 and ds < -1.5:
		ds += ctx.loop_len
	if ds < -0.5:
		return Vector2.ZERO
	var t_arrive: float = ctx.sim_time + maxf(0.0, ds) / maxf(racer.speed, 8.0)
	var skill_norm: float = clampf((racer.ai_skill - 0.88) / 0.14, 0.0, 1.0)
	var err_mag: float = lerpf(0.22, 0.02, skill_norm)
	var jitter: float = (AiSteering.deterministic_roll01(racer, int(sh.s_start) ^ 0x5EED) * 2.0 - 1.0) * err_mag
	var span := SweeperGateHazard.get_arm_span_at(sh, t_arrive + jitter)
	var pad: float = 0.50 * car_scale
	if target_lat <= span.x - pad or target_lat >= span.y + pad:
		return Vector2.ZERO
	var left_room: float = (span.x - pad) - safe_lo
	var right_room: float = safe_hi - (span.y + pad)
	var min_gap: float = 0.35 * car_scale
	var can_left: bool = left_room >= min_gap
	var can_right: bool = right_room >= min_gap
	if not can_left and not can_right:
		return Vector2.ZERO
	var left_lat: float = clampf(minf(span.x - pad - 0.25, (safe_lo + span.x - pad) * 0.5), safe_lo, span.x - pad)
	var right_lat: float = clampf(maxf(span.y + pad + 0.25, (span.y + pad + safe_hi) * 0.5), span.y + pad, safe_hi)
	var chosen_lat: float = left_lat
	if can_left and can_right:
		var d_left: float = absf(racer.lateral - left_lat)
		var d_right: float = absf(racer.lateral - right_lat)
		if absf(d_left - d_right) < 0.25:
			chosen_lat = left_lat if left_room >= right_room else right_lat
		else:
			chosen_lat = left_lat if d_left <= d_right else right_lat
	elif can_right:
		chosen_lat = right_lat
	var urgency: float = clampf(1.0 - (ds - 5.0) / 26.0, 0.45, 1.0)
	return Vector2(chosen_lat, urgency)
