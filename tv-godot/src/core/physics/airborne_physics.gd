class_name AirbornePhysics extends RefCounted
## Full-body 3D rigid-body airborne flight, apex/descent flip prevention, and multi-bounce deck/rail collision.


static func _smoothstep_range(edge0: float, edge1: float, x: float) -> float:
	var denom: float = edge1 - edge0
	if absf(denom) < 1e-12:
		return 0.0 if x < edge0 else 1.0
	var t: float = clampf((x - edge0) / denom, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _resolve_respawn_target_s(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	eff_pack_mean_s: float,
	fallback_s: float,
	rb: float
) -> float:
	if RuleTypes.is_pursuer_role(racer.role_id) and not racer.eliminated:
		var chase_s: float = eff_pack_mean_s if rb >= 0.45 else minf(racer.s, eff_pack_mean_s)
		return clampf(chase_s, 2.0, maxf(2.0, course.total_length - 12.0))
	if rb >= 0.45:
		return maxf(fallback_s, minf(course.total_length - 12.0, eff_pack_mean_s - 3.0))
	return fallback_s


static func _apply_flip_prevention_leveling(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	track_below: SimTypes.TrackSampleData,
	fp: float,
	active_level_gate: float,
	dt: float,
	scratch: RigidBody.PhysicsScratch,
	hint_lo: int = -1
) -> void:
	var align_sample: SimTypes.TrackSampleData = track_below
	if track_below.is_gap:
		var look: float = 1.5
		var gap_hint: int = hint_lo
		while look <= 16.0:
			gap_hint = RigidBody.sample_track_fast_into(course, minf(course.total_length, racer.s + look), scratch.probe_sample, gap_hint)
			if not scratch.probe_sample.is_gap and not scratch.probe_sample.is_loop:
				align_sample = scratch.probe_sample
				break
			look += 1.5
	elif racer.vel.y < -0.5:
		RigidBody.sample_track_fast_into(course, minf(course.total_length, racer.s + 2.5), scratch.probe_sample, hint_lo)
		if not scratch.probe_sample.is_gap and not scratch.probe_sample.is_loop:
			align_sample = scratch.probe_sample

	const CAR_LEVEL_RADIUS: float = 0.72
	const MAX_CORNER_MOVE_SPEED: float = 3.9
	const MAX_CORNER_MOVE_STEP: float = 0.068
	var max_rate_rad_per_sec: float = MAX_CORNER_MOVE_SPEED / CAR_LEVEL_RADIUS
	var max_step_rad: float = MAX_CORNER_MOVE_STEP / CAR_LEVEL_RADIUS

	var level_angular_speed: float = fp * max_rate_rad_per_sec * active_level_gate
	var com_before: Vector3 = racer.pos + racer.up * RigidBody.CAR_COM_UP

	var up_dot: float = clampf(racer.up.dot(align_sample.normal), -1.0, 1.0)
	var up_angle: float = acos(up_dot)
	if up_angle > 1e-4:
		var rot_axis: Vector3 = racer.up.cross(align_sample.normal)
		var axis_len: float = rot_axis.length()
		if axis_len > 1e-4:
			rot_axis = rot_axis / axis_len
		else:
			rot_axis = racer.forward
		var near_level_ease: float = minf(1.0, up_angle / 0.28)
		var desired_step: float = level_angular_speed * (0.25 + 0.75 * near_level_ease) * dt
		var step_angle: float = minf(up_angle, minf(desired_step, max_step_rad))
		racer.up = TrackGeometry.rotate_around_axis(racer.up, rot_axis, step_angle)
		racer.forward = TrackGeometry.rotate_around_axis(racer.forward, rot_axis, step_angle)
		racer.right = TrackGeometry.rotate_around_axis(racer.right, rot_axis, step_angle)

	var target_fwd_in_plane: Vector3 = align_sample.tangent - racer.up * align_sample.tangent.dot(racer.up)
	var target_fwd_len: float = target_fwd_in_plane.length()
	if target_fwd_len > 0.15:
		var desired_fwd: Vector3 = target_fwd_in_plane / target_fwd_len
		var fwd_dot: float = clampf(racer.forward.dot(desired_fwd), -1.0, 1.0)
		var yaw_angle: float = acos(fwd_dot)
		if yaw_angle > 1e-4:
			var yaw_sign: float = 1.0 if racer.forward.cross(desired_fwd).dot(racer.up) >= 0.0 else -1.0
			var yaw_ease: float = minf(1.0, yaw_angle / 0.3)
			var yaw_step: float = minf(
				yaw_angle,
				minf(level_angular_speed * 0.42 * (0.25 + 0.75 * yaw_ease) * dt, max_step_rad * 0.5)
			) * yaw_sign
			racer.forward = TrackGeometry.rotate_around_axis(racer.forward, racer.up, yaw_step)

	racer.forward = Vec3Math.safe_normalize(racer.forward, Vector3.UP)
	racer.up = Vec3Math.safe_normalize(racer.up - racer.forward * racer.up.dot(racer.forward), Vector3.UP)
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.UP)

	var ideal_pos: Vector3 = com_before - racer.up * RigidBody.CAR_COM_UP
	var shift: Vector3 = ideal_pos - racer.pos
	var shift_len: float = shift.length()
	if shift_len > 1e-6:
		var clamped_shift: float = minf(shift_len, 0.018)
		racer.pos = racer.pos + shift * (clamped_shift / shift_len)


static func _collide_deck_and_settle(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	track_below: SimTypes.TrackSampleData,
	cfg: SceneTypes.PhysicsConfigData,
	fp: float,
	clustered_respawn_s: float,
	scratch: RigidBody.PhysicsScratch,
	hint_lo: int = -1
) -> bool:
	var deepest_h: float = INF
	var has_deepest: bool = false
	var deepest_sample: SimTypes.TrackSampleData = scratch.deepest_sample
	var bottom_touching_count: int = 0
	var contact_sum_x: float = 0.0
	var contact_sum_y: float = 0.0
	var contact_sum_z: float = 0.0
	var contact_count: int = 0

	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
	var center_rel_chk: Vector3 = racer.pos - track_below.pos
	var approx_center_h: float = center_rel_chk.dot(track_below.normal)
	# Early out when the entire car body (~0.85m * car_scale max radius) cannot reach deck contact band.
	if approx_center_h > 0.92 * car_scale or approx_center_h < -1.65 * car_scale:
		return false
	var center_lat_chk: float = center_rel_chk.dot(track_below.right)
	var center_bank_eff: float = 0.0 if track_below.is_loop else track_below.bank_angle
	var center_cos_b: float = maxf(0.55, cos(center_bank_eff))
	var has_cutouts_near: bool = (
		not track_below.is_loop
		and not course.hazards.is_empty()
		and TrackHazards.has_hazard_in_range(course.hazards, racer.s - 1.5, racer.s + 1.5)
	)
	var center_over_cutout: bool = (
		has_cutouts_near
		and TrackHazards.is_cutout_at(course.hazards, racer.s, center_lat_chk * center_cos_b)
	)
	var strict_lip: bool = racer.hazard_airborne or center_over_cutout
	var min_catch_h: float = -0.22 if strict_lip else -0.62
	if approx_center_h < (-1.63 if strict_lip else -1.47):
		return false
	var lip_snag_hit: bool = false
	var deepest_lip_h: float = INF
	var pt_hint: int = hint_lo if hint_lo >= 0 else scratch.nearest_sample_lo
	var can_height_early_skip: bool = (not strict_lip and not track_below.is_loop and not has_cutouts_near and absf(track_below.curvature_normal) < 0.16)
	var last_pt_s: float = -1e9
	var has_last_pt_sample: bool = false

	for i in range(RigidBody.CAR_BODY_POINTS.size()):
		var bp: Vector3 = RigidBody.CAR_BODY_POINTS[i] * car_scale
		var p_world: Vector3 = RigidBody.get_car_world_point(racer, bp.x, bp.y, bp.z)
		var rel_p: Vector3 = p_world - track_below.pos
		if can_height_early_skip and rel_p.dot(track_below.normal) > 0.22:
			continue
		var ds_p: float = rel_p.dot(track_below.tangent)
		var pt_sample: SimTypes.TrackSampleData = track_below
		if absf(ds_p) > 0.25:
			var target_s: float = clampf(racer.s + ds_p, 0.0, course.total_length)
			if has_last_pt_sample and absf(target_s - last_pt_s) < 0.035:
				pt_sample = scratch.pt_sample
			else:
				pt_hint = RigidBody.sample_track_fast_into(
					course,
					target_s,
					scratch.pt_sample,
					pt_hint
				)
				last_pt_s = target_s
				has_last_pt_sample = true
				pt_sample = scratch.pt_sample
		if pt_sample.is_gap:
			continue

		var rel_local: Vector3 = p_world - pt_sample.pos
		var pt_h: float = rel_local.dot(pt_sample.normal)
		var pt_lat: float = rel_local.dot(pt_sample.right)
		var bank_eff: float = 0.0 if pt_sample.is_loop else pt_sample.bank_angle
		var cos_b_eff: float = maxf(0.55, cos(bank_eff))
		var pt_floor_half_w: float = pt_sample.half_width / cos_b_eff
		var pt_center_lat: float = pt_sample.width_offset / cos_b_eff
		if has_cutouts_near and not pt_sample.is_loop:
			var pt_s_raw: float = racer.s + ds_p
			var pt_s: float = (
				fposmod(pt_s_raw, course.total_length)
				if (course.is_closed_loop and course.total_length > 1e-4)
				else clampf(pt_s_raw, 0.0, course.total_length)
			)
			if TrackHazards.is_cutout_at(course.hazards, pt_s, pt_lat * cos_b_eff):
				continue

		if absf(pt_lat - pt_center_lat) <= pt_floor_half_w + 0.06:
			if strict_lip and pt_h < min_catch_h and pt_h >= -0.78:
				lip_snag_hit = true
				if pt_h < deepest_lip_h:
					deepest_lip_h = pt_h
				continue
			if pt_h <= 0.035 and pt_h >= min_catch_h:
				if i < 6:
					bottom_touching_count += 1
				contact_sum_x += p_world.x
				contact_sum_y += p_world.y
				contact_sum_z += p_world.z
				contact_count += 1
				if pt_h < deepest_h:
					deepest_h = pt_h
					has_deepest = true
					TrackGeometry.copy_sample_into(pt_sample, deepest_sample)

	if strict_lip and (lip_snag_hit or (center_over_cutout and contact_count > 0)):
		# Car clipped the far rim below deck height: deflect downward and scrub speed
		# instead of magnet-snapping it back up onto the track surface.
		if lip_snag_hit and racer.hazard_airborne:
			racer.vel = Vector3(racer.vel.x * 0.58, minf(racer.vel.y, -2.4), racer.vel.z * 0.58)
			racer.pitch_vel += 2.2
			racer.wall_scrub = maxf(racer.wall_scrub, 0.85)
		return false

	if not has_deepest or contact_count <= 0:
		return false

	var push_up: float = maxf(0.0, 0.025 - deepest_h)
	if push_up > 0.0:
		racer.pos = racer.pos + deepest_sample.normal * push_up

	var inv_cnt: float = 1.0 / float(contact_count)
	var contact_pt := Vector3(
		contact_sum_x * inv_cnt + deepest_sample.normal.x * push_up,
		contact_sum_y * inv_cnt + deepest_sample.normal.y * push_up,
		contact_sum_z * inv_cnt + deepest_sample.normal.z * push_up
	)

	var uprightness: float = racer.up.dot(deepest_sample.normal)
	var restitution: float = (
		minf(0.85, cfg.bounce_restitution + 0.05)
		if uprightness < 0.25
		else cfg.bounce_restitution
	)
	if uprightness > 0.72:
		restitution *= lerpf(1.0, 0.52, fp * fp)

	var impact_speed: float = RigidBody.apply_rigid_body_impulse(
		racer,
		contact_pt,
		deepest_sample.normal,
		restitution,
		0.12 * cfg.rolling_resistance,
		cfg.car_weight,
		fp
	)

	if impact_speed > 0.3:
		racer.just_landed_impact = minf(1.0, impact_speed / 9.0)
		racer.g_force = minf(6.0, 1.0 + impact_speed * 0.26)
		if impact_speed * restitution > 1.05:
			racer.bounce_count += 1

	var post_center_rel: Vector3 = racer.pos - deepest_sample.pos
	var post_lat: float = post_center_rel.dot(deepest_sample.right)
	var post_normal_vel: float = racer.vel.dot(deepest_sample.normal)
	scratch.rail_geo.car_roof_h = TrackGeometry.BASE_CAR_HEIGHT_M * car_scale
	TrackGeometry.compute_track_rail_geometry_into(deepest_sample, course.rail_height_meters, scratch.rail_geo)
	var min_lat_settle: float = scratch.rail_geo.min_lat_for_body(0.36 * car_scale)
	var max_lat_settle: float = scratch.rail_geo.max_lat_for_body(0.36 * car_scale)

	var settle_normal_cap: float = lerpf(1.15, 2.35, fp)
	var rot_vel_cap: float = lerpf(4.8, 7.5, fp)
	var can_settle_on_wheels: bool = (
		not track_below.is_gap
		and not center_over_cutout
		and uprightness > lerpf(0.72, 0.64, fp)
		and bottom_touching_count >= 2
		and post_lat >= min_lat_settle - 0.18
		and post_lat <= max_lat_settle + 0.18
		and post_normal_vel <= settle_normal_cap
		and absf(racer.pitch_vel) < rot_vel_cap
		and absf(racer.roll_vel) < rot_vel_cap
	)

	if can_settle_on_wheels:
		var was_hazard_air: bool = racer.hazard_airborne
		var settle_rel: Vector3 = racer.pos - track_below.pos
		var settle_lat: float = settle_rel.dot(track_below.right)
		TrackGeometry.compute_track_rail_geometry_into(track_below, course.rail_height_meters, scratch.rail_geo)
		var min_settle: float = scratch.rail_geo.min_lat_for_body(0.36 * car_scale)
		var max_settle: float = scratch.rail_geo.max_lat_for_body(0.36 * car_scale)

		var pitch_diff: float = -asin(clampf(racer.forward.dot(track_below.normal), -0.62, 0.62))
		var roll_diff: float = asin(clampf(racer.up.dot(track_below.right), -0.62, 0.62))
		var yaw_diff: float = -asin(clampf(racer.forward.dot(track_below.right), -0.72, 0.72))
		var cur_deck_h: float = maxf(0.02, settle_rel.dot(track_below.normal))

		racer.airborne = false
		racer.hazard_airborne = false
		racer.outside_barrier = false
		racer.air_time = 0.0
		racer.bounce_count = 0
		racer.speed = racer.vel.dot(track_below.tangent)
		racer.lateral = clampf(settle_lat, min_settle, max_settle)
		var slide_s: float = clampf(cfg.side_slide_scale, 0.0, 1.0)
		var land_lv_damp: float = lerpf(0.55, 0.85, slide_s)
		var max_land_lv: float = lerpf(6.5, 11.0, slide_s)
		racer.lateral_vel = clampf(racer.vel.dot(track_below.right) * land_lv_damp, -max_land_lv, max_land_lv)
		racer.pitch_offset = pitch_diff
		racer.roll_offset = roll_diff
		racer.yaw_offset = yaw_diff
		racer.pitch_vel *= 0.45
		racer.roll_vel *= 0.45
		racer.yaw_vel *= 0.45
		racer.forward = track_below.tangent
		racer.up = track_below.normal
		racer.right = track_below.right
		var body_tilt_clearance: float = minf(
			0.18 * car_scale,
			(absf(sin(racer.pitch_offset)) * 0.42 + absf(sin(racer.roll_offset)) * 0.24) * car_scale
		)
		racer.normal_offset = clampf(cur_deck_h - 0.02 - body_tilt_clearance, 0.0, 0.24)
		racer.normal_vel = maxf(0.0, post_normal_vel * lerpf(0.5, 0.16, fp))
		if was_hazard_air:
			# Even the fastest cars that clear a hole pay a heavy hindrance slamming the far edge.
			var kick_side: float = -1.0 if racer.lateral_vel >= 0.0 else 1.0
			racer.speed *= 0.68
			racer.lateral_vel += kick_side * 2.4
			racer.pitch_vel += 2.6
			racer.roll_vel += kick_side * 3.1
			racer.yaw_vel += kick_side * 2.2
			racer.normal_vel = maxf(racer.normal_vel, 0.85)
			racer.vel = (
				track_below.tangent * racer.speed
				+ track_below.right * racer.lateral_vel
				+ track_below.normal * racer.normal_vel
			)
			racer.wall_scrub = maxf(racer.wall_scrub, 0.95)
			racer.just_landed_impact = maxf(racer.just_landed_impact, 0.85)
			racer.spin_out_timer = maxf(racer.spin_out_timer, 0.42)
		racer.pos = (
			track_below.pos
			+ track_below.right * racer.lateral
			+ track_below.normal * (0.02 + racer.normal_offset + body_tilt_clearance)
		)
		return true

	if uprightness < 0.25 and racer.vel.length() < 2.2 and racer.air_time > 1.6:
		WaterPhysics.enter_ocean_for_respawn(racer, course, clustered_respawn_s, true, scratch.respawn_sample)
		return true

	return false


static func _collide_side_rails(
	racer: StartingGrid.GridRacerState,
	track_below: SimTypes.TrackSampleData,
	center_rel: Vector3,
	cfg: SceneTypes.PhysicsConfigData,
	fp: float,
	scratch: RigidBody.PhysicsScratch,
	full_height_barrier: bool = false,
	rail_height_meters: float = 0.36,
	car_scale: float = 1.0
) -> void:
	if track_below.is_gap:
		return
	scratch.below_rail_geo.car_roof_h = TrackGeometry.BASE_CAR_HEIGHT_M * car_scale
	var below_rail_geo := TrackGeometry.compute_track_rail_geometry_into(
		track_below,
		rail_height_meters,
		scratch.below_rail_geo
	)
	var center_flat_x: float = center_rel.dot(below_rail_geo.flat_right)
	if not full_height_barrier and (
		center_flat_x < below_rail_geo.left_wall_x - 0.22 * car_scale
		or center_flat_x > below_rail_geo.right_wall_x + 0.22 * car_scale
	):
		return
	if (
		center_flat_x > below_rail_geo.left_wall_x + 0.87 * car_scale
		and center_flat_x < below_rail_geo.right_wall_x - 0.87 * car_scale
	):
		return
	var center_flat_y: float = center_rel.dot(below_rail_geo.flat_up)
	if not full_height_barrier:
		if (
			center_flat_y > maxf(below_rail_geo.left_top_y, below_rail_geo.right_top_y) + 0.89 * car_scale
			or center_flat_y < minf(below_rail_geo.left_floor_y, below_rail_geo.right_floor_y) - 0.99 * car_scale
		):
			return
	elif center_flat_y < minf(below_rail_geo.left_floor_y, below_rail_geo.right_floor_y) - 1.50 * car_scale:
		return

	var max_right_pen: float = 0.0
	var has_right_pen: bool = false
	var right_pen_pt: Vector3 = Vector3.ZERO
	var max_left_pen: float = 0.0
	var has_left_pen: bool = false
	var left_pen_pt: Vector3 = Vector3.ZERO

	for i in range(RigidBody.CAR_BODY_POINTS.size()):
		var bp: Vector3 = RigidBody.CAR_BODY_POINTS[i] * car_scale
		var p_world: Vector3 = RigidBody.get_car_world_point(racer, bp.x, bp.y, bp.z)
		var rel_p: Vector3 = p_world - track_below.pos
		var pt_x: float = rel_p.dot(below_rail_geo.flat_right)
		var pt_y: float = rel_p.dot(below_rail_geo.flat_up)

		var in_right_y: bool = (
			pt_y >= below_rail_geo.right_floor_y - 0.65
			if full_height_barrier
			else (pt_y >= below_rail_geo.right_floor_y - 0.14 and pt_y <= below_rail_geo.right_top_y + 0.04)
		)
		if in_right_y:
			var right_over: float = pt_x - (below_rail_geo.right_wall_x - 0.02)
			if right_over > max_right_pen:
				max_right_pen = right_over
				has_right_pen = true
				right_pen_pt = p_world
		var in_left_y: bool = (
			pt_y >= below_rail_geo.left_floor_y - 0.65
			if full_height_barrier
			else (pt_y >= below_rail_geo.left_floor_y - 0.14 and pt_y <= below_rail_geo.left_top_y + 0.04)
		)
		if in_left_y:
			var left_over: float = below_rail_geo.left_wall_x + 0.02 - pt_x
			if left_over > max_left_pen:
				max_left_pen = left_over
				has_left_pen = true
				left_pen_pt = p_world

	var rail_rest: float = clampf(0.2 + cfg.bounce_restitution * 0.72, 0.15, 0.85)
	if has_right_pen and max_right_pen > 0.0:
		var inward: Vector3 = -below_rail_geo.flat_right
		racer.pos = racer.pos + inward * max_right_pen
		var hit_spd: float = RigidBody.apply_rigid_body_impulse(
			racer,
			right_pen_pt + inward * max_right_pen,
			inward,
			rail_rest,
			0.08,
			cfg.car_weight,
			fp
		)
		racer.wall_scrub_side = 1
		racer.wall_scrub = maxf(racer.wall_scrub, clampf(hit_spd * 0.28 + 0.28, 0.28, 1.0))
		if full_height_barrier:
			var out_v: float = racer.vel.dot(below_rail_geo.flat_right)
			if out_v > 0.0:
				racer.vel = racer.vel - below_rail_geo.flat_right * (out_v * (1.0 + rail_rest * 0.5))
	elif has_left_pen and max_left_pen > 0.0:
		var inward: Vector3 = below_rail_geo.flat_right
		racer.pos = racer.pos + inward * max_left_pen
		var hit_spd: float = RigidBody.apply_rigid_body_impulse(
			racer,
			left_pen_pt + inward * max_left_pen,
			inward,
			rail_rest,
			0.08,
			cfg.car_weight,
			fp
		)
		racer.wall_scrub_side = -1
		racer.wall_scrub = maxf(racer.wall_scrub, clampf(hit_spd * 0.28 + 0.28, 0.28, 1.0))
		if full_height_barrier:
			var out_v: float = racer.vel.dot(below_rail_geo.flat_right)
			if out_v < 0.0:
				racer.vel = racer.vel - below_rail_geo.flat_right * (out_v * (1.0 + rail_rest * 0.5))


static func step_airborne_physics(
	racer_in: SimTypes.RacerStateData,
	course: SimTypes.TrackCourseData,
	dt: float,
	cfg: SceneTypes.PhysicsConfigData = null,
	pack_mean_s: float = -INF,
	scratch: RigidBody.PhysicsScratch = null,
	input: SimTypes.ControlInputData = null,
	finale_controller: FinaleController = null,
	finale_ctx: FinaleTypes.FinaleRuntimeContext = null,
	racer_idx: int = -1
) -> void:
	var racer := racer_in as StartingGrid.GridRacerState
	if racer == null or course == null or course.samples.is_empty():
		return
	var active_cfg: SceneTypes.PhysicsConfigData = cfg if cfg != null else PhysicsConfig.get_default_config()
	var sc: RigidBody.PhysicsScratch = scratch if scratch != null else RigidBody.get_default_scratch()
	var eff_pack_mean_s: float = racer.s if pack_mean_s == -INF else pack_mean_s

	if (
		absf(racer.pitch_offset) > 1e-5
		or absf(racer.roll_offset) > 1e-5
		or absf(racer.yaw_offset) > 1e-5
	):
		RigidBody.bake_offsets_into_world_basis(racer)

	racer.air_time += dt
	racer.vel.y -= active_cfg.gravity * dt
	var v_mag: float = racer.vel.length()
	var drag: float = minf(0.35, ((racer.spec.drag_coeff * active_cfg.air_drag) / active_cfg.car_weight) * 0.45 * v_mag * dt)
	racer.vel = racer.vel * (1.0 - drag)

	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
	racer.pos = racer.pos + racer.vel * dt
	racer.g_force = 0.0
	racer.wheel_spin += (v_mag / maxf(0.05, 0.22 * car_scale)) * dt

	var prev_s: float = racer.s
	var has_hint: bool = racer_idx >= 0 and racer_idx < sc.sample_hints.size()
	var nearest_hint: int = sc.sample_hints[racer_idx] if has_hint else sc.nearest_sample_lo
	var track_below := sc.track_below
	var use_tight_win: bool = (not racer.loop_detached) and (racer.air_time > dt * 1.5) and (v_mag * dt < 1.2)
	var win_back: float = 2.0 if use_tight_win else 3.5
	var win_ahead: float = 4.0 if use_tight_win else 14.0
	racer.s = RigidBody.find_nearest_track_s(course, racer.pos, racer.s, false, track_below, sc, nearest_hint, win_back, win_ahead)
	nearest_hint = sc.nearest_sample_lo
	if has_hint:
		sc.sample_hints[racer_idx] = nearest_hint
	if course.is_closed_loop and course.total_length > 1e-4:
		if course.checkpoints.size() >= 3:
			var cp_window: float = maxf(25.0, course.total_length * 0.35)
			while racer.checkpoint_index < course.checkpoints.size():
				var cp_s: float = course.checkpoints[racer.checkpoint_index]
				if racer.s >= cp_s and racer.s <= cp_s + cp_window:
					racer.checkpoint_index += 1
				else:
					break
		if prev_s > course.total_length * 0.75 and racer.s < course.total_length * 0.25:
			var required_cp: int = maxi(0, course.checkpoints.size() - 1)
			if course.checkpoints.size() < 3 or racer.checkpoint_index >= required_cp:
				racer.lap += 1
				racer.just_completed_lap = true
				racer.checkpoint_index = 0
		racer.total_s = float(racer.lap) * course.total_length + racer.s

	var is_expert: bool = input != null and input.drive_mode == "expert" and not racer.finished
	var fp: float = 0.0 if is_expert else clampf(active_cfg.flip_prevention, 0.0, 1.0)

	var normal_vel_rel_track: float = racer.vel.dot(track_below.normal)
	var climb_vel: float = maxf(racer.vel.y, normal_vel_rel_track)
	var descent_gate: float = _smoothstep_range(1.6, -1.6, climb_vel)
	var air_time_gate: float = _smoothstep_range(0.05, 0.16, racer.air_time)
	var active_level_gate: float = descent_gate * air_time_gate

	if is_expert:
		var air_pitch_in: float = clampf(input.air_pitch, -1.0, 1.0)
		var air_yaw_in: float = clampf(input.steer, -1.0, 1.0)
		if absf(air_pitch_in) > 0.01:
			racer.pitch_vel = clampf(racer.pitch_vel + air_pitch_in * 16.0 * dt, -7.5, 7.5)
		else:
			racer.pitch_vel *= exp(-3.5 * dt)
		if absf(air_yaw_in) > 0.01:
			racer.yaw_vel = clampf(racer.yaw_vel - air_yaw_in * 12.0 * dt, -6.5, 6.5)
		else:
			racer.yaw_vel *= exp(-4.0 * dt)
		racer.roll_vel *= exp(-3.5 * dt)
	elif v_mag > 1.5:
		var vel_dir: Vector3 = racer.vel / v_mag
		var nose_pitch_err: float = -vel_dir.dot(racer.up)
		racer.pitch_vel += nose_pitch_err * 0.65 * (1.0 - fp * active_level_gate * 0.75) * dt

	var air_ang_damp: float = exp(-(active_cfg.angular_damping + fp * (1.2 + 8.0 * active_level_gate)) * dt)
	racer.pitch_vel *= air_ang_damp
	racer.roll_vel *= air_ang_damp
	racer.yaw_vel *= exp(-(active_cfg.angular_damping + fp * active_level_gate * 4.0) * dt)
	RigidBody.apply_airborne_rotation(racer, dt)

	if fp > 0.001 and active_level_gate > 0.005 and not racer.loop_detached:
		_apply_flip_prevention_leveling(racer, course, track_below, fp, active_level_gate, dt, sc, nearest_hint)

	var floor_surface_y: float = course.floor_y
	var oob_kill_y: float = maxf(floor_surface_y + 0.06, course.out_of_bounds_y)
	var min_body_y: float = racer.pos.y - 0.85 * car_scale
	if not course.is_endless() and min_body_y <= oob_kill_y:
		min_body_y = INF
		for i in range(RigidBody.CAR_BODY_POINTS.size()):
			var bp: Vector3 = RigidBody.CAR_BODY_POINTS[i] * car_scale
			var py: float = racer.pos.y + racer.right.y * bp.x + racer.up.y * bp.y + racer.forward.y * bp.z
			if py < min_body_y:
				min_body_y = py
	var has_open_water: bool = (
		(finale_ctx != null and finale_ctx.blueprint != null and finale_ctx.blueprint.has_capability("open-water"))
		or (finale_ctx == null and course.location_id == "over-sea")
	)

	var rb: float = clampf(active_cfg.rubber_banding, 0.0, 1.0)
	if racer.loop_detached:
		var loop_fallback: float = maxf(1.5, racer.s - 12.0)
		var loop_respawn: float = _resolve_respawn_target_s(racer, course, eff_pack_mean_s, loop_fallback, rb)
		if course.is_endless():
			if racer.pos.y < track_below.pos.y - 7.5 or racer.air_time > 2.4:
				WaterPhysics.enter_ocean_for_respawn(racer, course, loop_respawn, true, sc.respawn_sample)
		elif min_body_y <= floor_surface_y + 0.06 or min_body_y <= course.out_of_bounds_y or racer.air_time > 4.5:
			WaterPhysics.enter_ocean_for_respawn(racer, course, loop_respawn, not has_open_water, sc.respawn_sample)
		return

	if not course.is_endless() and not course.is_closed_loop and racer.s >= course.total_length - 0.35:
		racer.crossed_finale = true
		if finale_controller != null:
			finale_controller.on_racer_cross_finale(racer, finale_ctx)
		else:
			WaterSplashFinale.launch_default_splash(racer, course, sc)
		return

	var center_rel: Vector3 = racer.pos - track_below.pos
	var center_h: float = center_rel.dot(track_below.normal)
	var center_lat_air: float = center_rel.dot(track_below.right)
	var air_bank_eff: float = 0.0 if track_below.is_loop else track_below.bank_angle
	var air_cos_b: float = maxf(0.55, cos(air_bank_eff))
	var air_over_cutout: bool = (
		not track_below.is_loop
		and not course.hazards.is_empty()
		and TrackHazards.has_hazard_in_range(course.hazards, racer.s - 0.5, racer.s + 0.5)
		and TrackHazards.is_cutout_at(course.hazards, racer.s, center_lat_air * air_cos_b)
	)
	if active_cfg.prevent_fall_off_track and (track_below.is_gap or air_over_cutout or racer.hazard_airborne):
		sc.below_rail_geo.car_roof_h = TrackGeometry.BASE_CAR_HEIGHT_M * car_scale
		var gap_rg := TrackGeometry.compute_track_rail_geometry_into(
			track_below,
			course.rail_height_meters,
			sc.below_rail_geo
		)
		var gap_flat_x: float = center_rel.dot(gap_rg.flat_right)
		if (
			gap_flat_x < gap_rg.left_wall_x - 0.20 * car_scale
			or gap_flat_x > gap_rg.right_wall_x + 0.20 * car_scale
			or center_h < (-0.18 if racer.hazard_airborne else -0.55)
			or (air_over_cutout and center_h < 0.35)
		):
			racer.outside_barrier = true

	var can_barrier_contain: bool = (
		active_cfg.prevent_fall_off_track
		and not track_below.is_gap
		and not air_over_cutout
		and not racer.outside_barrier
		and center_h > (-0.18 if racer.hazard_airborne else -0.85)
	)
	var above_track_band: bool = center_h > -0.85 and racer.air_time > 0.035

	if above_track_band:
		var respawn_25: float = _resolve_respawn_target_s(racer, course, eff_pack_mean_s, racer.s + 2.5, rb)
		if _collide_deck_and_settle(racer, course, track_below, active_cfg, fp, respawn_25, sc, nearest_hint):
			return

	if can_barrier_contain:
		_collide_side_rails(racer, track_below, center_rel, active_cfg, fp, sc, true, course.rail_height_meters, car_scale)
	elif above_track_band and not racer.hazard_airborne:
		_collide_side_rails(racer, track_below, center_rel, active_cfg, fp, sc, false, course.rail_height_meters, car_scale)

	var fallback_s: float = racer.s + (3.0 if course.is_endless() else 2.5)
	var clustered_s: float = _resolve_respawn_target_s(racer, course, eff_pack_mean_s, fallback_s, rb)
	if course.is_endless():
		if center_h < -7.5 or racer.air_time > 3.2:
			WaterPhysics.enter_ocean_for_respawn(racer, course, clustered_s, true, sc.respawn_sample)
	elif min_body_y <= floor_surface_y + 0.05 or min_body_y <= course.out_of_bounds_y or racer.air_time > 5.5:
		WaterPhysics.enter_ocean_for_respawn(racer, course, clustered_s, not has_open_water, sc.respawn_sample)
