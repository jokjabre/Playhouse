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
	_test_show_director_mix_history_and_replay_pin(assert_fn)
	_test_thumbnail_hint_and_framing(assert_fn)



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
	var factory_env := EnvelopeResolver.resolve_round_envelope(factory, catalog, 10)
	assert_fn.call(
		factory_env.coercions.is_empty(),
		"Factory scene resolves with 0 coercions (got %s)" % str(factory_env.coercions)
	)

	var scenes := SceneLoader.load_builtin_scenes()
	assert_fn.call(scenes is Array, "Built-in scenes list loads cleanly")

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


func _test_show_director_mix_history_and_replay_pin(assert_fn: Callable) -> void:
	var director := ShowDirector.new()
	director.initialize(null, null)

	assert_fn.call(not director.can_step_prev(), "Initial round has no previous history")
	assert_fn.call(not director.replay_pinned, "Replay pin starts off")

	# Auto-lock fleet and carCount via apply_mix_pick
	director.apply_mix_pick(SurpriseMix.DIM_FLEET, "police-chase", true)
	director.apply_mix_pick(SurpriseMix.DIM_CAR_COUNT, 7, true)
	assert_fn.call(director.get_locked_dims().has(SurpriseMix.DIM_FLEET), "apply_mix_pick auto-locks fleet")
	assert_fn.call(director.active_scene.fleet_id == "police-chase", "apply_mix_pick updates active fleet_id")
	assert_fn.call(director.active_scene.car_count == 7, "apply_mix_pick updates active car_count")

	var first_seed: int = director.current_seed
	var first_stage: String = director.active_scene.stage_id

	# Next pushes history and keeps locked dims
	director.next_round()
	assert_fn.call(director.can_step_prev(), "next_round enables prev_round")
	assert_fn.call(director.active_scene.fleet_id == "police-chase", "next_round preserves locked fleet")
	assert_fn.call(director.active_scene.car_count == 7, "next_round preserves locked car_count")

	# Replay keeps current setup on a fresh track seed
	var pre_replay_stage: String = director.active_scene.stage_id
	var pre_replay_event: String = director.active_scene.event_id
	var pre_replay_seed: int = director.current_seed
	director.replay_round()
	assert_fn.call(director.active_scene.stage_id == pre_replay_stage, "replay_round keeps current stage")
	assert_fn.call(director.active_scene.event_id == pre_replay_event, "replay_round keeps current event")
	assert_fn.call(director.current_seed != pre_replay_seed, "replay_round rolls a fresh track seed")

	# Toggle Replay Pin on + verify state serialization
	var pinned := director.toggle_replay_pinned()
	assert_fn.call(pinned and director.replay_pinned, "toggle_replay_pinned enables replay_pinned")
	var state := director.get_remote_room_state(1000)
	var state_dict := state.to_dict()
	assert_fn.call(state_dict.has("canPrev") and state_dict.has("replayPinned") and state_dict.has("lockedDims"), "RemoteRoomState exports canPrev, replayPinned, lockedDims")
	assert_fn.call(bool(state_dict.get("replayPinned", false)), "RemoteRoomState reflects replayPinned == true")

	# Remote commands
	var cmd_unpin := SceneTypes.RemoteCommandData.new().from_dict({"id": "c1", "type": "toggle-replay-pin"})
	assert_fn.call(director.apply_remote_command(cmd_unpin), "Remote toggle-replay-pin applies")
	assert_fn.call(not director.replay_pinned, "Remote toggle-replay-pin toggles off")

	var cmd_unlock := SceneTypes.RemoteCommandData.new().from_dict({"id": "c2", "type": "unlock-all-mix"})
	assert_fn.call(director.apply_remote_command(cmd_unlock), "Remote unlock-all-mix applies")
	assert_fn.call(director.get_locked_dims().is_empty(), "Remote unlock-all-mix clears all locks")

	var cmd_replay := SceneTypes.RemoteCommandData.new().from_dict({"id": "c3", "type": "replay-track"})
	assert_fn.call(director.apply_remote_command(cmd_replay), "Remote replay-track applies")

	# Prev steps back through history
	var stepped := director.prev_round()
	assert_fn.call(stepped, "prev_round returns true when history exists")

	var cmd_prev := SceneTypes.RemoteCommandData.new().from_dict({"id": "c4", "type": "prev-round"})
	assert_fn.call(director.apply_remote_command(cmd_prev), "Remote prev-round applies")

	# Cap history at 15 rounds
	for _i in range(20):
		director.next_round()
	var back_count: int = 0
	while director.prev_round():
		back_count += 1
	assert_fn.call(back_count <= 15 and back_count >= 10, "History buffer caps around 15 rounds (stepped back %d)" % back_count)
	assert_fn.call(first_seed >= 0 and not first_stage.is_empty(), "Initial round captured valid seed and stage")

	# Sticky camera behavior: defaults to auto if none manually chosen (even on pursuit/chase scenes)
	var fresh_dir := ShowDirector.new()
	fresh_dir.load_scene({
		"id": "pursuit-test",
		"name": "Pursuit Test",
		"stage": {"id": "over-sea", "lighting": "night"},
		"event": {"id": "pursuit"},
		"finale": {"id": "water-splash"},
		"toyBox": {"fleetId": "police-chase", "cameraMode": "chase"},
	})
	assert_fn.call(
		fresh_dir.active_scene.camera_mode == "auto",
		"Unchosen camera defaults to auto even when loading a pursuit scene requesting chase (got %s)" % fresh_dir.active_scene.camera_mode
	)

	# Manually chosen camera persists across new scenes, next_round, and prev_round
	fresh_dir.set_camera_mode("tv")
	fresh_dir.load_scene({
		"id": "drift-test",
		"name": "Drift Test",
		"stage": {"id": "over-sea", "lighting": "sunset"},
		"event": {"id": "circuit"},
		"finale": {"id": "photoshoot-stop"},
		"toyBox": {"fleetId": "rainbow", "cameraMode": "chase"},
	})
	assert_fn.call(
		fresh_dir.active_scene.camera_mode == "tv",
		"Manually chosen camera stays across scene loads (got %s)" % fresh_dir.active_scene.camera_mode
	)
	fresh_dir.next_round()
	assert_fn.call(
		fresh_dir.active_scene.camera_mode == "tv",
		"Manually chosen camera stays across next_round (got %s)" % fresh_dir.active_scene.camera_mode
	)
	fresh_dir.prev_round()
	assert_fn.call(
		fresh_dir.active_scene.camera_mode == "tv",
		"Manually chosen camera stays across prev_round history step (got %s)" % fresh_dir.active_scene.camera_mode
	)

	# DevicePrefs broadcast camera persistence
	var tmp_prefs_path := "user://_test_camera_prefs.json"
	var prefs := DevicePrefs.new(tmp_prefs_path, true)
	prefs.clear()
	assert_fn.call(prefs.get_camera_mode("") == "", "DevicePrefs cameraMode defaults empty when unset")
	assert_fn.call(prefs.save_camera_mode("chase") and prefs.get_camera_mode("") == "chase", "DevicePrefs saves and reads valid cameraMode")
	var reloaded_prefs := DevicePrefs.new(tmp_prefs_path, true)
	assert_fn.call(reloaded_prefs.get_camera_mode("") == "chase", "DevicePrefs reloads saved cameraMode from disk")
	assert_fn.call(not prefs.save_camera_mode("invalid-cam"), "DevicePrefs rejects unknown cameraMode")
	prefs.clear()


func _test_thumbnail_hint_and_framing(assert_fn: Callable) -> void:
	var base := SceneLoader.get_default_factory_scene()
	var valid_uri := "data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/"
	var sanitized_ok := SceneLoader.from_dict_sanitized({
		"id": "thumb-ok",
		"name": "Thumb OK",
		"stage": {"id": "over-sea", "lighting": "day"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"thumbnailHint": {
			"accentHex": "#112233",
			"badgeLabel": "STUNTS",
			"imageData": valid_uri,
		},
	}, base)
	assert_fn.call(
		str(sanitized_ok.thumbnail_hint.get("imageData", "")) == valid_uri,
		"SceneLoader preserves valid thumbnailHint.imageData"
	)

	var invalid_uris: Array[String] = [
		"javascript:alert(1)",
		"https://example.com/thumb.jpg",
		"data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=",
		"data:image/jpeg;base64," + "A".repeat(120001),
	]
	for bad_uri in invalid_uris:
		var sanitized_bad := SceneLoader.from_dict_sanitized({
			"id": "thumb-bad",
			"name": "Thumb Bad",
			"stage": {"id": "over-sea", "lighting": "day"},
			"event": {"id": "race"},
			"finale": {"id": "water-splash"},
			"thumbnailHint": {
				"accentHex": "#112233",
				"badgeLabel": "STUNTS",
				"imageData": bad_uri,
			},
		}, base)
		assert_fn.call(
			not sanitized_bad.thumbnail_hint.has("imageData"),
			"SceneLoader strips invalid/oversized thumbnailHint.imageData"
		)

	# Pure headless ThumbnailFraming solver across Over-Sea (loops/stunts) and Kid's Bedroom
	var director := ShowDirector.new()
	director.initialize(null, null)
	var builtins := SceneLoader.load_builtin_scenes()
	var stunt_scene: SceneTypes.SceneData = null
	var bedroom_scene: SceneTypes.SceneData = null
	for sc in builtins:
		if sc.id == "builtin-stunt-park":
			stunt_scene = sc
		elif sc.id == "builtin-bedroom-shelf":
			bedroom_scene = sc

	assert_fn.call(stunt_scene != null and bedroom_scene != null, "Built-in stunt-park and bedroom-shelf scenes found")
	if stunt_scene == null or bedroom_scene == null:
		return

	director.load_scene(stunt_scene)
	var stunt_win := ThumbnailFraming.find_best_feature_window(director.course, false)
	var s_start: float = float(stunt_win.get("s_start", 0.0))
	var s_end: float = float(stunt_win.get("s_end", 0.0))
	assert_fn.call(s_end > s_start + 20.0, "Over-Sea feature window spans > 20m")
	assert_fn.call(float(stunt_win.get("score", 0.0)) > 10.0, "Stunt park feature window yields positive feature score")

	# Non-destructive racer staging: verify live racers are untouched
	var live_s_before: float = director.racers[0].s if not director.racers.is_empty() else -1.0
	var staged := ThumbnailFraming.build_staged_racers_for_window(director.course, director.racers, s_start, s_end)
	assert_fn.call(staged.size() == director.racers.size() and not staged.is_empty(), "Staged racers match live count")
	assert_fn.call(
		is_equal_approx(director.racers[0].s, live_s_before),
		"build_staged_racers_for_window does not mutate live racers"
	)

	var hero_pts := ThumbnailFraming.collect_hero_points(director.course, staged, s_start, s_end)
	assert_fn.call(hero_pts.size() > 10, "collect_hero_points gathers track and racer envelope points")
	var oversea_pose := ThumbnailFraming.solve_fusion_horizon_camera(hero_pts, false)
	assert_fn.call(
		oversea_pose.position.is_finite() and oversea_pose.look_at.is_finite() and oversea_pose.fov > 20.0 and oversea_pose.fov < 60.0,
		"Over-Sea Fusion Horizon camera pose is finite with valid FOV"
	)
	assert_fn.call(
		oversea_pose.position.y > oversea_pose.look_at.y,
		"Over-Sea Fusion Horizon camera sits elevated above track look point"
	)

	# Kid's Bedroom room-bound clamping check
	director.load_scene(bedroom_scene)
	var bed_win := ThumbnailFraming.find_best_feature_window(director.course, true)
	var bed_s0: float = float(bed_win.get("s_start", 0.0))
	var bed_s1: float = float(bed_win.get("s_end", 0.0))
	var bed_staged := ThumbnailFraming.build_staged_racers_for_window(director.course, director.racers, bed_s0, bed_s1)
	var bed_pts := ThumbnailFraming.collect_hero_points(director.course, bed_staged, bed_s0, bed_s1)
	var bed_pose := ThumbnailFraming.solve_fusion_horizon_camera(bed_pts, true)
	assert_fn.call(
		bed_pose.position.is_finite() and absf(bed_pose.position.x) <= 45.0 and absf(bed_pose.position.z) <= 37.0 and bed_pose.position.y <= 39.0,
		"Bedroom Fusion Horizon camera stays inside room bounds (got %s)" % str(bed_pose.position)
	)


