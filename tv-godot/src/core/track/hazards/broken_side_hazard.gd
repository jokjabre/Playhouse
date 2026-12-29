class_name BrokenSideHazard extends HazardDef
## Plug-and-play sheared broken-off track edge hazard ("broken_left" | "broken_right").
## Removes the outer rail/barrier and guarantees >= MIN_SOLID_LANE_M solid road remains.

const LEFT_KIND: String = "broken_left"
const RIGHT_KIND: String = "broken_right"

var is_left_side: bool = true


func _init(p_is_left: bool = true) -> void:
	is_left_side = p_is_left
	id = LEFT_KIND if p_is_left else RIGHT_KIND
	clear_pad = 0.56
	soft_pad = 1.05


func get_archetype() -> String:
	return "open_edge"


func is_cutout() -> bool:
	return true


func get_broken_side_bit() -> int:
	return 1 if is_left_side else 2


## Shared deterministic placer for both left and right broken edges so sides alternate cleanly.
func place_on_course(
	course: SimTypes.TrackCourseData,
	lo_idx: int,
	min_s: float,
	max_s: float,
	base_hw: float,
	car_width_meters: float,
	_holes_intensity: int,
	broken_intensity: int,
	seed_val: int,
	avoid_s: float,
	avoid_radius: float
) -> int:
	# Only the left definition runs the alternating left/right placement pass once per course.
	if not is_left_side:
		return 0
	var car_w: float = TrackGeometry.clamp_car_width(car_width_meters)
	var min_solid_w: float = maxf(car_w * 1.95, MIN_SOLID_LANE_M)
	var min_cut: float = maxf(0.95, car_w * 1.15)
	var full_w: float = base_hw * 2.0
	if broken_intensity <= 0 or full_w < min_solid_w + min_cut:
		return 0

	var rng := DeterministicRng.new((seed_val ^ 0x619A4B3) & 0xFFFFFFFF)
	var t_int: float = float(broken_intensity - 1) / 9.0
	var base_gap: float = lerpf(68.0, 12.0, t_int)
	var cur_s: float = min_s + lerpf(12.0, 3.0, t_int) + rng.next_float() * 10.0
	var placed: int = 0
	var last_side: float = 0.0

	while cur_s + 7.0 < max_s:
		var seg_len: float = lerpf(4.8, 7.2, rng.next_float()) + rng.next_float() * lerpf(2.0, 4.8, t_int)
		var s_end: float = cur_s + seg_len
		if s_end > max_s:
			break
		if not HazardDef.is_span_valid(course.samples, lo_idx, cur_s, s_end, base_hw, true, avoid_s, avoid_radius):
			cur_s += 10.0 + rng.next_float() * 8.0
			continue
		if HazardDef.overlaps_existing(course.hazards, cur_s - 4.5, s_end + 4.5):
			cur_s += 5.0 + rng.next_float() * 4.5
			continue

		var max_cut: float = minf(maxf(3.6, car_w * 4.5), full_w - min_solid_w)
		if max_cut < min_cut:
			break
		var cut_w: float = lerpf(min_cut, max_cut, 0.35 + rng.next_float() * 0.65)
		var choose_left: bool = rng.next_float() < (0.72 if last_side > 0.0 else (0.28 if last_side < 0.0 else 0.5))
		last_side = -1.0 if choose_left else 1.0

		var h := SimTypes.TrackHazardData.new()
		h.kind = LEFT_KIND if choose_left else RIGHT_KIND
		h.s_start = cur_s
		h.s_end = s_end
		if choose_left:
			h.lat_left = -base_hw - 0.5
			h.lat_right = -base_hw + cut_w
		else:
			h.lat_left = base_hw - cut_w
			h.lat_right = base_hw + 0.5
		h.severity = clampf(0.55 + rng.next_float() * 0.45, 0.4, 1.0)
		h.edge_seed = rng.next_int(1, 0x7FFFFFF)
		course.hazards.append(h)
		placed += 1
		cur_s = s_end + base_gap * (0.65 + rng.next_float() * 0.7)

	return placed


func get_cutout_span_at(h: SimTypes.TrackHazardData, s: float) -> Vector2:
	if h == null or s < h.s_start or s > h.s_end:
		return Vector2(1.0, -1.0)
	var seg_len: float = maxf(0.05, h.s_end - h.s_start)
	var u: float = clampf((s - h.s_start) / seg_len, 0.0, 1.0)
	var seed_mix: int = h.edge_seed if h.edge_seed != 0 else (int(h.s_start * 131.0) ^ 0x51C3A9)
	var cut_depth: float = maxf(0.35, h.lat_right - h.lat_left - 0.5)
	var edge_ramp: float = clampf(minf(u / 0.22, (1.0 - u) / 0.22), 0.0, 1.0)
	var core_env: float = lerpf(0.38, 1.0, pow(edge_ramp, 0.7))
	var jag: float = HazardDef.tooth_noise(seed_mix, u, 6.5, 0x71D3) * cut_depth * 0.36
	var jag_hi: float = HazardDef.tooth_noise(seed_mix, u, 13.0, 0x9F17) * cut_depth * 0.16
	var depth_at_u: float = clampf(cut_depth * core_env + jag + jag_hi, 0.28, cut_depth + 0.14)
	if is_left_side:
		return Vector2(h.lat_left, (h.lat_right - cut_depth) + depth_at_u)
	return Vector2((h.lat_left + cut_depth) - depth_at_u, h.lat_right)
