extends RefCounted
## Unit tests for the unified Sandbox Lab (LabSession + LabPresets + LabSandboxOverrides
## + ShowDirector live Wheel3DConfig overrides and F9 attach/detach).


func run_tests(assert_fn: Callable) -> void:
	_test_real_scene_run(assert_fn)
	_test_builtin_fixtures(assert_fn)
	_test_wheel3d_overrides_stick_and_clear(assert_fn)
	_test_query_string_roundtrip_and_legacy_alias(assert_fn)
	_test_live_attach_detach_preserves_state(assert_fn)


func _test_real_scene_run(assert_fn: Callable) -> void:
	var dir := ShowDirector.new()
	dir.initialize(null, null)
	var session := LabSession.new()
	session.attach_director(dir, false)
	session.start_from_request({
		"fixture": "scene-default",
		"scene": "builtin-chaos-lab",
		"track": "scene",
		"seed": 980998,
		"params": {"closed_loop": false},
	})
	var summary := session.run_headless(4.0)
	var errs := LabTelemetryTap.evaluate_assertions(summary)
	assert_fn.call(errs.is_empty(), "Real scene run should pass assertions (got: %s)" % str(errs))
	assert_fn.call(dir.course_camera_network != null, "CourseCameraNetwork should be built for real scene")
	assert_fn.call(int(summary.get("nans", 0)) == 0, "Real scene run should have 0 NaNs")
	var hud := session.get_live_hud()
	assert_fn.call(not (hud.get("lines", []) as Array).is_empty(), "Live HUD should produce telemetry lines")


func _test_builtin_fixtures(assert_fn: Callable) -> void:
	var dir := ShowDirector.new()
	dir.initialize(null, null)
	var session := LabSession.new()
	session.attach_director(dir, false)
	for fx_id in ["pursuit-1v1", "loop-torture", "bedroom-bounce"]:
		session.apply_fixture(fx_id, 42)
		var summary := session.run_headless(3.0)
		var errs := LabTelemetryTap.evaluate_assertions(summary)
		assert_fn.call(errs.is_empty(), "Fixture '%s' should pass assertions (got: %s)" % [fx_id, str(errs)])
		if fx_id == "pursuit-1v1":
			assert_fn.call(dir.racers.size() == 2, "pursuit-1v1 fixture should spawn 2 racers")
		elif fx_id == "bedroom-bounce":
			assert_fn.call(dir.active_scene.stage_id == "kids-bedroom", "bedroom-bounce fixture should use kids-bedroom stage")


func _test_wheel3d_overrides_stick_and_clear(assert_fn: Callable) -> void:
	var dir := ShowDirector.new()
	dir.initialize(null, null)
	var session := LabSession.new()
	session.attach_director(dir, false)
	session.apply_fixture("scene-default", 42)

	var base_grip: float = Wheel3DConfig.new().tire_grip
	dir.set_wheel3d_overrides({"tire_grip": 1.65, "pack_mode": "off", "cop_aggression": 1.45})
	assert_fn.call(is_equal_approx(dir.sim_v2.config.tire_grip, 1.65), "tire_grip override should apply immediately to config")
	assert_fn.call(is_equal_approx(dir.sim_v2.physics.config.tire_grip, 1.65), "tire_grip override should apply immediately to physics.config")
	assert_fn.call(is_equal_approx(dir.sim_v2.driver.cop_aggression, 1.45), "cop_aggression override should sync to driver")
	assert_fn.call(dir.sim_v2.config.pack_mode == "off", "pack_mode override should apply immediately")

	dir.step_fixed_ticks(12)
	assert_fn.call(dir.sim_v2.config.pack_mode == "off", "pack_mode override must NOT be clobbered by step_fixed_ticks")
	assert_fn.call(dir.sim_v2.physics.config.pack_mode == "off", "physics pack_mode override must stay 'off' after step")

	dir.reset_round(42)
	assert_fn.call(is_equal_approx(dir.sim_v2.config.tire_grip, 1.65), "wheel3d_overrides should survive reset_round")
	assert_fn.call(dir.sim_v2.config.pack_mode == "off", "pack_mode override should survive reset_round")

	dir.clear_wheel3d_overrides()
	assert_fn.call(is_equal_approx(dir.sim_v2.config.tire_grip, base_grip), "clear_wheel3d_overrides should restore baseline tire_grip")
	assert_fn.call(dir.wheel3d_overrides.is_empty(), "wheel3d_overrides dict should be empty after clear")


func _test_query_string_roundtrip_and_legacy_alias(assert_fn: Callable) -> void:
	var dir := ShowDirector.new()
	dir.initialize(null, null)
	var session := LabSession.new()
	session.attach_director(dir, false)
	session.start_from_request({
		"fixture": "pursuit-1v1",
		"scene": "builtin-chaos-lab",
		"track": "hills",
		"seed": 12345,
		"cam": "host-diorama",
		"params": {"closed_loop": false, "tire_grip": 1.5},
	})
	var q := session.build_repro_web_query()
	var parsed := {"enabled": false, "fixture": "", "scene": "", "stage": "", "track": "", "seed": 0, "cam": "", "params": {}}
	LabPresets.parse_query_string(q, parsed)
	assert_fn.call(bool(parsed["enabled"]), "Round-tripped query should enable lab mode")
	assert_fn.call(str(parsed["fixture"]) == "pursuit-1v1", "Round-tripped query should preserve fixture")
	assert_fn.call(str(parsed["scene"]) == "builtin-chaos-lab", "Round-tripped query should preserve scene")
	assert_fn.call(str(parsed["track"]) == "hills", "Round-tripped query should preserve track")
	assert_fn.call(int(parsed["seed"]) == 12345, "Round-tripped query should preserve seed")
	assert_fn.call(str(parsed["cam"]) == "host-diorama", "Round-tripped query should preserve camera")
	assert_fn.call(bool((parsed["params"] as Dictionary).get("closed_loop", true)) == false, "Round-tripped query should preserve closed_loop=false")

	var legacy := {"enabled": false, "fixture": "", "scene": "", "stage": "", "track": "", "seed": 0, "cam": "", "params": {}}
	LabPresets.parse_query_string("?lab=1&scenario=physics_v2&seed=980998&track=scene&scene=builtin-chaos-lab&param=closed_loop%3Dfalse", legacy)
	assert_fn.call(bool(legacy["enabled"]), "Legacy query should enable lab mode")
	assert_fn.call(str(legacy["fixture"]) == "scene-default", "Legacy scenario=physics_v2 should normalize to scene-default")
	assert_fn.call(str(legacy["scene"]) == "builtin-chaos-lab", "Legacy query should preserve scene id")
	assert_fn.call(int(legacy["seed"]) == 980998, "Legacy query should preserve seed")


func _test_live_attach_detach_preserves_state(assert_fn: Callable) -> void:
	var dir := ShowDirector.new()
	dir.initialize(null, null)
	var orig_scene_id: String = dir.active_scene.id
	var orig_seed: int = dir.current_seed
	var orig_course_id: int = dir.course.get_instance_id()
	var orig_auto_loop: bool = dir.auto_loop_rounds

	var session := LabSession.new()
	session.attach_director(dir, true)
	assert_fn.call(dir.active_scene.id == orig_scene_id, "F9 attach must preserve exact active_scene.id")
	assert_fn.call(dir.current_seed == orig_seed, "F9 attach must preserve exact current_seed")
	assert_fn.call(dir.course.get_instance_id() == orig_course_id, "F9 attach must NOT rebuild course")
	assert_fn.call(not dir.auto_loop_rounds, "F9 attach should pause auto_loop_rounds")
	assert_fn.call(dir.sandbox_overrides != null, "F9 attach should bind sandbox_overrides")

	session.detach_director()
	assert_fn.call(dir.auto_loop_rounds == orig_auto_loop, "F9 detach should restore auto_loop_rounds")
	assert_fn.call(dir.sandbox_overrides == null, "F9 detach should clear sandbox_overrides")
	assert_fn.call(dir.course.get_instance_id() == orig_course_id, "F9 detach must NOT rebuild course")
