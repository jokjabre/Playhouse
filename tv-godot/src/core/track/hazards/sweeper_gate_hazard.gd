class_name SweeperGateHazard extends HazardDef
## Plug-and-play deterministic playset sweeper gate hazard ("sweeper_gate").
## Archetype: "mover" (non-cutout). Places an overhead gantry straddling the
## deck with a bright oscillating bumper arm driven purely by sim_time.
## Single source of truth for motion math shared across physics, AI, and rendering.

const KIND: String = "sweeper_gate"
const SLAB_DEPTH_M: float = 1.15
const MAX_AVG_CURV: float = 0.022


func _init() -> void:
	id = KIND
	clear_pad = 0.0
	soft_pad = 0.0


func get_archetype() -> String:
	return "mover"


func is_cutout() -> bool:
	return false


func get_display_label() -> String:
	return "Sweepers"


func get_chip_color() -> String:
	return "red"


func get_broken_side_bit(_h: SimTypes.TrackHazardData = null) -> int:
	return 0


static func get_freq(h: SimTypes.TrackHazardData) -> float:
	return lerpf(1.45, 2.25, clampf(h.severity, 0.0, 1.0))


static func get_arm_width(h: SimTypes.TrackHazardData) -> float:
	return clampf((h.lat_right - h.lat_left) * 0.30, 1.35, 2.25)


static func get_half_travel(h: SimTypes.TrackHazardData) -> float:
	var span: float = h.lat_right - h.lat_left
	var arm_w: float = get_arm_width(h)
	return maxf(0.35, (span - arm_w) * 0.5)


static func compute_center_lat(
	half_travel: float,
	freq: float,
	phase: float,
	sim_time: float,
	corridor_mid: float = 0.0
) -> float:
	return corridor_mid + sin(sim_time * freq + phase) * half_travel


static func get_center_lat_at(h: SimTypes.TrackHazardData, sim_time: float) -> float:
	var corridor_mid: float = (h.lat_left + h.lat_right) * 0.5
	return compute_center_lat(get_half_travel(h), get_freq(h), h.phase, sim_time, corridor_mid)


static func get_velocity_lat_at(h: SimTypes.TrackHazardData, sim_time: float) -> float:
	var ht: float = get_half_travel(h)
	var fr: float = get_freq(h)
	return cos(sim_time * fr + h.phase) * ht * fr


static func get_arm_span_at(h: SimTypes.TrackHazardData, sim_time: float) -> Vector2:
	var c: float = get_center_lat_at(h, sim_time)
	var hw: float = get_arm_width(h) * 0.5
	return Vector2(c - hw, c + hw)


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
	if full_w < maxf(car_w * 3.2, 3.6):
		return 0

	var rng := DeterministicRng.new((seed_val ^ 0x5B2E9C1) & 0xFFFFFFFF)
	var t_int: float = float(hazard_intensity - 1) / 9.0
	var base_gap: float = lerpf(68.0, 24.0, t_int)
	var cur_s: float = min_s + lerpf(16.0, 6.0, t_int) + rng.next_float() * 9.0
	var placed: int = 0

	while cur_s + SLAB_DEPTH_M < max_s:
		var chosen_s: float = -1.0
		for step in range(3):
			var cand_s: float = cur_s + float(step) * 4.5
			var cand_end: float = cand_s + SLAB_DEPTH_M
			if cand_end > max_s:
				break
			if not HazardDef.is_span_valid(course.samples, lo_idx, cand_s, cand_end, base_hw, true, avoid_s, avoid_radius):
				continue
			if HazardDef.overlaps_existing(course.hazards, cand_s - 5.0, cand_end + 5.0):
				continue
			if _avg_abs_curvature(course.samples, lo_idx, cand_s, cand_end) > MAX_AVG_CURV:
				continue
			chosen_s = cand_s
			break

		if chosen_s < 0.0:
			cur_s += 9.0 + rng.next_float() * 6.0
			continue

		var s_end: float = chosen_s + SLAB_DEPTH_M
		var h := SimTypes.TrackHazardData.new()
		h.kind = KIND
		h.side = 0
		h.s_start = chosen_s
		h.s_end = s_end
		h.lat_left = -base_hw + 0.12
		h.lat_right = base_hw - 0.12
		h.severity = clampf(0.25 + rng.next_float() * 0.75, 0.0, 1.0)
		h.phase = rng.next_float() * TAU
		h.edge_seed = rng.next_int(1, 0x7FFFFFF)
		course.hazards.append(h)
		placed += 1
		cur_s = s_end + base_gap * (0.70 + rng.next_float() * 0.65)

	return placed
