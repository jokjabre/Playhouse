extends RefCounted
## Performance & modularity regression tests for Playhouse TV Godot 4.4 optimizations:
## RenderQualityProfile, TvPerfScaler stutter/4K scaling, block-rate SoundEngine DSP,
## TrackMaterials/TrackChunkRenderer caching & chunked frustum culling, CarMeshBuilder
## quality toggles, OverSeaEnvironment shadow snapping, ParticlePool budgeting, and
## FixedStep spiral-of-death protection.


func run_tests(assert_fn: Callable) -> void:
	_test_quality_profiles_and_4k_budget(assert_fn)
	_test_perf_scaler_hitch_detection(assert_fn)
	_test_sound_engine_block_dsp(assert_fn)
	_test_track_caching_and_chunked_culling(assert_fn)
	_test_car_livery_and_quality_profile(assert_fn)
	_test_environment_quality_and_shadow_snapping(assert_fn)
	_test_particle_pool_budget_and_swap(assert_fn)
	_test_fixed_step_substep_cap(assert_fn)


func _test_quality_profiles_and_4k_budget(assert_fn: Callable) -> void:
	var high := RenderQualityProfile.for_level(0, false)
	var mobile_high := RenderQualityProfile.for_level(0, true)
	var balanced := RenderQualityProfile.for_level(1, true)
	var perf := RenderQualityProfile.for_level(2, true)
	var ultra := RenderQualityProfile.for_level(3, true)

	assert_fn.call(high.tier_name == RenderQualityProfile.TIER_HIGH, "level 0 should be high tier")
	assert_fn.call(high.shadows_enabled and high.glow_enabled and high.clearcoat_enabled, "desktop high should enable full effects")
	assert_fn.call(not mobile_high.glow_enabled and not mobile_high.clearcoat_enabled, "mobile TV high should disable expensive glow/clearcoat")
	assert_fn.call(balanced.tier_name == RenderQualityProfile.TIER_BALANCED, "level 1 should be balanced")
	assert_fn.call(perf.tier_name == RenderQualityProfile.TIER_PERFORMANCE and not perf.shadows_enabled, "level 2 should disable shadows")
	assert_fn.call(ultra.tier_name == RenderQualityProfile.TIER_ULTRA_LOW and ultra.env_detail_level == 0, "level 3 should be ultra-low with env_detail 0")
	assert_fn.call(ultra.max_physics_substeps <= perf.max_physics_substeps and perf.max_physics_substeps <= high.max_physics_substeps, "substep caps should tighten across lower tiers")
	assert_fn.call(ultra.particle_budget_scale < balanced.particle_budget_scale and balanced.particle_budget_scale < high.particle_budget_scale, "particle budget should scale down monotonically")

	# 4K TV (3840x2160) should be capped to 1080p 3D pixel budget (scale ~0.50).
	var scale_4k: float = RenderQualityProfile.compute_effective_scale(Vector2(3840.0, 2160.0), 1.0)
	assert_fn.call(scale_4k <= 0.51 and scale_4k >= 0.45, "4K TV 3D scale should cap near 0.50 (1080p pixel budget)")
	var scale_1080p: float = RenderQualityProfile.compute_effective_scale(Vector2(1920.0, 1080.0), 1.0)
	assert_fn.call(absf(scale_1080p - 1.0) < 0.001, "1080p TV should remain at 1.0 base scale")


func _test_perf_scaler_hitch_detection(assert_fn: Callable) -> void:
	var scaler := TvPerfScaler.new()
	scaler.set_mobile_tv_mode(true)
	var emitted_profiles: Array = []
	scaler.quality_profile_changed.connect(func(p: RenderQualityProfile) -> void:
		emitted_profiles.append(p)
	)

	var eff_4k: float = scaler.get_effective_viewport_scale(Vector2(3840.0, 2160.0))
	assert_fn.call(eff_4k <= 0.51, "TvPerfScaler mobile TV mode should cap 4K viewport scale")

	# Warm up for > 2.0s at smooth 60 FPS (16.6ms frames).
	for _i in range(130):
		scaler.step_frame_delta(1.0 / 60.0)
	assert_fn.call(scaler.get_level_index() == 0, "smooth 60fps should stay at level 0")

	# Inject 6 stutter frames (> 32ms each) inside hitch window -> should step down quickly.
	for _j in range(6):
		scaler.step_frame_delta(0.042)
	assert_fn.call(scaler.get_level_index() >= 1, "repeated >32ms hitches should trigger rapid downscale")
	assert_fn.call(not emitted_profiles.is_empty(), "downscale should emit quality_profile_changed")
	scaler.free()


func _test_sound_engine_block_dsp(assert_fn: Callable) -> void:
	var se := SoundEngine.new()
	se.set_muted(false)
	se.set_paused(false)

	# Silence fast-path when rolling inactive and no SFX/siren active.
	se.update_rolling(0.0, false, 1.0, false, 0.0)
	var is_silent: bool = se.synthesize_chunk(256)
	assert_fn.call(is_silent, "idle audio should take O(1) silence fast-path")

	# Active rolling + booster SFX + siren should produce finite non-zero stereo audio quickly.
	se.set_siren_mode("continuous")
	se.update_rolling(26.0, false, 1.8, true, 0.6)
	se.update_siren(0.016, true, "police", 26.0)
	se.play_booster_blast()

	var t0: int = Time.get_ticks_usec()
	var peak: float = 0.0
	var all_finite: bool = true
	var any_active: bool = false
	# Synthesize ~1.0 second of audio (86 chunks x 256 frames = 22,016 frames).
	for _c in range(86):
		var silent_now: bool = se.synthesize_chunk(256)
		if not silent_now:
			any_active = true
			var frames: PackedVector2Array = se.get_last_chunk_buffer()
			for k in range(0, frames.size(), 16):
				var v: Vector2 = frames[k]
				if not is_finite(v.x) or not is_finite(v.y):
					all_finite = false
				peak = maxf(peak, maxf(absf(v.x), absf(v.y)))
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0

	assert_fn.call(any_active, "active rolling+siren+SFX must synthesize non-silent blocks")
	assert_fn.call(all_finite, "block DSP output must be finite")
	assert_fn.call(peak > 0.01 and peak <= 1.0, "active block DSP should emit bounded non-zero stereo signal")
	assert_fn.call(elapsed_ms < 120.0, "1s of block DSP should synthesize well under 120ms (took %.2fms)" % elapsed_ms)

	# Quality profile frame cap should apply cleanly.
	var ultra := RenderQualityProfile.for_level(3, true)
	se.apply_quality_profile(ultra)
	assert_fn.call(se.get_max_frames_per_tick() == ultra.audio_max_frames_per_tick, "SoundEngine should apply profile audio frame cap")
	se.free()


func _test_track_caching_and_chunked_culling(assert_fn: Callable) -> void:
	TrackMaterials.clear_texture_caches()
	var cfg := PhysicsConfig.get_default_config()
	var mats_a := TrackMaterials.new(4, "#E87A3E")
	var mats_b := TrackMaterials.new(4, "#E87A3E")
	cfg.visual_track_color = "#E87A3E"
	mats_a.apply_visuals(cfg, "day", 4)
	mats_b.apply_visuals(cfg, "day", 4)
	assert_fn.call(TrackMaterials.get_static_texture_build_count() == 3, "3 static prop textures should build once and reuse across TrackMaterials instances")
	assert_fn.call(TrackMaterials.get_track_texture_build_count() == 1, "identical track deck color+lanes should hit texture cache")
	cfg.visual_track_color = "#22D3EE"
	mats_b.apply_visuals(cfg, "day", 4)
	assert_fn.call(TrackMaterials.get_track_texture_build_count() == 2, "distinct track deck color should build once and cache")

	var course := TrackGenerator.resolve_course("grand-prix", "random", 4242, 1, 4, null)
	var renderer := TrackChunkRenderer.new()
	renderer.setup_course(course, cfg, "day")
	var chunk_count: int = renderer.get_active_chunk_count()
	assert_fn.call(chunk_count > 1, "finite course should split into multiple chunks for frustum culling (got %d)" % chunk_count)
	var child_count_first: int = renderer.get_child_count()

	# Re-running setup_course for a new round should reuse persistent MultiMesh nodes rather than leaking/churning.
	var course2 := TrackGenerator.resolve_course("mega-loop-canyon", "random", 9999, 2, 4, null)
	renderer.setup_course(course2, cfg, "sunset")
	assert_fn.call(renderer.get_active_chunk_count() > 1, "second finite round should also render in spatial chunks")
	assert_fn.call(renderer.get_child_count() >= child_count_first - 8 and renderer.get_child_count() <= child_count_first + 8, "persistent MultiMesh nodes should be reused across rounds")

	var perf := RenderQualityProfile.for_level(2, true)
	renderer.apply_quality_profile(perf)
	renderer.teardown()
	renderer.free()


func _test_car_livery_and_quality_profile(assert_fn: Callable) -> void:
	CarLiveryTexture.clear_cache()
	var t0: int = Time.get_ticks_usec()
	var tex := CarLiveryTexture.get_livery_texture("flames", "#ff3b1f", "#ffe14a")
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_fn.call(tex != null and tex.get_width() == 256, "flames livery texture should generate 256x256 texture")
	assert_fn.call(elapsed_ms < 80.0, "optimized flames livery should build quickly (took %.2fms)" % elapsed_ms)

	var catalog := PresetLoader.load_catalog()
	var preset := catalog.builtin_presets[0]
	var course := TrackGenerator.resolve_course(preset.track_style_id, "random", 777, 1, preset.physics.track_lanes, null)
	var rng := DeterministicRng.new(777)
	var racers := StartingGrid.build_starting_grid(course, preset, rng)

	var builder := CarMeshBuilder.new()
	builder.setup_pack(racers, preset.physics, "day")
	var low_prof := RenderQualityProfile.for_level(2, true)
	builder.apply_quality_profile(low_prof)
	assert_fn.call(builder._shadow_proxy_mm != null and not builder._shadow_proxy_mm.visible, "performance profile should hide car shadow proxy MultiMesh")
	var high_prof := RenderQualityProfile.for_level(0, false)
	builder.apply_quality_profile(high_prof)
	assert_fn.call(builder._shadow_proxy_mm.visible, "high profile should restore car shadow proxy MultiMesh")
	builder.teardown()
	builder.free()


func _test_environment_quality_and_shadow_snapping(assert_fn: Callable) -> void:
	var env := OverSeaEnvironment.new()
	var course := TrackGenerator.resolve_course("grand-prix", "random", 1234, 1, 4, null)
	var cfg := PhysicsConfig.get_default_config()
	env.setup_environment(course, "day", cfg)

	# Snap sun focus to 5m grid: tiny jitter (<1m) must not dirty sun transform.
	env.update_sun_target(Vector3(10.0, 2.0, 20.0))
	var t_before: Transform3D = env._sun_light.transform
	env.update_sun_target(Vector3(10.4, 2.1, 20.3))
	assert_fn.call(env._sun_light.transform.is_equal_approx(t_before), "sub-meter camera motion should not invalidate snapped sun shadow target")
	env.update_sun_target(Vector3(25.0, 2.0, 35.0))
	assert_fn.call(not env._sun_light.transform.is_equal_approx(t_before), "large camera motion should update snapped sun target")

	# Quality profile should toggle shadows & ocean shader quality_level.
	var perf := RenderQualityProfile.for_level(2, true)
	env.apply_quality_profile(perf)
	assert_fn.call(not env._sun_light.shadow_enabled, "performance profile should disable directional shadows")
	env.trigger_surface_impact(Vector3(5.0, 0.0, 5.0), 1.0)
	env.update_environment(0.016, Vector3(0.0, 5.0, 0.0))

	env.teardown_environment()
	env.free()
	TrackMaterials.clear_texture_caches()
	CarLiveryTexture.clear_cache()


func _test_particle_pool_budget_and_swap(assert_fn: Callable) -> void:
	var pool := ParticlePool.new()
	var ultra := RenderQualityProfile.for_level(3, true)
	pool.apply_quality_profile(ultra)
	pool.emit_confetti(Vector3.ZERO, 20)
	var scaled_count: int = pool.get_active_count()
	assert_fn.call(scaled_count > 0 and scaled_count < 20, "ultra-low profile should scale particle burst count (got %d)" % scaled_count)
	pool.step(0.016)
	pool.step(10.0)
	assert_fn.call(pool.get_active_count() == 0, "expired particles should be cleaned up cleanly")
	pool.free()


func _test_fixed_step_substep_cap(assert_fn: Callable) -> void:
	var director := ShowDirector.new(123)
	director.initialize()
	director.set_max_physics_substeps(4)
	# Feed a huge 100ms frame hitch -> capped to 4 substeps instead of 12.
	director.step(0.10, 16.0 / 9.0)
	assert_fn.call(director.get_last_sub_steps_run() <= 4, "ShowDirector should enforce RenderQualityProfile substep cap on frame hitches (ran %d)" % director.get_last_sub_steps_run())
