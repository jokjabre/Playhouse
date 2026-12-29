class_name TestGarageAndResolver extends RefCounted


func run_tests(assert_fn: Callable) -> void:
	_test_slot_sanitization_and_driver_uniqueness(assert_fn)
	_test_slot_resolver_concrete_and_roles(assert_fn)
	_test_starting_grid_driver_and_tuning(assert_fn)
	_test_garage_camera_rig(assert_fn)
	_test_garage_lifecycle(assert_fn)
	_test_random_fields_and_fleet_overrides(assert_fn)


func _test_slot_sanitization_and_driver_uniqueness(assert_fn: Callable) -> void:
	var scene := SceneLoader.from_dict_sanitized({
		"toyBox": {
			"fleetId": "custom",
			"carCount": 4,
			"customFleetSlots": [
				{
					"chassis": "police-cruiser",
					"paintHex": "#102030",
					"accentHex": "#FFFFFF",
					"livery": "police",
					"emergencyGear": "police",
					"preferredRole": "cop",
					"isDriver": true
				},
				{
					"chassis": "twin-mill",
					"paintHex": "#AA0000",
					"accentHex": "#FFFF00",
					"livery": "flames",
					"emergencyGear": "none",
					"preferredRole": "drifter",
					"isDriver": true
				},
				{
					"chassis": "baja-gt",
					"paintHex": "#00AA00",
					"accentHex": "#FFFFFF",
					"livery": "clean",
					"emergencyGear": "none",
					"preferredRole": "bogus-role"
				},
				{
					"chassis": "apex-proto",
					"paintHex": "#0000AA",
					"accentHex": "#FFFFFF",
					"livery": "rally-stripes",
					"emergencyGear": "none",
					"preferredRole": "neutral"
				}
			]
		}
	}, SceneLoader.get_default_factory_scene())

	assert_fn.call(scene.custom_fleet_slots.size() == 4, "Custom fleet slots parsed")
	var s0 := scene.custom_fleet_slots[0]
	var s1 := scene.custom_fleet_slots[1]
	var s2 := scene.custom_fleet_slots[2]
	var s3 := scene.custom_fleet_slots[3]
	assert_fn.call(s0.wheels == "chrome-5spoke", "Legacy slot defaults wheels")
	assert_fn.call(s0.emergency_gear == "police", "Slot preserves unified emergencyGear")
	assert_fn.call(s0.preferred_role == "pursuer", "Slot resolves 'cop' alias to 'pursuer'")
	assert_fn.call(s1.preferred_role == "drifter", "Slot preserves valid preferredRole 'drifter'")
	assert_fn.call(s2.preferred_role == "auto", "Slot falls back invalid preferredRole to 'auto'")
	assert_fn.call(s3.preferred_role == "racer", "Slot resolves 'neutral' alias to 'racer'")
	assert_fn.call(not s2.to_dict().has("preferredRole"), "to_dict omits preferredRole when 'auto'")
	assert_fn.call(s1.to_dict().get("preferredRole", "") == "drifter", "to_dict emits preferredRole when non-auto")
	assert_fn.call(s0.is_driver and not s1.is_driver, "isDriver enforces first-wins uniqueness")
	assert_fn.call(FleetPresets.fleet_has_emergency_vehicles("custom", [s1]) == false, "Non-emergency slot reports false")
	assert_fn.call(FleetPresets.fleet_has_emergency_vehicles("custom", [s0, s1]) == true, "Slot with active emergencyGear reports emergency fleet true")


func _test_slot_resolver_concrete_and_roles(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	assert_fn.call(catalog.has_ai_role("auto"), "Catalog has aiRole 'auto'")
	assert_fn.call(catalog.has_ai_role("pursuer"), "Catalog has aiRole 'pursuer'")
	assert_fn.call(not catalog.has_ai_role("nonexistent"), "Catalog rejects unknown aiRole")
	assert_fn.call(catalog.resolve_ai_role_id("  COP ") == "pursuer", "resolve_ai_role_id trims and resolves alias")
	assert_fn.call(catalog.resolve_ai_role_id("unknown") == "auto", "resolve_ai_role_id defaults unknown to 'auto'")
	assert_fn.call(catalog.get_ai_role_ids().size() >= 7, "Catalog exposes all aiRoles IDs")

	var slot := SceneTypes.CustomFleetSlotData.new().from_dict({
		"name": "Patrol Unit",
		"chassis": "police-cruiser",
		"paintHex": "#112233",
		"accentHex": "#FFFFFF",
		"livery": "police",
		"wheels": "gold-mesh",
		"emergencyGear": "police",
		"preferredRole": "pursuer"
	})
	var rng := DeterministicRng.new(777)
	var resolved := CarSlotResolver.resolve_slot(slot, rng, 0)
	assert_fn.call(resolved.name == "Patrol Unit", "Concrete resolution preserves slot name")
	assert_fn.call(resolved.chassis == "police-cruiser", "Concrete resolution preserves chassis")
	assert_fn.call(resolved.paint_hex == "#112233", "Concrete resolution preserves paintHex")
	assert_fn.call(resolved.accent_hex == "#FFFFFF", "Concrete resolution preserves accentHex")
	assert_fn.call(resolved.livery == "police", "Concrete resolution preserves livery")
	assert_fn.call(resolved.wheels == "gold-mesh", "Concrete resolution preserves wheels")
	assert_fn.call(resolved.emergency_gear == "police", "Concrete resolution applies emergencyGear")
	assert_fn.call(CarSlotResolver.resolve_preferred_role(slot, catalog) == "pursuer", "resolve_preferred_role returns canonical role")

	var unnamed_slot := SceneTypes.CustomFleetSlotData.new().from_dict({
		"chassis": "twin-mill",
		"paintHex": "#FF0000",
		"accentHex": "#000000",
		"livery": "flames",
		"wheels": "redline",
		"emergencyGear": "none",
		"preferredRole": ""
	})
	var unnamed_resolved := CarSlotResolver.resolve_slot(unnamed_slot, rng, 2)
	assert_fn.call(unnamed_resolved.name == "Custom #3", "Empty slot name falls back to Custom #N")
	assert_fn.call(unnamed_resolved.chassis == "twin-mill", "Unnamed slot resolves exact chassis")
	assert_fn.call(unnamed_resolved.emergency_gear == "none", "Unnamed slot resolves emergencyGear none")
	assert_fn.call(unnamed_slot.preferred_role == "auto", "Empty preferredRole defaults to 'auto'")
	assert_fn.call(not unnamed_slot.to_dict().has("wheelSize"), "to_dict omits wheelSize when 'stock'")

	var viviva_slot := SceneTypes.CustomFleetSlotData.new().from_dict({
		"name": "Viviva Auto",
		"chassis": "viviva-auto",
		"paintHex": "#D91E36",
		"accentHex": "#FACC15",
		"livery": "clean",
		"wheels": "toy-6spoke",
		"wheelSize": "staggered",
		"emergencyGear": "none",
	})
	var viviva_resolved := CarSlotResolver.resolve_slot(viviva_slot, rng, 0)
	assert_fn.call(viviva_resolved.chassis == "viviva-auto", "Resolver preserves viviva-auto chassis")
	assert_fn.call(viviva_resolved.wheels == "toy-6spoke", "Resolver preserves toy-6spoke wheels")
	assert_fn.call(viviva_resolved.wheel_size == "staggered", "Resolver preserves staggered wheelSize")
	assert_fn.call(viviva_slot.to_dict().get("wheelSize", "") == "staggered", "to_dict emits non-stock wheelSize")
	assert_fn.call(catalog.resolve_wheel_size_id("bogus-size") == "stock", "Unknown wheelSize resolves back to stock")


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


func _test_random_fields_and_fleet_overrides(assert_fn: Callable) -> void:
	var slot := SceneTypes.CustomFleetSlotData.new().from_dict({
		"name": "Wild Paint",
		"chassis": "monster-truck",
		"paintHex": "#123456",
		"accentHex": "#FFFFFF",
		"livery": "flames",
		"wheels": "gold-mesh",
		"emergencyGear": "none",
		"preferredRole": "drifter",
		"randomFields": ["paint", "wheels", "bogus", "paint"],
	})
	assert_fn.call(slot.random_fields.size() == 2, "randomFields deduplicates and drops unknown fields")
	assert_fn.call(slot.is_field_random("paint") and slot.is_field_random("wheels"), "randomFields preserves valid keys")
	assert_fn.call(not slot.is_field_random("chassis"), "Non-random field stays locked")
	var exported := slot.to_dict()
	assert_fn.call(exported.has("randomFields"), "to_dict emits non-empty randomFields")

	var r_a := CarSlotResolver.resolve_slot(slot, DeterministicRng.new(101), 0)
	var r_b := CarSlotResolver.resolve_slot(slot, DeterministicRng.new(101), 0)
	assert_fn.call(r_a.chassis == "monster-truck", "Locked chassis preserved when paint/wheels are random")
	assert_fn.call(r_a.livery == "flames", "Locked livery preserved when paint/wheels are random")
	assert_fn.call(r_a.paint_hex == r_b.paint_hex and r_a.wheels == r_b.wheels, "Random fields resolve deterministically for identical seed")

	var override_scene := SceneLoader.from_dict_sanitized({
		"toyBox": {
			"fleetId": "rainbow",
			"carCount": 4,
			"fleetChassis": "police-cruiser",
			"fleetAiRole": "pursuer",
		}
	}, SceneLoader.get_default_factory_scene())
	assert_fn.call(override_scene.fleet_chassis == "police-cruiser", "SceneLoader parses fleetChassis")
	assert_fn.call(override_scene.fleet_ai_role == "pursuer", "SceneLoader parses fleetAiRole")
	var course := TrackGenerator.resolve_course("mixed", "random", 7777)
	var racers := StartingGrid.build_starting_grid(course, override_scene, DeterministicRng.new(55))
	assert_fn.call(racers.size() == 4, "Grid builds 4 racers with fleet overrides")
	for racer in racers:
		assert_fn.call(racer.customization.chassis == "police-cruiser", "fleetChassis override applied to every racer")

