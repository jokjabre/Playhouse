class_name TestMath extends RefCounted

func run_tests(assert_fn: Callable) -> void:
	# 1. DeterministicRng consistency and state preservation
	var rng1 = DeterministicRng.new(42)
	var rng2 = DeterministicRng.new(42)
	assert_fn.call(rng1.next_float() == rng2.next_float(), "DeterministicRng identical seed initial float match")
	assert_fn.call(rng1.next_range(10.0, 20.0) == rng2.next_range(10.0, 20.0), "DeterministicRng range match")
	
	var st = rng1.get_state()
	var val_a = rng1.next_float()
	rng1.set_state(st)
	var val_b = rng1.next_float()
	assert_fn.call(val_a == val_b, "DeterministicRng get_state/set_state restores exact sequence")

	# 2. ShowPresetData from_dict -> to_dict round-trip with unknown extension keys
	var raw_preset = {
		"id": "test-show",
		"name": "Test Show Preset",
		"trackStyleId": "show-jumping",
		"customTrack": {"slopes": 5, "straights": 5, "hills": 4, "jumps": 6, "loops": 3, "turns": 5, "helixes": 2, "boosters": 4, "lengthMeters": 340, "oceanJump": 4},
		"carCount": 4,
		"startMode": "race",
		"fleetId": "rainbow",
		"customFleetSlots": [],
		"simSpeed": 1.0,
		"sirenMode": "off",
		"emergencyLightsEnabled": true,
		"cameraMode": "tv",
		"customCamera": {"anchor": "pack", "motion": "follow", "side": 8.5, "height": 7.5, "back": 6.5, "fov": 46.0, "orbitSpeed": 0.45, "lookAhead": 3.0},
		"lightingMode": "day",
		"physics": {"gravity": 19.0, "carWeight": 1.35, "rollingResistance": 0.8, "airDrag": 0.85, "downforce": 0.5, "crestGrip": 24.0, "lateralDamping": 2.0, "sideSlideScale": 0.0, "edgeAvoidance": 0.75, "bounceRestitution": 0.09, "angularDamping": 1.6, "flipPrevention": 0.5, "railHeight": 0.87, "railVaultThreshold": 12.5, "boosterStrength": 1.35, "rubberBanding": 0.9, "minCarSpeed": 12.5, "trackLanes": 7, "transparentTrack": true, "transparentLoops": true, "transparentRails": true, "simSpeed": 0.78, "lightingMode": "day", "cameraSide": 17.5, "cameraHeight": 15.0, "cameraBack": 12.0, "visualExposure": 1.0, "visualSunIntensity": 1.55, "visualAmbientIntensity": 1.5, "visualReflection": 0.4, "visualCarMetalness": 0.14, "visualCarRoughness": 0.38, "visualCarClearcoat": 0.18, "visualTrackOpacity": 0.42, "visualBloom": 0.0, "visualTrackColor": "#E87A3E", "visualOceanColor": "#35AEE0", "visualSkyColor": "#9CD0F5"},
		"lockedSeed": 1234,
		"futureCustomExtensionKey": "should-be-preserved"
	}
	var preset_data = PresetTypes.ShowPresetData.new().from_dict(raw_preset)
	var serialized = preset_data.to_dict()
	assert_fn.call(serialized.get("id") == "test-show", "ShowPresetData round-trip id")
	assert_fn.call(serialized.get("futureCustomExtensionKey") == "should-be-preserved", "ShowPresetData preserves unknown extension keys")

	# 3. Vec3Math zero-length safety
	var zero_v = Vector3.ZERO
	var safe_res = Vec3Math.safe_normalize(zero_v, Vector3.UP)
	assert_fn.call(safe_res == Vector3.UP, "Vec3Math safe_normalize handles zero vector without NaN")
	assert_fn.call(not is_nan(safe_res.x) and not is_nan(safe_res.y) and not is_nan(safe_res.z), "Vec3Math safe_normalize outputs valid numbers")
