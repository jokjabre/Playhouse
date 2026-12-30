class_name TrackPresets extends RefCounted
## Catalog-backed track style, elevation, and fallback custom track helpers.

const NAME_ADJECTIVES: Array[String] = [
	"Skyline",
	"Sunbeam",
	"Cloudburst",
	"Horizon",
	"Zephyr",
	"Golden",
	"Bluebird",
	"Cascade",
	"Alpine",
	"Breezy",
	"Starlight",
	"Canyon",
]

const NAME_NOUNS: Array[String] = [
	"Coaster",
	"Gravity Run",
	"Downhill",
	"Sky Chute",
	"Express",
	"Ridge Dive",
	"Plunge",
	"Speedway",
	"Flow Park",
	"Splashway",
]

const FEATURE_KINDS: PackedStringArray = [
	"steep-plunge",
	"long-straight",
	"camelback-hills",
	"show-jump-series",
	"jump-combo",
	"sweeping-turn",
	"s-chicane",
	"descending-helix",
	"loop-combo",
	"fast-straight",
]


class CoursePresetMeta extends RefCounted:
	var id: String = "mixed"
	var name: String = ""
	var subtitle: String = ""
	var badge: String = ""

	func _init(p_id: String = "mixed", p_name: String = "", p_subtitle: String = "", p_badge: String = "") -> void:
		id = p_id
		name = p_name
		subtitle = p_subtitle
		badge = p_badge


static func get_fallback_custom_track() -> SceneTypes.CustomTrackData:
	var cfg := SceneTypes.CustomTrackData.new()
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and not cat.defaults.track.is_empty():
		cfg.from_dict(cat.defaults.track)
	return cfg


static func get_course_presets() -> Array[CoursePresetMeta]:
	var result: Array[CoursePresetMeta] = []
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null:
		for ts in cat.track_styles:
			if ts != null:
				result.append(CoursePresetMeta.new(ts.id, ts.name, ts.subtitle, ts.badge))
	if result.is_empty():
		result.append(CoursePresetMeta.new("mixed", "Mixed", "", "All-Round"))
	return result


const LOOP_FREE_STYLES: PackedStringArray = [
	"hill-jumps",
	"flow",
	"twisty",
	"highway",
	"slide-run",
]


static func normalize_style_id(style_id: String) -> String:
	var trimmed := style_id.strip_edges()
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and cat.has_track_style(trimmed):
		return trimmed
	return "mixed"


static func is_loop_free_style(style_id: String) -> bool:
	return normalize_style_id(style_id) in LOOP_FREE_STYLES


static func normalize_elevation_profile(elevation_profile: String) -> String:
	var trimmed := elevation_profile.strip_edges()
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and cat.has_elevation(trimmed):
		return trimmed
	return "downhill"


static func find_course_preset(style_id: String) -> CoursePresetMeta:
	var normalized := normalize_style_id(style_id)
	var presets := get_course_presets()
	for p in presets:
		if p.id == normalized:
			return p
	return presets[0]


static func pick_weighted(items: Array, rng: DeterministicRng) -> Variant:
	if items.is_empty():
		return null
	var total: float = 0.0
	for entry in items:
		var w: float = float(entry.get("weight", 0.0)) if entry is Dictionary else float(entry[1])
		total += maxf(0.0, w)
	if total <= 0.0:
		var first = items[0]
		return first.get("item") if first is Dictionary else first[0]
	var roll: float = rng.next_float() * total
	for entry in items:
		var w: float = float(entry.get("weight", 0.0)) if entry is Dictionary else float(entry[1])
		roll -= maxf(0.0, w)
		if roll <= 0.0:
			return entry.get("item") if entry is Dictionary else entry[0]
	var last = items[items.size() - 1]
	return last.get("item") if last is Dictionary else last[0]


static func pick_weighted_arrays(items: PackedStringArray, weights: PackedFloat64Array, rng: DeterministicRng) -> String:
	var count: int = mini(items.size(), weights.size())
	if count <= 0:
		return ""
	var total: float = 0.0
	for i in range(count):
		total += maxf(0.0, weights[i])
	if total <= 0.0:
		return items[0]
	var roll: float = rng.next_float() * total
	for i in range(count):
		roll -= maxf(0.0, weights[i])
		if roll <= 0.0:
			return items[i]
	return items[count - 1]
