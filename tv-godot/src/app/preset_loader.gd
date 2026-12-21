class_name PresetLoader extends RefCounted
## Canonical preset loader, schema sanitizer, and variety selector matching
## contracts/builtin-presets.json and contracts/show-preset.schema.json.
## Preserves all unknown extension fields for forward compatibility.

const DEFAULT_BUILTIN_PATH: String = "res://assets/contracts/builtin-presets.json"

const VALID_CAMERA_ANCHORS: Array[String] = ["pack", "lead-car", "player-car", "track-side"]
const VALID_CAMERA_MOTIONS: Array[String] = ["follow", "orbit", "pass-by"]

const FALLBACK_VARIETY_STYLES: Array[String] = [
	"mixed",
	"hill-jumps",
	"stunts",
	"flow",
	"twisty",
	"highway",
]

const FALLBACK_VARIETY_FLEETS: Array[String] = [
	"rainbow",
	"police-chase",
	"fire-rescue",
	"emergency-mix",
	"muscle-monster",
	"christmas-campers",
]

const KNOWN_PRESET_KEYS: Array[String] = [
	"schemaVersion", "schema_version", "id", "name", "description", "builtIn", "built_in",
	"createdAt", "created_at", "trackStyleId", "track_style_id", "customTrack", "custom_track",
	"carCount", "car_count", "startMode", "start_mode", "fleetId", "fleet_id",
	"customFleetSlots", "custom_fleet_slots", "simSpeed", "sim_speed", "sirenMode", "siren_mode",
	"emergencyLightsEnabled", "emergency_lights_enabled", "cameraMode", "camera_mode",
	"customCamera", "custom_camera", "lightingMode", "lighting_mode", "physics",
	"lockedSeed", "locked_seed", "autoVariety", "auto_variety", "soundPack", "sound_pack", "tags",
	"locationId", "location_id", "raceTypeId", "race_type_id", "finishTypeId", "finish_type_id",
	"runMode", "run_mode", "finishMode", "finish_mode",
	"ruleConfig", "rule_config", "finishConfig", "finish_config"
]


class BuiltinCatalog extends RefCounted:
	var schema_version: int = 4
	var factory_preset: PresetTypes.ShowPresetData = null
	var builtin_presets: Array[PresetTypes.ShowPresetData] = []


static var _cached_catalog: BuiltinCatalog = null
static var _cached_path: String = ""


static func load_catalog(path: String = DEFAULT_BUILTIN_PATH, use_cache: bool = true) -> BuiltinCatalog:
	if use_cache and _cached_catalog != null and _cached_path == path:
		return _cached_catalog

	var catalog := BuiltinCatalog.new()
	var parsed := _read_json_dict(path)
	if parsed.is_empty():
		catalog.factory_preset = get_default_factory_preset()
		catalog.builtin_presets = [clone_preset(catalog.factory_preset)]
		return catalog

	catalog.schema_version = _to_int(parsed.get("schemaVersion", 4), 4, 1, 99)

	var raw_factory: Variant = parsed.get("factoryPreset", null)
	if raw_factory is Dictionary:
		catalog.factory_preset = from_dict_sanitized(raw_factory as Dictionary, null)
	else:
		catalog.factory_preset = get_default_factory_preset()

	var raw_list: Variant = parsed.get("builtinPresets", [])
	if raw_list is Array:
		for item in raw_list as Array:
			if item is Dictionary:
				catalog.builtin_presets.append(from_dict_sanitized(item as Dictionary, catalog.factory_preset))

	if catalog.builtin_presets.is_empty():
		catalog.builtin_presets.append(clone_preset(catalog.factory_preset))

	if use_cache:
		_cached_catalog = catalog
		_cached_path = path
	return catalog


static func load_factory_preset(path: String = DEFAULT_BUILTIN_PATH) -> PresetTypes.ShowPresetData:
	var catalog := load_catalog(path)
	return clone_preset(catalog.factory_preset)


static func load_builtin_presets(path: String = DEFAULT_BUILTIN_PATH) -> Array[PresetTypes.ShowPresetData]:
	var catalog := load_catalog(path)
	var copy: Array[PresetTypes.ShowPresetData] = []
	for p in catalog.builtin_presets:
		copy.append(clone_preset(p))
	return copy


static func get_default_factory_preset() -> PresetTypes.ShowPresetData:
	var preset := PresetTypes.ShowPresetData.new()
	preset.schema_version = 4
	preset.id = "factory-default"
	preset.name = "Rainbow Ocean Splash"
	preset.description = "Bright toy-box race pack with ocean splashdown"
	preset.built_in = true
	preset.track_style_id = "mixed"
	preset.car_count = 6
	preset.start_mode = "race"
	preset.fleet_id = "rainbow"
	preset.sim_speed = 0.78
	preset.siren_mode = "smart"
	preset.emergency_lights_enabled = true
	preset.camera_mode = "tv"
	preset.lighting_mode = "day"
	preset.locked_seed = null
	preset.auto_variety = false
	preset.sound_pack = DomainTypes.DEFAULT_SOUND_PACK_ID
	preset.tags = ["day", "rainbow", "tv"]
	preset.location_id = SceneCatalogLoader.DEFAULT_LOCATION_ID
	preset.race_type_id = SceneCatalogLoader.DEFAULT_RACE_TYPE_ID
	preset.finish_type_id = SceneCatalogLoader.DEFAULT_FINISH_TYPE_ID
	preset.rule_config = {}
	preset.finish_config = {}
	return preset


static func parse_preset_json(
	json_text: String,
	fallback: PresetTypes.ShowPresetData = null
) -> PresetTypes.ShowPresetData:
	var parsed: Variant = JSON.parse_string(json_text)
	if parsed is Dictionary:
		var root := parsed as Dictionary
		if root.has("preset") and root["preset"] is Dictionary:
			return from_dict_sanitized(root["preset"] as Dictionary, fallback)
		return from_dict_sanitized(root, fallback)
	return clone_preset(fallback) if fallback != null else get_default_factory_preset()


static func clone_preset(src: PresetTypes.ShowPresetData) -> PresetTypes.ShowPresetData:
	if src == null:
		return get_default_factory_preset()
	var d := src.to_dict()
	var cloned := PresetTypes.ShowPresetData.new().from_dict(d)
	cloned.extra_fields = src.extra_fields.duplicate(true)
	return cloned


static func sanitize_preset(
	preset: PresetTypes.ShowPresetData,
	fallback: PresetTypes.ShowPresetData = null
) -> PresetTypes.ShowPresetData:
	if preset == null:
		return clone_preset(fallback) if fallback != null else get_default_factory_preset()
	return from_dict_sanitized(preset.to_dict(), fallback)


static func from_dict_sanitized(
	raw: Dictionary,
	fallback: PresetTypes.ShowPresetData = null
) -> PresetTypes.ShowPresetData:
	var base := clone_preset(fallback) if fallback != null else get_default_factory_preset()
	if raw.is_empty():
		return base

	var out := PresetTypes.ShowPresetData.new()
	out.schema_version = _to_int(_pick(raw, "schemaVersion", "schema_version", base.schema_version), base.schema_version, 1, 99)

	var raw_id := _to_clean_string(_pick(raw, "id", "id", ""), "", 64)
	out.id = raw_id if not raw_id.is_empty() else base.id

	var raw_name := _to_clean_string(_pick(raw, "name", "name", ""), "", 48)
	out.name = raw_name if not raw_name.is_empty() else base.name

	var desc_val: Variant = raw.get("description", null)
	out.description = _to_clean_string(desc_val, base.description, 140) if desc_val is String else base.description

	out.built_in = _to_bool(_pick(raw, "builtIn", "built_in", base.built_in), base.built_in)
	out.created_at = _to_float(_pick(raw, "createdAt", "created_at", base.created_at), base.created_at, 0.0, 1e16)

	var raw_style: Variant = _pick(raw, "trackStyleId", "track_style_id", base.track_style_id)
	var raw_style_str := str(raw_style).strip_edges() if raw_style is String else ""
	var was_endless_style := (raw_style_str == "endless-no-finish")
	out.track_style_id = _migrate_track_style_id(raw_style_str) if not raw_style_str.is_empty() else base.track_style_id

	var raw_track: Variant = _pick(raw, "customTrack", "custom_track", null)
	out.custom_track = _sanitize_custom_track(raw_track if raw_track is Dictionary else {}, base.custom_track)

	out.car_count = _to_int(_pick(raw, "carCount", "car_count", base.car_count), base.car_count, 1, 16)

	var raw_start: Variant = _pick(raw, "startMode", "start_mode", null)
	var sanitized_raw_start := str(raw_start) if (raw_start is String and str(raw_start) in DomainTypes.START_MODES) else ""
	out.start_mode = sanitized_raw_start if not sanitized_raw_start.is_empty() else base.start_mode

	var raw_fleet: Variant = _pick(raw, "fleetId", "fleet_id", base.fleet_id)
	out.fleet_id = str(raw_fleet) if (raw_fleet is String and str(raw_fleet) in DomainTypes.FLEET_IDS) else base.fleet_id

	var raw_slots: Variant = _pick(raw, "customFleetSlots", "custom_fleet_slots", null)
	out.custom_fleet_slots = _sanitize_fleet_slots(raw_slots, base.custom_fleet_slots)

	var raw_phys_v: Variant = raw.get("physics", null)
	var raw_phys: Dictionary = raw_phys_v as Dictionary if raw_phys_v is Dictionary else {}

	var phys_sim_speed: Variant = _pick(raw_phys, "simSpeed", "sim_speed", base.sim_speed)
	var raw_sim_speed: Variant = _pick(raw, "simSpeed", "sim_speed", phys_sim_speed)
	out.sim_speed = _to_float(raw_sim_speed, base.sim_speed, 0.35, 1.4)

	var raw_siren: Variant = _pick(raw, "sirenMode", "siren_mode", base.siren_mode)
	out.siren_mode = str(raw_siren) if (raw_siren is String and str(raw_siren) in DomainTypes.SIREN_MODES) else base.siren_mode

	out.emergency_lights_enabled = _to_bool(
		_pick(raw, "emergencyLightsEnabled", "emergency_lights_enabled", base.emergency_lights_enabled),
		base.emergency_lights_enabled
	)

	var raw_cam_mode: Variant = _pick(raw, "cameraMode", "camera_mode", base.camera_mode)
	var migrated := _migrate_camera_mode(raw_cam_mode, base.camera_mode)
	out.camera_mode = str(migrated["mode"])

	var raw_custom_cam: Variant = _pick(raw, "customCamera", "custom_camera", null)
	var cam_dict: Dictionary = (raw_custom_cam as Dictionary).duplicate() if raw_custom_cam is Dictionary else {}
	if migrated.has("orbitSpeed") and not cam_dict.has("orbitSpeed") and not cam_dict.has("orbit_speed"):
		cam_dict["orbitSpeed"] = migrated["orbitSpeed"]
	if migrated.has("motion") and not cam_dict.has("motion"):
		cam_dict["motion"] = migrated["motion"]
	out.custom_camera = _sanitize_custom_camera(cam_dict, base.custom_camera)

	var phys_lighting: Variant = _pick(raw_phys, "lightingMode", "lighting_mode", base.lighting_mode)
	var raw_lighting: Variant = _pick(raw, "lightingMode", "lighting_mode", phys_lighting)
	if raw_lighting is String and str(raw_lighting) in DomainTypes.LIGHTING_MODES:
		out.lighting_mode = str(raw_lighting)
	elif phys_lighting is String and str(phys_lighting) in DomainTypes.LIGHTING_MODES:
		out.lighting_mode = str(phys_lighting)
	else:
		out.lighting_mode = base.lighting_mode

	out.physics = _sanitize_physics(raw_phys, base.physics, out.sim_speed, out.lighting_mode)

	out.locked_seed = _sanitize_locked_seed(_pick(raw, "lockedSeed", "locked_seed", base.locked_seed), base.locked_seed)
	out.auto_variety = _to_bool(_pick(raw, "autoVariety", "auto_variety", base.auto_variety), base.auto_variety)

	var raw_sound: Variant = _pick(raw, "soundPack", "sound_pack", base.sound_pack)
	var fallback_sound := base.sound_pack if (base.sound_pack in DomainTypes.SOUND_PACK_IDS) else DomainTypes.DEFAULT_SOUND_PACK_ID
	out.sound_pack = str(raw_sound) if (raw_sound is String and str(raw_sound) in DomainTypes.SOUND_PACK_IDS) else fallback_sound

	out.tags = _sanitize_tags(raw.get("tags", null), base.tags)

	# Deterministic v1/v2 -> v3 scene composition migration
	var raw_loc_id := _to_clean_string(_pick(raw, "locationId", "location_id", ""), "", 32)
	if not raw_loc_id.is_empty():
		out.location_id = raw_loc_id
	elif not base.location_id.is_empty():
		out.location_id = base.location_id
	else:
		out.location_id = SceneCatalogLoader.DEFAULT_LOCATION_ID

	var raw_race_type := _to_clean_string(_pick(raw, "raceTypeId", "race_type_id", ""), "", 32)
	var raw_run_mode := _to_clean_string(_pick(raw, "runMode", "run_mode", ""), "", 32)
	if not raw_race_type.is_empty():
		out.race_type_id = raw_race_type
	elif not raw_run_mode.is_empty():
		out.race_type_id = raw_run_mode
	elif not sanitized_raw_start.is_empty():
		out.race_type_id = sanitized_raw_start
	elif was_endless_style:
		out.race_type_id = "endless"
	elif not base.race_type_id.is_empty():
		out.race_type_id = base.race_type_id
	elif not base.start_mode.is_empty():
		out.race_type_id = base.start_mode
	else:
		out.race_type_id = SceneCatalogLoader.DEFAULT_RACE_TYPE_ID
	out.start_mode = "show" if out.race_type_id == "show" else "race"

	var raw_finish_type := _to_clean_string(_pick(raw, "finishTypeId", "finish_type_id", ""), "", 32)
	var raw_finish_mode := _to_clean_string(_pick(raw, "finishMode", "finish_mode", ""), "", 32)
	if not raw_finish_type.is_empty():
		out.finish_type_id = _migrate_finish_type_id(raw_finish_type)
	elif not raw_finish_mode.is_empty():
		out.finish_type_id = _migrate_finish_type_id(raw_finish_mode)
	elif was_endless_style:
		out.finish_type_id = FinishControllerRegistry.ENDLESS_FINISH_ID
	elif not base.finish_type_id.is_empty():
		out.finish_type_id = _migrate_finish_type_id(base.finish_type_id)
	else:
		out.finish_type_id = SceneCatalogLoader.DEFAULT_FINISH_TYPE_ID

	var raw_rule_cfg: Variant = _pick(raw, "ruleConfig", "rule_config", null)
	if raw_rule_cfg is Dictionary:
		out.rule_config = (raw_rule_cfg as Dictionary).duplicate(true)
	else:
		out.rule_config = base.rule_config.duplicate(true)

	var raw_finish_cfg: Variant = _pick(raw, "finishConfig", "finish_config", null)
	if raw_finish_cfg is Dictionary:
		out.finish_config = (raw_finish_cfg as Dictionary).duplicate(true)
	else:
		out.finish_config = base.finish_config.duplicate(true)

	out.extra_fields = base.extra_fields.duplicate(true)
	for k in raw.keys():
		if not (k in KNOWN_PRESET_KEYS):
			var v: Variant = raw[k]
			if v is Dictionary:
				out.extra_fields[k] = (v as Dictionary).duplicate(true)
			elif v is Array:
				out.extra_fields[k] = (v as Array).duplicate(true)
			else:
				out.extra_fields[k] = v

	return out


static func pick_next_variety_show(
	current: PresetTypes.ShowPresetData,
	pool: Array[PresetTypes.ShowPresetData],
	round_index: int,
	rng: DeterministicRng = null
) -> PresetTypes.ShowPresetData:
	var curr := current if current != null else get_default_factory_preset()
	var candidates: Array[PresetTypes.ShowPresetData] = []
	for p in pool:
		if p != null and p.id != curr.id:
			candidates.append(p)

	if not candidates.is_empty():
		var roll: float = rng.next_float() if rng != null else randf()
		var clamped_roll := clampf(roll, 0.0, 0.999999)
		var chosen := candidates[int(floorf(clamped_roll * float(candidates.size())))]
		var cloned := clone_preset(chosen)
		cloned.auto_variety = true
		if curr.siren_mode == "off":
			cloned.siren_mode = "off"
		cloned.emergency_lights_enabled = curr.emergency_lights_enabled
		return cloned

	var fallback := clone_preset(curr)
	var idx: int = absi(round_index)
	fallback.track_style_id = FALLBACK_VARIETY_STYLES[idx % FALLBACK_VARIETY_STYLES.size()]
	fallback.fleet_id = FALLBACK_VARIETY_FLEETS[idx % FALLBACK_VARIETY_FLEETS.size()]
	fallback.lighting_mode = "sunset" if (idx % 3 == 0) else "day"

	var scene_catalog := SceneCatalogLoader.load_catalog()
	if not scene_catalog.locations.is_empty():
		fallback.location_id = scene_catalog.locations[idx % scene_catalog.locations.size()].id
	if not scene_catalog.race_types.is_empty():
		var next_race := scene_catalog.race_types[idx % scene_catalog.race_types.size()]
		fallback.race_type_id = next_race.id
		fallback.start_mode = "show" if next_race.id == "show" else "race"
		fallback.rule_config = next_race.default_rule_config.duplicate(true)
	var fin_pool: Array[SceneCatalogLoader.FinishTypeMeta] = []
	for ft in scene_catalog.finish_types:
		if ft != null and ft.id != FinishControllerRegistry.ENDLESS_FINISH_ID:
			fin_pool.append(ft)
	if not fin_pool.is_empty():
		var next_fin := fin_pool[idx % fin_pool.size()]
		fallback.finish_type_id = next_fin.id
		fallback.finish_config = next_fin.default_finish_config.duplicate(true)

	fallback.auto_variety = true
	fallback.physics.lighting_mode = fallback.lighting_mode
	return fallback


static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	return parsed as Dictionary if parsed is Dictionary else {}


static func _pick(d: Dictionary, camel: String, snake: String, fallback: Variant) -> Variant:
	if d.has(camel):
		return d[camel]
	if d.has(snake):
		return d[snake]
	return fallback


static func _to_int(val: Variant, fallback: int, lo: int, hi: int) -> int:
	if val is int:
		return clampi(val as int, lo, hi)
	if val is float:
		var f := val as float
		if is_finite(f):
			return clampi(roundi(f), lo, hi)
	return clampi(fallback, lo, hi)


static func _to_float(val: Variant, fallback: float, lo: float, hi: float) -> float:
	if val is float:
		var f := val as float
		return clampf(f, lo, hi) if is_finite(f) else clampf(fallback, lo, hi)
	if val is int:
		return clampf(float(val as int), lo, hi)
	return clampf(fallback, lo, hi)


static func _to_bool(val: Variant, fallback: bool) -> bool:
	if val is bool:
		return val as bool
	return fallback


static func _to_clean_string(val: Variant, fallback: String, max_len: int) -> String:
	if not (val is String):
		return fallback
	var s := (val as String).strip_edges()
	if s.length() > max_len:
		s = s.substr(0, max_len)
	return s


static func _sanitize_hex(val: Variant, fallback: String) -> String:
	if not (val is String):
		return fallback
	var s := (val as String).strip_edges()
	if s.length() != 7 or not s.begins_with("#"):
		return fallback
	for i in range(1, 7):
		var code := s.unicode_at(i)
		var is_digit := code >= 48 and code <= 57
		var is_upper := code >= 65 and code <= 70
		var is_lower := code >= 97 and code <= 102
		if not (is_digit or is_upper or is_lower):
			return fallback
	return s.to_upper()


static func _migrate_camera_mode(raw: Variant, fallback: String) -> Dictionary:
	if raw is String:
		var s := (raw as String).strip_edges()
		if s == "action":
			return {"mode": "auto"}
		if s == "broadcast":
			return {"mode": "tv"}
		if s == "spin":
			return {"mode": "custom", "motion": "orbit", "orbitSpeed": 0.45}
		if s == "orbit":
			return {"mode": "custom", "motion": "orbit", "orbitSpeed": 0.0}
		if s in DomainTypes.CAMERA_MODES:
			return {"mode": s}
	return {"mode": fallback if fallback in DomainTypes.CAMERA_MODES else "auto"}


static func _sanitize_custom_track(d: Dictionary, base: PresetTypes.CustomTrackData) -> PresetTypes.CustomTrackData:
	var ref := base if base != null else PresetTypes.CustomTrackData.new()
	var out := PresetTypes.CustomTrackData.new()
	out.slopes = _to_int(d.get("slopes", ref.slopes), ref.slopes, 0, 10)
	out.straights = _to_int(d.get("straights", ref.straights), ref.straights, 0, 10)
	out.hills = _to_int(d.get("hills", ref.hills), ref.hills, 0, 10)
	out.jumps = _to_int(d.get("jumps", ref.jumps), ref.jumps, 0, 10)
	out.loops = _to_int(d.get("loops", ref.loops), ref.loops, 0, 10)
	out.turns = _to_int(d.get("turns", ref.turns), ref.turns, 0, 10)
	out.helixes = _to_int(d.get("helixes", ref.helixes), ref.helixes, 0, 10)
	out.boosters = _to_int(d.get("boosters", ref.boosters), ref.boosters, 0, 10)
	out.length_meters = _to_int(_pick(d, "lengthMeters", "length_meters", ref.length_meters), ref.length_meters, 100, 1000)
	out.ocean_jump = _to_int(_pick(d, "oceanJump", "ocean_jump", ref.ocean_jump), ref.ocean_jump, 0, 10)
	var raw_elev := _to_clean_string(_pick(d, "elevationProfile", "elevation_profile", ref.elevation_profile), ref.elevation_profile, 24)
	if raw_elev in ["any", "downhill", "rolling", "flat"]:
		out.elevation_profile = raw_elev
	else:
		out.elevation_profile = "any"
	return out


static func _migrate_track_style_id(raw: String) -> String:
	var s := raw.strip_edges()
	match s:
		"anything", "endless-no-finish":
			return "mixed"
		"show-jumping", "jumps-slopes", "base-jump", "sky-jump":
			return "hill-jumps"
		"grand-flow", "alpine-drift":
			return "flow"
		"stunt-park", "mega-loop":
			return "stunts"
		"mixed", "hill-jumps", "stunts", "flow", "twisty", "highway", "custom":
			return s
		_:
			return "mixed"


static func _migrate_finish_type_id(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	if s == "ocean-splash":
		return FinishControllerRegistry.DEFAULT_FINISH_ID
	if s == "endless":
		return FinishControllerRegistry.ENDLESS_FINISH_ID
	return s


static func _sanitize_custom_camera(d: Dictionary, base: PresetTypes.CustomCameraRigData) -> PresetTypes.CustomCameraRigData:
	var ref := base if base != null else PresetTypes.CustomCameraRigData.new()
	var out := PresetTypes.CustomCameraRigData.new()
	var raw_anchor: Variant = d.get("anchor", ref.anchor)
	out.anchor = str(raw_anchor) if (raw_anchor is String and str(raw_anchor) in VALID_CAMERA_ANCHORS) else ref.anchor
	var raw_motion: Variant = d.get("motion", ref.motion)
	out.motion = str(raw_motion) if (raw_motion is String and str(raw_motion) in VALID_CAMERA_MOTIONS) else ref.motion
	out.side = _to_float(d.get("side", ref.side), ref.side, -18.0, 18.0)
	out.height = _to_float(d.get("height", ref.height), ref.height, 1.5, 24.0)
	out.back = _to_float(d.get("back", ref.back), ref.back, -16.0, 24.0)
	out.fov = _to_float(d.get("fov", ref.fov), ref.fov, 28.0, 78.0)
	out.orbit_speed = _to_float(_pick(d, "orbitSpeed", "orbit_speed", ref.orbit_speed), ref.orbit_speed, -2.0, 2.0)
	out.look_ahead = _to_float(_pick(d, "lookAhead", "look_ahead", ref.look_ahead), ref.look_ahead, 0.0, 18.0)
	return out


const ALLOWED_SLOT_FIELD_MODES := {
	"chassis": ["fixed", "random-all", "random-racers", "random-emergency"],
	"paintHex": ["fixed", "random-all"],
	"accentHex": ["fixed", "random-all"],
	"windowTintHex": ["fixed", "random-all"],
	"livery": ["fixed", "random-all", "random-styled"],
	"wheels": ["fixed", "random-all"],
	"hasSunroof": ["fixed", "random-all"],
	"lightbar": ["fixed", "random-all", "random-active"],
	"sirenKind": ["fixed", "random-all", "random-active", "match-lightbar"],
	"weightBias": ["fixed", "random-all"],
	"gripBias": ["fixed", "random-all"],
	"downforceBias": ["fixed", "random-all"],
}


static func _sanitize_field_modes(raw_modes: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw_modes is Dictionary):
		return out
	var src := raw_modes as Dictionary
	for key in ALLOWED_SLOT_FIELD_MODES.keys():
		if not src.has(key):
			continue
		var val: Variant = src.get(key)
		if val is String and str(val) != "fixed" and str(val) in (ALLOWED_SLOT_FIELD_MODES[key] as Array):
			out[key] = str(val)
	return out


static func _sanitize_fleet_slots(
	raw_slots: Variant,
	base_slots: Array[PresetTypes.CustomFleetSlotData]
) -> Array[PresetTypes.CustomFleetSlotData]:
	var out: Array[PresetTypes.CustomFleetSlotData] = []
	var seen_driver := false
	if raw_slots is Array:
		for item in raw_slots as Array:
			if not (item is Dictionary):
				continue
			var d := item as Dictionary
			var slot := PresetTypes.CustomFleetSlotData.new()
			var ch: Variant = d.get("chassis", "apex-proto")
			slot.chassis = str(ch) if (ch is String and str(ch) in DomainTypes.CHASSIS_IDS) else "apex-proto"
			slot.paint_hex = _sanitize_hex(_pick(d, "paintHex", "paint_hex", "#0E72ED"), "#0E72ED")
			slot.accent_hex = _sanitize_hex(_pick(d, "accentHex", "accent_hex", "#FFFFFF"), "#FFFFFF")
			var liv: Variant = d.get("livery", "clean")
			slot.livery = str(liv) if (liv is String and str(liv) in DomainTypes.LIVERY_IDS) else "clean"
			var wh: Variant = d.get("wheels", "chrome-5spoke")
			slot.wheels = str(wh) if (wh is String and str(wh) in CarPresets.WHEEL_IDS) else "chrome-5spoke"
			slot.window_tint_hex = _sanitize_hex(_pick(d, "windowTintHex", "window_tint_hex", "#0F1B2E"), "#0F1B2E")
			slot.has_sunroof = bool(_pick(d, "hasSunroof", "has_sunroof", false))
			slot.weight_bias = _to_float(_pick(d, "weightBias", "weight_bias", 0.5), 0.5, 0.0, 1.0)
			slot.grip_bias = _to_float(_pick(d, "gripBias", "grip_bias", 0.5), 0.5, 0.0, 1.0)
			slot.downforce_bias = _to_float(_pick(d, "downforceBias", "downforce_bias", 0.5), 0.5, 0.0, 1.0)
			var lb: Variant = d.get("lightbar", "none")
			slot.lightbar = str(lb) if (lb is String and str(lb) in DomainTypes.LIGHTBAR_KINDS) else "none"
			var sk: Variant = _pick(d, "sirenKind", "siren_kind", "none")
			slot.siren_kind = str(sk) if (sk is String and str(sk) in DomainTypes.SIREN_KINDS) else "none"
			slot.name = _to_clean_string(d.get("name", ""), "", 32)
			var want_driver := bool(_pick(d, "isDriver", "is_driver", false))
			if want_driver and not seen_driver:
				slot.is_driver = true
				seen_driver = true
			else:
				slot.is_driver = false
			slot.field_modes = _sanitize_field_modes(_pick(d, "fieldModes", "field_modes", {}))
			out.append(slot)
			if out.size() >= 16:
				break
		return out

	for s in base_slots:
		if s != null:
			var cloned := PresetTypes.CustomFleetSlotData.new().from_dict(s.to_dict())
			if cloned.is_driver and not seen_driver:
				seen_driver = true
			else:
				cloned.is_driver = false
			cloned.field_modes = _sanitize_field_modes(cloned.field_modes)
			out.append(cloned)
			if out.size() >= 16:
				break
	return out


static func _sanitize_physics(
	raw_phys: Dictionary,
	base_phys: PresetTypes.PhysicsConfigData,
	sim_speed: float,
	lighting_mode: String
) -> PresetTypes.PhysicsConfigData:
	var ref := PhysicsConfig.clone_config(base_phys)
	if not raw_phys.is_empty():
		ref.gravity = _to_float(raw_phys.get("gravity", ref.gravity), ref.gravity, 6.0, 32.0)
		ref.car_weight = _to_float(_pick(raw_phys, "carWeight", "car_weight", ref.car_weight), ref.car_weight, 0.5, 2.0)
		ref.rolling_resistance = _to_float(_pick(raw_phys, "rollingResistance", "rolling_resistance", ref.rolling_resistance), ref.rolling_resistance, 0.1, 2.5)
		ref.air_drag = _to_float(_pick(raw_phys, "airDrag", "air_drag", ref.air_drag), ref.air_drag, 0.1, 2.5)
		ref.downforce = _to_float(raw_phys.get("downforce", ref.downforce), ref.downforce, 0.0, 2.5)
		ref.crest_grip = _to_float(_pick(raw_phys, "crestGrip", "crest_grip", ref.crest_grip), ref.crest_grip, 0.0, 25.0)
		ref.lateral_damping = _to_float(_pick(raw_phys, "lateralDamping", "lateral_damping", ref.lateral_damping), ref.lateral_damping, 0.2, 3.0)
		ref.side_slide_scale = _to_float(_pick(raw_phys, "sideSlideScale", "side_slide_scale", ref.side_slide_scale), ref.side_slide_scale, 0.0, 1.0)
		ref.edge_avoidance = _to_float(_pick(raw_phys, "edgeAvoidance", "edge_avoidance", ref.edge_avoidance), ref.edge_avoidance, 0.0, 1.5)
		ref.bounce_restitution = _to_float(_pick(raw_phys, "bounceRestitution", "bounce_restitution", ref.bounce_restitution), ref.bounce_restitution, 0.05, 0.85)
		ref.angular_damping = _to_float(_pick(raw_phys, "angularDamping", "angular_damping", ref.angular_damping), ref.angular_damping, 0.1, 2.5)
		ref.flip_prevention = _to_float(_pick(raw_phys, "flipPrevention", "flip_prevention", ref.flip_prevention), ref.flip_prevention, 0.0, 1.0)
		ref.rail_height = _to_float(_pick(raw_phys, "railHeight", "rail_height", ref.rail_height), ref.rail_height, 0.25, 1.0)
		ref.rail_vault_threshold = _to_float(_pick(raw_phys, "railVaultThreshold", "rail_vault_threshold", ref.rail_vault_threshold), ref.rail_vault_threshold, 5.0, 25.0)
		ref.prevent_fall_off_track = _to_bool(_pick(raw_phys, "preventFallOffTrack", "prevent_fall_off_track", ref.prevent_fall_off_track), ref.prevent_fall_off_track)
		ref.booster_strength = _to_float(_pick(raw_phys, "boosterStrength", "booster_strength", ref.booster_strength), ref.booster_strength, 0.5, 1.6)
		ref.rubber_banding = _to_float(_pick(raw_phys, "rubberBanding", "rubber_banding", ref.rubber_banding), ref.rubber_banding, 0.0, 1.0)
		ref.min_car_speed = _to_float(_pick(raw_phys, "minCarSpeed", "min_car_speed", ref.min_car_speed), ref.min_car_speed, 0.0, 18.0)
		ref.track_lanes = _to_int(_pick(raw_phys, "trackLanes", "track_lanes", ref.track_lanes), ref.track_lanes, 1, 10)
		ref.transparent_track = _to_bool(_pick(raw_phys, "transparentTrack", "transparent_track", ref.transparent_track), ref.transparent_track)
		ref.transparent_loops = _to_bool(_pick(raw_phys, "transparentLoops", "transparent_loops", ref.transparent_loops), ref.transparent_loops)
		ref.transparent_rails = _to_bool(_pick(raw_phys, "transparentRails", "transparent_rails", ref.transparent_rails), ref.transparent_rails)
		ref.camera_side = _to_float(_pick(raw_phys, "cameraSide", "camera_side", ref.camera_side), ref.camera_side, -18.0, 18.0)
		ref.camera_height = _to_float(_pick(raw_phys, "cameraHeight", "camera_height", ref.camera_height), ref.camera_height, 1.5, 24.0)
		ref.camera_back = _to_float(_pick(raw_phys, "cameraBack", "camera_back", ref.camera_back), ref.camera_back, -16.0, 24.0)
		ref.visual_exposure = _to_float(_pick(raw_phys, "visualExposure", "visual_exposure", ref.visual_exposure), ref.visual_exposure, 0.7, 1.8)
		ref.visual_sun_intensity = _to_float(_pick(raw_phys, "visualSunIntensity", "visual_sun_intensity", ref.visual_sun_intensity), ref.visual_sun_intensity, 0.6, 3.2)
		ref.visual_ambient_intensity = _to_float(_pick(raw_phys, "visualAmbientIntensity", "visual_ambient_intensity", ref.visual_ambient_intensity), ref.visual_ambient_intensity, 0.5, 2.2)
		ref.visual_reflection = _to_float(_pick(raw_phys, "visualReflection", "visual_reflection", ref.visual_reflection), ref.visual_reflection, 0.0, 1.5)
		ref.visual_car_metalness = _to_float(_pick(raw_phys, "visualCarMetalness", "visual_car_metalness", ref.visual_car_metalness), ref.visual_car_metalness, 0.0, 0.85)
		ref.visual_car_roughness = _to_float(_pick(raw_phys, "visualCarRoughness", "visual_car_roughness", ref.visual_car_roughness), ref.visual_car_roughness, 0.12, 0.85)
		ref.visual_car_clearcoat = _to_float(_pick(raw_phys, "visualCarClearcoat", "visual_car_clearcoat", ref.visual_car_clearcoat), ref.visual_car_clearcoat, 0.0, 1.0)
		ref.visual_track_opacity = _to_float(_pick(raw_phys, "visualTrackOpacity", "visual_track_opacity", ref.visual_track_opacity), ref.visual_track_opacity, 0.15, 0.85)
		ref.visual_bloom = _to_float(_pick(raw_phys, "visualBloom", "visual_bloom", ref.visual_bloom), ref.visual_bloom, 0.0, 0.6)
		ref.visual_track_color = _sanitize_hex(_pick(raw_phys, "visualTrackColor", "visual_track_color", ref.visual_track_color), ref.visual_track_color)
		ref.visual_ocean_color = _sanitize_hex(_pick(raw_phys, "visualOceanColor", "visual_ocean_color", ref.visual_ocean_color), ref.visual_ocean_color)
		ref.visual_sky_color = _sanitize_hex(_pick(raw_phys, "visualSkyColor", "visual_sky_color", ref.visual_sky_color), ref.visual_sky_color)

	ref.sim_speed = sim_speed
	ref.lighting_mode = lighting_mode
	return PhysicsConfig.sanitize_existing(ref)


static func _sanitize_locked_seed(val: Variant, fallback: Variant) -> Variant:
	if val == null:
		return null
	if val is int:
		return val if (val as int) > 0 else null
	if val is float:
		var f := val as float
		if is_finite(f) and f > 0.0:
			return int(floorf(f))
		return null
	return fallback


static func _sanitize_tags(val: Variant, fallback: Array[String]) -> Array[String]:
	var out: Array[String] = []
	if val is Array:
		for item in val as Array:
			if item is String:
				var s := (item as String).strip_edges()
				if not s.is_empty():
					out.append(s.substr(0, 24))
					if out.size() >= 8:
						break
		return out
	for t in fallback:
		out.append(t)
	return out
