class_name TrackPhysics extends RefCounted
## Pure RefCounted on-track vehicle dynamics, invisible stunt momentum floors, rubber-banding, lateral rail physics, and suspension.

static var _default_input: SimTypes.ControlInputData = null


static func _get_default_input() -> SimTypes.ControlInputData:
	if _default_input == null:
		_default_input = SimTypes.ControlInputData.new()
	return _default_input


static func _compute_pack_metrics(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	racer_idx: int,
	scratch: RigidBody.PhysicsScratch
) -> void:
	racer.drafting = false
	var n: int = all_racers.size()
	var grid: Array[StartingGrid.GridRacerState] = scratch.grid_racers if scratch.grid_ready else scratch.sync_grid_racers(all_racers)

	if spatial_index != null and racer_idx >= 0 and spatial_index.count == n:
		if not racer.airborne and not racer.finished and n > 1:
			var rank: int = spatial_index.rank_of[racer_idx]
			var order: Array[int] = spatial_index.order
			var count: int = spatial_index.count
			for k in range(rank + 1, count):
				var other_idx: int = order[k]
				var ds: float = spatial_index.racer_s[other_idx] - racer.s
				if ds > 9.0:
					break
				var other: StartingGrid.GridRacerState = grid[other_idx]
				if other == null:
					continue
				if (
					ds > 1.5
					and not other.airborne
					and not other.in_water
					and not other.in_ocean
					and not other.respawning
					and not other.waiting_to_start
					and absf(other.lateral - racer.lateral) < 0.9
				):
					racer.drafting = true
					break
		var leader_s: float = maxf(racer.s, spatial_index.leader_s)
		scratch.pack_mean_s = spatial_index.pack_mean_s if spatial_index.pack_count > 0 else racer.s
		scratch.pack_count = spatial_index.pack_count
		scratch.gap_behind_leader = maxf(0.0, leader_s - racer.s)
		return

	var leader_s: float = racer.s
	var pack_sum_s: float = 0.0
	var pack_count: int = 0

	if n > 1:
		for i in range(n):
			var other: StartingGrid.GridRacerState = grid[i]
			if other == null:
				continue
			if not other.waiting_to_start and not other.in_water and not other.in_ocean and not other.respawning:
				if other.s > leader_s:
					leader_s = other.s
				pack_sum_s += other.s
				pack_count += 1
			if (
				not racer.airborne
				and not racer.finished
				and other.id != racer.id
				and not other.airborne
				and not other.in_water
				and not other.in_ocean
				and not other.respawning
			):
				var ds: float = other.s - racer.s
				if ds > 1.5 and ds < 9.0 and absf(other.lateral - racer.lateral) < 0.9:
					racer.drafting = true

	scratch.pack_mean_s = pack_sum_s / float(pack_count) if pack_count > 0 else racer.s
	scratch.pack_count = pack_count
	scratch.gap_behind_leader = maxf(0.0, leader_s - racer.s)


static func _compute_rubber_band_and_min_speed(
	racer: StartingGrid.GridRacerState,
	sample: SimTypes.TrackSampleData,
	input: SimTypes.ControlInputData,
	all_racers: Array,
	launch_pad_s: float,
	grav_along_tangent: float,
	cfg: SceneTypes.PhysicsConfigData,
	scratch: RigidBody.PhysicsScratch,
	mod: RuleTypes.PhysicsModifierData = null
) -> void:
	if input.drive_mode == "expert" and input.brake:
		scratch.rubber_band_push = 0.0
		scratch.leader_trim_drag = 0.0
		return

	var rb_scale_mod: float = mod.rubber_band_scale if mod != null else 1.0
	var speed_mult: float = clampf(mod.speed_multiplier, 0.25, 2.0) if mod != null else 1.0
	var straight_bonus: float = clampf(mod.straight_speed_bonus, 0.8, 1.5) if mod != null else 1.0
	var rb: float = clampf(cfg.rubber_banding * rb_scale_mod, 0.0, 1.0)
	var rubber_band_push: float = 0.0
	var leader_trim_drag: float = 0.0

	if (
		rb > 0.01
		and all_racers.size() > 1
		and not racer.finished
		and not sample.is_loop
		and racer.s > launch_pad_s
	):
		var trigger_gap: float = lerpf(16.0, 1.8, rb)
		var max_catchup_speed: float = lerpf(26.5, 40.0, rb) * speed_mult
		if scratch.gap_behind_leader > trigger_gap and racer.speed < max_catchup_speed:
			var excess_gap: float = scratch.gap_behind_leader - trigger_gap
			var gain: float = lerpf(0.28, 2.4, rb * rb)
			var max_boost: float = lerpf(7.5, 36.0, rb * rb)
			rubber_band_push = minf(max_boost, excess_gap * gain + rb * rb * 3.8)
			racer.rubber_band_active = true

		if rb > 0.35 and scratch.pack_count > 1:
			var cluster_strength: float = (rb - 0.35) / 0.65
			var lead_ahead: float = maxf(0.0, racer.s - scratch.pack_mean_s)
			var lead_threshold: float = lerpf(18.0, 2.2, cluster_strength)
			var min_safe_cruise: float = lerpf(21.0, 15.5, cluster_strength) * speed_mult
			if lead_ahead > lead_threshold and racer.speed > min_safe_cruise:
				var trim_gain: float = lerpf(0.18, 1.55, cluster_strength * cluster_strength)
				var max_trim: float = lerpf(2.0, 17.5, cluster_strength * cluster_strength)
				leader_trim_drag = minf(max_trim, (lead_ahead - lead_threshold) * trim_gain)

	var allow_auto_brake: bool = input.brake and input.drive_mode == "auto"
	# Straight-line propulsion so flat/mild straights become thrilling high-speed runs instead of stalling.
	# Gated on cfg.rubber_banding > 0.05 so zero-rb pure-gravity tests remain unaffected.
	if (
		cfg.rubber_banding > 0.05
		and not racer.finished
		and not allow_auto_brake
		and not sample.is_loop
		and racer.s > launch_pad_s
		and input.drive_mode == "auto"
	):
		var straight_f: float = scratch.is_straight_factor
		var base_target: float = lerpf(17.5, 25.8, straight_f) * speed_mult * straight_bonus
		if input.tuck:
			base_target += 2.6 * straight_f
		if racer.draft_slingshot_timer > 0.0:
			base_target += 4.2
		if racer.speed < base_target:
			var deficit_s: float = base_target - racer.speed
			var cruise_gain: float = lerpf(0.75, 1.45, straight_f)
			var cruise_cap: float = 11.5 if racer.draft_slingshot_timer <= 0.0 else 17.5
			var cruise_push: float = minf(cruise_cap, deficit_s * cruise_gain + (4.5 if racer.draft_slingshot_timer > 0.0 else 1.2))
			rubber_band_push = maxf(rubber_band_push, cruise_push)

	var eff_min_speed: float = cfg.min_car_speed * speed_mult
	if eff_min_speed > 0.1 and not racer.finished and not allow_auto_brake and racer.s > launch_pad_s:
		var loop_min_speed: float = (
			maxf(eff_min_speed, scratch.cached_loop_min_grav_speed)
			if (sample.is_loop and sample.tangent.y > 0.1)
			else eff_min_speed
		)
		if racer.speed < loop_min_speed:
			var rb_scale: float = lerpf(0.85, 1.8, rb)
			var deficit: float = loop_min_speed - racer.speed
			var uphill_comp: float = maxf(0.0, -grav_along_tangent)
			var base_burst: float = minf(11.0 * rb_scale, (2.6 + deficit * 1.15) * rb_scale)
			var reverse_kick: float = 16.0 if racer.speed < 0.0 else 0.0
			var min_speed_burst: float = uphill_comp + base_burst + reverse_kick
			rubber_band_push = maxf(rubber_band_push, min_speed_burst)
			racer.rubber_band_active = true

	if input.drive_mode == "expert" and not input.brake and input.throttle > 0.01:
		leader_trim_drag = 0.0

	scratch.rubber_band_push = rubber_band_push
	scratch.leader_trim_drag = leader_trim_drag


static func _compute_edge_avoidance_force(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	sample: SimTypes.TrackSampleData,
	input: SimTypes.ControlInputData,
	all_racers: Array,
	min_lat_left: float,
	max_lat_right: float,
	launch_pad_s: float,
	dt: float,
	cfg: SceneTypes.PhysicsConfigData,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	racer_idx: int,
	scratch: RigidBody.PhysicsScratch
) -> void:
	var is_manual_drive: bool = input.drive_mode == "simple" or input.drive_mode == "expert"
	if (
		is_manual_drive
		or cfg.edge_avoidance <= 0.01
		or racer.finished
		or sample.is_loop
		or racer.s <= launch_pad_s
		or racer.speed <= 2.5
	):
		scratch.edge_avoid_force = 0.0
		scratch.edge_steering_active = false
		scratch.hazard_avoid_force = 0.0
		scratch.hazard_urgency = 0.0
		scratch.cutout_override = false
		scratch.cutout_brake = 0.0
		return
	var has_active_ai_steer: bool = absf(input.steer) >= 0.05

	var active_left: float = sample.width_offset - sample.half_width
	var active_right: float = sample.width_offset + sample.half_width
	var eff_min_b: float = maxf(min_lat_left, active_left + 0.36)
	var eff_max_b: float = minf(max_lat_right, active_right - 0.36)
	if eff_max_b < eff_min_b:
		eff_min_b = sample.width_offset - 0.06
		eff_max_b = sample.width_offset + 0.06
	var eff_lanes: int = clampi(roundi(sample.half_width / 0.7), 1, 10)
	var lane_w: float = (sample.half_width * 2.0) / float(eff_lanes)
	var inner_span: float = maxf(0.2, eff_max_b - eff_min_b)
	var edge_margin: float = minf(lane_w * 0.85, inner_span * 0.42)
	var dist_right: float = maxf(0.0, eff_max_b - racer.lateral)
	var dist_left: float = maxf(0.0, racer.lateral - eff_min_b)
	var min_edge_dist: float = minf(dist_left, dist_right)
	var edge_urgency: float = clampf(1.0 - min_edge_dist / maxf(0.14, edge_margin), 0.0, 1.0)

	# Deterministic per-car anticipation skill (0.25..1.0): skilled cars merge early into
	# bottlenecks while slower-reacting cars arrive late, scrub rails, and shuffle the pack.
	var skill_hash: int = absi(racer.id.hash())
	var skill: float = 0.25 + float(skill_hash % 100) / 133.0
	var look_dist: float = clampf(5.5 + skill * 15.0 + racer.speed * 0.22, 7.0, 26.0)
	var ahead_smp: SimTypes.TrackSampleData = scratch.pt_sample
	var funnel_ahead: bool = false
	var funnel_min: float = min_lat_left
	var funnel_max: float = max_lat_right
	var funnel_urgency: float = 0.0
	if course != null and not course.samples.is_empty():
		var ahead_s: float = racer.s + look_dist
		if course.is_closed_loop and course.total_length > 1e-4:
			ahead_s = fposmod(ahead_s, course.total_length)
		else:
			ahead_s = minf(ahead_s, course.total_length)
		TrackGeometry.sample_track_at_s_into(course, ahead_s, ahead_smp)
		if not ahead_smp.is_gap and not ahead_smp.is_loop:
			var a_left: float = ahead_smp.width_offset - ahead_smp.half_width + 0.44
			var a_right: float = ahead_smp.width_offset + ahead_smp.half_width - 0.44
			if a_right < a_left:
				var a_mid: float = ahead_smp.width_offset
				a_left = a_mid - 0.06
				a_right = a_mid + 0.06
			var outside_left: float = maxf(0.0, a_left - racer.lateral)
			var outside_right: float = maxf(0.0, racer.lateral - a_right)
			var outside: float = maxf(outside_left, outside_right)
			if outside > 0.05:
				funnel_ahead = true
				funnel_min = a_left
				funnel_max = a_right
				funnel_urgency = clampf(outside / 1.4, 0.25, 1.0) * (0.45 + skill * 0.55)

	var hazard_ahead: bool = false
	var hazard_urgency: float = 0.0
	var upcoming_hazard: SimTypes.TrackHazardData = null
	var cutout_safe_lat: float = racer.lateral
	var cutout_urgency: float = 0.0
	var cutout_nearest_ds: float = INF
	if course != null and not course.hazards.is_empty():
		var cut_look: float = clampf(16.0 + racer.speed * 0.58, 18.0, 42.0)
		var safe_info := TrackHazards.find_safe_corridor_ahead(course, racer.s, cut_look, racer.lateral, 0.72)
		cutout_safe_lat = safe_info.x
		cutout_urgency = safe_info.y
		cutout_nearest_ds = safe_info.z
		if cutout_urgency > 0.01:
			hazard_ahead = true
			hazard_urgency = cutout_urgency
		var haz_look: float = clampf(8.0 + skill * 14.0 + racer.speed * 0.25, 10.0, 28.0)
		var best_dist: float = haz_look + 1.0
		for h in course.hazards:
			var ds_h: float = h.s_start - racer.s
			if course.is_closed_loop and course.total_length > 1e-4 and ds_h < -course.total_length * 0.5:
				ds_h += course.total_length
			if h.s_end < racer.s and ds_h < 0.0:
				continue
			if ds_h > haz_look:
				continue
			var pad_h: float = 0.88 if h.is_cutout() else 0.34
			if racer.lateral >= h.lat_left - pad_h and racer.lateral <= h.lat_right + pad_h:
				var prio_dist: float = maxf(0.0, ds_h) * (0.55 if h.is_cutout() else 1.25)
				if prio_dist < best_dist:
					best_dist = prio_dist
					upcoming_hazard = h
					hazard_ahead = true
		if hazard_ahead and upcoming_hazard != null and not upcoming_hazard.is_cutout():
			var base_urg: float = 0.55 * (0.42 + skill * 0.58)
			hazard_urgency = maxf(hazard_urgency, base_urg)

	var n: int = all_racers.size()
	var grid: Array[StartingGrid.GridRacerState] = scratch.grid_racers
	var use_spatial: bool = (spatial_index != null and racer_idx >= 0 and spatial_index.count == n)

	var blocked_ahead: bool = false
	var near_count: int = 0

	if use_spatial:
		var rank: int = spatial_index.rank_of[racer_idx]
		var order: Array[int] = spatial_index.order
		var count: int = spatial_index.count
		for k in range(rank + 1, count):
			var other_idx: int = order[k]
			var ds: float = spatial_index.racer_s[other_idx] - racer.s
			if ds > 11.5:
				break
			var other: StartingGrid.GridRacerState = grid[other_idx]
			if other == null or other.waiting_to_start or other.airborne or other.in_water or other.in_ocean or other.respawning:
				continue
			scratch.near_lat[near_count] = other.lateral
			scratch.near_ds[near_count] = ds
			near_count += 1
			if ds > 0.8 and ds < 9.5 and absf(other.lateral - racer.lateral) < 0.82:
				blocked_ahead = true
		if edge_urgency <= 0.01 and not blocked_ahead and not funnel_ahead and not hazard_ahead:
			racer.ai_lane_target = lerpf(racer.ai_lane_target, racer.lateral, minf(1.0, dt * 3.0))
			scratch.edge_avoid_force = 0.0
			scratch.edge_steering_active = false
			scratch.hazard_avoid_force = 0.0
			scratch.hazard_urgency = 0.0
			return
		var k_back: int = rank - 1
		while k_back >= 0:
			var other_idx: int = order[k_back]
			var ds: float = spatial_index.racer_s[other_idx] - racer.s
			if -ds > 1.0:
				break
			var other: StartingGrid.GridRacerState = grid[other_idx]
			if other != null and not other.waiting_to_start and not other.airborne and not other.in_water and not other.in_ocean and not other.respawning:
				scratch.near_lat[near_count] = other.lateral
				scratch.near_ds[near_count] = ds
				near_count += 1
			k_back -= 1
	else:
		for i in range(n):
			var other: StartingGrid.GridRacerState = grid[i]
			if other == null or other.id == racer.id or other.waiting_to_start or other.airborne or other.in_water or other.in_ocean or other.respawning:
				continue
			var ds: float = other.s - racer.s
			if ds > -1.0 and ds < 11.5:
				scratch.near_lat[near_count] = other.lateral
				scratch.near_ds[near_count] = ds
				near_count += 1
				if ds > 0.8 and ds < 9.5 and absf(other.lateral - racer.lateral) < 0.82:
					blocked_ahead = true
		if edge_urgency <= 0.01 and not blocked_ahead and not funnel_ahead and not hazard_ahead:
			racer.ai_lane_target = lerpf(racer.ai_lane_target, racer.lateral, minf(1.0, dt * 2.2))
			scratch.edge_avoid_force = 0.0
			scratch.edge_steering_active = false
			return

	var safe_min: float = eff_min_b + minf(0.18, inner_span * 0.15)
	var safe_max: float = eff_max_b - minf(0.18, inner_span * 0.15)
	var best_target: float = sample.width_offset

	if eff_lanes > 1:
		for l in range(eff_lanes):
			var raw_center: float = active_left + (float(l) + 0.5) * lane_w
			scratch.lane_centers[l] = clampf(raw_center, safe_min, safe_max)
			scratch.lane_occ[l] = 0.0

		for m in range(near_count):
			var o_lat: float = scratch.near_lat[m]
			var o_ds: float = scratch.near_ds[m]
			var prox: float = 1.0 - maxf(0.0, o_ds) / 11.5
			var prox_w: float = 4.0 + prox * 7.5
			for l in range(eff_lanes):
				var lat_gap: float = absf(o_lat - scratch.lane_centers[l])
				if lat_gap < 0.95:
					scratch.lane_occ[l] += (1.0 - lat_gap / 0.95) * prox_w

		var best_score: float = INF
		for l in range(eff_lanes):
			var cand_lat: float = scratch.lane_centers[l]
			var is_outer_lane: bool = eff_lanes >= 3 and (l == 0 or l == eff_lanes - 1)
			var outer_penalty: float = 1.75 if is_outer_lane else 0.0
			var move_penalty: float = absf(cand_lat - racer.lateral) * 0.58
			var funnel_penalty: float = 0.0
			if funnel_ahead:
				if cand_lat < funnel_min:
					funnel_penalty = (funnel_min - cand_lat) * (4.0 + skill * 6.0)
				elif cand_lat > funnel_max:
					funnel_penalty = (cand_lat - funnel_max) * (4.0 + skill * 6.0)
			var hazard_penalty: float = 0.0
			if hazard_ahead and upcoming_hazard != null:
				var h_pad: float = 0.50 if upcoming_hazard.is_cutout() else 0.34
				if cand_lat >= upcoming_hazard.lat_left - h_pad and cand_lat <= upcoming_hazard.lat_right + h_pad:
					hazard_penalty = (24.0 if upcoming_hazard.is_cutout() else 9.0) * (0.45 + skill * 0.75)
			var score: float = scratch.lane_occ[l] + outer_penalty + move_penalty + funnel_penalty + hazard_penalty
			if score < best_score:
				best_score = score
				best_target = cand_lat

	if cutout_urgency > 0.01:
		best_target = cutout_safe_lat
	elif funnel_ahead:
		best_target = clampf(best_target, funnel_min, funnel_max)

	var target_blend: float = 16.0 if cutout_urgency > 0.01 else ((5.6 + skill * 4.8) if (funnel_ahead or hazard_ahead) else 8.2)
	racer.ai_lane_target = cutout_safe_lat if cutout_urgency > 0.4 else lerpf(racer.ai_lane_target, best_target, minf(1.0, dt * target_blend))
	var lat_err: float = racer.ai_lane_target - racer.lateral
	var authority: float = maxf(edge_urgency, maxf(funnel_urgency, maxf(hazard_urgency, 0.62 if blocked_ahead else 0.0)))
	var max_lat_v: float = 8.4 if cutout_urgency > 0.01 else 6.0
	var desired_vel: float = clampf(lat_err * (4.6 if cutout_urgency > 0.01 else 3.4), -max_lat_v, max_lat_v)
	var eff_avoid_gain: float = maxf(cfg.edge_avoidance, 0.95) if cutout_urgency > 0.01 else cfg.edge_avoidance
	var raw_force: float = (desired_vel - racer.lateral_vel * 0.36) * (4.8 + authority * 5.6) * eff_avoid_gain
	var cap: float = (20.5 if cutout_urgency > 0.01 else 13.0) * eff_avoid_gain

	scratch.cutout_override = cutout_urgency > 0.35
	scratch.cutout_brake = (
		clampf((15.0 - cutout_nearest_ds) / 15.0, 0.25, 1.0)
		if (cutout_urgency > 0.4 and cutout_nearest_ds < 15.0 and absf(cutout_safe_lat - racer.lateral) > 0.40)
		else 0.0
	)

	if has_active_ai_steer and not scratch.cutout_override:
		# Normal tactics stay in control unless a lethal cutout/broken edge demands survival override.
		var safety_urg: float = maxf(hazard_urgency, maxf(funnel_urgency, edge_urgency * 0.85))
		if racer.ai_maneuver == AiTactics.MANEUVER_DIVE_BOMB:
			safety_urg *= 0.85
		scratch.edge_avoid_force = 0.0
		scratch.edge_steering_active = false
		scratch.hazard_avoid_force = clampf(raw_force * safety_urg, -cap, cap)
		scratch.hazard_urgency = safety_urg
		return

	scratch.edge_avoid_force = clampf(raw_force, -cap, cap)
	scratch.edge_steering_active = true
	scratch.hazard_avoid_force = 0.0
	scratch.hazard_urgency = hazard_urgency


static func _apply_pothole_effect(
	racer: StartingGrid.GridRacerState,
	pothole: SimTypes.TrackHazardData,
	flat_lat: float,
	dt: float,
	wheel_bias: float = 0.0
) -> void:
	var sev: float = clampf(pothole.severity, 0.35, 1.0)
	var spd: float = racer.speed
	if spd < 11.0:
		racer.speed = maxf(1.5, spd * (1.0 - 0.52 * sev * dt))
	elif spd < 20.0:
		racer.speed = maxf(2.0, spd * (1.0 - 0.95 * sev * dt))
	else:
		racer.speed = maxf(3.0, spd * (1.0 - 1.45 * sev * dt))

	if racer.hazard_hit_cooldown > 0.0:
		return
	racer.hazard_hit_cooldown = 0.30

	var hole_center: float = (pothole.lat_left + pothole.lat_right) * 0.5
	var rel_lat: float = flat_lat - hole_center
	var kick_side: float = (
		wheel_bias
		if absf(wheel_bias) > 0.1
		else (-1.0 if rel_lat < -0.04 else (1.0 if rel_lat > 0.04 else (-1.0 if ((pothole.edge_seed ^ absi(racer.id.hash())) & 1) == 0 else 1.0)))
	)

	if spd < 11.0:
		# Slow: crisp thud, noticeable nose dip, and mild wheel tug.
		racer.normal_vel -= 0.72 * sev
		racer.pitch_vel -= 1.45 * sev
		racer.roll_vel += kick_side * 1.15 * sev
		racer.lateral_vel += kick_side * 0.50 * sev
		racer.wall_scrub = maxf(racer.wall_scrub, 0.38 * sev)
	elif spd < 20.0:
		# Medium: unmistakable suspension jolt, asymmetric roll/yaw tug, and speed bite.
		racer.normal_vel += 1.45 * sev
		racer.pitch_vel -= 2.45 * sev
		racer.roll_vel += kick_side * 2.55 * sev
		racer.yaw_vel += kick_side * 1.55 * sev
		racer.lateral_vel += kick_side * 2.25 * sev
		racer.speed *= lerpf(0.93, 0.88, sev)
		racer.wall_scrub = maxf(racer.wall_scrub, 0.68 * sev)
	else:
		# Fast: punchy hop, heavy speed loss, sharp swerve kick, real spin-out danger.
		racer.normal_vel += 3.15 * sev
		racer.pitch_vel -= 3.75 * sev
		racer.roll_vel += kick_side * 4.25 * sev
		racer.yaw_vel += kick_side * 2.95 * sev
		racer.lateral_vel += kick_side * (3.75 + 1.85 * sev)
		racer.speed *= lerpf(0.83, 0.74, sev)
		racer.wall_scrub = maxf(racer.wall_scrub, 0.96)
		if sev > 0.56:
			racer.spin_out_timer = maxf(racer.spin_out_timer, 0.34 * sev)


static func _apply_overhang_drop_lean(
	racer: StartingGrid.GridRacerState,
	side: int,
	dt: float,
	input: SimTypes.ControlInputData
) -> bool:
	# Tight drop-lean tug: overhanging a broken edge quickly pulls the car outward,
	# drops the unsupported side downward, and scrubs speed so cars can't cruise half-over air.
	var f_side: float = float(side)
	racer.overhang_side = side
	racer.overhang_timer += dt
	var esc: float = clampf(racer.overhang_timer / 0.14, 0.0, 1.0)
	var counter_saving: bool = (input.steer * f_side) < -0.25
	var pull_force: float = lerpf(8.5, 16.5, esc) * (0.78 if counter_saving else 1.0)

	racer.lateral_vel += f_side * pull_force * dt
	racer.roll_vel += f_side * lerpf(9.5, 18.0, esc) * dt
	racer.yaw_vel += f_side * lerpf(3.5, 8.0, esc) * dt
	racer.normal_vel -= lerpf(4.2, 8.5, esc) * dt
	racer.speed = maxf(2.0, racer.speed * (1.0 - lerpf(1.2, 2.6, esc) * dt))
	racer.wall_scrub = maxf(racer.wall_scrub, 0.65 + esc * 0.35)

	var moving_out_hard: bool = (racer.lateral_vel * f_side) > 1.65 and racer.overhang_timer >= 0.08
	var timed_out: bool = racer.overhang_timer >= (0.22 if counter_saving else 0.14)
	return moving_out_hard or timed_out


static func _apply_lateral_and_rail_physics(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	sample: SimTypes.TrackSampleData,
	input: SimTypes.ControlInputData,
	all_racers: Array,
	rail_geo: TrackGeometry.TrackRailGeometry,
	min_lat_left: float,
	max_lat_right: float,
	launch_pad_s: float,
	dt: float,
	cfg: SceneTypes.PhysicsConfigData,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	racer_idx: int,
	scratch: RigidBody.PhysicsScratch,
	mod: RuleTypes.PhysicsModifierData = null
) -> void:
	var raw_slide: float = mod.side_slide_override if (mod != null and mod.side_slide_override >= 0.0) else cfg.side_slide_scale
	var slide_scale: float = clampf(raw_slide, 0.0, 1.0)
	var grip_scale: float = maxf(0.1, mod.lateral_grip_scale) if mod != null else 1.0
	var edge_scale: float = clampf(mod.edge_avoidance_scale, 0.0, 2.0) if mod != null else 1.0
	var eff_prevent_fall: bool = cfg.prevent_fall_off_track
	if mod != null:
		if mod.allow_rail_vault == 0:
			eff_prevent_fall = true
		elif mod.allow_rail_vault == 1:
			eff_prevent_fall = false

	var centrifugal_lat: float = -racer.speed * racer.speed * sample.curvature_lateral * 0.56 * slide_scale
	var bank_grav_lat: float = -cfg.gravity * sample.right.y * 0.85 * slide_scale
	var allow_exit_steer: bool = (
		racer.finished
		and not racer.on_finale_spur
		and course.is_closed_loop
		and course.finale_spur != null
	)
	var steer_auth: float = clampf(mod.steer_authority_scale, 0.4, 2.4) if mod != null else 1.0
	var steer_force: float = (input.steer if (not racer.finished or allow_exit_steer) else 0.0) * 16.5 * racer.spec.lateral_grip * grip_scale * steer_auth

	var is_manual_drive: bool = input.drive_mode == "simple" or input.drive_mode == "expert"
	scratch.cutout_override = false
	scratch.cutout_brake = 0.0
	if (
		not is_manual_drive
		and (cfg.edge_avoidance * edge_scale) > 0.01
		and not racer.finished
		and not sample.is_loop
		and racer.s > launch_pad_s
		and racer.speed > 2.5
	):
		_compute_edge_avoidance_force(
			racer,
			course,
			sample,
			input,
			all_racers,
			min_lat_left,
			max_lat_right,
			launch_pad_s,
			dt,
			cfg,
			spatial_index,
			racer_idx,
			scratch
		)
		scratch.edge_avoid_force *= edge_scale
		scratch.hazard_avoid_force *= edge_scale
	else:
		scratch.edge_avoid_force = 0.0
		scratch.edge_steering_active = false
		scratch.hazard_avoid_force = 0.0
		scratch.hazard_urgency = 0.0

	if scratch.cutout_override:
		# Survival wins: suppress conflicting tactical steering and scrub excess speed so the car can clear the gap.
		steer_force *= 0.2
		if scratch.cutout_brake > 0.01 and racer.speed > 11.5:
			racer.speed = maxf(11.5, racer.speed - (14.0 * scratch.cutout_brake) * dt)

	var extra_no_slide_damp: float = 0.0 if (scratch.edge_steering_active or absf(input.steer) >= 0.05) else (1.0 - slide_scale) * 1.9
	var lat_damping: float = -racer.lateral_vel * (cfg.lateral_damping * racer.spec.lateral_grip * grip_scale + extra_no_slide_damp)
	var blended_avoid: float = scratch.edge_avoid_force + scratch.hazard_avoid_force

	racer.lateral_vel += (steer_force + centrifugal_lat + bank_grav_lat + blended_avoid + lat_damping) * dt
	racer.lateral += racer.lateral_vel * dt

	scratch.centrifugal_lat = centrifugal_lat
	scratch.bank_grav_lat = bank_grav_lat
	scratch.vaulted = false

	if racer.lateral > max_lat_right:
		var impact_lat: float = racer.lateral_vel
		var base_rail_h: float = maxf(0.25, cfg.rail_height)
		var right_vault_speed: float = cfg.rail_vault_threshold * maxf(1.0, rail_geo.right_wall_height / base_rail_h)
		var fp: float = clampf(cfg.flip_prevention, 0.0, 1.0)
		var rail_rot_scale: float = 1.0 - fp * 0.78
		if not eff_prevent_fall and not sample.is_loop and impact_lat > right_vault_speed and racer.s > 14.0:
			var vault_vel: Vector3 = (
				sample.tangent * (racer.speed * 0.88)
				+ sample.right * (impact_lat * 0.78)
				+ rail_geo.flat_up * (2.8 + (impact_lat - right_vault_speed) * 0.35)
			)
			RigidBody.launch_into_free_flight(
				racer,
				vault_vel,
				rail_geo.flat_up * 0.06,
				0.5 * rail_rot_scale,
				4.0 * rail_rot_scale,
				-1.6 * rail_rot_scale,
				false
			)
			AirbornePhysics.step_airborne_physics(racer, course, dt, cfg, scratch.pack_mean_s, scratch, input)
			scratch.vaulted = true
			return
		racer.lateral = max_lat_right
		if impact_lat > 0.05:
			var wall_bounce_e: float = clampf(0.15 + cfg.bounce_restitution * 0.88, 0.15, 0.85)
			var is_banked: bool = absf(rail_geo.bank_angle) > 0.05
			racer.wall_scrub = minf(1.0, impact_lat * 0.35 + 0.12)
			racer.lateral_vel = -impact_lat * wall_bounce_e
			racer.speed *= maxf(0.88, 1.0 - impact_lat * 0.013)
			racer.roll_vel -= minf(3.8, impact_lat * 0.55) * rail_rot_scale
			racer.yaw_vel += minf(3.0, impact_lat * 0.38) * rail_rot_scale
			var normal_kick_cap: float = 0.25 if eff_prevent_fall else 0.9
			racer.normal_vel += minf(0.35, impact_lat * 0.03) if is_banked else minf(normal_kick_cap, impact_lat * (0.025 if eff_prevent_fall else 0.1))
	elif racer.lateral < min_lat_left:
		var impact_lat: float = -racer.lateral_vel
		var base_rail_h: float = maxf(0.25, cfg.rail_height)
		var left_vault_speed: float = cfg.rail_vault_threshold * maxf(1.0, rail_geo.left_wall_height / base_rail_h)
		var fp: float = clampf(cfg.flip_prevention, 0.0, 1.0)
		var rail_rot_scale: float = 1.0 - fp * 0.78
		if not eff_prevent_fall and not sample.is_loop and impact_lat > left_vault_speed and racer.s > 14.0:
			var vault_vel: Vector3 = (
				sample.tangent * (racer.speed * 0.88)
				+ sample.right * (-impact_lat * 0.78)
				+ rail_geo.flat_up * (2.8 + (impact_lat - left_vault_speed) * 0.35)
			)
			RigidBody.launch_into_free_flight(
				racer,
				vault_vel,
				rail_geo.flat_up * 0.06,
				0.5 * rail_rot_scale,
				-4.0 * rail_rot_scale,
				1.6 * rail_rot_scale,
				false
			)
			AirbornePhysics.step_airborne_physics(racer, course, dt, cfg, scratch.pack_mean_s, scratch, input)
			scratch.vaulted = true
			return
		racer.lateral = min_lat_left
		if impact_lat > 0.05:
			var wall_bounce_e: float = clampf(0.15 + cfg.bounce_restitution * 0.88, 0.15, 0.85)
			var is_banked: bool = absf(rail_geo.bank_angle) > 0.05
			racer.wall_scrub = minf(1.0, impact_lat * 0.35 + 0.12)
			racer.lateral_vel = impact_lat * wall_bounce_e
			racer.speed *= maxf(0.88, 1.0 - impact_lat * 0.013)
			racer.roll_vel += minf(3.8, impact_lat * 0.55) * rail_rot_scale
			racer.yaw_vel -= minf(3.0, impact_lat * 0.38) * rail_rot_scale
			var normal_kick_cap: float = 0.25 if eff_prevent_fall else 0.9
			racer.normal_vel += minf(0.35, impact_lat * 0.03) if is_banked else minf(normal_kick_cap, impact_lat * (0.025 if eff_prevent_fall else 0.1))


static func _step_finale_spur_travel(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	dt: float,
	scratch: RigidBody.PhysicsScratch,
	finale_controller: FinaleController,
	finale_ctx: FinaleTypes.FinaleRuntimeContext
) -> bool:
	var spur: SimTypes.TrackCourseData = course.finale_spur
	if spur == null or spur.samples.is_empty():
		return false
	var cruise_spd: float = maxf(12.0, racer.speed)
	var smp := scratch.updated_sample
	TrackGeometry.sample_track_at_s_into(spur, racer.spur_s, smp)
	var apex_factor: float = maxf(0.84, 1.0 - racer.lateral * smp.curvature_lateral)
	racer.spur_s += (cruise_spd / apex_factor) * dt
	if racer.spur_s >= spur.total_length - 0.15:
		racer.spur_s = spur.total_length
		racer.crossed_finale = true
		if finale_controller != null:
			finale_controller.on_racer_cross_finale(racer, finale_ctx)
		else:
			WaterSplashFinale.launch_default_splash(racer, course, scratch)
		return true
	TrackGeometry.sample_track_at_s_into(spur, racer.spur_s, smp)
	var min_lat_spur: float = -smp.half_width + 0.42
	var max_lat_spur: float = smp.half_width - 0.42
	if finale_controller != null:
		finale_controller.step_pre_finale_approach(
			racer,
			maxf(0.0, spur.total_length - racer.spur_s),
			smp,
			null,
			min_lat_spur,
			max_lat_spur,
			finale_ctx,
			dt
		)
		cruise_spd = maxf(12.0, racer.speed)
	racer.lateral_vel *= exp(-6.5 * dt)
	racer.lateral += racer.lateral_vel * dt
	var lat_clamped: float = clampf(racer.lateral, min_lat_spur, max_lat_spur)
	if absf(racer.lateral - lat_clamped) > 1e-4:
		racer.lateral = lerpf(racer.lateral, lat_clamped, minf(1.0, dt * 10.0))
		if (racer.lateral >= max_lat_spur and racer.lateral_vel > 0.0) or (racer.lateral <= min_lat_spur and racer.lateral_vel < 0.0):
			racer.lateral_vel *= -0.25
	var damp_t: float = minf(1.0, dt * 9.0)
	racer.normal_offset = lerpf(racer.normal_offset, 0.0, damp_t)
	racer.normal_vel *= exp(-10.0 * dt)
	var target_roll: float = clampf(-cruise_spd * cruise_spd * smp.curvature_lateral * 0.005, -0.16, 0.16)
	var target_yaw: float = clampf(-atan2(racer.lateral_vel, maxf(6.0, cruise_spd)) * 0.45, -0.24, 0.24)
	racer.pitch_offset = lerpf(racer.pitch_offset, 0.0, damp_t)
	racer.roll_offset = lerpf(racer.roll_offset, target_roll, damp_t)
	racer.yaw_offset = lerpf(racer.yaw_offset, target_yaw, damp_t)
	racer.pitch_vel *= exp(-10.0 * dt)
	racer.roll_vel *= exp(-10.0 * dt)
	racer.yaw_vel *= exp(-10.0 * dt)
	racer.pos = smp.pos + smp.right * racer.lateral + smp.normal * (0.04 + maxf(0.0, racer.normal_offset))
	var align_t: float = minf(1.0, dt * 14.0)
	var next_fwd: Vector3 = Vec3Math.safe_normalize(racer.forward.lerp(smp.tangent, align_t), smp.tangent)
	var next_up: Vector3 = Vec3Math.safe_normalize(racer.up.lerp(smp.normal, align_t), smp.normal)
	var next_right: Vector3 = Vec3Math.safe_normalize(next_fwd.cross(next_up), smp.right)
	next_up = Vec3Math.safe_normalize(next_right.cross(next_fwd), smp.normal)
	racer.forward = next_fwd
	racer.right = next_right
	racer.up = next_up
	racer.speed = cruise_spd
	racer.vel = smp.tangent * cruise_spd + smp.right * racer.lateral_vel
	racer.s = maxf(0.0, course.spur_branch_s) + racer.spur_s
	racer.total_s = float(racer.lap) * course.total_length + racer.spur_s
	racer.wheel_spin += (cruise_spd / 0.2) * dt
	return true



static func _step_on_track_suspension_and_pose(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	sample: SimTypes.TrackSampleData,
	normal_accel: float,
	centrifugal_lat: float,
	bank_grav_lat: float,
	dt: float,
	cfg: SceneTypes.PhysicsConfigData,
	scratch: RigidBody.PhysicsScratch,
	hint_lo: int,
	mod: RuleTypes.PhysicsModifierData = null
) -> int:
	var down_pull: float = maxf(cfg.gravity * 0.6, normal_accel)
	if racer.normal_offset > 0.0 or racer.normal_vel > 0.0:
		racer.normal_vel -= down_pull * dt
		racer.normal_offset += racer.normal_vel * dt
		if racer.normal_offset > 0.36 and not sample.is_loop:
			var hop_vel: Vector3 = (
				sample.tangent * racer.speed
				+ sample.right * racer.lateral_vel
				+ sample.normal * racer.normal_vel
			)
			RigidBody.launch_into_free_flight(racer, hop_vel, Vector3.ZERO, 0.0, 0.0, 0.0, false)
			return hint_lo
		if racer.normal_offset <= 0.0:
			racer.normal_offset = 0.0
			if racer.normal_vel < -0.75:
				racer.normal_vel = -racer.normal_vel * clampf(cfg.bounce_restitution * 0.86, 0.05, 0.72)
			else:
				racer.normal_vel = 0.0

	var max_yaw: float = clampf(mod.max_yaw_offset, 0.25, 1.45) if mod != null else 0.72
	var slip_yaw_cap: float = 0.45 if max_yaw <= 0.73 else (max_yaw * 0.85)
	var slip_yaw_target: float = 0.0
	if absf(racer.lateral_vel) > 1e-5:
		var slip_gain: float = 0.65 if max_yaw <= 0.73 else 0.95
		slip_yaw_target = clampf(
			-atan2(racer.lateral_vel, maxf(4.5, absf(racer.speed))) * slip_gain,
			-slip_yaw_cap,
			slip_yaw_cap
		)
	var bank_roll_target: float = clampf(
		(centrifugal_lat + bank_grav_lat) * 0.012 + racer.lateral_vel * 0.025,
		-0.22,
		0.22
	)
	var rot_damp_scale: float = scratch.cached_rot_damp_scale
	var level_k: float = scratch.cached_level_k
	var pitch_damp: float = scratch.cached_pitch_damp
	var roll_damp: float = scratch.cached_roll_damp

	racer.pitch_vel += (-level_k * racer.pitch_offset - pitch_damp * racer.pitch_vel) * dt
	racer.roll_vel += (-(level_k - 4.0) * (racer.roll_offset - bank_roll_target) - roll_damp * racer.roll_vel) * dt
	racer.yaw_vel += (-26.0 * (racer.yaw_offset - slip_yaw_target) - 4.6 * rot_damp_scale * racer.yaw_vel) * dt

	if racer.spin_out_timer > 0.0:
		racer.spin_out_timer = maxf(0.0, racer.spin_out_timer - dt)
		var spin_dir: float = 1.0 if racer.yaw_offset >= 0.0 else -1.0
		racer.yaw_vel += spin_dir * 6.5 * dt
		racer.speed = maxf(2.0, racer.speed * (1.0 - 0.55 * dt))

	racer.pitch_offset = clampf(racer.pitch_offset + racer.pitch_vel * dt, -0.62, 0.62)
	racer.roll_offset = clampf(racer.roll_offset + racer.roll_vel * dt, -0.62, 0.62)
	racer.yaw_offset = clampf(racer.yaw_offset + racer.yaw_vel * dt, -max_yaw, max_yaw)
	racer.drift_intensity = (
		clampf((absf(racer.yaw_offset) - 0.14) / 0.55, 0.0, 1.0)
		* clampf(racer.speed / 12.0, 0.0, 1.0)
	)

	var updated := scratch.updated_sample
	var next_hint: int = hint_lo
	if absf(racer.s - sample.s) < 1e-7:
		updated.pos = sample.pos
		updated.tangent = sample.tangent
		updated.normal = sample.normal
		updated.right = sample.right
	else:
		next_hint = RigidBody.sample_track_fast_into(course, racer.s, updated, hint_lo)
		if not updated.is_gap:
			var post_body_hw: float = 0.36 + (absf(sin(racer.yaw_offset)) * 0.32 if absf(racer.yaw_offset) > 1e-5 else 0.0)
			var post_bounds: Vector2 = TrackGeometry.compute_lateral_bounds_into(
				updated, cfg.rail_height, post_body_hw, scratch.rail_geo
			)
			var post_broken: int = (
				TrackHazards.get_broken_side_mask(course.hazards, racer.s)
				if (not updated.is_loop and not course.hazards.is_empty())
				else 0
			)
			if (post_broken & 2) == 0 and racer.lateral > post_bounds.y:
				racer.lateral = post_bounds.y
				if racer.lateral_vel > 0.0:
					racer.lateral_vel = 0.0
			elif (post_broken & 1) == 0 and racer.lateral < post_bounds.x:
				racer.lateral = post_bounds.x
				if racer.lateral_vel < 0.0:
					racer.lateral_vel = 0.0
	var pitch_sin: float = absf(sin(racer.pitch_offset)) if absf(racer.pitch_offset) > 1e-5 else 0.0
	var roll_sin: float = absf(sin(racer.roll_offset)) if absf(racer.roll_offset) > 1e-5 else 0.0
	var body_tilt_clearance: float = minf(0.18, pitch_sin * 0.42 + roll_sin * 0.24)
	racer.pos = (
		updated.pos
		+ updated.right * racer.lateral
		+ updated.normal * (0.02 + racer.normal_offset + body_tilt_clearance)
	)
	racer.forward = updated.tangent
	racer.up = updated.normal
	racer.right = updated.right
	racer.vel = (
		updated.tangent * racer.speed
		+ updated.right * racer.lateral_vel
		+ updated.normal * racer.normal_vel
	)
	racer.wheel_spin += (racer.speed / 0.2) * dt
	return next_hint


static func step_racer_physics(
	racer_in: SimTypes.RacerStateData,
	course: SimTypes.TrackCourseData,
	input_in: SimTypes.ControlInputData,
	all_racers: Array,
	dt: float,
	race_time: float,
	allow_launch: bool,
	cfg: SceneTypes.PhysicsConfigData = null,
	spatial_index: SpatialIndex.TrackSpatialIndex = null,
	racer_idx: int = -1,
	scratch: RigidBody.PhysicsScratch = null,
	mod: RuleTypes.PhysicsModifierData = null,
	finale_controller: FinaleController = null,
	finale_ctx: FinaleTypes.FinaleRuntimeContext = null
) -> void:
	var racer := racer_in as StartingGrid.GridRacerState
	if racer == null:
		return
	step_grid_racer_physics(
		racer,
		course,
		input_in,
		all_racers,
		dt,
		race_time,
		allow_launch,
		cfg,
		spatial_index,
		racer_idx,
		scratch,
		mod,
		finale_controller,
		finale_ctx
	)


static func step_grid_racer_physics(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	input_in: SimTypes.ControlInputData,
	all_racers: Array,
	dt: float,
	race_time: float,
	allow_launch: bool,
	cfg: SceneTypes.PhysicsConfigData = null,
	spatial_index: SpatialIndex.TrackSpatialIndex = null,
	racer_idx: int = -1,
	scratch: RigidBody.PhysicsScratch = null,
	mod: RuleTypes.PhysicsModifierData = null,
	finale_controller: FinaleController = null,
	finale_ctx: FinaleTypes.FinaleRuntimeContext = null
) -> void:
	if racer == null or course == null or course.samples.is_empty():
		return
	var active_cfg: SceneTypes.PhysicsConfigData = cfg if cfg != null else PhysicsConfig.get_default_config()
	var input: SimTypes.ControlInputData = input_in if input_in != null else _get_default_input()
	var sc: RigidBody.PhysicsScratch = scratch if scratch != null else RigidBody.get_default_scratch()
	sc.sync_physics_config_cache(active_cfg)

	racer.just_landed_impact = 0.0
	racer.just_splashed = false
	racer.just_splashed_ocean = false
	racer.just_respawned = false
	racer.just_takedown_impact = 0.0
	racer.just_completed_lap = false
	racer.wall_scrub = 0.0
	racer.rubber_band_active = false

	if racer.spawn_pop_timer > 0.0:
		racer.spawn_pop_timer = maxf(0.0, racer.spawn_pop_timer - dt)
	if not allow_launch:
		return

	if racer.post_finale_mode != FinaleTypes.POST_NONE:
		if finale_controller != null:
			finale_controller.step_post_finale_racer(racer, finale_ctx, dt)
		elif racer.in_water:
			WaterPhysics.step_open_ocean_finish_physics(racer, dt, course.floor_y)
		elif racer.diving_to_ocean:
			WaterPhysics.step_ocean_finish_dive_physics(racer, course, dt, race_time, active_cfg, course.floor_y)
		return
	if racer.in_water:
		WaterPhysics.step_open_ocean_finish_physics(racer, dt, course.floor_y)
		return
	if racer.in_ocean or racer.respawning:
		WaterPhysics.step_ocean_respawn_physics(racer, course, dt, sc.respawn_sample)
		return
	if racer.eliminated and not racer.airborne:
		# Eliminated racers never snap back onto active driving physics.
		if not racer.hidden_for_respawn and racer.speed > 0.05:
			racer.speed = maxf(0.0, racer.speed * exp(-4.5 * dt))
			racer.vel = racer.vel * exp(-4.5 * dt)
		return
	if racer.diving_to_ocean:
		WaterPhysics.step_ocean_finish_dive_physics(racer, course, dt, race_time, active_cfg, course.floor_y)
		return
	if course.is_closed_loop and racer.on_finale_spur and course.finale_spur != null:
		if _step_finale_spur_travel(racer, course, dt, sc, finale_controller, finale_ctx):
			return

	var gate_s: float = course.start_gate_s if course.start_gate_s > 0.0 else 12.6
	var launch_pad_s: float = maxf(11.5, gate_s - 1.1)
	if racer.s < launch_pad_s and racer.speed < 5.5 and not racer.finished and not racer.airborne:
		racer.speed += 9.5 * dt

	_compute_pack_metrics(racer, all_racers, spatial_index, racer_idx, sc)

	if racer.airborne:
		AirbornePhysics.step_airborne_physics(
			racer, course, dt, active_cfg, sc.pack_mean_s, sc, input, finale_controller, finale_ctx
		)
		return
	racer.outside_barrier = false

	var has_hint: bool = racer_idx >= 0 and racer_idx < sc.sample_hints.size()
	var hint_lo: int = sc.sample_hints[racer_idx] if has_hint else -1
	var sample := sc.track_sample
	hint_lo = RigidBody.sample_track_fast_into(course, racer.s, sample, hint_lo)
	if has_hint:
		sc.sample_hints[racer_idx] = hint_lo

	# Track drafting exit to trigger a brief overtake slingshot burst.
	if racer.draft_slingshot_timer > 0.0:
		racer.draft_slingshot_timer = maxf(0.0, racer.draft_slingshot_timer - dt)
	if racer.prev_drafting and not racer.drafting and racer.speed > 14.0 and not racer.finished:
		racer.draft_slingshot_timer = 1.05
	racer.prev_drafting = racer.drafting

	# Compute straightness factor (0 = tight turn, 1 = fast straight) for straight-line pacing.
	var curv_abs: float = absf(sample.curvature_lateral)
	if not sample.is_loop and course.total_length > 10.0:
		var look_straight_s: float = fposmod(racer.s + 10.0, course.total_length) if course.is_closed_loop else minf(course.total_length, racer.s + 10.0)
		TrackGeometry.sample_track_at_s_into(course, look_straight_s, sc.probe_sample)
		curv_abs = maxf(curv_abs, absf(sc.probe_sample.curvature_lateral))
	sc.is_straight_factor = clampf(1.0 - (curv_abs - 0.008) / 0.055, 0.0, 1.0)

	racer.hazard_hit_cooldown = maxf(0.0, racer.hazard_hit_cooldown - dt)
	var hazard_cutout_hit: bool = false
	var overhang_tip_side: int = 0
	if not sample.is_gap and not sample.is_loop and not course.hazards.is_empty():
		const WHEEL_HALF_TRACK: float = 0.34
		var h_bank_eff: float = sample.bank_angle
		var h_cos_b: float = maxf(0.55, cos(h_bank_eff))
		var h_flat_lat: float = racer.lateral * h_cos_b
		var h_left_lat: float = h_flat_lat - WHEEL_HALF_TRACK
		var h_right_lat: float = h_flat_lat + WHEEL_HALF_TRACK
		var cut_center: bool = TrackHazards.is_cutout_at(course.hazards, racer.s, h_flat_lat)
		var cut_left: bool = TrackHazards.is_cutout_at(course.hazards, racer.s, h_left_lat)
		var cut_right: bool = TrackHazards.is_cutout_at(course.hazards, racer.s, h_right_lat)
		if cut_center or (cut_left and cut_right):
			hazard_cutout_hit = true
		elif cut_left or cut_right:
			var oh_side: int = -1 if cut_left else 1
			if _apply_overhang_drop_lean(racer, oh_side, dt, input):
				hazard_cutout_hit = true
				overhang_tip_side = oh_side
		else:
			racer.overhang_side = 0
			racer.overhang_timer = maxf(0.0, racer.overhang_timer - dt * 3.5)

		if not hazard_cutout_hit:
			var pothole: SimTypes.TrackHazardData = TrackHazards.find_pothole_at(course.hazards, racer.s, h_flat_lat)
			var ph_bias: float = 0.0
			if pothole == null:
				pothole = TrackHazards.find_pothole_at(course.hazards, racer.s, h_left_lat)
				if pothole != null:
					ph_bias = -1.0
			if pothole == null:
				pothole = TrackHazards.find_pothole_at(course.hazards, racer.s, h_right_lat)
				if pothole != null:
					ph_bias = 1.0
			if pothole != null:
				_apply_pothole_effect(racer, pothole, h_flat_lat, dt, ph_bias)
	else:
		racer.overhang_side = 0
		racer.overhang_timer = 0.0

	if sample.is_gap or hazard_cutout_hit:
		var tip_f: float = float(overhang_tip_side)
		racer.overhang_side = 0
		racer.overhang_timer = 0.0
		if hazard_cutout_hit:
			# Broken track & holes drop cars down cleanly instead of popping them off the seam.
			# Only the very fastest cars carry enough momentum to skim a short opening.
			var fast_t: float = clampf((racer.speed - 25.0) / 9.0, 0.0, 1.0)
			var entry_speed: float = racer.speed * lerpf(0.78, 0.90, fast_t)
			var drop_kick: float = lerpf(4.6, 0.35, fast_t) + (1.4 if overhang_tip_side != 0 else 0.0)
			var entry_nvel: float = minf(0.0, racer.normal_vel) - drop_kick
			var launch_vel: Vector3 = (
				sample.tangent * entry_speed
				+ sample.right * (racer.lateral_vel + tip_f * 3.2)
				+ sample.normal * entry_nvel
			)
			# Positive pitch_vel pitches nose downward around local left axis.
			var drop_pitch_kick: float = lerpf(3.1, 0.35, fast_t)
			var drop_roll_kick: float = clampf(racer.lateral_vel * 0.14 + tip_f * 4.4, -5.2, 5.2)
			racer.speed = entry_speed
			racer.hazard_airborne = true
			RigidBody.launch_into_free_flight(
				racer,
				launch_vel,
				Vector3.ZERO,
				drop_pitch_kick,
				drop_roll_kick,
				-racer.lateral_vel * 0.06,
				false
			)
			AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input)
			return
		var launch_vel: Vector3 = (
			sample.tangent * racer.speed
			+ sample.right * (racer.lateral_vel + tip_f * 2.4)
			+ sample.normal * maxf(0.0, racer.normal_vel)
		)
		var lip_pitch_kick: float = -clampf(sample.curvature_normal * racer.speed * 0.2, -1.0, 1.2)
		var lip_roll_kick: float = clampf(racer.lateral_vel * 0.1 + tip_f * 3.4, -4.2, 4.2)
		racer.hazard_airborne = false
		RigidBody.launch_into_free_flight(
			racer,
			launch_vel,
			Vector3.ZERO,
			lip_pitch_kick,
			lip_roll_kick,
			-racer.lateral_vel * 0.04,
			false
		)
		AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input)
		return

	var is_manual_drive: bool = input.drive_mode == "simple" or input.drive_mode == "expert"
	var is_expert: bool = input.drive_mode == "expert"
	var use_tuck: bool = input.tuck and not is_manual_drive
	var use_brake: bool = input.brake and (is_expert or not is_manual_drive)

	var gravity: float = active_cfg.gravity
	var eff_mass: float = racer.spec.mass * active_cfg.car_weight
	var grav_along_tangent: float = -gravity * sample.tangent.y
	var grav_into_track: float = gravity * sample.normal.y
	var centripetal: float = racer.speed * racer.speed * sample.curvature_normal
	var aero_downforce: float = (
		((racer.spec.downforce_coeff * active_cfg.downforce) / active_cfg.car_weight)
		* racer.speed
		* racer.speed
		* (1.15 if use_tuck else 1.0)
	)
	var normal_accel: float = centripetal + grav_into_track + aero_downforce

	racer.g_force = maxf(0.0, normal_accel / maxf(1.0, gravity))
	if racer.g_force > racer.peak_g_force:
		racer.peak_g_force = racer.g_force

	if sample.is_loop and sample.normal.y < -0.2 and normal_accel < -0.8:
		var detach_vel: Vector3 = sample.tangent * racer.speed + sample.right * racer.lateral_vel
		RigidBody.launch_into_free_flight(racer, detach_vel, sample.normal * 0.14, 0.8, 0.35, 0.0, true)
		AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input)
		return

	var crest_hold_margin: float = active_cfg.crest_grip
	if not sample.is_loop and racer.s > 13.0 and normal_accel < -crest_hold_margin:
		var launch_vel: Vector3 = (
			sample.tangent * racer.speed
			+ sample.right * racer.lateral_vel
			+ sample.normal * maxf(0.12, racer.normal_vel + (-normal_accel - crest_hold_margin) * 0.02)
		)
		var crest_pitch_kick: float = clampf(-sample.curvature_normal * racer.speed * 0.1, 0.08, 1.1)
		RigidBody.launch_into_free_flight(
			racer,
			launch_vel,
			sample.normal * 0.04,
			crest_pitch_kick,
			racer.lateral_vel * 0.08,
			0.0,
			false
		)
		AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input)
		return

	var stunt_floor_accel: float = 0.0
	var speed_mult_mod: float = clampf(mod.speed_multiplier, 0.25, 2.0) if mod != null else 1.0
	if sample.stunt_floor_speed > 0.0 and not racer.finished and not use_brake:
		var target_floor: float = sample.stunt_floor_speed * speed_mult_mod
		if racer.speed < target_floor:
			var deficit: float = target_floor - racer.speed
			var uphill_comp: float = maxf(0.0, -grav_along_tangent)
			stunt_floor_accel = minf(38.0, uphill_comp + deficit * 4.5 + 6.0)

	var rolling_resist: float = racer.spec.rolling_coeff * active_cfg.rolling_resistance * maxf(0.0, normal_accel)
	var effective_drag: float = racer.spec.drag_coeff * active_cfg.air_drag
	if use_tuck and not racer.finished:
		effective_drag *= 0.8
	if racer.drafting:
		effective_drag *= 0.78
	var aero_drag: float = (effective_drag * racer.speed * absf(racer.speed)) / eff_mass

	_compute_rubber_band_and_min_speed(
		racer,
		sample,
		input,
		all_racers,
		launch_pad_s,
		grav_along_tangent,
		active_cfg,
		sc,
		mod
	)

	var manual_accel: float = 0.0
	if is_expert and not racer.finished and not use_brake and input.throttle > 0.01:
		var throttle_val: float = clampf(input.throttle, 0.0, 1.0)
		var speed_headroom: float = clampf(1.0 - maxf(0.0, racer.speed - 26.0) / 24.0, 0.18, 1.0)
		manual_accel = throttle_val * 18.0 * speed_headroom

	var brake_decel: float = (22.0 if is_expert else 18.0) * racer.spec.lateral_grip if (use_brake and not racer.finished) else 0.0
	var prev_speed: float = racer.speed
	var sign_vel: float = 1.0 if racer.speed >= 0.0 else -1.0
	var friction_sign: float = sign_vel if absf(racer.speed) > 0.05 else 0.0
	var total_accel: float = (
		grav_along_tangent
		+ stunt_floor_accel
		+ manual_accel
		+ sc.rubber_band_push
		- sc.leader_trim_drag
		- friction_sign * (rolling_resist + absf(aero_drag) + brake_decel)
	)

	racer.speed += total_accel * dt
	if is_expert and use_brake and prev_speed >= 0.0 and racer.speed < 0.0:
		racer.speed = 0.0
	if (
		active_cfg.min_car_speed > 0.1
		and not racer.finished
		and not use_brake
		and racer.s > launch_pad_s
		and racer.speed < 0.0
	):
		racer.speed = minf(active_cfg.min_car_speed, maxf(2.5, active_cfg.min_car_speed * 0.45))

	if (
		not racer.finished
		and racer.speed < 2.2
		and not use_brake
		and (not sample.is_loop or sample.normal.y > -0.15)
	):
		racer.stall_timer += dt
		if racer.stall_timer > 1.5:
			racer.speed = 18.0 if sample.is_loop else 14.5
			racer.stall_timer = 0.0
	elif racer.speed > 5.0:
		racer.stall_timer = 0.0
	else:
		racer.stall_timer = maxf(0.0, racer.stall_timer - dt * 0.4)

	var body_half_width: float = 0.36 + (absf(sin(racer.yaw_offset)) * 0.32 if absf(racer.yaw_offset) > 1e-5 else 0.0)
	var rail_geo: TrackGeometry.TrackRailGeometry = sc.rail_geo
	var lat_bounds: Vector2 = TrackGeometry.compute_lateral_bounds_into(
		sample, active_cfg.rail_height, body_half_width, rail_geo
	)
	var min_lat_left: float = lat_bounds.x
	var max_lat_right: float = lat_bounds.y
	if not sample.is_loop and not course.hazards.is_empty():
		var broken_mask: int = TrackHazards.get_broken_side_mask(course.hazards, racer.s)
		if (broken_mask & 1) != 0:
			min_lat_left = -1e9
		if (broken_mask & 2) != 0:
			max_lat_right = 1e9

	_apply_lateral_and_rail_physics(
		racer,
		course,
		sample,
		input,
		all_racers,
		rail_geo,
		min_lat_left,
		max_lat_right,
		launch_pad_s,
		dt,
		active_cfg,
		spatial_index,
		racer_idx,
		sc,
		mod
	)
	if sc.vaulted:
		return

	if finale_controller != null and not course.is_closed_loop and not course.is_endless_demo and not racer.crossed_finale:
		var dist_to_finale: float = maxf(0.0, course.total_length - racer.s)
		finale_controller.step_pre_finale_approach(
			racer,
			dist_to_finale,
			sample,
			input,
			min_lat_left,
			max_lat_right,
			finale_ctx,
			dt
		)

	var prev_s: float = racer.s
	var apex_factor: float = maxf(0.84, 1.0 - racer.lateral * sample.curvature_lateral)
	racer.s += (racer.speed / apex_factor) * dt
	if not course.is_closed_loop and racer.s < 0.2:
		racer.s = 0.2
		racer.speed = maxf(0.0, racer.speed)
	elif course.is_closed_loop and course.total_length > 1e-4 and racer.s < 0.0:
		racer.s = fposmod(racer.s, course.total_length)

	if course.is_closed_loop and course.checkpoints.size() >= 3:
		var cp_window: float = maxf(25.0, course.total_length * 0.35)
		while racer.checkpoint_index < course.checkpoints.size():
			var cp_s: float = course.checkpoints[racer.checkpoint_index]
			if racer.s >= cp_s and racer.s <= cp_s + cp_window:
				racer.checkpoint_index += 1
			else:
				break
	else:
		while (
			racer.checkpoint_index < course.checkpoints.size()
			and racer.s >= course.checkpoints[racer.checkpoint_index]
		):
			racer.checkpoint_index += 1
	if racer.speed > racer.top_speed:
		racer.top_speed = racer.speed

	if course.is_closed_loop and course.total_length > 1e-4:
		var wrapped_lap: bool = false
		if racer.s >= course.total_length:
			wrapped_lap = true
			var required_cp: int = maxi(0, course.checkpoints.size() - 1)
			racer.s = fposmod(racer.s, course.total_length)
			if course.checkpoints.size() < 3 or racer.checkpoint_index >= required_cp:
				racer.lap += 1
				racer.just_completed_lap = true
				racer.checkpoint_index = 0
			hint_lo = 0
		racer.total_s = float(racer.lap) * course.total_length + racer.s
		if (
			racer.finished
			and not racer.on_finale_spur
			and course.finale_spur != null
			and not course.finale_spur.samples.is_empty()
		):
			if racer.speed < 14.0:
				racer.speed = 14.0
			var br_s: float = maxf(0.0, course.spur_branch_s)
			var crossed_branch: bool = (
				br_s <= 1.0
				or (not wrapped_lap and prev_s < br_s and racer.s >= br_s)
				or (wrapped_lap and (prev_s < br_s or racer.s >= br_s))
				or (racer.s >= br_s and racer.s <= br_s + 12.0)
			)
			if crossed_branch:
				racer.on_finale_spur = true
				racer.spur_s = maxf(0.0, racer.s - br_s)
	else:
		racer.total_s = racer.s
		if not course.is_endless_demo and racer.s >= course.total_length - 0.15:
			racer.crossed_finale = true
			if finale_controller != null:
				finale_controller.on_racer_cross_finale(racer, finale_ctx)
			else:
				WaterSplashFinale.launch_default_splash(racer, course, sc)
			return

	var next_hint: int = _step_on_track_suspension_and_pose(
		racer,
		course,
		sample,
		normal_accel,
		sc.centrifugal_lat,
		sc.bank_grav_lat,
		dt,
		active_cfg,
		sc,
		hint_lo,
		mod
	)
	if has_hint:
		sc.sample_hints[racer_idx] = next_hint
