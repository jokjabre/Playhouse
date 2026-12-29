class_name TrackHazards extends RefCounted
## Pure RefCounted coordinator for plug-and-play track hazards registered in HazardRegistry.
## Built-in hazards: big multi-lane fall-through holes ("hole") and sheared broken-off
## track sides ("broken_left", "broken_right").
## Provides zero-allocation runtime queries for physics, airborne landing, mesh cutouts,
## and AI lookahead.

const MIN_SOLID_LANE_M: float = HazardDef.MIN_SOLID_LANE_M
const HOLE_SALT: int = 0x2B917E3
const BROKEN_SALT: int = 0x7F3D195

const WHEEL_HALF_TRACK: float = 0.34
const CUTOUT_CLEAR_PAD: float = 0.62
const CUTOUT_SOFT_PAD: float = 1.05
static var _corridor_sample: SimTypes.TrackSampleData = null
static var _active_cutouts: Array[SimTypes.TrackHazardData] = []
static var _active_cutout_ds: PackedFloat32Array = PackedFloat32Array()
static var _active_cache_course_id: int = 0
static var _active_cache_hazard_count: int = -1
static var _active_cache_s: float = -1.0
static var _active_cache_look: float = -1.0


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
	avoid_radius: float = 0.0,
	allowed_hazard_ids: PackedStringArray = PackedStringArray()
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
	var car_w_m: float = TrackGeometry.clamp_car_width(course.car_width_meters)
	var filter_active: bool = not allowed_hazard_ids.is_empty()
	var prev_count: int = course.hazards.size()
	var added: int = 0
	for def in HazardRegistry.get_all_defs():
		if filter_active:
			var allowed_def: bool = allowed_hazard_ids.has(def.id)
			# BrokenSideHazard(left) hosts the shared alternating placer for both left and right sides.
			if not allowed_def and def.id == BrokenSideHazard.LEFT_KIND and allowed_hazard_ids.has(BrokenSideHazard.RIGHT_KIND):
				allowed_def = true
			if not allowed_def:
				continue
		added += def.place_on_course(
			course, lo_idx, min_s, max_s, base_hw, car_w_m, h_int, b_int, seed_val, avoid_s, avoid_radius
		)

	if filter_active and course.hazards.size() > prev_count:
		var write_idx: int = prev_count
		for read_idx in range(prev_count, course.hazards.size()):
			var hz := course.hazards[read_idx]
			if allowed_hazard_ids.has(hz.kind):
				course.hazards[write_idx] = hz
				write_idx += 1
		if write_idx < course.hazards.size():
			course.hazards.resize(write_idx)
		added = write_idx - prev_count

	if added > 0:
		course.hazards.sort_custom(func(a: SimTypes.TrackHazardData, b: SimTypes.TrackHazardData) -> bool:
			return a.s_start < b.s_start
		)
	return added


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
	return HazardDef.hash01(seed_val, idx)


## Returns Vector2(lat_left, lat_right) of the irregular jagged cutout at `s`,
## or Vector2(1.0, -1.0) (empty) if `s` is outside `[h.s_start, h.s_end]` or unknown kind.
static func get_jagged_cutout_span_at(h: SimTypes.TrackHazardData, s: float) -> Vector2:
	if h == null or s < h.s_start or s > h.s_end:
		return Vector2(1.0, -1.0)
	var def := HazardRegistry.get_def(h.kind)
	if def == null:
		return Vector2(1.0, -1.0)
	return def.get_cutout_span_at(h, s)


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
		var def := HazardRegistry.get_def(h.kind)
		if def != null and def.get_broken_side_bit() != 0:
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
		if h.kind == BigHoleHazard.HOLE_KIND:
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
	var target_bit: int = 1 if is_left else 2
	var lo_s: float = minf(s_a, s_b)
	var hi_s: float = maxf(s_a, s_b)
	for h in hazards:
		if h.s_end < lo_s:
			continue
		if h.s_start > hi_s:
			break
		var def := HazardRegistry.get_def(h.kind)
		if def == null or def.get_broken_side_bit() != target_bit:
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
		var def := HazardRegistry.get_def(h.kind)
		if def != null:
			mask |= def.get_broken_side_bit()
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


static func _get_corridor_sample() -> SimTypes.TrackSampleData:
	if _corridor_sample == null:
		_corridor_sample = SimTypes.TrackSampleData.new()
	return _corridor_sample


static func clear_active_cache() -> void:
	_active_cutouts.clear()
	_active_cutout_ds.clear()
	_active_cache_course_id = 0
	_active_cache_hazard_count = -1
	_active_cache_s = -1.0
	_active_cache_look = -1.0


## Public check for whether any cutout hazard exists within `[s, s + look_dist]` on `course`.
## Safe across multiple courses/calls (never relies on stale cached arrays).
static func has_cutouts_ahead(
	course: SimTypes.TrackCourseData,
	s: float,
	look_dist: float
) -> bool:
	if course == null or course.hazards.is_empty():
		return false
	var total_len: float = course.total_length
	var is_loop: bool = course.is_closed_loop and total_len > 1e-4
	var cur_s: float = fposmod(s, total_len) if is_loop else clampf(s, 0.0, total_len)
	for h in course.hazards:
		if not h.is_cutout():
			continue
		if not is_loop:
			if h.s_end < cur_s - 0.25:
				continue
			if h.s_start > cur_s + look_dist:
				return false
			return true
		var ds_rng := _hazard_ds_range(h, cur_s, total_len, true)
		if ds_rng.y >= -0.25 and ds_rng.x <= look_dist:
			return true
	return false


## Returns conservative drivable lateral bounds `(min_lat, max_lat)` across `[s, s + look_dist]`,
## accounting for local road narrowings without adding any artificial pull toward center.
static func get_envelope_ahead(
	course: SimTypes.TrackCourseData,
	s: float,
	look_dist: float,
	edge_margin: float = 0.46
) -> Vector2:
	if course == null or course.samples.is_empty():
		return Vector2(-2.2, 2.2)
	var total_len: float = course.total_length
	var is_loop: bool = course.is_closed_loop and total_len > 1e-4
	var smp := _get_corridor_sample()
	var lo_bound: float = -INF
	var hi_bound: float = INF
	for k in range(2):
		var q_s: float = s + look_dist * (0.40 if k == 0 else 0.80)
		q_s = fposmod(q_s, total_len) if is_loop else clampf(q_s, 0.0, total_len)
		TrackGeometry.sample_track_scalars_at_s_into(course, q_s, smp)
		if smp.is_gap or smp.is_loop:
			continue
		var hw: float = maxf(0.45, smp.half_width - edge_margin)
		lo_bound = maxf(lo_bound, smp.width_offset - hw)
		hi_bound = minf(hi_bound, smp.width_offset + hw)
	if lo_bound == -INF or hi_bound == INF:
		var fallback_hw: float = maxf(0.45, course.track_half_width - edge_margin)
		return Vector2(-fallback_hw, fallback_hw)
	if hi_bound < lo_bound:
		var mid: float = (lo_bound + hi_bound) * 0.5
		return Vector2(mid - 0.08, mid + 0.08)
	return Vector2(lo_bound, hi_bound)


static func _hazard_ds_range(
	h: SimTypes.TrackHazardData,
	cur_s: float,
	total_len: float,
	is_loop: bool
) -> Vector2:
	var ds_start: float = h.s_start - cur_s
	var ds_end: float = h.s_end - cur_s
	if is_loop and total_len > 1e-4:
		if ds_start < -total_len * 0.5:
			ds_start += total_len
		if ds_end < -total_len * 0.5:
			ds_end += total_len
	return Vector2(ds_start, ds_end)


static func _project_flat_lat(course: SimTypes.TrackCourseData, s: float, lat: float) -> float:
	if course == null or course.samples.is_empty():
		return lat
	var total_len: float = course.total_length
	var is_loop: bool = course.is_closed_loop and total_len > 1e-4
	var q_s: float = fposmod(s, total_len) if is_loop else clampf(s, 0.0, total_len)
	var smp := _get_corridor_sample()
	TrackGeometry.sample_track_scalars_at_s_into(course, q_s, smp)
	return lat * maxf(0.55, cos(smp.bank_angle))


static func is_span_cutout_clear(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float,
	flat_lat: float,
	pad: float = CUTOUT_CLEAR_PAD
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


static func is_course_span_clear(
	course: SimTypes.TrackCourseData,
	s: float,
	look_dist: float,
	lat: float,
	pad: float = CUTOUT_CLEAR_PAD
) -> bool:
	if course == null or course.hazards.is_empty():
		return true
	var total_len: float = course.total_length
	var is_loop: bool = course.is_closed_loop and total_len > 1e-4
	var cur_s: float = fposmod(s, total_len) if is_loop else clampf(s, 0.0, total_len)
	var flat_lat: float = _project_flat_lat(course, cur_s, lat)
	for h in course.hazards:
		if not h.is_cutout():
			continue
		var ds_rng := _hazard_ds_range(h, cur_s, total_len, is_loop)
		if ds_rng.y < -0.25 or ds_rng.x > look_dist:
			continue
		if flat_lat >= h.lat_left - pad and flat_lat <= h.lat_right + pad:
			return false
	return true


static func _collect_active_cutouts(
	hazards: Array[SimTypes.TrackHazardData],
	cur_s: float,
	look_dist: float,
	total_len: float,
	is_loop: bool,
	course_id: int = 0
) -> int:
	if (
		course_id != 0
		and course_id == _active_cache_course_id
		and hazards.size() == _active_cache_hazard_count
		and absf(cur_s - _active_cache_s) < 1e-4
		and absf(look_dist - _active_cache_look) < 1e-4
	):
		return _active_cutouts.size()
	_active_cutouts.clear()
	_active_cutout_ds.clear()
	_active_cache_course_id = course_id
	_active_cache_hazard_count = hazards.size()
	_active_cache_s = cur_s
	_active_cache_look = look_dist
	for h in hazards:
		if not h.is_cutout():
			continue
		if not is_loop:
			if h.s_end < cur_s - 0.25:
				continue
			if h.s_start > cur_s + look_dist:
				break
			_active_cutouts.append(h)
			_active_cutout_ds.append(maxf(0.0, h.s_start - cur_s))
		else:
			var ds_rng := _hazard_ds_range(h, cur_s, total_len, true)
			if ds_rng.y < -0.25 or ds_rng.x > look_dist:
				continue
			_active_cutouts.append(h)
			_active_cutout_ds.append(maxf(0.0, ds_rng.x))
	return _active_cutouts.size()


static func _sweep_active_cutouts(
	flat_from: float,
	flat_to: float,
	nearest_block_ds: float,
	inv_look: float,
	clear_pad: float = CUTOUT_CLEAR_PAD
) -> float:
	var lo_x: float = minf(flat_from, flat_to)
	var hi_x: float = maxf(flat_from, flat_to)
	var worst: float = 0.0
	for idx in range(_active_cutouts.size()):
		var ds_s: float = _active_cutout_ds[idx]
		var h: SimTypes.TrackHazardData = _active_cutouts[idx]
		var pad_lo: float = h.lat_left - clear_pad
		var pad_hi: float = h.lat_right + clear_pad
		# Never penalize escaping a cutout the car is already lined up with.
		if flat_from >= pad_lo and flat_from <= pad_hi:
			continue
		if hi_x < pad_lo or lo_x > pad_hi:
			continue
		var prox: float = 1.0 - clampf(ds_s * inv_look, 0.0, 1.0)
		# Crossing a cutout that is closer than (or alongside) the blocking hazard
		# would steer the car straight into a near hole to dodge a later hazard.
		if ds_s <= nearest_block_ds + 0.5:
			worst = maxf(worst, 420.0 + prox * 280.0)
		else:
			worst = maxf(worst, 18.0 + prox * 42.0)
	return worst


static func get_safe_interval_ahead(
	course: SimTypes.TrackCourseData,
	s: float,
	look_dist: float,
	cur_lat: float,
	fallback_lo: float,
	fallback_hi: float,
	edge_margin: float = 0.46,
	pad: float = CUTOUT_CLEAR_PAD
) -> Vector2:
	if course == null or course.hazards.is_empty():
		clear_active_cache()
		return Vector2(fallback_lo, fallback_hi)
	var total_len: float = course.total_length
	var is_loop: bool = course.is_closed_loop and total_len > 1e-4
	var cur_s: float = fposmod(s, total_len) if is_loop else clampf(s, 0.0, total_len)
	if _collect_active_cutouts(course.hazards, cur_s, look_dist, total_len, is_loop, course.get_instance_id()) == 0:
		return Vector2(fallback_lo, fallback_hi)
	var env := get_envelope_ahead(course, s, look_dist, edge_margin)
	var flat_cur: float = _project_flat_lat(course, cur_s, cur_lat)
	var inv_cos: float = (cur_lat / flat_cur) if absf(flat_cur) > 0.05 else 1.0
	var safe_lo: float = env.x
	var safe_hi: float = env.y
	for h in _active_cutouts:
		var h_lo: float = (h.lat_left - pad) * inv_cos
		var h_hi: float = (h.lat_right + pad) * inv_cos
		if flat_cur <= h.lat_left - pad:
			safe_hi = minf(safe_hi, h_lo)
		elif flat_cur >= h.lat_right + pad:
			safe_lo = maxf(safe_lo, h_hi)
	if safe_hi < safe_lo:
		var c: float = clampf(cur_lat, env.x, env.y)
		return Vector2(c, c)
	return Vector2(safe_lo, safe_hi)


## Clamps `desired_lat` inside the contiguous cutout-clear corridor around `cur_lat`
## so role tactics never intentionally steer across a hole or off a broken edge.
static func clamp_lat_to_safe_interval(
	course: SimTypes.TrackCourseData,
	s: float,
	look_dist: float,
	cur_lat: float,
	desired_lat: float,
	edge_margin: float = 0.46,
	pad: float = CUTOUT_CLEAR_PAD
) -> float:
	if course == null or course.hazards.is_empty():
		return desired_lat
	var interval := get_safe_interval_ahead(course, s, look_dist, cur_lat, -INF, INF, edge_margin, pad)
	if interval.x == -INF:
		return desired_lat
	return clampf(desired_lat, interval.x, interval.y)


## Evaluates 13 candidate lateral lanes across the real road envelope over `[s, s + look_dist]`
## (with zero bias toward center) and returns `Vector3(safe_lat, threat_urgency, nearest_ds)`.
## `threat_urgency` is 0.0 when `preferred_lat` is already safely clear of every cutout and narrowing wall.
static func find_safe_corridor_ahead(
	course: SimTypes.TrackCourseData,
	s: float,
	look_dist: float,
	preferred_lat: float,
	edge_margin: float = 0.46,
	cur_lat_vel: float = 0.0
) -> Vector3:
	if course == null:
		clear_active_cache()
		return Vector3(preferred_lat, 0.0, INF)
	var total_len: float = course.total_length
	var is_loop: bool = course.is_closed_loop and total_len > 1e-4
	var cur_s: float = fposmod(s, total_len) if is_loop else clampf(s, 0.0, total_len)
	var active_count: int = 0
	if course.hazards.is_empty():
		clear_active_cache()
	else:
		active_count = _collect_active_cutouts(course.hazards, cur_s, look_dist, total_len, is_loop, course.get_instance_id())
	# Evaluate the real drivable envelope up to the nearest cutout (not polluted by a narrowing
	# further down the road after the hole, which can erase a wide safe lane next to the hole).
	var first_cut_end_ds: float = look_dist
	if active_count > 0:
		var first_h: SimTypes.TrackHazardData = _active_cutouts[0]
		var first_rng := _hazard_ds_range(first_h, cur_s, total_len, is_loop)
		first_cut_end_ds = clampf(first_rng.y, 2.0, look_dist)
	var env := get_envelope_ahead(course, s, first_cut_end_ds if active_count > 0 else look_dist, edge_margin)
	var clamped_pref: float = clampf(preferred_lat, env.x, env.y)
	var wall_blocked: bool = absf(clamped_pref - preferred_lat) > 0.06
	if active_count == 0:
		if wall_blocked:
			# Soft narrowing guidance urgency (proportional to overhang, not a sudden full-lock yank).
			var wall_err: float = absf(clamped_pref - preferred_lat)
			var soft_urgency: float = clampf(wall_err * 0.55, 0.18, 0.45)
			return Vector3(clamped_pref, soft_urgency, look_dist * 0.65)
		return Vector3(preferred_lat, 0.0, INF)

	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters)
	var eff_clear_pad: float = CUTOUT_CLEAR_PAD * car_scale
	var eff_soft_pad: float = CUTOUT_SOFT_PAD * car_scale
	var flat_pref: float = _project_flat_lat(course, cur_s, preferred_lat)
	var cos_b: float = (flat_pref / preferred_lat) if absf(preferred_lat) > 0.05 else _project_flat_lat(course, cur_s, 1.0)
	var nearest_ds: float = INF
	var nearest_block_idx: int = -1
	var current_blocked: bool = wall_blocked
	for idx in range(active_count):
		var h: SimTypes.TrackHazardData = _active_cutouts[idx]
		if flat_pref >= h.lat_left - eff_clear_pad and flat_pref <= h.lat_right + eff_clear_pad:
			current_blocked = true
			var eff_ds: float = _active_cutout_ds[idx]
			if eff_ds < nearest_ds:
				nearest_ds = eff_ds
				nearest_block_idx = idx

	if not current_blocked:
		return Vector3(preferred_lat, 0.0, INF)

	# Reachability budget to laterally clear the nearest blocking cutout before reaching its lip.
	# Prevents cars near one edge from reversing across the entire hole just to pre-dodge a later cutout.
	var near_pad_lo: float = -INF
	var near_pad_hi: float = INF
	var has_near_block: bool = nearest_block_idx >= 0
	var reach_left: float = INF
	var reach_right: float = INF
	if has_near_block:
		var nh: SimTypes.TrackHazardData = _active_cutouts[nearest_block_idx]
		near_pad_lo = nh.lat_left - eff_clear_pad
		near_pad_hi = nh.lat_right + eff_clear_pad
		var flat_env_lo: float = env.x * cos_b
		var flat_env_hi: float = env.y * cos_b
		# Only enforce the reachability guard when BOTH sides of the nearest cutout have a clear lane.
		# Otherwise a car pressed against a wall-adjacent cutout could get trapped on the blocked side.
		if near_pad_lo >= flat_env_lo and near_pad_hi <= flat_env_hi:
			var base_reach: float = 0.8 + nearest_ds * 0.28
			# Carrying lateral momentum toward an edge makes that side easier and reversing harder.
			reach_left = maxf(0.35, base_reach - cur_lat_vel * 0.35)
			reach_right = maxf(0.35, base_reach + cur_lat_vel * 0.35)

	var span: float = maxf(0.2, env.y - env.x)
	var inv_look: float = 1.0 / maxf(1.0, look_dist)
	var best_lat: float = clamped_pref
	var best_score: float = INF
	const SAMPLES: int = 12
	for i in range(SAMPLES + 1):
		var cand: float = env.x + (float(i) / float(SAMPLES)) * span
		var flat_cand: float = cand * cos_b
		var penalty: float = absf(cand - preferred_lat) * 0.55
		# If exiting the nearest blocking cutout requires crossing further than the reachable
		# lateral budget before its start edge, heavily penalize that escape side so the car
		# takes the nearby safe edge instead of driving back across the hole.
		if has_near_block:
			if flat_cand < near_pad_lo:
				var exit_left: float = maxf(0.0, flat_pref - near_pad_lo)
				if exit_left > reach_left:
					penalty += 420.0 + (exit_left - reach_left) * 140.0
			elif flat_cand > near_pad_hi:
				var exit_right: float = maxf(0.0, near_pad_hi - flat_pref)
				if exit_right > reach_right:
					penalty += 420.0 + (exit_right - reach_right) * 140.0
		# Never steer across a nearer/adjacent cutout just to pre-dodge a further one.
		penalty += _sweep_active_cutouts(flat_pref, flat_cand, nearest_ds, inv_look, eff_clear_pad)
		for idx in range(active_count):
			var h: SimTypes.TrackHazardData = _active_cutouts[idx]
			var prox_w: float = 1.0 - clampf(_active_cutout_ds[idx] * inv_look, 0.0, 1.0)
			var time_priority: float = 0.25 + prox_w * prox_w * 3.0
			if flat_cand >= h.lat_left - eff_clear_pad and flat_cand <= h.lat_right + eff_clear_pad:
				var depth: float = minf(flat_cand - (h.lat_left - eff_clear_pad), (h.lat_right + eff_clear_pad) - flat_cand)
				penalty += (60.0 + depth * 18.0) * time_priority
			else:
				var edge_dist: float = minf(absf(flat_cand - h.lat_left), absf(flat_cand - h.lat_right))
				if edge_dist < eff_soft_pad:
					penalty += (eff_soft_pad - edge_dist) * (1.8 + prox_w * 2.2)
		if penalty < best_score:
			best_score = penalty
			best_lat = cand

	if wall_blocked and nearest_ds == INF:
		nearest_ds = look_dist * 0.5
	var urgency: float = clampf(1.0 - (nearest_ds - 4.0) / maxf(8.0, look_dist - 4.0), 0.55, 1.0)
	return Vector3(best_lat, urgency, nearest_ds)
