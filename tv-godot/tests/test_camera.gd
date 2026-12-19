class_name TestCamera extends RefCounted
## Headless unit tests for F5: LocationCameraHints scaling & bounds clamping,
## finish camera cue blending, and CameraOcclusionProber ray-vs-obstacle fading.


func run_tests(assert_fn: Callable) -> void:
	_test_location_camera_hints_scaling_and_bounds(assert_fn)
	_test_finish_camera_cue_blending(assert_fn)
	_test_camera_occlusion_prober(assert_fn)
	_test_exclude_finished_racers_all_camera_modes(assert_fn)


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
	var preset := PresetLoader.get_default_factory_preset()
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
	var preset := PresetLoader.get_default_factory_preset()
	preset.car_count = 1
	var rng := DeterministicRng.new(104729)
	var racers := StartingGrid.build_starting_grid(course, preset, rng, null, 1)

	var modes := CameraModes.new()
	var ctx := _make_camera_ctx(course, racers, "tv", null)
	var initial_pose := modes.update_camera(ctx)
	var cue_pos := initial_pose.position + Vector3(12.0, 4.0, -8.0)
	var cue_look := initial_pose.look_at + Vector3(2.0, 0.5, 1.0)

	ctx.finish_camera_cue_active = true
	ctx.finish_camera_pos = cue_pos
	ctx.finish_camera_look = cue_look
	ctx.finish_camera_fov = 38.0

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


func _test_exclude_finished_racers_all_camera_modes(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("sprint", "random", 202601, 1, 2, null)
	var preset := PresetLoader.get_default_factory_preset()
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
	car0.crossed_finish = true
	car0.finished = true
	car0.finish_settled = true
	car0.in_water = true
	car0.water_age = 1.5
	car0.is_player = true
	car0.speed = 0.0
	car0.vel = Vector3.ZERO

	car1.pos = smp1.pos + Vector3(0.0, 0.35, 0.0)
	car1.forward = smp1.tangent
	car1.crossed_finish = false
	car1.finished = false
	car1.finish_settled = false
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

	# Verify all standard camera modes converge onto Car 1 rather than finished Car 0
	for mode in ["tv", "auto", "chase", "front", "flyby", "hood"]:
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
		var rig := PresetTypes.CustomCameraRigData.new()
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

