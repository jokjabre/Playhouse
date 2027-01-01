class_name TestPhysics extends RefCounted
## Comprehensive headless tests for Playhouse TV pure GDScript physics simulation & collisions.


func run_tests(assert_fn: Callable) -> void:
	_test_slopes_momentum_floor_and_loop_adhesion(assert_fn)
	_test_full_body_bumper_collision_and_bounce(assert_fn)
	_test_crest_airtime_and_rail_vault(assert_fn)
	_test_ocean_fall_sink_and_respawn(assert_fn)
	_test_flip_prevention_levels_and_caps(assert_fn)
	_test_banked_rail_containment_and_slide_scale(assert_fn)
	_test_edge_avoidance_and_rubber_banding(assert_fn)
	_test_multi_car_courses_reach_ocean_finish(assert_fn)
	_test_endless_stream_never_finishes(assert_fn)
	_test_show_mode_staggered_release_and_splashdown_cap(assert_fn)
	_test_fixed_step_fps_invariance(assert_fn)
	_test_deterministic_ai_tick_decimation(assert_fn)
	_test_spatial_index_and_buffer_roundtrip(assert_fn)
	_test_config_sanitization_and_gravity(assert_fn)
	_test_prevent_fall_off_track_and_jump_gap_exception(assert_fn)
	_test_collision_pose_sync_and_forward_separation(assert_fn)
	_test_worker_thread_pool_physics_parity(assert_fn)
	_test_chassis_physics_differentiation(assert_fn)
	_test_booster_gate_physics(assert_fn)
	_test_oil_slick_physics(assert_fn)
	_test_sweeper_gate_physics(assert_fn)
	_test_free_physics_hill_climb(assert_fn)
	_test_pack_catch_up_and_rail_scrub_recovery(assert_fn)
	_test_water_flow_glide_and_trough_centering(assert_fn)
	_test_performance_200_ticks_10_cars(assert_fn)


func _make_empty_input() -> SimTypes.ControlInputData:
	return SimTypes.ControlInputData.new()


func _place_car_at_sample(
	car: StartingGrid.GridRacerState,
	sample: SimTypes.TrackSampleData,
	speed: float,
	normal_lift: float = 0.02
) -> void:
	car.s = sample.s
	car.speed = speed
	car.lateral = 0.0
	car.lateral_vel = 0.0
	car.pos = sample.pos + sample.normal * normal_lift
	car.forward = sample.tangent
	car.up = sample.normal
	car.right = sample.right
	car.vel = sample.tangent * speed


func _test_slopes_momentum_floor_and_loop_adhesion(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("stunts", null, 4, 517331, 2)
	assert_fn.call(not course.loops.is_empty(), "Stunt track with loop_count=2 must contain loops")

	# 1. Downhill slope acceleration (natural gravity, no stunt momentum floor)
	var player := CarPresets.default_player_car()
	var slope_smp: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if smp.s > 13.5 and not smp.is_gap and not smp.is_loop and smp.stunt_floor_speed <= 0.0 and smp.tangent.y < -0.18:
			slope_smp = smp
			break
	if slope_smp != null:
		var slope_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
		_place_car_at_sample(slope_car, slope_smp, 8.0)
		var slope_input := _make_empty_input()
		var slope_solo: Array = [slope_car]
		for step in range(30):
			TrackPhysics.step_racer_physics(slope_car, course, slope_input, slope_solo, 1.0 / 60.0, float(step) / 60.0, true)
		assert_fn.call(slope_car.speed > 10.5, "Car accelerates down slope under gravity (got %.2f)" % slope_car.speed)

	# 2. Invisible stunt momentum floor before loops lifts slow cars smoothly
	var floor_smp: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if smp.stunt_floor_speed > 15.0 and not smp.is_gap:
			floor_smp = smp
			break
	assert_fn.call(floor_smp != null, "Stunt track defines invisible stunt_floor_speed approach samples before loops/jumps")
	if floor_smp != null:
		var floor_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
		_place_car_at_sample(floor_car, floor_smp, 10.0)
		var peak_floor_speed: float = 0.0
		var floor_input := _make_empty_input()
		var solo: Array = [floor_car]
		for step in range(60):
			TrackPhysics.step_racer_physics(floor_car, course, floor_input, solo, 1.0 / 60.0, float(step) / 60.0, true)
			if floor_car.speed > peak_floor_speed:
				peak_floor_speed = floor_car.speed
		assert_fn.call(peak_floor_speed > 16.0, "Invisible stunt momentum floor accelerates slow car smoothly (peak=%.2f)" % peak_floor_speed)

	# 3. Full 360 loop traversal under natural momentum + invisible stunt floor
	var input := _make_empty_input()
	var loop_def := course.loops[0]
	var loop_entry_smp := TrackGeometry.sample_track_at_s(course, maxf(2.0, loop_def.s_start - 7.0))
	var loop_runner := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(loop_runner, loop_entry_smp, 18.0)
	var loop_solo: Array = [loop_runner]
	var cleared_full_loop := false
	for step in range(240):
		TrackPhysics.step_racer_physics(loop_runner, course, input, loop_solo, 1.0 / 60.0, float(step) / 60.0, true)
		if loop_runner.s > loop_def.s_end + 0.5:
			cleared_full_loop = true
			break
	assert_fn.call(cleared_full_loop and not loop_runner.loop_detached, "Car traverses 360 loop cleanly without detaching")

	# 4. Loop apex adhesion (fast stays attached, slow detaches)
	var apex_s: float = (loop_def.s_start + loop_def.s_end) * 0.5
	var apex := TrackGeometry.sample_track_at_s(course, apex_s)
	assert_fn.call(apex.is_loop, "Loop midpoint sample has is_loop = true")
	assert_fn.call(apex.normal.y < -0.9, "Loop apex inward normal points downward")

	var fast_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	fast_car.s = apex_s
	fast_car.speed = 20.0
	TrackPhysics.step_racer_physics(fast_car, course, input, [fast_car], 0.016, 2.0, true)
	assert_fn.call(not fast_car.airborne, "Fast car stays glued through 360 loop apex")
	assert_fn.call(fast_car.g_force > 2.2, "Fast car experiences > 2.2G centripetal force at loop apex")

	var slow_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	slow_car.s = apex_s
	slow_car.speed = 4.0
	TrackPhysics.step_racer_physics(slow_car, course, input, [slow_car], 0.016, 2.0, true)
	assert_fn.call(slow_car.airborne, "Slow car detaches from upside-down loop apex")
	assert_fn.call(slow_car.loop_detached, "Slow car sets loop_detached = true on loop drop")


func _test_full_body_bumper_collision_and_bounce(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0)
	var player := CarPresets.default_player_car()
	var input := _make_empty_input()

	var flat_spot: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if smp.s > 24.0 and not smp.is_gap and not smp.is_loop and absf(smp.curvature_normal) < 0.03:
			flat_spot = smp
			break
	assert_fn.call(flat_spot != null, "Jumps-slopes course has a solid flat reference spot")
	if flat_spot == null:
		return

	# Nose-down vertical impact stops at bumper without midpoint clipping
	var vert_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	vert_car.s = flat_spot.s
	vert_car.airborne = true
	vert_car.air_time = 0.5
	vert_car.pitch_offset = 1.43
	vert_car.pos = flat_spot.pos + flat_spot.normal * 0.9
	vert_car.vel = flat_spot.tangent * 10.0 - flat_spot.normal * 6.0
	vert_car.forward = flat_spot.tangent
	vert_car.up = flat_spot.normal
	vert_car.right = flat_spot.right

	var min_center_clearance: float = INF
	var saw_bumper_impact := false
	for i in range(45):
		TrackPhysics.step_racer_physics(vert_car, course, input, [vert_car], 1.0 / 60.0, float(i) / 60.0, true)
		var local_smp := TrackGeometry.sample_track_at_s(course, vert_car.s)
		var center_clearance: float = (vert_car.pos - local_smp.pos).dot(local_smp.normal)
		var nose_downness: float = absf(vert_car.forward.dot(local_smp.normal))
		if nose_downness > 0.75:
			min_center_clearance = minf(min_center_clearance, center_clearance)
		if vert_car.just_landed_impact > 0.0:
			saw_bumper_impact = true

	assert_fn.call(saw_bumper_impact, "Vertically pitched car registers full-body bumper collision")
	assert_fn.call(
		is_finite(min_center_clearance) and min_center_clearance >= 0.42,
		"Vertically pitched car center never clips through deck (min_clearance=%.3f)" % min_center_clearance
	)

	# Jump landing physically bounces then settles cleanly without snap
	var landing_smp: SimTypes.TrackSampleData = null
	for i in range(31, course.samples.size()):
		if not course.samples[i].is_gap and course.samples[i - 1].is_gap:
			landing_smp = course.samples[i]
			break
	assert_fn.call(landing_smp != null, "Course includes a jump landing deck")
	if landing_smp == null:
		return

	var target := TrackGeometry.sample_track_at_s(course, landing_smp.s + 2.0)
	var b_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	b_car.s = target.s
	b_car.airborne = true
	b_car.air_time = 0.4
	b_car.bounce_count = 0
	b_car.pos = target.pos + target.normal * 0.65
	b_car.vel = target.tangent * 16.0 - target.normal * 6.5
	b_car.forward = target.tangent
	b_car.up = target.normal
	b_car.right = target.right

	var bounce_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	bounce_cfg.bounce_restitution = 0.42
	var bounced_stay_airborne := false
	var settled_later := false
	for i in range(120):
		TrackPhysics.step_racer_physics(b_car, course, input, [b_car], 1.0 / 60.0, float(i) / 60.0, true, bounce_cfg)
		if b_car.just_landed_impact > 0.0 and b_car.airborne and b_car.bounce_count >= 1:
			bounced_stay_airborne = true
		if bounced_stay_airborne and not b_car.airborne:
			settled_later = true
			break

	assert_fn.call(bounced_stay_airborne, "Hard jump landing bounces back into air when bounce_restitution=0.42")
	assert_fn.call(settled_later, "Car naturally settles onto wheels after bouncing")


func _test_crest_airtime_and_rail_vault(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0)
	var player := CarPresets.default_player_car()
	var input := _make_empty_input()

	var crest: SimTypes.TrackSampleData = null
	var flat_spot: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if crest == null and smp.s > 16.0 and not smp.is_gap and not smp.is_loop and smp.curvature_normal < -0.1:
			crest = smp
		if flat_spot == null and smp.s > 20.0 and not smp.is_gap and not smp.is_loop and absf(smp.curvature_normal) < 0.03:
			flat_spot = smp

	assert_fn.call(crest != null, "Jumps-slopes course includes a convex crest")
	assert_fn.call(flat_spot != null, "Jumps-slopes course includes a flat straight spot")
	if crest == null or flat_spot == null:
		return

	var fast_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(fast_car, crest, 20.0, 0.0)
	TrackPhysics.step_racer_physics(fast_car, course, input, [fast_car], 1.0 / 60.0, 2.0, true)
	assert_fn.call(fast_car.airborne, "Fast car launches off sharp convex crest into airborne flight")

	var moderate_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(moderate_car, flat_spot, 16.0, 0.0)
	moderate_car.lateral = flat_spot.half_width - 0.37
	moderate_car.lateral_vel = 9.0
	TrackPhysics.step_racer_physics(moderate_car, course, input, [moderate_car], 1.0 / 60.0, 2.0, true)
	assert_fn.call(not moderate_car.airborne, "Side rails contain moderate lateral hits (9.0 m/s)")

	var vault_off_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	vault_off_cfg.prevent_fall_off_track = false
	var wild_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(wild_car, flat_spot, 16.0, 0.0)
	wild_car.lateral = flat_spot.half_width - 0.37
	wild_car.lateral_vel = 15.0
	TrackPhysics.step_racer_physics(wild_car, course, input, [wild_car], 1.0 / 60.0, 2.0, true, vault_off_cfg)
	assert_fn.call(wild_car.airborne, "Extreme lateral hit (15.0 m/s) vaults over side rail when prevent_fall_off_track=false")


func _test_ocean_fall_sink_and_respawn(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 2, 229183, 0)
	var first_gap: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if smp.is_gap:
			first_gap = smp
			break
	assert_fn.call(first_gap != null, "Jumps-slopes course includes a jump gap")
	if first_gap == null:
		return

	var slow_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(slow_car, first_gap, 2.0, 0.0)

	var saw_ocean_splash := false
	var saw_sunk_below := false
	var saw_hidden := false
	var saw_fresh_spawn := false
	var input := _make_empty_input()

	for i in range(420):
		TrackPhysics.step_racer_physics(slow_car, course, input, [slow_car], 1.0 / 60.0, float(i) / 60.0, true)
		if slow_car.just_splashed_ocean:
			saw_ocean_splash = true
		if slow_car.in_ocean and slow_car.pos.y < -1.2:
			saw_sunk_below = true
		if slow_car.hidden_for_respawn:
			saw_hidden = true
		if slow_car.just_respawned:
			saw_fresh_spawn = true
			break

	assert_fn.call(saw_ocean_splash, "Fallen car splashes into surrounding ocean water")
	assert_fn.call(saw_sunk_below, "Fallen car sinks below Y=-1.2 beneath ocean surface")
	assert_fn.call(saw_hidden, "Fallen car hides before respawning")
	assert_fn.call(saw_fresh_spawn, "Fallen car freshly respawns back onto solid track")
	assert_fn.call(not slow_car.airborne and not slow_car.in_ocean and not slow_car.hidden_for_respawn, "Respawned car clears airborne/ocean flags")
	assert_fn.call(slow_car.spawn_pop_timer > 0.2, "Respawned car starts spawn_pop_timer > 0.2s")
	assert_fn.call(slow_car.speed > 10.0, "Respawned car resumes rolling smoothly > 10 m/s")


func _test_flip_prevention_levels_and_caps(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 6, 44812, 0)
	var flat_spot: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if smp.s > 30.0 and not smp.is_gap and not smp.is_loop and absf(smp.curvature_normal) < 0.04:
			flat_spot = smp
			break
	assert_fn.call(flat_spot != null, "Show-jumping course has flat reference spot")
	if flat_spot == null:
		return

	var input := _make_empty_input()
	var player := CarPresets.default_player_car()

	# Climbing car keeps flip_prevention dormant (no takeoff jitter)
	var climb_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	climb_car.s = flat_spot.s
	climb_car.airborne = true
	climb_car.air_time = 0.04
	climb_car.roll_offset = 1.4
	climb_car.pos = flat_spot.pos + flat_spot.normal * 24.0
	climb_car.vel = flat_spot.tangent * 12.0 + Vector3(0.0, 7.0, 0.0)
	climb_car.forward = flat_spot.tangent
	climb_car.up = flat_spot.normal
	climb_car.right = flat_spot.right

	var full_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	full_cfg.flip_prevention = 1.0
	full_cfg.gravity = 12.0
	for i in range(12):
		TrackPhysics.step_racer_physics(climb_car, course, input, [climb_car], 1.0 / 60.0, 2.0 + float(i) / 60.0, true, full_cfg)

	var smp_climb := TrackGeometry.sample_track_at_s(course, climb_car.s)
	var climb_tilt: float = acos(clampf(climb_car.up.dot(smp_climb.normal), -1.0, 1.0))
	assert_fn.call(climb_tilt > 1.2, "Flip prevention stays dormant while climbing upward off jump lip")

	# Descent leveling comparison: 0% vs 85% vs 100%, and bumper step cap <= 0.072m
	var res0 := _measure_air_descent(course, flat_spot, 0.0, 1.6)
	var res85 := _measure_air_descent(course, flat_spot, 0.85, 0.28)
	var res100 := _measure_air_descent(course, flat_spot, 1.0, 0.28)

	assert_fn.call(res0.x > 1.7, "0%% flip_prevention does not self-level (tilt=%.2f)" % res0.x)
	assert_fn.call(res85.x > 0.2 and res85.x < 1.15, "85%% flip_prevention smoothly approaches level (tilt=%.2f)" % res85.x)
	assert_fn.call(res100.x < res85.x, "100% flip_prevention levels faster than 85%")
	assert_fn.call(res100.y * 0.72 <= 0.072, "Single-step leveling bumper displacement capped <= 0.072m (got %.4f)" % (res100.y * 0.72))


func _measure_air_descent(
	course: SimTypes.TrackCourseData,
	flat_spot: SimTypes.TrackSampleData,
	fp: float,
	descent_sec: float
) -> Vector2:
	var c := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	c.s = flat_spot.s
	c.airborne = true
	c.air_time = 0.22
	c.roll_offset = 2.0
	c.pitch_offset = 0.0
	c.roll_vel = 0.0
	c.pitch_vel = 0.0
	c.pos = flat_spot.pos + flat_spot.normal * 24.0
	c.vel = flat_spot.tangent * 12.0 + Vector3(0.0, -2.2, 0.0)
	c.forward = flat_spot.tangent
	c.up = flat_spot.normal
	c.right = flat_spot.right

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.flip_prevention = fp
	cfg.gravity = 6.0
	var input := _make_empty_input()
	var steps := roundi(descent_sec * 60.0)
	var max_corner_step_rad: float = 0.0
	for i in range(steps):
		var prev_up := c.up
		TrackPhysics.step_racer_physics(c, course, input, [c], 1.0 / 60.0, 2.0 + float(i) / 60.0, true, cfg)
		if i > 0:
			var d_ang: float = acos(clampf(prev_up.dot(c.up), -1.0, 1.0))
			if d_ang > max_corner_step_rad:
				max_corner_step_rad = d_ang
	var smp := TrackGeometry.sample_track_at_s(course, c.s)
	var final_tilt: float = acos(clampf(c.up.dot(smp.normal), -1.0, 1.0))
	return Vector2(final_tilt, max_corner_step_rad)


func _test_banked_rail_containment_and_slide_scale(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("flow", null, 2, 381947, 0)
	var banked: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if smp.s > 25.0 and not smp.is_gap and not smp.is_loop and absf(smp.bank_angle) > 0.42:
			banked = smp
			break
	assert_fn.call(banked != null, "Alpine Flow course includes a steep banked turn")
	if banked == null:
		return

	var rail_h: float = course.rail_height_meters
	var rg := TrackGeometry.compute_track_rail_geometry(banked, rail_h)
	var low_sign: float = 1.0 if rg.right_floor_y < 0.0 else -1.0

	var air_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	air_car.s = banked.s
	air_car.airborne = true
	air_car.air_time = 0.25
	air_car.pos = banked.pos + rg.flat_right * (low_sign * 0.9) + rg.flat_up * 0.12
	air_car.vel = banked.tangent * 14.0 + rg.flat_right * (low_sign * 5.5)
	air_car.forward = banked.tangent
	air_car.up = rg.flat_up
	air_car.right = rg.flat_right

	var bounced_inward := false
	var input := _make_empty_input()
	for i in range(30):
		TrackPhysics.step_racer_physics(air_car, course, input, [air_car], 1.0 / 60.0, float(i) / 60.0, true)
		var cur_smp := TrackGeometry.sample_track_at_s(course, air_car.s)
		var cur_rg := TrackGeometry.compute_track_rail_geometry(cur_smp, rail_h)
		if air_car.vel.dot(cur_rg.flat_right) * low_sign < 0.0:
			bounced_inward = true
			break
	assert_fn.call(bounced_inward, "Banked upright side rail catches drifting airborne car")
	assert_fn.call(not air_car.in_ocean, "Car caught by banked rail remains on track")

	# side_slide_scale 0.0 vs 1.0 on wide 6-lane banked turn
	var slide_course := TrackGenerator.generate_course("flow", null, 6, 381947, 0)
	var slide_banked: SimTypes.TrackSampleData = null
	for smp in slide_course.samples:
		if smp.s > 25.0 and not smp.is_gap and not smp.is_loop and absf(smp.bank_angle) > 0.35:
			slide_banked = smp
			break
	assert_fn.call(slide_banked != null, "6-lane Alpine Flow course includes a banked turn > 0.35 rad")
	if slide_banked == null:
		return

	var low_edge_sign: float = 1.0 if slide_banked.right.y < 0.0 else -1.0
	var zero_car := StartingGrid.create_starting_grid(slide_course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	var slow_car := StartingGrid.create_starting_grid(slide_course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	var fast_car := StartingGrid.create_starting_grid(slide_course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(zero_car, slide_banked, 13.0, 0.0)
	_place_car_at_sample(slow_car, slide_banked, 5.0, 0.0)
	_place_car_at_sample(fast_car, slide_banked, 24.0, 0.0)
	var zero_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	zero_cfg.side_slide_scale = 0.0
	zero_cfg.edge_avoidance = 0.0
	var real_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	real_cfg.side_slide_scale = 1.0
	real_cfg.edge_avoidance = 0.0

	for i in range(45):
		TrackPhysics.step_racer_physics(zero_car, slide_course, input, [zero_car], 1.0 / 60.0, 4.0 + float(i) / 60.0, true, zero_cfg)
		TrackPhysics.step_racer_physics(slow_car, slide_course, input, [slow_car], 1.0 / 60.0, 4.0 + float(i) / 60.0, true, real_cfg)
		TrackPhysics.step_racer_physics(fast_car, slide_course, input, [fast_car], 1.0 / 60.0, 4.0 + float(i) / 60.0, true, real_cfg)

	assert_fn.call(absf(zero_car.lateral) < 0.05, "side_slide_scale=0 eliminates sideways sliding on banked track")
	assert_fn.call(
		slow_car.lateral * low_edge_sign > 0.35,
		"side_slide_scale=1 slides down inward bank at low speed (lat=%.2f low_sign=%.0f)" % [slow_car.lateral, low_edge_sign]
	)
	assert_fn.call(
		fast_car.lateral * low_edge_sign < -0.35,
		"side_slide_scale=1 pushes up outer bank at high speed (lat=%.2f low_sign=%.0f)" % [fast_car.lateral, low_edge_sign]
	)


func _test_edge_avoidance_and_rubber_banding(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("flow", null, 4, 381947, 0)
	var straight: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if (
			smp.s > 25.0
			and smp.s < course.total_length - 40.0
			and not smp.is_gap
			and not smp.is_loop
			and not TrackGeometry.sample_track_at_s(course, smp.s + 12.0).is_gap
			and not TrackGeometry.sample_track_at_s(course, smp.s + 24.0).is_gap
			and absf(smp.bank_angle) < 0.12
			and absf(smp.curvature_normal) < 0.03
			and absf(TrackGeometry.sample_track_at_s(course, smp.s + 12.0).curvature_normal) < 0.03
			and absf(TrackGeometry.sample_track_at_s(course, smp.s + 24.0).curvature_normal) < 0.03
		):
			straight = smp
			break
	assert_fn.call(straight != null, "Course includes continuous solid straight for edge avoidance")
	if straight == null:
		return

	var input := _make_empty_input()
	var steer_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	var passive_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(steer_car, straight, 14.0, 0.0)
	_place_car_at_sample(passive_car, straight, 14.0, 0.0)
	steer_car.lateral = straight.half_width - 0.5
	steer_car.ai_lane_target = steer_car.lateral
	passive_car.lateral = straight.half_width - 0.5
	passive_car.ai_lane_target = passive_car.lateral

	var steer_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	steer_cfg.side_slide_scale = 0.0
	steer_cfg.edge_avoidance = 0.85
	var passive_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	passive_cfg.side_slide_scale = 0.0
	passive_cfg.edge_avoidance = 0.0

	# Clear-cut AI rule: intact outer guardrails on a clean straight do NOT push cars back toward the middle.
	var clean_custom := TrackPresets.get_fallback_custom_track()
	clean_custom.hazards = 0
	clean_custom.narrowings = 0
	var clean_course := TrackGenerator.generate_course("highway", clean_custom, 4, 381947, 0)
	var clean_smp := TrackGeometry.sample_track_at_s(clean_course, 35.0)
	_place_car_at_sample(steer_car, clean_smp, 14.0, 0.0)
	_place_car_at_sample(passive_car, clean_smp, 14.0, 0.0)
	steer_car.lateral = clean_smp.half_width - 0.55
	steer_car.ai_lane_target = steer_car.lateral
	passive_car.lateral = clean_smp.half_width - 0.55
	passive_car.ai_lane_target = passive_car.lateral
	var stay_inp := SimTypes.ControlInputData.new()
	for i in range(65):
		AiTactics.compute_input_into(steer_car, clean_course, [steer_car], 1.0 / 60.0, null, stay_inp)
		TrackPhysics.step_racer_physics(steer_car, clean_course, stay_inp, [steer_car], 1.0 / 60.0, 4.0 + float(i) / 60.0, true, steer_cfg)
		TrackPhysics.step_racer_physics(passive_car, clean_course, input, [passive_car], 1.0 / 60.0, 4.0 + float(i) / 60.0, true, passive_cfg)
	assert_fn.call(
		absf(steer_car.lateral - passive_car.lateral) < 0.35,
		"Intact outer rail does not artificially pull car toward middle (steer=%.2f passive=%.2f)" % [steer_car.lateral, passive_car.lateral]
	)

	# Safe shoulder next to a big center hole stays completely locked on the shoulder (no yank into hole).
	var hole_c := SimTypes.TrackCourseData.new()
	hole_c.total_length = 200.0
	hole_c.track_half_width = 4.2
	hole_c.track_width_meters = 8.4
	for k in range(101):
		var hs := SimTypes.TrackSampleData.new()
		hs.s = float(k) * 2.0
		hs.pos = Vector3(0.0, 4.0, hs.s)
		hs.tangent = Vector3(0.0, 0.0, 1.0)
		hs.normal = Vector3(0.0, 1.0, 0.0)
		hs.right = Vector3(-1.0, 0.0, 0.0)
		hs.half_width = 4.2
		hole_c.samples.append(hs)
	var mid_hole := SimTypes.TrackHazardData.new()
	mid_hole.kind = "hole"; mid_hole.s_start = 40.0; mid_hole.s_end = 50.0
	mid_hole.lat_left = -2.1; mid_hole.lat_right = 1.6; mid_hole.severity = 0.9
	hole_c.hazards.append(mid_hole)
	var shoulder_car := StartingGrid.GridRacerState.new()
	shoulder_car.id = "sh-1"; shoulder_car.role_id = "pursuer"; shoulder_car.team_id = 1
	shoulder_car.s = 30.0; shoulder_car.lateral = -3.3; shoulder_car.speed = 24.0
	var sh_inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(shoulder_car, hole_c, [shoulder_car], 1.0 / 60.0, null, sh_inp)
	assert_fn.call(
		sh_inp.steer <= 0.05,
		"Car on safe left shoulder next to center hole stays left instead of pulling into hole (steer=%.3f)" % sh_inp.steer
	)

	# Rubber banding pack clustering (isolated from random hole/broken-edge drops)
	var rb_cfg := TrackPresets.get_fallback_custom_track()
	rb_cfg.hazards = 0
	rb_cfg.length_meters = roundi(course.total_length)
	var rb_course := TrackGenerator.generate_course("flow", rb_cfg, 4, 381947, 0)
	var spread_clustered: float = _run_rubber_band_pack(rb_course, 1.0)
	var spread_off: float = _run_rubber_band_pack(rb_course, 0.0)
	assert_fn.call(spread_clustered < 20.0, "100%% rubber_banding keeps 6-car pack tightly clustered (spread=%.1fm)" % spread_clustered)
	assert_fn.call(spread_off > spread_clustered + 5.0, "0%% rubber_banding allows wider spread (off=%.1fm vs rb=%.1fm)" % [spread_off, spread_clustered])

	# min_car_speed works inside loops from reverse even with rubber_banding=0
	var stunt := TrackGenerator.generate_course("stunts", null, 4, 517331, 2)
	var loop_def := stunt.loops[0]
	var entry := TrackGeometry.sample_track_at_s(stunt, loop_def.s_start + 2.5)
	var rev_car := StartingGrid.create_starting_grid(stunt, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(rev_car, entry, -2.0, 0.0)
	var min_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	min_cfg.min_car_speed = 12.5
	min_cfg.rubber_banding = 0.0
	var cleared_loop := false
	for step in range(360):
		TrackPhysics.step_racer_physics(rev_car, stunt, input, [rev_car], 1.0 / 60.0, float(step) / 60.0, true, min_cfg)
		if step == 0:
			assert_fn.call(rev_car.rubber_band_active, "min_car_speed burst activates even with rubber_banding=0")
		if rev_car.s > loop_def.s_end + 1.0:
			cleared_loop = true
			break
	assert_fn.call(cleared_loop, "min_car_speed recovers car from reverse and clears loop")


func _run_rubber_band_pack(course: SimTypes.TrackCourseData, rb: float) -> float:
	var racers := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 6, false)
	for idx in range(racers.size()):
		var r := racers[idx] as StartingGrid.GridRacerState
		var target_s: float = 68.0 - float(idx) * 7.2
		var smp := TrackGeometry.sample_track_at_s(course, target_s)
		r.s = target_s
		r.speed = 19.5 - float(idx) * 1.1
		r.pos = TrackGeometry.world_point_on_track(smp, r.lateral, 0.04)
		r.forward = smp.tangent
		r.up = smp.normal
		r.right = smp.right

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.gravity = 15.5
	cfg.min_car_speed = 8.0
	cfg.rubber_banding = rb
	cfg.side_slide_scale = 0.1
	var dt: float = 1.0 / 60.0
	var input := _make_empty_input()

	for step in range(60 * 14):
		var reached_end := false
		for i in range(racers.size()):
			var r := racers[i] as StartingGrid.GridRacerState
			TrackPhysics.step_racer_physics(r, course, input, racers, dt, float(step) * dt, true, cfg)
			if r.s >= course.total_length - 30.0:
				reached_end = true
		Collisions.resolve_pack_collisions(racers, cfg)
		if reached_end:
			break

	var min_s: float = INF
	var max_s: float = -INF
	for r_base in racers:
		min_s = minf(min_s, r_base.s)
		max_s = maxf(max_s, r_base.s)
	return max_s - min_s


func _test_multi_car_courses_reach_ocean_finish(assert_fn: Callable) -> void:
	var runs := [
		{"course": TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0), "cars": 6},
		{"course": TrackGenerator.generate_course("mixed", null, 4, 104729, "random"), "cars": 8},
		{"course": TrackGenerator.generate_course("stunts", null, 4, 517331, 3), "cars": 12},
	]
	var sim := SimulationStep.new()
	var params := SimulationStep.SubStepParams.new()
	var dt: float = 1.0 / 60.0

	for run in runs:
		var course: SimTypes.TrackCourseData = run["course"]
		var car_count: int = int(run["cars"])
		var racers := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), car_count, false)
		params.racers = racers
		params.course = course
		params.physics_config = PhysicsConfig.get_default_config()
		params.auto_pilot = true
		params.is_show_mode = false
		params.sub_dt = dt
		params.race_time = 0.0

		for _step in range(60 * 140):
			params.race_time += dt
			sim.step_sub_step(params)
			var all_settled := true
			for r_base in racers:
				var r := r_base as StartingGrid.GridRacerState
				if not (r.in_water and r.water_age > 1.0):
					all_settled = false
					break
			if all_settled:
				break

		var player_racer: StartingGrid.GridRacerState = null
		for r_base in racers:
			var r := r_base as StartingGrid.GridRacerState
			assert_fn.call(r.in_water, "Car %s reached open ocean splashdown on %s" % [r.id, course.id])
			assert_fn.call(r.pos.y >= -4.8 and r.pos.y <= course.splash_zone.water_level + 0.35, "Splashed car sits in ocean Y bounds")
			if r.is_player:
				player_racer = r
		assert_fn.call(player_racer != null and CarSpec.speed_to_scale_kmh(player_racer.top_speed) > 180.0, "Top speed exceeds 180 scale km/h")
		assert_fn.call(StartingGrid.sort_standings(racers).size() == car_count, "Standings preserves all racers")


func _test_endless_stream_never_finishes(assert_fn: Callable) -> void:
	var demo := EndlessStream.create_initial_endless_course(88421, "mixed", 4)
	var racers := StartingGrid.create_starting_grid(demo, CarPresets.default_player_car(), 4, false)
	var sim := SimulationStep.new()
	var params := SimulationStep.SubStepParams.new()
	params.racers = racers
	params.course = demo
	params.physics_config = PhysicsConfig.get_default_config()
	params.auto_pilot = true
	params.is_demo = true
	params.sub_dt = 1.0 / 60.0

	for step in range(60 * 30):
		var lead_s: float = 0.0
		for r_base in racers:
			lead_s = maxf(lead_s, r_base.s)
		if demo.total_length - lead_s < 220.0:
			EndlessStream.append_endless_chunk(demo)
		params.race_time = float(step) * params.sub_dt
		sim.step_sub_step(params)
		for r_base in racers:
			var r := r_base as StartingGrid.GridRacerState
			assert_fn.call(not r.finished, "Endless stream car never finishes")
			assert_fn.call(not r.in_water and not r.in_ocean, "Endless stream car never enters ocean")

	var max_s: float = 0.0
	for r_base in racers:
		max_s = maxf(max_s, r_base.s)
	assert_fn.call(max_s > 220.0, "Endless stream cars progress smoothly past 220m (got %.1fm)" % max_s)


func _test_show_mode_staggered_release_and_splashdown_cap(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("mixed", 0, 404, 1, 2)
	var raw_grid := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 3, false)
	var show_grid := StartingGrid.prepare_show_mode_grid(raw_grid)

	var c0 := show_grid[0] as StartingGrid.GridRacerState
	var c1 := show_grid[1] as StartingGrid.GridRacerState
	var c2 := show_grid[2] as StartingGrid.GridRacerState
	assert_fn.call(not c0.waiting_to_start, "Show mode car 0 is released immediately")
	assert_fn.call(c1.waiting_to_start and c2.waiting_to_start, "Show mode cars 1..N wait at starting slots")

	# Collisions ignore waiting_to_start cars
	var s0_before: float = c0.s
	var s1_before: float = c1.s
	Collisions.resolve_pack_collisions(show_grid)
	assert_fn.call(c0.s == s0_before and c1.s == s1_before, "Collisions ignore waiting_to_start cars")

	# Unified sim_speed across race & show start modes (no slow-mo)
	var race_dt: float = SimulationStep.compute_sim_dt(1.0 / 60.0, 0.78)
	var show_dt: float = SimulationStep.compute_sim_dt(1.0 / 60.0, 0.78)
	assert_fn.call(absf(race_dt - show_dt) < 1e-9, "Unified sim_speed produces identical sim_dt across race & show modes")

	# Sequential staggered release using SimulationStep in show mode
	var sim := SimulationStep.new()
	var params := SimulationStep.SubStepParams.new()
	params.racers = show_grid
	params.course = course
	params.physics_config = PhysicsConfig.get_default_config()
	params.auto_pilot = true
	params.is_show_mode = true
	params.sub_dt = 1.0 / 60.0

	for idx in range(show_grid.size()):
		var active := show_grid[idx] as StartingGrid.GridRacerState
		if idx > 0:
			StartingGrid.activate_show_car(active)
		params.show_active_index = idx
		params.show_car_elapsed = 0.0
		var steps: int = 0
		while not active.in_water and steps < 60 * 90:
			params.show_car_elapsed += params.sub_dt
			steps += 1
			sim.step_sub_step(params)

		assert_fn.call(active.in_water and active.finished, "Show mode car %d reaches ocean and finishes" % idx)
		assert_fn.call(active.finish_time > 0.0, "Show mode car %d records positive individual finish_time" % idx)
		for later in range(idx + 1, show_grid.size()):
			var later_car := show_grid[later] as StartingGrid.GridRacerState
			assert_fn.call(later_car.waiting_to_start, "Later car %d stays parked while car %d runs" % [later, idx])

	# Full-pack splashdown completion wait & 11s safety cap
	var cap_grid := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 2, false)
	var r0 := cap_grid[0] as StartingGrid.GridRacerState
	var r1 := cap_grid[1] as StartingGrid.GridRacerState
	r0.in_water = true
	r1.in_water = false
	r1.stall_timer = 0.0

	assert_fn.call(not SimulationStep.are_all_racers_splashed_or_stalled(cap_grid), "Pack waits while trailing car is still racing")
	assert_fn.call(not SimulationStep.is_round_splashdown_complete(cap_grid, 4.5, 0.0), "Does not terminate at 4.5s while straggler is active")
	assert_fn.call(not SimulationStep.is_round_splashdown_complete(cap_grid, 10.8, 0.0), "Waits below 11.0s safety cap")
	assert_fn.call(SimulationStep.is_round_splashdown_complete(cap_grid, 11.0, 0.0), "Enforces 11.0s safety cap even if straggler never splashes")

	r1.in_water = true
	assert_fn.call(SimulationStep.are_all_racers_splashed_or_stalled(cap_grid), "Detects when all cars have splashed")
	assert_fn.call(SimulationStep.is_round_splashdown_complete(cap_grid, 3.0, 2.4), "Finishes 2.4s after all cars splash")


func _test_fixed_step_fps_invariance(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 6, 314159, 1)
	var at30 := _simulate_at_fps(course, 30)
	var at60 := _simulate_at_fps(course, 60)
	var at165 := _simulate_at_fps(course, 165)

	for i in range(at30.size()):
		assert_fn.call(absf(at30[i].s - at60[i].s) < 1e-6, "30 FPS vs 60 FPS s invariant on racer %d" % i)
		assert_fn.call(absf(at60[i].s - at165[i].s) < 0.02, "60 FPS vs 165 FPS s invariant on racer %d" % i)
		assert_fn.call(absf(at30[i].speed - at60[i].speed) < 1e-6, "30 FPS vs 60 FPS speed invariant on racer %d" % i)


func _simulate_at_fps(course: SimTypes.TrackCourseData, fps: int) -> Array[SimTypes.RacerStateData]:
	var racers := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 4, false)
	var fixed := FixedStep.new()
	var sim := SimulationStep.new()
	var pose_buf := FixedStep.PoseBuffer.new()
	var params := SimulationStep.SubStepParams.new()
	params.racers = racers
	params.course = course
	params.physics_config = PhysicsConfig.get_default_config()
	params.auto_pilot = true
	params.race_time = 0.0

	var frame_dt: float = 1.0 / float(fps)
	var total_frames: int = 2 * fps
	for _f in range(total_frames):
		sim.step_fixed(fixed, frame_dt, params, pose_buf)
		params.race_time += frame_dt
	return racers


func _test_deterministic_ai_tick_decimation(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("mixed", null, 6, 449123, 1)

	# 1. Even at 60 Hz physics (sub_dt >= 0.012), divider=3 runs deterministically and reproduces identically after reset_ai_cache().
	var fixed_a := FixedStep.new()
	fixed_a.set_physics_hz(60.0)
	var sim_a := SimulationStep.new()
	var params_a := SimulationStep.SubStepParams.new()
	params_a.racers = StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 8, true, DeterministicRng.new(77))
	params_a.course = course
	params_a.physics_config = PhysicsConfig.get_default_config()
	params_a.auto_pilot = true
	params_a.ai_tick_divider = 3
	for f in range(90):
		sim_a.step_fixed(fixed_a, 1.0 / 60.0, params_a, null)
		params_a.race_time += 1.0 / 60.0
	assert_fn.call(sim_a._ai_tick_counter == 90, "AI tick counter advances strictly once per fixed sub-step (got %d)" % sim_a._ai_tick_counter)

	var fixed_b := FixedStep.new()
	fixed_b.set_physics_hz(60.0)
	var sim_b := SimulationStep.new()
	var params_b := SimulationStep.SubStepParams.new()
	params_b.racers = StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 8, true, DeterministicRng.new(77))
	params_b.course = course
	params_b.physics_config = PhysicsConfig.get_default_config()
	params_b.auto_pilot = true
	params_b.ai_tick_divider = 3
	for f in range(90):
		sim_b.step_fixed(fixed_b, 1.0 / 60.0, params_b, null)
		params_b.race_time += 1.0 / 60.0

	for i in range(params_a.racers.size()):
		var ra := params_a.racers[i] as StartingGrid.GridRacerState
		var rb := params_b.racers[i] as StartingGrid.GridRacerState
		assert_fn.call(absf(ra.s - rb.s) < 1e-6 and absf(ra.lateral - rb.lateral) < 1e-6, "60 Hz AI decimation (divider=3) is deterministic on racer %d" % i)

	# 2. Fixed-step invariance holds when ai_tick_divider = 3 across visual frame rates (30 vs 60 FPS).
	var racers_30 := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 6, false)
	var fixed_30 := FixedStep.new()
	fixed_30.set_physics_hz(60.0)
	var sim_30 := SimulationStep.new()
	var p30 := SimulationStep.SubStepParams.new()
	p30.racers = racers_30
	p30.course = course
	p30.physics_config = PhysicsConfig.get_default_config()
	p30.auto_pilot = true
	p30.ai_tick_divider = 3
	for _f in range(60):
		sim_30.step_fixed(fixed_30, 1.0 / 30.0, p30, null)
		p30.race_time += 1.0 / 30.0

	var racers_60 := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 6, false)
	var fixed_60 := FixedStep.new()
	fixed_60.set_physics_hz(60.0)
	var sim_60 := SimulationStep.new()
	var p60 := SimulationStep.SubStepParams.new()
	p60.racers = racers_60
	p60.course = course
	p60.physics_config = PhysicsConfig.get_default_config()
	p60.auto_pilot = true
	p60.ai_tick_divider = 3
	for _f in range(120):
		sim_60.step_fixed(fixed_60, 1.0 / 60.0, p60, null)
		p60.race_time += 1.0 / 60.0

	for i in range(6):
		assert_fn.call(absf(racers_30[i].s - racers_60[i].s) < 1e-6, "AI decimation divider=3 is 30 vs 60 FPS invariant on racer %d" % i)

	# 3. reset_ai_cache clears tick counter & cache validity cleanly.
	sim_a.reset_ai_cache()
	assert_fn.call(sim_a._ai_tick_counter == 0, "reset_ai_cache resets _ai_tick_counter to 0")
	for k in range(sim_a._ai_cached_valid.size()):
		assert_fn.call(sim_a._ai_cached_valid[k] == 0, "reset_ai_cache clears cached validity slot %d" % k)


func _test_spatial_index_and_buffer_roundtrip(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 8, 90210, 0)
	var base := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 12, false)
	var pack: Array = []
	for i in range(40):
		var src := base[i % base.size()] as StartingGrid.GridRacerState
		var s_val: float = 18.0 + float(i % 20) * 6.5 + (0.5 if i >= 20 else 0.0)
		var smp := TrackGeometry.sample_track_at_s(course, s_val)
		var clone := StartingGrid.GridRacerState.new()
		clone.id = "racer-%d" % i
		clone.spec = src.spec
		clone.s = s_val
		clone.lateral = float((i % 5) - 2) * 0.4
		clone.speed = 14.0 + float(i % 4)
		clone.pos = smp.pos
		clone.vel = smp.tangent
		clone.forward = smp.tangent
		clone.up = smp.normal
		clone.right = smp.right
		clone.respawn_start_pos = smp.pos
		pack.append(clone)

	var idx := SpatialIndex.build_track_spatial_index(pack)
	assert_fn.call(idx.count == 40, "SpatialIndex tracks all 40 racers")
	for k in range(1, idx.count):
		var prev_r := pack[idx.order[k - 1]] as SimTypes.RacerStateData
		var cur_r := pack[idx.order[k]] as SimTypes.RacerStateData
		assert_fn.call(cur_r.s >= prev_r.s, "SpatialIndex order is monotonically ascending by s")

	var buf := SimulationStep.StateBuffer.new()
	SimulationStep.pack_racers_to_buffer_into(pack, buf)
	var unpacked: Array = []
	for i in range(pack.size()):
		unpacked.append(StartingGrid.GridRacerState.new())
	SimulationStep.unpack_racers_from_buffer(unpacked, buf)
	for i in range(pack.size()):
		var orig := pack[i] as StartingGrid.GridRacerState
		var cloned := unpacked[i] as StartingGrid.GridRacerState
		assert_fn.call(absf(cloned.s - orig.s) < 1e-4, "Packed/unpacked s matches for %d" % i)
		assert_fn.call(absf(cloned.speed - orig.speed) < 1e-4, "Packed/unpacked speed matches for %d" % i)

	Collisions.resolve_pack_collisions(pack, PhysicsConfig.get_default_config(), idx)
	for r_base in pack:
		var r := r_base as StartingGrid.GridRacerState
		assert_fn.call(is_finite(r.s) and is_finite(r.lateral) and is_finite(r.speed), "Collision output remains finite")


func _test_config_sanitization_and_gravity(assert_fn: Callable) -> void:
	var sanitized := PhysicsConfig.sanitize_dict({
		"gravity": 999.0,
		"carWeight": -5.0,
		"bounceRestitution": 2.0,
		"rubberBanding": -2.0,
	})
	assert_fn.call(sanitized.gravity == 32.0, "Sanitized gravity clamps to 32.0")
	assert_fn.call(sanitized.car_weight == 0.5, "Sanitized car_weight clamps to 0.5")
	assert_fn.call(sanitized.bounce_restitution == 0.85, "Sanitized bounce_restitution clamps to 0.85")
	assert_fn.call(sanitized.rubber_banding == 0.0, "Sanitized rubber_banding clamps to 0.0")
	assert_fn.call(SceneCatalogLoader.MAX_RAIL_HEIGHT_M == 1.5, "MAX_RAIL_HEIGHT_M is 1.5m")
	assert_fn.call(PhysicsConfig.SIM_GRAVITY > 0.0, "SIM_GRAVITY constant is positive")

	var course := TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0)
	var low_g_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	var high_g_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	low_g_car.s = 12.0
	high_g_car.s = 12.0
	low_g_car.speed = 10.0
	high_g_car.speed = 10.0

	var low_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	low_cfg.gravity = 7.0
	var high_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	high_cfg.gravity = 28.0
	var input := _make_empty_input()

	for i in range(60):
		TrackPhysics.step_racer_physics(low_g_car, course, input, [low_g_car], 1.0 / 60.0, float(i) / 60.0, true, low_cfg)
		TrackPhysics.step_racer_physics(high_g_car, course, input, [high_g_car], 1.0 / 60.0, float(i) / 60.0, true, high_cfg)
	assert_fn.call(high_g_car.speed > low_g_car.speed + 2.0, "Higher gravity pulls cars downhill faster")


func _test_performance_200_ticks_10_cars(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("mixed", null, 6, 104729, 2)
	var racers := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 10, true, DeterministicRng.new(99))
	var sim := SimulationStep.new()
	var params := SimulationStep.SubStepParams.new()
	params.racers = racers
	params.course = course
	params.physics_config = PhysicsConfig.get_default_config()
	params.auto_pilot = true
	params.sub_dt = 1.0 / 120.0
	params.race_time = 0.0

	# Warmup lazy static tables/buffers
	for _w in range(10):
		params.race_time += params.sub_dt
		sim.step_sub_step(params)

	var t0: int = Time.get_ticks_usec()
	for _tick in range(210):
		params.race_time += params.sub_dt
		sim.step_sub_step(params)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	var avg_tick_ms: float = elapsed_ms / 210.0
	print("  [Benchmark] 210 physics ticks x 10 cars: %.2f ms (%.3f ms/tick)" % [elapsed_ms, avg_tick_ms])
	assert_fn.call(elapsed_ms < 500.0 and avg_tick_ms < 2.5, "210 physics ticks with 10 cars completed in %.2f ms / %.3f ms per tick (< 500 ms, < 2.5 ms/tick)" % [elapsed_ms, avg_tick_ms])


func _test_prevent_fall_off_track_and_jump_gap_exception(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0)
	var player := CarPresets.default_player_car()
	var input := _make_empty_input()
	var guard_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	guard_cfg.prevent_fall_off_track = true

	var flat_spot: SimTypes.TrackSampleData = null
	var first_gap: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if flat_spot == null and smp.s > 20.0 and not smp.is_gap and not smp.is_loop and absf(smp.curvature_normal) < 0.03:
			flat_spot = smp
		if first_gap == null and smp.is_gap:
			first_gap = smp
	assert_fn.call(flat_spot != null and first_gap != null, "Course has flat spot and jump gap for barrier tests")
	if flat_spot == null or first_gap == null:
		return

	# (a) On-track extreme lateral hit stays contained (no rail vault)
	var slam_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(slam_car, flat_spot, 16.0, 0.0)
	slam_car.lateral = flat_spot.half_width - 0.37
	slam_car.lateral_vel = 15.0
	TrackPhysics.step_racer_physics(slam_car, course, input, [slam_car], 1.0 / 60.0, 2.0, true, guard_cfg)
	assert_fn.call(not slam_car.airborne and not slam_car.in_ocean, "Extreme lateral hit stays on-track when prevent_fall_off_track=true")
	assert_fn.call(slam_car.lateral_vel < 0.0, "Extreme lateral hit rebounds inward off safety barrier")

	# (b) High airborne car over non-gap track is caught by full-height barrier and settles back on deck
	var air_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	air_car.s = flat_spot.s
	air_car.airborne = true
	air_car.air_time = 0.05
	air_car.pos = flat_spot.pos + flat_spot.normal * 3.5
	air_car.vel = flat_spot.tangent * 12.0 + flat_spot.right * 12.0
	air_car.forward = flat_spot.tangent
	air_car.up = flat_spot.normal
	air_car.right = flat_spot.right
	var settled_back := false
	var fell_to_ocean := false
	for i in range(180):
		TrackPhysics.step_racer_physics(air_car, course, input, [air_car], 1.0 / 60.0, float(i) / 60.0, true, guard_cfg)
		if air_car.in_ocean or air_car.respawning:
			fell_to_ocean = true
			break
		if not air_car.airborne:
			settled_back = true
			break
	assert_fn.call(not fell_to_ocean and settled_back, "High airborne car with strong lateral velocity is caught by safety barrier and settles on track")

	# (c) Car entering a jump gap with strong sideways velocity exits side of gap and falls into ocean
	var gap_side_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(gap_side_car, first_gap, 18.0, 0.2)
	gap_side_car.lateral_vel = 11.0
	var gap_saw_outside := false
	var gap_fell_ocean := false
	for i in range(360):
		TrackPhysics.step_racer_physics(gap_side_car, course, input, [gap_side_car], 1.0 / 60.0, float(i) / 60.0, true, guard_cfg)
		if gap_side_car.outside_barrier:
			gap_saw_outside = true
		if gap_side_car.in_ocean or gap_side_car.just_splashed_ocean:
			gap_fell_ocean = true
			break
	assert_fn.call(gap_saw_outside and gap_fell_ocean, "Car drifting sideways in jump gap sets outside_barrier and falls into ocean")

	# (d) Slow car in jump gap still falls short into ocean when prevent_fall_off_track=true
	var gap_slow_car := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(gap_slow_car, first_gap, 2.0, 0.0)
	var slow_fell_ocean := false
	for i in range(360):
		TrackPhysics.step_racer_physics(gap_slow_car, course, input, [gap_slow_car], 1.0 / 60.0, float(i) / 60.0, true, guard_cfg)
		if gap_slow_car.in_ocean or gap_slow_car.just_splashed_ocean:
			slow_fell_ocean = true
			break
	assert_fn.call(slow_fell_ocean, "Slow car still falls through missing track at jump gap when prevent_fall_off_track=true")


func _test_collision_pose_sync_and_forward_separation(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0)
	var base := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 2, false)
	var a := base[0] as StartingGrid.GridRacerState
	var b := base[1] as StartingGrid.GridRacerState
	var smp_a := TrackGeometry.sample_track_at_s(course, 24.0)
	var smp_b := TrackGeometry.sample_track_at_s(course, 25.0)
	_place_car_at_sample(a, smp_a, 22.0, 0.02)
	_place_car_at_sample(b, smp_b, 22.0, 0.02)
	a.waiting_to_start = false
	b.waiting_to_start = false

	# Forward equal-speed longitudinal overlap: trailing car must not snap backward, and both world poses must sync.
	Collisions.resolve_pack_collisions(
		[a, b], PhysicsConfig.get_default_config(), null, null, null, null, null, null, course
	)
	assert_fn.call(absf(a.s - 24.0) < 1e-4, "Trailing car is not pushed backward on forward pack bump (even at equal speed)")
	assert_fn.call((b.s - a.s) >= 1.449, "Longitudinal separation enforces MIN_LONGITUDINAL gap")
	var expected_b := TrackGeometry.sample_track_at_s(course, b.s)
	var expected_b_pos: Vector3 = expected_b.pos + expected_b.right * b.lateral + expected_b.normal * (0.02 + b.normal_offset)
	assert_fn.call(b.pos.distance_to(expected_b_pos) < 0.05, "Leading car world pos syncs immediately after collision push")
	assert_fn.call(absf(b.total_s - b.s) < 1e-4, "Leading car total_s stays synced after collision push")

	# Low-speed overlap keeps symmetric 50/50 split and still syncs world poses.
	var smp_c := TrackGeometry.sample_track_at_s(course, 30.0)
	var smp_d := TrackGeometry.sample_track_at_s(course, 31.0)
	_place_car_at_sample(a, smp_c, 0.5, 0.02)
	_place_car_at_sample(b, smp_d, 0.5, 0.02)
	Collisions.resolve_pack_collisions(
		[a, b], PhysicsConfig.get_default_config(), null, null, null, null, null, null, course
	)
	assert_fn.call(a.s < 29.9, "Low-speed overlap keeps symmetric backward separation")
	assert_fn.call(b.s > 31.1, "Low-speed overlap keeps symmetric forward separation")
	var expected_a := TrackGeometry.sample_track_at_s(course, a.s)
	var expected_a_pos: Vector3 = expected_a.pos + expected_a.right * a.lateral + expected_a.normal * (0.02 + a.normal_offset)
	assert_fn.call(a.pos.distance_to(expected_a_pos) < 0.05, "Low-speed trailing car world pos syncs immediately")


func _test_worker_thread_pool_physics_parity(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("mixed", null, 6, 442299, 1)
	var player := CarPresets.default_player_car()
	var cfg := PhysicsConfig.get_default_config()

	var racers_seq := StartingGrid.create_starting_grid(course, player, 12, false)
	var racers_par := StartingGrid.create_starting_grid(course, player, 12, false)
	var sim_seq := SimulationStep.new()
	var sim_par := SimulationStep.new()
	sim_seq.parallel_physics_enabled = false
	sim_par.parallel_physics_enabled = true

	var p_seq := SimulationStep.SubStepParams.new()
	p_seq.racers = racers_seq
	p_seq.course = course
	p_seq.physics_config = cfg
	p_seq.auto_pilot = true
	p_seq.sub_dt = 1.0 / 60.0
	p_seq.ai_tick_divider = 2
	p_seq.race_time = 0.0

	var p_par := SimulationStep.SubStepParams.new()
	p_par.racers = racers_par
	p_par.course = course
	p_par.physics_config = cfg
	p_par.auto_pilot = true
	p_par.sub_dt = 1.0 / 60.0
	p_par.ai_tick_divider = 2
	p_par.race_time = 0.0

	for _tick in range(120):
		p_seq.race_time += p_seq.sub_dt
		p_par.race_time += p_par.sub_dt
		sim_seq.step_sub_step(p_seq)
		sim_par.step_sub_step(p_par)

	var max_s_diff: float = 0.0
	var max_lat_diff: float = 0.0
	var max_spd_diff: float = 0.0
	var max_pos_diff: float = 0.0
	var air_mismatch: int = 0
	for i in range(12):
		var a := racers_seq[i] as StartingGrid.GridRacerState
		var b := racers_par[i] as StartingGrid.GridRacerState
		max_s_diff = maxf(max_s_diff, absf(a.s - b.s))
		max_lat_diff = maxf(max_lat_diff, absf(a.lateral - b.lateral))
		max_spd_diff = maxf(max_spd_diff, absf(a.speed - b.speed))
		max_pos_diff = maxf(max_pos_diff, a.pos.distance_to(b.pos))
		if a.airborne != b.airborne:
			air_mismatch += 1

	assert_fn.call(max_s_diff < 1e-4, "WorkerThreadPool parity s diff=%f (< 1e-4)" % max_s_diff)
	assert_fn.call(max_lat_diff < 1e-4, "WorkerThreadPool parity lateral diff=%f (< 1e-4)" % max_lat_diff)
	assert_fn.call(max_spd_diff < 1e-4, "WorkerThreadPool parity speed diff=%f (< 1e-4)" % max_spd_diff)
	assert_fn.call(max_pos_diff < 1e-3, "WorkerThreadPool parity pos diff=%f (< 1e-3)" % max_pos_diff)
	assert_fn.call(air_mismatch == 0, "WorkerThreadPool parity airborne mismatch=%d (== 0)" % air_mismatch)


func _test_chassis_physics_differentiation(assert_fn: Callable) -> void:
	var flat_course := SimTypes.TrackCourseData.new()
	flat_course.id = "chassis-sanity-flat"
	flat_course.total_length = 260.0
	flat_course.track_half_width = 6.0
	flat_course.track_width_meters = 12.0
	flat_course.car_width_meters = TrackGeometry.BASE_CAR_WIDTH_M
	flat_course.rail_height_meters = 0.6
	flat_course.start_gate_s = 12.0
	for k in range(131):
		var smp := SimTypes.TrackSampleData.new()
		smp.s = float(k) * 2.0
		smp.pos = Vector3(0.0, 2.0, smp.s)
		smp.tangent = Vector3(0.0, 0.0, 1.0)
		smp.normal = Vector3(0.0, 1.0, 0.0)
		smp.right = Vector3(-1.0, 0.0, 0.0)
		smp.half_width = 6.0
		flat_course.samples.append(smp)

	var chassis_ids: Array[String] = ["apex-proto", "twin-mill", "monster-truck"]
	var scene := SceneTypes.SceneData.new()
	scene.fleet_id = "custom"
	scene.car_count = chassis_ids.size()
	for i in range(chassis_ids.size()):
		var slot := SceneTypes.CustomFleetSlotData.new()
		slot.name = chassis_ids[i]
		slot.chassis = chassis_ids[i]
		slot.is_driver = (i == 0)
		scene.custom_fleet_slots.append(slot)

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.rubber_banding = 0.0
	cfg.min_car_speed = 0.0
	cfg.rolling_resistance = 0.0
	cfg.air_drag = 1.0
	cfg.side_slide_scale = 0.0
	cfg.edge_avoidance = 0.0
	scene.physics = cfg

	var grid := StartingGrid.build_starting_grid(flat_course, scene, DeterministicRng.new(77))
	assert_fn.call(grid.size() == 3, "Chassis test grid builds 3 racers")

	var by_chassis: Dictionary = {}
	for r_base in grid:
		var r := r_base as StartingGrid.GridRacerState
		by_chassis[r.customization.chassis] = r

	for cid in chassis_ids:
		assert_fn.call(by_chassis.has(cid), "StartingGrid.build_starting_grid includes chassis %s" % cid)
	if by_chassis.size() != 3:
		return

	var cat := SceneCatalogLoader.load_catalog()
	var apex := by_chassis["apex-proto"] as StartingGrid.GridRacerState
	var twin := by_chassis["twin-mill"] as StartingGrid.GridRacerState
	var monster := by_chassis["monster-truck"] as StartingGrid.GridRacerState

	# 1. Verify catalog physics values flow intact into racer.spec
	for cid in chassis_ids:
		var r := by_chassis[cid] as StartingGrid.GridRacerState
		var meta := cat.get_chassis(cid)
		assert_fn.call(meta != null, "Catalog contains chassis %s" % cid)
		if meta == null:
			continue
		assert_fn.call(absf(r.spec.mass - meta.physics.mass) < 1e-6, "%s spec.mass matches catalog (%.3f)" % [cid, r.spec.mass])
		assert_fn.call(absf(r.spec.drag_coeff - maxf(0.0038, meta.physics.drag)) < 1e-6, "%s spec.drag_coeff matches catalog (%.5f)" % [cid, r.spec.drag_coeff])
		assert_fn.call(absf(r.spec.lateral_grip - meta.physics.grip) < 1e-6, "%s spec.lateral_grip matches catalog (%.3f)" % [cid, r.spec.lateral_grip])

	# 2. Verify distinct effective mass, drag, and lateral grip values across all three
	var apex_eff_mass: float = apex.spec.mass * cfg.car_weight
	var twin_eff_mass: float = twin.spec.mass * cfg.car_weight
	var monster_eff_mass: float = monster.spec.mass * cfg.car_weight
	assert_fn.call(
		apex_eff_mass < twin_eff_mass and twin_eff_mass < monster_eff_mass,
		"Effective mass differentiates apex-proto (%.3f) < twin-mill (%.3f) < monster-truck (%.3f)" % [apex_eff_mass, twin_eff_mass, monster_eff_mass]
	)
	assert_fn.call(
		apex.spec.drag_coeff < monster.spec.drag_coeff and monster.spec.drag_coeff < twin.spec.drag_coeff,
		"Drag differentiates apex-proto (%.5f) < monster-truck (%.5f) < twin-mill (%.5f)" % [apex.spec.drag_coeff, monster.spec.drag_coeff, twin.spec.drag_coeff]
	)
	assert_fn.call(
		twin.spec.lateral_grip < apex.spec.lateral_grip and apex.spec.lateral_grip < monster.spec.lateral_grip,
		"Lateral grip differentiates twin-mill (%.3f) < apex-proto (%.3f) < monster-truck (%.3f)" % [twin.spec.lateral_grip, apex.spec.lateral_grip, monster.spec.lateral_grip]
	)

	# 3. Verify TrackPhysics actually consumes mass/drag/grip for distinct motion outcomes
	var start_smp := TrackGeometry.sample_track_at_s(flat_course, 20.0)
	var coast_inp := SimTypes.ControlInputData.new()
	coast_inp.drive_mode = "expert"
	var steer_inp := SimTypes.ControlInputData.new()
	steer_inp.drive_mode = "expert"
	steer_inp.steer = 0.65

	for r in [apex, twin, monster]:
		r.waiting_to_start = false
		_place_car_at_sample(r, start_smp, 26.0, 0.0)

	for step in range(90):
		var t: float = float(step) / 60.0
		TrackPhysics.step_racer_physics(apex, flat_course, coast_inp, [apex], 1.0 / 60.0, t, true, cfg)
		TrackPhysics.step_racer_physics(twin, flat_course, coast_inp, [twin], 1.0 / 60.0, t, true, cfg)
		TrackPhysics.step_racer_physics(monster, flat_course, coast_inp, [monster], 1.0 / 60.0, t, true, cfg)

	# Drag / eff_mass order: monster-truck (0.00559) < apex-proto (0.00596) < twin-mill (0.00607)
	assert_fn.call(
		monster.speed > apex.speed + 0.05 and apex.speed > twin.speed + 0.01,
		"TrackPhysics aero drag/mass yields distinct coast speeds (monster=%.3f > apex=%.3f > twin=%.3f)" % [monster.speed, apex.speed, twin.speed]
	)

	for r in [apex, twin, monster]:
		_place_car_at_sample(r, start_smp, 22.0, 0.0)

	for step in range(20):
		var t: float = float(step) / 60.0
		TrackPhysics.step_racer_physics(apex, flat_course, steer_inp, [apex], 1.0 / 60.0, t, true, cfg)
		TrackPhysics.step_racer_physics(twin, flat_course, steer_inp, [twin], 1.0 / 60.0, t, true, cfg)
		TrackPhysics.step_racer_physics(monster, flat_course, steer_inp, [monster], 1.0 / 60.0, t, true, cfg)

	assert_fn.call(
		monster.lateral > apex.lateral + 0.01 and apex.lateral > twin.lateral + 0.01,
		"TrackPhysics lateral grip yields distinct cornering response (monster=%.4f > apex=%.4f > twin=%.4f)" % [monster.lateral, apex.lateral, twin.lateral]
	)


func _test_booster_gate_physics(assert_fn: Callable) -> void:
	var course := SimTypes.TrackCourseData.new()
	course.total_length = 80.0
	course.track_half_width = 3.5
	course.track_width_meters = 7.0
	for k in range(41):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		course.samples.append(ss)

	var bh := SimTypes.TrackHazardData.new()
	bh.kind = BoosterGateHazard.KIND
	bh.side = 1
	bh.s_start = 20.0
	bh.s_end = 25.2
	bh.lat_left = 1.9
	bh.lat_right = 3.45
	bh.severity = 0.85
	course.hazards.append(bh)

	var racer := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	racer.waiting_to_start = false
	_place_car_at_sample(racer, course.samples[11], 20.0, 0.0)
	racer.lateral = 2.65
	var cfg := PhysicsConfig.sanitize_existing(PhysicsConfig.clone_config(PhysicsConfig.get_default_config()))
	var inp := _make_empty_input()

	var before_spd: float = racer.speed
	TrackPhysics.step_racer_physics(racer, course, inp, [racer], 1.0 / 60.0, 0.0, true, cfg)
	assert_fn.call(racer.speed > before_spd + 5.0, "Booster gate grants forward speed impulse (before=%.2f after=%.2f)" % [before_spd, racer.speed])
	assert_fn.call(racer.booster_cooldown > 0.5, "Booster gate sets cooldown > 0.5s (got %.3f)" % racer.booster_cooldown)
	assert_fn.call(racer.booster_fx_timer > 0.5, "Booster gate sets fx timer > 0.5s (got %.3f)" % racer.booster_fx_timer)
	assert_fn.call(racer.just_boosted > 0.5, "Booster gate sets just_boosted > 0.5 (got %.3f)" % racer.just_boosted)

	TrackPhysics.step_racer_physics(racer, course, inp, [racer], 1.0 / 60.0, 1.0 / 60.0, true, cfg)
	assert_fn.call(racer.just_boosted == 0.0, "Booster gate cooldown prevents double-firing on next substep")


func _test_oil_slick_physics(assert_fn: Callable) -> void:
	var course := SimTypes.TrackCourseData.new()
	course.total_length = 80.0
	course.track_half_width = 3.5
	course.track_width_meters = 7.0
	for k in range(41):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		course.samples.append(ss)

	var oh := SimTypes.TrackHazardData.new()
	oh.kind = OilSlickHazard.KIND
	oh.side = 0
	oh.s_start = 20.0
	oh.s_end = 26.0
	oh.lat_left = -1.2
	oh.lat_right = 1.2
	oh.severity = 0.85
	oh.edge_seed = 19
	course.hazards.append(oh)

	var racer := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	racer.waiting_to_start = false
	_place_car_at_sample(racer, course.samples[11], 22.0, 0.0)
	racer.lateral = 0.0
	var cfg := PhysicsConfig.sanitize_existing(PhysicsConfig.clone_config(PhysicsConfig.get_default_config()))
	var inp := _make_empty_input()

	TrackPhysics.step_racer_physics(racer, course, inp, [racer], 1.0 / 60.0, 0.0, true, cfg)
	assert_fn.call(racer.slick_timer > 0.5, "Oil slick sets slick_timer > 0.5s (got %.3f)" % racer.slick_timer)
	assert_fn.call(racer.slick_cooldown > 1.0, "Oil slick sets slick_cooldown > 1.0s (got %.3f)" % racer.slick_cooldown)
	assert_fn.call(racer.just_oil_slipped > 0.5, "Oil slick sets just_oil_slipped > 0.5 (got %.3f)" % racer.just_oil_slipped)
	assert_fn.call(absf(racer.yaw_vel) > 1.0 and absf(racer.lateral_vel) > 1.0, "Oil slick imparts non-zero yaw and lateral kick")
	assert_fn.call(not racer.airborne and racer.speed > 10.0, "Oil slick is non-lethal (stays grounded & moving)")

	TrackPhysics.step_racer_physics(racer, course, inp, [racer], 1.0 / 60.0, 1.0 / 60.0, true, cfg)
	assert_fn.call(racer.just_oil_slipped == 0.0, "Oil slick cooldown prevents double-firing on next substep")

	# Compare lateral damping: car with slick_timer drifts further laterally than dry car.
	var dry := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	var slick := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	dry.waiting_to_start = false
	slick.waiting_to_start = false
	_place_car_at_sample(dry, course.samples[2], 22.0, 0.0)
	_place_car_at_sample(slick, course.samples[2], 22.0, 0.0)
	dry.lateral_vel = 4.5
	slick.lateral_vel = 4.5
	slick.slick_timer = 1.2
	for st in range(15):
		TrackPhysics.step_racer_physics(dry, course, inp, [dry], 1.0 / 60.0, float(st) / 60.0, true, cfg)
		TrackPhysics.step_racer_physics(slick, course, inp, [slick], 1.0 / 60.0, float(st) / 60.0, true, cfg)
	assert_fn.call(slick.lateral > dry.lateral + 0.05, "Oil slick lowers lateral grip so car drifts further (slick=%.3f dry=%.3f)" % [slick.lateral, dry.lateral])


func _test_sweeper_gate_physics(assert_fn: Callable) -> void:
	var course := SimTypes.TrackCourseData.new()
	course.total_length = 80.0
	course.track_half_width = 3.5
	course.track_width_meters = 7.0
	for k in range(41):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		course.samples.append(ss)

	var sh := SimTypes.TrackHazardData.new()
	sh.kind = SweeperGateHazard.KIND
	sh.side = 0
	sh.s_start = 20.0
	sh.s_end = 22.0
	sh.lat_left = -3.38
	sh.lat_right = 3.38
	sh.severity = 0.6
	sh.phase = 0.0
	course.hazards.append(sh)

	var cfg := PhysicsConfig.sanitize_existing(PhysicsConfig.clone_config(PhysicsConfig.get_default_config()))
	var inp := _make_empty_input()

	var fr: float = SweeperGateHazard.get_freq(sh)
	var t_right: float = (PI * 0.5) / fr
	var t_left: float = (PI * 1.5) / fr
	var arm_right_c: float = SweeperGateHazard.get_center_lat_at(sh, t_right)

	var hit_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	hit_car.waiting_to_start = false
	_place_car_at_sample(hit_car, course.samples[10], 22.0, 0.0)
	hit_car.lateral = arm_right_c
	TrackPhysics.step_racer_physics(hit_car, course, inp, [hit_car], 1.0 / 60.0, t_right, true, cfg)
	assert_fn.call(hit_car.just_sweeper_hit > 0.5 and hit_car.sweeper_hit_fx > 0.5, "Sweeper arm collision triggers hit & latched FX")
	assert_fn.call(absf(hit_car.lateral_vel) > 3.0 and absf(hit_car.yaw_vel) > 3.0, "Sweeper arm delivers kinetic lateral punt and yaw kick")
	assert_fn.call(hit_car.spin_out_timer > 0.2 and hit_car.speed >= 10.0, "Sweeper hit causes recoverable spinout, never a dead stop")

	TrackPhysics.step_racer_physics(hit_car, course, inp, [hit_car], 1.0 / 60.0, t_right + 1.0 / 60.0, true, cfg)
	assert_fn.call(hit_car.just_sweeper_hit == 0.0, "Sweeper cooldown prevents double-firing on next substep")

	var miss_car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	miss_car.waiting_to_start = false
	_place_car_at_sample(miss_car, course.samples[10], 22.0, 0.0)
	miss_car.lateral = arm_right_c
	TrackPhysics.step_racer_physics(miss_car, course, inp, [miss_car], 1.0 / 60.0, t_left, true, cfg)
	assert_fn.call(miss_car.just_sweeper_hit == 0.0, "Car passes untouched when sweeper arm has moved to opposite side")


func _test_free_physics_hill_climb(assert_fn: Callable) -> void:
	var course := SimTypes.TrackCourseData.new()
	course.total_length = 140.0
	course.track_half_width = 3.5
	course.track_width_meters = 7.0
	var climb_t := Vector3(0.0, 0.5, 0.8660254)
	var climb_n := Vector3(0.0, 0.8660254, -0.5)
	var cur_pos := Vector3(0.0, 6.0, 0.0)
	for k in range(71):
		var s: float = float(k) * 2.0
		var ss := SimTypes.TrackSampleData.new()
		ss.s = s
		if s <= 24.0:
			ss.pos = Vector3(0.0, 6.0, s)
			ss.tangent = Vector3(0.0, 0.0, 1.0)
			ss.normal = Vector3(0.0, 1.0, 0.0)
			cur_pos = ss.pos
		else:
			cur_pos += climb_t * 2.0
			ss.pos = cur_pos
			ss.tangent = climb_t
			ss.normal = climb_n
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		course.samples.append(ss)

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.gravity = 17.0
	cfg.rubber_banding = 0.0
	cfg.min_car_speed = 0.0
	cfg.car_weight = 0.95
	cfg.downforce = 0.35
	cfg.rolling_resistance = 1.0
	cfg.air_drag = 1.0
	cfg = PhysicsConfig.sanitize_existing(cfg)

	var racer := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	racer.waiting_to_start = false
	var start_smp := TrackGeometry.sample_track_at_s(course, 26.0)
	_place_car_at_sample(racer, start_smp, 18.0, 0.0)

	var inp := _make_empty_input()
	inp.drive_mode = "auto"
	var min_speed_seen: float = racer.speed
	var any_rb_active: bool = false
	for step in range(240):
		TrackPhysics.step_racer_physics(racer, course, inp, [racer], 1.0 / 60.0, float(step) / 60.0, true, cfg)
		min_speed_seen = minf(min_speed_seen, racer.speed)
		if racer.rubber_band_active:
			any_rb_active = true

	assert_fn.call(min_speed_seen >= 7.0, "Free physics car climbs 30-deg uphill without stalling (min_speed=%.2f)" % min_speed_seen)
	assert_fn.call(racer.stall_timer < 0.25, "Free physics hill climb does not trigger stall recovery (stall_timer=%.3f)" % racer.stall_timer)
	assert_fn.call(racer.s > 70.0, "Free physics car progresses steadily up 30-deg hill (s=%.1f)" % racer.s)
	assert_fn.call(not any_rb_active, "Free physics engine drive does not activate rubber_band_active")


func _test_pack_catch_up_and_rail_scrub_recovery(assert_fn: Callable) -> void:
	var straight := SimTypes.TrackCourseData.new()
	straight.total_length = 400.0
	straight.track_half_width = 3.5
	straight.track_width_meters = 7.0
	straight.car_width_meters = TrackGeometry.BASE_CAR_WIDTH_M
	straight.rail_height_meters = 0.36
	for k in range(201):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		straight.samples.append(ss)

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.rubber_banding = 0.9
	cfg.min_car_speed = 12.5
	cfg.prevent_fall_off_track = true
	cfg = PhysicsConfig.sanitize_existing(cfg)

	var race_rule := BuiltinRuleSets.RaceRuleSet.new()

	# (1) packCatchUp == false purity
	var racers_off := StartingGrid.create_starting_grid(straight, CarPresets.default_player_car(), 2, false)
	var lead_off := racers_off[0] as StartingGrid.GridRacerState
	var trail_off := racers_off[1] as StartingGrid.GridRacerState
	lead_off.is_player = false
	trail_off.is_player = true
	lead_off.waiting_to_start = false
	trail_off.waiting_to_start = false
	_place_car_at_sample(lead_off, TrackGeometry.sample_track_at_s(straight, 65.0), 20.0, 0.0)
	_place_car_at_sample(trail_off, TrackGeometry.sample_track_at_s(straight, 30.0), 18.0, 0.0)

	var manual_off := SimTypes.ControlInputData.new()
	manual_off.drive_mode = "expert"
	manual_off.throttle = 1.0
	manual_off.steer = 0.0

	var sim_off := SimulationStep.new()
	var params_off := SimulationStep.SubStepParams.new()
	params_off.sub_dt = 1.0 / 60.0
	params_off.racers = racers_off
	params_off.course = straight
	params_off.physics_config = cfg
	params_off.auto_pilot = false
	params_off.drive_mode = "expert"
	params_off.manual_drive = manual_off
	params_off.pack_catch_up = false
	params_off.rule_set = race_rule
	params_off.rule_config = {"packCatchUp": false}

	var rb_activated_when_disabled := false
	for tick in range(90):
		params_off.race_time = float(tick + 1) / 60.0
		sim_off.step_sub_step(params_off)
		if trail_off.rubber_band_active:
			rb_activated_when_disabled = true
	assert_fn.call(
		not rb_activated_when_disabled,
		"packCatchUp=false keeps rubber_band_active=false on every tick above min_car_speed"
	)

	# (2) packCatchUp == true post-hazard regroup
	var racers_on := StartingGrid.create_starting_grid(straight, CarPresets.default_player_car(), 2, false)
	var lead_on := racers_on[0] as StartingGrid.GridRacerState
	var trail_on := racers_on[1] as StartingGrid.GridRacerState
	lead_on.waiting_to_start = false
	trail_on.waiting_to_start = false
	_place_car_at_sample(lead_on, TrackGeometry.sample_track_at_s(straight, 60.0), 22.0, 0.0)
	_place_car_at_sample(trail_on, TrackGeometry.sample_track_at_s(straight, 32.0), 13.0, 0.0)
	trail_on.hazard_recovery_timer = 1.85

	var init_gap: float = lead_on.s - trail_on.s
	var sim_on := SimulationStep.new()
	var params_on := SimulationStep.SubStepParams.new()
	params_on.sub_dt = 1.0 / 60.0
	params_on.racers = racers_on
	params_on.course = straight
	params_on.physics_config = cfg
	params_on.auto_pilot = true
	params_on.pack_catch_up = true
	params_on.rule_set = race_rule
	params_on.rule_config = {"packCatchUp": true}

	var saw_rb_active := false
	var max_step_disp: float = 0.0
	var prev_trail_pos: Vector3 = trail_on.pos
	for tick in range(240):
		params_on.race_time = float(tick + 1) / 60.0
		sim_on.step_sub_step(params_on)
		if trail_on.rubber_band_active:
			saw_rb_active = true
		var step_disp: float = trail_on.pos.distance_to(prev_trail_pos)
		if step_disp > max_step_disp:
			max_step_disp = step_disp
		prev_trail_pos = trail_on.pos

	var gap_closed: float = init_gap - (lead_on.s - trail_on.s)
	assert_fn.call(saw_rb_active, "packCatchUp=true activates rubber_band_active for trailing car")
	assert_fn.call(
		gap_closed >= 8.0,
		"packCatchUp=true shrinks 28m post-hazard gap by >= 8.0m in 4s (closed=%.2fm)" % gap_closed
	)
	assert_fn.call(
		max_step_disp < 2.5,
		"packCatchUp=true regroups smoothly without teleporting (max_step_disp=%.3fm)" % max_step_disp
	)

	# (3) Sustained left & right rail-scrub recovery
	var ref_smp := TrackGeometry.sample_track_at_s(straight, 30.0)
	var car_scale: float = TrackGeometry.car_scale_for_width(straight.car_width_meters)
	var rail_geo := TrackGeometry.TrackRailGeometry.new()
	rail_geo.car_roof_h = TrackGeometry.BASE_CAR_HEIGHT_M * car_scale
	var lat_bounds: Vector2 = TrackGeometry.compute_lateral_bounds_into(
		ref_smp, straight.rail_height_meters, 0.36 * car_scale, rail_geo
	)
	var min_lat_left: float = lat_bounds.x
	var max_lat_right: float = lat_bounds.y

	var rail_racers := StartingGrid.create_starting_grid(straight, CarPresets.default_player_car(), 2, false)
	var right_car := rail_racers[0] as StartingGrid.GridRacerState
	var left_car := rail_racers[1] as StartingGrid.GridRacerState
	right_car.waiting_to_start = false
	left_car.waiting_to_start = false
	_place_car_at_sample(right_car, ref_smp, 20.0, 0.0)
	_place_car_at_sample(left_car, ref_smp, 20.0, 0.0)
	right_car.lateral = max_lat_right
	right_car.lateral_vel = 3.5
	left_car.lateral = min_lat_left
	left_car.lateral_vel = -3.5

	# Push both racers into sustained rail scrub (0.45s outward steer) so wall_scrub_timer >= 0.12,
	# then release to neutral input (steer = 0.0, drive_mode = "auto") for 180 ticks (3.0s at 60Hz).
	var push_right_inp := _make_empty_input()
	push_right_inp.steer = 0.55
	push_right_inp.drive_mode = "auto"
	var push_left_inp := _make_empty_input()
	push_left_inp.steer = -0.55
	push_left_inp.drive_mode = "auto"

	for tick in range(27):
		var t: float = float(tick) / 60.0
		TrackPhysics.step_racer_physics(right_car, straight, push_right_inp, [right_car], 1.0 / 60.0, t, true, cfg)
		TrackPhysics.step_racer_physics(left_car, straight, push_left_inp, [left_car], 1.0 / 60.0, t, true, cfg)

	assert_fn.call(
		right_car.wall_scrub_timer >= 0.12 and left_car.wall_scrub_timer >= 0.12,
		"Sustained outward push enters rail-scrub state (R=%.3f, L=%.3f)" % [right_car.wall_scrub_timer, left_car.wall_scrub_timer]
	)

	var neutral_inp := _make_empty_input()
	neutral_inp.steer = 0.0
	neutral_inp.drive_mode = "auto"

	for tick in range(180):
		var t: float = float(tick + 27) / 60.0
		TrackPhysics.step_racer_physics(right_car, straight, neutral_inp, [right_car], 1.0 / 60.0, t, true, cfg)
		TrackPhysics.step_racer_physics(left_car, straight, neutral_inp, [left_car], 1.0 / 60.0, t, true, cfg)

	for label_car in [["right", right_car], ["left", left_car]]:
		var side_name: String = label_car[0]
		var r := label_car[1] as StartingGrid.GridRacerState
		assert_fn.call(
			absf(r.lateral) < max_lat_right - 0.25,
			"%s rail-scrub racer recovers inward off rail (lat=%.3f, max=%.3f)" % [side_name, r.lateral, max_lat_right]
		)
		assert_fn.call(
			r.speed > 10.0 and r.stall_timer < 0.5,
			"%s rail-scrub racer maintains speed without stalling (speed=%.2f, stall=%.3f)" % [side_name, r.speed, r.stall_timer]
		)
		assert_fn.call(
			not r.in_ocean and not r.airborne and r.pos.is_finite(),
			"%s rail-scrub racer stays grounded on deck with finite pos" % side_name
		)


func _test_water_flow_glide_and_trough_centering(assert_fn: Callable) -> void:
	var bp := BackyardBlueprint.create()
	var free_cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	free_cfg.min_car_speed = 0.0
	free_cfg.rubber_banding = 0.0
	free_cfg.prevent_fall_off_track = true

	# 1. Verify curved-trough self-centering pulls an off-center car smoothly back toward center.
	var center_course := TrackRouter.build_routed_course(
		bp, "slide-run", 2.8, 773101, "water-center-test", "", "", "", null, 0, 0, PackedStringArray(), "water-chute", 0.55, 0.72, 60.0, 120.0, "downhill", "water-splash"
	)
	assert_fn.call(center_course.track_type_id == "water-chute", "Routed water-chute course preserves track_type_id")
	var mid_smp := TrackGeometry.sample_track_at_s(center_course, 18.0)
	var center_car := StartingGrid.create_starting_grid(center_course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	_place_car_at_sample(center_car, mid_smp, 12.0, 0.02)
	var start_off: float = minf(0.55, mid_smp.half_width - 0.42)
	center_car.lateral = mid_smp.width_offset + start_off
	var inp := _make_empty_input()
	inp.drive_mode = "expert"
	inp.throttle = 0.0
	inp.steer = 0.0
	for step in range(45):
		TrackPhysics.step_racer_physics(center_car, center_course, inp, [center_car], 1.0 / 60.0, float(step) / 60.0, true, free_cfg)
	var after_smp := TrackGeometry.sample_track_at_s(center_course, center_car.s)
	var end_off: float = absf(center_car.lateral - after_smp.width_offset)
	assert_fn.call(
		end_off < start_off * 0.65,
		"Water-flow half-pipe cradles off-center car back toward center (start=%.3f end=%.3f)" % [start_off, end_off]
	)
	assert_fn.call(
		center_car.speed > 13.5,
		"Water-flow carries car smoothly downhill even with throttle=0 & min_car_speed=0 (speed=%.2f)" % center_car.speed
	)

	# 2. Verify micro..giant car sizes on single (1.4m) water-chute reach finish cleanly without stalling, NaN, or rim clipping.
	var car_widths: Array[float] = [0.48, 0.72, 1.15, 1.55]
	var size_labels: Array[String] = ["micro", "classic", "big", "giant"]
	for ci in range(car_widths.size()):
		var cw: float = car_widths[ci]
		var label: String = size_labels[ci]
		var course := TrackRouter.build_routed_course(
			bp, "slide-run", 1.4, 773101 + ci, "water-size-%s" % label, "", "", "", null, 0, 0, PackedStringArray(), "water-chute", 0.55, cw, 60.0, 120.0, "downhill", "water-splash"
		)
		assert_fn.call(
			course.track_width_meters >= maxf(1.4, cw * TrackGeometry.HALF_PIPE_MIN_WIDTH_FACTOR) - 1e-4,
			"Single water-chute enforces 2.1x inner clamp for %s car (width=%.2f, cw=%.2f)" % [label, course.track_width_meters, cw]
		)
		var racer := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
		racer.s = 1.5
		racer.speed = 0.0
		var s0 := TrackGeometry.sample_track_at_s(course, racer.s)
		_place_car_at_sample(racer, s0, 0.0, 0.02)
		var all_finite := true
		var clipped_rim := false
		var reached_end := false
		var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
		var body_hw: float = 0.36 * car_scale
		for step in range(60 * 14):
			TrackPhysics.step_racer_physics(racer, course, inp, [racer], 1.0 / 60.0, float(step) / 60.0, true, free_cfg)
			if not racer.pos.is_finite() or not is_finite(racer.speed) or not is_finite(racer.lateral):
				all_finite = false
				break
			if racer.crossed_finale or racer.s >= course.total_length - 0.5:
				reached_end = true
				break
			var cur_smp := TrackGeometry.sample_track_at_s(course, racer.s)
			if absf(racer.lateral - cur_smp.width_offset) + body_hw > cur_smp.half_width + 0.12:
				clipped_rim = true
		assert_fn.call(all_finite, "%s car keeps finite pose on single water-chute" % label)
		assert_fn.call(not clipped_rim, "%s car stays cleanly inside curved half-pipe rims on single water-chute" % label)
		assert_fn.call(reached_end, "%s car glides continuously to chute exit without stalling (s=%.1f / %.1f)" % [label, racer.s, course.total_length])

