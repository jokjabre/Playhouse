class_name BoosterGateHazard extends HazardDef
## Plug-and-play motorized 1-lane booster gate hazard ("booster_gate").
## Archetype: "surface_zone" (non-cutout). Places compact twin-wheel power
## booster arches hugging one rail lane—preferentially feeding directly into
## upcoming open_edge hazards for high-risk/high-reward slingshot duels.

const KIND: String = "booster_gate"
const SEG_LEN_M: float = 5.2
const MAX_AVG_CURV: float = 0.024


func _init() -> void:
	id = KIND
	clear_pad = 0.0
	soft_pad = 0.0


func get_archetype() -> String:
	return "surface_zone"


func is_cutout() -> bool:
	return false


func get_display_label() -> String:
	return "Boosters"


func get_chip_color() -> String:
	return "sky"


func get_broken_side_bit(_h: SimTypes.TrackHazardData = null) -> int:
	return 0


static func _avg_abs_curvature(
	samples: Array[SimTypes.TrackSampleData],
	lo_idx: int,
	s_start: float,
	s_end: float
) -> float:
	var sum: float = 0.0
	var count: int = 0
	for i in range(lo_idx, samples.size()):
		var smp := samples[i]
		if smp.s < s_start:
			continue
		if smp.s > s_end:
			break
		sum += absf(smp.curvature_lateral)
		count += 1
	if count == 0:
		return 0.0
	return sum / float(count)


static func _try_place_booster(
	course: SimTypes.TrackCourseData,
	lo_idx: int,
	min_s: float,
	max_s: float,
	cand_s: float,
	seg_len: float,
	side: int,
	base_hw: float,
	lane_w: float,
	avoid_s: float,
	avoid_radius: float,
	rng: DeterministicRng
) -> bool:
	var cand_end: float = cand_s + seg_len
	if cand_s < min_s or cand_end > max_s:
		return false
	if not HazardDef.is_span_valid(course.samples, lo_idx, cand_s, cand_end, base_hw, true, avoid_s, avoid_radius):
		return false
	if HazardDef.overlaps_existing(course.hazards, cand_s - 4.0, cand_end + 4.0):
		return false
	if _avg_abs_curvature(course.samples, lo_idx, cand_s, cand_end) > MAX_AVG_CURV:
		return false

	var h := SimTypes.TrackHazardData.new()
	h.kind = KIND
	h.side = -1 if side < 0 else 1
	h.s_start = cand_s
	h.s_end = cand_end
	if h.side < 0:
		h.lat_left = -base_hw + 0.04
		h.lat_right = h.lat_left + lane_w
	else:
		h.lat_right = base_hw - 0.04
		h.lat_left = h.lat_right - lane_w
	h.severity = clampf(0.55 + rng.next_float() * 0.45, 0.5, 1.0)
	h.edge_seed = rng.next_int(1, 0x7FFFFFF)
	course.hazards.append(h)
	return true


func place_on_course(
	course: SimTypes.TrackCourseData,
	lo_idx: int,
	min_s: float,
	max_s: float,
	base_hw: float,
	car_width_meters: float,
	hazard_intensity: int,
	seed_val: int,
	avoid_s: float,
	avoid_radius: float
) -> int:
	if hazard_intensity <= 0:
		return 0
	var full_w: float = base_hw * 2.0
	var car_w: float = TrackGeometry.clamp_car_width(car_width_meters)
	var lane_w: float = clampf(car_w * 1.65, 1.35, minf(1.85, full_w * 0.42))
	if full_w < lane_w + car_w * 0.85:
		return 0

	var rng := DeterministicRng.new((seed_val ^ 0x3C8B2F1) & 0xFFFFFFFF)
	var placed: int = 0

	# Pass 1: Risk/reward synergy—feed a 1-lane booster directly into upcoming open_edge hazards.
	var max_synergy: int = maxi(1, hazard_intensity / 3)
	var synergy_count: int = 0
	var existing_count: int = course.hazards.size()
	for i in range(existing_count):
		if synergy_count >= max_synergy:
			break
		var hz := course.hazards[i]
		if hz.kind != OpenEdgeHazard.KIND or hz.side == 0:
			continue
		if hz.s_start < min_s or hz.s_start > max_s:
			continue
		var lead_gap: float = lerpf(4.2, 7.0, rng.next_float())
		var cand_s: float = hz.s_start - SEG_LEN_M - lead_gap
		if _try_place_booster(
			course, lo_idx, min_s, max_s, cand_s, SEG_LEN_M, hz.side, base_hw, lane_w, avoid_s, avoid_radius, rng
		):
			placed += 1
			synergy_count += 1

	# Pass 2: Straights & gentle corner approaches, alternating rail sides.
	var t_int: float = float(hazard_intensity - 1) / 9.0
	var base_gap: float = lerpf(58.0, 18.0, t_int)
	var cur_s: float = min_s + lerpf(8.0, 3.0, t_int) + rng.next_float() * 7.0
	var last_side: int = -1 if rng.next_float() < 0.5 else 1

	while cur_s + SEG_LEN_M < max_s:
		var side: int = -last_side
		var placed_here: bool = false
		for step in range(3):
			var cand_s: float = cur_s + float(step) * 4.5
			if _try_place_booster(
				course, lo_idx, min_s, max_s, cand_s, SEG_LEN_M, side, base_hw, lane_w, avoid_s, avoid_radius, rng
			):
				placed += 1
				last_side = side
				cur_s = cand_s + SEG_LEN_M + base_gap * (0.65 + rng.next_float() * 0.7)
				placed_here = true
				break
		if not placed_here:
			cur_s += 8.0 + rng.next_float() * 6.0

	return placed
