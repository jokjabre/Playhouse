class_name TestCamera extends RefCounted


func _make_test_course() -> SimTypes.TrackCourseData:
	var course := SimTypes.TrackCourseData.new()
	course.id = "test-camera-course"
	course.name = "Test Camera Course"
	course.total_length = 240.0
	course.track_half_width = 3.5
	course.track_lanes = 5
	course.start_gate_s = 10.0

	var prev_pos := Vector3.ZERO
	var step_m: float = 2.0
	var count: int = 121
	for i in range(count):
		var s_val: float = float(i) * step_m
		var yaw: float = 0.25 * sin(s_val * 0.03)
		var slope_y: float = 0.0
		if s_val >= 60.0 and s_val <= 110.0:
			slope_y = 6.0 * sin(((s_val - 60.0) / 50.0) * PI)
		var pos_v := prev_pos
		if i > 0:
			var step_dir := Vector3(cos(yaw), 0.0, sin(yaw))
			pos_v = Vector3(prev_pos.x + step_dir.x * step_m, 10.0 + slope_y, prev_pos.z + step_dir.z * step_m)
		else:
			pos_v = Vector3(0.0, 10.0, 0.0)
		prev_pos = pos_v

		var tangent := Vec3Math.safe_normalize(Vector3(cos(yaw), 0.1 * cos(s_val * 0.06), sin(yaw)), Vector3(1.0, 0.0, 0.0))
		var raw_up := Vector3.UP
		var normal := Vec3Math.safe_normalize(raw_up - tangent * raw_up.dot(tangent), Vector3.UP)
		var right := Vec3Math.safe_normalize(tangent.cross(normal), Vector3(0.0, 0.0, 1.0))

		var smp := SimTypes.TrackSampleData.new()
		smp.s = s_val
		smp.pos = pos_v
		smp.tangent = tangent
		smp.normal = normal
		smp.right = right
		smp.half_width = 3.5
		smp.is_gap = s_val >= 130.0 and s_val <= 144.0
		smp.is_loop = s_val >= 170.0 and s_val <= 198.0
		course.samples.append(smp)

	var lp := SimTypes.LoopPlacementData.new()
	lp.s_start = 170.0
	lp.s_end = 198.0
	var mid_smp := TrackGeometry.sample_track_at_s(course, 184.0)
	lp.center = mid_smp.pos + Vector3(0.0, 6.0, 0.0)
	lp.radius = 6.0
	lp.normal_axis = mid_smp.right
	lp.tangent_entry = mid_smp.tangent
	course.loops.append(lp)

	return course


func _make_racer(
	course: SimTypes.TrackCourseData,
	r_id: String,
	s_val: float,
	lateral_val: float,
	speed_val: float,
	player_flag: bool = false
) -> CameraDirector.CameraRacerData:
	var smp := TrackGeometry.sample_track_at_s(course, s_val)
	var r := CameraDirector.CameraRacerData.new()
	r.id = r_id
	r.is_player = player_flag
	r.s = s_val
	r.lateral = lateral_val
	r.speed = speed_val
	r.pos = TrackGeometry.world_point_on_track(smp, lateral_val, 0.0)
	r.forward = smp.tangent
	r.up = smp.normal
	r.vel = smp.tangent * speed_val
	return r


func _advance_racer_along_course(
	course: SimTypes.TrackCourseData,
	r: CameraDirector.CameraRacerData,
	dt: float
) -> void:
	r.s = clampf(r.s + r.speed * dt, 0.0, course.total_length)
	var smp := TrackGeometry.sample_track_at_s(course, r.s)
	r.pos = TrackGeometry.world_point_on_track(smp, r.lateral, 0.0)
	r.forward = smp.tangent
	r.up = smp.normal
	r.vel = smp.tangent * r.speed


func run_tests(assert_fn: Callable) -> void:
	_test_custom_rig_offset(assert_fn)
	_test_all_seven_modes_valid(assert_fn)
	_test_custom_anchors_and_motions(assert_fn)
	_test_auto_director_shot_rotation(assert_fn)
	_test_smooth_slide_and_reset(assert_fn)
	_test_racer_state_data_fallback_and_guards(assert_fn)
	_test_title_and_garage_phases(assert_fn)


func _test_custom_rig_offset(assert_fn: Callable) -> void:
	var rig := PresetTypes.CustomCameraRigData.new()
	rig.anchor = "pack"
	rig.motion = "follow"
	rig.side = 8.0
	rig.height = 7.5
	rig.back = 6.0
	rig.fov = 46.0
	rig.orbit_speed = 0.5
	rig.look_ahead = 3.0

	var res := CameraModes.compute_custom_rig_offset(rig, 12.5, 0.9, 2.5)
	assert_fn.call(absf(res.local_side - 8.0) < 1e-6, "Follow custom rig preserves exact side offset")
	assert_fn.call(absf(res.local_height - 7.5) < 1e-6, "Follow custom rig preserves exact height offset")
	assert_fn.call(absf(res.local_back - 8.5) < 1e-6, "Follow custom rig applies pointer zoom to back offset")

	var orbit_rig := PresetTypes.CustomCameraRigData.new()
	orbit_rig.motion = "orbit"
	orbit_rig.side = 6.0
	orbit_rig.height = 7.5
	orbit_rig.back = 8.0
	orbit_rig.orbit_speed = 0.5

	var at_zero := CameraModes.compute_custom_rig_offset(orbit_rig, 0.0, 0.0, 0.0)
	assert_fn.call(absf(at_zero.local_side) < 1e-5, "Orbit at angle 0 places side near 0")
	assert_fn.call(absf(at_zero.local_back - 10.0) < 1e-5, "Orbit at angle 0 places back at radius 10")
	assert_fn.call(absf(at_zero.local_height - 7.5) < 1e-6, "Orbit preserves height")

	var at_quarter := CameraModes.compute_custom_rig_offset(orbit_rig, PI, 0.0, 2.0)
	assert_fn.call(absf(at_quarter.local_side - 12.0) < 1e-5, "Orbit at PI/2 places side at radius 12")
	assert_fn.call(absf(at_quarter.local_back) < 1e-5, "Orbit at PI/2 places back near 0")

	orbit_rig.orbit_speed = 0.0
	var with_pointer := CameraModes.compute_custom_rig_offset(orbit_rig, 10.0, PI, 0.0)
	assert_fn.call(absf(with_pointer.local_side) < 1e-5, "Orbit pointer angle PI places side near 0")
	assert_fn.call(absf(with_pointer.local_back + 10.0) < 1e-5, "Orbit pointer angle PI places back at -10")

	var tight_rig := PresetTypes.CustomCameraRigData.new()
	tight_rig.motion = "orbit"
	tight_rig.side = 1.0
	tight_rig.back = 1.0
	tight_rig.height = 0.5
	var clamped := CameraModes.compute_custom_rig_offset(tight_rig, 0.0, 0.0, -10.0)
	assert_fn.call(absf(clamped.local_height - 1.5) < 1e-6, "Custom rig enforces 1.5m height floor")
	var clamped_radius: float = sqrt(clamped.local_side * clamped.local_side + clamped.local_back * clamped.local_back)
	assert_fn.call(absf(clamped_radius - 3.5) < 1e-5, "Custom rig enforces 3.5m minimum orbit radius")


func _test_all_seven_modes_valid(assert_fn: Callable) -> void:
	var course := _make_test_course()
	var modes := CameraModes.new()
	var rig := PresetTypes.CustomCameraRigData.new()

	for mode_id in DomainTypes.CAMERA_MODES:
		var director := CameraDirector.new()
		var racers: Array = [
			_make_racer(course, "r0", 42.0, -0.5, 22.0, false),
			_make_racer(course, "r1", 39.0, 0.6, 21.0, true),
			_make_racer(course, "r2", 36.0, 0.0, 20.0, false)
		]

		var ctx := CameraModes.CameraFrameContext.new()
		ctx.director = director
		ctx.phase = "playing"
		ctx.camera_mode = mode_id
		ctx.custom_camera = rig
		ctx.course = course
		ctx.racers = racers
		ctx.sorted_now = racers
		ctx.focus_car = racers[1]
		ctx.dt = 1.0 / 60.0

		var pose: CameraModes.CameraPose = null
		var all_frames_valid: bool = true
		for _step_i in range(20):
			ctx.tv_director_clock += ctx.dt
			for r in racers:
				_advance_racer_along_course(course, r, ctx.dt)
			pose = modes.update_camera(ctx)
			if not pose.is_valid() or absf(pose.up.length() - 1.0) > 1e-4:
				all_frames_valid = false
		assert_fn.call(all_frames_valid, "Mode '%s' produces valid finite poses, unit up, and FOV 28..78 across frames" % mode_id)

		var focus_car: CameraDirector.CameraRacerData = racers[0] if mode_id in ["tv", "auto", "front"] else racers[1]
		var look_vec := pose.look_at - pose.position
		assert_fn.call(look_vec.length() > 0.1, "Mode '%s' produces non-zero look vector" % mode_id)
		assert_fn.call(pose.fov >= 28.0 and pose.fov <= 78.0, "Mode '%s' FOV within 28..78" % mode_id)

		if mode_id == "tv":
			assert_fn.call(pose.position.y > focus_car.pos.y + 4.0, "TV camera stays elevated above pack")
		elif mode_id == "chase":
			var offset_dot: float = (pose.position - focus_car.pos).dot(focus_car.forward)
			assert_fn.call(offset_dot < -1.0, "Chase camera stays behind focus car")
		elif mode_id == "front":
			var front_dot: float = (pose.position - focus_car.pos).dot(focus_car.forward)
			assert_fn.call(front_dot > 3.0, "Front hero camera positions ahead of oncoming pack")
		elif mode_id == "hood":
			assert_fn.call(pose.position.distance_to(focus_car.pos) < 2.2, "Hood camera attaches near focus car")
			assert_fn.call(look_vec.normalized().dot(focus_car.forward) > 0.8, "Hood camera looks forward along car heading")

	# Flyby anchor stability and hop behavior
	var fly_dir := CameraDirector.new()
	var fly_car := _make_racer(course, "lead", 30.0, 0.0, 20.0, true)
	var fly_ctx := CameraModes.CameraFrameContext.new()
	fly_ctx.director = fly_dir
	fly_ctx.camera_mode = "flyby"
	fly_ctx.course = course
	fly_ctx.racers = [fly_car]
	fly_ctx.sorted_now = [fly_car]
	fly_ctx.focus_car = fly_car
	fly_ctx.dt = 1.0 / 60.0

	var p1 := modes.update_camera(fly_ctx)
	var anchor_pos_1 := p1.position
	_advance_racer_along_course(course, fly_car, 0.1)
	var p2 := modes.update_camera(fly_ctx)
	assert_fn.call(p2.position.distance_to(anchor_pos_1) < 1e-4, "Flyby holds stationary track-side position while car approaches")

	fly_car.s = fly_dir.flyby_anchor_s + 22.0
	_advance_racer_along_course(course, fly_car, 0.0)
	var p3 := modes.update_camera(fly_ctx)
	assert_fn.call(p3.position.distance_to(anchor_pos_1) > 5.0, "Flyby hops to new forward anchor after car passes > 16m")


func _test_custom_anchors_and_motions(assert_fn: Callable) -> void:
	var course := _make_test_course()
	var modes := CameraModes.new()

	var lead := _make_racer(course, "lead", 120.0, 0.0, 22.0, false)
	var player := _make_racer(course, "player", 40.0, 0.0, 18.0, true)
	var racers: Array = [lead, player]

	# 1. player-car anchor frames player instead of lead
	var dir_player := CameraDirector.new()
	var rig_player := PresetTypes.CustomCameraRigData.new()
	rig_player.anchor = "player-car"
	rig_player.motion = "follow"
	rig_player.side = 5.0
	rig_player.height = 4.0
	rig_player.back = 6.0
	rig_player.fov = 50.0
	rig_player.look_ahead = 2.0

	var ctx := CameraModes.CameraFrameContext.new()
	ctx.director = dir_player
	ctx.camera_mode = "custom"
	ctx.custom_camera = rig_player
	ctx.course = course
	ctx.racers = racers
	ctx.sorted_now = racers
	ctx.focus_car = lead
	ctx.dt = 1.0 / 60.0

	var pose_player := modes.update_camera(ctx)
	assert_fn.call(pose_player.is_valid(), "Custom player-car follow produces valid pose")
	assert_fn.call(pose_player.look_at.distance_to(player.pos) < 8.0, "Custom player-car anchor targets player car")
	assert_fn.call(pose_player.look_at.distance_to(lead.pos) > 35.0, "Custom player-car anchor ignores distant lead car")

	# 2. lead-car anchor frames lead instead of player
	var dir_lead := CameraDirector.new()
	var rig_lead := PresetTypes.CustomCameraRigData.new()
	rig_lead.anchor = "lead-car"
	rig_lead.motion = "follow"
	ctx.director = dir_lead
	ctx.custom_camera = rig_lead
	ctx.focus_car = player
	var pose_lead := modes.update_camera(ctx)
	assert_fn.call(pose_lead.is_valid(), "Custom lead-car follow produces valid pose")
	assert_fn.call(pose_lead.look_at.distance_to(lead.pos) < 8.0, "Custom lead-car anchor targets lead car")

	# 3. pack anchor frames front group (initial anticipation + steady-state velocity-compensated tracking)
	var dir_pack := CameraDirector.new()
	var rig_pack := PresetTypes.CustomCameraRigData.new()
	rig_pack.anchor = "pack"
	rig_pack.motion = "follow"
	ctx.director = dir_pack
	ctx.custom_camera = rig_pack
	var pose_pack := modes.update_camera(ctx)
	assert_fn.call(pose_pack.is_valid(), "Custom pack follow produces valid pose")
	assert_fn.call(pose_pack.look_at.distance_to(lead.pos) < 16.0, "Custom pack anchor frames near front group on frame 1")
	assert_fn.call(pose_pack.look_at.distance_to(player.pos) > 50.0, "Custom pack anchor ignores distant trailing player")
	var pack_lead := _make_racer(course, "pack-lead", 120.0, 0.0, 22.0, false)
	var pack_player := _make_racer(course, "pack-player", 40.0, 0.0, 18.0, true)
	ctx.racers = [pack_lead, pack_player]
	ctx.sorted_now = ctx.racers
	dir_pack.reset()
	for _pf in range(45):
		_advance_racer_along_course(course, pack_lead, ctx.dt)
		_advance_racer_along_course(course, pack_player, ctx.dt)
		pose_pack = modes.update_camera(ctx)
	assert_fn.call(pose_pack.look_at.distance_to(pack_lead.pos) < 6.0, "Custom pack anchor frames front group in steady motion")
	ctx.racers = racers
	ctx.sorted_now = racers

	# 4. track-side anchor holds stationary position until pack passes > 18m
	var dir_side := CameraDirector.new()
	var rig_side := PresetTypes.CustomCameraRigData.new()
	rig_side.anchor = "track-side"
	rig_side.motion = "follow"
	rig_side.side = 7.0
	rig_side.height = 5.0
	ctx.director = dir_side
	ctx.custom_camera = rig_side
	var pose_side_1 := modes.update_camera(ctx)
	var first_anchor := pose_side_1.position
	assert_fn.call(pose_side_1.is_valid(), "Custom track-side produces valid pose")
	lead.s = 122.0
	_advance_racer_along_course(course, lead, 0.0)
	var pose_side_2 := modes.update_camera(ctx)
	assert_fn.call(pose_side_2.position.distance_to(first_anchor) < 1e-4, "Custom track-side remains stationary while pack approaches")
	lead.s = dir_side.custom_track_anchor_s + 22.0
	_advance_racer_along_course(course, lead, 0.0)
	dir_side.smooth_s = lead.s
	var pose_side_3 := modes.update_camera(ctx)
	assert_fn.call(pose_side_3.position.distance_to(first_anchor) > 5.0, "Custom track-side re-anchors after pack passes > 18m")

	# 5. orbit motion rotates smoothly around anchor
	var dir_orbit := CameraDirector.new()
	var rig_orbit := PresetTypes.CustomCameraRigData.new()
	rig_orbit.anchor = "lead-car"
	rig_orbit.motion = "orbit"
	rig_orbit.side = 6.0
	rig_orbit.back = 8.0
	rig_orbit.orbit_speed = 1.0
	ctx.director = dir_orbit
	ctx.custom_camera = rig_orbit
	ctx.tv_director_clock = 0.0
	var orbit_p0 := modes.update_camera(ctx).position
	for _k in range(60):
		ctx.tv_director_clock += 0.025
		modes.update_camera(ctx)
	var orbit_p1 := modes.update_camera(ctx).position
	assert_fn.call(orbit_p0.distance_to(orbit_p1) > 2.0, "Custom orbit motion moves camera smoothly around anchor over time")

	# 6. pass-by motion clamps telephoto FOV and holds stationary post
	var dir_pass := CameraDirector.new()
	var rig_pass := PresetTypes.CustomCameraRigData.new()
	rig_pass.anchor = "lead-car"
	rig_pass.motion = "pass-by"
	rig_pass.fov = 34.0
	ctx.director = dir_pass
	ctx.custom_camera = rig_pass
	var pass_pose := modes.update_camera(ctx)
	assert_fn.call(pass_pose.is_valid(), "Custom pass-by motion produces valid telephoto pose in 28..78")


func _test_auto_director_shot_rotation(assert_fn: Callable) -> void:
	var course := _make_test_course()
	var modes := CameraModes.new()
	var director := CameraDirector.new()
	var car := _make_racer(course, "auto-lead", 20.0, 0.0, 18.0, true)

	var ctx := CameraModes.CameraFrameContext.new()
	ctx.director = director
	ctx.camera_mode = "auto"
	ctx.course = course
	ctx.racers = [car]
	ctx.sorted_now = [car]
	ctx.focus_car = car
	ctx.dt = 1.0 / 60.0

	var seen_shots: Dictionary = {}
	var all_auto_valid: bool = true
	for _i in range(2100):
		ctx.tv_director_clock += ctx.dt
		_advance_racer_along_course(course, car, ctx.dt)
		if car.s > 220.0:
			car.s = 20.0
		var pose := modes.update_camera(ctx)
		if not pose.is_valid():
			all_auto_valid = false
		seen_shots[director.action_shot_index] = true

	assert_fn.call(all_auto_valid, "Auto director stays valid across all 2100 shot-rotation frames")
	assert_fn.call(seen_shots.size() == 4, "Auto director cycles cleanly through all 4 choreographed shots")


func _test_smooth_slide_and_reset(assert_fn: Callable) -> void:
	var course := _make_test_course()
	var modes := CameraModes.new()

	# 1. Direct CameraDirector C1 smooth cross-pack transition (mirrors src/physics/sim.test.ts)
	var c1_dir := CameraDirector.new()
	var c1_racers: Array = [
		_make_racer(course, "c0", 150.0, 0.0, 0.0, false),
		_make_racer(course, "c1", 147.0, 0.5, 0.0, false),
		_make_racer(course, "c2", 65.0, -0.5, 0.0, true)
	]
	var dt: float = 1.0 / 60.0
	var init_g := c1_dir.step_focus(course, c1_racers, dt)
	c1_dir.step_c1_rig(init_g.pos + Vector3(14.0, 10.0, -10.0), init_g.pos, 2.6, 4.0, dt)
	var c1_prev_cam := c1_dir.cam_pos
	(c1_racers[0] as CameraDirector.CameraRacerData).in_ocean = true
	(c1_racers[1] as CameraDirector.CameraRacerData).in_ocean = true

	var c1_max_step: float = 0.0
	for _f in range(180):
		c1_dir.step_focus(course, c1_racers, dt)
		var target_cam := c1_dir.smooth_pos + Vector3(14.0, 10.0, -10.0)
		c1_dir.step_c1_rig(target_cam, c1_dir.smooth_pos, 2.6, 4.0, dt)
		var step_d: float = c1_dir.cam_pos.distance_to(c1_prev_cam)
		if step_d > c1_max_step:
			c1_max_step = step_d
		c1_prev_cam = c1_dir.cam_pos

	assert_fn.call(c1_max_step < 1.2, "C1 director cross-pack glide stays below 1.2m/frame (max=%.3f)" % c1_max_step)
	assert_fn.call(absf(c1_dir.smooth_s - 65.0) < 6.0, "C1 director converges smoothly onto trailing active racer")

	# 2. Full CameraModes TV-mode cross-pack ocean focus glide + safe height + round reset
	var director := CameraDirector.new()
	var racers: Array = [
		_make_racer(course, "r0", 150.0, 0.0, 22.0, false),
		_make_racer(course, "r1", 147.0, 0.5, 22.0, false),
		_make_racer(course, "r2", 65.0, -0.5, 20.0, true)
	]

	var ctx := CameraModes.CameraFrameContext.new()
	ctx.director = director
	ctx.camera_mode = "tv"
	ctx.course = course
	ctx.racers = racers
	ctx.sorted_now = racers
	ctx.focus_car = racers[2]
	ctx.dt = dt

	var init_pose := modes.update_camera(ctx)
	var prev_cam := init_pose.position

	# Front 2 cars splash into ocean simultaneously -> TV camera glides ~84m back without teleporting!
	(racers[0] as CameraDirector.CameraRacerData).in_ocean = true
	(racers[1] as CameraDirector.CameraRacerData).in_ocean = true

	var max_step: float = 0.0
	for _frame in range(180):
		var p := modes.update_camera(ctx)
		var step_dist: float = p.position.distance_to(prev_cam)
		if step_dist > max_step:
			max_step = step_dist
		prev_cam = p.position

	assert_fn.call(max_step < 1.8, "Cross-pack ocean focus transition glides smoothly without snapping (max_step=%.3f)" % max_step)
	assert_fn.call(absf(director.smooth_s - 65.0) < 6.0, "Director converges smoothly onto trailing active racer")

	# Safe camera height above hill crest at s = 85
	var crest_smp := TrackGeometry.sample_track_at_s(course, 85.0)
	var safe_y := CameraDirector.compute_safe_camera_height(course, 85.0, crest_smp.pos.y - 2.0, 4.0)
	assert_fn.call(safe_y >= crest_smp.pos.y + 3.99, "compute_safe_camera_height keeps camera above hill crest deck")

	# Reset on round start places camera directly at new grid with zero snap artifact from s = 200
	director.reset()
	assert_fn.call(not director.initialized and not director.cam_initialized, "Director reset clears initialization flags")
	var start_car := _make_racer(course, "start0", 12.0, 0.0, 0.0, true)
	ctx.racers = [start_car]
	ctx.sorted_now = [start_car]
	ctx.focus_car = start_car
	var round_start_pose := modes.update_camera(ctx)
	assert_fn.call(round_start_pose.is_valid(), "First frame after round reset produces valid pose")
	assert_fn.call(
		round_start_pose.look_at.distance_to(start_car.pos) < 8.0,
		"Round reset snaps frame 1 directly onto new starting grid instead of dragging from old round"
	)


func _test_racer_state_data_fallback_and_guards(assert_fn: Callable) -> void:
	var course := _make_test_course()
	var modes := CameraModes.new()
	var director := CameraDirector.new()

	var r := SimTypes.RacerStateData.new()
	r.id = "dto-0"
	r.name = "DTO Racer"
	r.is_player = true
	r.s = 30.0
	r.lateral = 0.5
	r.speed = 18.0

	var ctx := CameraModes.CameraFrameContext.new()
	ctx.director = director
	ctx.camera_mode = "tv"
	ctx.course = course
	ctx.racers = [r]
	ctx.sorted_now = [r]
	ctx.focus_car = r
	ctx.dt = 1.0 / 60.0

	for mode_id in ["tv", "chase", "hood", "custom"]:
		ctx.camera_mode = mode_id
		var p := modes.update_camera(ctx)
		assert_fn.call(p.is_valid(), "SimTypes.RacerStateData fallback produces valid pose in '%s'" % mode_id)

	# Guard clause test: calling apply_tv_camera when mode is chase does not mutate pose
	ctx.camera_mode = "chase"
	var guard_pose := CameraModes.CameraTargetPose.new()
	guard_pose.cam = Vector3(1.0, 2.0, 3.0)
	guard_pose.look = Vector3(4.0, 5.0, 6.0)
	var shared := CameraModes.GameplaySharedFrame.new()
	modes.apply_tv_camera(ctx, guard_pose, shared)
	assert_fn.call(guard_pose.cam == Vector3(1.0, 2.0, 3.0), "apply_tv_camera early guard protects non-TV mode")


func _test_title_and_garage_phases(assert_fn: Callable) -> void:
	var modes := CameraModes.new()
	var director := CameraDirector.new()
	var ctx := CameraModes.CameraFrameContext.new()
	ctx.director = director
	ctx.title_center = Vector3(10.0, 5.0, 20.0)
	ctx.garage_position = Vector3(0.0, 1.0, 0.0)
	ctx.dt = 1.0 / 60.0

	ctx.phase = "title"
	var title_pose := modes.update_camera(ctx)
	assert_fn.call(title_pose.is_valid(), "Title phase produces valid pose")

	director.reset()
	ctx.phase = "garage"
	var garage_pose := modes.update_camera(ctx)
	assert_fn.call(garage_pose.is_valid(), "Garage phase produces valid pose")
