class_name TrackNarrowing extends RefCounted
## Pure RefCounted deterministic post-pass applying asymmetric road narrowing envelopes
## (funnels down to 2 contiguous lanes, or rare 1-lane chutes) anywhere along straights,
## hills, or banked turns while leaving launch gates, loops, jump gaps, and finale zones full width.


## Maps a 0..10 setting band deterministically per seed:
##   0 -> 0 (off)
##   1..4 (Some) -> deterministic 1..4
##   5..8 (More) -> deterministic 5..8
##   9..10 (Lots) -> deterministic 9..10
static func resolve_band_intensity(raw_val: int, seed_val: int, salt: int) -> int:
	var v: int = clampi(raw_val, 0, 10)
	if v <= 0:
		return 0
	var rng := DeterministicRng.new((seed_val ^ salt) & 0xFFFFFFFF)
	if v <= 4:
		return 1 + (rng.next_int(0, 3))
	if v <= 8:
		return 5 + (rng.next_int(0, 3))
	return 9 + (rng.next_int(0, 1))


static func apply_narrowings(
	samples: Array[SimTypes.TrackSampleData],
	sample_start_idx: int,
	base_half_width: float,
	intensity: int,
	seed_val: int,
	is_closed_loop: bool = false,
	start_protect_s: float = 0.0,
	end_protect_s: float = INF,
	avoid_s: float = -1.0,
	avoid_radius: float = 0.0,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M
) -> int:
	var clamped_intensity: int = resolve_band_intensity(intensity, seed_val, 0x3C6EF37)
	var car_w_m: float = TrackGeometry.clamp_car_width(car_width_meters)
	var full_width: float = base_half_width * 2.0
	var min_narrow_w: float = maxf(car_w_m * 1.6, 1.4)
	var n: int = samples.size()
	if clamped_intensity <= 0 or n < 12 or full_width <= min_narrow_w + 0.6:
		return 0

	var lo_idx: int = clampi(sample_start_idx, 0, n - 1)
	if n - lo_idx < 12:
		return 0

	var min_s: float = maxf(samples[lo_idx].s + 2.0, start_protect_s)
	var max_s: float = minf(samples[n - 1].s - 2.0, end_protect_s)
	if is_closed_loop:
		max_s = minf(max_s, samples[n - 1].s - 22.0)
	if max_s - min_s < 32.0:
		return 0

	var rng := DeterministicRng.new((seed_val ^ 0x5A17C39) & 0xFFFFFFFF)
	var t_int: float = float(clamped_intensity - 1) / 9.0
	var base_gap: float = lerpf(98.0, 20.0, t_int)
	var initial_lead: float = lerpf(22.0, 6.0, t_int) + rng.next_float() * 18.0
	var cur_s: float = min_s + initial_lead
	var placed: int = 0
	var scan_idx: int = lo_idx

	while cur_s + 28.0 < max_s:
		var target_width: float = _pick_target_width_meters(full_width, min_narrow_w, car_w_m, clamped_intensity, rng)
		var width_dropped: float = full_width - target_width
		if width_dropped < 0.45:
			cur_s += base_gap + rng.next_float() * 20.0
			continue

		var max_offset: float = maxf(0.0, (full_width - target_width) * 0.5)
		var target_off: float = _pick_window_offset_meters(full_width, max_offset, target_width, min_narrow_w, rng)
		var target_hw: float = target_width * 0.5

		var taper_in_len: float = maxf(10.0, (width_dropped / 1.4) * 4.5 + 3.0 + rng.next_float() * 6.0)
		var hold_len: float = 8.0 + rng.next_float() * lerpf(12.0, 22.0, t_int)
		var taper_out_len: float = maxf(9.0, (width_dropped / 1.4) * 4.0 + 3.0 + rng.next_float() * 5.0)
		var total_env_len: float = taper_in_len + hold_len + taper_out_len
		var env_end_s: float = cur_s + total_env_len

		if env_end_s > max_s:
			break

		while scan_idx < n and samples[scan_idx].s < cur_s:
			scan_idx += 1
		var end_idx: int = scan_idx
		while end_idx < n and samples[end_idx].s <= env_end_s:
			end_idx += 1

		if not _is_span_clear(samples, lo_idx, scan_idx, end_idx, avoid_s, avoid_radius):
			cur_s += 14.0 + rng.next_float() * 10.0
			continue

		_apply_envelope_span(
			samples,
			scan_idx,
			end_idx,
			cur_s,
			taper_in_len,
			hold_len,
			taper_out_len,
			base_half_width,
			target_hw,
			target_off
		)
		placed += 1
		scan_idx = end_idx
		cur_s = env_end_s + base_gap * (0.65 + rng.next_float() * 0.7)

	return placed


static func _pick_target_width_meters(
	full_width: float,
	min_narrow_w: float,
	car_w_m: float,
	intensity: int,
	rng: DeterministicRng
) -> float:
	var comfy_w: float = maxf(min_narrow_w, car_w_m * 3.85)
	if full_width <= comfy_w + 0.35:
		var rare_chute_prob: float = (0.06 + float(intensity) * 0.011) * 0.85
		return min_narrow_w if rng.next_float() < rare_chute_prob else full_width
	var rare_one_car_prob: float = 0.06 + float(intensity) * 0.011
	if rng.next_float() < rare_one_car_prob:
		return lerpf(min_narrow_w, minf(comfy_w, min_narrow_w + 0.55), rng.next_float() * 0.5)
	var hi_w: float = minf(full_width - 0.65, maxf(comfy_w + 0.4, full_width * 0.62))
	return lerpf(comfy_w, maxf(comfy_w, hi_w), rng.next_float() * 0.65)


static func _pick_window_offset_meters(
	full_width: float,
	max_offset: float,
	target_width: float,
	min_narrow_w: float,
	rng: DeterministicRng
) -> float:
	if max_offset <= 0.05:
		return 0.0
	# On narrower tracks keep wider chutes centered; allow asymmetric shifts on wide tracks or tight chutes.
	if full_width <= 4.6 and target_width >= min_narrow_w + 0.6:
		return 0.0
	return (rng.next_float() * 2.0 - 1.0) * max_offset


static func _is_span_clear(
	samples: Array[SimTypes.TrackSampleData],
	lo_idx: int,
	start_idx: int,
	end_idx: int,
	avoid_s: float = -1.0,
	avoid_radius: float = 0.0
) -> bool:
	var n: int = samples.size()
	var check_lo: int = maxi(lo_idx, start_idx - 4)
	var check_hi: int = mini(n, end_idx + 4)
	if end_idx - start_idx < 4:
		return false
	for i in range(check_lo, check_hi):
		var smp := samples[i]
		if smp.is_gap or smp.is_loop or smp.stunt_floor_speed > 0.0:
			return false
		if avoid_s >= 0.0 and avoid_radius > 0.0 and absf(smp.s - avoid_s) < avoid_radius:
			return false
	return true


static func _apply_envelope_span(
	samples: Array[SimTypes.TrackSampleData],
	start_idx: int,
	end_idx: int,
	s0: float,
	taper_in_len: float,
	hold_len: float,
	taper_out_len: float,
	base_hw: float,
	target_hw: float,
	target_off: float
) -> void:
	var s1: float = s0 + taper_in_len
	var s2: float = s1 + hold_len
	var s3: float = s2 + taper_out_len
	for i in range(start_idx, end_idx):
		var smp := samples[i]
		var s: float = smp.s
		var blend: float = 0.0
		if s <= s0 or s >= s3:
			blend = 0.0
		elif s < s1:
			var u: float = clampf((s - s0) / maxf(0.001, taper_in_len), 0.0, 1.0)
			blend = u * u * (3.0 - 2.0 * u)
		elif s <= s2:
			blend = 1.0
		else:
			var u_out: float = clampf((s3 - s) / maxf(0.001, taper_out_len), 0.0, 1.0)
			blend = u_out * u_out * (3.0 - 2.0 * u_out)
		smp.half_width = lerpf(base_hw, target_hw, blend)
		smp.width_offset = lerpf(0.0, target_off, blend)
