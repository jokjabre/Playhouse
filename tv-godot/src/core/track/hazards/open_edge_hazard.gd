class_name OpenEdgeHazard extends HazardDef
## Plug-and-play true open-edge / missing-guardrail hazard ("open_edge").
## Preserves 92-97% of the track deck with a shallow snapped lip so cars can
## still race 2-3 wide while the outer lane stays dangerous. Prefers placing
## on the outside of curves where cornering load pushes packs outward.

const KIND: String = "open_edge"
const OUTER_SAFE_BOUND: float = 12.0
const CURVE_OUTSIDE_THRESH: float = 0.008


func _init() -> void:
	id = KIND
	clear_pad = 0.44
	soft_pad = 0.88


func get_archetype() -> String:
	return "open_edge"


func is_cutout() -> bool:
	return true


func get_display_label() -> String:
	return "Open Edges"


func get_chip_color() -> String:
	return "grape"


func get_broken_side_bit(h: SimTypes.TrackHazardData = null) -> int:
	if h == null:
		return 0
	return h.get_broken_side_bit()


static func _avg_span_curvature(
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
		sum += smp.curvature_lateral
		count += 1
	if count == 0:
		return 0.0
	return sum / float(count)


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
	var car_w: float = TrackGeometry.clamp_car_width(car_width_meters)
	var min_solid_w: float = maxf(car_w * 1.95, MIN_SOLID_LANE_M)
	var full_w: float = base_hw * 2.0
	if hazard_intensity <= 0 or full_w < min_solid_w + 0.30:
		return 0

	var rng := DeterministicRng.new((seed_val ^ 0x619A4B3) & 0xFFFFFFFF)
	var t_int: float = float(hazard_intensity - 1) / 9.0
	var base_gap: float = lerpf(62.0, 14.0, t_int)
	var cur_s: float = min_s + lerpf(10.0, 3.0, t_int) + rng.next_float() * 8.0
	var placed: int = 0
	var last_side: int = 0

	while cur_s + 6.5 < max_s:
		var seg_len: float = lerpf(6.5, 11.0, rng.next_float()) + rng.next_float() * lerpf(1.5, 4.0, t_int)
		# Probe up to 4 candidates and prefer the span with strongest lateral curvature.
		var best_s: float = -1.0
		var best_curv: float = 0.0
		var best_abs_curv: float = -1.0
		for step in range(4):
			var cand_s: float = cur_s + float(step) * 5.5
			var cand_end: float = cand_s + seg_len
			if cand_end > max_s:
				break
			if not HazardDef.is_span_valid(course.samples, lo_idx, cand_s, cand_end, base_hw, true, avoid_s, avoid_radius):
				continue
			if HazardDef.overlaps_existing(course.hazards, cand_s - 4.5, cand_end + 4.5):
				continue
			var avg_c: float = _avg_span_curvature(course.samples, lo_idx, cand_s, cand_end)
			var abs_c: float = absf(avg_c)
			if abs_c > best_abs_curv:
				best_abs_curv = abs_c
				best_curv = avg_c
				best_s = cand_s

		if best_s < 0.0:
			cur_s += 8.0 + rng.next_float() * 6.0
			continue

		var s_end: float = best_s + seg_len
		var side: int = 0
		if best_abs_curv >= CURVE_OUTSIDE_THRESH:
			# Positive curvature_lateral pushes cars toward negative/left lateral (-speed^2 * curv).
			side = -1 if best_curv > 0.0 else 1
		else:
			var flip_prob: float = 0.72 if last_side != 0 else 0.5
			var choose_left: bool = rng.next_float() < (flip_prob if last_side >= 0 else (1.0 - flip_prob))
			side = -1 if choose_left else 1
		last_side = side

		var lip_bite: float = clampf(lerpf(0.08, 0.22, rng.next_float()), 0.08, minf(0.24, full_w * 0.07))
		var h := SimTypes.TrackHazardData.new()
		h.kind = KIND
		h.side = side
		h.s_start = best_s
		h.s_end = s_end
		if side < 0:
			h.lat_left = -base_hw - OUTER_SAFE_BOUND
			h.lat_right = -base_hw + lip_bite
		else:
			h.lat_left = base_hw - lip_bite
			h.lat_right = base_hw + OUTER_SAFE_BOUND
		h.severity = clampf(0.55 + rng.next_float() * 0.45, 0.4, 1.0)
		h.edge_seed = rng.next_int(1, 0x7FFFFFF)
		course.hazards.append(h)
		placed += 1
		cur_s = s_end + base_gap * (0.65 + rng.next_float() * 0.7)

	return placed


func get_cutout_span_at(h: SimTypes.TrackHazardData, s: float) -> Vector2:
	if h == null or h.side == 0 or s < h.s_start or s > h.s_end:
		return Vector2(1.0, -1.0)
	var seg_len: float = maxf(0.05, h.s_end - h.s_start)
	var u: float = clampf((s - h.s_start) / seg_len, 0.0, 1.0)
	var seed_mix: int = h.edge_seed if h.edge_seed != 0 else (int(h.s_start * 131.0) ^ 0x51C3A9)
	var edge_ramp: float = clampf(minf(u / 0.14, (1.0 - u) / 0.14), 0.0, 1.0)
	var jag: float = HazardDef.tooth_noise(seed_mix, u, 8.0, 0x71D3) * 0.03
	if h.side < 0:
		var lip_bite: float = clampf(h.lat_right - (h.lat_left + OUTER_SAFE_BOUND), 0.04, 0.28)
		var base_edge: float = h.lat_right - lip_bite
		var inner_x: float = base_edge + clampf(lip_bite * edge_ramp + jag, 0.0, lip_bite + 0.04)
		return Vector2(-1e4, inner_x)
	var lip_bite_r: float = clampf((h.lat_right - OUTER_SAFE_BOUND) - h.lat_left, 0.04, 0.28)
	var base_edge_r: float = h.lat_left + lip_bite_r
	var inner_xr: float = base_edge_r - clampf(lip_bite_r * edge_ramp + jag, 0.0, lip_bite_r + 0.04)
	return Vector2(inner_xr, 1e4)
