class_name TestCamera extends RefCounted
## Headless unit tests for F5: LocationCameraHints scaling & bounds clamping,
## finish camera cue blending, and CameraOcclusionProber ray-vs-obstacle fading.


func run_tests(assert_fn: Callable) -> void:
	_test_location_camera_hints_scaling_and_bounds(assert_fn)
	_test_finish_camera_cue_blending(assert_fn)
	_test_camera_occlusion_prober(assert_fn)
	_test_exclude_finished_racers_all_camera_modes(assert_fn)
	_test_mixed_auto_director_features_and_hysteresis(assert_fn)
	_test_camera_focus_modes_and_exclusions(assert_fn)
	_test_opaque_track_occlusion_lift(assert_fn)
	_test_chase_camera_kinetics(assert_fn)
	_test_pack_cluster_focus_and_pacing_lanes(assert_fn)
	_test_backyard_four_beat_showcase_and_shots(assert_fn)
	_test_broadcast_chase_pack_tail_and_framing(assert_fn)
	_test_diorama_camera_enclosed_and_open(assert_fn)
	_test_course_camera_network_and_broadcast_director(assert_fn)


func _make_camera_ctx(
	course: SimTypes.TrackCourseData,
	racers: Array,
	mode: String,
	hints: LocationBlueprint.LocationCameraHints = null
) -> CameraTypes.CameraFrameContext:
	var ctx := CameraTypes.CameraFrameContext.new()
	ctx.director = CameraDirector.new()
	ctx.phase = "playing"
	ctx.camera_mode = mode
	ctx.course = course
	ctx.racers = racers
	ctx.sorted_now = racers
	ctx.focus_car = racers[0]
	ctx.aspect = 16.0 / 9.0
	ctx.dt = 1.0 / 60.0
	ctx.location_hints = hints
	return ctx


func _test_location_camera_hints_scaling_and_bounds(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("speedway", "random", 104729, 1, 2, null)
	var preset := SceneLoader.get_default_factory_scene()
	preset.car_count = 2
	var rng := DeterministicRng.new(104729)
	var racers := StartingGrid.build_starting_grid(course, preset, rng, null, 2)
	var car0 := racers[0] as StartingGrid.GridRacerState
	car0.s = 40.0
	var smp := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(course, car0.s, smp)
	car0.pos = smp.pos

	# Default (open) vs compact enclosed hints
	var modes_default := CameraModes.new()
	var ctx_default := _make_camera_ctx(course, racers, "tv", null)
	var pose_default := modes_default.update_camera(ctx_default)

	var compact_hints := LocationBlueprint.LocationCameraHints.new()
	compact_hints.distance_scale = 0.6
	compact_hints.height_scale = 0.65
	compact_hints.fov_offset_deg = 4.0
	compact_hints.min_cam_y = smp.pos.y + 1.5
	compact_hints.max_cam_y = smp.pos.y + 4.0
	compact_hints.allow_outside_bounds = false
	compact_hints.camera_bounds_aabb = AABB(
		smp.pos - Vector3(4.5, 2.0, 4.5),
		Vector3(9.0, 8.0, 9.0)
	)

	var modes_compact := CameraModes.new()
	var ctx_compact := _make_camera_ctx(course, racers, "tv", compact_hints)
	var pose_compact := modes_compact.update_camera(ctx_compact)

	assert_fn.call(pose_compact.is_valid(), "Compact location camera pose is valid")
	assert_fn.call(
		pose_compact.position.distance_to(car0.pos) < pose_default.position.distance_to(car0.pos),
		"LocationCameraHints distance_scale pulls TV camera closer in enclosed locations"
	)
	assert_fn.call(
		pose_compact.position.y >= compact_hints.min_cam_y - 0.001
		and pose_compact.position.y <= compact_hints.max_cam_y + 0.001,
		"LocationCameraHints clamps camera Y into [min_cam_y, max_cam_y]"
	)
	var b_lo := compact_hints.camera_bounds_aabb.position
	var b_hi := b_lo + compact_hints.camera_bounds_aabb.size
	assert_fn.call(
		pose_compact.position.x >= b_lo.x - 0.001 and pose_compact.position.x <= b_hi.x + 0.001
		and pose_compact.position.z >= b_lo.z - 0.001 and pose_compact.position.z <= b_hi.z + 0.001,
		"LocationCameraHints clamps camera XZ inside camera_bounds_aabb when allow_outside_bounds=false"
	)
	assert_fn.call(
		pose_compact.fov > pose_default.fov + 1.0,
		"LocationCameraHints applies fov_offset_deg"
	)


func _test_finish_camera_cue_blending(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("speedway", "random", 104729, 1, 2, null)
	var preset := SceneLoader.get_default_factory_scene()
	preset.car_count = 1
	var rng := DeterministicRng.new(104729)
	var racers := StartingGrid.build_starting_grid(course, preset, rng, null, 1)

	var modes := CameraModes.new()
	var ctx := _make_camera_ctx(course, racers, "tv", null)
	var initial_pose := modes.update_camera(ctx)
	var cue_pos := initial_pose.position + Vector3(12.0, 4.0, -8.0)
	var cue_look := initial_pose.look_at + Vector3(2.0, 0.5, 1.0)

	ctx.finale_camera_cue_active = true
	ctx.finale_camera_pos = cue_pos
	ctx.finale_camera_look = cue_look
	ctx.finale_camera_fov = 38.0

	var pose := CameraTypes.CameraPose.new()
	for _i in range(90):
		modes.update_camera(ctx, pose)
		assert_fn.call(pose.is_valid(), "Finish camera cue pose remains valid during blend")

	assert_fn.call(
		pose.position.distance_to(cue_pos) < 1.2,
		"Finish camera cue smoothly converges toward cue position (dist=%.2f)" % pose.position.distance_to(cue_pos)
	)
	assert_fn.call(
		absf(pose.fov - 38.0) < 1.5,
		"Finish camera cue converges toward cue FOV (got %.2f)" % pose.fov
	)


func _test_camera_occlusion_prober(assert_fn: Callable) -> void:
	var bp := LocationBlueprint.LocationSpatialBlueprint.new()
	bp.obstacles = [
		LocationBlueprint.ObstacleVolume.make_aabb("wall-a", Vector3(0.0, 5.0, 0.0), Vector3(1.0, 5.0, 4.0), true, true),
		LocationBlueprint.ObstacleVolume.make_cylinder("pillar-b", Vector3(0.0, 5.0, 14.0), 1.5, 5.0, true, true),
	]

	var prober := CameraOcclusionProber.new()
	var mat_wall := ShaderMaterial.new()
	var mat_pillar := ShaderMaterial.new()
	prober.register_blueprint(bp, {"wall-a": mat_wall, "pillar-b": mat_pillar})
	assert_fn.call(prober.get_tracked_count() == 2, "CameraOcclusionProber registers all camera-blocking obstacles")

	# Ray crosses wall-a (from x=-10 to x=+10 at z=0), misses pillar-b (at z=14)
	for _i in range(30):
		prober.update_occlusion(Vector3(-10.0, 5.0, 0.0), Vector3(10.0, 5.0, 0.0), 1.0 / 60.0)

	assert_fn.call(prober.is_prop_occluded("wall-a"), "CameraOcclusionProber detects ray-vs-AABB occluder")
	assert_fn.call(not prober.is_prop_occluded("pillar-b"), "CameraOcclusionProber ignores non-occluding cylinder")
	assert_fn.call(
		prober.get_prop_fade("wall-a") < 0.35,
		"Occluded AABB fades smoothly down toward MIN_OCCLUDED_FADE (got %.3f)" % prober.get_prop_fade("wall-a")
	)
	assert_fn.call(
		absf(prober.get_prop_fade("pillar-b") - 1.0) < 0.001,
		"Non-occluded pillar stays at full opacity"
	)

	# Now move sightline to cross pillar-b (z=14) and clear wall-a
	for _i in range(45):
		prober.update_occlusion(Vector3(-10.0, 5.0, 14.0), Vector3(10.0, 5.0, 14.0), 1.0 / 60.0)

	assert_fn.call(not prober.is_prop_occluded("wall-a"), "Previously occluded wall clears when sightline moves")
	assert_fn.call(prober.is_prop_occluded("pillar-b"), "CameraOcclusionProber detects ray-vs-cylinder occluder")
	assert_fn.call(
		prober.get_prop_fade("wall-a") > 0.9,
		"Cleared wall fades back up toward 1.0 (got %.3f)" % prober.get_prop_fade("wall-a")
	)
	assert_fn.call(
		prober.get_prop_fade("pillar-b") < 0.35,
		"Occluded cylinder fades smoothly down (got %.3f)" % prober.get_prop_fade("pillar-b")
	)

	# Multi-target probing: room center clear (z=-10) while a car target is behind wall-a (z=0)
	var shared_bp := LocationBlueprint.LocationSpatialBlueprint.new()
	shared_bp.obstacles = [
		LocationBlueprint.ObstacleVolume.make_aabb("bed-mattress", Vector3(0.0, 8.0, 0.0), Vector3(4.0, 1.5, 4.0), true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("bed-headboard", Vector3(-4.0, 4.0, 0.0), Vector3(1.0, 4.0, 4.0), true, true),
	]
	var shared_prober := CameraOcclusionProber.new()
	var shared_mat := ShaderMaterial.new()
	shared_prober.register_blueprint(shared_bp, {"bed-mattress": shared_mat, "bed-headboard": shared_mat})
	var targets := PackedVector3Array([Vector3(10.0, 2.0, -14.0), Vector3(-10.0, 3.0, 0.0)])
	for _i in range(30):
		shared_prober.update_occlusion_multi(Vector3(10.0, 10.0, 0.0), targets, 1.0 / 60.0)
	assert_fn.call(
		shared_prober.get_prop_fade("bed-mattress") < 0.35 and shared_prober.get_prop_fade("bed-headboard") < 0.35,
		"Multi-target occlusion fades compound furniture parts when a car hides behind headboard (matt=%.3f head=%.3f)" % [
			shared_prober.get_prop_fade("bed-mattress"),
			shared_prober.get_prop_fade("bed-headboard")
		]
	)


func _test_exclude_finished_racers_all_camera_modes(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("sprint", "random", 202601, 1, 2, null)
	var preset := SceneLoader.get_default_factory_scene()
	preset.car_count = 2
	var rng := DeterministicRng.new(202601)
	var racers := StartingGrid.build_starting_grid(course, preset, rng, null, 2)

	var car0 := racers[0] as StartingGrid.GridRacerState
	var car1 := racers[1] as StartingGrid.GridRacerState
	var smp0 := SimTypes.TrackSampleData.new()
	var smp1 := SimTypes.TrackSampleData.new()
	car0.s = course.total_length
	car1.s = maxf(20.0, course.total_length * 0.35)
	TrackGeometry.sample_track_at_s_into(course, car0.s, smp0)
	TrackGeometry.sample_track_at_s_into(course, car1.s, smp1)

	# Car 0 is settled & splashed at finish (and is_player=true); Car 1 is actively racing far behind
	car0.pos = smp0.pos + Vector3(0.0, 0.35, 0.0)
	car0.forward = smp0.tangent
	car0.crossed_finale = true
	car0.finished = true
	car0.finale_settled = true
	car0.in_water = true
	car0.water_age = 1.5
	car0.is_player = true
	car0.speed = 0.0
	car0.vel = Vector3.ZERO

	car1.pos = smp1.pos + Vector3(0.0, 0.35, 0.0)
	car1.forward = smp1.tangent
	car1.crossed_finale = false
	car1.finished = false
	car1.finale_settled = false
	car1.in_water = false
	car1.is_player = false
	car1.speed = 24.0
	car1.vel = smp1.tangent * 24.0

	var sep_dist: float = car0.pos.distance_to(car1.pos)
	assert_fn.call(sep_dist > 60.0, "Test cars are well separated along track (sep=%.1fm)" % sep_dist)

	# Verify CameraDirector helpers directly
	assert_fn.call(CameraDirector.is_racer_camera_excluded(car0, true), "Settled finisher Car 0 is marked camera-excluded")
	assert_fn.call(not CameraDirector.is_racer_camera_excluded(car1, true), "Still-racing Car 1 is NOT camera-excluded")
	assert_fn.call(CameraDirector.find_first_active_racer(racers, true) == car1, "find_first_active_racer picks Car 1 when excluding finishers")

	# Falling/detached/out-of-barrier/respawning cars must be excluded; normal ramp jumps stay visible.
	var state_car := StartingGrid.GridRacerState.new()
	state_car.airborne = true
	assert_fn.call(not CameraDirector.is_racer_camera_excluded(state_car, false), "Normal jump-ramp airborne car stays camera-eligible")
	state_car.hazard_airborne = true
	assert_fn.call(CameraDirector.is_racer_camera_excluded(state_car, false), "hazard_airborne falling car is camera-excluded")
	state_car.hazard_airborne = false
	state_car.loop_detached = true
	assert_fn.call(CameraDirector.is_racer_camera_excluded(state_car, false), "loop_detached falling car is camera-excluded")
	state_car.loop_detached = false
	state_car.outside_barrier = true
	assert_fn.call(CameraDirector.is_racer_camera_excluded(state_car, false), "outside_barrier car is camera-excluded")
	state_car.outside_barrier = false
	state_car.airborne = false
	state_car.respawning = true
	assert_fn.call(CameraDirector.is_racer_camera_excluded(state_car, false), "respawning car is camera-excluded")

	# When ALL cars drop into the ocean simultaneously, camera holds its last valid on-track view.
	var hold_modes := CameraModes.new()
	var hold_ctx := _make_camera_ctx(course, [car1], "tv", null)
	hold_ctx.sorted_now = [car1]
	hold_ctx.focus_car = car1
	var on_track_pose := hold_modes.update_camera(hold_ctx)
	car1.in_ocean = true
	car1.respawning = true
	car1.pos = Vector3(car1.pos.x, -4.0, car1.pos.z)
	var held_pose := CameraTypes.CameraPose.new()
	for _h in range(30):
		hold_modes.update_camera(hold_ctx, held_pose)
	assert_fn.call(
		held_pose.look_at.y > on_track_pose.look_at.y - 0.25 and held_pose.position.y > on_track_pose.position.y - 0.25,
		"Camera holds on-track view instead of diving underwater when all cars fall (held_look_y=%.2f vs track=%.2f)" % [held_pose.look_at.y, on_track_pose.look_at.y]
	)
	car1.in_ocean = false
	car1.respawning = false
	car1.pos = smp1.pos + Vector3(0.0, 0.35, 0.0)

	# Verify all standard camera modes converge onto Car 1 rather than finished Car 0
	for mode in ["tv", "auto", "chase", "front", "flyby", "diorama"]:
		var modes := CameraModes.new()
		var ctx := _make_camera_ctx(course, racers, mode, null)
		ctx.focus_car = car0
		ctx.sorted_now = [car0, car1]
		ctx.exclude_finished_racers = true

		var pose := CameraTypes.CameraPose.new()
		for _i in range(90):
			modes.update_camera(ctx, pose)

		var look_d1: float = pose.look_at.distance_to(car1.pos)
		var look_d0: float = pose.look_at.distance_to(car0.pos)
		var pos_d1: float = pose.position.distance_to(car1.pos)
		var pos_d0: float = pose.position.distance_to(car0.pos)
		assert_fn.call(
			pose.is_valid() and look_d1 < look_d0 and pos_d1 < pos_d0,
			"Camera mode '%s' switches focus from finished Car 0 to racing Car 1 (d1=%.1f, d0=%.1f)" % [mode, look_d1, look_d0]
		)
		assert_fn.call(
			ctx.director.water_blend < 0.05,
			"Camera mode '%s' keeps water_blend near 0.0 despite settled Car 0 being in water (got %.3f)" % [mode, ctx.director.water_blend]
		)

	# Verify Custom camera mode with both lead-car and player-car anchors switches to Car 1
	for anchor in ["lead-car", "player-car"]:
		var modes := CameraModes.new()
		var ctx := _make_camera_ctx(course, racers, "custom", null)
		ctx.focus_car = car0
		ctx.sorted_now = [car0, car1]
		ctx.exclude_finished_racers = true
		var rig := SceneTypes.CustomCameraRigData.new()
		rig.anchor = anchor
		rig.back = 12.0
		rig.height = 5.0
		ctx.custom_camera = rig

		var pose := CameraTypes.CameraPose.new()
		for _j in range(90):
			modes.update_camera(ctx, pose)

		var look_d1: float = pose.look_at.distance_to(car1.pos)
		var look_d0: float = pose.look_at.distance_to(car0.pos)
		assert_fn.call(
			pose.is_valid() and look_d1 < look_d0,
			"Custom camera anchor '%s' switches from finished Car 0 to racing Car 1 (d1=%.1f, d0=%.1f)" % [anchor, look_d1, look_d0]
		)


func _test_mixed_auto_director_features_and_hysteresis(assert_fn: Callable) -> void:
	# 1. Build a straight vs curvy course segment and a gap/jump course
	var jump_course := TrackGenerator.resolve_course("hill-jumps", "random", 44123, 1, 4, null)
	var twisty_course := TrackGenerator.resolve_course("twisty", "random", 55234, 1, 4, null)
	var highway_course := TrackGenerator.resolve_course("highway", "random", 66345, 1, 4, null)

	var preset := SceneLoader.get_default_factory_scene()
	preset.car_count = 2
	var rng := DeterministicRng.new(77456)

	# Start launch favors wide tv establishing shot
	var hw_racers := StartingGrid.build_starting_grid(highway_course, preset, rng, null, 2)
	var hw0 := hw_racers[0] as StartingGrid.GridRacerState
	hw0.s = 5.0
	var hw_smp := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(highway_course, hw0.s, hw_smp)
	hw0.pos = hw_smp.pos
	hw0.forward = hw_smp.tangent
	var modes_start := CameraModes.new()
	var ctx_start := _make_camera_ctx(highway_course, hw_racers, "auto", null)
	ctx_start.dt = 1.0 / 30.0
	var start_pose := modes_start.update_camera(ctx_start)
	assert_fn.call(start_pose.is_valid(), "Mixed auto initial launch pose is valid")
	assert_fn.call(ctx_start.director.action_shot_id == "tv", "Mixed auto starts on 'tv' at launch (got %s)" % ctx_start.director.action_shot_id)

	# Hysteresis: advancing < 6.5s should keep current shot even when bias strongly favors another
	var strong_bias := CameraTypes.AutoCameraBias.new()
	strong_bias.tv = 0.2
	strong_bias.flyby = 5.0
	ctx_start.auto_camera_bias = strong_bias
	for _i in range(150): # 5.0s < 6.5s min hold
		modes_start.update_camera(ctx_start, start_pose)
		assert_fn.call(start_pose.is_valid(), "Mixed auto pose valid during min-hold window")
	assert_fn.call(
		ctx_start.director.action_shot_id == "tv",
		"Mixed auto holds 'tv' during min hold hysteresis (got %s)" % ctx_start.director.action_shot_id
	)

	# Advancing past min hold switches cleanly with snap_cut into discrete flyby
	var saw_cut := false
	for _i in range(60): # +2.0s => 7.0s > 6.5s min hold
		modes_start.update_camera(ctx_start, start_pose)
		if ctx_start.director.auto_last_cut_occurred:
			saw_cut = true
		assert_fn.call(start_pose.is_valid(), "Mixed auto pose valid across flyby cut")
	assert_fn.call(
		ctx_start.director.action_shot_id == "flyby",
		"Mixed auto switches to 'flyby' after min hold when bias favors it (got %s)" % ctx_start.director.action_shot_id
	)
	assert_fn.call(saw_cut, "Mixed auto triggers clean snap_cut when transitioning into discrete 'flyby' shot")

	# Find an upcoming gap on hill-jumps and verify lookahead boosts flyby
	var gap_s: float = -1.0
	for i in range(jump_course.samples.size()):
		if jump_course.samples[i].is_gap and jump_course.samples[i].s > 40.0:
			gap_s = maxf(30.0, jump_course.samples[i].s - 18.0)
			break
	if gap_s > 0.0:
		var j_racers := StartingGrid.build_starting_grid(jump_course, preset, rng, null, 2)
		var jr0 := j_racers[0] as StartingGrid.GridRacerState
		jr0.s = gap_s
		var jsmp := SimTypes.TrackSampleData.new()
		TrackGeometry.sample_track_at_s_into(jump_course, jr0.s, jsmp)
		jr0.pos = jsmp.pos
		jr0.forward = jsmp.tangent
		var j_modes := CameraModes.new()
		var j_ctx := _make_camera_ctx(jump_course, j_racers, "auto", null)
		j_ctx.dt = 1.0 / 30.0
		var j_pose := j_modes.update_camera(j_ctx)
		assert_fn.call(j_pose.is_valid(), "Mixed auto pose valid approaching jump")
		assert_fn.call(
			j_ctx.director.action_shot_id == "flyby",
			"Mixed auto picks 'flyby' when approaching a gap jump (got %s)" % j_ctx.director.action_shot_id
		)

	# Verify twisty bias + curvy segment selects chase (not flyby)
	var tw_s: float = 40.0
	var max_curv: float = -1.0
	for i in range(twisty_course.samples.size()):
		var s := twisty_course.samples[i]
		if s.s > 35.0 and s.s < twisty_course.total_length - 45.0:
			if absf(s.curvature_normal) > max_curv:
				max_curv = absf(s.curvature_normal)
				tw_s = maxf(30.0, s.s - 10.0)
	var tw_racers := StartingGrid.build_starting_grid(twisty_course, preset, rng, null, 2)
	var tw0 := tw_racers[0] as StartingGrid.GridRacerState
	tw0.s = tw_s
	var tsmp := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(twisty_course, tw0.s, tsmp)
	tw0.pos = tsmp.pos
	tw0.forward = tsmp.tangent
	var tw_bias := CameraTypes.AutoCameraBias.new()
	tw_bias.multiply_from_dict({"tv": 0.9, "chase": 1.35, "front": 0.85, "flyby": 0.5, "orbit": 0.85, "loop-crane": 0.0})
	var tw_modes := CameraModes.new()
	var tw_ctx := _make_camera_ctx(twisty_course, tw_racers, "auto", null)
	tw_ctx.auto_camera_bias = tw_bias
	tw_ctx.dt = 1.0 / 30.0
	var tw_pose := tw_modes.update_camera(tw_ctx)
	assert_fn.call(tw_pose.is_valid(), "Mixed auto pose valid on twisty curve")
	assert_fn.call(
		tw_ctx.director.action_shot_id == "chase",
		"Mixed auto selects 'chase' on twisty curve (got %s)" % tw_ctx.director.action_shot_id
	)


func _test_camera_focus_modes_and_exclusions(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("highway", "random", 88112, 1, 4, null)
	var preset := SceneLoader.get_default_factory_scene()
	preset.car_count = 3
	var rng := DeterministicRng.new(88112)
	var racers := StartingGrid.build_starting_grid(course, preset, rng, null, 3)
	var smp := SimTypes.TrackSampleData.new()

	var c0 := racers[0] as StartingGrid.GridRacerState # leader, eliminated=false, team=0 pursuer
	var c1 := racers[1] as StartingGrid.GridRacerState # mid, team=1 target near c0
	var c2 := racers[2] as StartingGrid.GridRacerState # trailing, highest score
	c0.s = 140.0
	c0.role_id = "pursuer"
	c0.team_id = 0
	c0.rule_score = 5.0
	c1.s = 132.0
	c1.role_id = "evader"
	c1.team_id = 1
	c1.rule_score = 10.0
	c2.s = 40.0
	c2.role_id = "racer"
	c2.team_id = 1
	c2.rule_score = 99.0

	for r in [c0, c1, c2]:
		TrackGeometry.sample_track_at_s_into(course, r.s, smp)
		r.pos = smp.pos
		r.forward = smp.tangent
		r.speed = 20.0
		r.vel = smp.tangent * 20.0

	var rule_set := EventRuleSet.new()
	var rctx := RuleTypes.RuleTickContext.new()
	rctx.racers = racers
	rctx.course = course
	rctx.race_time = 1.0 # Not in leader-glance window for bubble-last

	# bubble-last focuses trailing active racer c2
	rctx.focus_mode = "bubble-last"
	var bl_car := rule_set.select_focus_racer(rctx)
	assert_fn.call(bl_car == c2, "bubble-last selects trailing active racer")
	var m_bl := CameraModes.new()
	var ctx_bl := _make_camera_ctx(course, racers, "tv", null)
	ctx_bl.focus_mode = "bubble-last"
	ctx_bl.focus_car = bl_car
	ctx_bl.sorted_now = [c0, c1, c2]
	var pose_bl := CameraTypes.CameraPose.new()
	for _i in range(60):
		m_bl.update_camera(ctx_bl, pose_bl)
	assert_fn.call(
		pose_bl.is_valid() and pose_bl.look_at.distance_to(c2.pos) < pose_bl.look_at.distance_to(c0.pos),
		"CameraModes bubble-last tracks trailing racer instead of leader"
	)

	# action-leader focuses highest rule_score racer c2
	rctx.focus_mode = "action-leader"
	var al_car := rule_set.select_focus_racer(rctx)
	assert_fn.call(al_car == c2, "action-leader selects highest rule_score racer")
	var m_al := CameraModes.new()
	var ctx_al := _make_camera_ctx(course, racers, "auto", null)
	ctx_al.focus_mode = "action-leader"
	ctx_al.focus_car = al_car
	ctx_al.sorted_now = [c0, c1, c2]
	var pose_al := CameraTypes.CameraPose.new()
	for _i in range(60):
		m_al.update_camera(ctx_al, pose_al)
	assert_fn.call(
		pose_al.is_valid() and pose_al.look_at.distance_to(c2.pos) < pose_al.look_at.distance_to(c0.pos),
		"CameraModes action-leader tracks top action racer"
	)

	# chase-pair anchors on pursuer c0 with its closest opposing target c1
	rctx.focus_mode = "chase-pair"
	var cp_car := rule_set.select_focus_racer(rctx)
	assert_fn.call(cp_car == c0, "chase-pair selects pursuer closest to an opposing target")
	var m_cp := CameraModes.new()
	var ctx_cp := _make_camera_ctx(course, racers, "tv", null)
	ctx_cp.focus_mode = "chase-pair"
	ctx_cp.focus_car = cp_car
	ctx_cp.sorted_now = [c0, c1, c2]
	var pose_cp := CameraTypes.CameraPose.new()
	for _i in range(60):
		m_cp.update_camera(ctx_cp, pose_cp)
	assert_fn.call(
		pose_cp.is_valid()
		and pose_cp.look_at.distance_to(c0.pos) < pose_cp.look_at.distance_to(c1.pos)
		and pose_cp.look_at.distance_to(c0.pos) < pose_cp.look_at.distance_to(c2.pos),
		"CameraModes chase-pair anchors on the pursuer while keeping the target nearby"
	)

	# Eliminating c2 forces bubble-last and action-leader to skip it
	c2.eliminated = true
	rctx.focus_mode = "bubble-last"
	assert_fn.call(rule_set.select_focus_racer(rctx) == c1, "bubble-last excludes eliminated trailing racer")
	rctx.focus_mode = "action-leader"
	assert_fn.call(rule_set.select_focus_racer(rctx) == c1, "action-leader excludes eliminated top-score racer")


func _test_opaque_track_occlusion_lift(assert_fn: Callable) -> void:
	var course := SimTypes.TrackCourseData.new()
	course.track_half_width = 3.5
	course.total_length = 120.0
	for i in range(41):
		var s := float(i) * 3.0
		var smp := SimTypes.TrackSampleData.new()
		smp.s = s
		# Elevated solid overpass segment crossing at z=10, y=5.0.
		smp.pos = Vector3(s - 60.0, 5.0, 10.0)
		smp.tangent = Vector3(1.0, 0.0, 0.0)
		smp.normal = Vector3(0.0, 1.0, 0.0)
		smp.right = Vector3(0.0, 0.0, 1.0)
		smp.half_width = 4.0
		course.samples.append(smp)

	var dir := CameraDirector.new()
	var look_pt := Vector3(0.0, 4.5, 0.0)
	var blocked_cam := Vector3(0.0, 5.2, 20.0)
	var lifted_cam := blocked_cam
	for _i in range(45):
		lifted_cam = dir.resolve_opaque_track_occlusion(course, blocked_cam, look_pt, 10.0, 1.0 / 60.0)

	assert_fn.call(not is_nan(lifted_cam.y) and not is_inf(lifted_cam.y), "Opaque track occlusion lift stays finite")
	assert_fn.call(
		lifted_cam.y > blocked_cam.y + 1.5,
		"Opaque track occlusion lifts blocked camera cleanly above overpass deck (got %.2f)" % lifted_cam.y
	)

	var clear_cam := Vector3(0.0, 14.0, 20.0)
	var settled := clear_cam
	for _i in range(90):
		settled = dir.resolve_opaque_track_occlusion(course, clear_cam, look_pt, 10.0, 1.0 / 60.0)
	assert_fn.call(
		dir.smooth_occlusion_lift < 0.25,
		"Opaque track occlusion decays smoothly back toward zero when unblocked (got %.3f)" % dir.smooth_occlusion_lift
	)


func _test_chase_camera_kinetics(assert_fn: Callable) -> void:
	var course := SimTypes.TrackCourseData.new()
	course.total_length = 80.0
	course.track_half_width = 3.5
	course.track_width_meters = 7.0
	var bank_rad: float = 0.52
	var nrm := Vector3(sin(bank_rad), cos(bank_rad), 0.0).normalized()
	var rgt := Vector3(cos(bank_rad), -sin(bank_rad), 0.0).normalized()
	for k in range(41):
		var s: float = float(k) * 2.0
		var smp := SimTypes.TrackSampleData.new()
		smp.s = s
		smp.pos = Vector3(0.0, 8.0, s)
		smp.tangent = Vector3(0.0, 0.0, 1.0)
		smp.normal = nrm
		smp.right = rgt
		smp.half_width = 3.5
		smp.bank_angle = bank_rad
		course.samples.append(smp)

	var car := StartingGrid.create_starting_grid(course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	car.s = 20.0
	car.pos = Vector3(0.0, 8.0, 20.0)
	car.forward = Vector3(0.0, 0.0, 1.0)
	car.up = nrm
	car.right = rgt
	car.speed = 8.0
	car.booster_fx_timer = 0.0

	var modes_low := CameraModes.new()
	var ctx_low := _make_camera_ctx(course, [car], "chase", null)
	var pose_low := modes_low.update_camera(ctx_low)

	car.speed = 32.0
	var modes_high := CameraModes.new()
	var ctx_high := _make_camera_ctx(course, [car], "chase", null)
	var pose_high := modes_high.update_camera(ctx_high)

	car.booster_fx_timer = 0.8
	var modes_boost := CameraModes.new()
	var ctx_boost := _make_camera_ctx(course, [car], "chase", null)
	var pose_boost := modes_boost.update_camera(ctx_boost)

	assert_fn.call(pose_high.fov > pose_low.fov + 4.0, "Chase camera FOV expands at high speed (low=%.2f high=%.2f)" % [pose_low.fov, pose_high.fov])
	assert_fn.call(pose_boost.fov > pose_high.fov + 2.0, "Chase camera FOV punches further on booster hit (high=%.2f boost=%.2f)" % [pose_high.fov, pose_boost.fov])
	assert_fn.call(pose_high.up.is_normalized() and absf(pose_high.up.x) > 0.01 and pose_high.up.y >= 0.88, "Chase camera subtly rolls into banked corners (up=%s)" % str(pose_high.up))


func _test_pack_cluster_focus_and_pacing_lanes(assert_fn: Callable) -> void:
	# 1. Pack-cluster focus: 1 solo leader at s=180 + 3 tightly packed cars at s=120, 123, 126
	var course := TrackGenerator.resolve_course("highway", "random", 99123, 1, 4, null)
	var preset := SceneLoader.get_default_factory_scene()
	preset.car_count = 4
	var rng := DeterministicRng.new(99123)
	var racers := StartingGrid.build_starting_grid(course, preset, rng, null, 4)
	var smp := SimTypes.TrackSampleData.new()
	var s_positions: Array[float] = [180.0, 126.0, 123.0, 120.0]
	for i in range(4):
		var gr := racers[i] as StartingGrid.GridRacerState
		gr.s = s_positions[i]
		TrackGeometry.sample_track_at_s_into(course, gr.s, smp)
		gr.pos = smp.pos
		gr.forward = smp.tangent
		gr.speed = 20.0
		gr.vel = smp.tangent * 20.0

	var dir := CameraDirector.new()
	var group := dir.compute_lead_group_target(racers, course, null, null, true)
	assert_fn.call(
		absf(group.s - 123.0) < 6.0,
		"Pack-cluster focus targets 3-car cluster around s=123 instead of solo leader at s=180 (got s=%.2f)" % group.s
	)

	# Hysteresis: advancing < PACK_CLUSTER_MIN_HOLD_SEC holds current cluster even if another cluster slightly edges ahead
	var solo_leader := racers[0] as StartingGrid.GridRacerState
	var c1 := racers[1] as StartingGrid.GridRacerState
	var c2 := racers[2] as StartingGrid.GridRacerState
	var c3 := racers[3] as StartingGrid.GridRacerState
	var cluster_b_a := StartingGrid.GridRacerState.new()
	var cluster_b_b := StartingGrid.GridRacerState.new()
	cluster_b_a.id = "cb_a"
	cluster_b_b.id = "cb_b"
	cluster_b_a.s = 181.0
	cluster_b_b.s = 182.0
	for r in [cluster_b_a, cluster_b_b]:
		TrackGeometry.sample_track_at_s_into(course, r.s, smp)
		r.pos = smp.pos
		r.forward = smp.tangent
		r.speed = 20.0
		r.vel = smp.tangent * 20.0
	var contested := [cluster_b_b, cluster_b_a, solo_leader, c1, c2, c3]
	dir.step_focus(course, contested, 0.5, 42.0, false, null, true)
	var held_group := dir.compute_lead_group_target(contested, course, null, null, true)
	assert_fn.call(
		absf(held_group.s - 123.0) < 6.0,
		"Pack-cluster focus holds initial cluster before PACK_CLUSTER_MIN_HOLD_SEC (got s=%.2f)" % held_group.s
	)

	# Settled finishers are still excluded
	for finished_car in [c1, c2, c3]:
		finished_car.crossed_finale = true
		finished_car.finished = true
		finished_car.finale_settled = true
	var solo_only := [solo_leader, c1, c2, c3]
	var dir_fin := CameraDirector.new()
	var active_group := dir_fin.compute_lead_group_target(solo_only, course, null, null, true)
	assert_fn.call(
		absf(active_group.s - 180.0) < 2.0 and active_group.lead_car == solo_leader,
		"Pack-cluster focus excludes settled finishers and falls back to active solo leader (got s=%.2f)" % active_group.s
	)

	# 2. Pacing lanes helper
	var scene := SceneLoader.get_default_factory_scene()
	scene.event_id = "endless"
	scene.tags = []
	assert_fn.call(ShowDirector.resolve_camera_pacing_lane(scene) == "calm", "Endless event resolves to 'calm' pacing lane")

	scene.event_id = "race"
	scene.tags = ["chill"]
	assert_fn.call(ShowDirector.resolve_camera_pacing_lane(scene) == "calm", "Tag 'chill' resolves to 'calm' pacing lane")

	scene.tags = ["Calm"]
	assert_fn.call(ShowDirector.resolve_camera_pacing_lane(scene) == "calm", "Tag 'Calm' resolves to 'calm' pacing lane")

	for competitive_event in ["race", "circuit", "pursuit"]:
		scene.event_id = competitive_event
		scene.tags = []
		assert_fn.call(
			ShowDirector.resolve_camera_pacing_lane(scene) == "action",
			"Competitive event '%s' resolves to 'action' pacing lane" % competitive_event
		)

	# 3. Calm lane behavior: >=14s min hold, never flyby, never snap-cut even with strong flyby bias
	for r in racers:
		var gr := r as StartingGrid.GridRacerState
		gr.crossed_finale = false
		gr.finished = false
		gr.finale_settled = false
	var modes_calm := CameraModes.new()
	var ctx_calm := _make_camera_ctx(course, racers, "auto", null)
	ctx_calm.camera_pacing_lane = "calm"
	ctx_calm.dt = 1.0 / 30.0
	var calm_bias := CameraTypes.AutoCameraBias.new()
	calm_bias.tv = 0.1
	calm_bias.flyby = 10.0
	ctx_calm.auto_camera_bias = calm_bias

	var calm_pose := CameraTypes.CameraPose.new()
	var any_cut := false
	for _step in range(320):
		modes_calm.update_camera(ctx_calm, calm_pose)
		assert_fn.call(calm_pose.is_valid(), "Calm auto pose remains valid")
		assert_fn.call(ctx_calm.director.action_shot_id != "flyby", "Calm auto never selects 'flyby' (got %s)" % ctx_calm.director.action_shot_id)
		if ctx_calm.director.auto_last_cut_occurred:
			any_cut = true
	assert_fn.call(
		ctx_calm.director.auto_shot_min_hold_sec >= 14.0,
		"Calm auto sets auto_shot_min_hold_sec >= 14.0 (got %.2f)" % ctx_calm.director.auto_shot_min_hold_sec
	)
	assert_fn.call(not any_cut, "Calm auto never triggers a discrete snap cut")
	assert_fn.call(ctx_calm.director.action_shot_id != "flyby", "Calm auto ends outside 'flyby'")


func _test_backyard_four_beat_showcase_and_shots(assert_fn: Callable) -> void:
	var bp := BackyardBlueprint.create()
	var water_ctrl := WaterSplashFinale.new()
	var endcap := water_ctrl.get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)
	var course := TrackGenerator.resolve_course(
		"slide-run",
		"random",
		424242,
		1,
		1.4,
		null,
		bp,
		"sprint",
		endcap,
		70.0,
		110.0,
		"downhill",
		"water-chute",
		0.36,
		0.72,
		"water-splash"
	)
	assert_fn.call(course != null and not course.samples.is_empty(), "Backyard water-chute course builds for showcase camera test")

	var car := StartingGrid.GridRacerState.new()
	car.id = "show_car_0"
	car.name = "Show Car 0"
	car.speed = 18.0
	var smp_start := TrackGeometry.sample_track_at_s(course, StartingGrid.SHOW_LAUNCH_S_M)
	car.s = StartingGrid.SHOW_LAUNCH_S_M
	car.pos = smp_start.pos + Vector3(0.0, 1.0, 0.0)
	car.forward = smp_start.tangent
	car.up = smp_start.normal
	car.right = smp_start.right
	car.vel = smp_start.tangent * 2.0

	var modes := CameraModes.new()
	var ctx := _make_camera_ctx(course, [car], "auto", bp.camera_hints)
	ctx.active_show_car = car
	ctx.camera_pacing_lane = "calm"
	ctx.has_clear_end_section = true
	ctx.clear_end_ratio = 0.30
	ctx.finale_pad = BackyardBlueprint.create_patio_pad()
	ctx.finale_binding = FinaleTypes.BINDING_ADAPTIVE
	ctx.finale_id = "water-splash"
	ctx.showcase_seed = 424242
	ctx.show_active_index = 0
	ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_DROP_IN

	var pose := CameraTypes.CameraPose.new()

	# Beat 1: Launch Reveal
	modes.update_camera(ctx, pose)
	assert_fn.call(pose.is_valid(), "Beat 1 launch-reveal pose is valid")
	assert_fn.call(ctx.director.showcase_beat_id == "launch-reveal", "Beat 1 selects 'launch-reveal' during drop-in")
	assert_fn.call(pose.position.y >= BackyardBlueprint.DECK_TOP_Y, "Beat 1 camera clears backyard wooden deck (y=%.2f)" % pose.position.y)

	# Beat 2: Chute Ride
	ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
	var ride_s: float = course.total_length * 0.35
	var smp_ride := TrackGeometry.sample_track_at_s(course, ride_s)
	car.s = ride_s
	car.pos = smp_ride.pos + smp_ride.normal * 0.1
	car.forward = smp_ride.tangent
	car.up = smp_ride.normal
	car.vel = smp_ride.tangent * 22.0
	for _i in range(6):
		modes.update_camera(ctx, pose)
	assert_fn.call(pose.is_valid(), "Beat 2 chute-ride pose is valid")
	assert_fn.call(ctx.director.showcase_beat_id == "chute-ride", "Beat 2 selects 'chute-ride' along solid half-pipe")
	assert_fn.call(
		pose.position.y >= smp_ride.pos.y + 0.75,
		"Beat 2 chute-ride stays cleanly above trough rim (cam_y=%.2f track_y=%.2f)" % [pose.position.y, smp_ride.pos.y]
	)

	# Beat 3: under-track sky shot with deterministic per-car variation
	var clear_s: float = course.total_length * 0.80
	var smp_clear := TrackGeometry.sample_track_at_s(course, clear_s)
	car.s = clear_s
	car.pos = smp_clear.pos + smp_clear.normal * 0.1
	car.forward = smp_clear.tangent
	car.up = smp_clear.normal
	car.vel = smp_clear.tangent * 24.0
	modes.update_camera(ctx, pose)
	var under_pos_car0 := pose.position
	assert_fn.call(pose.is_valid(), "Beat 3 under-track pose is valid")
	assert_fn.call(ctx.director.showcase_beat_id == "under-track", "Beat 3 selects 'under-track' along clear-end section")
	assert_fn.call(
		pose.position.y >= bp.camera_hints.min_cam_y - 0.01,
		"Beat 3 under-track respects location_hints.min_cam_y=%.2f (got %.2f)" % [bp.camera_hints.min_cam_y, pose.position.y]
	)
	assert_fn.call(
		pose.look_at.y > pose.position.y,
		"Beat 3 under-track angles upward toward car and sky (cam_y=%.2f look_y=%.2f)" % [pose.position.y, pose.look_at.y]
	)

	# Beat 4: finale-side eye-level tank shot
	var pad := ctx.finale_pad
	var tank_c := pad.pad_bounds.get_center()
	var water_y := WaterSplashFinale.compute_adaptive_water_y(pad)
	car.crossed_finale = true
	car.in_water = true
	car.pos = Vector3(tank_c.x, water_y - 1.2, tank_c.z)
	car.vel = Vector3(0.0, -2.0, 0.0)
	modes.update_camera(ctx, pose)
	assert_fn.call(pose.is_valid(), "Beat 4 finale-side pose is valid")
	assert_fn.call(ctx.director.showcase_beat_id == "finale-side", "Beat 4 selects 'finale-side' on tank splashdown")
	assert_fn.call(
		not pad.pad_bounds.has_point(pose.position),
		"Beat 4 finale-side camera sits strictly outside transparent tank walls"
	)
	assert_fn.call(
		pose.position.y >= bp.camera_hints.min_cam_y and pose.position.y <= water_y + 1.5,
		"Beat 4 finale-side stays eye-level with tank water column (y=%.2f, water_y=%.2f)" % [pose.position.y, water_y]
	)

	# Next Show car cuts back to Beat 1 and gets deterministic varied Beat 3 anchor
	ctx.show_active_index = 1
	ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_DROP_IN
	car.crossed_finale = false
	car.in_water = false
	car.s = StartingGrid.SHOW_LAUNCH_S_M
	car.pos = smp_start.pos + Vector3(0.0, 1.0, 0.0)
	modes.update_camera(ctx, pose)
	assert_fn.call(
		ctx.director.showcase_beat_id == "launch-reveal" and ctx.director.auto_last_cut_occurred,
		"Advancing to next Show car snap-cuts cleanly back to Beat 1 launch-reveal"
	)

	ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
	car.s = clear_s
	car.pos = smp_clear.pos + smp_clear.normal * 0.1
	modes.update_camera(ctx, pose)
	var under_pos_car1 := pose.position
	assert_fn.call(
		under_pos_car0.distance_to(under_pos_car1) > 0.05,
		"Beat 3 under-track applies deterministic per-car variation between car 0 and car 1"
	)

	# Same seed + car index reproduces exact same under-track anchor
	ctx.director.reset()
	ctx.show_active_index = 0
	modes.update_camera(ctx, pose)
	assert_fn.call(
		under_pos_car0.distance_to(pose.position) < 0.02,
		"Beat 3 under-track anchor is deterministic for same seed and car index"
	)

	# Standalone under-track on open-ocean stage still respects OverSeaBlueprint.min_cam_y (2.2m)
	var over_sea := OverSeaBlueprint.create()
	var ctx_sea := _make_camera_ctx(course, [car], "under-track", over_sea.camera_hints)
	var sea_pose := CameraTypes.CameraPose.new()
	modes.update_camera(ctx_sea, sea_pose)
	assert_fn.call(sea_pose.is_valid(), "Standalone under-track pose is valid on over-sea")
	assert_fn.call(
		sea_pose.position.y >= over_sea.camera_hints.min_cam_y - 0.01,
		"Standalone under-track respects OverSeaBlueprint.min_cam_y=%.2f (got %.2f)" % [over_sea.camera_hints.min_cam_y, sea_pose.position.y]
	)

	# Standalone finale-side mode frames tank cleanly
	var ctx_fs := _make_camera_ctx(course, [car], "finale-side", bp.camera_hints)
	ctx_fs.finale_pad = pad
	var fs_pose := CameraTypes.CameraPose.new()
	modes.update_camera(ctx_fs, fs_pose)
	assert_fn.call(fs_pose.is_valid() and not pad.pad_bounds.has_point(fs_pose.position), "Standalone finale-side mode frames outside tank walls")


static func _project_car_drop_fraction(pose: CameraTypes.CameraPose, car_center: Vector3) -> float:
	var to_look: Vector3 = (pose.look_at - pose.position).normalized()
	var to_car: Vector3 = (car_center - pose.position).normalized()
	var cam_right: Vector3 = to_look.cross(Vector3.UP).normalized()
	var cam_up: Vector3 = cam_right.cross(to_look).normalized()
	var fwd_dot: float = maxf(0.05, to_car.dot(to_look))
	var up_dot: float = to_car.dot(cam_up)
	var drop_rad: float = atan2(-up_dot, fwd_dot)
	var half_fov_rad: float = deg_to_rad(pose.fov * 0.5)
	return drop_rad / maxf(1e-4, half_fov_rad)


func _test_broadcast_chase_pack_tail_and_framing(assert_fn: Callable) -> void:
	# Build straight + climbing course so frustum framing is verified on both flat and uphill segments
	var course := SimTypes.TrackCourseData.new()
	course.total_length = 240.0
	course.track_half_width = 3.5
	course.track_width_meters = 7.0
	for k in range(121):
		var s: float = float(k) * 2.0
		var y_val: float = 8.0 + maxf(0.0, s - 130.0) * 0.32
		var slope_dy: float = 0.32 if s >= 130.0 else 0.0
		var tan_v := Vector3(1.0, slope_dy, 0.0).normalized()
		var nrm_v := Vector3(-tan_v.y, tan_v.x, 0.0).normalized()
		var smp := SimTypes.TrackSampleData.new()
		smp.s = s
		smp.pos = Vector3(s, y_val, 0.0)
		smp.tangent = tan_v
		smp.normal = nrm_v
		smp.right = Vector3(0.0, 0.0, 1.0)
		smp.half_width = 3.5
		course.samples.append(smp)

	var preset := SceneLoader.get_default_factory_scene()
	preset.car_count = 4
	var rng := DeterministicRng.new(77411)
	var racers := StartingGrid.build_starting_grid(course, preset, rng, null, 4)
	var s_vals: Array[float] = [180.0, 126.0, 122.0, 118.0]
	var smp_tmp := SimTypes.TrackSampleData.new()
	for i in range(4):
		var gr := racers[i] as StartingGrid.GridRacerState
		gr.s = s_vals[i]
		TrackGeometry.sample_track_at_s_into(course, gr.s, smp_tmp)
		gr.pos = smp_tmp.pos
		gr.forward = smp_tmp.tangent
		gr.up = smp_tmp.normal
		gr.speed = 20.0
		gr.vel = smp_tmp.tangent * 20.0

	var p1_solo := racers[0] as StartingGrid.GridRacerState
	var pack_tail := racers[3] as StartingGrid.GridRacerState

	# 1. Standalone Broadcast Chase targets the rear car of the densest battle pack, NOT solo P1
	var modes := CameraModes.new()
	var ctx := _make_camera_ctx(course, racers, "chase", null)
	ctx.focus_car = p1_solo
	var pose := CameraTypes.CameraPose.new()
	for _step in range(20):
		modes.update_camera(ctx, pose)
	assert_fn.call(pose.is_valid(), "Broadcast chase pose is valid")
	assert_fn.call(
		pose.position.x < pack_tail.pos.x - 7.5 and pose.position.x > pack_tail.pos.x - 18.0,
		"Broadcast chase sits behind the battle pack tail (x=%.1f, tail=%.1f, p1=%.1f)" % [pose.position.x, pack_tail.pos.x, p1_solo.pos.x]
	)
	assert_fn.call(
		pose.position.y >= pack_tail.pos.y + 4.5,
		"Broadcast chase uses elevated panoramic height to show world and pack (cam_y=%.2f, car_y=%.2f)" % [pose.position.y, pack_tail.pos.y]
	)
	assert_fn.call(
		pose.look_at.x > pack_tail.pos.x + 2.0,
		"Broadcast chase looks forward from pack tail into rivals ahead (look_x=%.1f, tail_x=%.1f)" % [pose.look_at.x, pack_tail.pos.x]
	)
	var drop_frac: float = _project_car_drop_fraction(pose, pack_tail.pos + Vector3(0.0, 0.45, 0.0))
	assert_fn.call(
		drop_frac >= 0.05 and drop_frac <= 0.62,
		"Broadcast chase frames full chased car cleanly in lower third (drop_frac=%.2f)" % drop_frac
	)

	# 2. Vertical frustum guard keeps chased car cleanly framed even on a steep uphill climb
	var uphill_car := racers[0] as StartingGrid.GridRacerState
	uphill_car.s = 132.0
	TrackGeometry.sample_track_at_s_into(course, uphill_car.s, smp_tmp)
	uphill_car.pos = smp_tmp.pos
	uphill_car.forward = smp_tmp.tangent
	uphill_car.up = smp_tmp.normal
	uphill_car.speed = 24.0
	uphill_car.vel = smp_tmp.tangent * 24.0
	var modes_hill := CameraModes.new()
	var ctx_hill := _make_camera_ctx(course, [uphill_car], "chase", null)
	var hill_pose := CameraTypes.CameraPose.new()
	modes_hill.update_camera(ctx_hill, hill_pose)
	var hill_drop: float = _project_car_drop_fraction(hill_pose, uphill_car.pos + Vector3(0.0, 0.45, 0.0))
	assert_fn.call(
		hill_drop <= 0.60,
		"Vertical frustum guard prevents bottom-edge clipping on steep uphill climb (drop_frac=%.2f)" % hill_drop
	)

	# 3. Manual Drive Chase ("close") stays tightly behind the player car instead of jumping to pack tail
	p1_solo.s = 80.0
	TrackGeometry.sample_track_at_s_into(course, p1_solo.s, smp_tmp)
	p1_solo.pos = smp_tmp.pos
	p1_solo.forward = smp_tmp.tangent
	p1_solo.up = smp_tmp.normal
	p1_solo.speed = 20.0
	p1_solo.vel = smp_tmp.tangent * 20.0
	var modes_drive := CameraModes.new()
	var ctx_drive := _make_camera_ctx(course, racers, "chase", null)
	ctx_drive.chase_variant = "close"
	ctx_drive.focus_car = p1_solo
	var drive_pose := CameraTypes.CameraPose.new()
	modes_drive.update_camera(ctx_drive, drive_pose)
	assert_fn.call(
		absf(drive_pose.position.x - p1_solo.pos.x) < 6.0 and drive_pose.position.y < p1_solo.pos.y + 3.6,
		"Manual drive chase-close stays tight behind player car (dx=%.1f, dy=%.1f)" % [p1_solo.pos.x - drive_pose.position.x, drive_pose.position.y - p1_solo.pos.y]
	)

	# 4. Solo-spread fallback: when cars are >18m apart, tail_car picks a pursuer with rivals ahead over solo P1
	var spread_s: Array[float] = [180.0, 156.0, 90.0, 40.0]
	for i in range(4):
		var gr := racers[i] as StartingGrid.GridRacerState
		gr.s = spread_s[i]
		TrackGeometry.sample_track_at_s_into(course, gr.s, smp_tmp)
		gr.pos = smp_tmp.pos
		gr.forward = smp_tmp.tangent
		gr.vel = smp_tmp.tangent * 20.0
	var dir_spread := CameraDirector.new()
	var spread_group := dir_spread.compute_lead_group_target(racers, course, null, null, true)
	assert_fn.call(
		spread_group.tail_car == racers[1],
		"Solo-spread fallback chases P2 (with P1 ahead in sightline) instead of solo P1"
	)

	# 5. Auto-Director SHOT_CHASE aligns with elevated panoramic chase height and engages pack-tail blend
	for i in range(4):
		var gr := racers[i] as StartingGrid.GridRacerState
		gr.s = s_vals[i]
		TrackGeometry.sample_track_at_s_into(course, gr.s, smp_tmp)
		gr.pos = smp_tmp.pos
		gr.forward = smp_tmp.tangent
		gr.vel = smp_tmp.tangent * 20.0
	var modes_auto := CameraModes.new()
	var ctx_auto := _make_camera_ctx(course, racers, "auto", null)
	ctx_auto.auto_camera_bias = CameraTypes.AutoCameraBias.new()
	ctx_auto.auto_camera_bias.multiply_from_dict({"tv": 0.0, "chase": 5.0, "front": 0.0, "orbit": 0.0, "flyby": 0.0})
	var auto_pose := CameraTypes.CameraPose.new()
	for _i in range(45):
		modes_auto.update_camera(ctx_auto, auto_pose)
	assert_fn.call(
		ctx_auto.director.action_shot_id == "chase" and ctx_auto.director.auto_chase_tail_blend > 0.65,
		"Auto-Director SHOT_CHASE engages pack-tail anchor blend (shot=%s blend=%.2f)" % [ctx_auto.director.action_shot_id, ctx_auto.director.auto_chase_tail_blend]
	)
	assert_fn.call(
		auto_pose.position.y >= pack_tail.pos.y + 4.2,
		"Auto-Director SHOT_CHASE uses elevated panoramic height (cam_y=%.2f, car_y=%.2f)" % [auto_pose.position.y, pack_tail.pos.y]
	)


func _test_diorama_camera_enclosed_and_open(assert_fn: Callable) -> void:
	var bp := KidsBedroomBlueprint.create()
	var hints := bp.camera_hints
	var course := TrackGenerator.resolve_course("flow", "loop", 4242, 1, 6.4, null, bp, "circuit")
	var rng := DeterministicRng.new(4242)
	var scene := SceneLoader.get_default_factory_scene()
	scene.stage_id = "kids-bedroom"
	scene.car_count = 3
	var racers := StartingGrid.build_starting_grid(course, scene, rng, null, 3)

	var modes := CameraModes.new()
	var ctx := _make_camera_ctx(course, racers, "diorama", hints)
	ctx.sorted_now = racers
	var pose := CameraTypes.CameraPose.new()
	for _i in range(45):
		modes.update_camera(ctx, pose)

	var lo := hints.camera_bounds_aabb.position
	var hi := lo + hints.camera_bounds_aabb.size
	assert_fn.call(pose.is_valid(), "Enclosed diorama camera returns valid pose")
	assert_fn.call(
		pose.position.x >= lo.x and pose.position.x <= hi.x and pose.position.z >= lo.z and pose.position.z <= hi.z,
		"Enclosed diorama camera stays inside room X/Z bounds (pos=%s)" % str(pose.position)
	)
	assert_fn.call(
		pose.position.y >= 20.0 and pose.position.y <= hints.max_cam_y,
		"Enclosed diorama camera sits elevated near ceiling (y=%.2f, max=%.2f)" % [pose.position.y, hints.max_cam_y]
	)

	# Orbiting stays clamped cleanly inside enclosed room bounds
	ctx.pointer_orbit_angle = 2.4
	for _i in range(30):
		modes.update_camera(ctx, pose)
	assert_fn.call(
		pose.is_valid()
		and pose.position.x >= lo.x and pose.position.x <= hi.x
		and pose.position.z >= lo.z and pose.position.z <= hi.z
		and pose.position.y <= hints.max_cam_y,
		"Enclosed diorama camera stays inside bounds when orbited (pos=%s)" % str(pose.position)
	)


func _test_course_camera_network_and_broadcast_director(assert_fn: Callable) -> void:
	# 1. Kids bedroom CourseCameraNetwork contains establishing & landmark stations.
	var room_bp := KidsBedroomBlueprint.create()
	var room_course := TrackGenerator.generate_course("mixed", null, 4.8, 77, 0, "", "", "", "", room_bp, "sprint", null, 180.0, 260.0, "flat")
	var room_net := CourseCameraNetwork.build(room_course, room_bp)
	assert_fn.call(not room_net.establishing_stations.is_empty(), "Kids bedroom network must have establishing stations")
	assert_fn.call(room_net.stations.size() >= 2, "Kids bedroom network must have at least 2 stations")

	# 2. Backyard CourseCameraNetwork builds cleanly.
	var yard_bp := BackyardBlueprint.create()
	var yard_course := TrackGenerator.generate_course("mixed", null, 5.2, 42, 0, "", "", "", "", yard_bp, "sprint", null, 220.0, 320.0, "downhill")
	var yard_net := CourseCameraNetwork.build(yard_course, yard_bp)
	assert_fn.call(not yard_net.establishing_stations.is_empty(), "Backyard network must have establishing stations")

	# 3. Over-sea loop course produces a loop station.
	var sea_bp := OverSeaBlueprint.create()
	var sea_course := TrackGenerator.generate_course("stunts", null, 9.8, 517, 2, "", "", "", "", sea_bp, "sprint")
	var sea_net := CourseCameraNetwork.build(sea_course, sea_bp)
	var has_loop_st: bool = false
	for st in sea_net.stations:
		if st.kind == "loop":
			has_loop_st = true
			break
	assert_fn.call(has_loop_st or sea_course.loops.is_empty(), "Loop courses must generate loop framing stations")

	# 4. BroadcastDirector starts on pre-race venue establish (t < 2.5s) and honors locked_racer_id.
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 3
	var racers := StartingGrid.build_starting_grid(room_course, scene, DeterministicRng.new(77), null, 3)
	var modes := CameraModes.new()
	var ctx := _make_camera_ctx(room_course, racers, "auto", room_bp.camera_hints)
	ctx.course_camera_network = room_net
	ctx.blueprint = room_bp
	ctx.tv_director_clock = 0.5
	ctx.locked_racer_id = racers[1].id
	var pose := modes.update_camera(ctx)
	assert_fn.call(pose.is_valid(), "BroadcastDirector establish returns valid pose")
	assert_fn.call(ctx.director.action_shot_id.begins_with("establish:"), "BroadcastDirector starts with venue establish")
	assert_fn.call(modes._broadcast_director.story.active_focus_id == racers[1].id, "BroadcastDirector honors locked_racer_id")

	# 5. Toy-Eye onboard camera returns a valid low micro-scale pose.
	ctx.camera_mode = "onboard"
	var onboard_pose := modes.update_camera(ctx)
	assert_fn.call(onboard_pose.is_valid(), "Onboard Toy-Eye camera returns valid pose")

	# 6. Open-stage diorama stays world-anchored when car heading flips 180 deg.
	var d_ctx := _make_camera_ctx(sea_course, racers, "diorama", sea_bp.camera_hints)
	d_ctx.tv_director_clock = 0.0
	var d_modes := CameraModes.new()
	var p_a := d_modes.update_camera(d_ctx)
	(racers[0] as StartingGrid.GridRacerState).forward = Vector3(-1.0, 0.0, 0.0)
	d_ctx.director.cam_initialized = false
	var p_b := d_modes.update_camera(d_ctx)
	assert_fn.call(p_a.position.distance_to(p_b.position) < 2.0, "Open-stage diorama stays world-anchored on heading flip")

	# 7. Open-stage network builds multiple track-anchored diorama stations & picks highest-action one.
	assert_fn.call(sea_net.diorama_stations.size() >= 3, "Open-stage network builds >= 3 track-anchored diorama stations (got %d)" % sea_net.diorama_stations.size())
	var target_d_st := sea_net.diorama_stations[sea_net.diorama_stations.size() - 1]
	var mid_d_s: float = (target_d_st.s_enter + target_d_st.s_exit) * 0.5
	for ri in range(racers.size()):
		(racers[ri] as StartingGrid.GridRacerState).s = mid_d_s + float(ri) * 2.0
	var picked_d := sea_net.pick_best_diorama_station(racers, sea_course, racers[0])
	assert_fn.call(picked_d != null and picked_d.id == target_d_st.id, "pick_best_diorama_station selects the station covering the most cars")

	# 8. ensure_full_track_width_visible keeps wide track span inside 65% horizontal frustum.
	var framed := CourseCameraNetwork.ensure_full_track_width_visible(Vector3(0.0, 3.0, 8.0), Vector3.ZERO, Vector3.RIGHT, 5.0, 36.0)
	var f_pos: Vector3 = framed["pos"] as Vector3
	var f_fov: float = float(framed["fov"])
	var v_l := (Vector3(-6.5, 0.0, 0.0) - f_pos).normalized()
	var v_r := (Vector3(6.5, 0.0, 0.0) - f_pos).normalized()
	var h_fov: float = 2.0 * atan(tan(deg_to_rad(f_fov) * 0.5) * (16.0 / 9.0))
	assert_fn.call(acos(clampf(v_l.dot(v_r), -1.0, 1.0)) <= h_fov * 0.67, "ensure_full_track_width_visible fits full track width in frustum")

	# 9. BroadcastDirector enters heli_top during multi-car crash chaos.
	var c_modes := CameraModes.new()
	var c_ctx := _make_camera_ctx(sea_course, racers, "auto", sea_bp.camera_hints)
	c_ctx.course_camera_network = sea_net
	c_ctx.blueprint = sea_bp
	c_ctx.tv_director_clock = 10.0
	c_ctx.dt = 0.05
	for ri in range(mini(2, racers.size())):
		var gr := racers[ri] as StartingGrid.GridRacerState
		gr.off_track = true
		gr.respawn_phase = 1
	c_modes._broadcast_director.active_grammar = "follow"
	c_modes._broadcast_director.hold_timer = 5.0
	for _step in range(30):
		c_modes.update_camera(c_ctx)
	assert_fn.call(c_modes._broadcast_director.active_grammar == "heli_top", "BroadcastDirector enters heli_top during multi-car chaos")

	# 10. High flat top_down view sits steeply overhead and breathes FOV smoothly.
	var td_modes := CameraModes.new()
	var td_ctx := _make_camera_ctx(sea_course, racers, "top_down", sea_bp.camera_hints)
	td_ctx.tv_director_clock = 0.0
	var td_a := td_modes.update_camera(td_ctx)
	var td_a_fov: float = td_a.fov
	assert_fn.call(td_a.is_valid() and td_a.position.y >= td_a.look_at.y + 20.0, "top_down camera sits steeply overhead (cam_y=%.1f, look_y=%.1f)" % [td_a.position.y, td_a.look_at.y])
	td_ctx.tv_director_clock = 4.4
	var td_b := td_a
	for _bf in range(45):
		td_b = td_modes.update_camera(td_ctx)
	assert_fn.call(absf(td_b.fov - td_a_fov) > 1.0, "top_down breathing zoom gently modulates FOV (a=%.2f, b=%.2f)" % [td_a_fov, td_b.fov])

	# 11. BroadcastStoryTracker holds the same protagonist across a Story Chapter (>= 20s).
	var st_trk := BroadcastStoryTracker.new()
	st_trk.update(racers, sea_course, "", false, 0.1)
	var first_focus: String = st_trk.active_focus_id
	for ri in range(racers.size()):
		(racers[ri] as StartingGrid.GridRacerState).s = (200.0 + float(ri) * 2.0) if racers[ri].id != first_focus else 20.0
	for _k in range(100):
		st_trk.update(racers, sea_course, "", false, 0.1)
	assert_fn.call(st_trk.active_focus_id == first_focus, "Story Chapter keeps protagonist locked across 10s before swapping packs")

	# 12. BroadcastShotScorer picks the right camera grammar for each situation.
	var sc := BroadcastShotScorer.new()
	var sit := BroadcastShotScorer.Situation.new()
	sit.has_diorama = true
	sit.protagonist_stable = true
	sit.protagonist_speed = 18.0
	sit.straight_ahead = true
	sit.rival_behind = true
	assert_fn.call(sc.pick_best_grammar(sit, "diorama", 1) == "front", "ShotScorer picks 'front' on stable straight with rival behind")

	sc.mark_used("front")
	sit.rival_behind = false
	sit.downhill_ahead = true
	assert_fn.call(sc.pick_best_grammar(sit, "diorama", 1) == "onboard", "ShotScorer picks 'onboard' on fast downhill plunge when front is on cooldown")

	sit.on_clear_section = true
	assert_fn.call(sc.pick_best_grammar(sit, "onboard", 2) == "under_track", "ShotScorer picks 'under_track' when car is on clear glass section")

	sit.on_clear_section = false
	sit.straight_ahead = false
	sit.downhill_ahead = false
	sit.section_twisty_or_hazard = true
	sc.mark_used("diorama")
	sc.mark_used("follow")
	assert_fn.call(sc.pick_best_grammar(sit, "onboard", 2) == "top_down", "ShotScorer picks 'top_down' on twisty/hazard sections")

	sc.reset()
	sit.section_twisty_or_hazard = false
	sit.straight_ahead = true
	sc.mark_used("diorama")
	sc.mark_used("follow")
	sc.mark_used("front")
	sc.mark_used("onboard")
	sc.mark_used("top_down")
	assert_fn.call(sc.pick_best_grammar(sit, "diorama", 3) == "flyby", "ShotScorer picks 'flyby' on high-speed open run when higher-priority shots cool down")

	# 13. BroadcastDirector executes all new grammars with valid poses & syncs shared.cam_focus to locked protagonist.
	var ma_modes := CameraModes.new()
	var ma_ctx := _make_camera_ctx(sea_course, racers, "auto", sea_bp.camera_hints)
	ma_ctx.course_camera_network = sea_net
	ma_ctx.tv_director_clock = 10.0
	ma_ctx.locked_racer_id = racers[1].id
	for gr_i in range(racers.size()):
		var g_r := racers[gr_i] as StartingGrid.GridRacerState
		g_r.s = 35.0 + float(gr_i) * 4.0
		g_r.speed = 18.0
		g_r.spin_out_timer = 0.0
		g_r.airborne = false
		g_r.up = Vector3.UP
	for g_name in ["front", "onboard", "flyby", "under_track"]:
		ma_modes._broadcast_director.active_grammar = g_name
		ma_modes._broadcast_director.hold_timer = 0.5
		var g_pose := ma_modes.update_camera(ma_ctx)
		assert_fn.call(g_pose.is_valid(), "BroadcastDirector grammar '%s' returns valid pose" % g_name)
		assert_fn.call(ma_modes._shared.cam_focus == racers[1], "BroadcastDirector syncs shared.cam_focus to locked protagonist in '%s'" % g_name)

	# 14. Spinning out aborts 'onboard' back to a safe wide/follow grammar after hold >= 1.5s.
	ma_modes._broadcast_director.active_grammar = "onboard"
	ma_modes._broadcast_director.hold_timer = 2.0
	(racers[1] as StartingGrid.GridRacerState).spin_out_timer = 1.0
	var abort_pose := ma_modes.update_camera(ma_ctx)
	assert_fn.call(abort_pose.is_valid(), "BroadcastDirector onboard abort produces valid pose")
	assert_fn.call(ma_modes._broadcast_director.active_grammar != "onboard", "Spinning out aborts 'onboard' to a safe angle")
