extends RefCounted
## Regression & verification tests for APK Performance Optimization Stages 1, 2, and 4.3:
## Hardware-aware TV boot defaults & 720p cap, opaque track toggle, fast unshaded ocean shader,
## 60 Hz physics step + pose-interp bypass, single SpatialIndex substep reuse, and RemoteReceiver backoff.


class _MockAvailableTransport extends FirebaseRestClient.HttpTransport:
	func is_available() -> bool:
		return true

	func request(
		_method: int,
		_url: String,
		_headers: PackedStringArray,
		_body: String,
		on_complete: Callable
	) -> void:
		on_complete.call(FirebaseRestClient.HttpResponse.make_ok(200, "{}"))


func run_tests(assert_fn: Callable) -> void:
	_test_low_end_tv_hardware_detection_and_720p_cap(assert_fn)
	_test_track_opaque_override_and_restore(assert_fn)
	_test_ocean_fast_shader_and_sky_dome_bounds(assert_fn)
	_test_60hz_physics_skip_interp_and_collisions(assert_fn)
	_test_remote_receiver_idle_polling_backoff(assert_fn)


func _test_low_end_tv_hardware_detection_and_720p_cap(assert_fn: Callable) -> void:
	assert_fn.call(
		RenderQualityProfile.is_low_end_tv_hardware("Mali-G52", 4),
		"Mali-G52 4-core TV detected as low-end TV hardware"
	)
	assert_fn.call(
		RenderQualityProfile.is_low_end_tv_hardware("Mali-G31 MP2", 4),
		"Mali-G31 4-core TV detected as low-end TV hardware"
	)
	assert_fn.call(
		not RenderQualityProfile.is_low_end_tv_hardware("Apple M2", 8),
		"8-core modern desktop GPU not flagged as low-end TV hardware"
	)
	assert_fn.call(
		RenderQualityProfile.recommended_start_level(true, "Mali-G52", 4) == 2,
		"Low-end mobile TV recommends starting directly at performance tier (level 2)"
	)
	assert_fn.call(
		RenderQualityProfile.recommended_start_level(false, "Mali-G52", 4) == 0,
		"Non-mobile desktop starts at high tier (level 0)"
	)

	var perf := RenderQualityProfile.for_level(2, true)
	assert_fn.call(perf.force_opaque_track, "Performance tier enables force_opaque_track")
	assert_fn.call(is_equal_approx(perf.physics_hz, 60.0), "Performance tier runs 60 Hz physics")
	assert_fn.call(perf.disable_pose_interp, "Performance tier disables pose interpolation")
	assert_fn.call(perf.positional_shadow_atlas_size == 0, "Positional shadow atlas disabled on performance tier")
	assert_fn.call(not perf.shadows_enabled and perf.msaa_3d == Viewport.MSAA_DISABLED, "Performance tier disables shadows and MSAA")

	var high_tv := RenderQualityProfile.for_level(0, true)
	assert_fn.call(high_tv.msaa_3d == Viewport.MSAA_DISABLED, "Mobile TV high tier defaults MSAA to disabled")
	assert_fn.call(high_tv.positional_shadow_atlas_size == 0, "Mobile TV high tier keeps positional shadow atlas at 0")
	assert_fn.call(high_tv.directional_shadow_atlas_size == 1024, "Mobile TV high tier uses 1024 directional shadow atlas")

	var scaler := TvPerfScaler.new()
	scaler.set_mobile_tv_mode(true)
	scaler.set_low_end_tv_mode(true)
	assert_fn.call(scaler.is_low_end_tv_mode(), "set_low_end_tv_mode enables low-end mode on mobile TV")
	assert_fn.call(scaler.get_level_index() == 2, "Low-end mobile TV scaler boots directly at level 2 (performance)")
	assert_fn.call(
		scaler.get_effective_viewport_scale(Vector2(1920.0, 1080.0)) <= 0.51,
		"Low-end 720p cap brings 1080p performance tier scale down to ~0.50x"
	)

	# Sustained 60 FPS should NOT climb back up to High/Balanced past _start_level_index (2).
	for _i in range(40):
		scaler.step_fps_sample(60.0, 0.25)
	assert_fn.call(scaler.get_level_index() >= 2, "Low-end TV auto recovery never climbs past performance start ceiling")
	scaler.free()


func _test_track_opaque_override_and_restore(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("rainbow-oval", "random", 12345, 1, 4)
	var renderer := TrackChunkRenderer.new()
	var cfg := PhysicsConfig.get_default_config()
	cfg.transparent_track = true
	cfg.transparent_loops = true
	cfg.transparent_rails = true

	renderer.setup_course(course, cfg, "day")
	renderer.apply_quality_profile(RenderQualityProfile.for_level(0, false))
	var mats: TrackMaterials = renderer.get_materials()
	assert_fn.call(mats != null, "TrackChunkRenderer builds TrackMaterials")
	assert_fn.call(
		mats.track_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,
		"High tier preserves translucent rainbow track"
	)

	renderer.apply_quality_profile(RenderQualityProfile.for_level(2, true))
	assert_fn.call(
		mats.track_mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
		and mats.track_mat.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		and mats.track_mat.cull_mode == BaseMaterial3D.CULL_BACK,
		"Performance/ultra-low tier forces opaque track + opaque depth draw + backface culling for Early-Z"
	)

	renderer.apply_quality_profile(RenderQualityProfile.for_level(0, false))
	assert_fn.call(
		mats.track_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA,
		"Switching back to High tier restores desired translucent track"
	)
	renderer.free()


func _test_ocean_fast_shader_and_sky_dome_bounds(assert_fn: Callable) -> void:
	assert_fn.call(SkyDome.DOME_RADIUS < 1400.0, "SkyDome radius fits inside tightened 1400m Camera3D far plane")

	var course := TrackGenerator.resolve_course("rainbow-oval", "random", 54321, 1, 4)
	var env := OverSeaEnvironment.new()
	env.setup_environment(course, "day", PhysicsConfig.get_default_config())

	env.apply_quality_profile(RenderQualityProfile.for_level(2, true))
	assert_fn.call(
		env._ocean_material.shader == OverSeaEnvironment.OCEAN_FAST_SHADER,
		"Performance/ultra-low profile swaps ocean to unshaded OCEAN_FAST_SHADER"
	)
	assert_fn.call(
		env._ocean_plane_mesh.subdivide_width == OverSeaEnvironment.OCEAN_SUBDIVISIONS_LOW,
		"Performance/ultra-low profile lowers ocean mesh subdivisions to OCEAN_SUBDIVISIONS_LOW"
	)

	env.apply_quality_profile(RenderQualityProfile.for_level(0, false))
	assert_fn.call(
		env._ocean_material.shader == OverSeaEnvironment.OCEAN_SHADER,
		"High desktop profile restores full PBR OCEAN_SHADER"
	)
	assert_fn.call(
		env._ocean_plane_mesh.subdivide_width == OverSeaEnvironment.OCEAN_SUBDIVISIONS,
		"High desktop profile restores OCEAN_SUBDIVISIONS mesh density"
	)

	env.teardown_environment()
	env.free()


func _test_60hz_physics_skip_interp_and_collisions(assert_fn: Callable) -> void:
	var director := ShowDirector.new(42)
	director.initialize()
	director.set_physics_hz(60.0)
	director.set_pose_interpolation_enabled(false)

	var ok_all_finite: bool = true
	for _i in range(120):
		var pose := director.step(1.0 / 60.0, 16.0 / 9.0)
		if not pose.is_valid():
			ok_all_finite = false
			break
		if not is_equal_approx(director.get_interp_alpha(), 1.0):
			ok_all_finite = false
			break

	assert_fn.call(ok_all_finite, "60 Hz physics with pose interpolation disabled produces valid camera & alpha=1.0 over 120 frames")
	assert_fn.call(is_equal_approx(director.get_physics_hz(), 60.0), "ShowDirector exposes active 60.0 physics Hz")
	assert_fn.call(director.racers.size() > 0 and director.racers[0].s > 5.0, "Racers advance smoothly down track at 60 Hz physics")

	# Verify single-SpatialIndex substep still resolves overlapping pack collisions accurately.
	var cfg := PhysicsConfig.get_default_config()
	var course := director.course
	var sim := SimulationStep.new()
	var r0 := director.racers[0] as StartingGrid.GridRacerState
	var r1 := director.racers[1] as StartingGrid.GridRacerState
	r0.waiting_to_start = false
	r1.waiting_to_start = false
	r0.s = 20.0
	r1.s = 20.0
	r0.lateral = 0.0
	r1.lateral = 0.1
	var p := SimulationStep.SubStepParams.new()
	p.racers = [r0, r1]
	p.course = course
	p.physics_config = cfg
	p.sub_dt = 1.0 / 60.0
	sim.step_sub_step(p)
	var dist: float = sqrt((r0.s - r1.s) * (r0.s - r1.s) + (r0.lateral - r1.lateral) * (r0.lateral - r1.lateral))
	assert_fn.call(dist > 0.25, "Single-SpatialIndex substep separates overlapping racers")


func _test_remote_receiver_idle_polling_backoff(assert_fn: Callable) -> void:
	var cfg := FirebaseRestClient.FirebaseConfig.new()
	cfg.project_id = "demo-project"
	cfg.api_key = "demo-key"
	var transport := _MockAvailableTransport.new()
	var client := FirebaseRestClient.new(cfg, transport)
	var recv := RemoteReceiver.new(client)
	recv.start()
	recv.status = RemoteReceiver.STATUS_CONNECTED

	assert_fn.call(not recv.is_client_active(), "RemoteReceiver starts with _client_active == false")
	assert_fn.call(
		is_equal_approx(recv.get_effective_poll_interval_sec(), RemoteReceiver.POLL_INTERVAL_SEC),
		"RemoteReceiver polls at 0.75s during initial connect grace window"
	)

	# Simulate 9 seconds without any phone remote commands -> backs off to 4.0s idle polling.
	recv.step(RemoteReceiver.IDLE_BACKOFF_AFTER_SEC + 1.0)
	assert_fn.call(
		is_equal_approx(recv.get_effective_poll_interval_sec(), RemoteReceiver.IDLE_POLL_INTERVAL_SEC),
		"Idle RemoteReceiver backs off to 4.0s polling after grace window"
	)

	recv.process_room_document({
		"lastCommand": {
			"id": "cmd-backoff-test-1",
			"type": "next-show",
		},
	})
	assert_fn.call(recv.is_client_active(), "Receiving a remote command marks RemoteReceiver active")
	assert_fn.call(
		is_equal_approx(recv.get_effective_poll_interval_sec(), RemoteReceiver.POLL_INTERVAL_SEC),
		"Active RemoteReceiver snaps polling back to responsive 0.75s"
	)

	recv.set_client_active(false)
	assert_fn.call(
		is_equal_approx(recv.get_effective_poll_interval_sec(), RemoteReceiver.IDLE_POLL_INTERVAL_SEC),
		"Deactivating phone client returns polling to idle 4.0s backoff"
	)
