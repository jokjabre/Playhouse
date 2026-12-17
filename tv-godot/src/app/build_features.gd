class_name BuildFeatures extends RefCounted
## Centralized build-channel feature flags for Playhouse TV.
## Keeps dev-only diagnostics (such as the Performance Profiler) enabled on Dev
## builds and local debug runs while hiding them cleanly on Stable releases.
## Supports per-flag overrides via runtime_config.json ("features") or env vars.

const CHANNEL_STABLE: String = "stable"
const CHANNEL_DEV: String = "dev"

const PERF_PROFILER: String = "perf_profiler"

const KNOWN_FLAGS: Array[String] = [
	PERF_PROFILER,
]

var channel: String = CHANNEL_STABLE
var _flags: Dictionary[String, bool] = {}


func _init(p_channel: String = CHANNEL_STABLE, overrides: Dictionary = {}) -> void:
	channel = normalize_channel(p_channel)
	_apply_channel_defaults(channel)
	_apply_overrides(overrides)


static func normalize_channel(raw: String) -> String:
	return CHANNEL_DEV if raw.strip_edges().to_lower() == CHANNEL_DEV else CHANNEL_STABLE


static func for_channel(p_channel: String, overrides: Dictionary = {}) -> BuildFeatures:
	return BuildFeatures.new(p_channel, overrides)


## Resolves build features for the current runtime:
## 1) PLAYHOUSE_RELEASE_CHANNEL env var -> 2) runtime_config.json releaseChannel ->
## 3) Godot debug build = dev, release build = stable.
## Individual flags can be overridden in runtime_config.json ("features"),
## PLAYHOUSE_FEATURE_FLAGS ("perf_profiler=true,..."), or PLAYHOUSE_FEATURE_<NAME>.
static func from_runtime(
	runtime_cfg_override: Variant = null,
	env_channel_override: Variant = null,
	env_flags_override: Variant = null,
	is_debug_override: int = -1
) -> BuildFeatures:
	var runtime_cfg: Dictionary = (
		runtime_cfg_override as Dictionary
		if runtime_cfg_override is Dictionary
		else _load_runtime_config()
	)
	var env_channel: String = (
		str(env_channel_override).strip_edges()
		if env_channel_override != null
		else OS.get_environment("PLAYHOUSE_RELEASE_CHANNEL").strip_edges()
	)
	var runtime_channel: String = str(runtime_cfg.get("releaseChannel", "")).strip_edges()
	var is_debug: bool = OS.is_debug_build() if is_debug_override < 0 else (is_debug_override > 0)

	var resolved_channel: String = CHANNEL_STABLE
	if not env_channel.is_empty():
		resolved_channel = normalize_channel(env_channel)
	elif not runtime_channel.is_empty():
		resolved_channel = normalize_channel(runtime_channel)
	elif is_debug:
		resolved_channel = CHANNEL_DEV

	var merged_overrides: Dictionary = {}
	var cfg_features: Variant = runtime_cfg.get("features", null)
	if cfg_features is Dictionary:
		for raw_key in (cfg_features as Dictionary).keys():
			var key := _normalize_flag_name(str(raw_key))
			if not key.is_empty():
				merged_overrides[key] = _parse_bool((cfg_features as Dictionary)[raw_key])

	var raw_env_flags: String = (
		str(env_flags_override).strip_edges()
		if env_flags_override != null
		else OS.get_environment("PLAYHOUSE_FEATURE_FLAGS").strip_edges()
	)
	if not raw_env_flags.is_empty():
		var parsed_env := parse_feature_overrides(raw_env_flags)
		for key in parsed_env.keys():
			merged_overrides[key] = bool(parsed_env[key])

	if env_flags_override == null:
		for flag_name in KNOWN_FLAGS:
			var env_key := "PLAYHOUSE_FEATURE_%s" % flag_name.to_upper()
			var raw_val := OS.get_environment(env_key).strip_edges()
			if not raw_val.is_empty():
				merged_overrides[flag_name] = _parse_bool(raw_val)

	return BuildFeatures.new(resolved_channel, merged_overrides)


static func parse_feature_overrides(raw: String) -> Dictionary:
	var result: Dictionary = {}
	var trimmed := raw.strip_edges()
	if trimmed.is_empty():
		return result

	if trimmed.begins_with("{"):
		var parsed: Variant = JSON.parse_string(trimmed)
		if parsed is Dictionary:
			for raw_key in (parsed as Dictionary).keys():
				var key := _normalize_flag_name(str(raw_key))
				if not key.is_empty():
					result[key] = _parse_bool((parsed as Dictionary)[raw_key])
		return result

	for token in trimmed.split(",", false):
		var pair := token.strip_edges()
		var eq_idx := pair.find("=")
		if eq_idx <= 0:
			continue
		var key := _normalize_flag_name(pair.substr(0, eq_idx))
		var val := pair.substr(eq_idx + 1).strip_edges()
		if not key.is_empty():
			result[key] = _parse_bool(val)
	return result


func is_dev_channel() -> bool:
	return channel == CHANNEL_DEV


func is_enabled(flag_name: String) -> bool:
	var key := _normalize_flag_name(flag_name)
	return bool(_flags.get(key, false))


func set_flag(flag_name: String, enabled: bool) -> void:
	var key := _normalize_flag_name(flag_name)
	if not key.is_empty():
		_flags[key] = enabled


func get_all_flags() -> Dictionary:
	return _flags.duplicate()


func _apply_channel_defaults(p_channel: String) -> void:
	var is_dev: bool = p_channel == CHANNEL_DEV
	_flags[PERF_PROFILER] = is_dev


func _apply_overrides(overrides: Dictionary) -> void:
	for raw_key in overrides.keys():
		var key := _normalize_flag_name(str(raw_key))
		if not key.is_empty():
			_flags[key] = _parse_bool(overrides[raw_key])


static func _normalize_flag_name(raw: String) -> String:
	var clean := raw.strip_edges()
	if clean.is_empty():
		return ""
	# Accept both snake_case ("perf_profiler") and camelCase ("perfProfiler").
	var out := ""
	for i in range(clean.length()):
		var ch := clean.substr(i, 1)
		if ch == "-":
			out += "_"
		elif ch >= "A" and ch <= "Z":
			if i > 0 and out.substr(out.length() - 1, 1) != "_":
				out += "_"
			out += ch.to_lower()
		else:
			out += ch.to_lower()
	return out


static func _parse_bool(val: Variant) -> bool:
	if val is bool:
		return val
	if val is int or val is float:
		return float(val) != 0.0
	var s := str(val).strip_edges().to_lower()
	return s in ["1", "true", "yes", "on", "enabled"]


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
