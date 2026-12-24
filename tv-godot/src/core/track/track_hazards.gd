class_name TrackHazards extends RefCounted
## Pure RefCounted deterministic post-pass placing road holes (small potholes &
## multi-lane fall-through openings) and sheared broken-off track sides on a course,
## plus zero-allocation runtime queries for physics, airborne landing, mesh cutouts,
## and AI lookahead.

const MIN_SOLID_LANE_M: float = 1.42
const HOLE_SALT: int = 0x2B917E3
const BROKEN_SALT: int = 0x7F3D195


static func apply_hazards(
	course: SimTypes.TrackCourseData,
	sample_start_idx: int,
	holes_intensity: int,
	broken_intensity: int,
	seed_val: int,
	is_closed_loop: bool = false,
	start_protect_s: float = 0.0,
	end_protect_s: float = INF,
	avoid_s: float = -1.0,
	avoid_radius: float = 0.0
) -> int:
	if course == null or course.samples.size() < 12:
		return 0
	var h_int: int = TrackNarrowing.resolve_band_intensity(holes_intensity, seed_val, HOLE_SALT)
	var b_int: int = TrackNarrowing.resolve_band_intensity(broken_intensity, seed_val, BROKEN_SALT)
	if h_int <= 0 and b_int <= 0:
		return 0

	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var n: int = samples.size()
	var lo_idx: int = clampi(sample_start_idx, 0, n - 1)
	if n - lo_idx < 12:
		return 0

	var min_s: float = maxf(samples[lo_idx].s + 2.0, start_protect_s)
	var max_s: float = minf(samples[n - 1].s - 2.0, end_protect_s)
	if is_closed_loop:
		max_s = minf(max_s, samples[n - 1].s - 22.0)
	if max_s - min_s < 16.0:
		return 0

	var base_hw: float = course.track_half_width
	var lanes: int = TrackGeometry.clamp_track_lanes(course.track_lanes)
	var added: int = 0

	if b_int > 0 and lanes >= 2 and base_hw * 2.0 >= 2.55:
		added += _place_broken_sides(
			course, lo_idx, min_s, max_s, base_hw, b_int, seed_val, avoid_s, avoid_radius
		)
	if h_int > 0:
		added += _place_holes_and_potholes(
			course, lo_idx, min_s, max_s, base_hw, lanes, h_int, seed_val, avoid_s, avoid_radius
		)

	if added > 0:
		course.hazards.sort_custom(func(a: SimTypes.TrackHazardData, b: SimTypes.TrackHazardData) -> bool:
			return a.s_start < b.s_start
		)
	return added


static func _place_broken_sides(
	course: SimTypes.TrackCourseData,
	lo_idx: int,
	min_s: float,
	max_s: float,
	base_hw: float,
	intensity: int,
	seed_val: int,
	avoid_s: float,
	avoid_radius: float
) -> int:
	var rng := DeterministicRng.new((seed_val ^ 0x619A4B3) & 0xFFFFFFFF)
	var t_int: float = float(intensity - 1) / 9.0
	var base_gap: float = lerpf(86.0, 22.0, t_int)
	var cur_s: float = min_s + lerpf(16.0, 5.0, t_int) + rng.next_float() * 16.0
	var placed: int = 0
	var last_side: float = 0.0

	while cur_s + 7.0 < max_s:
		var seg_len: float = lerpf(4.8, 7.2, rng.next_float()) + rng.next_float() * lerpf(2.0, 4.8, t_int)
		var s_end: float = cur_s + seg_len
		if s_end > max_s:
			break
		if not _is_span_valid(course.samples, lo_idx, cur_s, s_end, base_hw, true, avoid_s, avoid_radius):
			cur_s += 10.0 + rng.next_float() * 8.0
			continue
		if _overlaps_existing(course.hazards, cur_s - 4.0, s_end + 4.0):
			cur_s += 10.0 + rng.next_float() * 8.0
			continue

		var max_cut: float = minf(3.6, base_hw * 2.0 - MIN_SOLID_LANE_M)
		if max_cut < 0.95:
			break
		var cut_w: float = lerpf(0.95, max_cut, 0.35 + rng.next_float() * 0.65)
		var is_left: bool = rng.next_float() < (0.72 if last_side > 0.0 else (0.28 if last_side < 0.0 else 0.5))
		last_side = -1.0 if is_left else 1.0

		var h := SimTypes.TrackHazardData.new()
		h.kind = "broken_left" if is_left else "broken_right"
		h.s_start = cur_s
		h.s_end = s_end
		if is_left:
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


static func _place_holes_and_potholes(
	course: SimTypes.TrackCourseData,
	lo_idx: int,
	min_s: float,
	max_s: float,
	base_hw: float,
	lanes: int,
	intensity: int,
	seed_val: int,
	avoid_s: float,
	avoid_radius: float
) -> int:
	var rng := DeterministicRng.new((seed_val ^ 0x4E81C2D) & 0xFFFFFFFF)
	var t_int: float = float(intensity - 1) / 9.0
	var base_gap: float = lerpf(44.0, 12.0, t_int)
	var cur_s: float = min_s + lerpf(10.0, 3.0, t_int) + rng.next_float() * 10.0
	var big_hole_prob: float = lerpf(0.24, 0.46, t_int) if lanes >= 3 else 0.0
	var placed: int = 0
	var samples := course.samples

	while cur_s + 3.5 < max_s:
		var want_big: bool = rng.next_float() < big_hole_prob
		var seg_len: float = (
			(3.2 + rng.next_float() * lerpf(2.2, 3.8, t_int))
			if want_big
			else (1.6 + rng.next_float() * 1.9)
		)
		var s_end: float = cur_s + seg_len
		if s_end > max_s:
			break

		var clear_big: bool = want_big and _is_span_valid(
			samples, lo_idx, cur_s, s_end, base_hw, true, avoid_s, avoid_radius
		)
		var is_big: bool = clear_big
		if want_big and not clear_big:
			is_big = false
			seg_len = 1.6 + rng.next_float() * 1.8
			s_end = cur_s + seg_len

		if not _is_span_valid(samples, lo_idx, cur_s, s_end, base_hw, false, avoid_s, avoid_radius):
			cur_s += 7.0 + rng.next_float() * 6.0
			continue
		var pad: float = 3.5 if is_big else 1.8
		if _overlaps_existing(course.hazards, cur_s - pad, s_end + pad):
			cur_s += 6.0 + rng.next_float() * 6.0
			continue

		if is_big:
			var max_w: float = minf(3.8, base_hw * 2.0 - MIN_SOLID_LANE_M - 0.15)
			if max_w >= 1.25:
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
					hh.kind = "hole"
					hh.s_start = cur_s
					hh.s_end = s_end
					hh.lat_left = h_left
					hh.lat_right = h_right
					hh.severity = clampf(0.65 + rng.next_float() * 0.35, 0.5, 1.0)
					hh.edge_seed = rng.next_int(1, 0x7FFFFFF)
					course.hazards.append(hh)
					placed += 1
					cur_s = s_end + base_gap * (0.75 + rng.next_float() * 0.7)
					continue

		# Small pothole allowed anywhere clear (including 2+ lane narrowings).
		var mid_smp := TrackGeometry.sample_track_at_s(course, (cur_s + s_end) * 0.5)
		var act_hw: float = mid_smp.half_width
		var act_off: float = mid_smp.width_offset
		var max_pw: float = minf(1.28, maxf(0.55, act_hw * 1.15))
		var pw: float = lerpf(0.55, max_pw, rng.next_float())
		var p_min: float = (act_off - act_hw) + 0.14
		var p_max: float = (act_off + act_hw) - 0.14
		if p_max - p_min > pw:
			var p_left: float = p_min + rng.next_float() * ((p_max - p_min) - pw)
			var ph := SimTypes.TrackHazardData.new()
			ph.kind = "pothole"
			ph.s_start = cur_s
			ph.s_end = s_end
			ph.lat_left = p_left
			ph.lat_right = p_left + pw
			ph.severity = clampf(0.45 + rng.next_float() * 0.55, 0.4, 1.0)
			ph.edge_seed = rng.next_int(1, 0x7FFFFFF)
			course.hazards.append(ph)
			placed += 1
		cur_s = s_end + base_gap * (0.60 + rng.next_float() * 0.8)

	return placed


static func _is_span_valid(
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


static func _overlaps_existing(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float
) -> bool:
	for h in hazards:
		if s1 >= h.s_start and s0 <= h.s_end:
			return true
	return false


static func has_hazard_in_range(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float
) -> bool:
	for h in hazards:
		if h.s_end < s0:
			continue
		if h.s_start > s1:
			break
		return true
	return false


static func _hash01(seed_val: int, idx: int) -> float:
	var x: int = (seed_val ^ (idx * 0x27D4EB2D) ^ 0x165667B1) & 0x7FFFFFFF
	x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0x7FFFFFFF
	x = ((x ^ (x >> 12)) * 0x297A2D39) & 0x7FFFFFFF
	x = (x ^ (x >> 15)) & 0x7FFFFFFF
	return float(x & 0xFFFF) / 65535.0


static func _tooth_noise(seed_val: int, u: float, freq: float, salt: int) -> float:
	var scaled: float = u * freq
	var seg: int = int(floor(scaled))
	var frac: float = scaled - float(seg)
	var a: float = _hash01(seed_val ^ salt, seg) * 2.0 - 1.0
	var b: float = _hash01(seed_val ^ salt, seg + 1) * 2.0 - 1.0
	# Linear interpolation produces crisp angular plastic-snap teeth instead of soft blobs.
	return lerpf(a, b, frac)


## Returns Vector2(lat_left, lat_right) of the irregular jagged cutout at `s`,
## or Vector2(1.0, -1.0) (empty) if `s` is outside `[h.s_start, h.s_end]`.
static func get_jagged_cutout_span_at(h: SimTypes.TrackHazardData, s: float) -> Vector2:
	if h == null or s < h.s_start or s > h.s_end:
		return Vector2(1.0, -1.0)
	var seg_len: float = maxf(0.05, h.s_end - h.s_start)
	var u: float = clampf((s - h.s_start) / seg_len, 0.0, 1.0)
	var seed_mix: int = h.edge_seed if h.edge_seed != 0 else (int(h.s_start * 131.0) ^ 0x51C3A9)

	if h.kind == "hole":
		var raw_w: float = h.lat_right - h.lat_left
		if raw_w <= 0.1:
			return Vector2(1.0, -1.0)
		var base_c: float = (h.lat_left + h.lat_right) * 0.5
		var base_hw: float = raw_w * 0.5
		# Asymmetric pinched front/back points with jagged angular fracture edges.
		var env: float = pow(maxf(0.0, sin(u * PI)), 0.48)
		var wobble: float = _tooth_noise(seed_mix, u, 4.5, 0x1A2B) * raw_w * 0.16
		var jag_l: float = _tooth_noise(seed_mix, u, 7.0, 0x3C4D) * base_hw * 0.34
		var jag_r: float = _tooth_noise(seed_mix, u, 7.0, 0x5E6F) * base_hw * 0.34
		var hw_l: float = maxf(0.06, base_hw * env + jag_l)
		var hw_r: float = maxf(0.06, base_hw * env + jag_r)
		var cut_l: float = base_c + wobble - hw_l
		var cut_r: float = base_c + wobble + hw_r
		# Clamp strictly within a small jagged overhang while keeping >= 1 solid lane elsewhere.
		cut_l = maxf(h.lat_left - 0.18, cut_l)
		cut_r = minf(h.lat_right + 0.18, cut_r)
		if cut_r <= cut_l + 0.06:
			return Vector2(1.0, -1.0)
		return Vector2(cut_l, cut_r)

	if h.kind == "broken_left" or h.kind == "broken_right":
		var is_left: bool = h.kind == "broken_left"
		var cut_depth: float = maxf(0.35, h.lat_right - h.lat_left - 0.5)
		# Sharp angled tear in from the outer side, jagged teeth across the middle, torn exit.
		var edge_ramp: float = clampf(minf(u / 0.22, (1.0 - u) / 0.22), 0.0, 1.0)
		var core_env: float = lerpf(0.38, 1.0, pow(edge_ramp, 0.7))
		var jag: float = _tooth_noise(seed_mix, u, 6.5, 0x71D3) * cut_depth * 0.36
		var jag_hi: float = _tooth_noise(seed_mix, u, 13.0, 0x9F17) * cut_depth * 0.16
		var depth_at_u: float = clampf(cut_depth * core_env + jag + jag_hi, 0.28, cut_depth + 0.14)
		if is_left:
			var outer_l: float = h.lat_left
			var inner_l: float = (h.lat_right - cut_depth) + depth_at_u
			return Vector2(outer_l, inner_l)
		var outer_r: float = h.lat_right
		var inner_r: float = (h.lat_left + cut_depth) - depth_at_u
		return Vector2(inner_r, outer_r)

	return Vector2(1.0, -1.0)


## Returns a small jagged see-through cracked-plastic punch-out inside a `pothole` footprint
## for visual rendering (physics still uses `find_pothole_at` speed-tiered jolt/swerve/hop).
static func get_cracked_opening_span_at(h: SimTypes.TrackHazardData, s: float) -> Vector2:
	if h == null or h.kind != "pothole":
		return Vector2(1.0, -1.0)
	var seg_len: float = maxf(0.05, h.s_end - h.s_start)
	var mid_s: float = (h.s_start + h.s_end) * 0.5
	var half_open_s: float = maxf(0.45, seg_len * 0.34)
	if s < mid_s - half_open_s or s > mid_s + half_open_s:
		return Vector2(1.0, -1.0)
	var u: float = clampf((s - (mid_s - half_open_s)) / (half_open_s * 2.0), 0.0, 1.0)
	var seed_mix: int = h.edge_seed if h.edge_seed != 0 else (int(h.s_start * 179.0) ^ 0x3D17B)
	var raw_w: float = maxf(0.45, h.lat_right - h.lat_left)
	var base_c: float = (h.lat_left + h.lat_right) * 0.5
	var open_hw: float = clampf(raw_w * 0.34, 0.16, 0.36)
	var env: float = pow(maxf(0.0, sin(u * PI)), 0.52)
	var wobble: float = _tooth_noise(seed_mix, u, 4.0, 0x2419) * open_hw * 0.25
	var jag_l: float = _tooth_noise(seed_mix, u, 6.0, 0x51A7) * open_hw * 0.35
	var jag_r: float = _tooth_noise(seed_mix, u, 6.0, 0x73C9) * open_hw * 0.35
	var cut_l: float = base_c + wobble - maxf(0.03, open_hw * env + jag_l)
	var cut_r: float = base_c + wobble + maxf(0.03, open_hw * env + jag_r)
	if cut_r <= cut_l + 0.04:
		return Vector2(1.0, -1.0)
	return Vector2(cut_l, cut_r)


static func is_cutout_at(
	hazards: Array[SimTypes.TrackHazardData],
	s: float,
	flat_lat: float
) -> bool:
	for h in hazards:
		if h.s_end < s:
			continue
		if h.s_start > s:
			break
		if not h.is_cutout():
			continue
		var span: Vector2 = get_jagged_cutout_span_at(h, s)
		if span.x <= span.y and flat_lat >= span.x and flat_lat <= span.y:
			return true
	return false


static func find_pothole_at(
	hazards: Array[SimTypes.TrackHazardData],
	s: float,
	flat_lat: float
) -> SimTypes.TrackHazardData:
	for h in hazards:
		if h.s_end < s:
			continue
		if h.s_start > s:
			break
		if h.kind == "pothole" and flat_lat >= h.lat_left and flat_lat <= h.lat_right:
			return h
	return null


static func has_broken_side_in_range(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float
) -> bool:
	for h in hazards:
		if h.s_end < s0:
			continue
		if h.s_start > s1:
			break
		if h.kind == "broken_left" or h.kind == "broken_right":
			return true
	return false


static func has_hole_in_range(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float
) -> bool:
	for h in hazards:
		if h.s_end < s0:
			continue
		if h.s_start > s1:
			break
		if h.kind == "hole":
			return true
	return false


## Finds the exact broken-side edge `s` between `s_a` and `s_b` for crisp rail/fence cuts.
## Returns -1.0 if none falls strictly between them.
static func find_broken_edge_s(
	hazards: Array[SimTypes.TrackHazardData],
	s_a: float,
	s_b: float,
	is_left: bool
) -> float:
	var target_kind: String = "broken_left" if is_left else "broken_right"
	var lo_s: float = minf(s_a, s_b)
	var hi_s: float = maxf(s_a, s_b)
	for h in hazards:
		if h.s_end < lo_s:
			continue
		if h.s_start > hi_s:
			break
		if h.kind != target_kind:
			continue
		if h.s_start >= lo_s and h.s_start <= hi_s:
			return h.s_start
		if h.s_end >= lo_s and h.s_end <= hi_s:
			return h.s_end
	return -1.0


## Returns bitmask: bit 1 (0x1) = left side broken off, bit 2 (0x2) = right side broken off.
static func get_broken_side_mask(
	hazards: Array[SimTypes.TrackHazardData],
	s: float
) -> int:
	var mask: int = 0
	for h in hazards:
		if h.s_end < s:
			continue
		if h.s_start > s:
			break
		if h.kind == "broken_left":
			mask |= 1
		elif h.kind == "broken_right":
			mask |= 2
	return mask


static func is_side_broken_at(
	hazards: Array[SimTypes.TrackHazardData],
	s: float,
	is_left: bool
) -> bool:
	var bit: int = 1 if is_left else 2
	return (get_broken_side_mask(hazards, s) & bit) != 0


static func prune_before(hazards: Array[SimTypes.TrackHazardData], min_s: float) -> void:
	var drop_count: int = 0
	var total: int = hazards.size()
	while drop_count < total and hazards[drop_count].s_end < min_s:
		drop_count += 1
	if drop_count <= 0:
		return
	var kept: int = total - drop_count
	for i in range(kept):
		hazards[i] = hazards[i + drop_count]
	hazards.resize(kept)


static func is_span_cutout_clear(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float,
	flat_lat: float,
	pad: float = 0.72
) -> bool:
	for h in hazards:
		if not h.is_cutout():
			continue
		if h.s_end < s0:
			continue
		if h.s_start > s1:
			break
		if flat_lat >= h.lat_left - pad and flat_lat <= h.lat_right + pad:
			return false
	return true


## Evaluates 9 candidate lateral lanes across the track over `[s, s + look_dist]`
## (handling closed-loop wrap) and returns `Vector3(safe_lat, threat_urgency, nearest_ds)`.
## `threat_urgency` is 0.0 when `preferred_lat` is already safely clear of every cutout.
static func find_safe_corridor_ahead(
	course: SimTypes.TrackCourseData,
	s: float,
	look_dist: float,
	preferred_lat: float,
	edge_margin: float = 0.56
) -> Vector3:
	if course == null or course.hazards.is_empty():
		return Vector3(preferred_lat, 0.0, INF)
	var total_len: float = course.total_length
	var is_loop: bool = course.is_closed_loop and total_len > 1e-4
	var cur_s: float = fposmod(s, total_len) if is_loop else clampf(s, 0.0, total_len)

	var hazards := course.hazards
	var half_w: float = maxf(0.8, course.track_half_width)
	var min_lat: float = -half_w + edge_margin
	var max_lat: float = half_w - edge_margin
	if max_lat < min_lat:
		min_lat = -0.1
		max_lat = 0.1

	const CLEAR_PAD: float = 0.88
	var nearest_ds: float = INF
	var any_cutout: bool = false
	var current_blocked: bool = false
	for h in hazards:
		if not h.is_cutout():
			continue
		var ds_start: float = h.s_start - cur_s
		if is_loop and ds_start < -total_len * 0.5:
			ds_start += total_len
		var ds_end: float = h.s_end - cur_s
		if is_loop and ds_end < -total_len * 0.5:
			ds_end += total_len
		if ds_end < -0.25 or ds_start > look_dist:
			continue
		any_cutout = true
		var eff_ds: float = maxf(0.0, ds_start)
		if preferred_lat >= h.lat_left - CLEAR_PAD and preferred_lat <= h.lat_right + CLEAR_PAD:
			current_blocked = true
			if eff_ds < nearest_ds:
				nearest_ds = eff_ds

	if not any_cutout or not current_blocked:
		return Vector3(preferred_lat, 0.0, INF)

	var span: float = maxf(0.2, max_lat - min_lat)
	var best_lat: float = clampf(preferred_lat, min_lat, max_lat)
	var best_score: float = INF
	for i in range(9):
		var cand: float = min_lat + (float(i) / 8.0) * span
		var penalty: float = absf(cand - preferred_lat) * 0.45
		# Slight bias away from outer guardrails when lanes tie.
		penalty += absf(cand) * 0.08
		for h in hazards:
			if not h.is_cutout():
				continue
			var ds_start: float = h.s_start - cur_s
			if is_loop and ds_start < -total_len * 0.5:
				ds_start += total_len
			var ds_end: float = h.s_end - cur_s
			if is_loop and ds_end < -total_len * 0.5:
				ds_end += total_len
			if ds_end < -0.25 or ds_start > look_dist:
				continue
			var prox_w: float = 1.0 - clampf(maxf(0.0, ds_start) / maxf(1.0, look_dist), 0.0, 1.0)
			if cand >= h.lat_left - CLEAR_PAD and cand <= h.lat_right + CLEAR_PAD:
				var depth: float = minf(cand - (h.lat_left - CLEAR_PAD), (h.lat_right + CLEAR_PAD) - cand)
				penalty += (30.0 + depth * 12.0) * (0.55 + prox_w * 0.95)
			else:
				var edge_dist: float = minf(absf(cand - h.lat_left), absf(cand - h.lat_right))
				if edge_dist < 1.35:
					penalty += (1.35 - edge_dist) * (2.5 + prox_w * 3.5)
		if penalty < best_score:
			best_score = penalty
			best_lat = cand

	var urgency: float = clampf(1.0 - (nearest_ds - 4.0) / maxf(8.0, look_dist - 4.0), 0.42, 1.0)
	return Vector3(best_lat, urgency, nearest_ds)

