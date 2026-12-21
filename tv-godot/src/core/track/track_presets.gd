class_name TrackPresets extends RefCounted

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

const TRACK_STYLES: Array[String] = [
	"mixed",
	"hill-jumps",
	"stunts",
	"flow",
	"twisty",
	"highway",
	"custom",
]

const ELEVATION_PROFILES: Array[String] = [
	"downhill",
	"rolling",
	"flat",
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
	"booster-straight",
]

const STYLE_ALIASES: Dictionary = {
	"anything": "mixed",
	"show-jumping": "hill-jumps",
	"jumps-slopes": "hill-jumps",
	"sky-jump": "hill-jumps",
	"grand-flow": "flow",
	"alpine-drift": "flow",
	"stunt-park": "stunts",
	"mega-loop": "stunts",
	"base-jump": "mixed",
	"endless-no-finish": "mixed",
}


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


static var _cached_presets: Array[CoursePresetMeta] = []


static func get_fallback_custom_track() -> PresetTypes.CustomTrackData:
	var cfg := PresetTypes.CustomTrackData.new()
	cfg.slopes = 6
	cfg.straights = 5
	cfg.hills = 4
	cfg.jumps = 6
	cfg.loops = 3
	cfg.turns = 5
	cfg.helixes = 2
	cfg.boosters = 4
	cfg.length_meters = 340
	cfg.ocean_jump = 4
	cfg.elevation_profile = "downhill"
	return cfg


static func get_course_presets() -> Array[CoursePresetMeta]:
	if _cached_presets.is_empty():
		_cached_presets = [
			CoursePresetMeta.new(
				"mixed",
				"Mixed",
				"Unscripted seed — hills, jumps, slopes, turns, helixes & loops",
				"All-Round"
			),
			CoursePresetMeta.new(
				"hill-jumps",
				"Hill Jumps",
				"Ski-jump downslopes, camelback hills & big air combos with zero loops",
				"Air & Hills"
			),
			CoursePresetMeta.new(
				"stunts",
				"Stunts",
				"Loop streaks, flywheel boosters & dramatic sky jumps",
				"Loops"
			),
			CoursePresetMeta.new(
				"flow",
				"Flow",
				"Smooth sweeping straights, banked curves & grand spirals with no jumps or loops",
				"Smooth"
			),
			CoursePresetMeta.new(
				"twisty",
				"Twisty",
				"Tight hairpins, high-banked corners & rapid S-chicanes",
				"Drift"
			),
			CoursePresetMeta.new(
				"highway",
				"Highway",
				"Long high-speed straights, gentle wide bends & frequent boosters",
				"Top Speed"
			),
			CoursePresetMeta.new(
				"custom",
				"Custom Mix",
				"Dial sliders for slopes, straights, hills, jumps, loops, curves & elevation",
				"Sliders"
			),
		]
	return _cached_presets


static func normalize_style_id(style_id: String) -> String:
	var trimmed := style_id.strip_edges()
	if trimmed in TRACK_STYLES:
		return trimmed
	if STYLE_ALIASES.has(trimmed):
		return str(STYLE_ALIASES[trimmed])
	return "mixed"


static func normalize_elevation_profile(elevation_profile: String) -> String:
	var trimmed := elevation_profile.strip_edges()
	if trimmed in ELEVATION_PROFILES:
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
