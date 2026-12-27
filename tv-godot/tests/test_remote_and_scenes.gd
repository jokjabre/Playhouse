class_name TestRemoteAndScenes extends RefCounted
## Headless unit tests for v5 SceneCatalogLoader, SceneLoader (interchangeable toyBox),
## BASE_TIME_SCALE = 0.78 with 0.25..1.5 sim_speed, RemoteReceiver, and ToyboxDeck/HostUiShell.


func run_tests(assert_fn: Callable) -> void:
	_test_catalog_v5_sections(assert_fn)
	_test_builtin_scenes_zero_coercions(assert_fn)
	_test_interchangeable_toybox_resolution(assert_fn)
	_test_sim_speed_and_base_time_scale(assert_fn)
	_test_remote_receiver_sanitization(assert_fn)
	_test_toybox_deck_and_host_shell(assert_fn)


func _test_catalog_v5_sections(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	assert_fn.call(catalog != null, "SceneCatalogLoader loads v6 scene-catalog.json")
	assert_fn.call(catalog.schema_version == 6, "scene-catalog.json schemaVersion == 6")
	assert_fn.call(catalog.has_stage("over-sea"), "Catalog contains over-sea stage")
	assert_fn.call(catalog.has_finale("water-splash"), "Catalog contains water-splash finale")
	assert_fn.call(catalog.has_finale("photoshoot-stop"), "Catalog contains photoshoot-stop finale")
	assert_fn.call(catalog.has_finale("shelf-slot"), "Catalog contains shelf-slot finale")
	assert_fn.call(catalog.has_finale("none"), "Catalog contains none finale")
	assert_fn.call(not catalog.track_types.is_empty(), "Catalog defines trackTypes")
	assert_fn.call(not catalog.width_buckets.is_empty(), "Catalog defines widthBuckets")
	assert_fn.call(not catalog.car_size_buckets.is_empty(), "Catalog defines carSizeBuckets")
	assert_fn.call(catalog.physics_profiles.size() == 5, "Catalog defines 5 physicsProfiles")
	assert_fn.call(not catalog.look_themes.is_empty(), "Catalog defines lookThemes")
	assert_fn.call(not catalog.toy_boxes.is_empty(), "Catalog defines toyBoxes")


func _test_builtin_scenes_zero_coercions(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	var factory := SceneLoader.get_default_factory_scene()
	assert_fn.call(factory != null and not factory.id.is_empty(), "Factory scene loads cleanly")

	var scenes := SceneLoader.load_builtin_scenes()
	assert_fn.call(scenes.size() >= 1, "Built-in scenes list is non-empty")

	for sc in scenes:
		var env := EnvelopeResolver.resolve_round_envelope(sc, catalog, 10)
		assert_fn.call(
			env.coercions.is_empty(),
			"Built-in scene '%s' resolves with 0 coercions (got %s)" % [sc.id, str(env.coercions)]
		)
		assert_fn.call(sc.sim_speed >= 0.25 and sc.sim_speed <= 1.5, "Scene '%s' sim_speed within 0.25..1.5" % sc.id)


func _test_interchangeable_toybox_resolution(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	var kit_id: String = catalog.toy_boxes[0].id
	assert_fn.call(not kit_id.is_empty(), "First curated Toy Box kit has valid id")

	var base := SceneLoader.get_default_factory_scene()
	var by_id := SceneLoader.from_dict_sanitized({
		"id": "tb-id",
		"name": "By ID",
		"stage": {"id": "over-sea", "lighting": "day"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": kit_id,
	}, base)
	assert_fn.call(by_id.toy_box_id == kit_id, "String toyBox resolves toy_box_id")

	var by_override := SceneLoader.from_dict_sanitized({
		"id": "tb-override",
		"name": "By Override",
		"stage": {"id": "over-sea", "lighting": "day"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": {
			"id": kit_id,
			"carCount": 5,
			"simSpeed": 0.5,
			"physicsProfileId": "big-air",
		},
	}, base)
	assert_fn.call(by_override.toy_box_id == kit_id, "Object toyBox with id preserves toy_box_id")
	assert_fn.call(by_override.car_count == 5, "Object toyBox overrides carCount")
	assert_fn.call(is_equal_approx(by_override.sim_speed, 0.5), "Object toyBox overrides simSpeed")

	var by_inline := SceneLoader.from_dict_sanitized({
		"id": "tb-inline",
		"name": "By Inline",
		"stage": {"id": "over-sea", "lighting": "night"},
		"track": {"id": "toy-plastic", "style": "stunts"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": {
			"fleetId": "police-chase",
			"carCount": 6,
			"soundPackId": "diecast-metal",
			"lookThemeId": "night-glow",
			"simSpeed": 1.25,
		},
	}, base)
	assert_fn.call(by_inline.track_type_id == "toy-plastic", "Inline track pillar sets track_type_id")
	assert_fn.call(by_inline.track_style_id == "stunts", "Inline track pillar sets track_style_id")
	assert_fn.call(by_inline.fleet_id == "police-chase", "Inline toyBox sets fleetId")
	assert_fn.call(by_inline.sound_pack == "diecast-metal", "Inline toyBox sets soundPackId")
	assert_fn.call(by_inline.look_theme_id == "night-glow", "Inline toyBox sets lookThemeId")
	assert_fn.call(is_equal_approx(by_inline.sim_speed, 1.25), "Inline toyBox sets simSpeed")


func _test_sim_speed_and_base_time_scale(assert_fn: Callable) -> void:
	assert_fn.call(
		is_equal_approx(SimulationStep.BASE_TIME_SCALE, 0.78),
		"SimulationStep.BASE_TIME_SCALE is 0.78"
	)
	var normal_dt := SimulationStep.compute_sim_dt(1.0, 1.0)
	var slow_dt := SimulationStep.compute_sim_dt(1.0, 0.25)
	var fast_dt := SimulationStep.compute_sim_dt(1.0, 1.5)
	var clamped_lo := SimulationStep.compute_sim_dt(1.0, 0.01)
	var clamped_hi := SimulationStep.compute_sim_dt(1.0, 9.0)
	assert_fn.call(is_equal_approx(normal_dt, 0.78), "compute_sim_dt(1.0, 1.0) == 0.78")
	assert_fn.call(is_equal_approx(slow_dt, 0.78 * 0.25), "compute_sim_dt(1.0, 0.25) == 0.195")
	assert_fn.call(is_equal_approx(fast_dt, 0.78 * 1.5), "compute_sim_dt(1.0, 1.5) == 1.17")
	assert_fn.call(is_equal_approx(clamped_lo, slow_dt), "compute_sim_dt clamps low speed to 0.25")
	assert_fn.call(is_equal_approx(clamped_hi, fast_dt), "compute_sim_dt clamps high speed to 1.5")


func _test_remote_receiver_sanitization(assert_fn: Callable) -> void:
	var receiver := RemoteReceiver.new()
	assert_fn.call(receiver != null, "RemoteReceiver instantiates cleanly")
	assert_fn.call(RemoteReceiver.format_room_code("k7m9p2") == "K7M-9P2", "format_room_code formats 6-char code")
	assert_fn.call(RemoteReceiver.format_room_code("") == "------", "format_room_code formats empty code")


func _test_toybox_deck_and_host_shell(assert_fn: Callable) -> void:
	var shell := HostUiShell.new()
	var deck := ToyboxDeck.new()
	shell.mount_surface_panel(HostUiShell.SURFACE_TOYBOX_DECK, deck)
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_PLAY, "HostUiShell starts on PLAY surface")
	shell.open_surface(HostUiShell.SURFACE_TOYBOX_DECK)
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_TOYBOX_DECK and deck.visible, "ToyboxDeck opens via HostUiShell")
	deck.close()
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_PLAY and not deck.visible, "ToyboxDeck closes cleanly back to PLAY")
	shell.free()
