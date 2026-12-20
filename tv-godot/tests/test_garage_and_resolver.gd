class_name TestGarageAndResolver extends RefCounted


func run_tests(assert_fn: Callable) -> void:
	_test_slot_sanitization_and_driver_uniqueness(assert_fn)
	_test_slot_resolver_modes(assert_fn)
	_test_starting_grid_driver_and_tuning(assert_fn)
	_test_garage_camera_rig(assert_fn)
	_test_garage_lifecycle(assert_fn)


func _test_slot_sanitization_and_driver_uniqueness(assert_fn: Callable) -> void:
	var legacy := PresetLoader.from_dict_sanitized({
		"fleetId": "custom",
		"carCount": 2,
		"customFleetSlots": [
			{
				"chassis": "police-cruiser",
				"paintHex": "#102030",
				"accentHex": "#FFFFFF",
				"livery": "police",
				"lightbar": "police-rb",
				"sirenKind": "police",
				"isDriver": true,
				"fieldModes": {
					"lightbar": "random-active",
					"sirenKind": "match-lightbar",
					"chassis": "invalid-mode"
				}
			},
			{
				"chassis": "twin-mill",
				"paintHex": "#AA0000",
				"accentHex": "#FFFF00",
				"livery": "flames",
				"lightbar": "none",
				"sirenKind": "none",
				"isDriver": true
			}
		]
	}, PresetLoader.get_default_factory_preset())

	assert_fn.call(legacy.custom_fleet_slots.size() == 2, "Custom fleet slots parsed")
	var s0 := legacy.custom_fleet_slots[0]
	var s1 := legacy.custom_fleet_slots[1]
	assert_fn.call(s0.wheels == "chrome-5spoke", "Legacy slot defaults wheels")
	assert_fn.call(s0.window_tint_hex == "#0F1B2E", "Legacy slot defaults windowTintHex")
	assert_fn.call(s0.is_driver and not s1.is_driver, "isDriver enforces first-wins uniqueness")
	assert_fn.call(s0.field_modes.get("lightbar", "") == "random-active", "Valid fieldMode preserved")
	assert_fn.call(not s0.field_modes.has("chassis"), "Invalid fieldMode stripped")
	assert_fn.call(FleetPresets.fleet_has_emergency_vehicles("custom", [s1]) == false, "Non-emergency slot reports false")
	s1.field_modes["lightbar"] = "random-active"
	assert_fn.call(FleetPresets.fleet_has_emergency_vehicles("custom", [s1]) == true, "Randomized lightbar reports emergency fleet true")


func _test_slot_resolver_modes(assert_fn: Callable) -> void:
	var slot := PresetTypes.CustomFleetSlotData.new().from_dict({
		"name": "Patrol Unit",
		"chassis": "twin-mill",
		"paintHex": "#112233",
		"accentHex": "#FFFFFF",
		"livery": "clean",
		"wheels": "chrome-5spoke",
		"windowTintHex": "#0F1B2E",
		"hasSunroof": false,
		"weightBias": 0.25,
		"gripBias": 0.75,
		"downforceBias": 0.5,
		"lightbar": "none",
		"sirenKind": "none",
		"fieldModes": {
			"chassis": "random-emergency",
			"paintHex": "random-all",
			"livery": "random-styled",
			"lightbar": "random-active",
			"sirenKind": "match-lightbar",
			"weightBias": "random-all"
		}
	})
	var rng := DeterministicRng.new(777)
	var resolved := CarSlotResolver.resolve_slot(slot, rng, 0)
	assert_fn.call(resolved.chassis in CarSlotResolver.EMERGENCY_CHASSIS_IDS, "random-emergency resolves emergency chassis")
	assert_fn.call(resolved.livery in CarSlotResolver.STYLED_LIVERY_IDS, "random-styled excludes clean")
	assert_fn.call(resolved.lightbar in CarSlotResolver.ACTIVE_LIGHTBAR_IDS, "random-active lightbar excludes none")
	assert_fn.call(
		resolved.siren_kind == str(CarSlotResolver.LIGHTBAR_TO_SIREN.get(resolved.lightbar, "none")),
		"match-lightbar matches resolved lightbar"
	)
	assert_fn.call(resolved.paint_hex.begins_with("#") and resolved.paint_hex.length() == 7, "random-all paintHex emits valid hex")
	assert_fn.call(is_equal_approx(resolved.grip_bias, 0.75), "fixed gripBias preserved")


func _test_starting_grid_driver_and_tuning(assert_fn: Callable) -> void:
	var preset := PresetLoader.from_dict_sanitized({
		"fleetId": "custom",
		"carCount": 3,
		"customFleetSlots": [
			{"chassis": "twin-mill", "paintHex": "#FF0000", "accentHex": "#FFFFFF", "livery": "clean", "lightbar": "none", "sirenKind": "none", "weightBias": 0.1},
			{"chassis": "police-cruiser", "paintHex": "#0000FF", "accentHex": "#FFFFFF", "livery": "police", "lightbar": "police-rb", "sirenKind": "police", "weightBias": 0.9, "isDriver": true},
			{"chassis": "baja-gt", "paintHex": "#00FF00", "accentHex": "#000000", "livery": "flames", "lightbar": "none", "sirenKind": "none"}
		]
	}, PresetLoader.get_default_factory_preset())
	var course := TrackGenerator.resolve_course("loop-canyon", "random", 4242)
	var racers := StartingGrid.build_starting_grid(course, preset, DeterministicRng.new(99))
	assert_fn.call(racers.size() == 3, "Grid builds 3 racers")
	assert_fn.call(not racers[0].is_player and racers[1].is_player and not racers[2].is_player, "Pinned slot 1 becomes is_player")
	assert_fn.call(is_equal_approx(racers[1].customization.weight_bias, 0.9), "Custom slot fixed weightBias not overwritten by legacy randomizer")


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
		"windowTintHex": "#123456",
		"lightbar": "none",
		"sirenKind": "none"
	}, {"lightingMode": "day"})
	assert_fn.call(ok and director.in_garage, "enter_garage activates showroom")
	assert_fn.call(director.racers.is_empty() and director.course == null, "enter_garage frees race state")
	director.load_preset({"locationId": "bedroom", "fleetId": "all-police", "carCount": 4})
	assert_fn.call(director.in_garage and director.course == null, "load_preset during garage does not rebuild race")
	director.exit_garage()
	assert_fn.call(not director.in_garage and director.course != null and director.racers.size() == 4, "exit_garage rebuilds fresh race with updated preset")
