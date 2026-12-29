class_name TrackHazardMesh extends RefCounted
## Zero-extra-draw-call geometry helpers rendering irregular jagged see-through
## big holes, snapped deck-thickness rim walls, stress-whitened fracture creases,
## and sheared broken-side rail gaps directly inside ToyPlasticTrackProvider's
## ArrayMesh accumulators. Dispatches per-kind geometry via HazardMeshRegistry.

const WALL_THICKNESS: float = 0.13
## Darkened snapped cross-section wall tinted slightly frosted so it matches any track color.
const RIM_COLOR := Color(0.22, 0.19, 0.18, 0.92)
## Pale stress-whitened crease lip (low alpha triggers v_stress whitening on textured floor decks).
const STRESS_LIP_COLOR := Color(1.0, 0.97, 0.94, 0.24)
## Dark hairline fracture core for snapped edge cracks.
const CRACK_CORE_COLOR := Color(0.08, 0.07, 0.06, 1.0)
## High-contrast amber warning chevron painted upstream of major dropouts for readability at speed.
const HAZARD_WARN_AMBER := Color(0.96, 0.72, 0.14, 1.0)
const HAZARD_WARN_DARK := Color(0.14, 0.16, 0.22, 1.0)
const MAX_SUBDIV_LEN_M: float = 0.72
const MAX_SUBDIV_STEPS: int = 3
const STRESS_BAND_M: float = 0.12


class _SliceFrame extends RefCounted:
	var s: float = 0.0
	var pos: Vector3 = Vector3.ZERO
	var tangent: Vector3 = Vector3.FORWARD
	var flat_right: Vector3 = Vector3.RIGHT
	var flat_up: Vector3 = Vector3.UP
	var left_wall_x: float = 0.0
	var right_wall_x: float = 0.0
	var left_floor_y: float = 0.0
	var right_floor_y: float = 0.0
	var left_wall_height: float = 0.36
	var right_wall_height: float = 0.36
	var floor_under: float = 0.14
	var ao: float = 1.0


static func append_floor_with_hazards(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array,
	base_floor_steps: int,
	cap_start: bool,
	cap_end: bool,
	hazards: Array[SimTypes.TrackHazardData]
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return

	var fa := _SliceFrame.new()
	var fb := _SliceFrame.new()
	var cols_intact: int = maxi(base_floor_steps, 4)

	var intact_start: int = -1
	for i in range(n - 1):
		var s0 := run_samples[i]
		var s1 := run_samples[i + 1]
		var seg_hazard: SimTypes.TrackHazardData = _find_segment_hazard(hazards, s0.s, s1.s)
		if seg_hazard == null:
			if intact_start < 0:
				intact_start = i
			continue

		if intact_start >= 0:
			_flush_intact_floor_span(
				acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, cols_intact, intact_start, i
			)
			intact_start = -1

		var rg0 := rg_pool[i]
		var rg1 := rg_pool[i + 1]
		var u0: float = floor_under_arr[i]
		var u1: float = floor_under_arr[i + 1]
		var ao0: float = sec_ao_arr[i]
		var ao1: float = sec_ao_arr[i + 1]
		var seg_len: float = maxf(0.05, s1.s - s0.s)
		var sub_n: int = clampi(int(ceil(seg_len / MAX_SUBDIV_LEN_M)), 2, MAX_SUBDIV_STEPS)
		for st in range(sub_n):
			var t0: float = float(st) / float(sub_n)
			var t1: float = float(st + 1) / float(sub_n)
			_fill_frame_lerp(fa, s0, s1, rg0, rg1, u0, u1, ao0, ao1, t0)
			_fill_frame_lerp(fb, s0, s1, rg0, rg1, u0, u1, ao0, ao1, t1)
			_emit_hazard_slice(acc, fa, fb, hazards)

	if intact_start >= 0:
		_flush_intact_floor_span(
			acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, cols_intact, intact_start, n - 1
		)

	if cap_start:
		ToyPlasticTrackProvider.append_rect_end_cap(acc, run_samples[0], rg_pool[0], floor_under_arr[0], true)
	if cap_end:
		ToyPlasticTrackProvider.append_rect_end_cap(acc, run_samples[n - 1], rg_pool[n - 1], floor_under_arr[n - 1], false)

	_append_all_crack_details(acc, run_samples, rg_pool, hazards)


static func _flush_intact_floor_span(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array,
	floor_steps: int,
	idx_start: int,
	idx_end: int
) -> void:
	if idx_end <= idx_start:
		return
	var span_samples: Array[SimTypes.TrackSampleData] = []
	var span_rgs: Array[TrackGeometry.TrackRailGeometry] = []
	var span_under := PackedFloat32Array()
	var span_ao := PackedFloat32Array()
	for j in range(idx_start, idx_end + 1):
		span_samples.append(run_samples[j])
		span_rgs.append(rg_pool[j])
		span_under.append(floor_under_arr[j])
		span_ao.append(sec_ao_arr[j])
	ToyPlasticTrackProvider.append_closed_floor_run(
		acc, span_samples, span_rgs, span_under, span_ao, floor_steps, false, false
	)


static func _find_segment_hazard(
	hazards: Array[SimTypes.TrackHazardData],
	s0: float,
	s1: float
) -> SimTypes.TrackHazardData:
	var pad_s0: float = s0 - 0.05
	var pad_s1: float = s1 + 0.05
	for h in hazards:
		if h.s_end < pad_s0:
			continue
		if h.s_start > pad_s1:
			break
		if not h.is_cutout():
			continue
		return h
	return null


static func _fill_frame_direct(
	out: _SliceFrame,
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	floor_under: float,
	ao: float
) -> void:
	out.s = smp.s
	out.pos = smp.pos
	out.tangent = smp.tangent
	out.flat_right = rg.flat_right
	out.flat_up = rg.flat_up
	out.left_wall_x = rg.left_wall_x
	out.right_wall_x = rg.right_wall_x
	out.left_floor_y = rg.left_floor_y
	out.right_floor_y = rg.right_floor_y
	out.left_wall_height = rg.left_wall_height
	out.right_wall_height = rg.right_wall_height
	out.floor_under = floor_under
	out.ao = ao


static func _fill_frame_lerp(
	out: _SliceFrame,
	s0: SimTypes.TrackSampleData,
	s1: SimTypes.TrackSampleData,
	rg0: TrackGeometry.TrackRailGeometry,
	rg1: TrackGeometry.TrackRailGeometry,
	u0: float,
	u1: float,
	ao0: float,
	ao1: float,
	t: float
) -> void:
	out.s = lerpf(s0.s, s1.s, t)
	out.pos = s0.pos.lerp(s1.pos, t)
	out.tangent = Vec3Math.safe_normalize(s0.tangent.lerp(s1.tangent, t), s0.tangent)
	out.flat_right = Vec3Math.safe_normalize(rg0.flat_right.lerp(rg1.flat_right, t), rg0.flat_right)
	out.flat_up = Vec3Math.safe_normalize(rg0.flat_up.lerp(rg1.flat_up, t), rg0.flat_up)
	out.left_wall_x = lerpf(rg0.left_wall_x, rg1.left_wall_x, t)
	out.right_wall_x = lerpf(rg0.right_wall_x, rg1.right_wall_x, t)
	out.left_floor_y = lerpf(rg0.left_floor_y, rg1.left_floor_y, t)
	out.right_floor_y = lerpf(rg0.right_floor_y, rg1.right_floor_y, t)
	out.left_wall_height = lerpf(rg0.left_wall_height, rg1.left_wall_height, t)
	out.right_wall_height = lerpf(rg0.right_wall_height, rg1.right_wall_height, t)
	out.floor_under = lerpf(u0, u1, t)
	out.ao = lerpf(ao0, ao1, t)


static func _frame_floor_y(f: _SliceFrame, lx: float) -> float:
	var span: float = maxf(1e-4, f.right_wall_x - f.left_wall_x)
	var frac: float = clampf((lx - f.left_wall_x) / span, 0.0, 1.0)
	return lerpf(f.left_floor_y, f.right_floor_y, frac)


static func _frame_u(f: _SliceFrame, lx: float) -> float:
	var span: float = maxf(1e-4, f.right_wall_x - f.left_wall_x)
	var frac: float = clampf((lx - f.left_wall_x) / span, 0.0, 1.0)
	return 0.2 + 0.6 * frac


static func _frame_deck_ao(f: _SliceFrame, lx: float) -> float:
	var span: float = maxf(1e-4, f.right_wall_x - f.left_wall_x)
	var frac: float = clampf((lx - f.left_wall_x) / span, 0.0, 1.0)
	var edge_d: float = minf(frac, 1.0 - frac)
	return (0.86 if edge_d < 0.04 else (0.94 if edge_d < 0.25 else 1.0)) * f.ao


static func _emit_outer_left(acc: TrackMeshUtil.MeshAccum, fa: _SliceFrame, fb: _SliceFrame) -> void:
	var v0: float = fa.s * 0.25
	var v1: float = fb.s * 0.25
	var lo0 := fa.pos + fa.flat_right * (fa.left_wall_x - WALL_THICKNESS) + fa.flat_up * (fa.left_floor_y - 0.005)
	var li0 := fa.pos + fa.flat_right * fa.left_wall_x + fa.flat_up * fa.left_floor_y
	var lo1 := fb.pos + fb.flat_right * (fb.left_wall_x - WALL_THICKNESS) + fb.flat_up * (fb.left_floor_y - 0.005)
	var li1 := fb.pos + fb.flat_right * fb.left_wall_x + fb.flat_up * fb.left_floor_y
	var ao_s: float = 0.88 * fa.ao
	_emit_quad_facing(acc, lo0, lo1, li1, li0, fa.flat_up, Vector2(0.02, v0), Vector2(0.2, v1), Color(ao_s, ao_s, ao_s, 1.0))
	var lb0 := lo0 - fa.flat_up * (fa.floor_under - 0.005)
	var lb1 := lo1 - fb.flat_up * (fb.floor_under - 0.005)
	var ao_e: float = 0.86 * fa.ao
	_emit_quad_facing(acc, lb0, lb1, lo1, lo0, -fa.flat_right, Vector2(0.02, v0), Vector2(0.02, v1), Color(ao_e, ao_e, ao_e, 1.0))


static func _emit_outer_right(acc: TrackMeshUtil.MeshAccum, fa: _SliceFrame, fb: _SliceFrame) -> void:
	var v0: float = fa.s * 0.25
	var v1: float = fb.s * 0.25
	var ri0 := fa.pos + fa.flat_right * fa.right_wall_x + fa.flat_up * fa.right_floor_y
	var ro0 := fa.pos + fa.flat_right * (fa.right_wall_x + WALL_THICKNESS) + fa.flat_up * (fa.right_floor_y - 0.005)
	var ri1 := fb.pos + fb.flat_right * fb.right_wall_x + fb.flat_up * fb.right_floor_y
	var ro1 := fb.pos + fb.flat_right * (fb.right_wall_x + WALL_THICKNESS) + fb.flat_up * (fb.right_floor_y - 0.005)
	var ao_s: float = 0.88 * fa.ao
	_emit_quad_facing(acc, ri0, ri1, ro1, ro0, fa.flat_up, Vector2(0.8, v0), Vector2(0.98, v1), Color(ao_s, ao_s, ao_s, 1.0))
	var rb0 := ro0 - fa.flat_up * (fa.floor_under - 0.005)
	var rb1 := ro1 - fb.flat_up * (fb.floor_under - 0.005)
	var ao_e: float = 0.86 * fa.ao
	_emit_quad_facing(acc, ro0, ro1, rb1, rb0, fa.flat_right, Vector2(0.98, v0), Vector2(0.98, v1), Color(ao_e, ao_e, ao_e, 1.0))


static func _emit_intact_slice(
	acc: TrackMeshUtil.MeshAccum,
	fa: _SliceFrame,
	fb: _SliceFrame,
	cols: int
) -> void:
	_emit_outer_left(acc, fa, fb)
	_emit_outer_right(acc, fa, fb)
	var inv_c: float = 1.0 / float(cols)
	for k in range(cols):
		var t0: float = float(k) * inv_c
		var t1: float = float(k + 1) * inv_c
		var xa0: float = lerpf(fa.left_wall_x, fa.right_wall_x, t0)
		var xb0: float = lerpf(fa.left_wall_x, fa.right_wall_x, t1)
		var xa1: float = lerpf(fb.left_wall_x, fb.right_wall_x, t0)
		var xb1: float = lerpf(fb.left_wall_x, fb.right_wall_x, t1)
		_emit_deck_strip(acc, fa, fb, xa0, xb0, xa1, xb1, false, false)


static func _emit_deck_strip(
	acc: TrackMeshUtil.MeshAccum,
	fa: _SliceFrame,
	fb: _SliceFrame,
	xa0: float,
	xb0: float,
	xa1: float,
	xb1: float,
	stress_left: bool,
	stress_right: bool
) -> void:
	var w0: float = xb0 - xa0
	var w1: float = xb1 - xa1
	if w0 <= 0.004 and w1 <= 0.004:
		return

	var v0: float = fa.s * 0.25
	var v1: float = fb.s * 0.25

	if stress_left or stress_right:
		# Split a thin chalky stress-whitened crease lip right along the snapped plastic edge.
		var band_l0: float = minf(STRESS_BAND_M, maxf(0.0, w0 * 0.45)) if stress_left else 0.0
		var band_l1: float = minf(STRESS_BAND_M, maxf(0.0, w1 * 0.45)) if stress_left else 0.0
		var band_r0: float = minf(STRESS_BAND_M, maxf(0.0, w0 * 0.45)) if stress_right else 0.0
		var band_r1: float = minf(STRESS_BAND_M, maxf(0.0, w1 * 0.45)) if stress_right else 0.0
		var mid_a0: float = xa0 + band_l0
		var mid_b0: float = xb0 - band_r0
		var mid_a1: float = xa1 + band_l1
		var mid_b1: float = xb1 - band_r1
		if stress_left:
			_emit_top_quad_vcol(acc, fa, fb, xa0, mid_a0, xa1, mid_a1, STRESS_LIP_COLOR, _normal_col(fa, mid_a0), STRESS_LIP_COLOR, _normal_col(fb, mid_a1), v0, v1)
		if mid_b0 > mid_a0 + 0.002 or mid_b1 > mid_a1 + 0.002:
			_emit_top_quad_vcol(acc, fa, fb, mid_a0, mid_b0, mid_a1, mid_b1, _normal_col(fa, mid_a0), _normal_col(fa, mid_b0), _normal_col(fb, mid_a1), _normal_col(fb, mid_b1), v0, v1)
		if stress_right:
			_emit_top_quad_vcol(acc, fa, fb, mid_b0, xb0, mid_b1, xb1, _normal_col(fa, mid_b0), STRESS_LIP_COLOR, _normal_col(fb, mid_b1), STRESS_LIP_COLOR, v0, v1)
	else:
		var xm0: float = (xa0 + xb0) * 0.5
		var xm1: float = (xa1 + xb1) * 0.5
		var c0 := _normal_col(fa, xm0)
		var c1 := _normal_col(fb, xm1)
		_emit_top_quad_vcol(acc, fa, fb, xa0, xb0, xa1, xb1, c0, c0, c1, c1, v0, v1)

	# Bottom underside matches the exact top cutout silhouette so holes are 100% see-through from below too.
	var ba0 := fa.pos + fa.flat_right * xa0 + fa.flat_up * (_frame_floor_y(fa, xa0) - fa.floor_under)
	var bb0 := fa.pos + fa.flat_right * xb0 + fa.flat_up * (_frame_floor_y(fa, xb0) - fa.floor_under)
	var ba1 := fb.pos + fb.flat_right * xa1 + fb.flat_up * (_frame_floor_y(fb, xa1) - fb.floor_under)
	var bb1 := fb.pos + fb.flat_right * xb1 + fb.flat_up * (_frame_floor_y(fb, xb1) - fb.floor_under)
	var bot_ao: float = fa.ao * 0.78
	_emit_quad_facing(acc, bb0, bb1, ba1, ba0, -fa.flat_up, Vector2(0.02, v0), Vector2(0.12, v1), Color(bot_ao, bot_ao, bot_ao, 1.0))


static func _normal_col(f: _SliceFrame, lx: float) -> Color:
	var c_ao: float = _frame_deck_ao(f, lx)
	return Color(c_ao, c_ao, c_ao, 1.0)


static func _emit_top_quad_vcol(
	acc: TrackMeshUtil.MeshAccum,
	fa: _SliceFrame,
	fb: _SliceFrame,
	xa0: float,
	xb0: float,
	xa1: float,
	xb1: float,
	ca0: Color,
	cb0: Color,
	ca1: Color,
	cb1: Color,
	v0: float,
	v1: float
) -> void:
	var ta0 := fa.pos + fa.flat_right * xa0 + fa.flat_up * _frame_floor_y(fa, xa0)
	var tb0 := fa.pos + fa.flat_right * xb0 + fa.flat_up * _frame_floor_y(fa, xb0)
	var ta1 := fb.pos + fb.flat_right * xa1 + fb.flat_up * _frame_floor_y(fb, xa1)
	var tb1 := fb.pos + fb.flat_right * xb1 + fb.flat_up * _frame_floor_y(fb, xb1)
	var nrm := fa.flat_up
	var i0: int = acc.push_vertex(ta0, nrm, Vector2(_frame_u(fa, xa0), v0), ca0)
	var i1: int = acc.push_vertex(ta1, nrm, Vector2(_frame_u(fb, xa1), v1), ca1)
	var i2: int = acc.push_vertex(tb1, nrm, Vector2(_frame_u(fb, xb1), v1), cb1)
	var i3: int = acc.push_vertex(tb0, nrm, Vector2(_frame_u(fa, xb0), v0), cb0)
	var cross_n: Vector3 = (ta1 - ta0).cross(tb1 - ta0)
	if cross_n.dot(nrm) <= 0.0:
		acc.push_quad_cw(i0, i1, i2, i3)
	else:
		acc.push_quad_cw(i0, i3, i2, i1)


static func _emit_snapped_rim_wall(
	acc: TrackMeshUtil.MeshAccum,
	fa: _SliceFrame,
	fb: _SliceFrame,
	x0: float,
	x1: float,
	face_sign: float
) -> void:
	var t0 := fa.pos + fa.flat_right * x0 + fa.flat_up * _frame_floor_y(fa, x0)
	var b0 := t0 - fa.flat_up * fa.floor_under
	var t1 := fb.pos + fb.flat_right * x1 + fb.flat_up * _frame_floor_y(fb, x1)
	var b1 := t1 - fb.flat_up * fb.floor_under
	var edge_dir: Vector3 = t1 - t0
	var out_n: Vector3 = (edge_dir.cross(fa.flat_up)).normalized() * face_sign
	if out_n.is_zero_approx():
		out_n = fa.flat_right * face_sign
	_emit_quad_facing(acc, b0, b1, t1, t0, out_n, Vector2(0.04, fa.s * 0.25), Vector2(0.14, fb.s * 0.25), RIM_COLOR)
	# Subtle dark underside stiffening-rib bevel lip inside the broken rim so holes read with real depth.
	var rib_a := b0 + fa.flat_right * (0.045 * face_sign)
	var rib_b := b1 + fb.flat_right * (0.045 * face_sign)
	_emit_quad_facing(acc, rib_a, rib_b, b1, b0, -fa.flat_up, Vector2(0.02, fa.s * 0.25), Vector2(0.12, fb.s * 0.25), CRACK_CORE_COLOR)


static func _get_cutout_opening(h: SimTypes.TrackHazardData, s: float) -> Vector2:
	return TrackHazards.get_jagged_cutout_span_at(h, s)


static func _sample_visual_opening(
	hazards: Array[SimTypes.TrackHazardData],
	s: float
) -> Array:
	# Returns [active_bool, cut_left, cut_right, hazard_kind, hazard_side] for any opening at `s`.
	for h in hazards:
		if h.s_end < s:
			continue
		if h.s_start > s:
			break
		var handler: Dictionary = HazardMeshRegistry.get_handler(h.kind)
		if handler.is_empty():
			continue
		var opening_fn: Callable = handler.get("get_opening_span", Callable())
		if not opening_fn.is_valid():
			continue
		var sp: Vector2 = opening_fn.call(h, s)
		if sp.x <= sp.y:
			return [true, sp.x, sp.y, h.kind, h.side]
	return [false, 0.0, 0.0, "", 0]


static func _emit_hazard_slice(
	acc: TrackMeshUtil.MeshAccum,
	fa: _SliceFrame,
	fb: _SliceFrame,
	hazards: Array[SimTypes.TrackHazardData]
) -> void:
	var s_mid: float = (fa.s + fb.s) * 0.5
	var oa: Array = _sample_visual_opening(hazards, fa.s)
	var ob: Array = _sample_visual_opening(hazards, fb.s)
	var om: Array = _sample_visual_opening(hazards, s_mid)

	var a_on: bool = bool(oa[0])
	var b_on: bool = bool(ob[0])
	var m_on: bool = bool(om[0])

	if not a_on and not b_on and not m_on:
		_emit_intact_slice(acc, fa, fb, 4)
		return

	var kind: String = str(om[3] if m_on else (oa[3] if a_on else ob[3]))
	var side: int = int(om[4] if m_on else (oa[4] if a_on else ob[4]))
	var is_open_edge: bool = kind == OpenEdgeHazard.KIND
	var la: float = float(oa[1])
	var ra: float = float(oa[2])
	var lb: float = float(ob[1])
	var rb: float = float(ob[2])

	# Smoothly taper opening to a sharp fracture point when entering/exiting a hazard span.
	if not a_on and b_on:
		if is_open_edge and side < 0:
			la = fa.left_wall_x - WALL_THICKNESS
			ra = fa.left_wall_x
		elif is_open_edge and side > 0:
			la = fa.right_wall_x
			ra = fa.right_wall_x + WALL_THICKNESS
		else:
			var pt_a: float = (lb + rb) * 0.5
			la = pt_a
			ra = pt_a
	elif a_on and not b_on:
		if is_open_edge and side < 0:
			lb = fb.left_wall_x - WALL_THICKNESS
			rb = fb.left_wall_x
		elif is_open_edge and side > 0:
			lb = fb.right_wall_x
			rb = fb.right_wall_x + WALL_THICKNESS
		else:
			var pt_b: float = (la + ra) * 0.5
			lb = pt_b
			rb = pt_b
	elif not a_on and not b_on and m_on:
		var lm: float = float(om[1])
		var rm: float = float(om[2])
		var mid_pt: float = (lm + rm) * 0.5
		la = mid_pt
		ra = mid_pt
		lb = mid_pt
		rb = mid_pt

	# Clamp cutouts cleanly against the active deck span at each end.
	var left_broken: bool = is_open_edge and side < 0 and (a_on or b_on)
	var right_broken: bool = is_open_edge and side > 0 and (a_on or b_on)

	if not left_broken:
		_emit_outer_left(acc, fa, fb)
	if not right_broken:
		_emit_outer_right(acc, fa, fb)

	if left_broken:
		var inner_a: float = clampf(ra, fa.left_wall_x, fa.right_wall_x - 0.15)
		var inner_b: float = clampf(rb, fb.left_wall_x, fb.right_wall_x - 0.15)
		_emit_deck_strip(acc, fa, fb, inner_a, fa.right_wall_x, inner_b, fb.right_wall_x, true, false)
		_emit_snapped_rim_wall(acc, fa, fb, inner_a, inner_b, -1.0)
	elif right_broken:
		var inner_a: float = clampf(la, fa.left_wall_x + 0.15, fa.right_wall_x)
		var inner_b: float = clampf(lb, fb.left_wall_x + 0.15, fb.right_wall_x)
		_emit_deck_strip(acc, fa, fb, fa.left_wall_x, inner_a, fb.left_wall_x, inner_b, false, true)
		_emit_snapped_rim_wall(acc, fa, fb, inner_a, inner_b, 1.0)
	else:
		# Interior cutout fallback for future custom track hazards.
		var cl_a: float = clampf(la, fa.left_wall_x + 0.08, fa.right_wall_x - 0.08)
		var cr_a: float = clampf(ra, cl_a, fa.right_wall_x - 0.08)
		var cl_b: float = clampf(lb, fb.left_wall_x + 0.08, fb.right_wall_x - 0.08)
		var cr_b: float = clampf(rb, cl_b, fb.right_wall_x - 0.08)
		_emit_deck_strip(acc, fa, fb, fa.left_wall_x, cl_a, fb.left_wall_x, cl_b, false, true)
		_emit_deck_strip(acc, fa, fb, cr_a, fa.right_wall_x, cr_b, fb.right_wall_x, true, false)
		if (cr_a - cl_a) > 0.01 or (cr_b - cl_b) > 0.01:
			_emit_snapped_rim_wall(acc, fa, fb, cl_a, cl_b, 1.0)
			_emit_snapped_rim_wall(acc, fa, fb, cr_a, cr_b, -1.0)


static func _append_all_crack_details(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	hazards: Array[SimTypes.TrackHazardData]
) -> void:
	var s_lo: float = run_samples[0].s
	var s_hi: float = run_samples[run_samples.size() - 1].s
	var f_tmp := _SliceFrame.new()
	for h in hazards:
		if h.s_end < s_lo or h.s_start > s_hi:
			continue
		var handler: Dictionary = HazardMeshRegistry.get_handler(h.kind)
		if handler.is_empty():
			continue
		var detail_fn: Callable = handler.get("append_details", Callable())
		if detail_fn.is_valid():
			detail_fn.call(acc, run_samples, rg_pool, h, f_tmp)


static func _fill_frame_at_s(
	out: _SliceFrame,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	target_s: float
) -> void:
	var n: int = run_samples.size()
	var idx: int = _find_nearest_idx(run_samples, target_s)
	var idx1: int = mini(idx + 1, n - 1)
	var s0 := run_samples[idx]
	var s1 := run_samples[idx1]
	var ds: float = s1.s - s0.s
	var t: float = clampf((target_s - s0.s) / ds, 0.0, 1.0) if ds > 1e-4 else 0.0
	_fill_frame_lerp(out, s0, s1, rg_pool[idx], rg_pool[idx1], 0.14, 0.14, 1.0, 1.0, t)


static func _append_open_edge_details(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	h: SimTypes.TrackHazardData,
	f: _SliceFrame
) -> void:
	if h.side == 0:
		return
	var is_left: bool = h.side < 0
	var s_lo: float = maxf(run_samples[0].s, h.s_start)
	var s_hi: float = minf(run_samples[run_samples.size() - 1].s, h.s_end)
	if s_hi <= s_lo + 0.15:
		return

	# 1. Alternating yellow/dark hazard shoulder strip running along the open edge.
	const STRIPE_LEN_M: float = 0.65
	const STRIP_WIDTH_M: float = 0.24
	var cur_s: float = s_lo
	var stripe_idx: int = 0
	var f_next := _SliceFrame.new()
	while cur_s < s_hi - 0.05:
		var nxt_s: float = minf(s_hi, cur_s + STRIPE_LEN_M)
		_fill_frame_at_s(f, run_samples, rg_pool, cur_s)
		_fill_frame_at_s(f_next, run_samples, rg_pool, nxt_s)
		var span_a := TrackHazards.get_jagged_cutout_span_at(h, cur_s)
		var span_b := TrackHazards.get_jagged_cutout_span_at(h, nxt_s)
		var edge_a: float = clampf(span_a.y, f.left_wall_x, f.right_wall_x - 0.30) if is_left else clampf(span_a.x, f.left_wall_x + 0.30, f.right_wall_x)
		var edge_b: float = clampf(span_b.y, f_next.left_wall_x, f_next.right_wall_x - 0.30) if is_left else clampf(span_b.x, f_next.left_wall_x + 0.30, f_next.right_wall_x)
		var ax0: float = edge_a if is_left else edge_a - STRIP_WIDTH_M
		var ax1: float = edge_a + STRIP_WIDTH_M if is_left else edge_a
		var bx0: float = edge_b if is_left else edge_b - STRIP_WIDTH_M
		var bx1: float = edge_b + STRIP_WIDTH_M if is_left else edge_b
		var scol: Color = HAZARD_WARN_AMBER if (stripe_idx & 1) == 0 else HAZARD_WARN_DARK
		var p0 := f.pos + f.flat_right * ax0 + f.flat_up * (_frame_floor_y(f, ax0) + 0.012)
		var p1 := f.pos + f.flat_right * ax1 + f.flat_up * (_frame_floor_y(f, ax1) + 0.012)
		var p2 := f_next.pos + f_next.flat_right * bx1 + f_next.flat_up * (_frame_floor_y(f_next, bx1) + 0.012)
		var p3 := f_next.pos + f_next.flat_right * bx0 + f_next.flat_up * (_frame_floor_y(f_next, bx0) + 0.012)
		_emit_quad_facing(acc, p0, p1, p2, p3, f.flat_up, Vector2(0.06, 0.06), Vector2(0.10, 0.10), scol)
		cur_s = nxt_s
		stripe_idx += 1

	# 2. Upstream lead-in chevron warning marker (~0.85m before h.s_start on the open side).
	var warn_s: float = maxf(run_samples[0].s + 0.15, h.s_start - 0.85)
	if warn_s < h.s_start - 0.12:
		_fill_frame_at_s(f, run_samples, rg_pool, warn_s)
		var full_w: float = f.right_wall_x - f.left_wall_x
		var band_w: float = maxf(1.0, full_w * 0.35)
		var x0: float = f.left_wall_x + 0.14 if is_left else f.right_wall_x - 0.14 - band_w
		var x1: float = f.left_wall_x + 0.14 + band_w if is_left else f.right_wall_x - 0.14
		const STRIPES: int = 4
		var sw: float = (x1 - x0) / float(STRIPES)
		for st_i in range(STRIPES):
			var sx0: float = x0 + float(st_i) * sw
			var sx1: float = sx0 + sw
			var wcol: Color = HAZARD_WARN_AMBER if (st_i & 1) == 0 else HAZARD_WARN_DARK
			var y0: float = _frame_floor_y(f, sx0) + 0.014
			var y1: float = _frame_floor_y(f, sx1) + 0.014
			var q0 := f.pos + f.flat_right * sx0 + f.tangent * (-0.22) + f.flat_up * y0
			var q1 := f.pos + f.flat_right * sx1 + f.tangent * (-0.22) + f.flat_up * y1
			var q2 := f.pos + f.flat_right * sx1 + f.tangent * 0.22 + f.flat_up * y1
			var q3 := f.pos + f.flat_right * sx0 + f.tangent * 0.22 + f.flat_up * y0
			_emit_quad_facing(acc, q0, q1, q2, q3, f.flat_up, Vector2(0.06, 0.06), Vector2(0.10, 0.10), wcol)

	# 3. Clean snapped plastic rail end-caps at s_start and s_end on the missing-rail side.
	for cap_s in [h.s_start, h.s_end]:
		if cap_s < run_samples[0].s or cap_s > run_samples[run_samples.size() - 1].s:
			continue
		_fill_frame_at_s(f, run_samples, rg_pool, cap_s)
		var outer_x: float = f.left_wall_x - WALL_THICKNESS * 0.5 if is_left else f.right_wall_x + WALL_THICKNESS * 0.5
		var base_y: float = _frame_floor_y(f, f.left_wall_x if is_left else f.right_wall_x)
		var rail_h: float = (f.left_wall_height if is_left else f.right_wall_height) + 0.04
		var stub_len: float = 0.18
		var dir_s: float = -1.0 if cap_s <= h.s_start + 0.01 else 1.0
		var c0 := f.pos + f.flat_right * (outer_x - WALL_THICKNESS * 0.5) + f.flat_up * (base_y - 0.04)
		var c1 := f.pos + f.flat_right * (outer_x + WALL_THICKNESS * 0.5) + f.flat_up * (base_y - 0.04)
		var c2 := c1 + f.flat_up * rail_h
		var c3 := c0 + f.flat_up * rail_h
		var d_off := f.tangent * (stub_len * dir_s)
		_emit_quad_facing(acc, c0, c1, c2, c3, -f.tangent * dir_s, Vector2(0.04, 0.04), Vector2(0.10, 0.10), HAZARD_WARN_AMBER)
		_emit_quad_facing(acc, c0 + d_off, c1 + d_off, c2 + d_off, c3 + d_off, f.tangent * dir_s, Vector2(0.04, 0.04), Vector2(0.10, 0.10), RIM_COLOR)
		_emit_quad_facing(acc, c3, c2, c2 + d_off, c3 + d_off, f.flat_up, Vector2(0.04, 0.04), Vector2(0.10, 0.10), HAZARD_WARN_AMBER)


static func _emit_jagged_crack_line(
	acc: TrackMeshUtil.MeshAccum,
	f: _SliceFrame,
	start_x: float,
	start_s: float,
	dir_x: float,
	dir_s: float,
	total_len: float,
	base_w: float,
	seed_val: int
) -> void:
	var px: float = -dir_s
	var ps: float = dir_x
	var cur_x: float = start_x
	var cur_s: float = start_s
	var half_w: float = base_w
	const SEGS: int = 3
	for s_i in range(SEGS):
		var frac: float = float(s_i + 1) / float(SEGS)
		var step: float = total_len / float(SEGS)
		var zig: float = (TrackHazards._hash01(seed_val, s_i + 1) - 0.5) * 0.16
		var nxt_x: float = cur_x + dir_x * step + px * zig
		var nxt_s: float = cur_s + dir_s * step + ps * zig
		# Keep crack lines neatly inside the track edges.
		if nxt_x < f.left_wall_x + 0.03 or nxt_x > f.right_wall_x - 0.03:
			break
		var next_hw: float = base_w * maxf(0.18, 1.0 - frac * 0.85)
		var p0 := f.pos + f.flat_right * (cur_x - px * half_w) + f.tangent * (cur_s - ps * half_w) + f.flat_up * (_frame_floor_y(f, cur_x) + 0.008)
		var p1 := f.pos + f.flat_right * (cur_x + px * half_w) + f.tangent * (cur_s + ps * half_w) + f.flat_up * (_frame_floor_y(f, cur_x) + 0.008)
		var p2 := f.pos + f.flat_right * (nxt_x + px * next_hw) + f.tangent * (nxt_s + ps * next_hw) + f.flat_up * (_frame_floor_y(f, nxt_x) + 0.008)
		var p3 := f.pos + f.flat_right * (nxt_x - px * next_hw) + f.tangent * (nxt_s - ps * next_hw) + f.flat_up * (_frame_floor_y(f, nxt_x) + 0.008)
		_emit_quad_facing(acc, p0, p1, p2, p3, f.flat_up, Vector2(0.05, 0.05), Vector2(0.12, 0.12), CRACK_CORE_COLOR)
		cur_x = nxt_x
		cur_s = nxt_s
		half_w = next_hw


static func append_rails_with_hazards(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	sec_ao_arr: PackedFloat32Array,
	cap_start: bool,
	cap_end: bool,
	hazards: Array[SimTypes.TrackHazardData],
	wall_h: float = 0.36
) -> void:
	var n: int = run_samples.size()
	for is_left in [true, false]:
		var seg_samples: Array[SimTypes.TrackSampleData] = []
		var seg_rgs: Array[TrackGeometry.TrackRailGeometry] = []
		var seg_ao := PackedFloat32Array()
		var seg_cap_start: bool = cap_start
		var prev_broken: bool = false

		for i in range(n):
			var smp := run_samples[i]
			var broken: bool = TrackHazards.is_side_broken_at(hazards, smp.s, is_left)
			if not broken:
				if i > 0 and prev_broken:
					var bnd_s: float = TrackHazards.find_broken_edge_s(hazards, run_samples[i - 1].s, smp.s, is_left)
					if bnd_s >= 0.0:
						var ds: float = smp.s - run_samples[i - 1].s
						var bt: float = clampf((bnd_s - run_samples[i - 1].s) / ds, 0.0, 1.0) if ds > 1e-4 else 0.5
						var bnd := TrackMeshUtil.lerp_sample_and_rg(run_samples[i - 1], smp, bt, wall_h)
						seg_samples.append(bnd["smp"])
						seg_rgs.append(bnd["rg"])
						seg_ao.append(float(bnd["ao"]))
					seg_cap_start = true
				elif seg_samples.is_empty():
					seg_cap_start = cap_start if i == 0 else true
				seg_samples.append(smp)
				seg_rgs.append(rg_pool[i])
				seg_ao.append(sec_ao_arr[i])
			else:
				if i > 0 and not prev_broken and not seg_samples.is_empty():
					var bnd_s: float = TrackHazards.find_broken_edge_s(hazards, run_samples[i - 1].s, smp.s, is_left)
					if bnd_s >= 0.0:
						var ds: float = smp.s - run_samples[i - 1].s
						var bt: float = clampf((bnd_s - run_samples[i - 1].s) / ds, 0.0, 1.0) if ds > 1e-4 else 0.5
						var bnd := TrackMeshUtil.lerp_sample_and_rg(run_samples[i - 1], smp, bt, wall_h)
						seg_samples.append(bnd["smp"])
						seg_rgs.append(bnd["rg"])
						seg_ao.append(float(bnd["ao"]))
					if seg_samples.size() >= 2:
						ToyPlasticTrackProvider.append_single_rail_run(
							acc, seg_samples, seg_rgs, seg_ao, is_left, seg_cap_start, true
						)
				seg_samples.clear()
				seg_rgs.clear()
				seg_ao.clear()
			prev_broken = broken

		if seg_samples.size() >= 2:
			ToyPlasticTrackProvider.append_single_rail_run(
				acc, seg_samples, seg_rgs, seg_ao, is_left, seg_cap_start, cap_end
			)


static func _emit_quad_facing(
	acc: TrackMeshUtil.MeshAccum,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	target_nrm: Vector3,
	uv0: Vector2,
	uv1: Vector2,
	col: Color
) -> void:
	var nrm := target_nrm.normalized()
	if nrm.is_zero_approx():
		nrm = Vector3.UP
	var i0: int = acc.push_vertex(p0, nrm, Vector2(uv0.x, uv0.y), col)
	var i1: int = acc.push_vertex(p1, nrm, Vector2(uv0.x, uv1.y), col)
	var i2: int = acc.push_vertex(p2, nrm, Vector2(uv1.x, uv1.y), col)
	var i3: int = acc.push_vertex(p3, nrm, Vector2(uv1.x, uv0.y), col)
	# Godot front-face winding is CW: (p1-p0)x(p2-p0) points opposite outward normal.
	var cross_n: Vector3 = (p1 - p0).cross(p2 - p0)
	if cross_n.dot(nrm) <= 0.0:
		acc.push_quad_cw(i0, i1, i2, i3)
	else:
		acc.push_quad_cw(i0, i3, i2, i1)


## Appends deck-conforming iridescent oil_slick puddle strips into a dedicated MeshAccum.
## Uses U across [0..1], V along [0..1], and COLOR.r as per-puddle organic shape seed.
static func append_oil_slick_strips(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	hazards: Array[SimTypes.TrackHazardData]
) -> void:
	if run_samples.size() < 2 or hazards.is_empty():
		return
	var s_lo_run: float = run_samples[0].s
	var s_hi_run: float = run_samples[run_samples.size() - 1].s
	var fa := _SliceFrame.new()
	var fb := _SliceFrame.new()

	for h in hazards:
		if h.kind != OilSlickHazard.KIND:
			continue
		var s0: float = maxf(s_lo_run, h.s_start)
		var s1: float = minf(s_hi_run, h.s_end)
		if s1 <= s0 + 0.12:
			continue
		var total_len: float = maxf(0.1, h.s_end - h.s_start)
		var seed_col := Color(float(h.edge_seed & 0xFF) / 255.0, 1.0, 1.0, 1.0)
		var steps: int = maxi(2, int(ceil((s1 - s0) / 0.80)))
		for st in range(steps):
			var cur_s: float = lerpf(s0, s1, float(st) / float(steps))
			var nxt_s: float = lerpf(s0, s1, float(st + 1) / float(steps))
			_fill_frame_at_s(fa, run_samples, rg_pool, cur_s)
			_fill_frame_at_s(fb, run_samples, rg_pool, nxt_s)
			var la: float = clampf(h.lat_left, fa.left_wall_x + 0.04, fa.right_wall_x - 0.12)
			var ra: float = clampf(h.lat_right, la + 0.08, fa.right_wall_x - 0.04)
			var lb: float = clampf(h.lat_left, fb.left_wall_x + 0.04, fb.right_wall_x - 0.12)
			var rb: float = clampf(h.lat_right, lb + 0.08, fb.right_wall_x - 0.04)
			var p0 := fa.pos + fa.flat_right * la + fa.flat_up * (_frame_floor_y(fa, la) + 0.018)
			var p1 := fa.pos + fa.flat_right * ra + fa.flat_up * (_frame_floor_y(fa, ra) + 0.018)
			var p2 := fb.pos + fb.flat_right * rb + fb.flat_up * (_frame_floor_y(fb, rb) + 0.018)
			var p3 := fb.pos + fb.flat_right * lb + fb.flat_up * (_frame_floor_y(fb, lb) + 0.018)
			var v0: float = clampf((cur_s - h.s_start) / total_len, 0.0, 1.0)
			var v1: float = clampf((nxt_s - h.s_start) / total_len, 0.0, 1.0)
			var nrm: Vector3 = (p1 - p0).cross(p3 - p0)
			if nrm.length_squared() < 1e-8:
				nrm = fa.flat_up
			else:
				nrm = nrm.normalized()
				if nrm.dot(fa.flat_up) < 0.0:
					nrm = -nrm
			var i0: int = acc.push_vertex(p0, nrm, Vector2(0.0, v0), seed_col)
			var i1: int = acc.push_vertex(p1, nrm, Vector2(1.0, v0), seed_col)
			var i2: int = acc.push_vertex(p2, nrm, Vector2(1.0, v1), seed_col)
			var i3: int = acc.push_vertex(p3, nrm, Vector2(0.0, v1), seed_col)
			if (p1 - p0).cross(p2 - p0).dot(nrm) <= 0.0:
				acc.push_quad_cw(i0, i1, i2, i3)
			else:
				acc.push_quad_cw(i0, i3, i2, i1)


static func _find_nearest_idx(samples: Array[SimTypes.TrackSampleData], target_s: float) -> int:
	var lo: int = 0
	var hi: int = samples.size() - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if samples[mid].s <= target_s:
			lo = mid
		else:
			hi = mid
	return lo
