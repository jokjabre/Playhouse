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
var _last_hud_telemetry_sig: String = ""
var _signals_connected: bool = false
var _diag_sim_ms_accum: float = 0.0
var _diag_vis_ms_accum: float = 0.0
var _diag_substeps_accum: int = 0
var _diag_sample_frames: int = 0

## Pre-allocated web bridge payloads (zero per-frame heap allocations in _process).
var _ready_payload: Dictionary = {
	"version": WebBridge.CONTRACT_VERSION,
	"embedded": false,
	"renderer": "mobile",
	"activeSceneId": "",
	"activeSceneName": "",
}
var _state_payload: Dictionary = {
	"activeSceneId": "",
	"activeSceneName": "",
	"stageId": SceneCatalogLoader.DEFAULT_STAGE_ID,
	"eventId": SceneCatalogLoader.DEFAULT_EVENT_ID,
	"finaleId": SceneCatalogLoader.DEFAULT_FINALE_ID,
	"activeFinaleBinding": SceneCatalogLoader.BINDING_NATIVE,
	"paused": false,
	"cameraMode": "auto",
	"lightingMode": "day",
	"sirenMode": "smart",
	"emergencyLightsEnabled": true,
	"simSpeed": SceneCatalogLoader.DEFAULT_SIM_SPEED,
	"muted": false,
	"soundPack": DomainTypes.DEFAULT_SOUND_PACK_ID,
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
	"simMs": 0.0,
	"visMs": 0.0,
	"substeps": 0,
	"gpuTier": "",
	"cpuBudget": "",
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
	_web_bridge.load_scene_requested.connect(_on_load_scene)
	_web_bridge.set_scene_combo_requested.connect(_on_set_scene_combo)
	_web_bridge.set_paused_requested.connect(_on_set_paused)
	_web_bridge.next_scene_requested.connect(_on_next_scene)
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
	_web_bridge.set_fps_cap_requested.connect(_on_set_fps_cap)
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


func build_ready_payload() -> Dictionary:
	var scene := _director.active_scene if _director != null else null
	_ready_payload["version"] = WebBridge.CONTRACT_VERSION
	_ready_payload["embedded"] = _is_embedded()
	_ready_payload["renderer"] = _get_active_renderer_name()
	_ready_payload["activeSceneId"] = scene.id if scene != null else ""
	_ready_payload["activeSceneName"] = scene.name if scene != null else ""
	return _ready_payload


func build_state_payload() -> Dictionary:
	var scene := _director.active_scene if _director != null else null
	_state_payload["activeSceneId"] = scene.id if scene != null else ""
	_state_payload["activeSceneName"] = scene.name if scene != null else ""
	_state_payload["stageId"] = scene.stage_id if scene != null else SceneCatalogLoader.DEFAULT_STAGE_ID
	_state_payload["eventId"] = scene.event_id if scene != null else SceneCatalogLoader.DEFAULT_EVENT_ID
	_state_payload["finaleId"] = scene.finale_id if scene != null else SceneCatalogLoader.DEFAULT_FINALE_ID
	_state_payload["activeFinaleBinding"] = _director.get_active_finale_binding() if _director != null else SceneCatalogLoader.BINDING_NATIVE
	_state_payload["paused"] = _director.is_paused if _director != null else false
	_state_payload["cameraMode"] = scene.camera_mode if scene != null else "auto"
	_state_payload["lightingMode"] = scene.lighting_mode if scene != null else "day"
	_state_payload["sirenMode"] = scene.siren_mode if scene != null else "smart"
	_state_payload["emergencyLightsEnabled"] = scene.emergency_lights_enabled if scene != null else true
	_state_payload["simSpeed"] = scene.sim_speed if scene != null else SceneCatalogLoader.DEFAULT_SIM_SPEED
	_state_payload["muted"] = _sound_engine.is_muted() if _sound_engine != null else false
	_state_payload["soundPack"] = scene.sound_pack if scene != null else DomainTypes.DEFAULT_SOUND_PACK_ID
	_state_payload["qualityMode"] = _director.quality_mode if _director != null else "auto"
	_state_payload["driveMode"] = _director.drive_mode if _director != null else DomainTypes.DEFAULT_DRIVE_MODE
	_state_payload["embedded"] = _is_embedded()
	_state_payload["inGarage"] = _director.in_garage if _director != null else false
	return _state_payload


func emit_ready() -> void:
	if _web_bridge == null or not _web_bridge.is_emit_active():
		return
	_web_bridge.emit_event("ready", build_ready_payload())


func emit_state_changed() -> void:
	if not _bridge_ready_emitted or _web_bridge == null or _director == null:
		return
	_state_emit_epoch += 1
	_last_hud_telemetry_sig = ""
	if not _web_bridge.is_emit_active():
		return
	_web_bridge.emit_event("stateChanged", build_state_payload())


func is_diagnostics_active() -> bool:
	return _web_bridge != null and _web_bridge.is_emit_active()


func record_frame_timing(sim_ms: float, vis_ms: float, substeps: int) -> void:
	_diag_sim_ms_accum += maxf(0.0, sim_ms)
	_diag_vis_ms_accum += maxf(0.0, vis_ms)
	_diag_substeps_accum += maxi(0, substeps)
	_diag_sample_frames += 1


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
	var sig: String = _compute_hud_telemetry_signature(_hud_telemetry_payload)
	if sig == _last_hud_telemetry_sig:
		return
	_last_hud_telemetry_sig = sig
	_web_bridge.emit_event("hudTelemetry", _hud_telemetry_payload)


static func _compute_hud_telemetry_signature(payload: Dictionary) -> String:
	var tags: Variant = payload.get("hud", [])
	var tags_str: String = ""
	if tags is Array:
		tags_str = ",".join(PackedStringArray(tags))
	elif tags is PackedStringArray:
		tags_str = ",".join(tags)
	return "%s|%s|%d|%d|%d|%d|%d|%d" % [
		str(payload.get("eventId", "")),
		tags_str,
		roundi(float(payload.get("lapCurrent", 0))),
		roundi(float(payload.get("lapTotal", 0))),
		int(ceilf(maxf(0.0, float(payload.get("countdownSec", 0.0))))),
		roundi(float(payload.get("leaderScore", 0.0))),
		int(payload.get("aliveCount", 0)),
		int(payload.get("totalCount", 0)),
	]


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

	var inv_frames: float = (1.0 / float(_diag_sample_frames)) if _diag_sample_frames > 0 else 0.0
	_diagnostics_payload["simMs"] = snappedf(_diag_sim_ms_accum * inv_frames, 0.01)
	_diagnostics_payload["visMs"] = snappedf(_diag_vis_ms_accum * inv_frames, 0.01)
	_diagnostics_payload["substeps"] = int(roundf(float(_diag_substeps_accum) * inv_frames))
	_diag_sim_ms_accum = 0.0
	_diag_vis_ms_accum = 0.0
	_diag_substeps_accum = 0
	_diag_sample_frames = 0

	var gpu_tier: String = ""
	var cpu_budget: String = ""
	if _host != null and _host.has_method(&"get_perf_scaler"):
		var scaler: TvPerfScaler = _host.call(&"get_perf_scaler") as TvPerfScaler
		if scaler != null:
			var prof: RenderQualityProfile = scaler.get_quality_profile()
			if prof != null:
				gpu_tier = prof.tier_name
				cpu_budget = prof.cpu_profile
	_diagnostics_payload["gpuTier"] = gpu_tier
	_diagnostics_payload["cpuBudget"] = cpu_budget

	_web_bridge.emit_event("diagnostics", _diagnostics_payload)


func _on_load_scene(scene_dict: Dictionary) -> void:
	if _director == null or scene_dict.is_empty():
		return
	var epoch_before: int = _state_emit_epoch
	_director.load_scene(scene_dict)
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


func _on_next_scene() -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.next_scene()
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
	if _director == null or _director.active_scene == null:
		return
	var canonical: String = raw_mode.strip_edges()
	if not (canonical in DomainTypes.CAMERA_MODES):
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_camera_mode(canonical)
	if _state_emit_epoch == epoch_before:
		emit_state_changed()


func _on_set_custom_camera(rig_json: String) -> void:
	if _director == null or _director.active_scene == null:
		return
	var sanitized := WebBridge.sanitize_custom_camera_json(rig_json, _director.active_scene.custom_camera)
	if sanitized == null:
		return
	_director.active_scene.custom_camera = sanitized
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


func _on_set_fps_cap(cap: int) -> void:
	if _host != null and _host.has_method(&"_on_perf_fps_cap_selected"):
		_host.call(&"_on_perf_fps_cap_selected", cap)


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


func _on_pulse_garage_siren(emergency_gear: String) -> void:
	if _director == null:
		return
	_director.pulse_garage_siren(emergency_gear)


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
