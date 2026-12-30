class_name TestSurpriseMix extends RefCounted
## Headless unit tests for SurpriseMix determinism, per-pillar rolling,
## lock handling, and Event/Stage/Finale envelope compatibility.


func run_tests(assert_fn: Callable) -> void:
	_test_deterministic_rolling(assert_fn)
	_test_individual_pillar_rolls(assert_fn)
	_test_stage_pillar_clears_color_overrides(assert_fn)
	_test_apply_surprise_mix_locks_and_envelope(assert_fn)
	_test_granular_roll_unlocked_mix(assert_fn)
	_test_everything_random_scene(assert_fn)


func _test_deterministic_rolling(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var base := SceneLoader.get_default_factory_scene(catalog)

	var rng_a := DeterministicRng.new(424242)
	var rng_b := DeterministicRng.new(424242)
	var roll_a := SurpriseMix.apply_surprise_mix(base, {}, rng_a, catalog)
	var roll_b := SurpriseMix.apply_surprise_mix(base, {}, rng_b, catalog)

	assert_fn.call(roll_a.stage_id == roll_b.stage_id, "Deterministic stage_id matches for fixed seed")
	assert_fn.call(roll_a.look_theme_id == roll_b.look_theme_id, "Deterministic look_theme_id matches")
	assert_fn.call(roll_a.lighting_mode == roll_b.lighting_mode, "Deterministic lighting_mode matches")
	assert_fn.call(roll_a.event_id == roll_b.event_id, "Deterministic event_id matches")
	assert_fn.call(roll_a.finale_id == roll_b.finale_id, "Deterministic finale_id matches")
	assert_fn.call(roll_a.track_style_id == roll_b.track_style_id, "Deterministic track_style_id matches")
	assert_fn.call(roll_a.fleet_id == roll_b.fleet_id, "Deterministic fleet_id matches")
	assert_fn.call(roll_a.physics_profile_id == roll_b.physics_profile_id, "Deterministic physics_profile_id matches")
	assert_fn.call(roll_a.sound_pack == roll_b.sound_pack, "Deterministic sound_pack matches")
	assert_fn.call(roll_a.camera_mode == roll_b.camera_mode, "Deterministic camera_mode matches")


func _test_individual_pillar_rolls(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var base := SceneLoader.get_default_factory_scene(catalog)

	# Stage pillar roll
	var staged := SurpriseMix.roll_stage_pillar(base, DeterministicRng.new(101), catalog)
	if catalog.look_themes.size() > 1:
		assert_fn.call(staged.look_theme_id != base.look_theme_id, "roll_stage_pillar changes look_theme_id")
	assert_fn.call(staged.event_id == base.event_id, "roll_stage_pillar preserves event_id")
	assert_fn.call(staged.finale_id == base.finale_id, "roll_stage_pillar preserves finale_id")
	assert_fn.call(staged.fleet_id == base.fleet_id, "roll_stage_pillar preserves fleet_id")
	assert_fn.call(staged.camera_mode == base.camera_mode, "roll_stage_pillar preserves camera_mode")

	# Multi-stage synthetic check
	var multi_stage_cat := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var extra_stage := SceneCatalogLoader.StageMeta.new()
	extra_stage.id = "synth-stage"
	extra_stage.name = "Synth Stage"
	extra_stage.capabilities = PackedStringArray(["open-water", "sky-open", "outdoor", "unbounded"])
	multi_stage_cat.stages.append(extra_stage)
	multi_stage_cat.rebuild_indexes()
	var multi_staged := SurpriseMix.roll_stage_pillar(base, DeterministicRng.new(55), multi_stage_cat)
	assert_fn.call(multi_staged.stage_id != base.stage_id, "roll_stage_pillar picks distinct stage when >1 exist")

	# Event pillar roll
	var evented := SurpriseMix.roll_event_pillar(base, DeterministicRng.new(202), catalog)
	if catalog.events.size() > 1:
		assert_fn.call(evented.event_id != base.event_id, "roll_event_pillar changes event_id")
	var ev_meta := catalog.get_event(evented.event_id)
	var fin_meta := catalog.get_finale(evented.finale_id)
	assert_fn.call(EnvelopeResolver.is_finale_allowed(fin_meta, ev_meta), "roll_event_pillar selects compatible finale")
	assert_fn.call(evented.fleet_id == base.fleet_id, "roll_event_pillar preserves fleet_id")
	assert_fn.call(evented.sound_pack == base.sound_pack, "roll_event_pillar preserves sound_pack")
	assert_fn.call(evented.camera_mode == base.camera_mode, "roll_event_pillar preserves camera_mode")

	# ToyBox pillar roll
	var boxed := SurpriseMix.roll_toybox_pillar(base, DeterministicRng.new(303), catalog)
	if catalog.fleets.size() > 1:
		assert_fn.call(boxed.fleet_id != base.fleet_id, "roll_toybox_pillar changes fleet_id")
	if catalog.physics_profiles.size() > 1:
		assert_fn.call(boxed.physics_profile_id != base.physics_profile_id, "roll_toybox_pillar changes physics_profile_id")
	if catalog.sound_packs.size() > 1:
		assert_fn.call(boxed.sound_pack != base.sound_pack, "roll_toybox_pillar changes sound_pack")
	var rolled_fleet := catalog.get_fleet(boxed.fleet_id)
	var expected_siren := "smart" if (rolled_fleet != null and rolled_fleet.has_sirens) else "off"
	assert_fn.call(boxed.siren_mode == expected_siren, "roll_toybox_pillar syncs siren_mode with fleet.has_sirens")
	assert_fn.call(boxed.event_id == base.event_id, "roll_toybox_pillar preserves event_id")
	assert_fn.call(boxed.finale_id == base.finale_id, "roll_toybox_pillar preserves finale_id")
	assert_fn.call(boxed.camera_mode == base.camera_mode, "roll_toybox_pillar preserves camera_mode")

	# Camera pillar roll
	var cammed := SurpriseMix.roll_camera_pillar(base, DeterministicRng.new(404), catalog)
	assert_fn.call(cammed.camera_mode != base.camera_mode, "roll_camera_pillar picks distinct camera_mode")
	assert_fn.call(cammed.camera_mode in SurpriseMix.ROLLABLE_CAMERAS, "roll_camera_pillar picks valid rollable camera")
	assert_fn.call(cammed.event_id == base.event_id, "roll_camera_pillar preserves event_id")
	assert_fn.call(cammed.fleet_id == base.fleet_id, "roll_camera_pillar preserves fleet_id")
	assert_fn.call(cammed.look_theme_id == base.look_theme_id, "roll_camera_pillar preserves look_theme_id")

	# Unknown pillar falls back safely
	var unchanged := SurpriseMix.roll_pillar(base, "nonexistent", DeterministicRng.new(505), catalog)
	assert_fn.call(unchanged.event_id == base.event_id and unchanged.camera_mode == base.camera_mode, "Unknown pillar returns resolved copy")


func _test_stage_pillar_clears_color_overrides(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var base := SceneLoader.get_default_factory_scene(catalog)
	base.overrides["visuals"] = {
		"surfaceColor": "#654321",
		"skyColor": "#ABCDEF",
	}
	base.overrides["physics"] = {
		"gravity": 21.0,
	}
	var rolled := SurpriseMix.roll_stage_pillar(base, DeterministicRng.new(777), catalog)
	var ov_vis: Dictionary = rolled.overrides.get("visuals", {})
	var ov_phys: Dictionary = rolled.overrides.get("physics", {})
	assert_fn.call(not ov_vis.has("surfaceColor"), "roll_stage_pillar clears surfaceColor override")
	assert_fn.call(not ov_vis.has("skyColor"), "roll_stage_pillar clears skyColor override")
	assert_fn.call(is_equal_approx(float(ov_phys.get("gravity", 0.0)), 21.0), "roll_stage_pillar preserves non-color physics overrides")


func _test_apply_surprise_mix_locks_and_envelope(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var base := SceneLoader.get_default_factory_scene(catalog)

	# All locked: nothing changes
	var all_locked := {
		SurpriseMix.PILLAR_STAGE: true,
		SurpriseMix.PILLAR_TRACK: true,
		SurpriseMix.PILLAR_EVENT: true,
		SurpriseMix.PILLAR_TOYBOX: true,
		SurpriseMix.PILLAR_CAMERA: true,
	}
	var same := SurpriseMix.apply_surprise_mix(base, all_locked, DeterministicRng.new(999), catalog)
	assert_fn.call(same.stage_id == base.stage_id, "All locked preserves stage_id")
	assert_fn.call(same.look_theme_id == base.look_theme_id, "All locked preserves look_theme_id")
	assert_fn.call(same.event_id == base.event_id, "All locked preserves event_id")
	assert_fn.call(same.finale_id == base.finale_id, "All locked preserves finale_id")
	assert_fn.call(same.fleet_id == base.fleet_id, "All locked preserves fleet_id")
	assert_fn.call(same.track_type_id == base.track_type_id, "All locked preserves track_type_id")
	assert_fn.call(same.track_style_id == base.track_style_id, "All locked preserves track_style_id")
	assert_fn.call(same.camera_mode == base.camera_mode, "All locked preserves camera_mode")

	# Lock event + camera, unlock stage + toybox
	var partial_locked := {
		SurpriseMix.PILLAR_EVENT: true,
		SurpriseMix.PILLAR_CAMERA: true,
	}
	var mixed := SurpriseMix.apply_surprise_mix(base, partial_locked, DeterministicRng.new(1337), catalog)
	assert_fn.call(mixed.event_id == base.event_id, "Locked event preserved during mix")
	assert_fn.call(mixed.finale_id == base.finale_id, "Locked finale preserved during mix")
	assert_fn.call(mixed.camera_mode == base.camera_mode, "Locked camera preserved during mix")
	if catalog.look_themes.size() > 1:
		assert_fn.call(mixed.look_theme_id != base.look_theme_id, "Unlocked stage pillar rolled during mix")
	if catalog.fleets.size() > 1:
		assert_fn.call(mixed.fleet_id != base.fleet_id, "Unlocked toybox pillar rolled during mix")

	# 10 sequential unconstrained mixes always remain envelope-compatible
	var seq_rng := DeterministicRng.new(2026)
	var cur := base
	for i in range(10):
		cur = SurpriseMix.apply_surprise_mix(cur, {}, seq_rng, catalog)
		var st_meta := catalog.get_stage(cur.stage_id)
		var ev_meta := catalog.get_event(cur.event_id)
		var fn_meta := catalog.get_finale(cur.finale_id)
		assert_fn.call(
			EnvelopeResolver.is_stage_allowed_for_event(st_meta, ev_meta, catalog),
			"Mix step %d keeps stage allowed for event (%s / %s)" % [i, cur.stage_id, cur.event_id]
		)
		assert_fn.call(
			EnvelopeResolver.is_finale_allowed(fn_meta, ev_meta),
			"Mix step %d keeps finale allowed for event (%s / %s)" % [i, cur.finale_id, cur.event_id]
		)
		assert_fn.call(
			EnvelopeResolver.is_track_style_allowed(cur.track_style_id, ev_meta, catalog, cur.custom_track),
			"Mix step %d keeps track style allowed for event (%s / %s)" % [i, cur.track_style_id, cur.event_id]
		)


func _test_granular_roll_unlocked_mix(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var recipe := SceneLoader.get_default_factory_scene(catalog)
	recipe = SceneLoader.update_scene_toy_box(recipe, {
		"fleetId": "police-chase",
		"fleetChassis": "monster-truck",
		"fleetAiRole": "drifter",
		"carCount": 9,
		"carSize": "big",
		"physicsProfileId": "big-air",
	}, catalog)
	recipe.locks = {
		SurpriseMix.DIM_FLEET: true,
		SurpriseMix.DIM_FLEET_CHASSIS: true,
		SurpriseMix.DIM_FLEET_AI_ROLE: true,
		SurpriseMix.DIM_CAR_COUNT: true,
		SurpriseMix.DIM_CAR_SIZE: true,
		SurpriseMix.DIM_PHYSICS_PROFILE: true,
	}

	var rng := DeterministicRng.new(90909)
	var prev: SceneTypes.SceneData = SceneLoader.clone_scene(recipe)
	for i in range(6):
		var rolled := SurpriseMix.roll_unlocked_mix(recipe, prev, rng, catalog)
		assert_fn.call(rolled.fleet_id == "police-chase", "roll_unlocked_mix[%d] keeps locked fleet_id" % i)
		assert_fn.call(rolled.fleet_chassis == "monster-truck", "roll_unlocked_mix[%d] keeps locked fleet_chassis" % i)
		assert_fn.call(rolled.fleet_ai_role == "drifter", "roll_unlocked_mix[%d] keeps locked fleet_ai_role" % i)
		assert_fn.call(rolled.car_count == 9, "roll_unlocked_mix[%d] keeps locked car_count" % i)
		assert_fn.call(rolled.car_size_bucket_id == "big", "roll_unlocked_mix[%d] keeps locked car_size_bucket_id" % i)
		assert_fn.call(rolled.physics_profile_id == "big-air", "roll_unlocked_mix[%d] keeps locked physics_profile_id" % i)
		var env := EnvelopeResolver.resolve_round_envelope(rolled, catalog, 10)
		assert_fn.call(env.stage_id == rolled.stage_id, "roll_unlocked_mix[%d] keeps stage envelope-compatible" % i)
		prev = rolled

	var summary := SurpriseMix.format_lock_summary(recipe, catalog)
	assert_fn.call(not summary.is_empty(), "format_lock_summary produces non-empty text for locked recipe")


func _test_everything_random_scene(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var builtins := SceneLoader.load_builtin_scenes()
	var random_scene: SceneTypes.SceneData = null
	for sc in builtins:
		if sc != null and sc.id == "builtin-everything-random":
			random_scene = sc
			break
	assert_fn.call(random_scene != null, "Builtin scenes include 'builtin-everything-random'")
	assert_fn.call(random_scene.auto_variety, "builtin-everything-random has auto_variety true")
	assert_fn.call(random_scene.locks.is_empty(), "builtin-everything-random has empty locks")

	var rng := DeterministicRng.new(123456)
	var prev: SceneTypes.SceneData = SceneLoader.clone_scene(random_scene)
	for i in range(8):
		var rolled := SurpriseMix.roll_unlocked_mix(random_scene, prev, rng, catalog)
		assert_fn.call(rolled.auto_variety, "Rolled random round[%d] preserves auto_variety" % i)
		assert_fn.call(rolled.event_id != prev.event_id, "Round[%d] changes event_id (%s vs %s)" % [i, rolled.event_id, prev.event_id])
		assert_fn.call(rolled.stage_id != prev.stage_id, "Round[%d] changes stage_id (%s vs %s)" % [i, rolled.stage_id, prev.stage_id])
		assert_fn.call(rolled.track_style_id != prev.track_style_id, "Round[%d] changes track_style_id" % i)
		assert_fn.call(rolled.length_bucket_id != prev.length_bucket_id, "Round[%d] changes length_bucket_id" % i)
		assert_fn.call(rolled.width_bucket_id != prev.width_bucket_id, "Round[%d] changes width_bucket_id" % i)
		assert_fn.call(rolled.elevation != prev.elevation, "Round[%d] changes elevation" % i)
		assert_fn.call(rolled.fleet_id != prev.fleet_id, "Round[%d] changes fleet_id" % i)
		assert_fn.call(rolled.look_theme_id != prev.look_theme_id, "Round[%d] changes look_theme_id" % i)
		assert_fn.call(rolled.physics_profile_id != prev.physics_profile_id, "Round[%d] changes physics_profile_id" % i)
		assert_fn.call(rolled.sound_pack != prev.sound_pack, "Round[%d] changes sound_pack" % i)
		var scene_env := EnvelopeResolver.resolve_scene_envelope(rolled, catalog)
		assert_fn.call(scene_env.coercions.is_empty(), "Round[%d] resolves with zero scene envelope coercions (got %s)" % [i, str(scene_env.coercions)])
		var round_env := EnvelopeResolver.resolve_round_envelope(rolled, catalog, 16)
		var pillar_coercions: Array[String] = []
		for c in round_env.coercions:
			if not c.begins_with("castSwap:"):
				pillar_coercions.append(c)
		assert_fn.call(pillar_coercions.is_empty(), "Round[%d] resolves with zero pillar coercions (got %s)" % [i, str(pillar_coercions)])
		prev = rolled

