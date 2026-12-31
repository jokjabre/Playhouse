class_name TrackPhysics extends RefCounted
## Pure RefCounted on-track vehicle dynamics, invisible stunt momentum floors, rubber-banding, lateral rail physics, and suspension.

static var _default_input: SimTypes.ControlInputData = null


static func _get_default_input() -> SimTypes.ControlInputData:
	if _default_input == null:
		_default_input = SimTypes.ControlInputData.new()
	return _default_input


static func _has_water_flow(course: SimTypes.TrackCourseData) -> bool:
	return course != null and course.track_type_id == "water-chute"


static func _compute_pack_metrics(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	spatial_index: SpatialIndex.TrackSpatialIndex,
	racer_idx: int,
	scratch: RigidBody.PhysicsScratch,
	car_scale: float = 1.0
) -> void:
	racer.drafting = false
	var draft_lat_m: float = 1.05 * car_scale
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
				if ds > 11.5:
					break
				if (
					ds > 1.5
					and spatial_index.racer_draft_eligible[other_idx] != 0
					and absf(spatial_index.racer_lateral[other_idx] - racer.lateral) < draft_lat_m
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
				if ds > 1.5 and ds < 11.5 and absf(other.lateral - racer.lateral) < draft_lat_m:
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
	race_time: float,
	cfg: SceneTypes.PhysicsConfigData,
	scratch: RigidBody.PhysicsScratch,
	mod: RuleTypes.PhysicsModifierData = null,
	pack_catch_up: bool = true
) -> void:
	var is_cop_wait_maneuver: bool = (
		RuleTypes.is_pursuer_role(racer.role_id)
		and racer.ai_maneuver == AiRolePursuer.MANEUVER_WAIT_PASS
	)
	var on_stunt_or_loop: bool = sample.is_loop or sample.stunt_floor_speed > 0.0
	if input.brake and not (is_cop_wait_maneuver and on_stunt_or_loop):
		scratch.rubber_band_push = 0.0
		scratch.leader_trim_drag = 0.0
		return
	if is_cop_wait_maneuver and not on_stunt_or_loop and not racer.finished and racer.s > launch_pad_s:
		# Cop is ahead of its target waiting for them to pass: suppress auto-cruise & rubber-banding
		# and apply firm coasting drag so the cop drops back onto its target instead of racing ahead.
		var wait_drag_scale: float = LabTuning.cop_wait_brake if LabTuning.active else 1.0
		scratch.rubber_band_push = 0.0 if racer.speed > 4.5 else maxf(0.0, -grav_along_tangent) + 3.0
		scratch.leader_trim_drag = (10.5 * wait_drag_scale) if racer.speed > 6.5 else 0.0
		return

	var rb_scale_mod: float = mod.rubber_band_scale if mod != null else 1.0
	var speed_mult: float = clampf(mod.speed_multiplier, 0.25, 2.0) if mod != null else 1.0
	var straight_bonus: float = clampf(mod.straight_speed_bonus, 0.8, 1.5) if mod != null else 1.0
	var rb: float = clampf(cfg.rubber_banding * rb_scale_mod, 0.0, 1.0)
	var rb_enabled: bool = pack_catch_up and rb > 0.01
	var rubber_band_push: float = 0.0
	var leader_trim_drag: float = 0.0

	if (
		rb_enabled
		and all_racers.size() > 1
		and not racer.finished
		and not sample.is_loop
		and racer.s > launch_pad_s
	):
		var trigger_gap: float = lerpf(18.0, 2.2, rb)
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
	# Straight-line / auto engine propulsion so every preset (including free-physics with rb=0)
	# drives with real engine power and climbs steep hills without stalling dead.
	if (
		not racer.finished
		and not allow_auto_brake
		and not sample.is_loop
		and racer.s > launch_pad_s
		and input.drive_mode == "auto"
	):
		var straight_f: float = scratch.is_straight_factor
		var pace_wave: float = sin(race_time * racer.ai_pace_freq + racer.ai_pace_phase) * 0.72 + sin(race_time * racer.ai_pace_freq * 1.73 + racer.ai_pace_phase * 2.1) * 0.28
		var skill_bias: float = (racer.ai_skill - 0.95) * 0.45
		var wave_amp: float = lerpf(0.038, 0.068, racer.ai_aggression)
		var aero_edge: float = clampf((0.0064 - racer.spec.drag_coeff) * 18.0, -0.025, 0.035) * straight_f
		var corner_edge: float = clampf((racer.spec.lateral_grip - 1.02) * 0.22, -0.02, 0.03) * (1.0 - straight_f)
		var driver_pace_mult: float = 1.0 + skill_bias + pace_wave * wave_amp + aero_edge + corner_edge
		var base_target: float = lerpf(17.5, 25.8, straight_f) * speed_mult * straight_bonus * driver_pace_mult
		if racer.drafting:
			base_target += 1.4 * straight_f
		if input.tuck:
			base_target += 2.6 * straight_f
		if racer.draft_slingshot_timer > 0.0:
			base_target += 4.2
		if racer.booster_fx_timer > 0.0:
			base_target += 5.0
			leader_trim_drag *= 0.25
		if racer.speed < base_target:
			var uphill_load: float = maxf(0.0, -grav_along_tangent)
			var deficit_s: float = base_target - racer.speed
			var cruise_gain: float = lerpf(0.75, 1.45, straight_f)
			var cruise_cap: float = 11.5 if racer.draft_slingshot_timer <= 0.0 else 17.5
			if racer.hazard_recovery_timer > 0.0:
				var rec_t: float = clampf(racer.hazard_recovery_timer / 1.0, 0.0, 1.0)
				cruise_gain *= lerpf(1.0, 1.55, rec_t)
				cruise_cap += 6.0 * rec_t
			var raw_push: float = deficit_s * cruise_gain + (4.5 if racer.draft_slingshot_timer > 0.0 else 1.2)
			if cfg.min_car_speed <= 0.1 and uphill_load > 1.5 and racer.speed < 13.5:
				var climb_reserve: float = minf(12.5, uphill_load * 0.88)
				cruise_cap += climb_reserve
				raw_push += uphill_load * 0.55 + maxf(0.0, 13.5 - racer.speed) * 0.85
			var cruise_push: float = minf(cruise_cap, raw_push)
			rubber_band_push = maxf(rubber_band_push, cruise_push)

	var eff_min_speed: float = cfg.min_car_speed * speed_mult
	if eff_min_speed > 0.1 and not racer.finished and not allow_auto_brake and racer.s > launch_pad_s:
		var loop_min_speed: float = (
			maxf(eff_min_speed, scratch.cached_loop_min_grav_speed)
			if (sample.is_loop and sample.tangent.y > 0.1)
			else eff_min_speed
		)
		if racer.speed < loop_min_speed:
			var rb_for_min: float = rb if pack_catch_up else 0.0
			var rb_scale: float = lerpf(0.85, 1.8, rb_for_min)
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


static func _apply_edge_steer_if_needed(
	_racer: StartingGrid.GridRacerState,
	_scratch: RigidBody.PhysicsScratch
) -> void:
	_scratch.edge_avoid_force = 0.0
	_scratch.edge_steering_active = false
	_scratch.hazard_avoid_force = 0.0
	_scratch.hazard_urgency = 0.0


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
	if racer.slick_timer > 0.0:
		var slick_t: float = clampf(racer.slick_timer / 1.1, 0.0, 1.0)
		grip_scale *= lerpf(1.0, 0.36, slick_t)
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
	var steer_force: float = (input.steer if (not racer.finished or allow_exit_steer) else 0.0) * 19.5 * racer.spec.lateral_grip * grip_scale * steer_auth

	_apply_edge_steer_if_needed(racer, scratch)

	var steer_damp_fade: float = 1.0 - clampf(absf(input.steer) / 0.25, 0.0, 1.0)
	var extra_no_slide_damp: float = (1.0 - slide_scale) * 2.1 * steer_damp_fade
	var lat_damping: float = -racer.lateral_vel * (cfg.lateral_damping * racer.spec.lateral_grip * grip_scale + extra_no_slide_damp)
	var trough_center_force: float = 0.0
	var is_water_flow: bool = _has_water_flow(course)
	if is_water_flow and not sample.is_loop:
		var lat_err: float = racer.lateral - sample.width_offset
		var usable_hw: float = maxf(0.25, (max_lat_right - min_lat_left) * 0.5)
		var norm_err: float = clampf(lat_err / usable_hw, -1.5, 1.5)
		# Curved half-pipe U-trough gently cradles cars toward center and damps side oscillation.
		trough_center_force = -(lat_err * 9.5 + norm_err * absf(norm_err) * 6.0)
		lat_damping -= racer.lateral_vel * 2.8

	racer.lateral_vel += (steer_force + centrifugal_lat + bank_grav_lat + lat_damping + trough_center_force) * dt
	racer.lateral += racer.lateral_vel * dt

	scratch.centrifugal_lat = centrifugal_lat
	scratch.bank_grav_lat = bank_grav_lat
	scratch.vaulted = false

	if racer.lateral > max_lat_right or (racer.lateral >= max_lat_right - 0.025 and racer.lateral_vel >= -0.20):
		var impact_lat: float = racer.lateral_vel
		var fp: float = clampf(cfg.flip_prevention, 0.0, 1.0)
		var rail_rot_scale: float = 1.0 - fp * 0.78
		if racer.lateral > max_lat_right:
			var right_vault_speed: float = cfg.rail_vault_threshold * clampf(rail_geo.right_wall_height / 0.36, 0.45, 2.0)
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
				AirbornePhysics.step_airborne_physics(racer, course, dt, cfg, scratch.pack_mean_s, scratch, input, null, null, racer_idx)
				scratch.vaulted = true
				return
		racer.lateral = minf(racer.lateral, max_lat_right)
		racer.wall_scrub = maxf(racer.wall_scrub, clampf(0.18 + maxf(0.0, impact_lat) * 0.32, 0.18, 1.0))
		racer.wall_scrub_side = 1
		racer.wall_scrub_timer = minf(2.0, racer.wall_scrub_timer + dt)
		if impact_lat > 0.05:
			var wall_bounce_e: float = clampf(0.15 + cfg.bounce_restitution * 0.88, 0.15, 0.85)
			if is_water_flow:
				wall_bounce_e = minf(wall_bounce_e, 0.24)
			var is_banked: bool = absf(rail_geo.bank_angle) > 0.05
			racer.lateral_vel = -impact_lat * wall_bounce_e
			if impact_lat > 1.2:
				racer.speed *= maxf(0.92, 1.0 - (impact_lat - 1.2) * 0.011)
			racer.roll_vel -= minf(3.8, impact_lat * 0.55) * rail_rot_scale
			racer.yaw_vel += minf(3.0, impact_lat * 0.38) * rail_rot_scale
			var normal_kick_cap: float = 0.25 if eff_prevent_fall else 0.9
			racer.normal_vel += minf(0.35, impact_lat * 0.03) if is_banked else minf(normal_kick_cap, impact_lat * (0.025 if eff_prevent_fall else 0.1))
		if racer.wall_scrub_timer >= 0.12:
			var scrub_t: float = clampf((racer.wall_scrub_timer - 0.12) / 0.40, 0.0, 1.0)
			racer.lateral_vel -= lerpf(5.5, 13.5, scrub_t) * dt
			if input.steer <= 0.35:
				racer.lateral_vel = minf(racer.lateral_vel, -lerpf(0.85, 2.2, scrub_t))
			racer.yaw_vel -= 2.4 * rail_rot_scale * dt
	elif racer.lateral < min_lat_left or (racer.lateral <= min_lat_left + 0.025 and racer.lateral_vel <= 0.20):
		var impact_lat: float = -racer.lateral_vel
		var fp: float = clampf(cfg.flip_prevention, 0.0, 1.0)
		var rail_rot_scale: float = 1.0 - fp * 0.78
		if racer.lateral < min_lat_left:
			var left_vault_speed: float = cfg.rail_vault_threshold * clampf(rail_geo.left_wall_height / 0.36, 0.45, 2.0)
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
				AirbornePhysics.step_airborne_physics(racer, course, dt, cfg, scratch.pack_mean_s, scratch, input, null, null, racer_idx)
				scratch.vaulted = true
				return
		racer.lateral = maxf(racer.lateral, min_lat_left)
		racer.wall_scrub = maxf(racer.wall_scrub, clampf(0.18 + maxf(0.0, impact_lat) * 0.32, 0.18, 1.0))
		racer.wall_scrub_side = -1
		racer.wall_scrub_timer = minf(2.0, racer.wall_scrub_timer + dt)
		if impact_lat > 0.05:
			var wall_bounce_e: float = clampf(0.15 + cfg.bounce_restitution * 0.88, 0.15, 0.85)
			if is_water_flow:
				wall_bounce_e = minf(wall_bounce_e, 0.24)
			var is_banked: bool = absf(rail_geo.bank_angle) > 0.05
			racer.lateral_vel = impact_lat * wall_bounce_e
			if impact_lat > 1.2:
				racer.speed *= maxf(0.92, 1.0 - (impact_lat - 1.2) * 0.011)
			racer.roll_vel += minf(3.8, impact_lat * 0.55) * rail_rot_scale
			racer.yaw_vel -= minf(3.0, impact_lat * 0.38) * rail_rot_scale
			var normal_kick_cap: float = 0.25 if eff_prevent_fall else 0.9
			racer.normal_vel += minf(0.35, impact_lat * 0.03) if is_banked else minf(normal_kick_cap, impact_lat * (0.025 if eff_prevent_fall else 0.1))
		if racer.wall_scrub_timer >= 0.12:
			var scrub_t: float = clampf((racer.wall_scrub_timer - 0.12) / 0.40, 0.0, 1.0)
			racer.lateral_vel += lerpf(5.5, 13.5, scrub_t) * dt
			if input.steer >= -0.35:
				racer.lateral_vel = maxf(racer.lateral_vel, lerpf(0.85, 2.2, scrub_t))
			racer.yaw_vel += 2.4 * rail_rot_scale * dt
	elif racer.lateral < max_lat_right - 0.025 and racer.lateral > min_lat_left + 0.025:
		racer.wall_scrub_timer = maxf(0.0, racer.wall_scrub_timer - dt * 3.5)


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
	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
	var spur_margin: float = 0.42 * car_scale
	var min_lat_spur: float = -smp.half_width + spur_margin
	var max_lat_spur: float = smp.half_width - spur_margin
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
	racer.wheel_spin += (cruise_spd / maxf(0.05, 0.2 * car_scale)) * dt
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
	if LabTuning.active and LabTuning.drama_stability > 0.001 and racer.role_id == "evader":
		var stab_w: float = LabTuning.drama_stability
		var max_drama_roll: float = lerpf(0.62, 0.38, stab_w)
		var max_drama_pitch: float = lerpf(0.62, 0.32, stab_w)
		racer.roll_offset = clampf(racer.roll_offset, -max_drama_roll, max_drama_roll)
		racer.pitch_offset = clampf(racer.pitch_offset, -max_drama_pitch, max_drama_pitch)
		if absf(racer.roll_offset) > 0.20:
			racer.roll_vel *= lerpf(1.0, maxf(0.0, 1.0 - 4.5 * dt), stab_w)
			racer.slip_intensity = maxf(racer.slip_intensity, clampf(absf(racer.roll_offset) * 1.9, 0.0, 0.9))
	racer.drift_intensity = (
		clampf((absf(racer.yaw_offset) - 0.14) / 0.55, 0.0, 1.0)
		* clampf(racer.speed / 12.0, 0.0, 1.0)
	)

	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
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
			var post_body_hw: float = 0.36 * car_scale + (absf(sin(racer.yaw_offset)) * 0.32 * car_scale if absf(racer.yaw_offset) > 1e-5 else 0.0)
			scratch.rail_geo.car_roof_h = TrackGeometry.BASE_CAR_HEIGHT_M * car_scale
			var post_bounds: Vector2
			if (
				absf(updated.half_width - sample.half_width) < 1e-6
				and absf(updated.width_offset - sample.width_offset) < 1e-6
				and absf(updated.bank_angle - sample.bank_angle) < 1e-6
				and updated.is_loop == sample.is_loop
			):
				if absf(post_body_hw - scratch.pre_body_hw) < 1e-6:
					post_bounds = scratch.pre_lat_bounds
				elif not updated.is_loop and absf(updated.bank_angle) < 1e-5:
					post_bounds = Vector2(
						minf(updated.width_offset - 0.06, updated.width_offset - updated.half_width + post_body_hw),
						maxf(updated.width_offset + 0.06, updated.width_offset + updated.half_width - post_body_hw)
					)
				else:
					post_bounds = TrackGeometry.compute_lateral_bounds_into(
						updated, course.rail_height_meters, post_body_hw, scratch.rail_geo
					)
			else:
				post_bounds = TrackGeometry.compute_lateral_bounds_into(
					updated, course.rail_height_meters, post_body_hw, scratch.rail_geo
				)

			if racer.lateral > post_bounds.y or racer.lateral < post_bounds.x:
				var post_broken: int = 0
				if not updated.is_loop and not course.hazards.is_empty():
					var s_lo_chk: float = minf(scratch.pre_s, racer.s)
					var s_hi_chk: float = maxf(scratch.pre_s, racer.s)
					if (s_hi_chk - s_lo_chk) < 5.0 and not TrackHazards.has_broken_side_in_range(course.hazards, s_lo_chk, s_hi_chk):
						post_broken = scratch.pre_broken_mask
					else:
						post_broken = TrackHazards.get_broken_side_mask(course.hazards, racer.s)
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
	var body_tilt_clearance: float = minf(0.18 * car_scale, (pitch_sin * 0.42 + roll_sin * 0.24) * car_scale)
	if course.ceiling_height_meters > 0.0:
		var max_norm_off: float = maxf(0.0, course.ceiling_height_meters - TrackGeometry.BASE_CAR_HEIGHT_M * car_scale - body_tilt_clearance - 0.02)
		if racer.normal_offset > max_norm_off:
			racer.normal_offset = max_norm_off
			if racer.normal_vel > 0.0:
				racer.normal_vel = 0.0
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
	racer.wheel_spin += (racer.speed / maxf(0.05, 0.2 * car_scale)) * dt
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
	finale_ctx: FinaleTypes.FinaleRuntimeContext = null,
	pack_catch_up: bool = true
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
		finale_ctx,
		pack_catch_up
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
	finale_ctx: FinaleTypes.FinaleRuntimeContext = null,
	pack_catch_up: bool = true
) -> void:
	if racer == null or course == null or course.samples.is_empty():
		return
	var active_cfg: SceneTypes.PhysicsConfigData = cfg if cfg != null else PhysicsConfig.get_default_config()
	var input: SimTypes.ControlInputData = input_in if input_in != null else _get_default_input()
	var sc: RigidBody.PhysicsScratch = scratch if scratch != null else RigidBody.get_default_scratch()
	sc.sync_physics_config_cache(active_cfg)

	racer.just_landed_impact = 0.0
	racer.just_boosted = 0.0
	racer.just_oil_slipped = 0.0
	racer.just_sweeper_hit = 0.0
	racer.just_splashed = false
	racer.just_splashed_ocean = false
	racer.just_respawned = false
	racer.just_takedown_impact = 0.0
	racer.just_completed_lap = false
	racer.wall_scrub = 0.0
	racer.wall_scrub_side = 0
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

	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
	_compute_pack_metrics(racer, all_racers, spatial_index, racer_idx, sc, car_scale)

	if racer.airborne:
		AirbornePhysics.step_airborne_physics(
			racer, course, dt, active_cfg, sc.pack_mean_s, sc, input, finale_controller, finale_ctx, racer_idx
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
	if racer.prev_drafting and not racer.drafting and racer.speed > 13.5 and not racer.finished:
		racer.draft_slingshot_timer = 1.35
	racer.prev_drafting = racer.drafting

	# Compute straightness factor (0 = tight turn, 1 = fast straight) for straight-line pacing.
	var curv_abs: float = absf(sample.curvature_lateral)
	if not sample.is_loop and course.total_length > 10.0:
		var look_straight_s: float = fposmod(racer.s + 10.0, course.total_length) if course.is_closed_loop else minf(course.total_length, racer.s + 10.0)
		RigidBody.sample_track_scalars_fast_into(course, look_straight_s, sc.probe_sample, hint_lo)
		curv_abs = maxf(curv_abs, absf(sc.probe_sample.curvature_lateral))
	sc.is_straight_factor = clampf(1.0 - (curv_abs - 0.008) / 0.055, 0.0, 1.0)

	racer.hazard_hit_cooldown = maxf(0.0, racer.hazard_hit_cooldown - dt)
	racer.booster_cooldown = maxf(0.0, racer.booster_cooldown - dt)
	racer.booster_fx_timer = maxf(0.0, racer.booster_fx_timer - dt)
	racer.slick_timer = maxf(0.0, racer.slick_timer - dt)
	racer.slick_cooldown = maxf(0.0, racer.slick_cooldown - dt)
	racer.sweeper_cooldown = maxf(0.0, racer.sweeper_cooldown - dt)
	racer.hazard_recovery_timer = maxf(0.0, racer.hazard_recovery_timer - dt)
	var hazard_tip_side: int = HazardPhysics.evaluate_racer_hazards(racer, course, sample, input, dt, race_time)
	var hazard_cutout_hit: bool = hazard_tip_side >= -1
	var overhang_tip_side: int = hazard_tip_side if hazard_cutout_hit else 0

	if sample.is_gap or hazard_cutout_hit:
		if hazard_cutout_hit:
			HazardPhysics.launch_cutout_drop(racer, sample, overhang_tip_side)
			AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input, null, null, racer_idx)
			return
		var tip_f: float = float(overhang_tip_side)
		racer.overhang_side = 0
		racer.overhang_timer = 0.0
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
		AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input, null, null, racer_idx)
		return

	var is_manual_drive: bool = input.drive_mode == "simple" or input.drive_mode == "expert"
	var is_expert: bool = input.drive_mode == "expert"
	var use_tuck: bool = input.tuck and not is_manual_drive
	var is_cop_wait: bool = (
		RuleTypes.is_pursuer_role(racer.role_id)
		and racer.ai_maneuver == AiRolePursuer.MANEUVER_WAIT_PASS
	)
	var use_brake: bool = input.brake and (is_expert or not is_manual_drive)
	if is_cop_wait and (sample.is_loop or sample.stunt_floor_speed > 0.0):
		use_brake = false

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
		AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input, null, null, racer_idx)
		return

	var is_water_flow: bool = _has_water_flow(course)
	var crest_hold_margin: float = active_cfg.crest_grip + (3.5 if is_water_flow else 0.0)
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
		AirbornePhysics.step_airborne_physics(racer, course, dt, active_cfg, -INF, sc, input, null, null, racer_idx)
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
	if is_water_flow:
		rolling_resist *= 0.38
	var effective_drag: float = racer.spec.drag_coeff * active_cfg.air_drag
	if use_tuck and not racer.finished:
		effective_drag *= 0.8
	if racer.drafting:
		effective_drag *= 0.78
	var aero_drag: float = (effective_drag * racer.speed * absf(racer.speed)) / eff_mass

	var water_flow_accel: float = 0.0
	if is_water_flow and not racer.finished and not use_brake and not sample.is_loop:
		var downhill_grade: float = maxf(0.0, -sample.tangent.y)
		var flow_target_speed: float = (16.5 + downhill_grade * 20.0) * speed_mult_mod
		if racer.speed < flow_target_speed:
			var flow_deficit: float = flow_target_speed - racer.speed
			var flat_carry: float = maxf(0.0, -grav_along_tangent) * 0.55
			water_flow_accel = minf(14.5, flow_deficit * 1.65 + 2.4 + flat_carry)

	_compute_rubber_band_and_min_speed(
		racer,
		sample,
		input,
		all_racers,
		launch_pad_s,
		grav_along_tangent,
		race_time,
		active_cfg,
		sc,
		mod,
		pack_catch_up
	)

	var manual_accel: float = 0.0
	if is_expert and not racer.finished and not use_brake and input.throttle > 0.01:
		var throttle_val: float = clampf(input.throttle, 0.0, 1.0)
		var speed_headroom: float = clampf(1.0 - maxf(0.0, racer.speed - 26.0) / 24.0, 0.18, 1.0)
		manual_accel = throttle_val * 18.0 * speed_headroom

	var base_brake: float = 22.0 if is_expert else (24.0 if is_cop_wait else 18.0)
	var brake_decel: float = base_brake * racer.spec.lateral_grip if (use_brake and not racer.finished) else 0.0
	var prev_speed: float = racer.speed
	var sign_vel: float = 1.0 if racer.speed >= 0.0 else -1.0
	var friction_sign: float = sign_vel if absf(racer.speed) > 0.05 else 0.0
	var total_accel: float = (
		grav_along_tangent
		+ stunt_floor_accel
		+ water_flow_accel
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

	var body_half_width: float = 0.36 * car_scale + (absf(sin(racer.yaw_offset)) * 0.32 * car_scale if absf(racer.yaw_offset) > 1e-5 else 0.0)
	var rail_geo: TrackGeometry.TrackRailGeometry = sc.rail_geo
	rail_geo.car_roof_h = TrackGeometry.BASE_CAR_HEIGHT_M * car_scale
	var lat_bounds: Vector2 = TrackGeometry.compute_lateral_bounds_into(
		sample, course.rail_height_meters, body_half_width, rail_geo
	)
	var min_lat_left: float = lat_bounds.x
	var max_lat_right: float = lat_bounds.y
	var broken_mask: int = 0
	if not sample.is_loop and not course.hazards.is_empty():
		broken_mask = TrackHazards.get_broken_side_mask(course.hazards, racer.s)
		if (broken_mask & 1) != 0:
			min_lat_left = -1e9
		if (broken_mask & 2) != 0:
			max_lat_right = 1e9
	sc.pre_lat_bounds = lat_bounds
	sc.pre_body_hw = body_half_width
	sc.pre_broken_mask = broken_mask
	sc.pre_s = racer.s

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

	if finale_controller != null and not course.is_closed_loop and not course.is_endless() and not racer.crossed_finale:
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
		if not course.is_endless() and racer.s >= course.total_length - 0.15:
			racer.crossed_finale = true
			if finale_controller != null:
				finale_controller.on_racer_cross_finale(racer, finale_ctx)
			else:
				WaterSplashFinale.launch_default_splash(racer, course, sc)
			return

	var steer_target: float = clampf(input.steer, -1.0, 1.0) * 0.45
	racer.steer_visual_angle = lerpf(racer.steer_visual_angle, steer_target, minf(1.0, dt * 12.0))
	var brake_target: float = 1.0 if use_brake else 0.0
	racer.brake_intensity = lerpf(racer.brake_intensity, brake_target, minf(1.0, dt * 14.0))
	var throttle_target: float = 0.0
	if not use_brake:
		if is_expert:
			throttle_target = clampf(input.throttle, 0.0, 1.0)
		else:
			throttle_target = clampf(racer.speed / 24.0, 0.0, 1.0)
	racer.throttle_intensity = lerpf(racer.throttle_intensity, throttle_target, minf(1.0, dt * 10.0))
	var lat_ratio: float = clampf(absf(racer.lateral_vel) / maxf(4.0, absf(racer.speed) * 0.35), 0.0, 1.0)
	var slip_target: float = maxf(racer.drift_intensity, lat_ratio * clampf(racer.speed / 10.0, 0.0, 1.0))
	if racer.slick_timer > 0.0:
		slip_target = maxf(slip_target, clampf(racer.slick_timer / 1.1, 0.28, 0.95))
	racer.slip_intensity = lerpf(racer.slip_intensity, slip_target, minf(1.0, dt * 10.0))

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
