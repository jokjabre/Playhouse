class_name WebBridge extends RefCounted
## Godot 4.4 Web/WASM JavaScriptBridge adapter matching contracts/web-bridge.md.
## Registers window.PlayhouseGodot command methods and emits JSON events via
## window.onPlayhouseGodotEvent(type, payloadJson).
## Guarded behind OS.has_feature("web") so Android TV and headless tests are 100% safe.

const CONTRACT_VERSION: String = "1.0.0"
const SIM_SPEED_MIN: float = 0.35
const SIM_SPEED_MAX: float = 1.4

const LEGACY_CAMERA_MIGRATION: Dictionary = {
	"action": {"mode": "auto"},
	"broadcast": {"mode": "tv"},
	"spin": {"mode": "custom", "motion": "orbit", "orbitSpeed": 0.45},
	"orbit": {"mode": "custom", "motion": "orbit", "orbitSpeed": 0.0},
}

signal load_preset_requested(preset_dict: Dictionary)
signal set_scene_combo_requested(combo_dict: Dictionary)
signal set_paused_requested(paused: bool)
signal next_show_requested()
signal shuffle_track_requested()
signal set_camera_mode_requested(mode: String)
signal set_custom_camera_requested(rig_json: String)
signal set_lighting_mode_requested(mode: String)
signal set_siren_mode_requested(mode: String, lights_enabled: Variant)
signal pulse_siren_requested()
signal set_sim_speed_requested(speed: float)
signal set_muted_requested(muted: bool)
signal set_sound_pack_requested(pack_id: String)
signal load_wav_clip_requested(pack_id: String, clip_key: String, wav_bytes: PackedByteArray)
signal set_quality_mode_requested(quality: String)
signal set_diagnostic_scale_requested(scale_override: float)
signal set_embedded_mode_requested(embedded: bool)
signal set_drive_mode_requested(mode: String)
signal set_drive_input_requested(steer: float, throttle: float, brake: bool, air_pitch: float)
signal set_physics_config_requested(physics_dict: Dictionary)
signal set_auto_variety_requested(enabled: bool)
signal enter_garage_requested(car_dict: Dictionary, view_dict: Dictionary)
signal update_garage_car_requested(car_dict: Dictionary)
signal set_garage_view_requested(view_dict: Dictionary)
signal pulse_garage_siren_requested(siren_kind: String)
signal exit_garage_requested()
signal nudge_pack_requested(kind: String)
signal set_camera_pointer_requested(orbit_angle: float, zoom_offset: float)

var _command_handlers: Dictionary[String, Callable] = {}
## Retain all JavaScriptBridge.create_callback() handles so Godot never GCs them.
var _js_callbacks: Array = []
var _window: Variant = null
var _js_api: Variant = null
var _mock_event_sink: Callable = Callable()
var _installed: bool = false


func _init() -> void:
	_setup_command_handlers()


func install() -> void:
	if _installed:
		return
	_installed = true
	if not OS.has_feature("web"):
		return

	_window = JavaScriptBridge.get_interface("window")
	if _window == null:
		return

	# Install safe emitter helper once so emit_event() never needs per-frame eval()
	# and never throws if React hasn't registered window.onPlayhouseGodotEvent yet.
	JavaScriptBridge.eval(
		"window.__playhouseEmit = function(t, p){ if (typeof window.onPlayhouseGodotEvent === 'function') window.onPlayhouseGodotEvent(t, p); };",
		true
	)

	_js_api = JavaScriptBridge.create_object("Object")
	if _js_api == null:
		return

	_js_callbacks.clear()
	for cmd_name in _command_handlers.keys():
		var cb: JavaScriptObject = JavaScriptBridge.create_callback(
			Callable(self, &"_on_js_command").bind(cmd_name)
		)
		_js_callbacks.append(cb)
		_js_api[cmd_name] = cb

	_window.PlayhouseGodot = _js_api


func is_installed() -> bool:
	return _installed


func is_web_runtime() -> bool:
	return OS.has_feature("web")


func set_mock_event_sink(cb: Callable) -> void:
	_mock_event_sink = cb


func clear_mock_event_sink() -> void:
	_mock_event_sink = Callable()


func has_mock_event_sink() -> bool:
	return _mock_event_sink.is_valid()


func is_emit_active() -> bool:
	return OS.has_feature("web") or _mock_event_sink.is_valid()


func emit_event(event_type: String, payload: Dictionary) -> void:
	if not is_emit_active():
		return
	var payload_json: String = JSON.stringify(payload)
	if _mock_event_sink.is_valid():
		_mock_event_sink.call(event_type, payload_json)
	if OS.has_feature("web") and _window != null:
		_window.__playhouseEmit(event_type, payload_json)


func dispatch_command(command_name: String, args: Array = []) -> bool:
	var handler: Callable = _command_handlers.get(command_name, Callable())
	if not handler.is_valid():
		return false
	return bool(handler.call(args))


static func parse_preset_dict_json(preset_json: String) -> Dictionary:
	var trimmed := preset_json.strip_edges()
	if trimmed.is_empty():
		return {}

	var json := JSON.new()
	if json.parse(trimmed) != OK:
		return {}

	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {}

	var root := parsed as Dictionary
	if root.has("preset"):
		var wrapped: Variant = root["preset"]
		if wrapped is Dictionary:
			return wrapped as Dictionary
		return {}
	return root


static func sanitize_custom_camera_json(
	rig_json: String,
	base: PresetTypes.CustomCameraRigData = null
) -> PresetTypes.CustomCameraRigData:
	var trimmed := rig_json.strip_edges()
	if trimmed.is_empty():
		return null

	var json := JSON.new()
	if json.parse(trimmed) != OK:
		return null

	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return null

	return PresetLoader._sanitize_custom_camera(parsed as Dictionary, base)


static func resolve_camera_mode_migration(raw_mode: String) -> Dictionary:
	var clean := raw_mode.strip_edges()
	if clean.is_empty():
		return {}
	if LEGACY_CAMERA_MIGRATION.has(clean):
		return (LEGACY_CAMERA_MIGRATION[clean] as Dictionary).duplicate()
	if clean in DomainTypes.CAMERA_MODES:
		return {"mode": clean}
	return {}


static func parse_scene_combo_json(combo_json: String) -> Dictionary:
	var trimmed := combo_json.strip_edges()
	if trimmed.is_empty():
		return {}

	var json := JSON.new()
	if json.parse(trimmed) != OK:
		return {}

	if not (json.data is Dictionary):
		return {}

	var d := json.data as Dictionary
	var has_combo_key := (
		d.has("locationId") or d.has("location_id")
		or d.has("raceTypeId") or d.has("race_type_id")
		or d.has("finishTypeId") or d.has("finish_type_id")
		or d.has("ruleConfig") or d.has("rule_config")
		or d.has("finishConfig") or d.has("finish_config")
	)
	return d if has_combo_key else {}


func _setup_command_handlers() -> void:
	_command_handlers = {
		"loadPreset": Callable(self, &"_cmd_load_preset"),
		"setSceneCombo": Callable(self, &"_cmd_set_scene_combo"),
		"setPaused": Callable(self, &"_cmd_set_paused"),
		"nextShow": Callable(self, &"_cmd_next_show"),
		"shuffleTrack": Callable(self, &"_cmd_shuffle_track"),
		"setCameraMode": Callable(self, &"_cmd_set_camera_mode"),
		"setCustomCamera": Callable(self, &"_cmd_set_custom_camera"),
		"setLightingMode": Callable(self, &"_cmd_set_lighting_mode"),
		"setSirenMode": Callable(self, &"_cmd_set_siren_mode"),
		"pulseSiren": Callable(self, &"_cmd_pulse_siren"),
		"setSimSpeed": Callable(self, &"_cmd_set_sim_speed"),
		"setMuted": Callable(self, &"_cmd_set_muted"),
		"setSoundPack": Callable(self, &"_cmd_set_sound_pack"),
		"loadWavClip": Callable(self, &"_cmd_load_wav_clip"),
		"setQualityMode": Callable(self, &"_cmd_set_quality_mode"),
		"setDiagnosticScale": Callable(self, &"_cmd_set_diagnostic_scale"),
		"setEmbeddedMode": Callable(self, &"_cmd_set_embedded_mode"),
		"setDriveMode": Callable(self, &"_cmd_set_drive_mode"),
		"setDriveInput": Callable(self, &"_cmd_set_drive_input"),
		"setPhysicsConfig": Callable(self, &"_cmd_set_physics_config"),
		"setAutoVariety": Callable(self, &"_cmd_set_auto_variety"),
		"enterGarage": Callable(self, &"_cmd_enter_garage"),
		"updateGarageCar": Callable(self, &"_cmd_update_garage_car"),
		"setGarageView": Callable(self, &"_cmd_set_garage_view"),
		"pulseGarageSiren": Callable(self, &"_cmd_pulse_garage_siren"),
		"exitGarage": Callable(self, &"_cmd_exit_garage"),
		"nudgePack": Callable(self, &"_cmd_nudge_pack"),
		"setCameraPointer": Callable(self, &"_cmd_set_camera_pointer"),
	}


func _on_js_command(args: Array, command_name: String) -> void:
	dispatch_command(command_name, args)


func _cmd_load_preset(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var preset_dict: Dictionary = parse_preset_dict_json(args[0] as String)
	if preset_dict.is_empty():
		return false
	load_preset_requested.emit(preset_dict)
	return true


func _cmd_set_scene_combo(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var combo_dict: Dictionary = parse_scene_combo_json(args[0] as String)
	if combo_dict.is_empty():
		return false
	set_scene_combo_requested.emit(combo_dict)
	return true


func _cmd_set_paused(args: Array) -> bool:
	if args.is_empty() or not (args[0] is bool):
		return false
	set_paused_requested.emit(bool(args[0]))
	return true


func _cmd_next_show(_args: Array) -> bool:
	next_show_requested.emit()
	return true


func _cmd_shuffle_track(_args: Array) -> bool:
	shuffle_track_requested.emit()
	return true


func _cmd_set_camera_mode(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var mode: String = (args[0] as String).strip_edges()
	if resolve_camera_mode_migration(mode).is_empty():
		return false
	set_camera_mode_requested.emit(mode)
	return true


func _cmd_set_custom_camera(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var rig_json: String = args[0] as String
	if sanitize_custom_camera_json(rig_json, null) == null:
		return false
	set_custom_camera_requested.emit(rig_json)
	return true


func _cmd_set_lighting_mode(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var mode: String = (args[0] as String).strip_edges()
	if not (mode in DomainTypes.LIGHTING_MODES):
		return false
	set_lighting_mode_requested.emit(mode)
	return true


func _cmd_set_siren_mode(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var mode: String = (args[0] as String).strip_edges()
	if not (mode in DomainTypes.SIREN_MODES):
		return false
	var lights_enabled: Variant = null
	if args.size() >= 2 and args[1] is bool:
		lights_enabled = bool(args[1])
	set_siren_mode_requested.emit(mode, lights_enabled)
	return true


func _cmd_pulse_siren(_args: Array) -> bool:
	pulse_siren_requested.emit()
	return true


func _cmd_set_sim_speed(args: Array) -> bool:
	if args.is_empty():
		return false
	var raw: Variant = args[0]
	if not (raw is float or raw is int):
		return false
	var speed: float = float(raw)
	if not is_finite(speed):
		return false
	set_sim_speed_requested.emit(clampf(speed, SIM_SPEED_MIN, SIM_SPEED_MAX))
	return true


func _cmd_set_muted(args: Array) -> bool:
	if args.is_empty() or not (args[0] is bool):
		return false
	set_muted_requested.emit(bool(args[0]))
	return true


func _cmd_set_sound_pack(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var pack_id: String = (args[0] as String).strip_edges()
	if not (pack_id in DomainTypes.SOUND_PACK_IDS):
		return false
	set_sound_pack_requested.emit(pack_id)
	return true


func _cmd_load_wav_clip(args: Array) -> bool:
	if args.size() < 3:
		return false
	if not (args[0] is String) or not (args[1] is String) or not (args[2] is String):
		return false
	var pack_id: String = (args[0] as String).strip_edges()
	if not (pack_id in DomainTypes.SOUND_PACK_IDS):
		return false
	var clip_key: String = (args[1] as String).strip_edges()
	if not SoundPackRegistry.ALL_CLIP_KEYS.has(clip_key):
		return false
	var raw_b64: String = (args[2] as String).strip_edges()
	if raw_b64.is_empty():
		return false
	var wav_bytes: PackedByteArray = Marshalls.base64_to_raw(raw_b64)
	if wav_bytes.is_empty():
		return false
	load_wav_clip_requested.emit(pack_id, clip_key, wav_bytes)
	return true


func _cmd_set_quality_mode(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var normalized: String = TvPerfScaler.normalize_quality_mode(args[0] as String)
	if normalized.is_empty():
		return false
	set_quality_mode_requested.emit(normalized)
	return true


func _cmd_set_diagnostic_scale(args: Array) -> bool:
	if args.is_empty():
		return false
	var raw: Variant = args[0]
	if not (raw is float or raw is int):
		return false
	var scale_val: float = float(raw)
	if not is_finite(scale_val):
		return false
	var clamped: float = clampf(scale_val, TvPerfScaler.MIN_DIAGNOSTIC_SCALE, 2.0) if scale_val > 0.0 else 0.0
	set_diagnostic_scale_requested.emit(clamped)
	return true


func _cmd_set_embedded_mode(args: Array) -> bool:
	if args.is_empty() or not (args[0] is bool):
		return false
	set_embedded_mode_requested.emit(bool(args[0]))
	return true


func _cmd_set_drive_mode(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var mode: String = (args[0] as String).strip_edges().to_lower()
	if not (mode in DomainTypes.DRIVE_MODES):
		return false
	set_drive_mode_requested.emit(mode)
	return true


func _cmd_set_drive_input(args: Array) -> bool:
	if args.is_empty():
		return false
	var raw_steer: Variant = args[0]
	if not (raw_steer is float or raw_steer is int):
		return false
	var steer: float = float(raw_steer)
	if not is_finite(steer):
		return false

	var throttle: float = 0.0
	if args.size() >= 2 and (args[1] is float or args[1] is int):
		var t_val: float = float(args[1])
		if is_finite(t_val):
			throttle = clampf(t_val, 0.0, 1.0)

	var brake: bool = false
	if args.size() >= 3 and args[2] is bool:
		brake = bool(args[2])

	var air_pitch: float = 0.0
	if args.size() >= 4 and (args[3] is float or args[3] is int):
		var ap_val: float = float(args[3])
		if is_finite(ap_val):
			air_pitch = clampf(ap_val, -1.0, 1.0)

	set_drive_input_requested.emit(clampf(steer, -1.0, 1.0), throttle, brake, air_pitch)
	return true


func _cmd_set_physics_config(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var raw_json := (args[0] as String).strip_edges()
	if raw_json.is_empty():
		return false
	var json := JSON.new()
	if json.parse(raw_json) != OK:
		return false
	if not (json.data is Dictionary):
		return false
	var phys_dict := json.data as Dictionary
	if phys_dict.is_empty():
		return false
	set_physics_config_requested.emit(phys_dict)
	return true


func _cmd_set_auto_variety(args: Array) -> bool:
	if args.is_empty() or not (args[0] is bool):
		return false
	set_auto_variety_requested.emit(bool(args[0]))
	return true


func _parse_json_dict(raw_arg: Variant) -> Variant:
	if not (raw_arg is String):
		return null
	var raw_json := (raw_arg as String).strip_edges()
	if raw_json.is_empty():
		return null
	var json := JSON.new()
	if json.parse(raw_json) != OK:
		return null
	if not (json.data is Dictionary):
		return null
	return json.data as Dictionary


func _cmd_enter_garage(args: Array) -> bool:
	if args.is_empty():
		return false
	var car_dict: Variant = _parse_json_dict(args[0])
	if car_dict == null:
		return false
	var view_dict: Dictionary = {}
	if args.size() >= 2 and args[1] != null:
		var parsed_view: Variant = _parse_json_dict(args[1])
		if parsed_view != null:
			view_dict = parsed_view as Dictionary
	enter_garage_requested.emit(car_dict as Dictionary, view_dict)
	return true


func _cmd_update_garage_car(args: Array) -> bool:
	if args.is_empty():
		return false
	var car_dict: Variant = _parse_json_dict(args[0])
	if car_dict == null:
		return false
	update_garage_car_requested.emit(car_dict as Dictionary)
	return true


func _cmd_set_garage_view(args: Array) -> bool:
	if args.is_empty():
		return false
	var view_dict: Variant = _parse_json_dict(args[0])
	if view_dict == null:
		return false
	set_garage_view_requested.emit(view_dict as Dictionary)
	return true


func _cmd_pulse_garage_siren(args: Array) -> bool:
	var kind := ""
	if not args.is_empty() and args[0] is String:
		kind = (args[0] as String).strip_edges()
	pulse_garage_siren_requested.emit(kind)
	return true


func _cmd_exit_garage(_args: Array) -> bool:
	exit_garage_requested.emit()
	return true


func _cmd_nudge_pack(args: Array) -> bool:
	if args.is_empty() or not (args[0] is String):
		return false
	var kind := (args[0] as String).strip_edges().to_lower()
	if kind != "drop" and kind != "rail-kick" and kind != "speed-pulse":
		return false
	nudge_pack_requested.emit(kind)
	return true


func _cmd_set_camera_pointer(args: Array) -> bool:
	if args.size() < 2:
		return false
	var raw_orbit: Variant = args[0]
	var raw_zoom: Variant = args[1]
	if not (raw_orbit is float or raw_orbit is int) or not (raw_zoom is float or raw_zoom is int):
		return false
	var orbit: float = float(raw_orbit)
	var zoom: float = float(raw_zoom)
	if not is_finite(orbit) or not is_finite(zoom):
		return false
	set_camera_pointer_requested.emit(orbit, zoom)
	return true
