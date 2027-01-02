class_name TrackRelaxer extends RefCounted
## Post-build curvature/grade/clearance relaxer and danger-zone force-wall scorer.
## Softens sharp bends and slope transitions, resolves non-adjacent track overlaps,
## and populates left_guard_intensity / right_guard_intensity on every sample.


static func relax_and_score_course(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null,
	_style: String = "mixed",
	smooth_passes: int = 3
) -> void:
	if course == null or course.samples.size() < 6:
		return

	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var n: int = samples.size()
	var is_closed: bool = course.is_closed_loop
	var max_y: float = TrackQualitySpec.effective_max_track_y(blueprint)
	var min_y: float = TrackQualitySpec.effective_min_track_y(blueprint)

	var pinned := _build_pinned_mask(samples, course.total_length, is_closed)

	# 1. Gentle Laplacian XZ/Y smoothing on interior non-pinned samples.
	if smooth_passes > 0:
		var scratch_pos := PackedVector3Array()
		scratch_pos.resize(n)
		for _p in range(smooth_passes):
			for i in range(n):
				scratch_pos[i] = samples[i].pos
			for i in range(1, n - 1):
				if pinned[i] != 0:
					continue
				var prev_p: Vector3 = samples[i - 1].pos
				var cur_p: Vector3 = samples[i].pos
				var next_p: Vector3 = samples[i + 1].pos
				var avg_xz := Vector3(
					prev_p.x * 0.25 + cur_p.x * 0.5 + next_p.x * 0.25,
					prev_p.y * 0.28 + cur_p.y * 0.44 + next_p.y * 0.28,
					prev_p.z * 0.25 + cur_p.z * 0.5 + next_p.z * 0.25
				)
				avg_xz.y = clampf(avg_xz.y, min_y, max_y)
				if blueprint != null and not blueprint.obstacles.is_empty():
					if not blueprint.is_point_clear(avg_xz, maxf(0.5, samples[i].half_width), 1.4):
						continue
				scratch_pos[i] = avg_xz
			for i in range(1, n - 1):
				if pinned[i] == 0:
					samples[i].pos = scratch_pos[i]

	# 2. Resolve any self-overlap clearance violations by gently lifting the upper overpass.
	_resolve_self_overlaps(samples, is_closed, pinned, min_y, max_y, blueprint)

	# 2b. Coupled turn + uphill climb flattening ("no corkscrew" pass).
	_flatten_corkscrew_climbs(samples, pinned, min_y, max_y)

	# 3. Recompute arc lengths, tangents, normals, curvatures, and keep closed seam locked.
	_recompute_geometry_frames(samples, is_closed)
	TrackGeometry.recompute_curvatures(samples, 0, is_closed)

	# 4. Score outer-rail danger force walls (downhill turns, post-jump turns, tight hairpins).
	compute_guard_intensities(samples, is_closed)


static func _build_pinned_mask(
	samples: Array[SimTypes.TrackSampleData],
	total_len: float,
	is_closed: bool
) -> PackedByteArray:
	var n: int = samples.size()
	var pinned := PackedByteArray()
	pinned.resize(n)
	pinned.fill(0)

	var end_pin_s: float = maxf(0.0, total_len - 16.0)
	for i in range(n):
		var smp: SimTypes.TrackSampleData = samples[i]
		if smp == null or smp.is_gap or smp.is_loop:
			pinned[i] = 1
			continue
		if not is_closed:
			if i <= 14 or i >= n - 10 or smp.s >= end_pin_s:
				pinned[i] = 1
		else:
			if i <= 2 or i >= n - 3:
				pinned[i] = 1
		# Keep a 4-sample safety collar around loops and gaps pinned so stunt lips stay exact.
		if smp.is_gap or smp.is_loop:
			for k in range(maxi(0, i - 4), mini(n, i + 5)):
				pinned[k] = 1
	return pinned


static func _resolve_self_overlaps(
	samples: Array[SimTypes.TrackSampleData],
	is_closed: bool,
	pinned: PackedByteArray,
	min_y: float,
	max_y: float,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> void:
	var n: int = samples.size()
	for _attempt in range(2):
		var overlaps := TrackSelfClearance.find_overlaps(samples, is_closed)
		if overlaps.is_empty():
			return
		var applied: bool = false
		for ov in overlaps:
			var a: SimTypes.TrackSampleData = samples[ov.idx_a]
			var b: SimTypes.TrackSampleData = samples[ov.idx_b]
			var needed: float = (TrackQualitySpec.MIN_SELF_CLEARANCE_Y + 0.35) - ov.dy
			if needed <= 0.05:
				continue
			var lift_idx: int = ov.idx_a if a.pos.y >= b.pos.y else ov.idx_b
			if pinned[lift_idx] != 0:
				lift_idx = ov.idx_b if lift_idx == ov.idx_a else ov.idx_a
			if pinned[lift_idx] != 0:
				continue
			var target_y: float = samples[lift_idx].pos.y + needed
			if target_y > max_y:
				continue
			var window: int = 18
			for k in range(maxi(1, lift_idx - window), mini(n - 1, lift_idx + window + 1)):
				if pinned[k] != 0:
					continue
				var t: float = absf(float(k - lift_idx)) / float(window)
				var w: float = 0.5 * (1.0 + cos(t * PI))
				var cand := Vector3(samples[k].pos.x, clampf(samples[k].pos.y + needed * w, min_y, max_y), samples[k].pos.z)
				if blueprint != null and not blueprint.obstacles.is_empty():
					if not blueprint.is_point_clear(cand, maxf(0.5, samples[k].half_width), 1.4):
						continue
				samples[k].pos = cand
				applied = true
		if not applied:
			return


static func _flatten_corkscrew_climbs(
	samples: Array[SimTypes.TrackSampleData],
	pinned: PackedByteArray,
	min_y: float,
	max_y: float
) -> void:
	var n: int = samples.size()
	if n < 4:
		return
	for _pass in range(3):
		for i in range(1, n - 1):
			if pinned[i] != 0:
				continue
			var prev_p: Vector3 = samples[i - 1].pos
			var cur_p: Vector3 = samples[i].pos
			var next_p: Vector3 = samples[i + 1].pos
			var dy: float = next_p.y - prev_p.y
			if dy <= 0.05:
				continue
			var v1 := Vector2(cur_p.x - prev_p.x, cur_p.z - prev_p.z)
			var v2 := Vector2(next_p.x - cur_p.x, next_p.z - cur_p.z)
			var l1: float = v1.length()
			var l2: float = v2.length()
			if l1 < 0.05 or l2 < 0.05:
				continue
			var sin_ang: float = absf(v1.x * v2.y - v1.y * v2.x) / (l1 * l2)
			var avg_l: float = maxf(0.25, 0.5 * (l1 + l2))
			var est_curv: float = sin_ang / avg_l
			var est_tan_y: float = dy / maxf(0.5, l1 + l2)
			if est_curv * est_tan_y > TrackQualitySpec.MAX_CORKSCREW_PRODUCT:
				var target_y: float = lerpf(cur_p.y, 0.5 * (prev_p.y + next_p.y) - 0.12 * dy, 0.45)
				samples[i].pos.y = clampf(target_y, min_y, max_y)


static func _recompute_geometry_frames(
	samples: Array[SimTypes.TrackSampleData],
	is_closed: bool
) -> void:
	var n: int = samples.size()
	if n < 2:
		return
	var accum_s: float = 0.0
	samples[0].s = 0.0
	for i in range(1, n):
		accum_s += maxf(1e-4, samples[i].pos.distance_to(samples[i - 1].pos))
		samples[i].s = accum_s

	for i in range(n):
		var smp: SimTypes.TrackSampleData = samples[i]
		if smp.is_loop or smp.is_gap:
			continue
		var prev_i: int = (i - 1 + n - 1) % (n - 1) if (is_closed and i == 0) else maxi(0, i - 1)
		var next_i: int = 1 if (is_closed and i == n - 1) else mini(n - 1, i + 1)
		var delta := samples[next_i].pos - samples[prev_i].pos
		var tan := Vec3Math.safe_normalize(delta, smp.tangent)
		var flat_right := Vec3Math.safe_normalize(Vector3(-tan.z, 0.0, tan.x), Vector3.RIGHT)
		var base_up := Vec3Math.safe_normalize(flat_right.cross(tan), Vector3.UP)
		smp.tangent = tan
		if absf(smp.bank_angle) > 1e-4:
			smp.normal = TrackGeometry.rotate_around_axis(base_up, tan, -smp.bank_angle)
			smp.right = Vec3Math.safe_normalize(tan.cross(smp.normal), flat_right)
		else:
			smp.normal = base_up
			smp.right = flat_right
	if is_closed and n >= 2:
		var f0 := samples[0]
		var fn := samples[n - 1]
		fn.tangent = f0.tangent
		fn.normal = f0.normal
		fn.right = f0.right
		fn.bank_angle = f0.bank_angle


## Computes smoothed per-side force-wall visibility intensity (0..1) on danger zones:
## - Outer rail of downhill turns
## - Outer rail of turns within 24m after a jump landing
## - Outer rail of tight hairpins
static func compute_guard_intensities(
	samples: Array[SimTypes.TrackSampleData],
	is_closed: bool = false
) -> void:
	var n: int = samples.size()
	if n < 2:
		return
	var raw_left := PackedFloat32Array()
	var raw_right := PackedFloat32Array()
	raw_left.resize(n)
	raw_right.resize(n)
	raw_left.fill(0.0)
	raw_right.fill(0.0)

	var dist_since_gap: float = 999.0
	for i in range(n):
		var smp: SimTypes.TrackSampleData = samples[i]
		if smp == null:
			continue
		if i > 0:
			dist_since_gap += maxf(0.0, smp.s - samples[i - 1].s)
		if smp.is_gap:
			dist_since_gap = 0.0
			continue
		if smp.is_loop:
			continue

		var curv: float = smp.curvature_lateral
		var abs_curv: float = absf(curv)
		if abs_curv < 0.014:
			continue

		var slope_down: float = clampf((-smp.tangent.y - 0.05) / 0.25, 0.0, 1.0)
		var post_jump: float = clampf(1.0 - dist_since_gap / 24.0, 0.0, 1.0)
		var hairpin: float = clampf((abs_curv - 0.032) / 0.045, 0.0, 1.0)
		var turn_factor: float = clampf((abs_curv - 0.014) / 0.048, 0.0, 1.0)

		var danger: float = clampf(
			turn_factor * (0.45 * slope_down + 0.55 * post_jump) + hairpin * 0.65,
			0.0,
			1.0
		)
		if danger <= 0.05:
			continue

		# Outer rail is opposite the turn center (positive curv turns left -> right rail is outer).
		if curv > 0.0:
			raw_right[i] = maxf(raw_right[i], danger)
			raw_left[i] = maxf(raw_left[i], danger * 0.22)
		else:
			raw_left[i] = maxf(raw_left[i], danger)
			raw_right[i] = maxf(raw_right[i], danger * 0.22)

	var r: int = TrackQualitySpec.GUARD_RAMP_SAMPLES
	for i in range(n):
		var best_l: float = 0.0
		var best_r: float = 0.0
		for k in range(-r, r + 1):
			var idx: int = (i + k + n) % n if is_closed else clampi(i + k, 0, n - 1)
			var w: float = 1.0 - (float(abs(k)) / float(r + 1))
			best_l = maxf(best_l, raw_left[idx] * w)
			best_r = maxf(best_r, raw_right[idx] * w)
		samples[i].left_guard_intensity = clampf(best_l, 0.0, 1.0)
		samples[i].right_guard_intensity = clampf(best_r, 0.0, 1.0)
