class_name SceneCatalogLoader extends RefCounted
## Cached loader and lookup helper for v4 contracts/scene-catalog.json
## (mirrored at res://assets/contracts/scene-catalog.json).
## Pure RefCounted — safe in headless tests, Android TV, and Web WASM.

const DEFAULT_CATALOG_PATH: String = "res://assets/contracts/scene-catalog.json"
const DEFAULT_LOCATION_ID: String = "over-sea"
const DEFAULT_RACE_TYPE_ID: String = "race"
const DEFAULT_FINISH_TYPE_ID: String = "water-splash"
const ENDLESS_FINISH_TYPE_ID: String = "none"

const BINDING_NATIVE: String = "native"
const BINDING_ADAPTIVE: String = "adaptive"
const BINDING_NONE: String = "none"


class TopologyMeta extends RefCounted:
	var id: String = "sprint"
	var name: String = "Sprint"
	var traits: PackedStringArray = PackedStringArray()
	var default_elevation: String = "downhill"
	var description: String = ""


class TrackStyleMeta extends RefCounted:
	var id: String = "mixed"
	var name: String = "Mixed"
	var subtitle: String = ""
	var badge: String = ""
	var traits: PackedStringArray = PackedStringArray()
	var auto_camera_bias: Dictionary = {}


class LengthBucketMeta extends RefCounted:
	var id: String = "medium"
	var name: String = "Medium"
	var min_meters: int = 240
	var max_meters: int = 440
	var default_meters: int = 340


class WidthBucketMeta extends RefCounted:
	var id: String = "wide"
	var name: String = "Wide"
	var min_lanes: int = 7
	var max_lanes: int = 10
	var default_lanes: int = 7


class ElevationMeta extends RefCounted:
	var id: String = "downhill"
	var name: String = "Downhill"
	var description: String = ""


class ChassisTagMeta extends RefCounted:
	var id: String = "racer"
	var name: String = "Racer"
	var chassis: PackedStringArray = PackedStringArray()


class LocationMeta extends RefCounted:
	var id: String = DEFAULT_LOCATION_ID
	var name: String = "Over Sea"
	var category: String = "open"
	var capabilities: PackedStringArray = PackedStringArray()
	var default_lighting: String = "day"
	var allowed_topologies: Variant = "any"
	var allowed_elevations: Variant = "any"
	var max_width: String = "wide"
	var recommended_finishes: PackedStringArray = PackedStringArray()
	var auto_camera_bias: Dictionary = {}

	func has_capability(cap: String) -> bool:
		if cap.is_empty():
			return false
		return cap in capabilities


## Alias matching v4 Stage terminology cleanly.
class StageMeta extends LocationMeta:
	pass


class RaceTypeMeta extends RefCounted:
	var id: String = DEFAULT_RACE_TYPE_ID
	var name: String = "Pack Race"
	var topology: String = "sprint"
	var supports_manual_drive: bool = true
	var envelope: Dictionary = {}
	var cast_groups: Array = []
	var placement: String = "centered-grid"
	var start_state: String = "standing"
	var takeoff: String = "simultaneous"
	var boundaries: String = "inherit"
	var oob: String = "respawn"
	var collisions: String = "standard-bounce"
	var hazards: String = "none"
	var finish_trigger: String = "cross-line"
	var periodic_elimination: String = "none"
	var round_end: String = "all-done"
	var scoring: String = "race-order"
	var camera_focus: String = "pack-or-player"
	var auto_camera_bias: Dictionary = {}
	var hud: PackedStringArray = PackedStringArray()
	var default_rule_config: Dictionary = {}
	var tunables: Array = []


## Alias matching v4 Event terminology cleanly.
class EventMeta extends RaceTypeMeta:
	pass


class FinishTypeMeta extends RefCounted:
	var id: String = DEFAULT_FINISH_TYPE_ID
	var name: String = "Water Splash"
	var tier: String = "natural"
	var traits: PackedStringArray = PackedStringArray()
	var native_capability: String = ""
	var adaptive_rig_id: String = ""
	var default_finish_config: Dictionary = {}


class SceneCatalogData extends RefCounted:
	var schema_version: int = 4
	var topologies: Array[TopologyMeta] = []
	var track_styles: Array[TrackStyleMeta] = []
	var length_buckets: Array[LengthBucketMeta] = []
	var width_buckets: Array[WidthBucketMeta] = []
	var elevations: Array[ElevationMeta] = []
	var chassis_tags: Array[ChassisTagMeta] = []
	var locations: Array[LocationMeta] = []
	var race_types: Array[RaceTypeMeta] = []
	var finish_types: Array[FinishTypeMeta] = []

	var _topologies_by_id: Dictionary[String, TopologyMeta] = {}
	var _styles_by_id: Dictionary[String, TrackStyleMeta] = {}
	var _chassis_tags_by_id: Dictionary[String, ChassisTagMeta] = {}
	var _locations_by_id: Dictionary[String, LocationMeta] = {}
	var _race_types_by_id: Dictionary[String, RaceTypeMeta] = {}
	var _finish_types_by_id: Dictionary[String, FinishTypeMeta] = {}
	var _length_order_ids: PackedStringArray = PackedStringArray()
	var _width_order_ids: PackedStringArray = PackedStringArray()

	func rebuild_indexes() -> void:
		_topologies_by_id.clear()
		for t in topologies:
			if t != null and not t.id.is_empty():
				_topologies_by_id[t.id] = t
		_styles_by_id.clear()
		for s in track_styles:
			if s != null and not s.id.is_empty():
				_styles_by_id[s.id] = s
		_chassis_tags_by_id.clear()
		for ct in chassis_tags:
			if ct != null and not ct.id.is_empty():
				_chassis_tags_by_id[ct.id] = ct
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
		_length_order_ids.clear()
		for lb in length_buckets:
			if lb != null and not lb.id.is_empty():
				_length_order_ids.append(lb.id)
		_width_order_ids.clear()
		for wb in width_buckets:
			if wb != null and not wb.id.is_empty():
				_width_order_ids.append(wb.id)

	func get_topology(topo_id: String) -> TopologyMeta:
		if _topologies_by_id.has(topo_id):
			return _topologies_by_id[topo_id]
		return _topologies_by_id.get("sprint", topologies[0] if not topologies.is_empty() else null)

	func get_track_style(style_id: String) -> TrackStyleMeta:
		if _styles_by_id.has(style_id):
			return _styles_by_id[style_id]
		return _styles_by_id.get("mixed", track_styles[0] if not track_styles.is_empty() else null)

	func has_track_style(style_id: String) -> bool:
		return _styles_by_id.has(style_id)

	func get_length_order_ids() -> PackedStringArray:
		return _length_order_ids

	func get_width_order_ids() -> PackedStringArray:
		return _width_order_ids

	func get_length_bucket_for_meters(meters: float) -> LengthBucketMeta:
		for lb in length_buckets:
			if lb != null and meters >= float(lb.min_meters) and meters <= float(lb.max_meters):
				return lb
		if length_buckets.is_empty():
			return null
		if meters < float(length_buckets[0].min_meters):
			return length_buckets[0]
		return length_buckets[length_buckets.size() - 1]

	func get_width_bucket_for_lanes(lanes: int) -> WidthBucketMeta:
		for wb in width_buckets:
			if wb != null and lanes >= wb.min_lanes and lanes <= wb.max_lanes:
				return wb
		if width_buckets.is_empty():
			return null
		if lanes < width_buckets[0].min_lanes:
			return width_buckets[0]
		return width_buckets[width_buckets.size() - 1]

	func get_chassis_ids_for_tag(tag_id: String) -> PackedStringArray:
		if _chassis_tags_by_id.has(tag_id):
			return _chassis_tags_by_id[tag_id].chassis
		return PackedStringArray()

	func get_chassis_tags_for_chassis(chassis_id: String) -> PackedStringArray:
		var out := PackedStringArray()
		for ct in chassis_tags:
			if ct != null and ct.chassis.has(chassis_id):
				out.append(ct.id)
		if out.is_empty():
			return CarPresets.get_chassis_tags(chassis_id)
		return out

	func get_location(location_id: String) -> LocationMeta:
		if _locations_by_id.has(location_id):
			return _locations_by_id[location_id]
		return _locations_by_id.get(DEFAULT_LOCATION_ID, locations[0] if not locations.is_empty() else null)

	func get_stage(stage_id: String) -> StageMeta:
		return get_location(stage_id) as StageMeta

	func get_race_type(race_type_id: String) -> RaceTypeMeta:
		if _race_types_by_id.has(race_type_id):
			return _race_types_by_id[race_type_id]
		return _race_types_by_id.get(DEFAULT_RACE_TYPE_ID, race_types[0] if not race_types.is_empty() else null)

	func get_event(event_id: String) -> EventMeta:
		return get_race_type(event_id) as EventMeta

	func get_finish_type(finish_type_id: String) -> FinishTypeMeta:
		var key := _normalize_finish_lookup_id(finish_type_id)
		if _finish_types_by_id.has(key):
			return _finish_types_by_id[key]
		return _finish_types_by_id.get(DEFAULT_FINISH_TYPE_ID, finish_types[0] if not finish_types.is_empty() else null)

	func get_finish(finish_id: String) -> FinishTypeMeta:
		return get_finish_type(finish_id)

	func has_location(location_id: String) -> bool:
		return _locations_by_id.has(location_id)

	func has_race_type(race_type_id: String) -> bool:
		return _race_types_by_id.has(race_type_id)

	func has_finish_type(finish_type_id: String) -> bool:
		return _finish_types_by_id.has(_normalize_finish_lookup_id(finish_type_id))

	static func _normalize_finish_lookup_id(finish_id: String) -> String:
		if finish_id == "ocean-splash":
			return "water-splash"
		if finish_id == "endless":
			return "none"
		return finish_id

	func resolve_finish_binding(location_id: String, finish_type_id: String) -> String:
		var fin := get_finish_type(finish_type_id)
		if fin == null or fin.id == ENDLESS_FINISH_TYPE_ID:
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
	var sv: Variant = raw.get("schemaVersion", 4)
	if sv is int:
		catalog.schema_version = maxi(1, sv as int)
	elif sv is float and is_finite(sv as float):
		catalog.schema_version = maxi(1, roundi(sv as float))

	var raw_topos: Variant = raw.get("topologies", [])
	if raw_topos is Array:
		for item in raw_topos as Array:
			if item is Dictionary:
				var t := _parse_topology(item as Dictionary)
				if t != null:
					catalog.topologies.append(t)

	var raw_styles: Variant = raw.get("trackStyles", [])
	if raw_styles is Array:
		for item in raw_styles as Array:
			if item is Dictionary:
				var s := _parse_track_style(item as Dictionary)
				if s != null:
					catalog.track_styles.append(s)

	var raw_lengths: Variant = raw.get("lengthBuckets", [])
	if raw_lengths is Array:
		for item in raw_lengths as Array:
			if item is Dictionary:
				var lb := _parse_length_bucket(item as Dictionary)
				if lb != null:
					catalog.length_buckets.append(lb)

	var raw_widths: Variant = raw.get("widthBuckets", [])
	if raw_widths is Array:
		for item in raw_widths as Array:
			if item is Dictionary:
				var wb := _parse_width_bucket(item as Dictionary)
				if wb != null:
					catalog.width_buckets.append(wb)

	var raw_elevs: Variant = raw.get("elevations", [])
	if raw_elevs is Array:
		for item in raw_elevs as Array:
			if item is Dictionary:
				var em := _parse_elevation(item as Dictionary)
				if em != null:
					catalog.elevations.append(em)

	var raw_ctags: Variant = raw.get("chassisTags", [])
	if raw_ctags is Array:
		for item in raw_ctags as Array:
			if item is Dictionary:
				var ct := _parse_chassis_tag(item as Dictionary)
				if ct != null:
					catalog.chassis_tags.append(ct)

	var raw_stages: Variant = raw.get("stages", raw.get("locations", []))
	if raw_stages is Array:
		for item in raw_stages as Array:
			if item is Dictionary:
				var loc := _parse_location(item as Dictionary)
				if loc != null:
					catalog.locations.append(loc)

	var raw_events: Variant = raw.get("events", raw.get("raceTypes", []))
	if raw_events is Array:
		for item in raw_events as Array:
			if item is Dictionary:
				var rt := _parse_race_type(item as Dictionary)
				if rt != null:
					catalog.race_types.append(rt)

	var raw_finishes: Variant = raw.get("finishes", raw.get("finishTypes", []))
	if raw_finishes is Array:
		for item in raw_finishes as Array:
			if item is Dictionary:
				var ft := _parse_finish_type(item as Dictionary)
				if ft != null:
					catalog.finish_types.append(ft)

	var fallback := create_default_catalog()
	if catalog.topologies.is_empty():
		catalog.topologies = fallback.topologies
	if catalog.track_styles.is_empty():
		catalog.track_styles = fallback.track_styles
	if catalog.length_buckets.is_empty():
		catalog.length_buckets = fallback.length_buckets
	if catalog.width_buckets.is_empty():
		catalog.width_buckets = fallback.width_buckets
	if catalog.elevations.is_empty():
		catalog.elevations = fallback.elevations
	if catalog.chassis_tags.is_empty():
		catalog.chassis_tags = fallback.chassis_tags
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
	catalog.schema_version = 4

	var t_sprint := TopologyMeta.new()
	t_sprint.id = "sprint"
	t_sprint.name = "Sprint"
	t_sprint.traits = PackedStringArray(["ribbon", "has-finish", "single-run"])
	t_sprint.default_elevation = "downhill"
	catalog.topologies.append(t_sprint)

	var t_circuit := TopologyMeta.new()
	t_circuit.id = "circuit"
	t_circuit.name = "Circuit"
	t_circuit.traits = PackedStringArray(["ribbon", "has-finish", "looping"])
	t_circuit.default_elevation = "rolling"
	catalog.topologies.append(t_circuit)

	var t_endless := TopologyMeta.new()
	t_endless.id = "endless"
	t_endless.name = "Endless"
	t_endless.traits = PackedStringArray(["ribbon", "infinite"])
	t_endless.default_elevation = "rolling"
	catalog.topologies.append(t_endless)

	var style_mixed := TrackStyleMeta.new()
	style_mixed.id = "mixed"
	style_mixed.name = "Mixed"
	style_mixed.traits = PackedStringArray(["has-jumps", "has-loops", "has-turns", "has-gaps"])
	catalog.track_styles.append(style_mixed)

	var style_flow := TrackStyleMeta.new()
	style_flow.id = "flow"
	style_flow.name = "Flow"
	style_flow.traits = PackedStringArray(["has-turns", "continuous-road", "high-speed"])
	catalog.track_styles.append(style_flow)

	for spec in [
		["short", "Short", 120, 240, 190],
		["medium", "Medium", 240, 440, 340],
		["long", "Long", 440, 650, 540],
		["marathon", "Marathon", 650, 1000, 800],
	]:
		var lb := LengthBucketMeta.new()
		lb.id = spec[0]
		lb.name = spec[1]
		lb.min_meters = spec[2]
		lb.max_meters = spec[3]
		lb.default_meters = spec[4]
		catalog.length_buckets.append(lb)

	for spec in [
		["single", "Single", 1, 1, 1],
		["narrow", "Narrow", 2, 3, 3],
		["medium", "Medium", 4, 6, 5],
		["wide", "Wide", 7, 10, 7],
	]:
		var wb := WidthBucketMeta.new()
		wb.id = spec[0]
		wb.name = spec[1]
		wb.min_lanes = spec[2]
		wb.max_lanes = spec[3]
		wb.default_lanes = spec[4]
		catalog.width_buckets.append(wb)

	for id_name in [["downhill", "Downhill"], ["rolling", "Rolling"], ["flat", "Flat"]]:
		var em := ElevationMeta.new()
		em.id = id_name[0]
		em.name = id_name[1]
		catalog.elevations.append(em)

	for tag_spec in [
		["racer", "Racer", PackedStringArray(["twin-mill", "apex-proto", "baja-gt"])],
		["police", "Police", PackedStringArray(["police-cruiser"])],
		["emergency", "Emergency", PackedStringArray(["police-cruiser", "fire-truck", "ambulance"])],
		["heavy", "Heavy", PackedStringArray(["monster-truck", "fire-truck", "santa-camper"])],
	]:
		var ct := ChassisTagMeta.new()
		ct.id = tag_spec[0]
		ct.name = tag_spec[1]
		ct.chassis = tag_spec[2]
		catalog.chassis_tags.append(ct)

	var over_sea := StageMeta.new()
	over_sea.id = DEFAULT_LOCATION_ID
	over_sea.name = "Over Sea"
	over_sea.category = "open"
	over_sea.capabilities = PackedStringArray(["open-water", "sky-open"])
	over_sea.default_lighting = "day"
	over_sea.recommended_finishes = PackedStringArray(["water-splash", "photoshoot-stop", "shelf-slot", "none"])
	catalog.locations.append(over_sea)

	var race := EventMeta.new()
	race.id = "race"
	race.name = "Pack Race"
	race.topology = "sprint"
	race.envelope = {"finish": "not [none]", "defaultFinish": "water-splash", "carCount": "1..16"}
	race.hud = PackedStringArray(["standard"])
	catalog.race_types.append(race)

	var show := EventMeta.new()
	show.id = "show"
	show.name = "Spotlight Show"
	show.topology = "sprint"
	show.takeoff = "one-by-one"
	show.camera_focus = "active-solo"
	show.envelope = {"finish": "not [none]", "defaultFinish": "water-splash", "carCount": "1..16"}
	show.default_rule_config = {"staggeredSolo": true}
	show.hud = PackedStringArray(["standard"])
	catalog.race_types.append(show)

	var circuit := EventMeta.new()
	circuit.id = "circuit"
	circuit.name = "Circuit Race"
	circuit.topology = "circuit"
	circuit.finish_trigger = "n-laps"
	circuit.envelope = {
		"trackStyle": "any(continuous-road)",
		"length": "short..marathon",
		"width": "narrow..",
		"elevation": ["rolling", "flat"],
		"finish": "any",
		"defaultFinish": "water-splash",
		"carCount": "2..16",
	}
	circuit.default_rule_config = {"laps": 3}
	circuit.hud = PackedStringArray(["standard", "lap-counter"])
	catalog.race_types.append(circuit)

	var endless := EventMeta.new()
	endless.id = "endless"
	endless.name = "Endless Run"
	endless.topology = "endless"
	endless.finish_trigger = "never"
	endless.round_end = "never"
	endless.envelope = {"finish": "none", "defaultFinish": "none", "carCount": "1..16"}
	endless.hud = PackedStringArray(["standard"])
	catalog.race_types.append(endless)

	var splash := FinishTypeMeta.new()
	splash.id = "water-splash"
	splash.name = "Water Splash"
	splash.tier = "natural"
	splash.traits = PackedStringArray(["chaotic", "launch-endcap"])
	splash.native_capability = "open-water"
	splash.adaptive_rig_id = "water-canister"
	catalog.finish_types.append(splash)

	var photo := FinishTypeMeta.new()
	photo.id = "photoshoot-stop"
	photo.name = "Photoshoot Stop"
	photo.tier = "assisted"
	photo.traits = PackedStringArray(["clean-stop", "display"])
	photo.adaptive_rig_id = "photoshoot-pad"
	catalog.finish_types.append(photo)

	var shelf := FinishTypeMeta.new()
	shelf.id = "shelf-slot"
	shelf.name = "Collector Shelf"
	shelf.tier = "scripted"
	shelf.traits = PackedStringArray(["clean-stop", "display", "launch-endcap"])
	shelf.adaptive_rig_id = "shelf-slot"
	catalog.finish_types.append(shelf)

	var none_fin := FinishTypeMeta.new()
	none_fin.id = "none"
	none_fin.name = "No Finish"
	none_fin.tier = "natural"
	catalog.finish_types.append(none_fin)

	catalog.rebuild_indexes()
	return catalog


static func _parse_topology(d: Dictionary) -> TopologyMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var t := TopologyMeta.new()
	t.id = id_str
	t.name = _clean_str(d.get("name", id_str))
	t.traits = _to_string_array(d.get("traits", []))
	t.default_elevation = _clean_str(d.get("defaultElevation", "downhill"))
	t.description = _clean_str(d.get("description", ""))
	return t


static func _parse_track_style(d: Dictionary) -> TrackStyleMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var s := TrackStyleMeta.new()
	s.id = id_str
	s.name = _clean_str(d.get("name", id_str))
	s.subtitle = _clean_str(d.get("subtitle", ""))
	s.badge = _clean_str(d.get("badge", ""))
	s.traits = _to_string_array(d.get("traits", []))
	var bias_v: Variant = d.get("autoCameraBias", {})
	s.auto_camera_bias = (bias_v as Dictionary).duplicate(true) if bias_v is Dictionary else {}
	return s


static func _parse_length_bucket(d: Dictionary) -> LengthBucketMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var lb := LengthBucketMeta.new()
	lb.id = id_str
	lb.name = _clean_str(d.get("name", id_str))
	lb.min_meters = int(round(float(d.get("minMeters", 240))))
	lb.max_meters = int(round(float(d.get("maxMeters", 440))))
	lb.default_meters = int(round(float(d.get("defaultMeters", 340))))
	return lb


static func _parse_width_bucket(d: Dictionary) -> WidthBucketMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var wb := WidthBucketMeta.new()
	wb.id = id_str
	wb.name = _clean_str(d.get("name", id_str))
	wb.min_lanes = int(round(float(d.get("minLanes", 1))))
	wb.max_lanes = int(round(float(d.get("maxLanes", 10))))
	wb.default_lanes = int(round(float(d.get("defaultLanes", 7))))
	return wb


static func _parse_elevation(d: Dictionary) -> ElevationMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var em := ElevationMeta.new()
	em.id = id_str
	em.name = _clean_str(d.get("name", id_str))
	em.description = _clean_str(d.get("description", ""))
	return em


static func _parse_chassis_tag(d: Dictionary) -> ChassisTagMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var ct := ChassisTagMeta.new()
	ct.id = id_str
	ct.name = _clean_str(d.get("name", id_str))
	ct.chassis = _to_string_array(d.get("chassis", []))
	return ct


static func _parse_location(d: Dictionary) -> StageMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var loc := StageMeta.new()
	loc.id = id_str
	loc.name = _clean_str(d.get("name", id_str))
	loc.category = _clean_str(d.get("category", "open"))
	loc.capabilities = _to_string_array(d.get("capabilities", []))
	loc.default_lighting = _clean_str(d.get("defaultLighting", d.get("default_lighting", "day")))
	loc.allowed_topologies = d.get("allowedTopologies", "any")
	loc.allowed_elevations = d.get("allowedElevations", "any")
	loc.max_width = _clean_str(d.get("maxWidth", "wide"))
	loc.recommended_finishes = _to_string_array(d.get("recommendedFinishes", d.get("recommended_finishes", [])))
	var bias_v: Variant = d.get("autoCameraBias", {})
	loc.auto_camera_bias = (bias_v as Dictionary).duplicate(true) if bias_v is Dictionary else {}
	return loc


static func _parse_race_type(d: Dictionary) -> EventMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var rt := EventMeta.new()
	rt.id = id_str
	rt.name = _clean_str(d.get("name", id_str))
	rt.topology = _clean_str(d.get("topology", "sprint"))
	var manual_v: Variant = d.get("supportsManualDrive", d.get("supports_manual_drive", true))
	rt.supports_manual_drive = bool(manual_v) if manual_v is bool else true
	var env_v: Variant = d.get("envelope", {})
	rt.envelope = (env_v as Dictionary).duplicate(true) if env_v is Dictionary else {}
	var cg_v: Variant = d.get("castGroups", [])
	rt.cast_groups = (cg_v as Array).duplicate(true) if cg_v is Array else []
	rt.placement = _clean_str(d.get("placement", "centered-grid"))
	rt.start_state = _clean_str(d.get("startState", "standing"))
	rt.takeoff = _clean_str(d.get("takeoff", "simultaneous"))
	rt.boundaries = _clean_str(d.get("boundaries", "inherit"))
	rt.oob = _clean_str(d.get("oob", "respawn"))
	rt.collisions = _clean_str(d.get("collisions", "standard-bounce"))
	rt.hazards = _clean_str(d.get("hazards", "none"))
	rt.finish_trigger = _clean_str(d.get("finishTrigger", "cross-line"))
	rt.periodic_elimination = _clean_str(d.get("periodicElimination", "none"))
	rt.round_end = _clean_str(d.get("roundEnd", "all-done"))
	rt.scoring = _clean_str(d.get("scoring", "race-order"))
	rt.camera_focus = _clean_str(d.get("cameraFocus", "pack-or-player"))
	var bias_v: Variant = d.get("autoCameraBias", {})
	rt.auto_camera_bias = (bias_v as Dictionary).duplicate(true) if bias_v is Dictionary else {}
	rt.hud = _to_string_array(d.get("hud", ["standard"]))
	var cfg_v: Variant = d.get("defaultRuleConfig", d.get("default_rule_config", {}))
	rt.default_rule_config = (cfg_v as Dictionary).duplicate(true) if cfg_v is Dictionary else {}
	var tun_v: Variant = d.get("tunables", [])
	rt.tunables = (tun_v as Array).duplicate(true) if tun_v is Array else []
	return rt


static func _parse_finish_type(d: Dictionary) -> FinishTypeMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var ft := FinishTypeMeta.new()
	ft.id = id_str
	ft.name = _clean_str(d.get("name", id_str))
	ft.tier = _clean_str(d.get("tier", "natural"))
	ft.traits = _to_string_array(d.get("traits", []))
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
