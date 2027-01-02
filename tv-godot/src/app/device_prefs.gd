class_name DevicePrefs extends RefCounted
## Lightweight device-local preference store persisted to Godot's user:// storage
## (Android internal app files directory — preserved across restarts and in-place
## APK updates without requiring external storage permissions).

const DEFAULT_PATH: String = "user://device_prefs.json"
const KEY_DRIVE_MODE: String = "driveMode"
const KEY_DRIVE_CAMERA_MODE: String = "driveCameraMode"
const KEY_CAMERA_MODE: String = "cameraMode"
const KEY_RESPAWN_STYLE: String = "respawnStyle"
const KEY_QUALITY_MODE: String = "qualityMode"
const KEY_FPS_CAP: String = "fpsCap"
const KEY_PIN_FPS: String = "pinFps"
const KEY_AUTO_HIDE_HUD: String = "autoHideHud"
const KEY_AUTO_VARIETY: String = "autoVariety"
const KEY_TOUCH_DRIVE_MODE: String = "touchDriveMode"
const KEY_DESIGN_STUDIO_ENABLED: String = "designStudioEnabled"
const KEY_AUDIO_MUTED: String = "audioMuted"
const KEY_LAST_SCENE_ID: String = "lastSceneId"
const KEY_STREAM_PRESET: String = "streamPreset"
const KEY_RECORDING_FORMAT: String = "recordingFormat"
const KEY_VIEWPORT_FRAMING: String = "viewportFraming"
const KEY_RECORDING_SAVE_DIR: String = "recordingSaveDir"
const KEY_MIX_RECIPE: String = "mixRecipe"
const KEY_REPLAY_PINNED: String = "replayPinned"

const VALID_QUALITY_MODES: Array[String] = ["ultra", "high", "medium", "low"]
const VALID_FPS_CAPS: Array[int] = [0, 30, 60]
const VALID_TOUCH_DRIVE_MODES: Array[String] = ["auto", "on", "off"]
const VALID_STREAM_PRESETS: Array[String] = ["1080p60", "720p60", "auto"]
const VALID_RECORDING_FORMATS: Array[String] = ["mp4", "webm"]
const VALID_VIEWPORT_FRAMINGS: Array[String] = ["fill", "16:9", "9:16"]

var file_path: String = DEFAULT_PATH
var persistence_enabled: bool = true
var _data: Dictionary = {}
var _loaded: bool = false


func _init(p_file_path: String = DEFAULT_PATH, p_persistence_enabled: bool = true) -> void:
	file_path = p_file_path.strip_edges()
	persistence_enabled = p_persistence_enabled and not file_path.is_empty()


## Creates the standard runtime store: persisted to user:// on Android TV, desktop,
## and Web WASM (IndexedDB); kept in-memory only for headless unit tests.
static func for_runtime() -> DevicePrefs:
	var can_persist: bool = DisplayServer.get_name() != "headless"
	return DevicePrefs.new(DEFAULT_PATH, can_persist)


func load_prefs() -> Dictionary:
	_loaded = true
	if not persistence_enabled or not FileAccess.file_exists(file_path):
		return _data.duplicate()
	var f := FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return _data.duplicate()
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return _data.duplicate()
	var raw: Dictionary = parsed as Dictionary
	_data.clear()
	_load_string_pref(raw, KEY_DRIVE_MODE, Callable(self, &"_sanitize_drive_mode"))
	_load_string_pref(raw, KEY_DRIVE_CAMERA_MODE, Callable(self, &"_sanitize_drive_camera_mode"))
	_load_string_pref(raw, KEY_CAMERA_MODE, Callable(self, &"_sanitize_camera_mode"))
	_load_string_pref(raw, KEY_RESPAWN_STYLE, Callable(self, &"_sanitize_respawn_style"))
	_load_string_pref(raw, KEY_QUALITY_MODE, Callable(self, &"_sanitize_quality_mode"))
	_load_string_pref(raw, KEY_TOUCH_DRIVE_MODE, Callable(self, &"_sanitize_touch_drive_mode"))
	_load_string_pref(raw, KEY_STREAM_PRESET, Callable(self, &"_sanitize_stream_preset"))
	_load_string_pref(raw, KEY_RECORDING_FORMAT, Callable(self, &"_sanitize_recording_format"))
	_load_string_pref(raw, KEY_VIEWPORT_FRAMING, Callable(self, &"_sanitize_viewport_framing"))
	_load_string_pref(raw, KEY_RECORDING_SAVE_DIR, Callable(self, &"_sanitize_recording_save_dir"))
	_load_string_pref(raw, KEY_LAST_SCENE_ID, Callable(self, &"_sanitize_scene_id"))

	if raw.has(KEY_FPS_CAP):
		var raw_cap: Variant = raw[KEY_FPS_CAP]
		if raw_cap is int or raw_cap is float:
			var f_cap: float = float(raw_cap)
			if is_finite(f_cap):
				_data[KEY_FPS_CAP] = TvPerfScaler.normalize_fps_cap(int(round(f_cap)))

	for bool_key in [KEY_PIN_FPS, KEY_AUTO_HIDE_HUD, KEY_AUTO_VARIETY, KEY_DESIGN_STUDIO_ENABLED, KEY_AUDIO_MUTED, KEY_REPLAY_PINNED]:
		if raw.has(bool_key) and raw[bool_key] is bool:
			_data[bool_key] = bool(raw[bool_key])

	if raw.has(KEY_MIX_RECIPE) and raw[KEY_MIX_RECIPE] is Dictionary:
		_data[KEY_MIX_RECIPE] = (raw[KEY_MIX_RECIPE] as Dictionary).duplicate(true)

	return _data.duplicate()


func get_drive_mode(fallback: String = "") -> String:
	if not _loaded:
		load_prefs()
	var val := _sanitize_drive_mode(str(_data.get(KEY_DRIVE_MODE, "")))
	return val if not val.is_empty() else fallback


func save_drive_mode(raw_mode: String) -> bool:
	var canonical := _sanitize_drive_mode(raw_mode)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_DRIVE_MODE] = canonical
	return _flush()


func get_drive_camera_mode(fallback: String = "") -> String:
	if not _loaded:
		load_prefs()
	var val := _sanitize_drive_camera_mode(str(_data.get(KEY_DRIVE_CAMERA_MODE, "")))
	return val if not val.is_empty() else fallback


func save_drive_camera_mode(raw_cam: String) -> bool:
	var canonical := _sanitize_drive_camera_mode(raw_cam)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_DRIVE_CAMERA_MODE] = canonical
	return _flush()


func get_camera_mode(fallback: String = "") -> String:
	if not _loaded:
		load_prefs()
	var val := _sanitize_camera_mode(str(_data.get(KEY_CAMERA_MODE, "")))
	return val if not val.is_empty() else fallback


func save_camera_mode(raw_cam: String) -> bool:
	var canonical := _sanitize_camera_mode(raw_cam)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_CAMERA_MODE] = canonical
	return _flush()


func get_respawn_style(fallback: String = "") -> String:
	if not _loaded:
		load_prefs()
	var val := _sanitize_respawn_style(str(_data.get(KEY_RESPAWN_STYLE, "")))
	return val if not val.is_empty() else fallback


func save_respawn_style(raw_style: String) -> bool:
	var canonical := _sanitize_respawn_style(raw_style)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_RESPAWN_STYLE] = canonical
	return _flush()


static func _sanitize_respawn_style(raw_style: String) -> String:
	var clean := raw_style.strip_edges().to_lower()
	return clean if clean in DomainTypes.RESPAWN_STYLES else ""


func get_quality_mode(fallback: String = "") -> String:
	if not _loaded:
		load_prefs()
	var val := _sanitize_quality_mode(str(_data.get(KEY_QUALITY_MODE, "")))
	return val if not val.is_empty() else fallback


func save_quality_mode(raw_mode: String) -> bool:
	var canonical := _sanitize_quality_mode(raw_mode)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_QUALITY_MODE] = canonical
	return _flush()


func clear_quality_mode() -> bool:
	if not _loaded:
		load_prefs()
	if not _data.has(KEY_QUALITY_MODE):
		return false
	_data.erase(KEY_QUALITY_MODE)
	return _flush()


func get_fps_cap(fallback: int = 60) -> int:
	if not _loaded:
		load_prefs()
	if not _data.has(KEY_FPS_CAP):
		return TvPerfScaler.normalize_fps_cap(fallback)
	return TvPerfScaler.normalize_fps_cap(int(_data[KEY_FPS_CAP]))


func set_fps_cap(cap: int) -> bool:
	if not _loaded:
		load_prefs()
	_data[KEY_FPS_CAP] = TvPerfScaler.normalize_fps_cap(cap)
	return _flush()


func get_pin_fps(fallback: bool = false) -> bool:
	return _get_bool_pref(KEY_PIN_FPS, fallback)


func set_pin_fps(enabled: bool) -> bool:
	return _set_bool_pref(KEY_PIN_FPS, enabled)


func get_auto_hide_hud(fallback: bool = true) -> bool:
	return _get_bool_pref(KEY_AUTO_HIDE_HUD, fallback)


func set_auto_hide_hud(enabled: bool) -> bool:
	return _set_bool_pref(KEY_AUTO_HIDE_HUD, enabled)


func get_auto_variety(fallback: bool = false) -> bool:
	return _get_bool_pref(KEY_AUTO_VARIETY, fallback)


func set_auto_variety(enabled: bool) -> bool:
	return _set_bool_pref(KEY_AUTO_VARIETY, enabled)


func get_touch_drive_mode(fallback: String = "auto") -> String:
	if not _loaded:
		load_prefs()
	var val: String = _sanitize_touch_drive_mode(str(_data.get(KEY_TOUCH_DRIVE_MODE, "")))
	if not val.is_empty():
		return val
	var fb_clean: String = _sanitize_touch_drive_mode(fallback)
	return fb_clean if not fb_clean.is_empty() else "auto"


func set_touch_drive_mode(raw_mode: String) -> bool:
	var canonical: String = _sanitize_touch_drive_mode(raw_mode)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_TOUCH_DRIVE_MODE] = canonical
	return _flush()


func get_design_studio_enabled(fallback: bool = false) -> bool:
	return _get_bool_pref(KEY_DESIGN_STUDIO_ENABLED, fallback)


func set_design_studio_enabled(enabled: bool) -> bool:
	return _set_bool_pref(KEY_DESIGN_STUDIO_ENABLED, enabled)


func get_audio_muted(fallback: bool = false) -> bool:
	return _get_bool_pref(KEY_AUDIO_MUTED, fallback)


func set_audio_muted(muted: bool) -> bool:
	return _set_bool_pref(KEY_AUDIO_MUTED, muted)


func get_last_scene_id(fallback: String = "") -> String:
	if not _loaded:
		load_prefs()
	var val: String = _sanitize_scene_id(str(_data.get(KEY_LAST_SCENE_ID, "")))
	return val if not val.is_empty() else fallback


func set_last_scene_id(scene_id: String) -> bool:
	if not _loaded:
		load_prefs()
	var clean: String = _sanitize_scene_id(scene_id)
	if clean.is_empty():
		_data.erase(KEY_LAST_SCENE_ID)
	else:
		_data[KEY_LAST_SCENE_ID] = clean
	return _flush()


func get_stream_preset(fallback: String = "1080p60") -> String:
	if not _loaded:
		load_prefs()
	var val: String = _sanitize_stream_preset(str(_data.get(KEY_STREAM_PRESET, "")))
	if not val.is_empty():
		return val
	var fb_clean: String = _sanitize_stream_preset(fallback)
	return fb_clean if not fb_clean.is_empty() else "1080p60"


func set_stream_preset(raw_preset: String) -> bool:
	var canonical: String = _sanitize_stream_preset(raw_preset)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_STREAM_PRESET] = canonical
	return _flush()


func get_recording_format(fallback: String = "mp4") -> String:
	if not _loaded:
		load_prefs()
	var val: String = _sanitize_recording_format(str(_data.get(KEY_RECORDING_FORMAT, "")))
	if not val.is_empty():
		return val
	var fb_clean: String = _sanitize_recording_format(fallback)
	return fb_clean if not fb_clean.is_empty() else "mp4"


func set_recording_format(raw_format: String) -> bool:
	var canonical: String = _sanitize_recording_format(raw_format)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_RECORDING_FORMAT] = canonical
	return _flush()


func get_viewport_framing(fallback: String = "fill") -> String:
	if not _loaded:
		load_prefs()
	var val: String = _sanitize_viewport_framing(str(_data.get(KEY_VIEWPORT_FRAMING, "")))
	if not val.is_empty():
		return val
	var fb_clean: String = _sanitize_viewport_framing(fallback)
	return fb_clean if not fb_clean.is_empty() else "fill"


func set_viewport_framing(raw_framing: String) -> bool:
	var canonical: String = _sanitize_viewport_framing(raw_framing)
	if canonical.is_empty():
		return false
	if not _loaded:
		load_prefs()
	_data[KEY_VIEWPORT_FRAMING] = canonical
	return _flush()


func get_recording_save_dir(fallback: String = "") -> String:
	if not _loaded:
		load_prefs()
	var val: String = _sanitize_recording_save_dir(str(_data.get(KEY_RECORDING_SAVE_DIR, "")))
	return val if not val.is_empty() else fallback


func set_recording_save_dir(raw_dir: String) -> bool:
	var canonical: String = _sanitize_recording_save_dir(raw_dir)
	if not _loaded:
		load_prefs()
	if canonical.is_empty():
		_data.erase(KEY_RECORDING_SAVE_DIR)
	else:
		_data[KEY_RECORDING_SAVE_DIR] = canonical
	return _flush()


func get_mix_recipe() -> Dictionary:
	if not _loaded:
		load_prefs()
	var val: Variant = _data.get(KEY_MIX_RECIPE, null)
	return (val as Dictionary).duplicate(true) if val is Dictionary else {}


func save_mix_recipe(recipe_dict: Dictionary) -> bool:
	if not _loaded:
		load_prefs()
	if recipe_dict.is_empty():
		_data.erase(KEY_MIX_RECIPE)
	else:
		_data[KEY_MIX_RECIPE] = recipe_dict.duplicate(true)
	return _flush()


func clear_mix_recipe() -> bool:
	if not _loaded:
		load_prefs()
	if not _data.has(KEY_MIX_RECIPE):
		return false
	_data.erase(KEY_MIX_RECIPE)
	return _flush()


func get_replay_pinned(fallback: bool = false) -> bool:
	return _get_bool_pref(KEY_REPLAY_PINNED, fallback)


func set_replay_pinned(pinned: bool) -> bool:
	return _set_bool_pref(KEY_REPLAY_PINNED, pinned)


func clear() -> void:
	_data.clear()
	_loaded = false
	if persistence_enabled and FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))


func _load_string_pref(raw: Dictionary, key: String, sanitizer: Callable) -> void:
	if not raw.has(key) or not (raw[key] is String):
		return
	var cleaned: String = str(sanitizer.call(str(raw[key])))
	if not cleaned.is_empty():
		_data[key] = cleaned


func _get_bool_pref(key: String, fallback: bool) -> bool:
	if not _loaded:
		load_prefs()
	if _data.has(key) and _data[key] is bool:
		return bool(_data[key])
	return fallback


func _set_bool_pref(key: String, value: bool) -> bool:
	if not _loaded:
		load_prefs()
	_data[key] = value
	return _flush()


func _flush() -> bool:
	if not persistence_enabled:
		return false
	var base_dir: String = file_path.get_base_dir()
	if not base_dir.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base_dir))
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(_data, "\t") + "\n")
	f.close()
	return true


static func _sanitize_drive_mode(raw_mode: String) -> String:
	var clean := raw_mode.strip_edges().to_lower()
	return clean if clean in DomainTypes.DRIVE_MODES else ""


static func _sanitize_drive_camera_mode(raw_cam: String) -> String:
	var clean := raw_cam.strip_edges().to_lower()
	return clean if clean in DomainTypes.DRIVE_CAMERA_MODES else ""


static func _sanitize_camera_mode(raw_cam: String) -> String:
	var clean := raw_cam.strip_edges().to_lower()
	return clean if clean in DomainTypes.CAMERA_MODES else ""


static func _sanitize_quality_mode(raw_mode: String) -> String:
	var clean := raw_mode.strip_edges().to_lower()
	return clean if clean in VALID_QUALITY_MODES else ""


static func _sanitize_touch_drive_mode(raw_mode: String) -> String:
	var clean := raw_mode.strip_edges().to_lower()
	return clean if clean in VALID_TOUCH_DRIVE_MODES else ""


static func _sanitize_stream_preset(raw_preset: String) -> String:
	var clean := raw_preset.strip_edges().to_lower()
	return clean if clean in VALID_STREAM_PRESETS else ""


static func _sanitize_recording_format(raw_format: String) -> String:
	var clean := raw_format.strip_edges().to_lower()
	return clean if clean in VALID_RECORDING_FORMATS else ""


static func _sanitize_viewport_framing(raw_framing: String) -> String:
	var clean := raw_framing.strip_edges().to_lower()
	return clean if clean in VALID_VIEWPORT_FRAMINGS else ""


static func _sanitize_recording_save_dir(raw_dir: String) -> String:
	var clean := raw_dir.strip_edges()
	if clean.is_empty() or clean.length() > 512:
		return ""
	return clean


static func _sanitize_scene_id(raw_id: String) -> String:
	var clean := raw_id.strip_edges()
	return clean.substr(0, 64) if clean.length() > 64 else clean
