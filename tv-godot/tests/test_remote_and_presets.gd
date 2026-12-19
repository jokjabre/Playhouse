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
	_test_registries_and_fallbacks(assert_fn)
	_test_firestore_typed_value_roundtrip(assert_fn)
	_test_room_code_alphabet_and_dedup(assert_fn)
	_test_remote_mock_transport_and_show_director(assert_fn)
	_test_remote_graceful_offline_and_unconfigured(assert_fn)


func _test_preset_loader_builtin_catalog(assert_fn: Callable) -> void:
	var catalog := PresetLoader.load_catalog(PresetLoader.DEFAULT_BUILTIN_PATH, false)
	assert_fn.call(catalog.schema_version == 2, "Builtin catalog schemaVersion should be 2")
	assert_fn.call(catalog.factory_preset != null, "Factory preset should load")
	assert_fn.call(catalog.factory_preset.id == "factory-default", "Factory preset ID should match")
	assert_fn.call(catalog.builtin_presets.size() == 6, "Expected 6 builtinPresets in builtin-presets.json")

	var expected_ids := [
		"builtin-tv-rainbow",
		"builtin-police-sunset",
		"builtin-one-by-one-show",
		"builtin-night-patrol",
		"builtin-base-jump-splash",
		"builtin-fire-rescue",
	]
	for i in range(expected_ids.size()):
		var p := catalog.builtin_presets[i]
		assert_fn.call(p.id == expected_ids[i], "Preset %d ID matches %s" % [i, expected_ids[i]])
		assert_fn.call(not p.name.is_empty(), "Preset %s has non-empty name" % p.id)
		assert_fn.call(p.car_count >= 1 and p.car_count <= 16, "Preset %s carCount within bounds" % p.id)
		assert_fn.call(p.locked_seed == null, "Builtin preset %s lockedSeed is null" % p.id)

	var show_preset := catalog.builtin_presets[2]
	assert_fn.call(show_preset.start_mode == "show", "One-by-one show preset has startMode == show")
	var night_preset := catalog.builtin_presets[3]
	assert_fn.call(night_preset.lighting_mode == "night", "Night patrol preset has lightingMode == night")
	assert_fn.call(night_preset.siren_mode == "continuous", "Night patrol preset has sirenMode == continuous")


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
		"futureExtension": {"nestedFlag": true, "version": 3},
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
	assert_fn.call(clean.extra_fields.get("runMode", "") == "show", "Extension field runMode preserved")
	assert_fn.call(clean.extra_fields.get("finishMode", "") == "ocean-splash", "Extension field finishMode preserved")
	assert_fn.call(clean.extra_fields.get("locationId", "") == "over-sea", "Extension field locationId preserved")
	assert_fn.call(
		clean.extra_fields.get("futureExtension", {}).get("nestedFlag", false) == true,
		"Unknown nested extension field preserved"
	)

	var round_tripped := clean.to_dict()
	assert_fn.call(round_tripped.get("locationId", "") == "over-sea", "to_dict preserves extra_fields")


func _test_registries_and_fallbacks(assert_fn: Callable) -> void:
	var run_reg := RunModeRegistry.new()
	assert_fn.call(run_reg.resolve_mode_id("show", "race") == "show", "RunModeRegistry resolves 'show'")
	assert_fn.call(run_reg.resolve_mode_id("unknown-mode", "show") == "show", "RunModeRegistry falls back to startMode")
	assert_fn.call(run_reg.resolve_mode_id("unknown-mode", "also-unknown") == "race", "RunModeRegistry falls back to 'race'")
	assert_fn.call(run_reg.get_handler("show").is_show_mode() == true, "Show handler reports is_show_mode() == true")
	assert_fn.call(run_reg.get_handler("race").is_show_mode() == false, "Race handler reports is_show_mode() == false")

	var fin_reg := FinishRegistry.new()
	var endless_preset := PresetLoader.get_default_factory_preset()
	endless_preset.track_style_id = "endless-no-finish"
	assert_fn.call(
		fin_reg.resolve_mode_id("", endless_preset) == "endless",
		"FinishRegistry resolves 'endless' for endless-no-finish trackStyleId"
	)
	assert_fn.call(
		fin_reg.resolve_mode_id("unknown-finish", PresetLoader.get_default_factory_preset()) == "ocean-splash",
		"FinishRegistry falls back to 'ocean-splash'"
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
