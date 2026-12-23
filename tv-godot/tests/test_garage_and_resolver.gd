class_name TestGarageAndResolver extends RefCounted


func run_tests(assert_fn: Callable) -> void:
	_test_slot_sanitization_and_driver_uniqueness(assert_fn)
	_test_slot_resolver_modes(assert_fn)
	_test_starting_grid_driver_and_tuning(assert_fn)
	_test_garage_camera_rig(assert_fn)
	_test_garage_lifecycle(assert_fn)


func _test_slot_sanitization_and_driver_uniqueness(assert_fn: Callable) -> void:
	var legacy := SceneLoader.from_dict_sanitized({
		"toyBox": {
			"fleetId": "custom",
			"carCount": 2,
			"customFleetSlots": [
				{
					"chassis": "police-cruiser",
					"paintHex": "#102030",
					"accentHex": "#FFFFFF",
					"livery": "police",
					"emergencyGear": "police",
					"slotMode": "random-emergency",
					"isDriver": true
				},
				{
					"chassis": "twin-mill",
					"paintHex": "#AA0000",
					"accentHex": "#FFFF00",
					"livery": "flames",
					"emergencyGear": "none",
					"isDriver": true
				}
			]
		}
	}, SceneLoader.get_default_factory_scene())

	assert_fn.call(legacy.custom_fleet_slots.size() == 2, "Custom fleet slots parsed")
	var s0 := legacy.custom_fleet_slots[0]
	var s1 := legacy.custom_fleet_slots[1]
	assert_fn.call(s0.wheels == "chrome-5spoke", "Legacy slot defaults wheels")
	assert_fn.call(s0.emergency_gear == "police", "Slot preserves unified emergencyGear")
	assert_fn.call(s0.slot_mode == "random-emergency", "Slot preserves valid slotMode")
	assert_fn.call(s0.is_driver and not s1.is_driver, "isDriver enforces first-wins uniqueness")
	assert_fn.call(FleetPresets.fleet_has_emergency_vehicles("custom", [s1]) == false, "Non-emergency slot reports false")
	s1.slot_mode = "random-emergency"
	assert_fn.call(FleetPresets.fleet_has_emergency_vehicles("custom", [s1]) == true, "random-emergency slotMode reports emergency fleet true")


func _test_slot_resolver_modes(assert_fn: Callable) -> void:
	var slot := SceneTypes.CustomFleetSlotData.new().from_dict({
		"name": "Patrol Unit",
		"chassis": "twin-mill",
		"paintHex": "#112233",
		"accentHex": "#FFFFFF",
		"livery": "clean",
		"wheels": "chrome-5spoke",
		"emergencyGear": "none",
		"slotMode": "random-emergency"
	})
	var rng := DeterministicRng.new(777)
	var resolved := CarSlotResolver.resolve_slot(slot, rng, 0)
	var catalog := SceneCatalogLoader.load_catalog()
	var emergency_ids := catalog.get_chassis_ids_for_tag("emergency")
	assert_fn.call(emergency_ids.has(resolved.chassis), "random-emergency resolves emergency chassis")
	assert_fn.call(resolved.emergency_gear != "none", "random-emergency assigns active emergencyGear")
	assert_fn.call(resolved.paint_hex.begins_with("#") and resolved.paint_hex.length() == 7, "resolved paintHex emits valid hex")

	var racer_slot := SceneTypes.CustomFleetSlotData.new().from_dict({
		"name": "Racer Unit",
		"chassis": "police-cruiser",
		"paintHex": "#112233",
		"accentHex": "#FFFFFF",
		"livery": "police",
		"wheels": "chrome-5spoke",
		"emergencyGear": "police",
		"slotMode": "random-racer"
	})
	var racer_resolved := CarSlotResolver.resolve_slot(racer_slot, rng, 1)
	var racer_ids := catalog.get_chassis_ids_for_tag("racer")
	assert_fn.call(racer_ids.has(racer_resolved.chassis), "random-racer resolves racer chassis")
	assert_fn.call(racer_resolved.emergency_gear == "none", "random-racer clears emergencyGear")


func _test_starting_grid_driver_and_tuning(assert_fn: Callable) -> void:
	var scene := SceneLoader.from_dict_sanitized({
		"toyBox": {
			"fleetId": "custom",
			"carCount": 3,
			"customFleetSlots": [
				{"chassis": "twin-mill", "paintHex": "#FF0000", "accentHex": "#FFFFFF", "livery": "clean", "emergencyGear": "none"},
				{"chassis": "police-cruiser", "paintHex": "#0000FF", "accentHex": "#FFFFFF", "livery": "police", "emergencyGear": "police", "isDriver": true},
				{"chassis": "baja-gt", "paintHex": "#00FF00", "accentHex": "#000000", "livery": "flames", "emergencyGear": "none"}
			]
		}
	}, SceneLoader.get_default_factory_scene())
	var course := TrackGenerator.resolve_course("mixed", "random", 4242)
	var racers := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(99))
	assert_fn.call(racers.size() == 3, "Grid builds 3 racers")
	assert_fn.call(not racers[0].is_player and racers[1].is_player and not racers[2].is_player, "Pinned slot 1 becomes is_player")
	assert_fn.call(racers[1].customization.chassis == "police-cruiser", "Driver chassis preserved on grid")


func _test_garage_camera_rig(assert_fn: Callable) -> void:
	var cam_modes := CameraModes.new()
	var dir := CameraDirector.new()
	var ctx := CameraModes.CameraFrameContext.new()
	var pose := CameraModes.CameraPose.new()
	ctx.director = dir
	ctx.phase = "garage"
	ctx.garage_yaw = 1.1
	ctx.garage_pitch = 0.4
	ctx.garage_distance = 3.6
	ctx.garage_viewport_bias_x = 0.22
	ctx.garage_viewport_bias_y = 0.02
	ctx.dt = 0.1
	var handled := cam_modes.apply_garage_camera(ctx, pose)
	assert_fn.call(handled and pose.is_valid(), "Garage camera produces valid pose with viewport bias")


func _test_garage_lifecycle(assert_fn: Callable) -> void:
	var director := ShowDirector.new()
	director.initialize()
	assert_fn.call(not director.racers.is_empty() and director.course != null, "Initial race built")
	var ok := director.enter_garage({
		"name": "Showroom Car",
		"chassis": "apex-proto",
		"paintHex": "#FF5A0A",
		"accentHex": "#FFFFFF",
		"livery": "rally-stripes",
		"emergencyGear": "none"
	}, {"lightingMode": "day"})
	assert_fn.call(ok and director.in_garage, "enter_garage activates showroom")
	assert_fn.call(director.racers.is_empty() and director.course == null, "enter_garage frees race state")
	director.load_scene({"toyBox": {"fleetId": "all-police", "carCount": 4}})
	assert_fn.call(director.in_garage and director.course == null, "load_scene during garage does not rebuild race")
	director.exit_garage()
	assert_fn.call(not director.in_garage and director.course != null and director.racers.size() == 4, "exit_garage rebuilds fresh race with updated scene")
