class_name WebBridgeController extends RefCounted
## Connects WebBridge signals to ShowDirector/SoundEngine/main host callbacks
## and emits pre-allocated ready, stateChanged, roundFinished, and diagnostics events.

const DIAGNOSTICS_INTERVAL_SEC: float = 0.5
const HUD_TELEMETRY_INTERVAL_SEC: float = 0.25

var _web_bridge: WebBridge = WebBridge.new()
var _host: Node = null
var _director: ShowDirector = null
var _sound_engine: SoundEngine = null
var _set_embedded_fn: Callable = Callable()
var _is_embedded_fn: Callable = Callable()

var _bridge_ready_emitted: bool = false
var _state_emit_epoch: int = 0
var _diagnostics_timer: float = 0.0
var _hud_telemetry_timer: float = 0.0
var _signals_connected: bool = false

## Pre-allocated web bridge payloads (zero per-frame heap allocations in _process).
var _ready_payload: Dictionary = {
	"version": WebBridge.CONTRACT_VERSION,
	"embedded": false,
	"renderer": "mobile",
	"activePresetId": "",
	"activePresetName": "",
}
var _state_payload: Dictionary = {
	"activePresetId": "",
	"activePresetName": "",
	"locationId": SceneCatalogLoader.DEFAULT_LOCATION_ID,
	"raceTypeId": SceneCatalogLoader.DEFAULT_RACE_TYPE_ID,
	"finishTypeId": SceneCatalogLoader.DEFAULT_FINISH_TYPE_ID,
	"activeFinishBinding": SceneCatalogLoader.BINDING_NATIVE,
	"paused": false,
	"cameraMode": "tv",
	"lightingMode": "day",
	"sirenMode": "smart",
	"emergencyLightsEnabled": true,
	"simSpeed": 0.78,
	"muted": false,
	"soundPack": "plastic-toy",
	"qualityMode": "auto",
	"driveMode": DomainTypes.DEFAULT_DRIVE_MODE,
	"embedded": false,
	"inGarage": false,
}
var _diagnostics_payload: Dictionary = {
	"fps": 0.0,
	"drawCalls": 0,
	"triangles": 0,
	"canvasWidth": 0,
	"canvasHeight": 0,
}
var _hud_group_status: Dictionary = {}
var _hud_telemetry_payload: Dictionary = {
	"hud": [],
	"eventId": "",
	"lapCurrent": 1,
	"lapTotal": 0,
	"countdownSec": 0.0,
	"leaderScore": 0.0,
	"aliveCount": 0,
	"totalCount": 0,
	"groupStatus": _hud_group_status,
}


func get_bridge() -> WebBridge:
	return _web_bridge


func is_ready_emitted() -> bool:
	return _bridge_ready_emitted


func setup_signals() -> void:
	if _signals_connected:
		return
	_signals_connected = true
	_web_bridge.load_preset_requested.connect(_on_load_preset)
	_web_bridge.set_scene_combo_requested.connect(_on_set_scene_combo)
	_web_bridge.set_paused_requested.connect(_on_set_paused)
	_web_bridge.next_show_requested.connect(_on_next_show)
	_web_bridge.shuffle_track_requested.connect(_on_shuffle_track)
	_web_bridge.set_camera_mode_requested.connect(_on_set_camera_mode)
	_web_bridge.set_custom_camera_requested.connect(_on_set_custom_camera)
	_web_bridge.set_lighting_mode_requested.connect(_on_set_lighting_mode)
	_web_bridge.set_siren_mode_requested.connect(_on_set_siren_mode)
	_web_bridge.pulse_siren_requested.connect(_on_pulse_siren)
	_web_bridge.set_sim_speed_requested.connect(_on_set_sim_speed)
	_web_bridge.set_muted_requested.connect(_on_set_muted)
	_web_bridge.set_sound_pack_requested.connect(_on_set_sound_pack)
	_web_bridge.load_wav_clip_requested.connect(_on_load_wav_clip)
	_web_bridge.set_quality_mode_requested.connect(_on_set_quality_mode)
	_web_bridge.set_diagnostic_scale_requested.connect(_on_set_diagnostic_scale)
	_web_bridge.set_embedded_mode_requested.connect(_on_set_embedded_mode)
	_web_bridge.set_drive_mode_requested.connect(_on_set_drive_mode)
	_web_bridge.set_drive_input_requested.connect(_on_set_drive_input)
	_web_bridge.set_physics_config_requested.connect(_on_set_physics_config)
	_web_bridge.set_auto_variety_requested.connect(_on_set_auto_variety)
	_web_bridge.enter_garage_requested.connect(_on_enter_garage)
	_web_bridge.update_garage_car_requested.connect(_on_update_garage_car)
	_web_bridge.set_garage_view_requested.connect(_on_set_garage_view)
	_web_bridge.pulse_garage_siren_requested.connect(_on_pulse_garage_siren)
	_web_bridge.exit_garage_requested.connect(_on_exit_garage)
	_web_bridge.nudge_pack_requested.connect(_on_nudge_pack)
	_web_bridge.set_camera_pointer_requested.connect(_on_set_camera_pointer)


func bind_runtime(
	host: Node,
	director: ShowDirector,
	sound_engine: SoundEngine,
	set_embedded_fn: Callable,
	is_embedded_fn: Callable
) -> void:
	_host = host
	_director = director
	_sound_engine = sound_engine
	_set_embedded_fn = set_embedded_fn
	_is_embedded_fn = is_embedded_fn


func install_and_emit_initial() -> void:
	_web_bridge.install()
	_bridge_ready_emitted = true
	emit_ready()
	emit_state_changed()


func emit_round_finished(snapshot: SimTypes.RaceSnapshotData) -> void:
	if _web_bridge == null or snapshot == null or not _web_bridge.is_emit_active():
		return
	_web_bridge.emit_event("roundFinished", snapshot.to_dict())


func emit_ready() -> void:
	if _web_bridge == null or not _web_bridge.is_emit_active():
		return
	var preset := _director.active_preset if _director != null else null
	_ready_payload["version"] = WebBridge.CONTRACT_VERSION
	_ready_payload["embedded"] = _is_embedded()
	_ready_payload["renderer"] = _get_active_renderer_name()
	_ready_payload["activePresetId"] = preset.id if preset != null else ""
	_ready_payload["activePresetName"] = preset.name if preset != null else ""
	_web_bridge.emit_event("ready", _ready_payload)


func emit_state_changed() -> void:
	if not _bridge_ready_emitted or _web_bridge == null or _director == null:
		return
	_state_emit_epoch += 1
	if not _web_bridge.is_emit_active():
		return
	var preset := _director.active_preset
	_state_payload["activePresetId"] = preset.id if preset != null else ""
	_state_payload["activePresetName"] = preset.name if preset != null else ""
	_state_payload["locationId"] = preset.location_id if preset != null else SceneCatalogLoader.DEFAULT_LOCATION_ID
	_state_payload["raceTypeId"] = preset.race_type_id if preset != null else SceneCatalogLoader.DEFAULT_RACE_TYPE_ID
	_state_payload["finishTypeId"] = preset.finish_type_id if preset != null else SceneCatalogLoader.DEFAULT_FINISH_TYPE_ID
	_state_payload["activeFinishBinding"] = _director.get_active_finish_binding()
	_state_payload["paused"] = _director.is_paused
	_state_payload["cameraMode"] = preset.camera_mode if preset != null else "tv"
	_state_payload["lightingMode"] = preset.lighting_mode if preset != null else "day"
	_state_payload["sirenMode"] = preset.siren_mode if preset != null else "smart"
	_state_payload["emergencyLightsEnabled"] = preset.emergency_lights_enabled if preset != null else true
	_state_payload["simSpeed"] = preset.sim_speed if preset != null else 0.78
	_state_payload["muted"] = _sound_engine.is_muted() if _sound_engine != null else false
	_state_payload["soundPack"] = preset.sound_pack if preset != null else DomainTypes.DEFAULT_SOUND_PACK_ID
	_state_payload["qualityMode"] = _director.quality_mode
	_state_payload["driveMode"] = _director.drive_mode
	_state_payload["embedded"] = _is_embedded()
	_state_payload["inGarage"] = _director.in_garage
	_web_bridge.emit_event("stateChanged", _state_payload)


func step_diagnostics(delta: float) -> void:
	if _web_bridge == null or not _web_bridge.is_emit_active():
		return
	var safe_dt: float = maxf(0.0, delta)
	_diagnostics_timer += safe_dt
	if _diagnostics_timer >= DIAGNOSTICS_INTERVAL_SEC:
		_diagnostics_timer = fmod(_diagnostics_timer, DIAGNOSTICS_INTERVAL_SEC)
		_emit_diagnostics()

	_hud_telemetry_timer += safe_dt
	if _hud_telemetry_timer >= HUD_TELEMETRY_INTERVAL_SEC:
		_hud_telemetry_timer = fmod(_hud_telemetry_timer, HUD_TELEMETRY_INTERVAL_SEC)
		emit_hud_telemetry()


func emit_hud_telemetry() -> void:
	if _web_bridge == null or _director == null or _director.in_garage or not _web_bridge.is_emit_active():
		return
	_director.populate_hud_telemetry(_hud_telemetry_payload, _hud_group_status)
	_web_bridge.emit_event("hudTelemetry", _hud_telemetry_payload)


func _is_embedded() -> bool:
	return bool(_is_embedded_fn.call()) if _is_embedded_fn.is_valid() else false


func _get_active_renderer_name() -> String:
	var method: String = RenderingServer.get_current_rendering_method()
	if not method.is_empty():
		return method
	return str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"))


func _emit_diagnostics() -> void:
	if _web_bridge == null or not _web_bridge.is_emit_active():
		return
	var canvas_w: int = 0
	var canvas_h: int = 0
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x > 0 and win_size.y > 0:
		canvas_w = win_size.x
		canvas_h = win_size.y
	elif _host != null:
		var vp := _host.get_viewport()
		if vp != null:
			var rect_size: Vector2 = vp.get_visible_rect().size
			canvas_w = int(roundf(rect_size.x))
			canvas_h = int(roundf(rect_size.y))

	_diagnostics_payload["fps"] = Engine.get_frames_per_second()
	_diagnostics_payload["drawCalls"] = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	_diagnostics_payload["triangles"] = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	_diagnostics_payload["canvasWidth"] = canvas_w
	_diagnostics_payload["canvasHeight"] = canvas_h
	_web_bridge.emit_event("diagnostics", _diagnostics_payload)


func _on_load_preset(preset_dict: Dictionary) -> void:
	if _director == null or preset_dict.is_empty():
		return
	var epoch_before: int = _state_emit_epoch
	_director.load_preset(preset_dict)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_scene_combo(combo_dict: Dictionary) -> void:
	if _director == null or combo_dict.is_empty():
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_scene_combo(combo_dict)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_paused(paused: bool) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	if paused:
		_director.pause()
	else:
		_director.resume()
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_next_show() -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.next_show()
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_shuffle_track() -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.shuffle_track()
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_camera_mode(raw_mode: String) -> void:
	if _director == null or _director.active_preset == null:
		return
	var migrated: Dictionary = WebBridge.resolve_camera_mode_migration(raw_mode)
	if migrated.is_empty():
		return
	var canonical: String = str(migrated.get("mode", ""))
	if not (canonical in DomainTypes.CAMERA_MODES):
		return
	if migrated.has("orbitSpeed"):
		if _director.active_preset.custom_camera == null:
			_director.active_preset.custom_camera = PresetTypes.CustomCameraRigData.new()
		_director.active_preset.custom_camera.motion = str(migrated.get("motion", "orbit"))
		_director.active_preset.custom_camera.orbit_speed = float(migrated["orbitSpeed"])

	var epoch_before: int = _state_emit_epoch
	_director.set_camera_mode(canonical)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_custom_camera(rig_json: String) -> void:
	if _director == null or _director.active_preset == null:
		return
	var sanitized := WebBridge.sanitize_custom_camera_json(rig_json, _director.active_preset.custom_camera)
	if sanitized == null:
		return
	_director.active_preset.custom_camera = sanitized
	emit_state_changed()


func _on_set_lighting_mode(mode: String) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_lighting_mode(mode)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_siren_mode(mode: String, lights_enabled: Variant) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_siren_mode(mode, lights_enabled)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_pulse_siren() -> void:
	if _sound_engine != null:
		_sound_engine.unlock()
	if _director != null:
		_director.pulse_siren()


func _on_set_sim_speed(speed: float) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_sim_speed(speed)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_muted(muted: bool) -> void:
	if _sound_engine != null:
		_sound_engine.set_muted(muted)
		if not muted:
			_sound_engine.unlock()
	emit_state_changed()


func _on_set_sound_pack(pack_id: String) -> void:
	if _director == null:
		return
	if _sound_engine != null:
		_sound_engine.unlock()
	var epoch_before: int = _state_emit_epoch
	_director.set_sound_pack(pack_id)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_load_wav_clip(pack_id: String, clip_key: String, wav_bytes: PackedByteArray) -> void:
	if _sound_engine == null:
		return
	_sound_engine.apply_runtime_wav_override(pack_id, clip_key, wav_bytes)


func _on_set_quality_mode(quality: String) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_quality_mode(quality)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_diagnostic_scale(scale_override: float) -> void:
	if _host != null and _host.has_method(&"_on_perf_diagnostic_scale_changed"):
		_host.call(&"_on_perf_diagnostic_scale_changed", scale_override)


func _on_set_embedded_mode(embedded: bool) -> void:
	var epoch_before: int = _state_emit_epoch
	if _set_embedded_fn.is_valid():
		_set_embedded_fn.call(embedded)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_drive_mode(mode: String) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_drive_mode(mode)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_drive_input(steer: float, throttle: float, brake: bool, air_pitch: float) -> void:
	if _director == null:
		return
	_director.set_manual_input(steer, throttle, brake, air_pitch)


func _on_set_physics_config(physics_dict: Dictionary) -> void:
	if _director == null:
		return
	_director.set_physics_config(physics_dict)


func _on_set_auto_variety(enabled: bool) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_auto_variety(enabled)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_enter_garage(car_dict: Dictionary, view_dict: Dictionary) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.enter_garage(car_dict, view_dict)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_update_garage_car(car_dict: Dictionary) -> void:
	if _director == null:
		return
	_director.update_garage_car(car_dict)


func _on_set_garage_view(view_dict: Dictionary) -> void:
	if _director == null:
		return
	_director.set_garage_view(view_dict)


func _on_pulse_garage_siren(siren_kind: String) -> void:
	if _director == null:
		return
	_director.pulse_garage_siren(siren_kind)


func _on_exit_garage() -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.exit_garage()
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_nudge_pack(kind: String) -> void:
	if _director == null:
		return
	_director.nudge_pack(kind)


func _on_set_camera_pointer(orbit_angle: float, zoom_offset: float) -> void:
	if _director == null:
		return
	_director.set_camera_pointer(orbit_angle, zoom_offset)
