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
	# parse_preset_dict_json: raw object & envelope unwrapping & malformed inputs
	var raw_dict := WebBridge.parse_preset_dict_json('{"id":"custom-1","name":"Neon Bay","carCount":4}')
	assert_fn.call(raw_dict.get("id", "") == "custom-1", "parse_preset_dict_json parses raw preset JSON")
	assert_fn.call(int(raw_dict.get("carCount", 0)) == 4, "parse_preset_dict_json preserves carCount")

	var wrapped_dict := WebBridge.parse_preset_dict_json(
		'{"app":"playhouse-show","version":1,"preset":{"id":"wrapped-1","name":"Wrapped Show"}}'
	)
	assert_fn.call(wrapped_dict.get("id", "") == "wrapped-1", "parse_preset_dict_json unwraps {preset:{...}} envelope")

	assert_fn.call(WebBridge.parse_preset_dict_json("").is_empty(), "Empty string yields empty preset dict")
	assert_fn.call(WebBridge.parse_preset_dict_json("{bad json").is_empty(), "Malformed JSON yields empty preset dict")
	assert_fn.call(WebBridge.parse_preset_dict_json("[1,2,3]").is_empty(), "Array root yields empty preset dict")
	assert_fn.call(WebBridge.parse_preset_dict_json("null").is_empty(), "Null JSON yields empty preset dict")
	assert_fn.call(WebBridge.parse_preset_dict_json('{"preset":"bad"}').is_empty(), "Non-object preset field yields empty dict")

	# sanitize_custom_camera_json: clamping, fallback merging, and invalid JSON handling
	var base := PresetTypes.CustomCameraRigData.new()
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
	var combo_dict := WebBridge.parse_scene_combo_json('{"locationId":"over-sea","raceTypeId":"show","finishTypeId":"endless"}')
	assert_fn.call(combo_dict.get("raceTypeId", "") == "show", "parse_scene_combo_json parses valid scene combo JSON")
	assert_fn.call(WebBridge.parse_scene_combo_json("{bad").is_empty(), "Malformed scene combo JSON yields empty dict")
	assert_fn.call(WebBridge.parse_scene_combo_json("[1,2]").is_empty(), "Array scene combo JSON yields empty dict")


func _test_dispatch_all_12_commands_and_malformed_inputs(assert_fn: Callable) -> void:
	var bridge := WebBridge.new()
	var captured: Dictionary = {
		"loadPreset": 0,
		"loadPresetId": "",
		"setPaused": [],
		"nextShow": 0,
		"shuffleTrack": 0,
		"setCameraMode": [],
		"setCustomCamera": [],
		"setLightingMode": [],
		"setSirenMode": [],
		"pulseSiren": 0,
		"setSimSpeed": [],
		"setSoundPack": [],
		"setQualityMode": [],
		"setMuted": [],
		"setEmbeddedMode": [],
		"setSceneCombo": [],
	}

	bridge.load_preset_requested.connect(func(d: Dictionary) -> void:
		captured["loadPreset"] = int(captured["loadPreset"]) + 1
		captured["loadPresetId"] = str(d.get("id", ""))
	)
	bridge.set_paused_requested.connect(func(p: bool) -> void:
		(captured["setPaused"] as Array).append(p)
	)
	bridge.next_show_requested.connect(func() -> void:
		captured["nextShow"] = int(captured["nextShow"]) + 1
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
	bridge.set_muted_requested.connect(func(m: bool) -> void:
		(captured["setMuted"] as Array).append(m)
	)
	bridge.set_embedded_mode_requested.connect(func(e: bool) -> void:
		(captured["setEmbeddedMode"] as Array).append(e)
	)
	bridge.set_scene_combo_requested.connect(func(c: Dictionary) -> void:
		(captured["setSceneCombo"] as Array).append(c)
	)

	# 1. loadPreset
	assert_fn.call(not bridge.dispatch_command("loadPreset", ["{bad"]), "Malformed loadPreset returns false")
	assert_fn.call(not bridge.dispatch_command("loadPreset", [123]), "Non-string loadPreset returns false")
	assert_fn.call(bridge.dispatch_command("loadPreset", ['{"id":"p-test","name":"Test"}']), "Valid loadPreset returns true")
	assert_fn.call(int(captured["loadPreset"]) == 1 and str(captured["loadPresetId"]) == "p-test", "loadPreset emitted parsed dict")

	# 2. setPaused
	assert_fn.call(not bridge.dispatch_command("setPaused", ["true"]), "Non-bool setPaused ignored")
	assert_fn.call(bridge.dispatch_command("setPaused", [true]), "setPaused(true) dispatched")
	assert_fn.call(bridge.dispatch_command("setPaused", [false]), "setPaused(false) dispatched")
	assert_fn.call((captured["setPaused"] as Array) == [true, false], "setPaused signal emitted bool values")

	# 3. nextShow & 4. shuffleTrack
	assert_fn.call(bridge.dispatch_command("nextShow", []), "nextShow dispatched")
	assert_fn.call(bridge.dispatch_command("shuffleTrack", []), "shuffleTrack dispatched")
	assert_fn.call(int(captured["nextShow"]) == 1 and int(captured["shuffleTrack"]) == 1, "nextShow & shuffleTrack emitted")

	# 5. setCameraMode (canonical + legacy)
	assert_fn.call(not bridge.dispatch_command("setCameraMode", ["unknown-cam"]), "Unknown cameraMode ignored")
	assert_fn.call(bridge.dispatch_command("setCameraMode", ["chase"]), "Canonical cameraMode chase accepted")
	assert_fn.call(bridge.dispatch_command("setCameraMode", ["spin"]), "Legacy cameraMode spin accepted")
	assert_fn.call((captured["setCameraMode"] as Array) == ["chase", "spin"], "setCameraMode emitted expected strings")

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
	assert_fn.call(is_equal_approx(float(speeds[0]), 1.4), "setSimSpeed(5.0) clamped to 1.4")
	assert_fn.call(is_equal_approx(float(speeds[1]), 0.35), "setSimSpeed(0.05) clamped to 0.35")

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
	assert_fn.call(bridge.dispatch_command("setQualityMode", ["auto"]), "setQualityMode(auto) accepted")
	assert_fn.call((captured["setQualityMode"] as Array) == ["tv-low", "auto"], "setQualityMode emitted expected modes")

	assert_fn.call(not bridge.dispatch_command("setSceneCombo", ["{bad"]), "Malformed setSceneCombo ignored")
	assert_fn.call(not bridge.dispatch_command("setSceneCombo", [42]), "Non-string setSceneCombo ignored")
	assert_fn.call(
		bridge.dispatch_command("setSceneCombo", ['{"locationId":"over-sea","raceTypeId":"show","finishTypeId":"ocean-splash"}']),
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
		assert_fn.call(ready_payload.get("version", "") == "1.0.0", "ready.version == '1.0.0'")
		assert_fn.call(ready_payload.get("embedded", true) == false, "ready.embedded is false in non-web headless")
		assert_fn.call(not str(ready_payload.get("renderer", "")).is_empty(), "ready.renderer is non-empty")
		assert_fn.call(not str(ready_payload.get("activePresetId", "")).is_empty(), "ready.activePresetId is non-empty")
		assert_fn.call(not str(ready_payload.get("activePresetName", "")).is_empty(), "ready.activePresetName is non-empty")

	var init_state_events := log.find_all("stateChanged")
	assert_fn.call(init_state_events.size() == 1, "Initial stateChanged emitted once after ready")
	if not init_state_events.is_empty():
		var init_state: Dictionary = init_state_events[0]["payload"]
		var expected_state_keys := [
			"activePresetId",
			"activePresetName",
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
			"locationId",
			"raceTypeId",
			"finishTypeId",
			"activeFinishBinding",
		]
		for k in expected_state_keys:
			assert_fn.call(init_state.has(k), "stateChanged payload includes key '%s'" % k)
		assert_fn.call(init_state.get("locationId", "") == "over-sea", "Initial stateChanged locationId is over-sea")
		assert_fn.call(init_state.get("activeFinishBinding", "") == "native", "Initial stateChanged activeFinishBinding is native")

	# 2. Verify embedded mode UI suppression and restore
	var ui_layer := main.get_node("PresentationUiLayer") as CanvasLayer
	var hud := main.call(&"get_presentation_hud") as PresentationHud
	var picker := main.call(&"get_preset_picker_overlay") as PresetPickerOverlay
	var qr := main.call(&"get_qr_overlay") as QrOverlay
	var director := main.call(&"get_show_director") as ShowDirector

	assert_fn.call(not bool(main.call(&"is_embedded_mode")), "Embedded mode starts false on non-web")
	assert_fn.call(ui_layer != null and ui_layer.visible, "PresentationUiLayer starts visible on TV")
	assert_fn.call(hud != null and hud.visible, "PresentationHud starts visible on TV")

	main.call(&"open_preset_picker")
	assert_fn.call(picker.is_open(), "PresetPickerOverlay opens when un-embedded")

	log.clear()
	assert_fn.call(bridge.dispatch_command("setEmbeddedMode", [true]), "setEmbeddedMode(true) succeeds")
	assert_fn.call(bool(main.call(&"is_embedded_mode")), "is_embedded_mode() becomes true")
	assert_fn.call(not picker.is_open(), "setEmbeddedMode(true) closes PresetPickerOverlay")
	assert_fn.call(not qr.is_open(), "QrOverlay stays closed when embedded")
	assert_fn.call(not hud.visible, "PresentationHud hides when embedded")
	assert_fn.call(not ui_layer.visible, "PresentationUiLayer hides when embedded")

	var emb_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(emb_state.get("embedded", false) == true, "stateChanged reports embedded=true")

	# Guarded TV overlays & hotkeys while embedded
	main.call(&"open_preset_picker")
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

	main.call(&"open_preset_picker")
	assert_fn.call(picker.is_open(), "PresetPickerOverlay opens again after un-embedding")
	main.call(&"close_overlays")
	assert_fn.call(not picker.is_open() and hud.visible, "close_overlays restores HUD when un-embedded")

	# 3. Verify all commands mutate ShowDirector / SoundEngine and emit stateChanged
	log.clear()
	assert_fn.call(bridge.dispatch_command("setPaused", [true]), "setPaused(true) command")
	assert_fn.call(director.is_paused, "Director paused")
	assert_fn.call(log.latest("stateChanged").get("payload", {}).get("paused", false) == true, "stateChanged reflects paused=true")

	assert_fn.call(bridge.dispatch_command("setPaused", [false]), "setPaused(false) command")
	assert_fn.call(not director.is_paused, "Director resumed")

	# Legacy camera migrations
	assert_fn.call(bridge.dispatch_command("setCameraMode", ["action"]), "Legacy action camera mode")
	assert_fn.call(director.active_preset.camera_mode == "auto", "action migrated to auto")

	assert_fn.call(bridge.dispatch_command("setCameraMode", ["broadcast"]), "Legacy broadcast camera mode")
	assert_fn.call(director.active_preset.camera_mode == "tv", "broadcast migrated to tv")

	assert_fn.call(bridge.dispatch_command("setCameraMode", ["spin"]), "Legacy spin camera mode")
	assert_fn.call(director.active_preset.camera_mode == "custom", "spin migrated to custom")
	assert_fn.call(director.active_preset.custom_camera.motion == "orbit", "spin sets custom_camera.motion=orbit")
	assert_fn.call(is_equal_approx(director.active_preset.custom_camera.orbit_speed, 0.45), "spin sets orbitSpeed=0.45")

	log.clear()
	assert_fn.call(bridge.dispatch_command("setCameraMode", ["orbit"]), "Legacy orbit camera mode")
	assert_fn.call(director.active_preset.camera_mode == "custom", "orbit migrated to custom")
	assert_fn.call(is_equal_approx(director.active_preset.custom_camera.orbit_speed, 0.0), "orbit sets orbitSpeed=0.0")
	assert_fn.call(log.find_all("stateChanged").size() == 1, "orbit->custom while already custom still emits stateChanged")

	# setCustomCamera clamping + partial preservation
	log.clear()
	assert_fn.call(
		bridge.dispatch_command("setCustomCamera", ['{"anchor":"lead-car","side":99.0,"height":0.5,"fov":100.0}']),
		"setCustomCamera valid JSON"
	)
	assert_fn.call(director.active_preset.custom_camera.anchor == "lead-car", "setCustomCamera updates anchor")
	assert_fn.call(is_equal_approx(director.active_preset.custom_camera.side, 18.0), "setCustomCamera clamps side to 18.0")
	assert_fn.call(is_equal_approx(director.active_preset.custom_camera.height, 1.5), "setCustomCamera clamps height to 1.5")
	assert_fn.call(is_equal_approx(director.active_preset.custom_camera.fov, 78.0), "setCustomCamera clamps fov to 78.0")
	assert_fn.call(log.find_all("stateChanged").size() == 1, "setCustomCamera emits stateChanged")

	# setLightingMode, setSirenMode, pulseSiren, setSimSpeed, setMuted
	assert_fn.call(bridge.dispatch_command("setLightingMode", ["night"]), "setLightingMode(night)")
	assert_fn.call(director.active_preset.lighting_mode == "night", "Lighting updated to night")

	assert_fn.call(bridge.dispatch_command("setSirenMode", ["continuous", false]), "setSirenMode(continuous, false)")
	assert_fn.call(director.active_preset.siren_mode == "continuous", "Siren mode updated to continuous")
	assert_fn.call(director.active_preset.emergency_lights_enabled == false, "Emergency lights disabled")

	assert_fn.call(bridge.dispatch_command("setSirenMode", ["smart"]), "setSirenMode(smart) omits lightsEnabled")
	assert_fn.call(director.active_preset.siren_mode == "smart", "Siren mode updated to smart")
	assert_fn.call(director.active_preset.emergency_lights_enabled == false, "Omitted lightsEnabled preserves false")

	assert_fn.call(bridge.dispatch_command("pulseSiren", []), "pulseSiren")
	assert_fn.call(director.is_siren_pulse_active(), "Siren pulse activated")

	assert_fn.call(bridge.dispatch_command("setSimSpeed", [3.0]), "setSimSpeed(3.0) clamped")
	assert_fn.call(is_equal_approx(director.active_preset.sim_speed, 1.4), "active_preset.sim_speed clamped to 1.4")
	assert_fn.call(is_equal_approx(director.active_preset.physics.sim_speed, 1.4), "physics.sim_speed clamped to 1.4")

	assert_fn.call(bridge.dispatch_command("setMuted", [true]), "setMuted(true)")
	var muted_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(muted_state.get("muted", false) == true, "stateChanged reports muted=true")

	assert_fn.call(bridge.dispatch_command("setSoundPack", ["real-cars"]), "setSoundPack(real-cars)")
	assert_fn.call(director.active_preset.sound_pack == "real-cars", "soundPack updated to real-cars")
	var sound_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(sound_state.get("soundPack", "") == "real-cars", "stateChanged reports soundPack=real-cars")

	assert_fn.call(bridge.dispatch_command("setQualityMode", ["tv-low"]), "setQualityMode(tv-low)")
	assert_fn.call(director.quality_mode == "tv-low", "quality_mode updated to tv-low")
	var scaler := main.call(&"get_perf_scaler") as TvPerfScaler
	assert_fn.call(scaler != null and scaler.get_quality_mode() == "tv-low", "TvPerfScaler updated to tv-low")
	var qual_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(qual_state.get("qualityMode", "") == "tv-low", "stateChanged reports qualityMode=tv-low")

	# loadPreset + invalid loadPreset resilience + nextShow + shuffleTrack
	var load_json := '{"app":"playhouse-show","version":1,"preset":{"id":"studio-test","name":"Studio Show","carCount":5,"lightingMode":"sunset","cameraMode":"flyby"}}'
	assert_fn.call(bridge.dispatch_command("loadPreset", [load_json]), "loadPreset valid envelope")
	assert_fn.call(director.active_preset.id == "studio-test", "loadPreset updated active_preset.id")
	assert_fn.call(director.active_preset.camera_mode == "flyby", "loadPreset updated camera_mode")

	assert_fn.call(not bridge.dispatch_command("loadPreset", ["{corrupt-json"]), "Malformed loadPreset ignored")
	assert_fn.call(director.active_preset.id == "studio-test", "Malformed loadPreset did not alter active preset")

	var prev_seed: int = director.current_seed
	assert_fn.call(bridge.dispatch_command("shuffleTrack", []), "shuffleTrack")
	assert_fn.call(director.current_seed != prev_seed or director.round_index >= 1, "shuffleTrack rebuilt round")

	assert_fn.call(bridge.dispatch_command("nextShow", []), "nextShow")
	assert_fn.call(director.active_preset.id != "studio-test", "nextShow switched preset")

	# setSceneCombo atomic live update + single rebuild + stateChanged emission
	log.clear()
	var combo_rebuilds := [0]
	var on_combo_rebuild := func(_c: Variant, _p: Variant) -> void:
		combo_rebuilds[0] = int(combo_rebuilds[0]) + 1
	director.course_built.connect(on_combo_rebuild)
	assert_fn.call(
		bridge.dispatch_command("setSceneCombo", ['{"locationId":"over-sea","raceTypeId":"show","finishTypeId":"endless","ruleConfig":{"staggeredSolo":true}}']),
		"setSceneCombo valid JSON"
	)
	director.course_built.disconnect(on_combo_rebuild)
	assert_fn.call(director.active_preset.race_type_id == "show", "setSceneCombo updated race_type_id to show")
	assert_fn.call(director.active_preset.start_mode == "show", "setSceneCombo synced start_mode to show")
	assert_fn.call(director.active_preset.finish_type_id == "endless", "setSceneCombo updated finish_type_id to endless")
	assert_fn.call(int(combo_rebuilds[0]) == 1, "setSceneCombo triggered single round rebuild")
	var combo_state: Dictionary = log.latest("stateChanged").get("payload", {})
	assert_fn.call(combo_state.get("locationId", "") == "over-sea", "stateChanged reports locationId=over-sea")
	assert_fn.call(combo_state.get("raceTypeId", "") == "show", "stateChanged reports raceTypeId=show")
	assert_fn.call(combo_state.get("finishTypeId", "") == "endless", "stateChanged reports finishTypeId=endless")
	assert_fn.call(combo_state.get("activeFinishBinding", "") == "none", "stateChanged reports activeFinishBinding=none")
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
		bridge.dispatch_command("setPhysicsConfig", ['{"gravity":14.5,"transparentTrack":false,"visualTrackColor":"#336699"}']),
		"setPhysicsConfig valid JSON"
	)
	assert_fn.call(is_equal_approx(director.active_preset.physics.gravity, 14.5), "setPhysicsConfig updates gravity live")
	assert_fn.call(director.active_preset.physics.transparent_track == false, "setPhysicsConfig updates transparent_track live")
	assert_fn.call(director.active_preset.physics.visual_track_color == "#336699", "setPhysicsConfig updates visual_track_color live")
	assert_fn.call(director.round_index == before_round_idx and director.current_seed == before_course_seed, "setPhysicsConfig does not restart the race")
	assert_fn.call(not bridge.dispatch_command("setPhysicsConfig", ["{bad"]), "Malformed setPhysicsConfig ignored")

	assert_fn.call(bridge.dispatch_command("setAutoVariety", [true]), "setAutoVariety(true) accepted")
	assert_fn.call(director.active_preset.auto_variety == true, "auto_variety enabled")
	assert_fn.call(bridge.dispatch_command("setAutoVariety", [false]), "setAutoVariety(false) accepted")
	assert_fn.call(director.active_preset.auto_variety == false, "auto_variety disabled")
	assert_fn.call(not bridge.dispatch_command("setAutoVariety", ["yes"]), "Non-bool setAutoVariety ignored")

	var custom_car_json := '{"name":"Garage Rocket","chassis":"monster-truck","paintHex":"#12AB34","accentHex":"#FFFFFF","livery":"rally-stripes","wheels":"gold-mesh","windowTintHex":"#7C4A0B","weightBias":0.85,"gripBias":0.2,"downforceBias":0.9,"lightbar":"police-rb","sirenKind":"police"}'
	assert_fn.call(not bridge.dispatch_command("enterGarage", ["{bad"]), "Malformed enterGarage ignored")
	assert_fn.call(bridge.dispatch_command("enterGarage", [custom_car_json, '{"lightingMode":"night","cameraPreset":"side","autoSpin":false}']), "enterGarage valid JSON")
	assert_fn.call(director.in_garage, "ShowDirector enters garage mode")
	assert_fn.call(director.racers.is_empty() and director.course == null, "enterGarage abandons active race")
	var g_racer := director.get_garage_racer()
	assert_fn.call(g_racer != null and g_racer.name == "Garage Rocket" and g_racer.customization.chassis == "monster-truck", "Garage showcase racer initialized")
	assert_fn.call(bridge.dispatch_command("updateGarageCar", ['{"name":"Garage Night","chassis":"police-cruiser","paintHex":"#112233","accentHex":"#FFFFFF","livery":"police","lightbar":"police-rb","sirenKind":"police"}']), "updateGarageCar valid JSON")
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
