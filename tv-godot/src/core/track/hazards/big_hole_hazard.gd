class_name BigHoleHazard extends HazardDef
## Plug-and-play big multi-lane fall-through hole hazard ("hole").
## Guarantees >= MIN_SOLID_LANE_M solid road on at least one side.

const HOLE_KIND: String = "hole"


func _init() -> void:
	id = HOLE_KIND
	clear_pad = 0.56
	soft_pad = 1.05


func is_cutout() -> bool:
	return true


func place_on_course(
	course: SimTypes.TrackCourseData,
	lo_idx: int,
	min_s: float,
	max_s: float,
	base_hw: float,
	lanes: int,
	holes_intensity: int,
	_broken_intensity: int,
	seed_val: int,
	avoid_s: float,
	avoid_radius: float
) -> int:
	if holes_intensity <= 0 or lanes < 3:
		return 0
	var max_w: float = minf(3.8, base_hw * 2.0 - MIN_SOLID_LANE_M - 0.15)
	if max_w < 1.25:
		return 0

	var rng := DeterministicRng.new((seed_val ^ 0x4E81C2D) & 0xFFFFFFFF)
	var t_int: float = float(holes_intensity - 1) / 9.0
	var base_gap: float = lerpf(48.0, 14.0, t_int)
	var cur_s: float = min_s + lerpf(10.0, 3.0, t_int) + rng.next_float() * 10.0
	var placed: int = 0
	var samples := course.samples

	while cur_s + 3.5 < max_s:
		var seg_len: float = 3.2 + rng.next_float() * lerpf(2.2, 3.8, t_int)
		var s_end: float = cur_s + seg_len
		if s_end > max_s:
			break

		if not HazardDef.is_span_valid(samples, lo_idx, cur_s, s_end, base_hw, true, avoid_s, avoid_radius):
			cur_s += 7.0 + rng.next_float() * 6.0
			continue
		if HazardDef.overlaps_existing(course.hazards, cur_s - 3.5, s_end + 3.5):
			cur_s += 6.0 + rng.next_float() * 6.0
			continue

		var hole_w: float = lerpf(1.25, max_w, 0.35 + rng.next_float() * 0.65)
		var inner_min: float = -base_hw + 0.30
		var inner_max: float = base_hw - 0.30
		var span_pos: float = maxf(0.0, (inner_max - inner_min) - hole_w)
		var h_left: float = inner_min + rng.next_float() * span_pos
		var h_right: float = h_left + hole_w

		# Guarantee at least MIN_SOLID_LANE_M solid road on left OR right side.
		var left_solid: float = h_left - (-base_hw)
		var right_solid: float = base_hw - h_right
		if left_solid < MIN_SOLID_LANE_M and right_solid < MIN_SOLID_LANE_M:
			if rng.next_float() < 0.5:
				h_left = -base_hw + MIN_SOLID_LANE_M
				h_right = minf(base_hw - 0.25, h_left + hole_w)
			else:
				h_right = base_hw - MIN_SOLID_LANE_M
				h_left = maxf(-base_hw + 0.25, h_right - hole_w)

		if h_right - h_left >= 1.1:
			var hh := SimTypes.TrackHazardData.new()
			hh.kind = HOLE_KIND
			hh.s_start = cur_s
			hh.s_end = s_end
			hh.lat_left = h_left
			hh.lat_right = h_right
			hh.severity = clampf(0.65 + rng.next_float() * 0.35, 0.5, 1.0)
			hh.edge_seed = rng.next_int(1, 0x7FFFFFF)
			course.hazards.append(hh)
			placed += 1
			cur_s = s_end + base_gap * (0.75 + rng.next_float() * 0.7)
		else:
			cur_s += 7.0 + rng.next_float() * 6.0

	return placed


func get_cutout_span_at(h: SimTypes.TrackHazardData, s: float) -> Vector2:
	if h == null or s < h.s_start or s > h.s_end:
		return Vector2(1.0, -1.0)
	var raw_w: float = h.lat_right - h.lat_left
	if raw_w <= 0.1:
		return Vector2(1.0, -1.0)
	var seg_len: float = maxf(0.05, h.s_end - h.s_start)
	var u: float = clampf((s - h.s_start) / seg_len, 0.0, 1.0)
	var seed_mix: int = h.edge_seed if h.edge_seed != 0 else (int(h.s_start * 131.0) ^ 0x51C3A9)
	var base_c: float = (h.lat_left + h.lat_right) * 0.5
	var base_hw: float = raw_w * 0.5
	# Asymmetric pinched front/back points with jagged angular fracture edges.
	var env: float = pow(maxf(0.0, sin(u * PI)), 0.48)
	var wobble: float = HazardDef.tooth_noise(seed_mix, u, 4.5, 0x1A2B) * raw_w * 0.16
	var jag_l: float = HazardDef.tooth_noise(seed_mix, u, 7.0, 0x3C4D) * base_hw * 0.34
	var jag_r: float = HazardDef.tooth_noise(seed_mix, u, 7.0, 0x5E6F) * base_hw * 0.34
	var hw_l: float = maxf(0.06, base_hw * env + jag_l)
	var hw_r: float = maxf(0.06, base_hw * env + jag_r)
	var cut_l: float = maxf(h.lat_left - 0.18, base_c + wobble - hw_l)
	var cut_r: float = minf(h.lat_right + 0.18, base_c + wobble + hw_r)
	if cut_r <= cut_l + 0.06:
		return Vector2(1.0, -1.0)
	return Vector2(cut_l, cut_r)
