class_name DevicePrefs extends RefCounted
## Lightweight device-local preference store persisted to Godot's user:// storage
## (Android internal app files directory — preserved across restarts and in-place
## APK updates without requiring external storage permissions).

const DEFAULT_PATH: String = "user://device_prefs.json"
const KEY_DRIVE_MODE: String = "driveMode"
const KEY_DRIVE_CAMERA_MODE: String = "driveCameraMode"
const KEY_QUALITY_MODE: String = "qualityMode"
const VALID_QUALITY_MODES: Array[String] = ["ultra", "high", "medium", "tv-low"]

var file_path: String = DEFAULT_PATH
var persistence_enabled: bool = true
var _data: Dictionary = {}
var _loaded: bool = false


func _init(p_file_path: String = DEFAULT_PATH, p_persistence_enabled: bool = true) -> void:
	file_path = p_file_path.strip_edges()
	persistence_enabled = p_persistence_enabled and not file_path.is_empty()


## Creates the standard runtime store: persisted to user:// on Android TV & desktop,
## and kept in-memory only for Web Studio embeds and headless unit tests.
static func for_runtime() -> DevicePrefs:
	var can_persist: bool = not OS.has_feature("web") and DisplayServer.get_name() != "headless"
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
	var raw := parsed as Dictionary
	var saved_mode := _sanitize_drive_mode(str(raw.get(KEY_DRIVE_MODE, "")))
	if not saved_mode.is_empty():
		_data[KEY_DRIVE_MODE] = saved_mode
	var saved_cam := _sanitize_drive_camera_mode(str(raw.get(KEY_DRIVE_CAMERA_MODE, "")))
	if not saved_cam.is_empty():
		_data[KEY_DRIVE_CAMERA_MODE] = saved_cam
	var saved_quality := _sanitize_quality_mode(str(raw.get(KEY_QUALITY_MODE, "")))
	if not saved_quality.is_empty():
		_data[KEY_QUALITY_MODE] = saved_quality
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


func clear() -> void:
	_data.clear()
	_loaded = false
	if persistence_enabled and FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))


func _flush() -> bool:
	if not persistence_enabled:
		return false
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


static func _sanitize_quality_mode(raw_mode: String) -> String:
	var clean := raw_mode.strip_edges().to_lower()
	return clean if clean in VALID_QUALITY_MODES else ""
