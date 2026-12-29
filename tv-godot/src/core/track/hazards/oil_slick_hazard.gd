class_name OilSlickHazard extends HazardDef
## Plug-and-play glossy oil / wax slick hazard ("oil_slick").
## Archetype: "surface_zone" (non-cutout). Places 1-2 lane iridescent puddles
## hugging curve apexes or alternating across straights so packs weave, clip,
## fishtail, and recover on-screen instead of dying or running single-file.

const KIND: String = "oil_slick"
const CURVE_APEX_THRESH: float = 0.010


func _init() -> void:
	id = KIND
	clear_pad = 0.0
	soft_pad = 0.0


func get_archetype() -> String:
	return "surface_zone"


func is_cutout() -> bool:
	return false


func get_display_label() -> String:
	return "Oil Slicks"


func get_chip_color() -> String:
	return "sun"


func get_broken_side_bit(_h: SimTypes.TrackHazardData = null) -> int:
	return 0


static func _avg_curvature(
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
	if hazard_intensity <= 0:
		return 0
	var full_w: float = base_hw * 2.0
	var car_w: float = TrackGeometry.clamp_car_width(car_width_meters)
	var min_dry_w: float = maxf(car_w * 1.45, 1.35)
	var max_slick_w: float = minf(2.90, minf(full_w * 0.54, full_w - min_dry_w))
	if max_slick_w < 1.25:
		return 0

	var rng := DeterministicRng.new((seed_val ^ 0x4D9E2A7) & 0xFFFFFFFF)
	var t_int: float = float(hazard_intensity - 1) / 9.0
	var base_gap: float = lerpf(56.0, 17.0, t_int)
	var cur_s: float = min_s + lerpf(12.0, 4.0, t_int) + rng.next_float() * 8.0
	var lo_bound: float = -base_hw + 0.14
	var hi_bound: float = base_hw - 0.14
	var placed: int = 0
	var slot_cursor: int = rng.next_int(0, 2)

	while cur_s + 5.0 < max_s:
		var seg_len: float = lerpf(4.8, 7.6, rng.next_float())
		var slick_w: float = clampf(car_w * lerpf(1.70, 2.50, rng.next_float()), 1.25, max_slick_w)
		var chosen_s: float = -1.0
		for step in range(3):
			var cand_s: float = cur_s + float(step) * 4.5
			var cand_end: float = cand_s + seg_len
			if cand_end > max_s:
				break
			if not HazardDef.is_span_valid(course.samples, lo_idx, cand_s, cand_end, base_hw, true, avoid_s, avoid_radius):
				continue
			if HazardDef.overlaps_existing(course.hazards, cand_s - 4.0, cand_end + 4.0):
				continue
			chosen_s = cand_s
			break

		if chosen_s < 0.0:
			cur_s += 8.0 + rng.next_float() * 6.0
			continue

		var s_end: float = chosen_s + seg_len
		var avg_c: float = _avg_curvature(course.samples, lo_idx, chosen_s, s_end)
		var lat_left: float = 0.0
		var lat_right: float = 0.0
		var side: int = 0
		if absf(avg_c) >= CURVE_APEX_THRESH:
			var apex_side: int = 1 if avg_c > 0.0 else -1
			if apex_side < 0:
				lat_left = lo_bound + 0.10
				lat_right = lat_left + slick_w
				side = -1
			else:
				lat_right = hi_bound - 0.10
				lat_left = lat_right - slick_w
				side = 1
		else:
			var lane_slot: int = (slot_cursor + rng.next_int(0, 1)) % 3
			slot_cursor = (slot_cursor + 1) % 3
			if lane_slot == 0:
				lat_left = lo_bound + rng.next_float() * 0.22
				lat_right = lat_left + slick_w
				side = -1
			elif lane_slot == 1:
				lat_left = -slick_w * 0.5
				lat_right = slick_w * 0.5
				side = 0
			else:
				lat_right = hi_bound - rng.next_float() * 0.22
				lat_left = lat_right - slick_w
				side = 1

		lat_left = maxf(lo_bound, lat_left)
		lat_right = minf(hi_bound, lat_right)

		var h := SimTypes.TrackHazardData.new()
		h.kind = KIND
		h.side = side
		h.s_start = chosen_s
		h.s_end = s_end
		h.lat_left = lat_left
		h.lat_right = lat_right
		h.severity = clampf(0.55 + rng.next_float() * 0.45, 0.5, 1.0)
		h.edge_seed = rng.next_int(1, 0x7FFFFFF)
		course.hazards.append(h)
		placed += 1
		cur_s = s_end + base_gap * (0.65 + rng.next_float() * 0.7)

	return placed
