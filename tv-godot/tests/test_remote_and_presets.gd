extends RefCounted


class MockHttpTransport extends FirebaseRestClient.HttpTransport:
	var requests: Array[Dictionary] = []
	var offline: bool = false
	var next_get_doc: Dictionary = {}
	var auth_calls: int = 0
	var patch_calls: int = 0
	var get_calls: int = 0

	func is_available() -> bool:
		return true

	func request(
		method: int,
		url: String,
		headers: PackedStringArray,
		body: String,
		on_complete: Callable
	) -> void:
		requests.append({
			"method": method,
			"url": url,
			"headers": headers,
			"body": body,
		})

		if offline:
			on_complete.call(FirebaseRestClient.HttpResponse.make_error("offline"))
			return

		if url.contains("accounts:signUp"):
			auth_calls += 1
			var resp_json := JSON.stringify({
				"idToken": "mock-id-token-123",
				"refreshToken": "mock-refresh-456",
				"expiresIn": "3600",
				"localId": "anon-uid-1",
			})
			on_complete.call(FirebaseRestClient.HttpResponse.make_ok(200, resp_json))
			return

		if method == HTTPClient.METHOD_PATCH:
			patch_calls += 1
			on_complete.call(FirebaseRestClient.HttpResponse.make_ok(200, "{}"))
			return

		if method == HTTPClient.METHOD_GET:
			get_calls += 1
			if next_get_doc.is_empty():
				on_complete.call(FirebaseRestClient.HttpResponse.make_ok(404, "{}"))
			else:
				on_complete.call(FirebaseRestClient.HttpResponse.make_ok(200, JSON.stringify(next_get_doc)))
			return

		on_complete.call(FirebaseRestClient.HttpResponse.make_error("Unhandled mock route", 400))


func run_tests(assert_fn: Callable) -> void:
	_test_preset_loader_builtin_catalog(assert_fn)
	_test_preset_loader_sanitization_and_extensions(assert_fn)
	_test_scene_catalog_and_v3_migration(assert_fn)
	_test_registries_and_fallbacks(assert_fn)
	_test_firestore_typed_value_roundtrip(assert_fn)
	_test_room_code_alphabet_and_dedup(assert_fn)
	_test_remote_mock_transport_and_show_director(assert_fn)
	_test_remote_graceful_offline_and_unconfigured(assert_fn)


func _test_preset_loader_builtin_catalog(assert_fn: Callable) -> void:
	var catalog := PresetLoader.load_catalog(PresetLoader.DEFAULT_BUILTIN_PATH, false)
	assert_fn.call(catalog.schema_version == 4, "Builtin catalog schemaVersion should be 4")
	assert_fn.call(catalog.factory_preset != null, "Factory preset should load")
	assert_fn.call(catalog.factory_preset.id == "factory-default", "Factory preset ID should match")
	assert_fn.call(catalog.factory_preset.location_id == "over-sea", "Factory preset location_id is over-sea")
	assert_fn.call(catalog.factory_preset.race_type_id == "race", "Factory preset race_type_id is race")
	assert_fn.call(catalog.factory_preset.finish_type_id == "water-splash", "Factory preset finish_type_id is water-splash")
	assert_fn.call(catalog.builtin_presets.size() == 9, "Expected 9 builtinPresets in v4 builtin-presets.json")

	var expected_ids := [
		"builtin-tv-rainbow",
		"builtin-police-sunset",
		"builtin-one-by-one-show",
		"builtin-night-patrol",
		"builtin-highway-marathon",
		"builtin-fire-rescue",
		"builtin-christmas-parade",
		"builtin-circuit-flow",
		"builtin-twisty-endless",
	]
	for i in range(expected_ids.size()):
		var p := catalog.builtin_presets[i]
		assert_fn.call(p.id == expected_ids[i], "Preset %d ID matches %s" % [i, expected_ids[i]])
		assert_fn.call(not p.name.is_empty(), "Preset %s has non-empty name" % p.id)
		assert_fn.call(p.car_count >= 1 and p.car_count <= 16, "Preset %s carCount within bounds" % p.id)
		assert_fn.call(p.locked_seed == null, "Builtin preset %s lockedSeed is null" % p.id)
		assert_fn.call(p.location_id == "over-sea", "Builtin preset %s location_id is over-sea" % p.id)

	var show_preset := catalog.builtin_presets[2]
	assert_fn.call(show_preset.start_mode == "show", "One-by-one show preset has startMode == show")
	assert_fn.call(show_preset.race_type_id == "show", "One-by-one show preset has raceTypeId == show")
	var night_preset := catalog.builtin_presets[3]
	assert_fn.call(night_preset.lighting_mode == "night", "Night patrol preset has lightingMode == night")
	assert_fn.call(night_preset.siren_mode == "continuous", "Night patrol preset has sirenMode == continuous")
	var marathon_preset := catalog.builtin_presets[4]
	assert_fn.call(marathon_preset.track_style_id == "highway", "Highway marathon uses highway style")
	assert_fn.call(marathon_preset.custom_track.length_meters == 760, "Highway marathon preserves 760m length")
	var christmas_preset := catalog.builtin_presets[6]
	assert_fn.call(christmas_preset.fleet_id == "christmas-campers", "Christmas preset uses christmas-campers fleet")
	assert_fn.call(christmas_preset.car_count == 8, "Christmas preset has carCount == 8")
	var circuit_preset := catalog.builtin_presets[7]
	assert_fn.call(circuit_preset.race_type_id == "circuit", "Circuit flow preset uses circuit event")
	assert_fn.call(circuit_preset.track_style_id == "flow", "Circuit flow preset uses flow style")
	var endless_preset := catalog.builtin_presets[8]
	assert_fn.call(endless_preset.race_type_id == "endless", "Twisty endless preset uses endless event")
	assert_fn.call(endless_preset.finish_type_id == "none", "Twisty endless preset uses none finish")
	var christmas_roster := FleetPresets.resolve_fleet_roster("christmas-campers", 8)
	assert_fn.call(christmas_roster.size() == 8, "christmas-campers roster resolves 8 cars")
	var unique_paints: Dictionary[String, bool] = {}
	for car in christmas_roster:
		assert_fn.call(car.chassis == "santa-camper", "christmas-campers car uses santa-camper chassis")
		unique_paints[car.paint_hex] = true
	assert_fn.call(unique_paints.size() == 8, "christmas-campers roster has 8 distinct paint colors")


func _test_preset_loader_sanitization_and_extensions(assert_fn: Callable) -> void:
	var dirty := {
		"id": "custom-dirty-show",
		"name": "Dirty Test Show",
		"carCount": 99,
		"simSpeed": 9.5,
		"cameraMode": "spin",
		"lightingMode": "invalid-mood",
		"soundPack": "invalid-pack",
		"lockedSeed": 4242,
		"runMode": "show",
		"finishMode": "ocean-splash",
		"locationId": "over-sea",
		"futureExtension": {"nestedFlag": true, "version": 4},
		"physics": {
			"gravity": 100.0,
			"trackLanes": 42,
			"visualTrackColor": "not-a-hex",
		},
	}
	var clean := PresetLoader.from_dict_sanitized(dirty)
	assert_fn.call(clean.car_count == 16, "carCount clamped to 16")
	assert_fn.call(is_equal_approx(clean.sim_speed, 1.4), "simSpeed clamped to 1.4")
	assert_fn.call(is_equal_approx(clean.physics.sim_speed, 1.4), "physics.sim_speed synced to 1.4")
	assert_fn.call(clean.camera_mode == "custom", "Legacy cameraMode 'spin' migrated to 'custom'")
	assert_fn.call(clean.custom_camera.motion == "orbit", "Legacy 'spin' sets orbit motion")
	assert_fn.call(is_equal_approx(clean.custom_camera.orbit_speed, 0.45), "Legacy 'spin' sets orbitSpeed 0.45")
	assert_fn.call(clean.lighting_mode == "day", "Invalid lightingMode falls back to day")
	assert_fn.call(clean.sound_pack == "plastic-toy", "Invalid soundPack falls back to plastic-toy")
	assert_fn.call(clean.locked_seed == 4242, "Positive lockedSeed preserved as int")
	assert_fn.call(is_equal_approx(clean.physics.gravity, 32.0), "physics.gravity clamped to 32.0")
	assert_fn.call(clean.physics.track_lanes == 10, "physics.track_lanes clamped to 10")
	assert_fn.call(clean.physics.visual_track_color == "#E87A3E", "Invalid hex falls back cleanly")
	assert_fn.call(clean.physics.prevent_fall_off_track == true, "Missing preventFallOffTrack defaults to true")

	var off_clean := PresetLoader.from_dict_sanitized({
		"id": "custom-no-barrier",
		"name": "No Barrier",
		"physics": { "preventFallOffTrack": false },
	})
	assert_fn.call(off_clean.physics.prevent_fall_off_track == false, "Explicit preventFallOffTrack=false preserved")
	assert_fn.call(off_clean.to_dict()["physics"]["preventFallOffTrack"] == false, "to_dict preserves preventFallOffTrack=false")
	assert_fn.call(clean.race_type_id == "show", "Legacy runMode promoted to race_type_id")
	assert_fn.call(clean.start_mode == "show", "start_mode synced with promoted race_type_id")
	assert_fn.call(clean.finish_type_id == "water-splash", "Legacy finishMode 'ocean-splash' migrated to canonical 'water-splash'")
	assert_fn.call(clean.location_id == "over-sea", "locationId promoted to location_id")
	assert_fn.call(not clean.extra_fields.has("runMode"), "Promoted runMode is not duplicated in extra_fields")
	assert_fn.call(not clean.extra_fields.has("finishMode"), "Promoted finishMode is not duplicated in extra_fields")
	assert_fn.call(not clean.extra_fields.has("locationId"), "Promoted locationId is not duplicated in extra_fields")
	assert_fn.call(
		clean.extra_fields.get("futureExtension", {}).get("nestedFlag", false) == true,
		"Unknown nested extension field preserved"
	)

	var round_tripped := clean.to_dict()
	assert_fn.call(round_tripped.get("locationId", "") == "over-sea", "to_dict exports promoted locationId")
	assert_fn.call(round_tripped.get("raceTypeId", "") == "show", "to_dict exports promoted raceTypeId")
	assert_fn.call(round_tripped.get("finishTypeId", "") == "water-splash", "to_dict exports canonical finishTypeId")
	assert_fn.call(round_tripped.get("runMode", "") == "show", "to_dict syncs legacy runMode mirror")
	assert_fn.call(round_tripped.get("finishMode", "") == "water-splash", "to_dict syncs finishMode mirror")


func _test_scene_catalog_and_v3_migration(assert_fn: Callable) -> void:
	var scene_cat := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	assert_fn.call(scene_cat.schema_version == 4, "SceneCatalog schemaVersion is 4")
	assert_fn.call(scene_cat.get_stage("over-sea") != null, "SceneCatalog contains over-sea stage")
	assert_fn.call(scene_cat.get_event("race") != null and scene_cat.get_event("show") != null, "SceneCatalog contains race and show")
	assert_fn.call(scene_cat.get_event("circuit") != null and scene_cat.get_event("endless") != null, "SceneCatalog contains circuit and endless")
	assert_fn.call(scene_cat.get_finish("water-splash") != null and scene_cat.get_finish("none") != null, "SceneCatalog contains water-splash and none")
	assert_fn.call(scene_cat.track_styles.size() == 6, "SceneCatalog contains 6 canonical trackStyles")
	assert_fn.call(scene_cat.length_buckets.size() == 4, "SceneCatalog contains 4 lengthBuckets")
	assert_fn.call(scene_cat.width_buckets.size() == 4, "SceneCatalog contains 4 widthBuckets")

	assert_fn.call(SceneCatalogLoader.resolve_finish_binding("over-sea", "water-splash", scene_cat) == "native", "over-sea + water-splash resolves native")
	assert_fn.call(SceneCatalogLoader.resolve_finish_binding("over-sea", "none", scene_cat) == "none", "over-sea + none resolves none")

	var bedroom := SceneCatalogLoader.StageMeta.new()
	bedroom.id = "bedroom"
	bedroom.name = "Bedroom"
	bedroom.category = "enclosed"
	bedroom.capabilities = PackedStringArray(["indoor-floor", "wall-shelf"])
	scene_cat.locations.append(bedroom)
	scene_cat.rebuild_indexes()
	assert_fn.call(SceneCatalogLoader.resolve_finish_binding("bedroom", "water-splash", scene_cat) == "adaptive", "bedroom + water-splash resolves adaptive water-canister")

	# Legacy v2 startMode='show' migrates to race_type_id='show'
	var from_start := PresetLoader.from_dict_sanitized({"schemaVersion": 2, "id": "v2-s", "name": "V2 Show", "startMode": "show"})
	assert_fn.call(from_start.race_type_id == "show" and from_start.start_mode == "show", "v2 startMode=show migrates to race_type_id=show")

	# Legacy v2 trackStyleId='endless-no-finish' migrates to event='endless', finish='none', style='mixed'
	var from_endless := PresetLoader.from_dict_sanitized({"schemaVersion": 2, "id": "v2-e", "name": "V2 Endless", "trackStyleId": "endless-no-finish"})
	assert_fn.call(from_endless.finish_type_id == "none", "v2 endless-no-finish migrates to finish_type_id=none")
	assert_fn.call(from_endless.race_type_id == "endless", "v2 endless-no-finish migrates to race_type_id=endless")
	assert_fn.call(from_endless.track_style_id == "mixed", "v2 endless-no-finish migrates track_style_id=mixed")

	# v3 explicit fields + unknown nested ruleConfig/finishConfig preserved losslessly
	var v3_custom := PresetLoader.from_dict_sanitized({
		"schemaVersion": 3,
		"id": "v3-pursuit",
		"name": "Bedroom Pursuit",
		"startMode": "show",
		"locationId": "bedroom",
		"raceTypeId": "pursuit",
		"finishTypeId": "shelf-dock",
		"ruleConfig": {"copCount": 3, "nested": {"active": true}},
		"finishConfig": {"shelfSlotCount": 8},
	})
	assert_fn.call(v3_custom.location_id == "bedroom", "v3 locationId preserved")
	assert_fn.call(v3_custom.race_type_id == "pursuit", "v3 raceTypeId overrides startMode")
	assert_fn.call(v3_custom.start_mode == "race", "v3 non-show raceTypeId syncs start_mode=race")
	assert_fn.call(v3_custom.finish_type_id == "shelf-dock", "v3 finishTypeId preserved")
	assert_fn.call(int(v3_custom.rule_config.get("copCount", 0)) == 3, "v3 ruleConfig preserved")
	assert_fn.call(bool(v3_custom.rule_config.get("nested", {}).get("active", false)) == true, "v3 nested ruleConfig preserved")
	assert_fn.call(int(v3_custom.finish_config.get("shelfSlotCount", 0)) == 8, "v3 finishConfig preserved")


func _test_registries_and_fallbacks(assert_fn: Callable) -> void:
	var rule_reg := EventRuleRegistry.new()
	assert_fn.call(rule_reg.resolve_rule_id("show", "race") == "show", "EventRuleRegistry resolves 'show'")
	assert_fn.call(rule_reg.resolve_rule_id("endless", "race") == "endless", "EventRuleRegistry resolves 'endless'")
	assert_fn.call(rule_reg.resolve_rule_id("unknown-mode", "show") == "show", "EventRuleRegistry falls back to startMode")
	assert_fn.call(rule_reg.resolve_rule_id("unknown-mode", "also-unknown") == "race", "EventRuleRegistry falls back to 'race'")
	assert_fn.call(rule_reg.get_rule_set("show").is_show_mode() == true, "ShowRuleSet reports is_show_mode() == true")
	assert_fn.call(rule_reg.get_rule_set("race").is_show_mode() == false, "RaceRuleSet reports is_show_mode() == false")
	assert_fn.call(rule_reg.get_rule_set("endless").get_required_topology() == "endless", "EndlessRuleSet requires endless topology")

	var fin_reg := FinishControllerRegistry.new()
	var endless_preset := PresetLoader.get_default_factory_preset()
	endless_preset.race_type_id = "endless"
	assert_fn.call(
		fin_reg.resolve_finish_id("", endless_preset) == "none",
		"FinishControllerRegistry resolves 'none' for endless event"
	)
	assert_fn.call(
		fin_reg.resolve_finish_id("ocean-splash", PresetLoader.get_default_factory_preset()) == "water-splash",
		"FinishControllerRegistry maps legacy ocean-splash alias to water-splash"
	)
	assert_fn.call(
		fin_reg.resolve_finish_id("unknown-finish", PresetLoader.get_default_factory_preset()) == "water-splash",
		"FinishControllerRegistry falls back to 'water-splash'"
	)


func _test_firestore_typed_value_roundtrip(assert_fn: Callable) -> void:
	var doc := {
		"fields": {
			"expiresAt": {"integerValue": "1765875600000"},
			"state": {
				"mapValue": {
					"fields": {
						"roomCode": {"stringValue": "K7M9P2"},
						"simSpeed": {"doubleValue": 0.78},
						"isPaused": {"booleanValue": false},
						"carCount": {"integerValue": "6"},
						"emptyArr": {"arrayValue": {}},
						"emptyMap": {"mapValue": {}},
						"lockedSeed": {"nullValue": null},
					}
				}
			}
		}
	}
	var decoded := FirebaseRestClient.decode_firestore_document(doc)
	assert_fn.call(decoded.get("expiresAt", 0) == 1765875600000, "Decodes int64 integerValue string")
	var st: Dictionary = decoded.get("state", {})
	assert_fn.call(st.get("roomCode", "") == "K7M9P2", "Decodes stringValue")
	assert_fn.call(is_equal_approx(float(st.get("simSpeed", 0.0)), 0.78), "Decodes doubleValue")
	assert_fn.call(st.get("isPaused", true) == false, "Decodes booleanValue")
	assert_fn.call(st.get("carCount", 0) == 6, "Decodes integerValue inside mapValue")
	assert_fn.call(st.get("emptyArr", null) is Array and (st["emptyArr"] as Array).is_empty(), "Decodes empty arrayValue")
	assert_fn.call(st.get("emptyMap", null) is Dictionary and (st["emptyMap"] as Dictionary).is_empty(), "Decodes empty mapValue")
	assert_fn.call(st.get("lockedSeed", "non-null") == null, "Decodes nullValue as null")


func _test_room_code_alphabet_and_dedup(assert_fn: Callable) -> void:
	var rng := DeterministicRng.new(998877)
	var forbidden := ["0", "O", "1", "I"]
	for i in range(120):
		var code := RemoteReceiver.generate_room_code(rng)
		assert_fn.call(code.length() == 6, "Generated room code #%d has length 6" % i)
		for bad in forbidden:
			assert_fn.call(not code.contains(bad), "Room code %s must never contain %s" % [code, bad])

	assert_fn.call(RemoteReceiver.normalize_room_code(" k7-m9 p2xx ") == "K7M9P2", "normalize_room_code strips & uppercases")

	var receiver := RemoteReceiver.new()
	assert_fn.call(receiver.record_command_id("cmd-0") == true, "First cmd-0 accepted")
	assert_fn.call(receiver.record_command_id("cmd-0") == false, "Duplicate cmd-0 rejected")
	for i in range(1, 201):
		assert_fn.call(receiver.record_command_id("cmd-%d" % i) == true, "Unique cmd-%d accepted" % i)
	assert_fn.call(receiver.record_command_id("cmd-200") == false, "Recent cmd-200 still deduplicated")
	assert_fn.call(receiver.record_command_id("cmd-0") == true, "Oldest cmd-0 evicted after >200 entries")


func _test_remote_mock_transport_and_show_director(assert_fn: Callable) -> void:
	var cfg := FirebaseRestClient.FirebaseConfig.new()
	cfg.api_key = "test-api-key"
	cfg.project_id = "test-project-id"
	var mock_transport := MockHttpTransport.new()
	var client := FirebaseRestClient.new(cfg, mock_transport)
	var receiver := RemoteReceiver.new(client)

	var director := ShowDirector.new(4242)
	director.initialize(null, receiver)

	assert_fn.call(mock_transport.auth_calls == 1, "RemoteReceiver signed in anonymously on start")
	assert_fn.call(mock_transport.patch_calls >= 1, "RemoteReceiver published initial room state")
	assert_fn.call(receiver.status == RemoteReceiver.STATUS_CONNECTED, "RemoteReceiver status is connected")
	assert_fn.call(receiver.room_code.length() == 6, "RemoteReceiver has 6-char room code")
	assert_fn.call(receiver.get_qr_url().ends_with("?remote=%s" % receiver.room_code), "QR URL includes room code")

	# Two default-seeded ShowDirectors must not share the same deterministic room code
	var codes_seen: Dictionary[String, bool] = {}
	for _k in range(4):
		var probe_recv := RemoteReceiver.new(FirebaseRestClient.new(FirebaseRestClient.FirebaseConfig.new(), MockHttpTransport.new()))
		var probe_dir := ShowDirector.new()
		probe_dir.initialize(null, probe_recv)
		assert_fn.call(probe_recv.room_code.length() == 6, "Default ShowDirector produces 6-char room code")
		codes_seen[probe_recv.room_code] = true
	assert_fn.call(codes_seen.size() >= 2, "Default ShowDirectors generate distinct random room codes per session")

	var initial_preset_id := director.active_preset.id
	assert_fn.call(initial_preset_id == "builtin-tv-rainbow", "Initial preset is builtin-tv-rainbow")

	# 1. Mock a Firestore GET response containing a `load-preset` command
	var future_exp := FirebaseRestClient.current_epoch_ms() + 60_000
	var remote_preset_dict := {
		"id": "remote-custom-night",
		"name": "Remote Night Stunt",
		"trackStyleId": "stunt-park",
		"carCount": 5,
		"startMode": "race",
		"fleetId": "all-police",
		"simSpeed": 0.92,
		"sirenMode": "continuous",
		"emergencyLightsEnabled": true,
		"cameraMode": "chase",
		"lightingMode": "night",
		"lockedSeed": 55555,
		"customExtensionTag": "keep-me",
	}
	mock_transport.next_get_doc = {
		"fields": {
			"expiresAt": FirebaseRestClient.encode_firestore_value(future_exp),
			"lastCommand": FirebaseRestClient.encode_firestore_value({
				"id": "cmd-load-1",
				"type": "load-preset",
				"preset": remote_preset_dict,
			}),
		}
	}

	# Advance past 750ms poll interval
	director.step(0.8)
	assert_fn.call(mock_transport.get_calls == 1, "Polled remote_rooms once after 0.8s")
	assert_fn.call(director.active_preset.id == "remote-custom-night", "load-preset applied to ShowDirector")
	assert_fn.call(director.active_preset.lighting_mode == "night", "load-preset updated lighting_mode")
	assert_fn.call(director.active_preset.camera_mode == "chase", "load-preset updated camera_mode")
	assert_fn.call(director.active_preset.extra_fields.get("customExtensionTag", "") == "keep-me", "load-preset kept unknown field")
	assert_fn.call(director.racers.size() == 5, "load-preset rebuilt grid with 5 racers")

	# 2. Poll again with the exact same cmd.id -> must deduplicate and NOT reload
	director.set_camera_mode("tv")
	director.step(0.8)
	assert_fn.call(mock_transport.get_calls == 2, "Polled remote_rooms a second time")
	assert_fn.call(director.active_preset.camera_mode == "tv", "Duplicate cmd-load-1 was ignored")

	# 3. Mock `next-show` command
	mock_transport.next_get_doc = {
		"fields": {
			"expiresAt": FirebaseRestClient.encode_firestore_value(future_exp),
			"lastCommand": FirebaseRestClient.encode_firestore_value({
				"id": "cmd-next-2",
				"type": "next-show",
			}),
		}
	}
	director.step(0.8)
	assert_fn.call(director.active_preset.id != "remote-custom-night", "next-show switched away from remote-custom-night")
	assert_fn.call(director.round_index >= 1, "next-show incremented round_index")

	# 3b. Mock `set-sound-pack` command
	mock_transport.next_get_doc = {
		"fields": {
			"expiresAt": FirebaseRestClient.encode_firestore_value(future_exp),
			"lastCommand": FirebaseRestClient.encode_firestore_value({
				"id": "cmd-sound-3",
				"type": "set-sound-pack",
				"soundPack": "diecast-metal",
			}),
		}
	}
	director.step(0.8)
	assert_fn.call(director.active_preset.sound_pack == "diecast-metal", "set-sound-pack updated active_preset.sound_pack")

	# 3c. Mock `set-quality` command
	mock_transport.next_get_doc = {
		"fields": {
			"expiresAt": FirebaseRestClient.encode_firestore_value(future_exp),
			"lastCommand": FirebaseRestClient.encode_firestore_value({
				"id": "cmd-quality-4",
				"type": "set-quality",
				"quality": "tv-low",
			}),
		}
	}
	director.step(0.8)
	assert_fn.call(director.quality_mode == "tv-low", "set-quality updated ShowDirector.quality_mode to tv-low")
	assert_fn.call(director.get_remote_room_state().graphics_quality == "tv-low", "RemoteRoomStateData exports graphics_quality=tv-low")

	# 3d. Mock `set-scene-combo` remote command (atomic update + single round rebuild)
	var combo_rebuilds := [0]
	var on_combo_rebuild := func(_c: Variant, _p: Variant) -> void:
		combo_rebuilds[0] = int(combo_rebuilds[0]) + 1
	director.course_built.connect(on_combo_rebuild)
	mock_transport.next_get_doc = {
		"fields": {
			"expiresAt": FirebaseRestClient.encode_firestore_value(future_exp),
			"lastCommand": FirebaseRestClient.encode_firestore_value({
				"id": "cmd-combo-5",
				"type": "set-scene-combo",
				"locationId": "over-sea",
				"raceTypeId": "endless",
				"finishTypeId": "none",
			}),
		}
	}
	director.step(0.8)
	director.course_built.disconnect(on_combo_rebuild)
	assert_fn.call(director.active_preset.location_id == "over-sea", "set-scene-combo updated location_id")
	assert_fn.call(director.active_preset.race_type_id == "endless" and director.active_preset.start_mode == "race", "set-scene-combo updated race_type_id & start_mode")
	assert_fn.call(director.active_preset.finish_type_id == "none", "set-scene-combo updated finish_type_id")
	assert_fn.call(int(combo_rebuilds[0]) == 1, "set-scene-combo triggered exactly one round rebuild")
	var combo_room_state := director.get_remote_room_state()
	assert_fn.call(combo_room_state.location_id == "over-sea", "RemoteRoomStateData exports location_id")
	assert_fn.call(combo_room_state.race_type_id == "endless", "RemoteRoomStateData exports race_type_id")
	assert_fn.call(combo_room_state.finish_type_id == "none", "RemoteRoomStateData exports finish_type_id")
	assert_fn.call(director.get_active_finish_binding() == "none", "get_active_finish_binding returns none for endless")

	# 4. Mock unknown command -> safely ignored without error
	var before_id := director.active_preset.id
	mock_transport.next_get_doc = {
		"fields": {
			"expiresAt": FirebaseRestClient.encode_firestore_value(future_exp),
			"lastCommand": FirebaseRestClient.encode_firestore_value({
				"id": "cmd-unknown-3",
				"type": "future-v9-command",
			}),
		}
	}
	director.step(0.8)
	assert_fn.call(director.active_preset.id == before_id, "Unknown remote command safely ignored")

	# 5. Verify ShowDirector step produces valid CameraPose & step events buffer
	var pose := director.step(1.0 / 60.0)
	assert_fn.call(pose != null and pose.is_valid(), "ShowDirector.step returns valid CameraPose")
	assert_fn.call(director.get_step_events().size() >= director.racers.size() * SimulationStep.EVENT_STRIDE, "Step event buffer populated")


func _test_remote_graceful_offline_and_unconfigured(assert_fn: Callable) -> void:
	# Unconfigured client (empty API key / project ID)
	var empty_cfg := FirebaseRestClient.FirebaseConfig.new()
	var unconf_receiver := RemoteReceiver.new(FirebaseRestClient.new(empty_cfg, MockHttpTransport.new()))
	var director_unconf := ShowDirector.new(1111)
	director_unconf.initialize(null, unconf_receiver)
	assert_fn.call(unconf_receiver.status == RemoteReceiver.STATUS_UNCONFIGURED, "Unconfigured receiver stays unconfigured")
	var pose1 := director_unconf.step(1.0 / 60.0)
	assert_fn.call(pose1.is_valid(), "ShowDirector runs normally when remote is unconfigured")

	# Configured client with offline transport
	var cfg := FirebaseRestClient.FirebaseConfig.new()
	cfg.api_key = "test-key"
	cfg.project_id = "test-proj"
	var offline_transport := MockHttpTransport.new()
	offline_transport.offline = true
	var offline_receiver := RemoteReceiver.new(FirebaseRestClient.new(cfg, offline_transport))
	var director_offline := ShowDirector.new(2222)
	director_offline.initialize(null, offline_receiver)
	assert_fn.call(offline_receiver.status == RemoteReceiver.STATUS_OFFLINE, "Offline transport sets status to offline")
	var pose2 := director_offline.step(1.0 / 60.0)
	assert_fn.call(pose2.is_valid(), "ShowDirector runs normally when remote is offline")
