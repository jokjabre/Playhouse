extends RefCounted
## Headless tests for Simple & Expert driving physics, APK default driving mode,
## full-half screen touch steering, TV remote D-pad gating, and WebBridge drive commands.


func run_tests(assert_fn: Callable) -> void:
	_test_simple_driving_physics(assert_fn)
	_test_expert_driving_physics(assert_fn)
	_test_show_director_drive_modes(assert_fn)
	_test_native_touch_and_dpad_controls(assert_fn)
	_test_web_bridge_drive_commands(assert_fn)


func _build_test_course(lanes: int = 4) -> SimTypes.TrackCourseData:
	return TrackGenerator.resolve_course("mega-drop", "random", 2026, 1, lanes, null)


func _test_simple_driving_physics(assert_fn: Callable) -> void:
	var course := _build_test_course(4)
	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.edge_avoidance = 1.2
	cfg.side_slide_scale = 0.0
	cfg.rubber_banding = 0.55
	cfg.min_car_speed = 10.0

	# Two identical cars placed off-center near the right rail:
	# - Car A in "auto" mode should auto-steer back toward middle via edge_avoidance.
	# - Car B in "simple" mode with steer=0 should NOT auto-steer back toward middle.
	var preset := PresetLoader.get_default_factory_preset()
	preset.car_count = 1
	preset.physics = cfg

	var auto_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(7))
	var simple_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(7))
	var r_auto := auto_racers[0] as StartingGrid.GridRacerState
	var r_simple := simple_racers[0] as StartingGrid.GridRacerState

	var start_s: float = maxf(20.0, course.start_gate_s + 8.0)
	var start_lat: float = 1.9
	for r in [r_auto, r_simple]:
		r.s = start_s
		r.lateral = start_lat
		r.lateral_vel = 0.0
		r.speed = 14.0
		r.airborne = false

	var auto_in := SimTypes.ControlInputData.new()
	auto_in.drive_mode = "auto"

	var simple_in := SimTypes.ControlInputData.new()
	simple_in.drive_mode = "simple"
	simple_in.steer = 0.0
	simple_in.tuck = true   # Must be ignored in simple mode
	simple_in.brake = true  # Must be ignored in simple mode
	simple_in.throttle = 1.0 # Must be ignored in simple mode

	var sc_a := RigidBody.PhysicsScratch.new()
	var sc_b := RigidBody.PhysicsScratch.new()
	for _i in range(40):
		TrackPhysics.step_grid_racer_physics(r_auto, course, auto_in, auto_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc_a)
		TrackPhysics.step_grid_racer_physics(r_simple, course, simple_in, simple_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc_b)

	assert_fn.call(
		r_auto.lateral < start_lat - 0.1,
		"Auto car near edge should auto-steer inward toward middle (got lat %.3f from %.3f)" % [r_auto.lateral, start_lat]
	)
	assert_fn.call(
		absf(r_simple.lateral - start_lat) < 0.05,
		"Simple mode car with steer=0 must NOT auto-steer toward middle (got lat %.3f from %.3f)" % [r_simple.lateral, start_lat]
	)
	assert_fn.call(
		absf(r_simple.speed - r_auto.speed) < 0.35,
		"Simple mode must ignore tuck/brake/throttle and match pack speed (simple=%.2f auto=%.2f)" % [r_simple.speed, r_auto.speed]
	)

	# Steering left in simple mode should move car laterally left
	var lat_before_steer: float = r_simple.lateral
	simple_in.steer = -1.0
	for _i in range(60):
		TrackPhysics.step_grid_racer_physics(r_simple, course, simple_in, simple_racers, 1.0 / 120.0, 2.5, true, cfg, null, 0, sc_b)
	assert_fn.call(
		r_simple.lateral < lat_before_steer - 0.25,
		"Simple mode steer=-1 must steer car left (before=%.3f after=%.3f)" % [lat_before_steer, r_simple.lateral]
	)


func _test_expert_driving_physics(assert_fn: Callable) -> void:
	var course := _build_test_course(4)
	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.edge_avoidance = 1.2
	cfg.rubber_banding = 1.0
	cfg.min_car_speed = 12.0
	cfg.flip_prevention = 1.0

	var preset := PresetLoader.get_default_factory_preset()
	preset.car_count = 1
	preset.physics = cfg

	var gas_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(11))
	var coast_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(11))
	var brake_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(11))
	var r_gas := gas_racers[0] as StartingGrid.GridRacerState
	var r_coast := coast_racers[0] as StartingGrid.GridRacerState
	var r_brake := brake_racers[0] as StartingGrid.GridRacerState

	var start_s: float = maxf(20.0, course.start_gate_s + 8.0)
	for r in [r_gas, r_coast, r_brake]:
		r.s = start_s
		r.lateral = 0.0
		r.speed = 12.0
		r.airborne = false

	var in_gas := SimTypes.ControlInputData.new()
	in_gas.drive_mode = "expert"
	in_gas.throttle = 1.0

	var in_coast := SimTypes.ControlInputData.new()
	in_coast.drive_mode = "expert"

	var in_brake := SimTypes.ControlInputData.new()
	in_brake.drive_mode = "expert"
	in_brake.brake = true

	var sc1 := RigidBody.PhysicsScratch.new()
	var sc2 := RigidBody.PhysicsScratch.new()
	var sc3 := RigidBody.PhysicsScratch.new()
	for _i in range(45):
		TrackPhysics.step_grid_racer_physics(r_gas, course, in_gas, gas_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc1)
		TrackPhysics.step_grid_racer_physics(r_coast, course, in_coast, coast_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc2)
		TrackPhysics.step_grid_racer_physics(r_brake, course, in_brake, brake_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc3)

	assert_fn.call(
		r_gas.speed > r_coast.speed + 2.0,
		"Expert throttle should accelerate car faster than coasting (gas=%.2f coast=%.2f)" % [r_gas.speed, r_coast.speed]
	)
	assert_fn.call(
		r_brake.speed < r_coast.speed - 2.0 and r_brake.speed >= 0.0,
		"Expert brake should decelerate cleanly without reversing (brake=%.2f coast=%.2f)" % [r_brake.speed, r_coast.speed]
	)

	# Mid-air tilt test: expert air_pitch=+1 pitches nose down (+pitch_vel), air_pitch=-1 pitches nose up (-pitch_vel)
	var r_air_down := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(12))[0] as StartingGrid.GridRacerState
	var r_air_up := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(12))[0] as StartingGrid.GridRacerState
	for r in [r_air_down, r_air_up]:
		r.s = start_s
		r.airborne = true
		r.air_time = 0.2
		r.pos = Vector3(0.0, 50.0, 0.0)
		r.vel = Vector3(0.0, 2.0, -15.0)
		r.forward = Vector3(0.0, 0.0, -1.0)
		r.up = Vector3(0.0, 1.0, 0.0)
		r.right = Vector3(1.0, 0.0, 0.0)
		r.pitch_vel = 0.0
		r.roll_vel = 0.0

	var in_down := SimTypes.ControlInputData.new()
	in_down.drive_mode = "expert"
	in_down.air_pitch = 1.0
	var in_up := SimTypes.ControlInputData.new()
	in_up.drive_mode = "expert"
	in_up.air_pitch = -1.0

	var sc_air_a := RigidBody.PhysicsScratch.new()
	var sc_air_b := RigidBody.PhysicsScratch.new()
	for _i in range(25):
		AirbornePhysics.step_airborne_physics(r_air_down, course, 1.0 / 120.0, cfg, -INF, sc_air_a, in_down)
		AirbornePhysics.step_airborne_physics(r_air_up, course, 1.0 / 120.0, cfg, -INF, sc_air_b, in_up)

	assert_fn.call(
		r_air_down.forward.y < -0.1,
		"Expert air_pitch=+1 (W/Up) should tilt nose down mid-air (forward.y=%.3f)" % r_air_down.forward.y
	)
	assert_fn.call(
		r_air_up.forward.y > 0.1,
		"Expert air_pitch=-1 (S/Down) should tilt nose up mid-air (forward.y=%.3f)" % r_air_up.forward.y
	)


func _test_show_director_drive_modes(assert_fn: Callable) -> void:
	var director := ShowDirector.new(77)
	director.initialize()
	assert_fn.call(
		director.drive_mode == "simple",
		"ShowDirector must default to 'simple' driving mode for APK (got '%s')" % director.drive_mode
	)
	assert_fn.call(director.is_manual_driving(), "Default simple mode reports is_manual_driving() == true")

	# In simple mode, throttle/brake/air_pitch are stripped
	director.set_manual_input(-0.8, 1.0, true, 1.0)
	var inp := director.get_manual_input()
	assert_fn.call(is_equal_approx(inp.steer, -0.8), "Simple mode accepts steer")
	assert_fn.call(is_equal_approx(inp.throttle, 0.0) and not inp.brake and is_equal_approx(inp.air_pitch, 0.0) and not inp.tuck, "Simple mode strips throttle/brake/air_pitch/tuck")

	# In expert mode, steer/throttle/brake/air_pitch are accepted and tuck stays false
	director.set_drive_mode("expert")
	director.set_manual_input(0.6, 0.9, true, -0.5)
	inp = director.get_manual_input()
	assert_fn.call(director.drive_mode == "expert", "set_drive_mode switches to expert")
	assert_fn.call(is_equal_approx(inp.steer, 0.6) and is_equal_approx(inp.throttle, 0.9) and inp.brake and is_equal_approx(inp.air_pitch, -0.5) and not inp.tuck, "Expert mode accepts steer/throttle/brake/air_pitch and disables tuck")

	# In auto mode, inputs are zeroed
	director.set_drive_mode("auto")
	director.set_manual_input(1.0, 1.0, true, 1.0)
	inp = director.get_manual_input()
	assert_fn.call(not director.is_manual_driving(), "Auto mode reports is_manual_driving() == false")
	assert_fn.call(is_equal_approx(inp.steer, 0.0) and is_equal_approx(inp.throttle, 0.0) and not inp.brake, "Auto mode zeroes all manual inputs")


func _test_native_touch_and_dpad_controls(assert_fn: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var main_scene := load("res://src/main.tscn") as PackedScene
	if main_scene == null:
		assert_fn.call(false, "res://src/main.tscn failed to load")
		return
	var main := main_scene.instantiate()
	tree.root.add_child(main)
	if not main.is_node_ready():
		main._ready()

	var director := main.call(&"get_show_director") as ShowDirector
	var hud := main.call(&"get_presentation_hud") as PresentationHud
	assert_fn.call(director.drive_mode == "simple", "Main scene boots in simple driving mode for APK")
	assert_fn.call(not hud.is_controls_visible(), "HUD starts hidden")

	# 1. Left-half screen touch steers left (-1) without opening HUD
	var vp_size: Vector2 = main.call(&"_get_viewport_size_safe")
	var touch_left := InputEventScreenTouch.new()
	touch_left.index = 0
	touch_left.pressed = true
	touch_left.position = Vector2(vp_size.x * 0.25, vp_size.y * 0.6)
	main._unhandled_input(touch_left)
	assert_fn.call(is_equal_approx(director.get_manual_input().steer, -1.0), "Touching left half steers left (-1.0)")
	assert_fn.call(not hud.is_controls_visible(), "Holding left half does not open HUD bar")

	# 2. Dragging across center line to right half switches steering to +1
	var drag_right := InputEventScreenDrag.new()
	drag_right.index = 0
	drag_right.position = Vector2(vp_size.x * 0.75, vp_size.y * 0.6)
	main._unhandled_input(drag_right)
	assert_fn.call(is_equal_approx(director.get_manual_input().steer, 1.0), "Dragging into right half switches steer to +1.0")

	# 3. Releasing touch clears steering back to 0
	var touch_up := InputEventScreenTouch.new()
	touch_up.index = 0
	touch_up.pressed = false
	touch_up.position = Vector2(vp_size.x * 0.75, vp_size.y * 0.6)
	main._unhandled_input(touch_up)
	assert_fn.call(is_equal_approx(director.get_manual_input().steer, 0.0), "Releasing touch clears steer to 0.0")

	# 4. D-pad Left while HUD is hidden in simple mode does NOT wake HUD
	var dpad_left := InputEventAction.new()
	dpad_left.action = "ui_left"
	dpad_left.pressed = true
	main._input(dpad_left)
	assert_fn.call(not hud.is_controls_visible(), "TV remote D-pad left does not wake HUD while driving")

	# 5. D-pad Down while HUD is hidden STILL wakes HUD so user can access Pause/Presets/QR
	var dpad_down := InputEventAction.new()
	dpad_down.action = "ui_down"
	dpad_down.pressed = true
	main._input(dpad_down)
	assert_fn.call(hud.is_controls_visible(), "TV remote D-pad down still wakes HUD control bar")

	tree.root.remove_child(main)
	main.free()


func _test_web_bridge_drive_commands(assert_fn: Callable) -> void:
	var bridge := WebBridge.new()
	var modes: Array[String] = []
	var inputs: Array[Array] = []
	bridge.set_drive_mode_requested.connect(func(m: String) -> void:
		modes.append(m)
	)
	bridge.set_drive_input_requested.connect(func(s: float, t: float, b: bool, ap: float) -> void:
		inputs.append([s, t, b, ap])
	)

	assert_fn.call(bridge.dispatch_command("setDriveMode", ["expert"]), "WebBridge accepts setDriveMode('expert')")
	assert_fn.call(not bridge.dispatch_command("setDriveMode", ["invalid"]), "WebBridge rejects invalid drive mode")
	assert_fn.call(modes.size() == 1 and modes[0] == "expert", "set_drive_mode_requested emitted 'expert'")

	assert_fn.call(bridge.dispatch_command("setDriveInput", [2.5, 1.5, true, -2.0]), "WebBridge accepts setDriveInput")
	assert_fn.call(not bridge.dispatch_command("setDriveInput", ["bad"]), "WebBridge rejects non-numeric steer")
	assert_fn.call(inputs.size() == 1, "set_drive_input_requested emitted once")
	if inputs.size() == 1:
		var rec: Array = inputs[0]
		assert_fn.call(
			is_equal_approx(float(rec[0]), 1.0)
			and is_equal_approx(float(rec[1]), 1.0)
			and bool(rec[2]) == true
			and is_equal_approx(float(rec[3]), -1.0),
			"WebBridge clamps setDriveInput steer/throttle/airPitch to valid bounds"
		)
