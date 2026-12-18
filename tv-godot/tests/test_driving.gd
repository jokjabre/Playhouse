extends RefCounted
## Headless tests for Simple & Expert driving physics, APK default driving mode,
## full-half screen touch steering, TV remote D-pad gating, and WebBridge drive commands.


func run_tests(assert_fn: Callable) -> void:
	_test_simple_driving_physics(assert_fn)
	_test_expert_driving_physics(assert_fn)
	_test_show_director_drive_modes(assert_fn)
	_test_native_touch_and_dpad_controls(assert_fn)
	_test_apk_drive_hud_and_cameras(assert_fn)
	_test_device_prefs_drive_mode_persistence(assert_fn)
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
	cfg.side_slide_scale = 0.0
	cfg.rubber_banding = 1.0
	cfg.min_car_speed = 12.0
	cfg.flip_prevention = 1.0

	var preset := PresetLoader.get_default_factory_preset()
	preset.car_count = 1
	preset.physics = cfg

	var auto_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(11))
	var coast_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(11))
	var boost_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(11))
	var brake_racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(11))
	var r_auto := auto_racers[0] as StartingGrid.GridRacerState
	var r_coast := coast_racers[0] as StartingGrid.GridRacerState
	var r_boost := boost_racers[0] as StartingGrid.GridRacerState
	var r_brake := brake_racers[0] as StartingGrid.GridRacerState

	var start_s: float = maxf(20.0, course.start_gate_s + 8.0)
	var start_lat: float = 1.8
	for r in [r_auto, r_coast, r_boost, r_brake]:
		r.s = start_s
		r.lateral = start_lat
		r.lateral_vel = 0.0
		r.speed = 8.0
		r.airborne = false

	var in_auto := SimTypes.ControlInputData.new()
	in_auto.drive_mode = "auto"

	var in_coast := SimTypes.ControlInputData.new()
	in_coast.drive_mode = "expert"

	var in_boost := SimTypes.ControlInputData.new()
	in_boost.drive_mode = "expert"
	in_boost.throttle = 1.0  # Shift boost

	var in_brake := SimTypes.ControlInputData.new()
	in_brake.drive_mode = "expert"
	in_brake.brake = true  # Space brake

	var sc0 := RigidBody.PhysicsScratch.new()
	var sc1 := RigidBody.PhysicsScratch.new()
	var sc2 := RigidBody.PhysicsScratch.new()
	var sc3 := RigidBody.PhysicsScratch.new()
	for _i in range(45):
		TrackPhysics.step_grid_racer_physics(r_auto, course, in_auto, auto_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc0)
		TrackPhysics.step_grid_racer_physics(r_coast, course, in_coast, coast_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc1)
		TrackPhysics.step_grid_racer_physics(r_boost, course, in_boost, boost_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc2)
		TrackPhysics.step_grid_racer_physics(r_brake, course, in_brake, brake_racers, 1.0 / 120.0, 2.0, true, cfg, null, 0, sc3)

	assert_fn.call(
		absf(r_coast.speed - r_auto.speed) < 0.35 and r_coast.speed > 9.5,
		"Expert coasting speed must stay auto-regulated like pack cars (auto=%.2f coast=%.2f)" % [r_auto.speed, r_coast.speed]
	)
	assert_fn.call(
		r_boost.speed > r_coast.speed + 2.0,
		"Expert Shift boost must accelerate faster than auto-regulated coasting (boost=%.2f coast=%.2f)" % [r_boost.speed, r_coast.speed]
	)
	assert_fn.call(
		r_brake.speed < r_coast.speed - 2.5 and r_brake.speed >= 0.0,
		"Expert Space brake must slow down cleanly without reversing (brake=%.2f coast=%.2f)" % [r_brake.speed, r_coast.speed]
	)
	assert_fn.call(
		absf(r_coast.lateral - start_lat) < 0.05,
		"Expert mode with steer=0 must NOT auto-steer toward middle (got lat %.3f from %.3f)" % [r_coast.lateral, start_lat]
	)

	# Mid-air pitch & yaw tests:
	# - W/Up (air_pitch=+1) pitches nose down, S/Down (air_pitch=-1) pitches nose up
	# - A/Left (steer=-1) yaws nose left (-X), D/Right (steer=+1) yaws nose right (+X) WITHOUT rolling sideways
	var r_air_down := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(12))[0] as StartingGrid.GridRacerState
	var r_air_up := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(12))[0] as StartingGrid.GridRacerState
	var r_air_left := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(12))[0] as StartingGrid.GridRacerState
	var r_air_right := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(12))[0] as StartingGrid.GridRacerState
	for r in [r_air_down, r_air_up, r_air_left, r_air_right]:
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
		r.yaw_vel = 0.0

	var in_down := SimTypes.ControlInputData.new()
	in_down.drive_mode = "expert"
	in_down.air_pitch = 1.0
	var in_up := SimTypes.ControlInputData.new()
	in_up.drive_mode = "expert"
	in_up.air_pitch = -1.0
	var in_left := SimTypes.ControlInputData.new()
	in_left.drive_mode = "expert"
	in_left.steer = -1.0
	var in_right := SimTypes.ControlInputData.new()
	in_right.drive_mode = "expert"
	in_right.steer = 1.0

	var sc_air_a := RigidBody.PhysicsScratch.new()
	var sc_air_b := RigidBody.PhysicsScratch.new()
	var sc_air_c := RigidBody.PhysicsScratch.new()
	var sc_air_d := RigidBody.PhysicsScratch.new()
	for _i in range(25):
		AirbornePhysics.step_airborne_physics(r_air_down, course, 1.0 / 120.0, cfg, -INF, sc_air_a, in_down)
		AirbornePhysics.step_airborne_physics(r_air_up, course, 1.0 / 120.0, cfg, -INF, sc_air_b, in_up)
		AirbornePhysics.step_airborne_physics(r_air_left, course, 1.0 / 120.0, cfg, -INF, sc_air_c, in_left)
		AirbornePhysics.step_airborne_physics(r_air_right, course, 1.0 / 120.0, cfg, -INF, sc_air_d, in_right)

	assert_fn.call(
		r_air_down.forward.y < -0.1,
		"Expert air_pitch=+1 (W/Up) should tilt nose down mid-air (forward.y=%.3f)" % r_air_down.forward.y
	)
	assert_fn.call(
		r_air_up.forward.y > 0.1,
		"Expert air_pitch=-1 (S/Down) should tilt nose up mid-air (forward.y=%.3f)" % r_air_up.forward.y
	)
	assert_fn.call(
		r_air_left.forward.x < -0.1 and r_air_left.up.y > 0.99 and absf(r_air_left.pos.x) < 0.01,
		"Expert A/Left mid-air must rotate nose left (yaw) without rolling sideways or drifting laterally (fwd.x=%.3f up.y=%.3f pos.x=%.3f)" % [r_air_left.forward.x, r_air_left.up.y, r_air_left.pos.x]
	)
	assert_fn.call(
		r_air_right.forward.x > 0.1 and r_air_right.up.y > 0.99 and absf(r_air_right.pos.x) < 0.01,
		"Expert D/Right mid-air must rotate nose right (yaw) without rolling sideways or drifting laterally (fwd.x=%.3f up.y=%.3f pos.x=%.3f)" % [r_air_right.forward.x, r_air_right.up.y, r_air_right.pos.x]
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

	# In expert mode, steer, boost (throttle), brake, and air_pitch are accepted while tuck stays false
	director.set_drive_mode("expert")
	director.set_manual_input(0.6, 0.9, true, -0.5)
	inp = director.get_manual_input()
	assert_fn.call(director.drive_mode == "expert", "set_drive_mode switches to expert")
	assert_fn.call(is_equal_approx(inp.steer, 0.6) and is_equal_approx(inp.throttle, 0.9) and inp.brake and is_equal_approx(inp.air_pitch, -0.5) and not inp.tuck, "Expert mode accepts steer/boost/brake/air_pitch and disables tuck")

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


func _test_apk_drive_hud_and_cameras(assert_fn: Callable) -> void:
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
	var drive_btn := hud.get_bar_button(PresentationHud.BTN_DRIVE)
	var cam_btn := hud.get_bar_button(PresentationHud.BTN_DRIVE_CAM)

	assert_fn.call(director.use_drive_camera, "APK / standalone mode enables automatic driving camera")
	assert_fn.call(director.drive_camera_mode == "chase-close", "Default driving camera is chase-close")
	assert_fn.call(director.get_effective_camera_mode() == "chase", "Manual drive switches effective camera to chase")
	assert_fn.call(director.get_effective_chase_variant() == "close", "Default chase variant is close")
	assert_fn.call(drive_btn != null and drive_btn.text == "Drive: Manual", "Bottom bar has Drive: Manual button")
	assert_fn.call(cam_btn != null and cam_btn.visible and cam_btn.text == "Cam: Close", "Bottom bar shows Cam: Close button in Manual mode")

	# Cycle camera button: chase-close -> chase-far -> hood -> chase-close
	cam_btn.pressed.emit()
	assert_fn.call(director.drive_camera_mode == "chase-far" and cam_btn.text == "Cam: Far", "Clicking Cam button switches to chase-far")
	assert_fn.call(director.get_effective_camera_mode() == "chase" and director.get_effective_chase_variant() == "far", "chase-far resolves to chase + far variant")

	cam_btn.pressed.emit()
	assert_fn.call(director.drive_camera_mode == "hood" and cam_btn.text == "Cam: Hood", "Second click switches to hood")
	assert_fn.call(director.get_effective_camera_mode() == "hood" and director.get_effective_chase_variant() == "", "hood resolves to hood camera")

	cam_btn.pressed.emit()
	assert_fn.call(director.drive_camera_mode == "chase-close" and cam_btn.text == "Cam: Close", "Third click wraps back to chase-close")

	# Verify Chase Close, Chase Far, and Hood camera distances from player car end-to-end
	for _i in range(45):
		director.step(1.0 / 60.0)
	var dist_close: float = director.camera_pose.position.distance_to(director.racers[0].pos)

	director.set_drive_camera_mode("chase-far")
	for _i in range(60):
		director.step(1.0 / 60.0)
	var dist_far: float = director.camera_pose.position.distance_to(director.racers[0].pos)

	director.set_drive_camera_mode("hood")
	for _i in range(60):
		director.step(1.0 / 60.0)
	var dist_hood: float = director.camera_pose.position.distance_to(director.racers[0].pos)

	assert_fn.call(
		dist_far > dist_close + 2.0,
		"Chase Far must sit noticeably farther back than Chase Close (close=%.2f far=%.2f)" % [dist_close, dist_far]
	)
	assert_fn.call(
		dist_hood < dist_close - 1.5,
		"Hood camera must sit much closer to the car than Chase Close (hood=%.2f close=%.2f)" % [dist_hood, dist_close]
	)
	director.set_drive_camera_mode("chase-close")

	# Toggle Drive button to Auto -> reverts to preset camera AND hides Camera mode button
	var preset_cam: String = director.active_preset.camera_mode
	hud.show_controls(PresentationHud.BTN_DRIVE_CAM)
	drive_btn.pressed.emit()
	assert_fn.call(director.drive_mode == "auto" and drive_btn.text == "Drive: Auto", "Clicking Drive button toggles from simple to auto")
	assert_fn.call(not cam_btn.visible and cam_btn.focus_mode == Control.FOCUS_NONE, "Cam button is hidden and unfocusable in Auto drive mode")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_DRIVE, "Focus shifts cleanly off hidden Cam button onto Drive button")
	assert_fn.call(director.get_effective_camera_mode() == preset_cam, "Auto drive restores preset showcase camera (%s)" % preset_cam)

	# D-pad navigation skips hidden Cam button cleanly (Drive -> Perf -> Drive)
	hud.handle_navigation_input("ui_right")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_PERF, "D-pad Right skips hidden Cam button onto Perf in Dev build")
	hud.handle_navigation_input("ui_left")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_DRIVE, "D-pad Left skips hidden Cam button back onto Drive")

	# Cycling drive camera while in Auto must NOT force drive mode back to manual
	main.call(&"_on_ui_drive_camera_cycle")
	assert_fn.call(director.drive_mode == "auto", "Drive camera cycle guard does not switch Auto drive to Manual")

	# Toggle Drive button back to Manual -> re-engages driving camera AND reveals Camera mode button
	drive_btn.pressed.emit()
	assert_fn.call(director.drive_mode == "simple" and drive_btn.text == "Drive: Manual", "Clicking Drive button again toggles back to simple")
	assert_fn.call(cam_btn.visible and cam_btn.focus_mode == Control.FOCUS_ALL, "Cam button reappears when switching back to Manual drive")
	assert_fn.call(director.get_effective_camera_mode() == "chase", "Re-enabling Manual drive restores chase camera")

	# Embedded Web Studio mode disables automatic driving camera override
	main.call(&"set_embedded_mode", true)
	assert_fn.call(not director.use_drive_camera, "Embedded Web Studio mode disables APK drive camera override")
	assert_fn.call(director.get_effective_camera_mode() == preset_cam, "Embedded mode keeps Web Studio's selected camera (%s)" % preset_cam)

	tree.root.remove_child(main)
	main.free()


func _test_device_prefs_drive_mode_persistence(assert_fn: Callable) -> void:
	var test_path := "user://test_device_prefs_drive_mode.json"
	var prefs_a := DevicePrefs.new(test_path, true)
	prefs_a.clear()

	# Fresh device has no saved preference yet
	assert_fn.call(prefs_a.get_drive_mode("") == "", "Fresh DevicePrefs returns empty fallback before first save")
	assert_fn.call(prefs_a.save_drive_mode("auto"), "DevicePrefs saves 'auto' drive mode to user://")
	assert_fn.call(prefs_a.save_drive_camera_mode("hood"), "DevicePrefs saves 'hood' drive camera to user://")
	assert_fn.call(not prefs_a.save_drive_mode("invalid-mode"), "DevicePrefs rejects invalid drive modes")

	# Separate DevicePrefs instance reads persisted values cleanly from disk
	var prefs_b := DevicePrefs.new(test_path, true)
	assert_fn.call(prefs_b.get_drive_mode("") == "auto", "New DevicePrefs instance reloads saved 'auto' drive mode")
	assert_fn.call(prefs_b.get_drive_camera_mode("") == "hood", "New DevicePrefs instance reloads saved 'hood' camera mode")

	# End-to-end restart simulation with main.tscn
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var main_scene := load("res://src/main.tscn") as PackedScene
		if main_scene != null:
			var main_one := main_scene.instantiate()
			main_one.call(&"set_device_prefs", DevicePrefs.new(test_path, true), false)
			tree.root.add_child(main_one)
			if not main_one.is_node_ready():
				main_one._ready()

			var dir_one := main_one.call(&"get_show_director") as ShowDirector
			var hud_one := main_one.call(&"get_presentation_hud") as PresentationHud
			assert_fn.call(dir_one.drive_mode == "auto", "Main boots directly into saved 'auto' drive mode")
			assert_fn.call(
				not hud_one.get_bar_button(PresentationHud.BTN_DRIVE_CAM).visible,
				"Cam button starts hidden on boot when saved drive mode is 'auto'"
			)
			assert_fn.call(dir_one.drive_camera_mode == "hood", "Main restores saved 'hood' drive camera mode")

			# Toggle back to Manual and cycle camera -> persists to disk automatically
			hud_one.get_bar_button(PresentationHud.BTN_DRIVE).pressed.emit()
			hud_one.get_bar_button(PresentationHud.BTN_DRIVE_CAM).pressed.emit()
			assert_fn.call(dir_one.drive_mode == "simple", "Drive button switches to manual ('simple')")
			assert_fn.call(dir_one.drive_camera_mode == "chase-close", "Cam button advances from hood -> chase-close")

			tree.root.remove_child(main_one)
			main_one.free()

			# Cold relaunch of main.tscn restores Manual ('simple') and 'chase-close'
			var main_two := main_scene.instantiate()
			main_two.call(&"set_device_prefs", DevicePrefs.new(test_path, true), false)
			tree.root.add_child(main_two)
			if not main_two.is_node_ready():
				main_two._ready()

			var dir_two := main_two.call(&"get_show_director") as ShowDirector
			var hud_two := main_two.call(&"get_presentation_hud") as PresentationHud
			assert_fn.call(dir_two.drive_mode == "simple", "Cold relaunch restores last-used 'simple' manual drive mode")
			assert_fn.call(hud_two.get_bar_button(PresentationHud.BTN_DRIVE_CAM).visible, "Cam button starts visible when restored drive mode is manual")
			assert_fn.call(dir_two.drive_camera_mode == "chase-close", "Cold relaunch restores last-used 'chase-close' drive camera")

			tree.root.remove_child(main_two)
			main_two.free()

	prefs_a.clear()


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
