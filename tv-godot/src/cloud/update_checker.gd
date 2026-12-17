class_name UpdateChecker extends RefCounted
## Lightweight GitHub Releases update checker for the native Android TV app.
## Supports both "stable" (v*/tv-v* releases via /releases/latest) and "dev"
## (rolling dev-latest prerelease via /releases/tags/dev-latest).
## Uses an injectable FirebaseRestClient.HttpTransport so unit tests run offline.

signal update_checked(info: UpdateInfo)
signal update_available(info: UpdateInfo)

const CHANNEL_STABLE: String = "stable"
const CHANNEL_DEV: String = "dev"

const DEFAULT_RELEASES_API_URL: String = "https://api.github.com/repos/JokJaBre/Playhouse/releases/latest"
const DEFAULT_DEV_RELEASES_API_URL: String = "https://api.github.com/repos/JokJaBre/Playhouse/releases/tags/dev-latest"
const DEFAULT_APK_DOWNLOAD_URL: String = "https://github.com/JokJaBre/Playhouse/releases/latest/download/playhouse-tv.apk"
const DEFAULT_DEV_APK_DOWNLOAD_URL: String = "https://github.com/JokJaBre/Playhouse/releases/download/dev-latest/playhouse-tv-dev.apk"
const PREFERRED_APK_ASSET: String = "playhouse-tv.apk"
const PREFERRED_DEV_APK_ASSET: String = "playhouse-tv-dev.apk"

const ABI_UNIVERSAL: String = "universal"
const ABI_ARM64: String = "arm64"
const ABI_ARMV7: String = "armv7"


class UpdateInfo extends RefCounted:
	var checked: bool = false
	var available: bool = false
	var channel: String = CHANNEL_STABLE
	var current_version: String = ""
	var current_version_code: int = 0
	var latest_version: String = ""
	var latest_version_code: int = 0
	var release_tag: String = ""
	var target_abi: String = ABI_UNIVERSAL
	var download_url: String = DEFAULT_APK_DOWNLOAD_URL
	var release_url: String = ""
	var error_message: String = ""


var transport: FirebaseRestClient.HttpTransport = null
var channel: String = CHANNEL_STABLE
var releases_api_url: String = DEFAULT_RELEASES_API_URL
var current_version: String = ""
var current_version_code: int = 0
var device_abi: String = ABI_UNIVERSAL
var last_info: UpdateInfo = null
var _in_flight: bool = false


func _init(
	p_transport: FirebaseRestClient.HttpTransport = null,
	p_current_version: String = "",
	p_releases_api_url: String = "",
	p_channel: String = "",
	p_current_version_code: int = -1,
	p_device_abi: String = ""
) -> void:
	transport = p_transport if p_transport != null else FirebaseRestClient.HttpTransport.new()
	channel = normalize_channel(p_channel) if not p_channel.strip_edges().is_empty() else resolve_release_channel()
	current_version = p_current_version.strip_edges()
	if current_version.is_empty():
		current_version = resolve_current_version()
	current_version_code = p_current_version_code if p_current_version_code >= 0 else resolve_current_version_code()
	device_abi = detect_device_abi() if p_device_abi.strip_edges().is_empty() else normalize_abi(p_device_abi)
	var resolved_url := p_releases_api_url.strip_edges()
	if resolved_url.is_empty():
		resolved_url = resolve_releases_api_url(channel)
	releases_api_url = resolved_url


static func normalize_abi(raw: String) -> String:
	var clean := raw.strip_edges().to_lower()
	if clean in ["arm64", "arm64-v8a", "arm64_v8a", "aarch64"]:
		return ABI_ARM64
	if clean in ["arm32", "armv7", "armv7a", "armv7l", "armeabi-v7a", "armeabi", "arm"]:
		return ABI_ARMV7
	if clean.begins_with("aarch64") or (clean.begins_with("arm") and clean.contains("64")):
		return ABI_ARM64
	if clean.begins_with("arm"):
		return ABI_ARMV7
	return ABI_UNIVERSAL


## Detects whether the running Android process is 64-bit (arm64) or 32-bit (armv7).
## Works identically from both universal APKs (Android extracts the OS ABI library)
## and single-ABI APKs, returning ABI_UNIVERSAL on desktop/web environments.
static func detect_device_abi(arch_override: String = "") -> String:
	var raw := arch_override.strip_edges().to_lower()
	if raw.is_empty():
		raw = Engine.get_architecture_name().strip_edges().to_lower()
	var abi := normalize_abi(raw)
	if abi != ABI_UNIVERSAL:
		return abi
	if arch_override.strip_edges().is_empty():
		if OS.has_feature("arm64"):
			return ABI_ARM64
		if OS.has_feature("arm32") or OS.has_feature("armv7") or OS.has_feature("armeabi-v7a"):
			return ABI_ARMV7
		if OS.get_name() == "Android":
			if OS.has_feature("64"):
				return ABI_ARM64
			if OS.has_feature("32"):
				return ABI_ARMV7
	return ABI_UNIVERSAL


static func resolve_apk_asset_name(p_channel: String = CHANNEL_STABLE, p_abi: String = "") -> String:
	var stem := "playhouse-tv-dev" if normalize_channel(p_channel) == CHANNEL_DEV else "playhouse-tv"
	var abi := detect_device_abi() if p_abi.strip_edges().is_empty() else normalize_abi(p_abi)
	if abi == ABI_ARM64:
		return "%s-arm64.apk" % stem
	if abi == ABI_ARMV7:
		return "%s-armv7.apk" % stem
	return "%s.apk" % stem


static func resolve_default_download_url(p_channel: String = CHANNEL_STABLE, p_abi: String = "") -> String:
	var active_channel := normalize_channel(p_channel)
	var asset_name := resolve_apk_asset_name(active_channel, p_abi)
	if active_channel == CHANNEL_DEV:
		return "https://github.com/JokJaBre/Playhouse/releases/download/dev-latest/%s" % asset_name
	return "https://github.com/JokJaBre/Playhouse/releases/latest/download/%s" % asset_name


static func format_abi_label(abi: String) -> String:
	var normalized := normalize_abi(abi)
	if normalized == ABI_ARM64:
		return "64-bit"
	if normalized == ABI_ARMV7:
		return "32-bit"
	return ""


static func normalize_channel(raw: String) -> String:
	return CHANNEL_DEV if raw.strip_edges().to_lower() == CHANNEL_DEV else CHANNEL_STABLE


static func resolve_release_channel() -> String:
	var env_val := OS.get_environment("PLAYHOUSE_RELEASE_CHANNEL").strip_edges()
	if not env_val.is_empty():
		return normalize_channel(env_val)
	var runtime_cfg := _load_runtime_config()
	var runtime_ch := str(runtime_cfg.get("releaseChannel", "")).strip_edges()
	if not runtime_ch.is_empty():
		return normalize_channel(runtime_ch)
	return CHANNEL_STABLE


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


static func resolve_current_version_code() -> int:
	var env_val := OS.get_environment("ANDROID_VERSION_CODE").strip_edges()
	if env_val.is_valid_int():
		return maxi(0, int(env_val))
	var runtime_cfg := _load_runtime_config()
	var runtime_code := str(runtime_cfg.get("appVersionCode", "")).strip_edges()
	if runtime_code.is_valid_int():
		return maxi(0, int(runtime_code))
	return 0


static func resolve_releases_api_url(p_channel: String = "") -> String:
	var env_val := OS.get_environment("PLAYHOUSE_RELEASES_API_URL").strip_edges()
	if _is_https_url(env_val):
		return env_val
	var runtime_cfg := _load_runtime_config()
	var runtime_url := str(runtime_cfg.get("releasesApiUrl", "")).strip_edges()
	if _is_https_url(runtime_url):
		return runtime_url
	var active_channel := normalize_channel(p_channel) if not p_channel.is_empty() else resolve_release_channel()
	return DEFAULT_DEV_RELEASES_API_URL if active_channel == CHANNEL_DEV else DEFAULT_RELEASES_API_URL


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


static func parse_dev_build_number(raw_version: String) -> int:
	var lower := raw_version.strip_edges().to_lower()
	var idx := lower.find("-dev.")
	if idx < 0:
		return -1
	var tail := lower.substr(idx + 5)
	var digits := ""
	for i in range(tail.length()):
		var ch := tail.substr(i, 1)
		if ch.is_valid_int():
			digits += ch
		else:
			break
	return int(digits) if not digits.is_empty() else -1


## Returns -1 if a < b, 0 if equal (or non-comparable), +1 if a > b.
## Supports semver plus `-dev.<N>` suffixes (e.g. 2.0.0-dev.42 > 2.0.0-dev.41, 2.0.0 > 2.0.0-dev.42).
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

	var dev_a := parse_dev_build_number(a)
	var dev_b := parse_dev_build_number(b)
	if dev_a == dev_b:
		return 0
	# Non-dev release (dev == -1) is newer than a -dev pre-build of the same base semver.
	if dev_a < 0 and dev_b >= 0:
		return 1
	if dev_a >= 0 and dev_b < 0:
		return -1
	return -1 if dev_a < dev_b else 1


static func parse_release_payload(
	json_text: String,
	p_current_version: String,
	p_channel: String = CHANNEL_STABLE,
	p_current_version_code: int = 0,
	p_abi: String = ""
) -> UpdateInfo:
	var active_channel := normalize_channel(p_channel)
	var resolved_abi := detect_device_abi() if p_abi.strip_edges().is_empty() else normalize_abi(p_abi)
	var info := UpdateInfo.new()
	info.checked = true
	info.channel = active_channel
	info.current_version = format_version_label(p_current_version)
	info.current_version_code = maxi(0, p_current_version_code)
	info.target_abi = resolved_abi
	info.download_url = resolve_default_download_url(active_channel, resolved_abi)

	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		info.error_message = "Invalid release JSON"
		return info

	var d := parsed as Dictionary
	if bool(d.get("draft", false)):
		return info
	if active_channel != CHANNEL_DEV and bool(d.get("prerelease", false)):
		return info

	var tag_name := str(d.get("tag_name", "")).strip_edges()
	var rel_name := str(d.get("name", "")).strip_edges()
	var rel_body := str(d.get("body", "")).strip_edges()
	info.release_tag = tag_name

	var latest := _extract_release_version(tag_name, rel_name, rel_body)
	var latest_code := _extract_version_code(rel_body)
	info.latest_version = latest
	info.latest_version_code = latest_code

	var html_url := str(d.get("html_url", "")).strip_edges()
	if _is_https_url(html_url):
		info.release_url = html_url

	var apk_url := _pick_apk_download_url(d.get("assets", null), active_channel, resolved_abi)
	if _is_https_url(apk_url):
		info.download_url = apk_url

	if active_channel == CHANNEL_DEV:
		if info.current_version_code > 0 and info.latest_version_code > 0:
			info.available = info.latest_version_code > info.current_version_code
		elif not info.current_version.is_empty() and not info.latest_version.is_empty():
			info.available = compare_versions(info.current_version, info.latest_version) < 0
	else:
		if not info.current_version.is_empty() and not info.latest_version.is_empty():
			info.available = compare_versions(info.current_version, info.latest_version) < 0

	return info


func check_for_updates(on_result: Callable = Callable()) -> void:
	if _in_flight:
		return
	if transport == null or not transport.is_available():
		var offline_info := UpdateInfo.new()
		offline_info.channel = channel
		offline_info.current_version = format_version_label(current_version)
		offline_info.current_version_code = current_version_code
		offline_info.error_message = "HTTP transport unavailable"
		last_info = offline_info
		if on_result.is_valid():
			on_result.call(offline_info)
		return

	_in_flight = true
	var headers := PackedStringArray([
		"Accept: application/vnd.github+json",
		"Cache-Control: no-cache",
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
				info.channel = channel
				info.current_version = format_version_label(current_version)
				info.current_version_code = current_version_code
				info.error_message = resp.error_message if resp != null else "Empty HTTP response"
			else:
				info = parse_release_payload(resp.body, current_version, channel, current_version_code, device_abi)
			last_info = info
			update_checked.emit(info)
			if info.available:
				update_available.emit(info)
			if on_result.is_valid():
				on_result.call(info)
	)


static func _extract_release_version(tag_name: String, rel_name: String, rel_body: String) -> String:
	var from_tag := format_version_label(tag_name)
	if not parse_semver_parts(from_tag).is_empty():
		return from_tag

	var regex := RegEx.new()
	regex.compile("(?:tv-)?v?(\\d+\\.\\d+(?:\\.\\d+)?(?:-dev\\.\\d+)?)")
	for candidate in [rel_name, rel_body]:
		var m := regex.search(candidate)
		if m != null:
			var matched := format_version_label(m.get_string(1))
			if not parse_semver_parts(matched).is_empty():
				return matched
	return ""


static func _extract_version_code(rel_body: String) -> int:
	if rel_body.is_empty():
		return 0
	var regex := RegEx.new()
	regex.compile("versionCode\\s+(\\d+)")
	var m := regex.search(rel_body)
	if m == null:
		return 0
	var raw := m.get_string(1)
	return int(raw) if raw.is_valid_int() else 0


static func _pick_apk_download_url(
	assets_variant: Variant,
	p_channel: String = CHANNEL_STABLE,
	p_abi: String = ""
) -> String:
	var resolved_abi := detect_device_abi() if p_abi.strip_edges().is_empty() else normalize_abi(p_abi)
	var default_url := resolve_default_download_url(p_channel, resolved_abi)
	var target_name := resolve_apk_asset_name(p_channel, resolved_abi).to_lower()
	var universal_name := resolve_apk_asset_name(p_channel, ABI_UNIVERSAL).to_lower()
	if not (assets_variant is Array):
		return default_url
	var universal_apk := ""
	var fallback_apk := ""
	for item in assets_variant as Array:
		if not (item is Dictionary):
			continue
		var asset := item as Dictionary
		var asset_name := str(asset.get("name", "")).strip_edges()
		var lower_name := asset_name.to_lower()
		var url := str(asset.get("browser_download_url", "")).strip_edges()
		if not _is_https_url(url):
			continue
		if lower_name == target_name:
			return url
		if lower_name == universal_name:
			universal_apk = url
			continue
		if fallback_apk.is_empty() and lower_name.ends_with(".apk"):
			var is_wrong_abi := (
				(resolved_abi == ABI_ARM64 and lower_name.contains("-armv7"))
				or (resolved_abi == ABI_ARMV7 and lower_name.contains("-arm64"))
			)
			if not is_wrong_abi:
				fallback_apk = url
	if not universal_apk.is_empty():
		return universal_apk
	return fallback_apk if not fallback_apk.is_empty() else default_url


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
