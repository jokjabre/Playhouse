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
	_test_stage3_car_paint_and_wheel_batching(assert_fn)
	_test_stage3_tight_prop_aabbs_gpu_boosters_and_rgb8_textures(assert_fn)
	_test_60hz_physics_skip_interp_and_collisions(assert_fn)
	_test_60hz_sub_frame_interpolation_no_pause_or_snap(assert_fn)
	_test_remote_receiver_idle_polling_backoff(assert_fn)
	_test_stage4_budgeted_chunk_streaming(assert_fn)
	_test_stage4_low_tier_pack_size_cap(assert_fn)
	_test_stage5_smooth_30_fps_cap(assert_fn)
	_test_stage5_audio_dirty_writes_and_idle_particles(assert_fn)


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
	var ultra := RenderQualityProfile.for_level(3, true)
	assert_fn.call(perf.force_opaque_track, "Performance tier enables force_opaque_track")
	assert_fn.call(is_equal_approx(perf.physics_hz, 60.0), "Performance tier runs 60 Hz physics")
	assert_fn.call(not perf.disable_pose_interp and not ultra.disable_pose_interp, "Performance and ultra-low tiers keep pose interpolation enabled for continuous 60 Hz motion")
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
	var eff_perf_1080: float = scaler.get_effective_viewport_scale(Vector2(1920.0, 1080.0))
	assert_fn.call(
		eff_perf_1080 >= 0.52 and eff_perf_1080 <= 0.55,
		"Low-end 576p cap renders crisp 576p (~0.533x) on 1080p TV performance tier (got %.3f)" % eff_perf_1080
	)
	assert_fn.call(
		scaler.get_effective_viewport_scale(Vector2(3840.0, 2160.0)) <= 0.51,
		"Low-end 4K viewport stays capped <= 0.51x"
	)

	# Stepping to ultra-low (0.48) provides real GPU relief below 576p on 1080p low-end TVs.
	scaler.set_quality_mode("tv-low")
	assert_fn.call(
		is_equal_approx(scaler.get_effective_viewport_scale(Vector2(1920.0, 1080.0)), 0.48),
		"Ultra-low tier renders at 0.48x on 1080p low-end TV"
	)
	scaler.set_quality_mode("auto")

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
	var ripple_tex: ImageTexture = OverSeaEnvironment.get_shared_ripple_texture()
	assert_fn.call(
		ripple_tex != null
		and ripple_tex.get_width() == OverSeaEnvironment.RIPPLE_TEX_SIZE
		and ripple_tex.get_height() == OverSeaEnvironment.RIPPLE_TEX_SIZE
		and ripple_tex.get_image().get_format() == Image.FORMAT_RGB8,
		"Shared seamless ocean ripple texture is 128x128 FORMAT_RGB8"
	)
	assert_fn.call(
		env._ocean_material.get_shader_parameter("ripple_tex") == ripple_tex
		and is_equal_approx(float(env._ocean_material.get_shader_parameter("ripple_enabled")), 1.0),
		"OCEAN_FAST_SHADER binds shared ripple_tex with ripple_enabled=1.0"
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


func _test_stage3_car_paint_and_wheel_batching(assert_fn: Callable) -> void:
	var builder := CarMeshBuilder.new()
	var colors: Array[String] = ["#EF4444", "#2563EB", "#22C55E", "#F59E0B", "#EC4899", "#06B6D4"]
	var accents: Array[String] = ["#FFFFFF", "#FACC15", "#0F172A", "#E2E8F0", "#38BDF8", "#FB7185"]
	var liveries: Array[String] = ["clean", "rally-stripes", "flames", "checkered", "police", "fire-rescue"]
	var racers: Array[StartingGrid.GridRacerState] = []
	for i in range(6):
		var r := StartingGrid.GridRacerState.new()
		var c := CarPresets.default_player_car()
		c.chassis = "twin-mill"
		c.paint_hex = colors[i]
		c.accent_hex = accents[i]
		c.livery = liveries[i]
		r.customization = c
		racers.append(r)

	builder.setup_pack(racers)
	assert_fn.call(
		builder.get_paint_batch_count() == 1,
		"6 differently-colored & liveried cars of same chassis collapse into 1 instanced paint batch (got %d)" % builder.get_paint_batch_count()
	)
	assert_fn.call(
		builder._wheels_mm != null and builder._wheels_mm.multimesh.mesh.get_surface_count() == 1,
		"Car wheel mesh is merged into 1 single draw surface via CAR_WHEEL_SHADER"
	)
	builder.teardown()
	builder.free()


func _test_stage3_tight_prop_aabbs_gpu_boosters_and_rgb8_textures(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("roller-coaster", "random", 7777, 1, 4)
	var renderer := TrackChunkRenderer.new()
	renderer.setup_course(course, PhysicsConfig.get_default_config(), "day")
	var mats: TrackMaterials = renderer.get_materials()

	assert_fn.call(mats.booster_pad_mat is ShaderMaterial, "Booster chevron pad uses GPU ShaderMaterial")
	assert_fn.call(mats.booster_roller_mat is ShaderMaterial, "Booster rollers use GPU vertex-spin ShaderMaterial")
	assert_fn.call(
		mats.track_tex != null
		and mats.track_tex.get_width() == 128
		and mats.track_tex.get_height() == 64
		and mats.track_tex.get_image().get_format() == Image.FORMAT_RGB8,
		"Track deck procedural texture is compact 128x64 FORMAT_RGB8"
	)
	assert_fn.call(
		mats.jump_lip_tex != null and mats.jump_lip_tex.get_image().get_format() == Image.FORMAT_RGB8
		and mats.checkered_tex != null and mats.checkered_tex.get_image().get_format() == Image.FORMAT_RGB8,
		"Jump lip and finish banner procedural textures use FORMAT_RGB8"
	)
	assert_fn.call(
		renderer._pylons_mm != null and renderer._pylons_mm.custom_aabb.size.length() < 4000.0,
		"Populated prop MultiMesh computes tight world custom_aabb instead of 16km global AABB"
	)
	assert_fn.call(
		renderer._booster_rollers_mm != null and renderer._booster_rollers_mm.multimesh.use_custom_data,
		"Booster roller MultiMesh uses per-instance custom_data for GPU spin direction"
	)
	renderer.teardown()
	renderer.free()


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


func _test_60hz_sub_frame_interpolation_no_pause_or_snap(assert_fn: Callable) -> void:
	var perf := RenderQualityProfile.for_level(2, true)
	var director := ShowDirector.new(77)
	director.initialize()
	director.set_sim_speed(0.78)
	director.set_physics_hz(perf.physics_hz)
	director.set_max_physics_substeps(perf.max_physics_substeps)
	director.set_pose_interpolation_enabled(not perf.disable_pose_interp)

	# Warm past launch so cars are cruising down the track cleanly.
	for _w in range(90):
		director.step(1.0 / 60.0, 16.0 / 9.0)

	var lead := director.racers[0] as StartingGrid.GridRacerState
	var prev_buf := director.get_prev_poses()
	var init_alpha := director.get_interp_alpha()
	var prev_rendered := Vector3(prev_buf[0], prev_buf[1], prev_buf[2]).lerp(lead.pos, init_alpha)

	var zero_step_frames: int = 0
	var cam_desync_count: int = 0
	var min_step_dist: float = INF
	var max_adj_ratio: float = 1.0
	var prev_step_dist: float = -1.0
	for _f in range(40):
		director.step(1.0 / 60.0, 16.0 / 9.0)
		var alpha: float = director.get_interp_alpha()
		var cam_alpha: float = director._cam_interp.interp_alpha
		var steps_run: int = director.get_last_sub_steps_run()
		if steps_run == 0:
			zero_step_frames += 1
		if not is_equal_approx(cam_alpha, alpha):
			cam_desync_count += 1
		prev_buf = director.get_prev_poses()
		var prev_pos := Vector3(prev_buf[0], prev_buf[1], prev_buf[2])
		var rendered_pos := prev_pos.lerp(lead.pos, alpha)
		var step_dist: float = rendered_pos.distance_to(prev_rendered)
		min_step_dist = minf(min_step_dist, step_dist)
		if prev_step_dist > 0.0:
			var ratio: float = maxf(step_dist, prev_step_dist) / maxf(1e-5, minf(step_dist, prev_step_dist))
			max_adj_ratio = maxf(max_adj_ratio, ratio)
		prev_step_dist = step_dist
		prev_rendered = rendered_pos

	assert_fn.call(zero_step_frames >= 5, "sim_speed=0.78 at 60 Hz produces 0-substep frames (~20%% of frames, got %d)" % zero_step_frames)
	assert_fn.call(cam_desync_count == 0, "Camera interp_alpha matches car interp_alpha on all frames including 0-substep frames")
	assert_fn.call(min_step_dist > 0.05, "Rendered car never stalls on 0-substep frames (min_step=%.4fm)" % min_step_dist)
	assert_fn.call(max_adj_ratio < 1.15, "Adjacent frames advance uniformly across 0-substep transitions without pause-then-snap (max_adj_ratio=%.3f)" % max_adj_ratio)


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


func _test_stage4_budgeted_chunk_streaming(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("endless-no-finish", "random", 202604, 1, 4)
	assert_fn.call(course.is_endless_demo, "endless-no-finish preset creates an endless streaming course")
	var renderer := TrackChunkRenderer.new()
	renderer.setup_course(course, PhysicsConfig.get_default_config(), "day")
	var initial_chunks: int = renderer.get_active_chunk_count()
	assert_fn.call(initial_chunks > 0 and renderer.get_pending_chunk_count() == 0, "setup_course builds initial chunks synchronously with 0 pending")

	# Advance far enough ahead that EndlessStream emits multiple new chunks at once.
	var emitted := EndlessStream.advance_endless_course(course, course.total_length + 320.0)
	assert_fn.call(emitted.size() >= 2, "EndlessStream emits multiple chunks when advancing far ahead (got %d)" % emitted.size())

	# Stage 4.2: sync_with_course(course, 1) builds at most 1 chunk immediately and queues the rest.
	renderer.sync_with_course(course, 1)
	var pending_after_sync: int = renderer.get_pending_chunk_count()
	assert_fn.call(
		pending_after_sync == emitted.size() - 1,
		"Budgeted sync builds 1 chunk immediately and queues remaining %d (got pending=%d)" % [emitted.size() - 1, pending_after_sync]
	)

	# Each update_visuals() frame drains at most 1 queued chunk.
	var before_drain: int = renderer.get_pending_chunk_count()
	renderer.update_visuals(1.0 / 60.0, 1.0)
	assert_fn.call(
		renderer.get_pending_chunk_count() == maxi(0, before_drain - 1),
		"update_visuals drains exactly 1 queued chunk per frame"
	)

	var safety: int = 0
	while renderer.get_pending_chunk_count() > 0 and safety < 32:
		renderer.update_visuals(1.0 / 60.0, 1.0)
		safety += 1
	assert_fn.call(
		renderer.get_pending_chunk_count() == 0
		and renderer.get_active_chunk_count() == TrackGeometry.get_chunks(course).size(),
		"All queued endless chunks finish draining cleanly across subsequent frames"
	)
	renderer.teardown()
	renderer.free()


func _test_stage4_low_tier_pack_size_cap(assert_fn: Callable) -> void:
	var high_p := RenderQualityProfile.for_level(0, true)
	var bal_p := RenderQualityProfile.for_level(1, true)
	var perf_p := RenderQualityProfile.for_level(2, true)
	var ultra_p := RenderQualityProfile.for_level(3, true)
	assert_fn.call(
		high_p.max_active_cars == 16 and bal_p.max_active_cars == 16
		and perf_p.max_active_cars == 10 and ultra_p.max_active_cars == 8,
		"RenderQualityProfile sets max_active_cars tiers (16 / 16 / 10 / 8)"
	)

	var director := ShowDirector.new(991)
	var stress_preset := PresetLoader.get_default_factory_preset()
	stress_preset.car_count = 16

	director.set_max_active_cars(ultra_p.max_active_cars)
	director.initialize(stress_preset)
	assert_fn.call(
		director.racers.size() == 8,
		"Ultra-low pack cap clamps 16-car stress preset to 8 racers (got %d)" % director.racers.size()
	)

	director.set_max_active_cars(perf_p.max_active_cars)
	director.reset_round()
	assert_fn.call(
		director.racers.size() == 10,
		"Performance pack cap clamps 16-car stress preset to 10 racers (got %d)" % director.racers.size()
	)

	var normal_preset := PresetLoader.get_default_factory_preset()
	normal_preset.car_count = 6
	director.set_max_active_cars(ultra_p.max_active_cars)
	director.load_preset(normal_preset)
	assert_fn.call(
		director.racers.size() == 6,
		"6-car shows remain untouched by 8-car ultra-low pack cap (got %d)" % director.racers.size()
	)


func _test_stage5_smooth_30_fps_cap(assert_fn: Callable) -> void:
	var scaler := TvPerfScaler.new()
	scaler.set_mobile_tv_mode(true)
	assert_fn.call(scaler.get_fps_cap() == TvPerfScaler.FPS_CAP_OFF, "TvPerfScaler defaults to uncapped 60 FPS")

	var cap_events: Array[int] = []
	scaler.fps_cap_changed.connect(func(c: int) -> void:
		cap_events.append(c)
	)

	var applied: int = scaler.set_fps_cap(30)
	assert_fn.call(applied == 30 and scaler.get_fps_cap() == 30, "set_fps_cap(30) enables Smooth 30 mode")
	assert_fn.call(cap_events.size() == 1 and cap_events[0] == 30, "set_fps_cap(30) emits fps_cap_changed(30)")

	# Feed 5 seconds of steady 30 FPS frames (33.3ms each) -> must NOT drop quality or trigger hitch guard!
	var start_lvl: int = scaler.get_level_index()
	for _i in range(150):
		scaler.step_frame_delta(1.0 / 30.0)
	assert_fn.call(
		scaler.get_level_index() == start_lvl,
		"Steady 30 FPS frames under Smooth 30 cap do not falsely trigger Auto quality drops"
	)

	# Profiler overlay Cap button toggles 0 -> 30 -> 0 cleanly.
	var overlay := PerfProfilerOverlay.new()
	overlay.open_profiler(true)
	var overlay_caps: Array[int] = []
	overlay.fps_cap_selected.connect(func(c: int) -> void:
		overlay_caps.append(c)
	)
	overlay.focus_button(PerfProfilerOverlay.BTN_FPS_CAP)
	overlay.handle_navigation_input("ui_accept")
	assert_fn.call(
		overlay.get_selected_fps_cap() == 30 and overlay_caps.size() == 1 and overlay_caps[0] == 30,
		"PerfProfilerOverlay Cap button toggles Smooth 30 on"
	)
	overlay.handle_navigation_input("ui_accept")
	assert_fn.call(
		overlay.get_selected_fps_cap() == 0 and overlay_caps.size() == 2 and overlay_caps[1] == 0,
		"PerfProfilerOverlay Cap button toggles Smooth 30 back off to 60"
	)
	overlay.free()

	scaler.set_fps_cap(0)
	assert_fn.call(scaler.get_fps_cap() == 0, "set_fps_cap(0) restores uncapped 60 FPS")
	scaler.free()


func _test_stage5_audio_dirty_writes_and_idle_particles(assert_fn: Callable) -> void:
	var engine := SoundEngine.new()
	engine._setup_players()
	engine.set_muted(true)
	var writes_after_mute: int = engine.get_audio_param_write_count()
	for _i in range(30):
		engine.step_audio(1.0 / 60.0)
	assert_fn.call(
		engine.get_audio_param_write_count() == writes_after_mute,
		"Muted SoundEngine performs zero redundant AudioStreamPlayer property writes across 30 frames"
	)

	engine.set_muted(false)
	engine.update_rolling(28.0, false, 1.0, true, 0.0)
	# Settle smoothing to steady-state speed.
	for _j in range(60):
		engine.step_audio(1.0 / 60.0)
	var writes_steady: int = engine.get_audio_param_write_count()
	for _k in range(20):
		engine.step_audio(1.0 / 60.0)
	assert_fn.call(
		engine.get_audio_param_write_count() == writes_steady,
		"Steady-state SoundEngine skips redundant pitch/dB writes when below audible epsilon"
	)

	engine.set_use_stop_instead_of_pause(true)
	assert_fn.call(
		engine.is_using_stop_instead_of_pause(),
		"SoundEngine web-safe stop-instead-of-pause mode can be enabled"
	)
	engine.set_paused(true)
	engine.step_audio(1.0 / 60.0)
	var roll_player := engine.get_node_or_null("RollLoopPlayer") as AudioStreamPlayer
	assert_fn.call(
		roll_player != null and not roll_player.stream_paused,
		"SoundEngine web-safe mode never sets stream_paused on loop players"
	)
	engine.free()

	var pool := ParticlePool.new()
	assert_fn.call(
		not pool.get_multimesh_instance().visible,
		"ParticlePool hides MultiMeshInstance3D when zero particles are active"
	)
	pool.emit_spark(Vector3.ZERO, Vector3.UP)
	assert_fn.call(
		pool.get_multimesh_instance().visible and pool.get_active_count() > 0,
		"ParticlePool shows MultiMeshInstance3D when particles are emitted"
	)
	pool.clear()
	assert_fn.call(
		not pool.get_multimesh_instance().visible and pool.get_active_count() == 0,
		"ParticlePool hides MultiMeshInstance3D again on clear()"
	)
	pool.free()

