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

const BASE_JUMP_ADJECTIVES: Array[String] = [
	"Splash Cliff",
	"Turbo Wave",
	"Sky Dive",
	"Big Plunge",
	"Ocean Rocket",
	"Sunburst",
	"Mega Chute",
	"Cannonball",
]

const TRACK_STYLES: Array[String] = [
	"anything",
	"show-jumping",
	"jumps-slopes",
	"grand-flow",
	"stunt-park",
	"base-jump",
	"custom",
	"endless-no-finish",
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
	"mega-loop": "stunt-park",
	"sky-jump": "jumps-slopes",
	"alpine-drift": "grand-flow",
}


class CoursePresetMeta extends RefCounted:
	var id: String = "anything"
	var name: String = ""
	var subtitle: String = ""
	var badge: String = ""

	func _init(p_id: String = "anything", p_name: String = "", p_subtitle: String = "", p_badge: String = "") -> void:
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
	return cfg


static func get_course_presets() -> Array[CoursePresetMeta]:
	if _cached_presets.is_empty():
		_cached_presets = [
			CoursePresetMeta.new(
				"anything",
				"Anything Goes",
				"Pure unscripted seed — loops, jumps, slopes, straights & helixes in any order",
				"Pure Seed"
			),
			CoursePresetMeta.new(
				"show-jumping",
				"Show-Jumping",
				"Engineered ski-jump downslopes & flowing hills for silky wheel-first landings",
				"Slope Jumps"
			),
			CoursePresetMeta.new(
				"jumps-slopes",
				"Jumps & Hills",
				"Big sky jumps, rolling camelback slopes, long chutes & surprise combos",
				"Air & Flow"
			),
			CoursePresetMeta.new(
				"grand-flow",
				"Alpine Flow",
				"Long sweeping downhill straights, banked S-curves & grand spirals",
				"Scenic"
			),
			CoursePresetMeta.new(
				"stunt-park",
				"Stunt & Loops",
				"Higher chance of multi-loop streaks, boosters & dramatic sky jumps",
				"Stunts"
			),
			CoursePresetMeta.new(
				"base-jump",
				"Base Jump",
				"Fast straight downhill plunge with occasional loop & soaring ocean splash",
				"Ocean Plunge"
			),
			CoursePresetMeta.new(
				"custom",
				"Custom Mix",
				"Dial sliders for slopes, straights, hills, jumps, loops, curves & launch ramp",
				"Sliders"
			),
			CoursePresetMeta.new(
				"endless-no-finish",
				"Endless Track",
				"Infinite sky coaster generated on the fly with no water and no finish line",
				"No Finish"
			),
		]
	return _cached_presets


static func normalize_style_id(style_id: String) -> String:
	var trimmed := style_id.strip_edges()
	if trimmed in TRACK_STYLES:
		return trimmed
	if STYLE_ALIASES.has(trimmed):
		return str(STYLE_ALIASES[trimmed])
	return "anything"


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
