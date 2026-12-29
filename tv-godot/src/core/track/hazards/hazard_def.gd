class_name HazardDef extends RefCounted
## Pure RefCounted base contract for plug-and-play track hazard definitions.
## Lives in core/track/ (deps: core/types, core/math only).
## Register new definitions in HazardRegistry.
## Companion hooks:
##   - Physics effects: HazardPhysics (core/physics/hazard_physics.gd)
##   - Visual geometry: HazardMeshRegistry (rendering/track/hazards/)
##   - AI avoidance:    AiSurvival (core/rules/ai/ai_survival.gd)

const MIN_SOLID_LANE_M: float = 1.42

var id: String = ""
var clear_pad: float = 0.56
var soft_pad: float = 1.05


func get_archetype() -> String:
	return "cutout"


func is_cutout() -> bool:
	return true


func get_display_label() -> String:
	return id.capitalize()


func get_chip_color() -> String:
	return "tangerine"


func get_broken_side_bit(_h: SimTypes.TrackHazardData = null) -> int:
	return 0


func place_on_course(
	_course: SimTypes.TrackCourseData,
	_lo_idx: int,
	_min_s: float,
	_max_s: float,
	_base_hw: float,
	_car_width_meters: float,
	_hazard_intensity: int,
	_seed_val: int,
	_avoid_s: float,
	_avoid_radius: float
) -> int:
	return 0


## Returns Vector2(lat_left, lat_right) of the cutout at `s`,
## or Vector2(1.0, -1.0) (empty) if `s` is outside `[h.s_start, h.s_end]`.
func get_cutout_span_at(_h: SimTypes.TrackHazardData, _s: float) -> Vector2:
	return Vector2(1.0, -1.0)


static func hash01(seed_val: int, idx: int) -> float:
	var x: int = (seed_val ^ (idx * 0x27D4EB2D) ^ 0x165667B1) & 0x7FFFFFFF
	x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0x7FFFFFFF
	x = ((x ^ (x >> 12)) * 0x297A2D39) & 0x7FFFFFFF
	x = (x ^ (x >> 15)) & 0x7FFFFFFF
	return float(x & 0xFFFF) / 65535.0


static func tooth_noise(seed_val: int, u: float, freq: float, salt: int) -> float:
	var scaled: float = u * freq
	var seg: int = int(floor(scaled))
	var frac: float = scaled - float(seg)
	var a: float = hash01(seed_val ^ salt, seg) * 2.0 - 1.0
	var b: float = hash01(seed_val ^ salt, seg + 1) * 2.0 - 1.0
	# Linear interpolation produces crisp angular fracture teeth.
	return lerpf(a, b, frac)


static func is_span_valid(
	samples: Array[SimTypes.TrackSampleData],
	lo_idx: int,
	s_start: float,
	s_end: float,
	base_hw: float,
	require_full_width: bool,
	avoid_s: float,
	avoid_radius: float
) -> bool:
	var n: int = samples.size()
	var pad_s: float = 2.5 if require_full_width else 1.2
	var check_s0: float = s_start - pad_s
	var check_s1: float = s_end + pad_s
	var seen_any := false
	for i in range(lo_idx, n):
		var smp := samples[i]
		if smp.s < check_s0:
			continue
		if smp.s > check_s1:
			break
		seen_any = true
		if smp.is_gap or smp.is_loop or smp.stunt_floor_speed > 0.0:
			return false
		if avoid_s >= 0.0 and avoid_radius > 0.0 and absf(smp.s - avoid_s) < avoid_radius:
			return false
		if require_full_width:
			if smp.half_width < base_hw - 0.05 or absf(smp.width_offset) > 0.05:
				return false
	return seen_any


static func overlaps_existing(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float
) -> bool:
	for h in hazards:
		if s1 >= h.s_start and s0 <= h.s_end:
			return true
	return false
