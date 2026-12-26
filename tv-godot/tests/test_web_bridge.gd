extends RefCounted
## Headless tests for WebBridge, embedded Studio mode, legacy camera migration,
## sanitization/clamping, and contracts/web-bridge.md event payloads.


class EventLog extends RefCounted:
	var events: Array[Dictionary] = []

	func record(event_type: String, payload_json: String) -> void:
		var json := JSON.new()
		var parse_ok: bool = json.parse(payload_json) == OK
		var parsed: Dictionary = (json.data as Dictionary) if (parse_ok and json.data is Dictionary) else {}
		events.append({
			"type": event_type,
			"raw": payload_json,
			"parse_ok": parse_ok,
			"payload": parsed,
		})

	func clear() -> void:
		events.clear()

	func find_all(event_type: String) -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for ev in events:
			if ev["type"] == event_type:
				out.append(ev)
		return out

	func latest(event_type: String) -> Dictionary:
		for i in range(events.size() - 1, -1, -1):
			if events[i]["type"] == event_type:
				return events[i]
		return {}


func run_tests(assert_fn: Callable) -> void:
	_test_headless_noop_safety(assert_fn)
	_test_static_json_sanitizers(assert_fn)
	_test_dispatch_all_12_commands_and_malformed_inputs(assert_fn)
	_test_main_embedded_mode_and_events(assert_fn)
	_test_shadows_disabled_in_race_profiles(assert_fn)
	_test_tv_perf_scaler_one_shot_calibration(assert_fn)
	_test_device_prefs_quality_mode(assert_fn)
	_test_hud_telemetry_dedup(assert_fn)
	_test_fps_cap_60_support(assert_fn)
	_test_2axis_profile_matrix_and_gpu_detect(assert_fn)
	_test_ws_bridge_envelopes(assert_fn)
	_test_ws_bridge_server_dispatch(assert_fn)
	_test_stream_host_controller_safety(assert_fn)


func _test_headless_noop_safety(assert_fn: Callable) -> void:
	assert_fn.call(not OS.has_feature("web"), "Headless test runner must not report web feature")
	var bridge := WebBridge.new()
	bridge.install()
	assert_fn.call(bridge.is_installed(), "WebBridge.install marks installed even on non-web")
	assert_fn.call(not bridge.is_web_runtime(), "WebBridge.is_web_runtime() is false in headless")
	assert_fn.call(not bridge.is_emit_active(), "WebBridge.is_emit_active() is false without web or mock sink")

	# Calling emit_event without web or mock sink must safely no-op.
	bridge.emit_event("ready", {"version": "1.0.0"})
	assert_fn.call(true, "WebBridge.emit_event safely no-ops in headless mode")


func _test_static_json_sanitizers(assert_fn: Callable) -> void:
	# parse_scene_dict_json: raw object & envelope unwrapping & malformed inputs
	var raw_dict := WebBridge.parse_scene_dict_json('{"id":"custom-1","name":"Neon Bay","toyBox":{"carCount":4}}')
	assert_fn.call(raw_dict.get("id", "") == "custom-1", "parse_scene_dict_json parses raw scene JSON")
	assert_fn.call(int((raw_dict.get("toyBox", {}) as Dictionary).get("carCount", 0)) == 4, "parse_scene_dict_json preserves toyBox.carCount")

	var wrapped_dict := WebBridge.parse_scene_dict_json(
		'{"app":"playhouse-show","version":5,"scene":{"id":"wrapped-1","name":"Wrapped Scene"}}'
	)
	assert_fn.call(wrapped_dict.get("id", "") == "wrapped-1", "parse_scene_dict_json unwraps {scene:{...}} envelope")

	assert_fn.call(WebBridge.parse_scene_dict_json("").is_empty(), "Empty string yields empty scene dict")
	assert_fn.call(WebBridge.parse_scene_dict_json("{bad json").is_empty(), "Malformed JSON yields empty scene dict")
	assert_fn.call(WebBridge.parse_scene_dict_json("[1,2,3]").is_empty(), "Array root yields empty scene dict")
	assert_fn.call(WebBridge.parse_scene_dict_json("null").is_empty(), "Null JSON yields empty scene dict")
	assert_fn.call(WebBridge.parse_scene_dict_json('{"scene":"bad"}').is_empty(), "Non-object scene field yields empty dict")

	# sanitize_custom_camera_json: clamping, fallback merging, and invalid JSON handling
	var base := SceneTypes.CustomCameraRigData.new()
	base.anchor = "lead-car"
	base.motion = "orbit"
	base.side = 4.0
	base.height = 10.0
	base.back = 5.0
	base.fov = 52.0
	base.orbit_speed = 0.6
	base.look_ahead = 4.5

	var clamped := WebBridge.sanitize_custom_camera_json(
		'{"anchor":"bad-anchor","motion":"pass-by","side":99.0,"height":0.2,"back":-99.0,"fov":120.0,"orbitSpeed":-5.0,"lookAhead":50.0}',
		base
	)
	assert_fn.call(clamped != null, "Valid JSON returns sanitized CustomCameraRigData")
	assert_fn.call(clamped.anchor == "lead-car", "Invalid anchor falls back to base.anchor")
	assert_fn.call(clamped.motion == "pass-by", "Valid motion updates")
	assert_fn.call(is_equal_approx(clamped.side, 18.0), "side clamped to max 18.0")
	assert_fn.call(is_equal_approx(clamped.height, 1.5), "height clamped to min 1.5")
	assert_fn.call(is_equal_approx(clamped.back, -16.0), "back clamped to min -16.0")
	assert_fn.call(is_equal_approx(clamped.fov, 78.0), "fov clamped to max 78.0")
	assert_fn.call(is_equal_approx(clamped.orbit_speed, -2.0), "orbitSpeed clamped to min -2.0")
	assert_fn.call(is_equal_approx(clamped.look_ahead, 18.0), "lookAhead clamped to max 18.0")

	var snake_partial := WebBridge.sanitize_custom_camera_json('{"orbit_speed":1.25,"look_ahead":2.5}', base)
	assert_fn.call(snake_partial != null, "Snake-case partial rig JSON parses")
	assert_fn.call(is_equal_approx(snake_partial.orbit_speed, 1.25), "orbit_speed snake_case supported")
	assert_fn.call(is_equal_approx(snake_partial.look_ahead, 2.5), "look_ahead snake_case supported")
	assert_fn.call(is_equal_approx(snake_partial.side, 4.0), "Omitted side preserves base.side")

	assert_fn.call(WebBridge.sanitize_custom_camera_json("{not valid", base) == null, "Malformed camera JSON returns null")
	assert_fn.call(WebBridge.sanitize_custom_camera_json("[1,2]", base) == null, "Array camera JSON returns null")
	assert_fn.call(WebBridge.sanitize_custom_camera_json("123", base) == null, "Scalar camera JSON returns null")

	# parse_scene_combo_json: valid object and malformed inputs
	var combo_dict := WebBridge.parse_scene_combo_json('{"stageId":"over-sea","eventId":"show","finaleId":"none"}')
	assert_fn.call(combo_dict.get("eventId", "") == "show", "parse_scene_combo_json parses valid scene combo JSON")
	assert_fn.call(WebBridge.parse_scene_combo_json("{bad").is_empty(), "Malformed scene combo JSON yields empty dict")
	assert_fn.call(WebBridge.parse_scene_combo_json("[1,2]").is_empty(), "Array scene combo JSON yields empty dict")


func _test_dispatch_all_12_commands_and_malformed_inputs(assert_fn: Callable) -> void:
	var bridge := WebBridge.new()
	var captured: Dictionary = {
		"loadScene": 0,
		"loadSceneId": "",
		"setPaused": [],
		"nextScene": 0,
		"shuffleTrack": 0,
		"setCameraMode": [],
		"setCustomCamera": [],
		"setLightingMode": [],
		"setSirenMode": [],
		"pulseSiren": 0,
		"setSimSpeed": [],
		"setSoundPack": [],
		"setQualityMode": [],
		"setFpsCap": [],
		"setMuted": [],
		"setEmbeddedMode": [],
		"setSceneCombo": [],
	}

	bridge.load_scene_requested.connect(func(d: Dictionary) -> void:
		captured["loadScene"] = int(captured["loadScene"]) + 1
		captured["loadSceneId"] = str(d.get("id", ""))
	)
	bridge.set_paused_requested.connect(func(p: bool) -> void:
		(captured["setPaused"] as Array).append(p)
	)
	bridge.next_scene_requested.connect(func() -> void:
		captured["nextScene"] = int(captured["nextScene"]) + 1
	)
	bridge.shuffle_track_requested.connect(func() -> void:
		captured["shuffleTrack"] = int(captured["shuffleTrack"]) + 1
	)
	bridge.set_camera_mode_requested.connect(func(m: String) -> void:
		(captured["setCameraMode"] as Array).append(m)
	)
	bridge.set_custom_camera_requested.connect(func(j: String) -> void:
		(captured["setCustomCamera"] as Array).append(j)
	)
	bridge.set_lighting_mode_requested.connect(func(m: String) -> void:
		(captured["setLightingMode"] as Array).append(m)
	)
	bridge.set_siren_mode_requested.connect(func(m: String, l: Variant) -> void:
		(captured["setSirenMode"] as Array).append([m, l])
	)
	bridge.pulse_siren_requested.connect(func() -> void:
		captured["pulseSiren"] = int(captured["pulseSiren"]) + 1
	)
	bridge.set_sim_speed_requested.connect(func(s: float) -> void:
		(captured["setSimSpeed"] as Array).append(s)
	)
	bridge.set_sound_pack_requested.connect(func(p: String) -> void:
		(captured["setSoundPack"] as Array).append(p)
	)
	bridge.set_quality_mode_requested.connect(func(q: String) -> void:
		(captured["setQualityMode"] as Array).append(q)
	)
	bridge.set_fps_cap_requested.connect(func(c: int) -> void:
		(captured["setFpsCap"] as Array).append(c)
	)
	bridge.set_muted_requested.connect(func(m: bool) -> void:
		(captured["setMuted"] as Array).append(m)
	)
	bridge.set_embedded_mode_requested.connect(func(e: bool) -> void:
		(captured["setEmbeddedMode"] as Array).append(e)
	)
	bridge.set_scene_combo_requested.connect(func(c: Dictionary) -> void:
		(captured["setSceneCombo"] as Array).append(c)
	)

	# 1. loadScene
	assert_fn.call(not bridge.dispatch_command("loadScene", ["{bad"]), "Malformed loadScene returns false")
	assert_fn.call(not bridge.dispatch_command("loadScene", [123]), "Non-string loadScene returns false")
	assert_fn.call(bridge.dispatch_command("loadScene", ['{"id":"s-test","name":"Test"}']), "Valid loadScene returns true")
	assert_fn.call(int(captured["loadScene"]) == 1 and str(captured["loadSceneId"]) == "s-test", "loadScene emitted parsed dict")

	# 2. setPaused
	assert_fn.call(not bridge.dispatch_command("setPaused", ["true"]), "Non-bool setPaused ignored")
	assert_fn.call(bridge.dispatch_command("setPaused", [true]), "setPaused(true) dispatched")
	assert_fn.call(bridge.dispatch_command("setPaused", [false]), "setPaused(false) dispatched")
	assert_fn.call((captured["setPaused"] as Array) == [true, false], "setPaused signal emitted bool values")

	# 3. nextScene & 4. shuffleTrack
	assert_fn.call(bridge.dispatch_command("nextScene", []), "nextScene dispatched")
	assert_fn.call(bridge.dispatch_command("shuffleTrack", []), "shuffleTrack dispatched")
	assert_fn.call(int(captured["nextScene"]) == 1 and int(captured["shuffleTrack"]) == 1, "nextScene & shuffleTrack emitted")

	# 5. setCameraMode (v5 canonical modes only)
	assert_fn.call(not bridge.dispatch_command("setCameraMode", ["unknown-cam"]), "Unknown cameraMode ignored")
	assert_fn.call(not bridge.dispatch_command("setCameraMode", ["spin"]), "Removed legacy cameraMode spin rejected")
	assert_fn.call(bridge.dispatch_command("setCameraMode", ["chase"]), "Canonical cameraMode chase accepted")
	assert_fn.call(bridge.dispatch_command("setCameraMode", ["flyby"]), "Canonical cameraMode flyby accepted")
	assert_fn.call((captured["setCameraMode"] as Array) == ["chase", "flyby"], "setCameraMode emitted expected strings")

	# 6. setCustomCamera
	assert_fn.call(not bridge.dispatch_command("setCustomCamera", ["{bad"]), "Malformed setCustomCamera ignored")
	assert_fn.call(bridge.dispatch_command("setCustomCamera", ['{"side":12.0}']), "Valid setCustomCamera accepted")
	assert_fn.call((captured["setCustomCamera"] as Array).size() == 1, "setCustomCamera emitted once")

	# 7. setLightingMode
	assert_fn.call(not bridge.dispatch_command("setLightingMode", ["midnight"]), "Invalid lightingMode ignored")
	assert_fn.call(bridge.dispatch_command("setLightingMode", ["sunset"]), "Valid lightingMode accepted")
	assert_fn.call((captured["setLightingMode"] as Array) == ["sunset"], "setLightingMode emitted sunset")

	# 8. setSirenMode
	assert_fn.call(not bridge.dispatch_command("setSirenMode", ["loud"]), "Invalid sirenMode ignored")
	assert_fn.call(bridge.dispatch_command("setSirenMode", ["smart"]), "setSirenMode without lightsEnabled accepted")
	assert_fn.call(bridge.dispatch_command("setSirenMode", ["continuous", false]), "setSirenMode with lightsEnabled=false accepted")
	assert_fn.call(bridge.dispatch_command("setSirenMode", ["off", "bad-bool"]), "setSirenMode ignores non-bool lightsEnabled")
	var siren_calls: Array = captured["setSirenMode"]
	assert_fn.call(siren_calls.size() == 3, "Three valid setSirenMode calls emitted")
	assert_fn.call(siren_calls[0][0] == "smart" and siren_calls[0][1] == null, "Omitted lightsEnabled passes null")
	assert_fn.call(siren_calls[1][0] == "continuous" and siren_calls[1][1] == false, "Explicit false lightsEnabled preserved")
	assert_fn.call(siren_calls[2][0] == "off" and siren_calls[2][1] == null, "Non-bool lightsEnabled sanitized to null")

	# 9. pulseSiren
	assert_fn.call(bridge.dispatch_command("pulseSiren", []), "pulseSiren dispatched")
	assert_fn.call(int(captured["pulseSiren"]) == 1, "pulseSiren emitted")

	# 10. setSimSpeed
	assert_fn.call(not bridge.dispatch_command("setSimSpeed", ["fast"]), "Non-numeric setSimSpeed ignored")
	assert_fn.call(not bridge.dispatch_command("setSimSpeed", [NAN]), "NAN setSimSpeed ignored")
	assert_fn.call(not bridge.dispatch_command("setSimSpeed", [INF]), "INF setSimSpeed ignored")
	assert_fn.call(bridge.dispatch_command("setSimSpeed", [5.0]), "High setSimSpeed clamped")
	assert_fn.call(bridge.dispatch_command("setSimSpeed", [0.05]), "Low setSimSpeed clamped")
	var speeds: Array = captured["setSimSpeed"]
	assert_fn.call(speeds.size() == 2, "Valid numeric setSimSpeed emitted twice")
	assert_fn.call(is_equal_approx(float(speeds[0]), 1.5), "setSimSpeed(5.0) clamped to 1.5")
	assert_fn.call(is_equal_approx(float(speeds[1]), 0.25), "setSimSpeed(0.05) clamped to 0.25")

	# 11. setMuted & 12. setEmbeddedMode & unknown command
	assert_fn.call(not bridge.dispatch_command("setMuted", [1]), "Non-bool setMuted ignored")
	assert_fn.call(bridge.dispatch_command("setMuted", [true]), "setMuted(true) accepted")
	assert_fn.call((captured["setMuted"] as Array) == [true], "setMuted emitted true")

	assert_fn.call(not bridge.dispatch_command("setEmbeddedMode", ["yes"]), "Non-bool setEmbeddedMode ignored")
	assert_fn.call(bridge.dispatch_command("setEmbeddedMode", [true]), "setEmbeddedMode(true) accepted")
	assert_fn.call((captured["setEmbeddedMode"] as Array) == [true], "setEmbeddedMode emitted true")

	assert_fn.call(not bridge.dispatch_command("setSoundPack", ["8-bit"]), "Invalid soundPack ignored")
	assert_fn.call(not bridge.dispatch_command("setSoundPack", [99]), "Non-string soundPack ignored")
	assert_fn.call(bridge.dispatch_command("setSoundPack", ["diecast-metal"]), "setSoundPack(diecast-metal) accepted")
	assert_fn.call(bridge.dispatch_command("setSoundPack", ["real-cars"]), "setSoundPack(real-cars) accepted")
	assert_fn.call((captured["setSoundPack"] as Array) == ["diecast-metal", "real-cars"], "setSoundPack emitted expected pack IDs")

	assert_fn.call(not bridge.dispatch_command("setQualityMode", ["ultra-bogus"]), "Invalid qualityMode ignored")
	assert_fn.call(not bridge.dispatch_command("setQualityMode", [42]), "Non-string qualityMode ignored")
	assert_fn.call(bridge.dispatch_command("setQualityMode", ["tv-low"]), "setQualityMode(tv-low) accepted")
	assert_fn.call(bridge.dispatch_command("setQualityMode", ["ultra"]), "setQualityMode(ultra) accepted")
	assert_fn.call(bridge.dispatch_command("setQualityMode", ["auto"]), "setQualityMode(auto) accepted")
	assert_fn.call((captured["setQualityMode"] as Array) == ["tv-low", "ultra", "auto"], "setQualityMode emitted expected modes")

	assert_fn.call(not bridge.dispatch_command("setFpsCap", ["60"]), "Non-numeric setFpsCap ignored")
	assert_fn.call(not bridge.dispatch_command("setFpsCap", [NAN]), "NAN setFpsCap ignored")
	assert_fn.call(bridge.dispatch_command("setFpsCap", [60]), "setFpsCap(60) accepted")
	assert_fn.call(bridge.dispatch_command("setFpsCap", [30]), "setFpsCap(30) accepted")
	assert_fn.call(bridge.dispatch_command("setFpsCap", [0]), "setFpsCap(0) accepted")
	assert_fn.call(bridge.dispatch_command("setFpsCap", [144]), "setFpsCap(144) normalized")
	assert_fn.call((captured["setFpsCap"] as Array) == [60, 30, 0, 60], "setFpsCap emitted normalized values")

	assert_fn.call(not bridge.dispatch_command("setSceneCombo", ["{bad"]), "Malformed setSceneCombo ignored")
	assert_fn.call(not bridge.dispatch_command("setSceneCombo", [42]), "Non-string setSceneCombo ignored")
	assert_fn.call(
		bridge.dispatch_command("setSceneCombo", ['{"stageId":"over-sea","eventId":"show","finaleId":"water-splash"}']),
		"Valid setSceneCombo accepted"
	)
	assert_fn.call((captured["setSceneCombo"] as Array).size() == 1, "setSceneCombo emitted parsed combo dict")

	assert_fn.call(not bridge.dispatch_command("futureUnknownMethod", [1, 2]), "Unknown command returns false")


func _test_main_embedded_mode_and_events(assert_fn: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	assert_fn.call(tree != null, "SceneTree available for main.tscn test")
	if tree == null:
		return

	var main_scene := load("res://src/main.tscn") as PackedScene
	assert_fn.call(main_scene != null, "main.tscn loads cleanly")
	if main_scene == null:
		return

	var main := main_scene.instantiate()
	var bridge: WebBridge = main.call(&"get_web_bridge") as WebBridge
	assert_fn.call(bridge != null, "main exposes get_web_bridge() before _ready()")

	var log := EventLog.new()
	bridge.set_mock_event_sink(Callable(log, &"record"))
	tree.root.add_child(main)
	if not main.is_node_ready():
		main._ready()

	# 1. Verify ready and initial stateChanged events
	var ready_events := log.find_all("ready")
	assert_fn.call(ready_events.size() == 1, "ready event emitted once on _ready()")
	if not ready_events.is_empty():
		var ready_payload: Dictionary = ready_events[0]["payload"]
		assert_fn.call(ready_events[0]["parse_ok"], "ready payload is valid JSON")
		assert_fn.call(ready_payload.get("version", "") == WebBridge.CONTRACT_VERSION, "ready.version matches CONTRACT_VERSION")
		assert_fn.call(ready_payload.get("embedded", true) == false, "ready.embedded is false in non-web headless")
		assert_fn.call(not str(ready_payload.get("renderer", "")).is_empty(), "ready.renderer is non-empty")
		assert_fn.call(not str(ready_payload.get("activeSceneId", "")).is_empty(), "ready.activeSceneId is non-empty")
		assert_fn.call(not str(ready_payload.get("activeSceneName", "")).is_empty(), "ready.activeSceneName is non-empty")

	var init_state_events := log.find_all("stateChanged")
	assert_fn.call(init_state_events.size() == 1, "Initial stateChanged emitted once after ready")
	if not init_state_events.is_empty():
		var init_state: Dictionary = init_state_events[0]["payload"]
		var expected_state_keys := [
			"activeSceneId",
			"activeSceneName",
			"paused",
			"cameraMode",
			"lightingMode",
			"sirenMode",
			"soundPack",
			"qualityMode",
			"emergencyLightsEnabled",
			"simSpeed",
			"muted",
			"embedded",
			"stageId",
			"eventId",
			"finaleId",
			"activeFinaleBinding",
		]
		for k in expected_state_keys:
			assert_fn.call(init_state.has(k), "stateChanged payload includes key '%s'" % k)
		assert_fn.call(init_state.get("stageId", "") == "over-sea", "Initial stateChanged stageId is over-sea")
		assert_fn.call(init_state.get("activeFinaleBinding", "") == "native", "Initial stateChanged activeFinaleBinding is native")

	# 2. Verify embedded mode UI suppression and restore
	var ui_layer := main.get_node("PresentationUiLayer") as CanvasLayer
	var hud := main.call(&"get_presentation_hud") as PresentationHud
	var picker := main.call(&"get_scene_picker_overlay") as ScenePickerOverlay
	var qr := main.call(&"get_qr_overlay") as QrOverlay
	var director := main.call(&"get_show_director") as ShowDirector

	assert_fn.call(not bool(main.call(&"is_embedded_mode")), "Embedded mode starts false on non-web")
	assert_fn.call(ui_layer != null and ui_layer.visible, "PresentationUiLayer starts visible on TV")
	assert_fn.call(hud != null and hud.visible, "PresentationHud starts visible on TV")

	main.call(&"open_scene_picker")
	assert_fn.call(picker.is_open(), "ScenePickerOverlay opens when un-embedded")

	log.clear()
	assert_fn.call(bridge.dispatch_command("setEmbeddedMode", [true]), "setEmbeddedMode(true) succeeds")
	assert_fn.call(bool(main.call(&"is_embedded_mode")), "is_embedded_mode() becomes true")
	assert_fn.call(not picker.is_open(), "setEmbeddedMode(true) closes ScenePickerOverlay")
	assert_fn.call(not qr.is_open(), "QrOverlay stays closed when embedded")
	assert_fn.call(not hud.visible, "PresentationHud hides when embedded")
	assert_fn.call(not ui_layer.visible, "PresentationUiLayer hides when embedded")

	var emb_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(emb_state.get("embedded", false) == true, "stateChanged reports embedded=true")

	# Guarded TV overlays & hotkeys while embedded
	main.call(&"open_scene_picker")
	main.call(&"open_qr_overlay", true)
	assert_fn.call(not picker.is_open() and not qr.is_open(), "TV overlays cannot open while embedded")

	var pause_ev := InputEventAction.new()
	pause_ev.action = &"tv_pause"
	pause_ev.pressed = true
	main._input(pause_ev)
	assert_fn.call(not director.is_paused, "tv_pause hotkey ignored while embedded")
	assert_fn.call(not hud.is_controls_visible() and not hud.visible, "HUD remains hidden after input while embedded")

	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_fn.call(not hud.visible and not ui_layer.visible, "Back request ignored while embedded")

	# Restore un-embedded mode
	assert_fn.call(bridge.dispatch_command("setEmbeddedMode", [false]), "setEmbeddedMode(false) succeeds")
	assert_fn.call(not bool(main.call(&"is_embedded_mode")), "is_embedded_mode() becomes false")
	assert_fn.call(ui_layer.visible, "PresentationUiLayer restores when un-embedded")
	assert_fn.call(hud.visible, "PresentationHud restores when un-embedded")

	main.call(&"open_scene_picker")
	assert_fn.call(picker.is_open(), "ScenePickerOverlay opens again after un-embedding")
	main.call(&"close_overlays")
	assert_fn.call(not picker.is_open() and hud.visible, "close_overlays restores HUD when un-embedded")

	# 3. Verify all commands mutate ShowDirector / SoundEngine and emit stateChanged
	log.clear()
	assert_fn.call(bridge.dispatch_command("setPaused", [true]), "setPaused(true) command")
	assert_fn.call(director.is_paused, "Director paused")
	assert_fn.call(log.latest("stateChanged").get("payload", {}).get("paused", false) == true, "stateChanged reflects paused=true")

	assert_fn.call(bridge.dispatch_command("setPaused", [false]), "setPaused(false) command")
	assert_fn.call(not director.is_paused, "Director resumed")

	# Canonical camera modes
	assert_fn.call(bridge.dispatch_command("setCameraMode", ["auto"]), "Canonical auto camera mode")
	assert_fn.call(director.active_scene.camera_mode == "auto", "Camera set to auto")

	assert_fn.call(bridge.dispatch_command("setCameraMode", ["tv"]), "Canonical tv camera mode")
	assert_fn.call(director.active_scene.camera_mode == "tv", "Camera set to tv")

	assert_fn.call(bridge.dispatch_command("setCameraMode", ["custom"]), "Canonical custom camera mode")
	assert_fn.call(director.active_scene.camera_mode == "custom", "Camera set to custom")

	assert_fn.call(not bridge.dispatch_command("setCameraMode", ["action"]), "Removed legacy action mode rejected")
	assert_fn.call(not bridge.dispatch_command("setCameraMode", ["broadcast"]), "Removed legacy broadcast mode rejected")
	assert_fn.call(not bridge.dispatch_command("setCameraMode", ["spin"]), "Removed legacy spin mode rejected")
	assert_fn.call(not bridge.dispatch_command("setCameraMode", ["orbit"]), "Removed legacy orbit mode rejected")

	# setCustomCamera clamping + partial preservation
	log.clear()
	assert_fn.call(
		bridge.dispatch_command("setCustomCamera", ['{"anchor":"lead-car","side":99.0,"height":0.5,"fov":100.0}']),
		"setCustomCamera valid JSON"
	)
	assert_fn.call(director.active_scene.custom_camera.anchor == "lead-car", "setCustomCamera updates anchor")
	assert_fn.call(is_equal_approx(director.active_scene.custom_camera.side, 18.0), "setCustomCamera clamps side to 18.0")
	assert_fn.call(is_equal_approx(director.active_scene.custom_camera.height, 1.5), "setCustomCamera clamps height to 1.5")
	assert_fn.call(is_equal_approx(director.active_scene.custom_camera.fov, 78.0), "setCustomCamera clamps fov to 78.0")
	assert_fn.call(log.find_all("stateChanged").size() == 1, "setCustomCamera emits stateChanged")

	# setLightingMode, setSirenMode, pulseSiren, setSimSpeed, setMuted
	assert_fn.call(bridge.dispatch_command("setLightingMode", ["night"]), "setLightingMode(night)")
	assert_fn.call(director.active_scene.lighting_mode == "night", "Lighting updated to night")

	assert_fn.call(bridge.dispatch_command("setSirenMode", ["continuous", false]), "setSirenMode(continuous, false)")
	assert_fn.call(director.active_scene.siren_mode == "continuous", "Siren mode updated to continuous")
	assert_fn.call(director.active_scene.emergency_lights_enabled == false, "Emergency lights disabled")

	assert_fn.call(bridge.dispatch_command("setSirenMode", ["smart"]), "setSirenMode(smart) omits lightsEnabled")
	assert_fn.call(director.active_scene.siren_mode == "smart", "Siren mode updated to smart")
	assert_fn.call(director.active_scene.emergency_lights_enabled == false, "Omitted lightsEnabled preserves false")

	assert_fn.call(bridge.dispatch_command("pulseSiren", []), "pulseSiren")
	assert_fn.call(director.is_siren_pulse_active(), "Siren pulse activated")

	assert_fn.call(bridge.dispatch_command("setSimSpeed", [3.0]), "setSimSpeed(3.0) clamped")
	assert_fn.call(is_equal_approx(director.active_scene.sim_speed, 1.5), "active_scene.sim_speed clamped to 1.5")
	assert_fn.call(is_equal_approx(director.active_scene.physics.sim_speed, 1.5), "physics.sim_speed clamped to 1.5")

	assert_fn.call(bridge.dispatch_command("setMuted", [true]), "setMuted(true)")
	var muted_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(muted_state.get("muted", false) == true, "stateChanged reports muted=true")

	assert_fn.call(bridge.dispatch_command("setSoundPack", ["real-cars"]), "setSoundPack(real-cars)")
	assert_fn.call(director.active_scene.sound_pack == "real-cars", "soundPack updated to real-cars")
	var sound_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(sound_state.get("soundPack", "") == "real-cars", "stateChanged reports soundPack=real-cars")

	assert_fn.call(bridge.dispatch_command("setQualityMode", ["tv-low"]), "setQualityMode(tv-low)")
	assert_fn.call(director.quality_mode == "tv-low", "quality_mode updated to tv-low")
	var scaler := main.call(&"get_perf_scaler") as TvPerfScaler
	assert_fn.call(scaler != null and scaler.get_quality_mode() == "tv-low", "TvPerfScaler updated to tv-low")
	var qual_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(qual_state.get("qualityMode", "") == "tv-low", "stateChanged reports qualityMode=tv-low")

	# loadScene + invalid loadScene resilience + nextScene + shuffleTrack
	var load_json := '{"app":"playhouse-show","version":5,"scene":{"id":"studio-test","name":"Studio Show","stage":{"id":"over-sea","lighting":"sunset"},"toyBox":{"carCount":5,"cameraMode":"flyby"}}}'
	assert_fn.call(bridge.dispatch_command("loadScene", [load_json]), "loadScene valid envelope")
	assert_fn.call(director.active_scene.id == "studio-test", "loadScene updated active_scene.id")
	assert_fn.call(director.active_scene.camera_mode == "flyby", "loadScene updated camera_mode")

	assert_fn.call(not bridge.dispatch_command("loadScene", ["{corrupt-json"]), "Malformed loadScene ignored")
	assert_fn.call(director.active_scene.id == "studio-test", "Malformed loadScene did not alter active scene")

	var prev_seed: int = director.current_seed
	assert_fn.call(bridge.dispatch_command("shuffleTrack", []), "shuffleTrack")
	assert_fn.call(director.current_seed != prev_seed or director.round_index >= 1, "shuffleTrack rebuilt round")

	assert_fn.call(bridge.dispatch_command("nextScene", []), "nextScene")
	assert_fn.call(director.active_scene.id != "studio-test", "nextScene switched scene")

	# setSceneCombo atomic live update + single rebuild + stateChanged emission
	log.clear()
	var combo_rebuilds := [0]
	var on_combo_rebuild := func(_c: Variant, _p: Variant) -> void:
		combo_rebuilds[0] = int(combo_rebuilds[0]) + 1
	director.course_built.connect(on_combo_rebuild)
	assert_fn.call(
		bridge.dispatch_command("setSceneCombo", ['{"stageId":"over-sea","eventId":"endless","finaleId":"none","ruleConfig":{}}']),
		"setSceneCombo valid JSON"
	)
	director.course_built.disconnect(on_combo_rebuild)
	assert_fn.call(director.active_scene.event_id == "endless", "setSceneCombo updated event_id to endless")
	assert_fn.call(director.active_scene.finale_id == "none", "setSceneCombo updated finale_id to none")
	assert_fn.call(int(combo_rebuilds[0]) == 1, "setSceneCombo triggered single round rebuild")
	var combo_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(combo_state.get("stageId", "") == "over-sea", "stateChanged reports stageId=over-sea")
	assert_fn.call(combo_state.get("eventId", "") == "endless", "stateChanged reports eventId=endless")
	assert_fn.call(combo_state.get("finaleId", "") == "none", "stateChanged reports finaleId=none")
	assert_fn.call(combo_state.get("activeFinaleBinding", "") == "none", "stateChanged reports activeFinaleBinding=none")
	assert_fn.call(not bridge.dispatch_command("setSceneCombo", ["{bad-combo"]), "Malformed setSceneCombo ignored live")

	# 4. Verify diagnostics emission at 0.5s interval
	log.clear()
	main._process(0.2)
	assert_fn.call(log.find_all("diagnostics").is_empty(), "diagnostics does not emit before 0.5s")
	main._process(0.35)
	var diag_events := log.find_all("diagnostics")
	assert_fn.call(diag_events.size() == 1, "diagnostics emits once after >= 0.5s")
	if not diag_events.is_empty():
		var diag_payload: Dictionary = diag_events[0]["payload"]
		for dk in ["fps", "drawCalls", "triangles", "canvasWidth", "canvasHeight"]:
			assert_fn.call(diag_payload.has(dk), "diagnostics payload includes '%s'" % dk)

	# 5. Verify live physics/visuals, autoVariety, Garage playerCar, nudgePack, and setCameraPointer
	assert_fn.call(not director.auto_loop_rounds if bool(main.call(&"is_embedded_mode")) else director.auto_loop_rounds, "auto_loop_rounds tracks embedded mode")
	assert_fn.call(bridge.dispatch_command("setEmbeddedMode", [true]), "setEmbeddedMode(true) disables auto_loop_rounds")
	assert_fn.call(not director.auto_loop_rounds, "Embedded mode disables duplicate Godot auto_loop_rounds")

	var before_round_idx: int = director.round_index
	var before_course_seed: int = director.current_seed
	assert_fn.call(
		bridge.dispatch_command("setPhysicsConfig", ['{"gravity":14.5,"clearTrack":false,"visualTrackColor":"#336699"}']),
		"setPhysicsConfig valid JSON"
	)
	assert_fn.call(is_equal_approx(director.active_scene.physics.gravity, 14.5), "setPhysicsConfig updates gravity live")
	assert_fn.call(director.active_scene.physics.clear_track == false, "setPhysicsConfig updates clear_track live")
	assert_fn.call(director.active_scene.physics.visual_track_color == "#336699", "setPhysicsConfig updates visual_track_color live")
	assert_fn.call(director.round_index == before_round_idx and director.current_seed == before_course_seed, "setPhysicsConfig does not restart the race")
	assert_fn.call(not bridge.dispatch_command("setPhysicsConfig", ["{bad"]), "Malformed setPhysicsConfig ignored")

	assert_fn.call(bridge.dispatch_command("setAutoVariety", [true]), "setAutoVariety(true) accepted")
	assert_fn.call(director.active_scene.auto_variety == true, "auto_variety enabled")
	assert_fn.call(bridge.dispatch_command("setAutoVariety", [false]), "setAutoVariety(false) accepted")
	assert_fn.call(director.active_scene.auto_variety == false, "auto_variety disabled")
	assert_fn.call(not bridge.dispatch_command("setAutoVariety", ["yes"]), "Non-bool setAutoVariety ignored")

	var custom_car_json := '{"name":"Garage Rocket","chassis":"monster-truck","paintHex":"#12AB34","accentHex":"#FFFFFF","livery":"rally-stripes","wheels":"gold-mesh","emergencyGear":"police"}'
	assert_fn.call(not bridge.dispatch_command("enterGarage", ["{bad"]), "Malformed enterGarage ignored")
	assert_fn.call(bridge.dispatch_command("enterGarage", [custom_car_json, '{"lightingMode":"night","cameraPreset":"side","autoSpin":false}']), "enterGarage valid JSON")
	assert_fn.call(director.in_garage, "ShowDirector enters garage mode")
	assert_fn.call(director.racers.is_empty() and director.course == null, "enterGarage abandons active race")
	var g_racer := director.get_garage_racer()
	assert_fn.call(g_racer != null and g_racer.name == "Garage Rocket" and g_racer.customization.chassis == "monster-truck", "Garage showcase racer initialized")
	assert_fn.call(bridge.dispatch_command("updateGarageCar", ['{"name":"Garage Night","chassis":"police-cruiser","paintHex":"#112233","accentHex":"#FFFFFF","livery":"police","emergencyGear":"police"}']), "updateGarageCar valid JSON")
	assert_fn.call(director.get_garage_racer().customization.chassis == "police-cruiser", "updateGarageCar updates showcase chassis")
	assert_fn.call(bridge.dispatch_command("setGarageView", ['{"lightingMode":"day","orbitYaw":1.2,"zoomDist":4.1}']), "setGarageView valid JSON")
	assert_fn.call(director.get_garage_view_state()["lightingMode"] == "day", "setGarageView updates lightingMode")
	assert_fn.call(bridge.dispatch_command("pulseGarageSiren", ["police"]), "pulseGarageSiren accepted")
	assert_fn.call(bridge.dispatch_command("exitGarage", []), "exitGarage accepted")
	assert_fn.call(not director.in_garage and not director.racers.is_empty() and director.course != null, "exitGarage rebuilds fresh race")

	var r0 := director.racers[0] as StartingGrid.GridRacerState
	r0.waiting_to_start = false
	r0.speed = 10.0
	assert_fn.call(bridge.dispatch_command("nudgePack", ["speed-pulse"]), "nudgePack(speed-pulse) accepted")
	assert_fn.call(r0.speed > 18.0, "speed-pulse boosts racer speed")
	assert_fn.call(bridge.dispatch_command("nudgePack", ["drop"]), "nudgePack(drop) accepted")
	assert_fn.call(r0.airborne and r0.normal_vel > 5.0, "drop hops racers upward")
	assert_fn.call(bridge.dispatch_command("nudgePack", ["rail-kick"]), "nudgePack(rail-kick) accepted")
	assert_fn.call(absf(r0.lateral_vel) > 3.0, "rail-kick shoves racers laterally")
	assert_fn.call(not bridge.dispatch_command("nudgePack", ["invalid-nudge"]), "Invalid nudgePack ignored")

	assert_fn.call(bridge.dispatch_command("setCameraPointer", [1.25, 4.5]), "setCameraPointer accepted")
	assert_fn.call(is_equal_approx(director.get_camera_pointer_orbit(), 1.25), "Camera pointer orbit updated")
	assert_fn.call(is_equal_approx(director.get_camera_pointer_zoom(), 4.5), "Camera pointer zoom updated")
	assert_fn.call(not bridge.dispatch_command("setCameraPointer", [NAN, 0.0]), "Non-finite setCameraPointer ignored")

	# 6. Verify roundFinished emission matches RaceSnapshot schema
	log.clear()
	var snapshot := StartingGrid.compute_standings(director.racers, director.course)
	director.round_finished.emit(snapshot)
	var finish_events := log.find_all("roundFinished")
	assert_fn.call(finish_events.size() == 1, "roundFinished emitted on ShowDirector.round_finished")
	if not finish_events.is_empty():
		var finish_payload: Dictionary = finish_events[0]["payload"]
		for rk in ["courseId", "courseName", "playerRank", "totalRacers", "playerFinishTime", "personalBestTime", "isNewBest", "topSpeedKmh", "peakGForce", "standings"]:
			assert_fn.call(finish_payload.has(rk), "roundFinished payload includes '%s'" % rk)
		assert_fn.call(finish_payload.get("totalRacers", 0) == director.racers.size(), "roundFinished totalRacers matches grid")

	tree.root.remove_child(main)
	main.free()


func _test_shadows_disabled_in_race_profiles(assert_fn: Callable) -> void:
	for level in [0, 1, 2, 3]:
		var p_mobile := RenderQualityProfile.for_level(level, true)
		assert_fn.call(
			not p_mobile.shadows_enabled and p_mobile.directional_shadow_atlas_size == 0,
			"Mobile/TV race quality profile level %d disables directional shadows" % level
		)
	for level in [1, 2, 3]:
		var p_desktop := RenderQualityProfile.for_level(level, false)
		assert_fn.call(
			not p_desktop.shadows_enabled and p_desktop.directional_shadow_atlas_size == 0,
			"Desktop race quality profile level %d disables directional shadows" % level
		)
	var p_high := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_HIGH, false)
	assert_fn.call(
		p_high.shadows_enabled and p_high.directional_shadow_atlas_size == 1024 and is_equal_approx(p_high.shadow_max_distance, 85.0),
		"Desktop High profile enables 1024 directional shadows at 85m"
	)
	var p_ultra := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_ULTRA, false)
	assert_fn.call(
		p_ultra.shadows_enabled and p_ultra.directional_shadow_atlas_size == 2048 and is_equal_approx(p_ultra.shadow_max_distance, 110.0),
		"Desktop Ultra profile enables 2048 directional shadows at 110m"
	)


func _test_tv_perf_scaler_one_shot_calibration(assert_fn: Callable) -> void:
	# Healthy 60 FPS: starts at high, locks in 'high', disables processing
	var scaler_ok := TvPerfScaler.new()
	var locked_ok := [""]
	scaler_ok.calibration_locked.connect(func(tier: String) -> void: locked_ok[0] = tier)
	assert_fn.call(scaler_ok.get_quality_mode() == "auto", "TvPerfScaler starts in auto mode")
	assert_fn.call(scaler_ok.get_level_index() == 0, "TvPerfScaler starts at level 0 (high)")

	var dt_ok: float = 1.0 / 60.0
	for _i in range(300): # 5.0s > WARMUP(2.5) + EVAL(2.0)
		scaler_ok.step_frame_delta(dt_ok)

	assert_fn.call(scaler_ok.is_calibrated(), "Healthy FPS locks calibration")
	assert_fn.call(not scaler_ok.is_enabled(), "Healthy FPS disables scaler after lock")
	assert_fn.call(not scaler_ok.is_processing(), "Healthy FPS calls set_process(false)")
	assert_fn.call(locked_ok[0] == "high", "Healthy FPS locks 'high' tier (got %s)" % locked_ok[0])
	assert_fn.call(scaler_ok.get_quality_mode() == "high", "Quality mode becomes 'high' on lock")
	scaler_ok.free()

	# Consistently low FPS (~30 FPS): steps down at most twice (high -> medium -> tv-low) and locks
	var scaler_low := TvPerfScaler.new()
	var locked_low := [""]
	var transitions := [0]
	scaler_low.calibration_locked.connect(func(tier: String) -> void: locked_low[0] = tier)
	scaler_low.scale_changed.connect(func(_s: float) -> void: transitions[0] = int(transitions[0]) + 1)

	var dt_low: float = 1.0 / 30.0
	for _i in range(420): # 14.0s covers warmup + eval + settle + eval + settle + eval
		scaler_low.step_frame_delta(dt_low)

	assert_fn.call(scaler_low.is_calibrated(), "Low FPS locks calibration after reaching floor")
	assert_fn.call(not scaler_low.is_processing(), "Low FPS disables _process after lock")
	assert_fn.call(locked_low[0] == "tv-low", "Low FPS locks 'tv-low' tier (got %s)" % locked_low[0])
	assert_fn.call(int(transitions[0]) == 2, "Low FPS steps down at most twice (got %d)" % int(transitions[0]))
	scaler_low.free()


func _test_device_prefs_quality_mode(assert_fn: Callable) -> void:
	var test_path := "user://test_device_prefs_quality.json"
	var prefs := DevicePrefs.new(test_path, true)
	prefs.clear()
	assert_fn.call(prefs.get_quality_mode("") == "", "Empty DevicePrefs returns fallback qualityMode")
	assert_fn.call(not prefs.save_quality_mode("invalid-tier"), "DevicePrefs rejects invalid qualityMode")
	assert_fn.call(prefs.save_quality_mode("ultra"), "DevicePrefs saves canonical 'ultra' qualityMode")
	assert_fn.call(prefs.get_quality_mode("") == "ultra", "DevicePrefs reads back 'ultra' qualityMode")
	assert_fn.call(prefs.save_quality_mode("medium"), "DevicePrefs saves canonical 'medium' qualityMode")

	var reloaded := DevicePrefs.new(test_path, true)
	assert_fn.call(reloaded.get_quality_mode("") == "medium", "Reloaded DevicePrefs preserves saved qualityMode")
	assert_fn.call(reloaded.clear_quality_mode(), "DevicePrefs clears qualityMode")
	var reloaded_after := DevicePrefs.new(test_path, true)
	assert_fn.call(reloaded_after.get_quality_mode("") == "", "Cleared qualityMode stays empty after reload")
	prefs.clear()


func _test_hud_telemetry_dedup(assert_fn: Callable) -> void:
	var ctrl := WebBridgeController.new()
	var bridge := ctrl.get_bridge()
	var log := EventLog.new()
	bridge.set_mock_event_sink(Callable(log, &"record"))

	var director := ShowDirector.new()
	director.initialize(null, null)
	ctrl.bind_runtime(null, director, null, Callable(), Callable())
	ctrl.install_and_emit_initial()

	log.clear()
	ctrl.emit_hud_telemetry()
	ctrl.emit_hud_telemetry()
	var hud_events := log.find_all("hudTelemetry")
	assert_fn.call(
		hud_events.size() == 1,
		"emit_hud_telemetry skips duplicate unchanged payloads (emitted=%d)" % hud_events.size()
	)

	ctrl.emit_state_changed()
	ctrl.emit_hud_telemetry()
	var hud_events_after := log.find_all("hudTelemetry")
	assert_fn.call(
		hud_events_after.size() == 2,
		"emit_state_changed resets hudTelemetry signature cache (emitted=%d)" % hud_events_after.size()
	)


func _test_fps_cap_60_support(assert_fn: Callable) -> void:
	assert_fn.call(TvPerfScaler.FPS_CAP_60 == 60, "TvPerfScaler defines FPS_CAP_60 == 60")
	assert_fn.call(TvPerfScaler.normalize_fps_cap(0) == TvPerfScaler.FPS_CAP_OFF, "normalize_fps_cap(0) -> OFF")
	assert_fn.call(TvPerfScaler.normalize_fps_cap(-10) == TvPerfScaler.FPS_CAP_OFF, "normalize_fps_cap(-10) -> OFF")
	assert_fn.call(TvPerfScaler.normalize_fps_cap(30) == TvPerfScaler.FPS_CAP_SMOOTH_30, "normalize_fps_cap(30) -> 30")
	assert_fn.call(TvPerfScaler.normalize_fps_cap(60) == TvPerfScaler.FPS_CAP_60, "normalize_fps_cap(60) -> 60")
	assert_fn.call(TvPerfScaler.normalize_fps_cap(120) == TvPerfScaler.FPS_CAP_60, "normalize_fps_cap(120) clamps to 60")

	var scaler := TvPerfScaler.new()
	assert_fn.call(scaler.set_fps_cap(TvPerfScaler.FPS_CAP_60) == 60, "set_fps_cap(60) preserves 60 FPS cap")
	assert_fn.call(scaler.get_fps_cap() == 60, "get_fps_cap returns 60")
	assert_fn.call(scaler.set_fps_cap(TvPerfScaler.FPS_CAP_SMOOTH_30) == 30, "set_fps_cap(30) sets 30 FPS cap")
	assert_fn.call(scaler.set_fps_cap(TvPerfScaler.FPS_CAP_OFF) == 0, "set_fps_cap(0) disables cap")
	scaler.free()


func _test_2axis_profile_matrix_and_gpu_detect(assert_fn: Callable) -> void:
	# Axis separation: Ultra GPU with web-light CPU budget keeps full visuals + light sim.
	var ultra_web := RenderQualityProfile.from_tier_name("ultra", false, RenderQualityProfile.CPU_PROFILE_WEB_LIGHT)
	assert_fn.call(ultra_web.tier_name == RenderQualityProfile.TIER_ULTRA, "from_tier_name('ultra') resolves TIER_ULTRA")
	assert_fn.call(ultra_web.level_index == RenderQualityProfile.LEVEL_ULTRA, "ultra uses LEVEL_ULTRA (4)")
	assert_fn.call(ultra_web.env_detail_level == 3, "ultra sets env_detail_level == 3")
	assert_fn.call(ultra_web.rich_shading_enabled and ultra_web.glow_enabled and ultra_web.clearcoat_enabled, "ultra enables rich shading, glow, and clearcoat")
	assert_fn.call(is_equal_approx(ultra_web.render_scale, 1.25) and is_equal_approx(ultra_web.max_dpr, 2.0), "desktop ultra uses 1.25x scale and 2.0 max DPR")
	assert_fn.call(ultra_web.cpu_profile == RenderQualityProfile.CPU_PROFILE_WEB_LIGHT, "ultra_web keeps web-light CPU profile")
	assert_fn.call(is_equal_approx(ultra_web.physics_hz, 60.0) and ultra_web.max_physics_substeps == 3 and ultra_web.ai_tick_divider == 3 and ultra_web.default_fps_cap == 60, "web-light CPU budget uses 60Hz/3 sub/div 3/cap 60")

	# Ultra GPU with native-full CPU budget runs full 120Hz sim.
	var ultra_native := RenderQualityProfile.from_tier_name("ultra", false, RenderQualityProfile.CPU_PROFILE_NATIVE_FULL)
	assert_fn.call(ultra_native.cpu_profile == RenderQualityProfile.CPU_PROFILE_NATIVE_FULL, "ultra_native keeps native-full CPU profile")
	assert_fn.call(is_equal_approx(ultra_native.physics_hz, 120.0) and ultra_native.max_physics_substeps == 10 and ultra_native.ai_tick_divider == 2 and ultra_native.default_fps_cap == 0, "native-full CPU budget uses 120Hz/10 sub/div 2/uncapped")

	# TV low stays untouched on unshaded fast path regardless of CPU profile.
	var tv_low := RenderQualityProfile.from_tier_name("tv-low", true, RenderQualityProfile.CPU_PROFILE_NATIVE_FULL)
	assert_fn.call(tv_low.force_opaque_track and not tv_low.shadows_enabled and not tv_low.rich_shading_enabled and tv_low.env_detail_level == 0, "tv-low remains on fast unshaded path")

	# High-end / software GPU adapter auto-detection.
	assert_fn.call(RenderQualityProfile.is_high_end_desktop_gpu("NVIDIA GeForce GTX 1060 6GB"), "GTX 1060 detected as high-end GPU")
	assert_fn.call(RenderQualityProfile.is_high_end_desktop_gpu("Apple M3 Pro"), "Apple M3 Pro detected as high-end GPU")
	assert_fn.call(RenderQualityProfile.is_high_end_desktop_gpu("AMD Radeon RX 6700 XT"), "Radeon RX detected as high-end GPU")
	assert_fn.call(not RenderQualityProfile.is_high_end_desktop_gpu("ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device))"), "SwiftShader rejected as high-end GPU")
	assert_fn.call(RenderQualityProfile.is_software_renderer("llvmpipe (LLVM 15.0)"), "llvmpipe detected as software renderer")
	assert_fn.call(not RenderQualityProfile.is_high_end_desktop_gpu("Mali-G52"), "Mali-G52 not classified as high-end desktop GPU")

	assert_fn.call(RenderQualityProfile.recommended_start_level(false, "NVIDIA GeForce RTX 4070", 8) == RenderQualityProfile.LEVEL_ULTRA, "Desktop RTX recommends LEVEL_ULTRA")
	assert_fn.call(RenderQualityProfile.recommended_start_level(false, "Intel UHD Graphics 620", 8) == RenderQualityProfile.LEVEL_HIGH, "Integrated GPU recommends LEVEL_HIGH")
	assert_fn.call(RenderQualityProfile.recommended_start_level(true, "Mali-G52", 4) == RenderQualityProfile.LEVEL_PERFORMANCE, "Low-end TV recommends LEVEL_PERFORMANCE")
	assert_fn.call(TvPerfScaler.normalize_quality_mode("ultra") == "ultra", "TvPerfScaler normalizes 'ultra'")

	# Expanded 2 Hz diagnostics payload includes rolling CPU timing & 2-axis tags.
	var ctrl := WebBridgeController.new()
	var diag_log := EventLog.new()
	ctrl.get_bridge().set_mock_event_sink(Callable(diag_log, &"record"))
	ctrl.record_frame_timing(1.5, 0.5, 2)
	ctrl.record_frame_timing(2.5, 0.7, 2)
	ctrl.step_diagnostics(0.6)
	var diag_ev := diag_log.latest("diagnostics")
	assert_fn.call(not diag_ev.is_empty() and bool(diag_ev.get("parse_ok", false)), "diagnostics event emitted and parsed")
	if not diag_ev.is_empty():
		var dp: Dictionary = diag_ev["payload"]
		assert_fn.call(is_equal_approx(float(dp.get("simMs", -1.0)), 2.0), "diagnostics.simMs averages recorded frames")
		assert_fn.call(is_equal_approx(float(dp.get("visMs", -1.0)), 0.6), "diagnostics.visMs averages recorded frames")
		assert_fn.call(int(dp.get("substeps", -1)) == 2, "diagnostics.substeps averages recorded frames")
		assert_fn.call(dp.has("gpuTier") and dp.has("cpuBudget"), "diagnostics includes gpuTier and cpuBudget keys")

	# Physical-pixel scaling preserves crispness on 600p while capping 1080p/4K.
	var scale_600p := RenderQualityProfile.compute_effective_scale(
		Vector2(1024.0, 600.0), 0.48, RenderQualityProfile.LOW_END_TV_MAX_3D_PIXELS
	)
	var scale_1080p := RenderQualityProfile.compute_effective_scale(
		Vector2(1920.0, 1080.0), 0.48, RenderQualityProfile.LOW_END_TV_MAX_3D_PIXELS
	)
	var scale_4k := RenderQualityProfile.compute_effective_scale(
		Vector2(3840.0, 2160.0), 1.0, RenderQualityProfile.MOBILE_TV_MAX_3D_PIXELS
	)
	assert_fn.call(scale_600p >= 0.60 and scale_600p <= 0.72, "600p tablet tv-low scale stays balanced (0.60..0.72), got %.3f" % scale_600p)
	assert_fn.call(absf(scale_1080p - 0.48) < 0.02, "1080p tv-low scale stays near 0.48, got %.3f" % scale_1080p)
	assert_fn.call(scale_4k <= 0.51, "4K mobile TV caps 3D scale to <= 0.51, got %.3f" % scale_4k)


func _test_ws_bridge_envelopes(assert_fn: Callable) -> void:
	var valid := WebBridge.parse_ws_command_envelope_json('{"id":7,"method":"setPaused","args":[true]}')
	assert_fn.call(not valid.is_empty(), "Valid WS command envelope parses")
	assert_fn.call(valid.get("method", "") == "setPaused", "WS envelope preserves method")
	assert_fn.call(int(valid.get("id", -1)) == 7, "WS envelope preserves numeric id")
	assert_fn.call((valid.get("args", []) as Array) == [true], "WS envelope preserves args array")

	var no_args := WebBridge.parse_ws_command_envelope_json('{"id":"req-1","method":"nextScene"}')
	assert_fn.call(no_args.get("method", "") == "nextScene" and (no_args.get("args", []) as Array).is_empty(), "WS envelope defaults missing args to []")
	assert_fn.call(no_args.get("id", "") == "req-1", "WS envelope preserves string id")

	assert_fn.call(WebBridge.parse_ws_command_envelope_json("").is_empty(), "Empty WS envelope rejected")
	assert_fn.call(WebBridge.parse_ws_command_envelope_json("{bad").is_empty(), "Malformed WS envelope rejected")
	assert_fn.call(WebBridge.parse_ws_command_envelope_json("[]").is_empty(), "Array WS envelope rejected")
	assert_fn.call(WebBridge.parse_ws_command_envelope_json('{"method":"","args":[]}').is_empty(), "Blank method rejected")
	assert_fn.call(WebBridge.parse_ws_command_envelope_json('{"method":"nextScene","args":"bad"}').is_empty(), "Non-array args rejected")

	var ev_json := WebBridge.encode_ws_event_envelope("stateChanged", {"paused": true})
	var ev_parser := JSON.new()
	assert_fn.call(ev_parser.parse(ev_json) == OK and ev_parser.data is Dictionary, "Encoded WS event envelope is valid JSON")
	var ev_dict := ev_parser.data as Dictionary
	assert_fn.call(ev_dict.get("event", "") == "stateChanged", "Encoded WS event preserves event name")
	assert_fn.call(bool((ev_dict.get("payload", {}) as Dictionary).get("paused", false)), "Encoded WS event preserves payload")

	var ack_json := WebBridge.encode_ws_ack_envelope(7, false, "unknown-or-invalid-command")
	var ack_parser := JSON.new()
	assert_fn.call(ack_parser.parse(ack_json) == OK and ack_parser.data is Dictionary, "Encoded WS ack envelope is valid JSON")
	var ack_dict := ack_parser.data as Dictionary
	assert_fn.call(int(ack_dict.get("id", -1)) == 7 and ack_dict.get("ok", true) == false and ack_dict.get("error", "") == "unknown-or-invalid-command", "Encoded WS ack preserves id/ok/error")


func _test_ws_bridge_server_dispatch(assert_fn: Callable) -> void:
	var bridge := WebBridge.new()
	var paused_calls: Array[bool] = []
	var next_calls := [0]
	bridge.set_paused_requested.connect(func(p: bool) -> void: paused_calls.append(p))
	bridge.next_scene_requested.connect(func() -> void: next_calls[0] = int(next_calls[0]) + 1)

	var srv := WsBridgeServer.new()
	srv.bind_bridge(bridge, null)

	# Malformed JSON & missing method safely return empty string without error.
	assert_fn.call(srv.process_raw_command_json("{not-json") == "", "WsBridgeServer ignores malformed JSON")
	assert_fn.call(srv.process_raw_command_json('{"args":[true]}') == "", "WsBridgeServer ignores missing method")
	assert_fn.call(srv.process_raw_command_json("[]") == "", "WsBridgeServer ignores non-object root")

	# Valid command without id dispatches and emits no ack.
	assert_fn.call(srv.process_raw_command_json('{"method":"nextScene"}') == "", "Command without id returns empty ack")
	assert_fn.call(int(next_calls[0]) == 1, "WsBridgeServer dispatched nextScene")

	# Valid command with id returns ok=true ack.
	var ok_ack := srv.process_raw_command_json('{"id":42,"method":"setPaused","args":[true]}')
	var parser := JSON.new()
	assert_fn.call(parser.parse(ok_ack) == OK and parser.data is Dictionary, "WS ok ack parses as JSON")
	var ok_dict := parser.data as Dictionary
	assert_fn.call(int(ok_dict.get("id", -1)) == 42 and ok_dict.get("ok", false) == true, "WS ok ack preserves id and ok=true")
	assert_fn.call(paused_calls == [true], "WsBridgeServer dispatched setPaused(true)")

	# Unknown method with id returns ok=false ack with error.
	var err_ack := srv.process_raw_command_json('{"id":"x9","method":"noSuchMethod","args":[]}')
	assert_fn.call(parser.parse(err_ack) == OK and parser.data is Dictionary, "WS error ack parses as JSON")
	var err_dict := parser.data as Dictionary
	assert_fn.call(err_dict.get("id", "") == "x9" and err_dict.get("ok", true) == false and not str(err_dict.get("error", "")).is_empty(), "WS error ack reports unknown-or-invalid-command")
	srv.free()


func _test_stream_host_controller_safety(assert_fn: Callable) -> void:
	var cfg := StreamHostController.parse_host_config_from_args(PackedStringArray([
		"--host-stream",
		"--stream-preset=720p60",
		"--http-port=9580",
		"--ws-port=9582",
		"--discovery-port=9581",
		"--host-name=Test Rig",
		"--no-replace",
	]))
	assert_fn.call(str(cfg.get("preset", "")) == "720p60", "StreamHostController parses --stream-preset")
	assert_fn.call(int(cfg.get("httpPort", 0)) == 9580, "StreamHostController parses --http-port")
	assert_fn.call(int(cfg.get("wsPort", 0)) == 9582, "StreamHostController parses --ws-port")
	assert_fn.call(int(cfg.get("discoveryPort", 0)) == 9581, "StreamHostController parses --discovery-port")
	assert_fn.call(str(cfg.get("name", "")) == "Test Rig", "StreamHostController parses --host-name")
	assert_fn.call(bool(cfg.get("allowReplace", true)) == false, "StreamHostController parses --no-replace")

	var ready_pill := StreamHostController.format_status_pill({"connected": false}, 9480, "192.168.0.11", false)
	assert_fn.call(ready_pill == "Host Ready · 192.168.0.11:9480", "Host Ready pill matches expected format (got %s)" % ready_pill)

	var stream_pill := StreamHostController.format_status_pill(
		{"connected": true, "width": 1920, "height": 1080, "fps": 60, "encoderName": "h264_nvenc"},
		9480,
		"192.168.0.11",
		false
	)
	assert_fn.call(stream_pill == "Streaming: 1080p60 NVENC · 192.168.0.11", "Streaming pill matches expected format (got %s)" % stream_pill)

	var ctrl := StreamHostController.new()
	assert_fn.call(not ctrl.is_host_running(), "StreamHostController starts stopped")
	ctrl.free()


