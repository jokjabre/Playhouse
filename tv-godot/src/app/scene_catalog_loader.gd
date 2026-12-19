class_name SceneCatalogLoader extends RefCounted
## Cached loader and lookup helper for contracts/scene-catalog.json
## (mirrored at res://assets/contracts/scene-catalog.json).
## Pure RefCounted — safe in headless tests, Android TV, and Web WASM.

const DEFAULT_CATALOG_PATH: String = "res://assets/contracts/scene-catalog.json"
const DEFAULT_LOCATION_ID: String = "over-sea"
const DEFAULT_RACE_TYPE_ID: String = "race"
const DEFAULT_FINISH_TYPE_ID: String = "ocean-splash"

const BINDING_NATIVE: String = "native"
const BINDING_ADAPTIVE: String = "adaptive"
const BINDING_NONE: String = "none"


class LocationMeta extends RefCounted:
	var id: String = DEFAULT_LOCATION_ID
	var name: String = "Over Sea"
	var category: String = "open"
	var capabilities: PackedStringArray = PackedStringArray()
	var default_lighting: String = "day"
	var recommended_finishes: PackedStringArray = PackedStringArray()

	func has_capability(cap: String) -> bool:
		if cap.is_empty():
			return false
		return cap in capabilities


class RaceTypeMeta extends RefCounted:
	var id: String = DEFAULT_RACE_TYPE_ID
	var name: String = "Pack Race"
	var topology: String = "open-ended"
	var supports_manual_drive: bool = true
	var default_rule_config: Dictionary = {}


class FinishTypeMeta extends RefCounted:
	var id: String = DEFAULT_FINISH_TYPE_ID
	var name: String = "Water Splash"
	var tier: String = "natural"
	var native_capability: String = ""
	var adaptive_rig_id: String = ""
	var default_finish_config: Dictionary = {}


class SceneCatalogData extends RefCounted:
	var schema_version: int = 1
	var locations: Array[LocationMeta] = []
	var race_types: Array[RaceTypeMeta] = []
	var finish_types: Array[FinishTypeMeta] = []

	var _locations_by_id: Dictionary[String, LocationMeta] = {}
	var _race_types_by_id: Dictionary[String, RaceTypeMeta] = {}
	var _finish_types_by_id: Dictionary[String, FinishTypeMeta] = {}

	func rebuild_indexes() -> void:
		_locations_by_id.clear()
		for loc in locations:
			if loc != null and not loc.id.is_empty():
				_locations_by_id[loc.id] = loc
		_race_types_by_id.clear()
		for rt in race_types:
			if rt != null and not rt.id.is_empty():
				_race_types_by_id[rt.id] = rt
		_finish_types_by_id.clear()
		for ft in finish_types:
			if ft != null and not ft.id.is_empty():
				_finish_types_by_id[ft.id] = ft

	func get_location(location_id: String) -> LocationMeta:
		if _locations_by_id.has(location_id):
			return _locations_by_id[location_id]
		return _locations_by_id.get(DEFAULT_LOCATION_ID, locations[0] if not locations.is_empty() else null)

	func get_race_type(race_type_id: String) -> RaceTypeMeta:
		if _race_types_by_id.has(race_type_id):
			return _race_types_by_id[race_type_id]
		return _race_types_by_id.get(DEFAULT_RACE_TYPE_ID, race_types[0] if not race_types.is_empty() else null)

	func get_finish_type(finish_type_id: String) -> FinishTypeMeta:
		if _finish_types_by_id.has(finish_type_id):
			return _finish_types_by_id[finish_type_id]
		return _finish_types_by_id.get(DEFAULT_FINISH_TYPE_ID, finish_types[0] if not finish_types.is_empty() else null)

	func has_location(location_id: String) -> bool:
		return _locations_by_id.has(location_id)

	func has_race_type(race_type_id: String) -> bool:
		return _race_types_by_id.has(race_type_id)

	func has_finish_type(finish_type_id: String) -> bool:
		return _finish_types_by_id.has(finish_type_id)

	func resolve_finish_binding(location_id: String, finish_type_id: String) -> String:
		var fin := get_finish_type(finish_type_id)
		if fin == null:
			return BINDING_NONE
		var loc := get_location(location_id)
		if not fin.native_capability.is_empty() and loc != null and loc.has_capability(fin.native_capability):
			return BINDING_NATIVE
		if not fin.adaptive_rig_id.is_empty():
			return BINDING_ADAPTIVE
		return BINDING_NONE


static var _cached_catalog: SceneCatalogData = null
static var _cached_path: String = ""


static func load_catalog(path: String = DEFAULT_CATALOG_PATH, use_cache: bool = true) -> SceneCatalogData:
	if use_cache and _cached_catalog != null and _cached_path == path:
		return _cached_catalog

	var parsed := _read_json_dict(path)
	var catalog: SceneCatalogData
	if parsed.is_empty():
		catalog = create_default_catalog()
	else:
		catalog = parse_catalog_dict(parsed)

	if use_cache:
		_cached_catalog = catalog
		_cached_path = path
	return catalog


static func resolve_finish_binding(
	location_id: String,
	finish_type_id: String,
	catalog: SceneCatalogData = null
) -> String:
	var active_catalog := catalog if catalog != null else load_catalog()
	return active_catalog.resolve_finish_binding(location_id, finish_type_id)


static func parse_catalog_dict(raw: Dictionary) -> SceneCatalogData:
	var catalog := SceneCatalogData.new()
	var sv: Variant = raw.get("schemaVersion", 1)
	if sv is int:
		catalog.schema_version = maxi(1, sv as int)
	elif sv is float and is_finite(sv as float):
		catalog.schema_version = maxi(1, roundi(sv as float))

	var raw_locations: Variant = raw.get("locations", [])
	if raw_locations is Array:
		for item in raw_locations as Array:
			if item is Dictionary:
				var loc := _parse_location(item as Dictionary)
				if loc != null:
					catalog.locations.append(loc)

	var raw_races: Variant = raw.get("raceTypes", [])
	if raw_races is Array:
		for item in raw_races as Array:
			if item is Dictionary:
				var rt := _parse_race_type(item as Dictionary)
				if rt != null:
					catalog.race_types.append(rt)

	var raw_finishes: Variant = raw.get("finishTypes", [])
	if raw_finishes is Array:
		for item in raw_finishes as Array:
			if item is Dictionary:
				var ft := _parse_finish_type(item as Dictionary)
				if ft != null:
					catalog.finish_types.append(ft)

	if catalog.locations.is_empty() or catalog.race_types.is_empty() or catalog.finish_types.is_empty():
		var fallback := create_default_catalog()
		if catalog.locations.is_empty():
			catalog.locations = fallback.locations
		if catalog.race_types.is_empty():
			catalog.race_types = fallback.race_types
		if catalog.finish_types.is_empty():
			catalog.finish_types = fallback.finish_types

	catalog.rebuild_indexes()
	return catalog


static func create_default_catalog() -> SceneCatalogData:
	var catalog := SceneCatalogData.new()
	catalog.schema_version = 1

	var over_sea := LocationMeta.new()
	over_sea.id = DEFAULT_LOCATION_ID
	over_sea.name = "Over Sea"
	over_sea.category = "open"
	over_sea.capabilities = PackedStringArray(["open-water", "sky-open"])
	over_sea.default_lighting = "day"
	over_sea.recommended_finishes = PackedStringArray(["ocean-splash", "endless"])
	catalog.locations.append(over_sea)

	var race := RaceTypeMeta.new()
	race.id = "race"
	race.name = "Pack Race"
	race.topology = "open-ended"
	race.supports_manual_drive = true
	race.default_rule_config = {}
	catalog.race_types.append(race)

	var show := RaceTypeMeta.new()
	show.id = "show"
	show.name = "Spotlight Show"
	show.topology = "open-ended"
	show.supports_manual_drive = true
	show.default_rule_config = {"staggeredSolo": true}
	catalog.race_types.append(show)

	var splash := FinishTypeMeta.new()
	splash.id = "ocean-splash"
	splash.name = "Water Splash"
	splash.tier = "natural"
	splash.native_capability = "open-water"
	splash.adaptive_rig_id = "water-canister"
	splash.default_finish_config = {}
	catalog.finish_types.append(splash)

	var endless := FinishTypeMeta.new()
	endless.id = "endless"
	endless.name = "Endless Run"
	endless.tier = "natural"
	endless.native_capability = ""
	endless.adaptive_rig_id = ""
	endless.default_finish_config = {}
	catalog.finish_types.append(endless)

	catalog.rebuild_indexes()
	return catalog


static func _parse_location(d: Dictionary) -> LocationMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var loc := LocationMeta.new()
	loc.id = id_str
	loc.name = _clean_str(d.get("name", id_str))
	loc.category = _clean_str(d.get("category", "open"))
	loc.capabilities = _to_string_array(d.get("capabilities", []))
	loc.default_lighting = _clean_str(d.get("defaultLighting", d.get("default_lighting", "day")))
	loc.recommended_finishes = _to_string_array(d.get("recommendedFinishes", d.get("recommended_finishes", [])))
	return loc


static func _parse_race_type(d: Dictionary) -> RaceTypeMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var rt := RaceTypeMeta.new()
	rt.id = id_str
	rt.name = _clean_str(d.get("name", id_str))
	rt.topology = _clean_str(d.get("topology", "open-ended"))
	var manual_v: Variant = d.get("supportsManualDrive", d.get("supports_manual_drive", true))
	rt.supports_manual_drive = bool(manual_v) if manual_v is bool else true
	var cfg_v: Variant = d.get("defaultRuleConfig", d.get("default_rule_config", {}))
	rt.default_rule_config = (cfg_v as Dictionary).duplicate(true) if cfg_v is Dictionary else {}
	return rt


static func _parse_finish_type(d: Dictionary) -> FinishTypeMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var ft := FinishTypeMeta.new()
	ft.id = id_str
	ft.name = _clean_str(d.get("name", id_str))
	ft.tier = _clean_str(d.get("tier", "natural"))
	ft.native_capability = _clean_str(d.get("nativeCapability", d.get("native_capability", "")))
	ft.adaptive_rig_id = _clean_str(d.get("adaptiveRigId", d.get("adaptive_rig_id", "")))
	var cfg_v: Variant = d.get("defaultFinishConfig", d.get("default_finish_config", {}))
	ft.default_finish_config = (cfg_v as Dictionary).duplicate(true) if cfg_v is Dictionary else {}
	return ft


static func _clean_str(val: Variant) -> String:
	if val is String:
		return (val as String).strip_edges()
	return ""


static func _to_string_array(val: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if val is Array:
		for item in val as Array:
			if item is String:
				var s := (item as String).strip_edges()
				if not s.is_empty():
					out.append(s)
	return out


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
