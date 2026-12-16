class_name UpdateChecker extends RefCounted
## Lightweight GitHub Releases update checker for the native Android TV app.
## Uses an injectable FirebaseRestClient.HttpTransport so unit tests run offline.

signal update_checked(info: UpdateInfo)
signal update_available(info: UpdateInfo)

const DEFAULT_RELEASES_API_URL: String = "https://api.github.com/repos/JokJaBre/Playhouse/releases/latest"
const DEFAULT_APK_DOWNLOAD_URL: String = "https://github.com/JokJaBre/Playhouse/releases/latest/download/playhouse-tv.apk"
const PREFERRED_APK_ASSET: String = "playhouse-tv.apk"


class UpdateInfo extends RefCounted:
	var checked: bool = false
	var available: bool = false
	var current_version: String = ""
	var latest_version: String = ""
	var release_tag: String = ""
	var download_url: String = DEFAULT_APK_DOWNLOAD_URL
	var release_url: String = ""
	var error_message: String = ""


var transport: FirebaseRestClient.HttpTransport = null
var releases_api_url: String = DEFAULT_RELEASES_API_URL
var current_version: String = ""
var last_info: UpdateInfo = null
var _in_flight: bool = false


func _init(
	p_transport: FirebaseRestClient.HttpTransport = null,
	p_current_version: String = "",
	p_releases_api_url: String = ""
) -> void:
	transport = p_transport if p_transport != null else FirebaseRestClient.HttpTransport.new()
	current_version = p_current_version.strip_edges()
	if current_version.is_empty():
		current_version = resolve_current_version()
	var resolved_url := p_releases_api_url.strip_edges()
	if resolved_url.is_empty():
		resolved_url = resolve_releases_api_url()
	releases_api_url = resolved_url


static func resolve_current_version() -> String:
	for env_key in ["PLAYHOUSE_APP_VERSION", "ANDROID_VERSION_NAME"]:
		var env_val := OS.get_environment(env_key).strip_edges()
		if not env_val.is_empty():
			return format_version_label(env_val)

	var runtime_cfg := _load_runtime_config()
	var runtime_ver := str(runtime_cfg.get("appVersion", "")).strip_edges()
	if not runtime_ver.is_empty():
		return format_version_label(runtime_ver)

	var project_ver := str(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	if not project_ver.is_empty():
		return format_version_label(project_ver)
	return ""


static func resolve_releases_api_url() -> String:
	var env_val := OS.get_environment("PLAYHOUSE_RELEASES_API_URL").strip_edges()
	if _is_https_url(env_val):
		return env_val
	var runtime_cfg := _load_runtime_config()
	var runtime_url := str(runtime_cfg.get("releasesApiUrl", "")).strip_edges()
	if _is_https_url(runtime_url):
		return runtime_url
	return DEFAULT_RELEASES_API_URL


static func format_version_label(raw_version: String) -> String:
	var clean := raw_version.strip_edges()
	if clean.is_empty():
		return ""
	if clean.to_lower().begins_with("tv-"):
		clean = clean.substr(3).strip_edges()
	if clean.is_empty():
		return ""
	var first := clean.substr(0, 1)
	if (first == "v" or first == "V") and clean.length() > 1 and clean.substr(1, 1).is_valid_int():
		return "v" + clean.substr(1)
	if first.is_valid_int():
		return "v" + clean
	return clean


static func parse_semver_parts(raw_version: String) -> PackedInt32Array:
	var normalized := format_version_label(raw_version)
	if normalized.begins_with("v"):
		normalized = normalized.substr(1)
	var dash_idx := normalized.find("-")
	if dash_idx >= 0:
		normalized = normalized.substr(0, dash_idx)
	var plus_idx := normalized.find("+")
	if plus_idx >= 0:
		normalized = normalized.substr(0, plus_idx)

	var parts := PackedInt32Array()
	if normalized.is_empty():
		return parts
	for seg in normalized.split("."):
		var trimmed := seg.strip_edges()
		if trimmed.is_empty() or not trimmed.is_valid_int():
			return PackedInt32Array()
		parts.append(int(trimmed))
	return parts


## Returns -1 if a < b, 0 if equal (or non-comparable), +1 if a > b.
static func compare_versions(a: String, b: String) -> int:
	var pa := parse_semver_parts(a)
	var pb := parse_semver_parts(b)
	if pa.is_empty() or pb.is_empty():
		return 0
	var count := maxi(pa.size(), pb.size())
	for i in range(count):
		var va: int = pa[i] if i < pa.size() else 0
		var vb: int = pb[i] if i < pb.size() else 0
		if va < vb:
			return -1
		if va > vb:
			return 1
	return 0


static func parse_release_payload(json_text: String, p_current_version: String) -> UpdateInfo:
	var info := UpdateInfo.new()
	info.checked = true
	info.current_version = format_version_label(p_current_version)

	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		info.error_message = "Invalid release JSON"
		return info

	var d := parsed as Dictionary
	if bool(d.get("draft", false)) or bool(d.get("prerelease", false)):
		return info

	var tag_name := str(d.get("tag_name", "")).strip_edges()
	var latest := format_version_label(tag_name)
	if latest.is_empty():
		info.error_message = "Missing tag_name"
		return info

	info.release_tag = tag_name
	info.latest_version = latest

	var html_url := str(d.get("html_url", "")).strip_edges()
	if _is_https_url(html_url):
		info.release_url = html_url

	var apk_url := _pick_apk_download_url(d.get("assets", null))
	if _is_https_url(apk_url):
		info.download_url = apk_url

	if not info.current_version.is_empty() and compare_versions(info.current_version, info.latest_version) < 0:
		info.available = true

	return info


func check_for_updates(on_result: Callable = Callable()) -> void:
	if _in_flight:
		return
	if transport == null or not transport.is_available():
		var offline_info := UpdateInfo.new()
		offline_info.current_version = format_version_label(current_version)
		offline_info.error_message = "HTTP transport unavailable"
		last_info = offline_info
		if on_result.is_valid():
			on_result.call(offline_info)
		return

	_in_flight = true
	var headers := PackedStringArray([
		"Accept: application/vnd.github+json",
		"User-Agent: Playhouse-TV/%s" % (current_version if not current_version.is_empty() else "1.0.0"),
	])
	transport.request(
		HTTPClient.METHOD_GET,
		releases_api_url,
		headers,
		"",
		func(resp: FirebaseRestClient.HttpResponse) -> void:
			_in_flight = false
			var info: UpdateInfo
			if resp == null or not resp.ok:
				info = UpdateInfo.new()
				info.current_version = format_version_label(current_version)
				info.error_message = resp.error_message if resp != null else "Empty HTTP response"
			else:
				info = parse_release_payload(resp.body, current_version)
			last_info = info
			update_checked.emit(info)
			if info.available:
				update_available.emit(info)
			if on_result.is_valid():
				on_result.call(info)
	)


static func _pick_apk_download_url(assets_variant: Variant) -> String:
	if not (assets_variant is Array):
		return DEFAULT_APK_DOWNLOAD_URL
	var fallback_apk := ""
	for item in assets_variant as Array:
		if not (item is Dictionary):
			continue
		var asset := item as Dictionary
		var asset_name := str(asset.get("name", "")).strip_edges()
		var url := str(asset.get("browser_download_url", "")).strip_edges()
		if not _is_https_url(url):
			continue
		if asset_name.to_lower() == PREFERRED_APK_ASSET:
			return url
		if fallback_apk.is_empty() and asset_name.to_lower().ends_with(".apk"):
			fallback_apk = url
	return fallback_apk if not fallback_apk.is_empty() else DEFAULT_APK_DOWNLOAD_URL


static func _is_https_url(url: String) -> bool:
	return url.begins_with("https://") and url.length() > 10


static func _load_runtime_config() -> Dictionary:
	const CONFIG_PATH := "res://assets/config/runtime_config.json"
	if not FileAccess.file_exists(CONFIG_PATH):
		return {}
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed as Dictionary if parsed is Dictionary else {}
