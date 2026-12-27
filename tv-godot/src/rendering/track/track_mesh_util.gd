class_name TrackMeshUtil extends RefCounted
## Track-type-agnostic geometry utilities extracted from TrackMeshBuilder.
## Provides outward-wound CW MeshAccum primitives, ribbon/sample run splitting,
## deck-masking queries, and local basis helpers shared by all TrackRendererProviders.

const WALL_THICKNESS: float = 0.13
const FLOOR_THICKNESS: float = 0.14


class MeshAccum extends RefCounted:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()
	var aabb: AABB = AABB()
	var has_aabb: bool = false

	func is_empty() -> bool:
		return verts.is_empty() or indices.is_empty()

	func push_vertex(v: Vector3, n: Vector3, uv: Vector2, col: Color) -> int:
		var idx: int = verts.size()
		verts.append(v)
		normals.append(n)
		uvs.append(uv)
		colors.append(col)
		if not has_aabb:
			aabb = AABB(v, Vector3.ZERO)
			has_aabb = true
		else:
			aabb = aabb.expand(v)
		return idx

	func push_quad_cw(v0: int, v1: int, v2: int, v3: int) -> void:
		indices.append(v0)
		indices.append(v1)
		indices.append(v2)
		indices.append(v0)
		indices.append(v2)
		indices.append(v3)

	func add_box(center: Vector3, size: Vector3, col: Color, xform: Transform3D = Transform3D.IDENTITY) -> void:
		var hx: float = size.x * 0.5
		var hy: float = size.y * 0.5
		var hz: float = size.z * 0.5
		_add_face(center + Vector3(0.0, 0.0, hz), Vector3(hx, 0.0, 0.0), Vector3(0.0, hy, 0.0), Vector3.BACK, col, xform)
		_add_face(center + Vector3(0.0, 0.0, -hz), Vector3(-hx, 0.0, 0.0), Vector3(0.0, hy, 0.0), Vector3.FORWARD, col, xform)
		_add_face(center + Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, -hz), Vector3(0.0, hy, 0.0), Vector3.RIGHT, col, xform)
		_add_face(center + Vector3(-hx, 0.0, 0.0), Vector3(0.0, 0.0, hz), Vector3(0.0, hy, 0.0), Vector3.LEFT, col, xform)
		_add_face(center + Vector3(0.0, hy, 0.0), Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, -hz), Vector3.UP, col, xform)
		_add_face(center + Vector3(0.0, -hy, 0.0), Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, hz), Vector3.DOWN, col, xform)

	func _add_face(
		face_center: Vector3,
		u_vec: Vector3,
		v_vec: Vector3,
		normal_local: Vector3,
		col: Color,
		xform: Transform3D
	) -> void:
		var wn: Vector3 = (xform.basis * normal_local).normalized()
		var i0: int = push_vertex(xform * (face_center - u_vec - v_vec), wn, Vector2(0.0, 1.0), col)
		var i1: int = push_vertex(xform * (face_center - u_vec + v_vec), wn, Vector2(0.0, 0.0), col)
		var i2: int = push_vertex(xform * (face_center + u_vec + v_vec), wn, Vector2(1.0, 0.0), col)
		var i3: int = push_vertex(xform * (face_center + u_vec - v_vec), wn, Vector2(1.0, 1.0), col)
		push_quad_cw(i0, i1, i2, i3)

	func add_cylinder(
		r_top: float,
		r_bot: float,
		height: float,
		segs: int,
		col: Color,
		xform: Transform3D = Transform3D.IDENTITY,
		cap_ends: bool = true
	) -> void:
		var hy: float = height * 0.5
		var slope_y: float = (r_bot - r_top) / maxf(1e-4, height)
		var side_start: int = verts.size()

		for i in range(segs + 1):
			var u: float = float(i) / float(segs)
			var ang: float = u * TAU
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			var n_local := Vector3(ca, slope_y, sa).normalized()
			var wn: Vector3 = (xform.basis * n_local).normalized()
			push_vertex(xform * Vector3(ca * r_bot, -hy, sa * r_bot), wn, Vector2(u, 1.0), col)
			push_vertex(xform * Vector3(ca * r_top, hy, sa * r_top), wn, Vector2(u, 0.0), col)

		for i in range(segs):
			var b: int = side_start + i * 2
			# CW outward winding verified: (v2 - v0) x (v3 - v0) = d_y x d_theta = outward normal.
			indices.append(b)
			indices.append(b + 2)
			indices.append(b + 3)
			indices.append(b)
			indices.append(b + 3)
			indices.append(b + 1)

		if not cap_ends:
			return

		if r_top > 1e-4:
			var top_n: Vector3 = (xform.basis * Vector3.UP).normalized()
			var c_top: int = push_vertex(xform * Vector3(0.0, hy, 0.0), top_n, Vector2(0.5, 0.5), col)
			var ring_top: int = verts.size()
			for i in range(segs + 1):
				var ang: float = (float(i) / float(segs)) * TAU
				push_vertex(xform * Vector3(cos(ang) * r_top, hy, sin(ang) * r_top), top_n, Vector2(0.5, 0.5), col)
			for i in range(segs):
				indices.append(c_top)
				indices.append(ring_top + i)
				indices.append(ring_top + i + 1)

		if r_bot > 1e-4:
			var bot_n: Vector3 = (xform.basis * Vector3.DOWN).normalized()
			var c_bot: int = push_vertex(xform * Vector3(0.0, -hy, 0.0), bot_n, Vector2(0.5, 0.5), col)
			var ring_bot: int = verts.size()
			for i in range(segs + 1):
				var ang: float = (float(i) / float(segs)) * TAU
				push_vertex(xform * Vector3(cos(ang) * r_bot, -hy, sin(ang) * r_bot), bot_n, Vector2(0.5, 0.5), col)
			for i in range(segs):
				indices.append(c_bot)
				indices.append(ring_bot + i + 1)
				indices.append(ring_bot + i)

	func add_ring(inner_r: float, outer_r: float, segs: int, col: Color) -> void:
		var start: int = verts.size()
		for i in range(segs + 1):
			var ang: float = (float(i) / float(segs)) * TAU
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			push_vertex(Vector3(ca * inner_r, 0.0, sa * inner_r), Vector3.UP, Vector2(0.0, float(i) / float(segs)), col)
			push_vertex(Vector3(ca * outer_r, 0.0, sa * outer_r), Vector3.UP, Vector2(1.0, float(i) / float(segs)), col)
		for i in range(segs):
			var b: int = start + i * 2
			indices.append(b)
			indices.append(b + 1)
			indices.append(b + 2)
			indices.append(b + 1)
			indices.append(b + 3)
			indices.append(b + 2)

	func add_plane_xz(width: float, depth: float, col: Color, y: float = 0.0, flip_v: bool = false) -> void:
		var hx: float = width * 0.5
		var hz: float = depth * 0.5
		var v_front: float = 0.0 if not flip_v else 1.0
		var v_back: float = 1.0 if not flip_v else 0.0
		var i0: int = push_vertex(Vector3(-hx, y, -hz), Vector3.UP, Vector2(0.0, v_back), col)
		var i1: int = push_vertex(Vector3(hx, y, -hz), Vector3.UP, Vector2(1.0, v_back), col)
		var i2: int = push_vertex(Vector3(hx, y, hz), Vector3.UP, Vector2(1.0, v_front), col)
		var i3: int = push_vertex(Vector3(-hx, y, hz), Vector3.UP, Vector2(0.0, v_front), col)
		push_quad_cw(i0, i1, i2, i3)

	func build_arrays() -> Array:
		if is_empty():
			return []
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		return arrays

	func commit_to_mesh(mesh: ArrayMesh, mat: Material) -> int:
		var arrays: Array = build_arrays()
		if arrays.is_empty():
			return -1
		var surf_idx: int = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mat != null:
			mesh.surface_set_material(surf_idx, mat)
		return surf_idx


static func split_sample_runs(
	samples: Array[SimTypes.TrackSampleData],
	start_idx: int,
	end_idx: int,
	is_closed_loop: bool = false
) -> Array[Dictionary]:
	var runs: Array[Array] = []
	var cur: Array[SimTypes.TrackSampleData] = []
	var cur_starts_gap: bool = (start_idx == 0 and not is_closed_loop) or (start_idx > 0 and samples[start_idx - 1].is_gap)

	var run_meta: Array[Dictionary] = []
	for i in range(start_idx, end_idx + 1):
		var smp := samples[i]
		if smp.is_gap:
			if cur.size() >= 2:
				runs.append(cur)
				run_meta.append({"cap_start": cur_starts_gap, "cap_end": true})
			cur = []
			cur_starts_gap = true
		else:
			if cur.is_empty():
				cur_starts_gap = (i == 0 and not is_closed_loop) or (i > 0 and samples[i - 1].is_gap)
			cur.append(smp)

	if cur.size() >= 2:
		var ends_at_gap: bool = (end_idx >= samples.size() - 1 and not is_closed_loop) or (end_idx < samples.size() - 1 and samples[end_idx + 1].is_gap)
		runs.append(cur)
		run_meta.append({"cap_start": cur_starts_gap, "cap_end": ends_at_gap})

	var out: Array[Dictionary] = []
	for r_i in range(runs.size()):
		var run: Array[SimTypes.TrackSampleData] = runs[r_i]
		var meta: Dictionary = run_meta[r_i]
		var seg_is_loop: bool = run[0].is_loop
		var seg: Array[SimTypes.TrackSampleData] = [run[0]]
		var seg_cap_start: bool = bool(meta["cap_start"])

		for i in range(1, run.size()):
			var smp := run[i]
			if smp.is_loop != seg_is_loop:
				seg.append(smp)
				if seg.size() >= 2:
					out.append({
						"is_loop": seg_is_loop,
						"samples": seg,
						"cap_start": seg_cap_start,
						"cap_end": false,
					})
				seg_is_loop = smp.is_loop
				seg = [run[i - 1], smp]
				seg_cap_start = false
			else:
				seg.append(smp)

		if seg.size() >= 2:
			out.append({
				"is_loop": seg_is_loop,
				"samples": seg,
				"cap_start": seg_cap_start,
				"cap_end": bool(meta["cap_end"]),
			})

	return out


static func sample_section_ao(smp: SimTypes.TrackSampleData) -> float:
	var loop_ao: float = 1.0
	if smp.is_loop and smp.normal.y < 0.2:
		loop_ao = 0.94 + 0.05 * maxf(0.0, smp.normal.y + 1.0) * 0.5
	return loop_ao


static func stitch_quad_strip(acc: MeshAccum, base_start: int, n: int, p_len: int) -> void:
	for i in range(n - 1):
		for j in range(p_len - 1):
			var a: int = base_start + i * p_len + j
			var b: int = base_start + (i + 1) * p_len + j
			var c: int = base_start + (i + 1) * p_len + (j + 1)
			var d: int = base_start + i * p_len + (j + 1)
			acc.indices.append(a)
			acc.indices.append(b)
			acc.indices.append(d)
			acc.indices.append(b)
			acc.indices.append(c)
			acc.indices.append(d)


static func scale_basis_local(b: Basis, s: Vector3) -> Basis:
	return Basis(b.x * s.x, b.y * s.y, b.z * s.z)


static func sample_basis(smp: SimTypes.TrackSampleData) -> Basis:
	if (
		smp.right.length_squared() < 1e-6
		or smp.normal.length_squared() < 1e-6
		or smp.tangent.length_squared() < 1e-6
	):
		return Basis.IDENTITY
	return Basis(-smp.right, smp.normal, smp.tangent).orthonormalized()


static func is_point_inside_course_deck(
	pt: Vector3,
	ref_course: SimTypes.TrackCourseData,
	lat_margin: float = 0.0,
	min_s: float = -INF,
	max_s: float = INF
) -> bool:
	if ref_course == null or ref_course.samples.is_empty():
		return false
	var p_samples: Array[SimTypes.TrackSampleData] = ref_course.samples
	var n: int = p_samples.size()
	for i in range(n):
		var smp := p_samples[i]
		if smp.s < min_s:
			continue
		if smp.s > max_s:
			break
		if absf(pt.y - smp.pos.y) > 2.4:
			continue
		var dx: float = pt.x - smp.pos.x
		var dz: float = pt.z - smp.pos.z
		var max_r: float = absf(smp.width_offset) + smp.half_width + maxf(0.0, lat_margin) + 1.2
		if dx * dx + dz * dz > max_r * max_r:
			continue
		var rel: Vector3 = pt - smp.pos
		var along: float = rel.dot(smp.tangent)
		if absf(along) > 0.72:
			continue
		var lat: float = rel.dot(smp.right)
		if absf(lat - smp.width_offset) <= maxf(0.05, smp.half_width + lat_margin):
			return true
	return false


static func is_point_inside_circuit_deck(
	pt: Vector3,
	parent_circuit: SimTypes.TrackCourseData,
	wall_thickness: float = WALL_THICKNESS
) -> bool:
	return is_point_inside_course_deck(pt, parent_circuit, wall_thickness + 0.06)


static func compute_trimmed_floor_span(
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	parent_circuit: SimTypes.TrackCourseData,
	wall_thickness: float = WALL_THICKNESS
) -> Vector3:
	# Returns Vector3(trim_l, trim_r, valid_flag) where valid_flag > 0.5 means visible.
	var raw_lx: float = rg.left_wall_x - wall_thickness
	var raw_rx: float = rg.right_wall_x + wall_thickness
	var edge_margin: float = wall_thickness + 0.03
	var cut_margin: float = wall_thickness - 0.01
	var p_l: Vector3 = smp.pos + rg.flat_right * raw_lx + rg.flat_up * rg.left_floor_y
	var p_r: Vector3 = smp.pos + rg.flat_right * raw_rx + rg.flat_up * rg.right_floor_y
	var p_m: Vector3 = smp.pos + rg.flat_up * ((rg.left_floor_y + rg.right_floor_y) * 0.5)
	var l_in: bool = is_point_inside_course_deck(p_l, parent_circuit, edge_margin)
	var r_in: bool = is_point_inside_course_deck(p_r, parent_circuit, edge_margin)
	if l_in and r_in:
		return Vector3(raw_lx, raw_rx, 0.0)
	if not l_in and not r_in:
		if is_point_inside_course_deck(p_m, parent_circuit, edge_margin):
			return Vector3(raw_lx, raw_rx, 0.0)
		return Vector3(raw_lx, raw_rx, 1.0)

	# One side is outside and the other is inside the parent circuit: binary-search the exact edge.
	var lo: float = 0.0
	var hi: float = 1.0
	for _iter in range(9):
		var mid: float = (lo + hi) * 0.5
		var mx: float = lerpf(raw_lx, raw_rx, mid)
		var my: float = lerpf(rg.left_floor_y, rg.right_floor_y, mid)
		var mp: Vector3 = smp.pos + rg.flat_right * mx + rg.flat_up * my
		var mid_in: bool = is_point_inside_course_deck(mp, parent_circuit, cut_margin)
		if mid_in == l_in:
			lo = mid
		else:
			hi = mid
	var cut_t: float = (lo + hi) * 0.5
	var cut_x: float = lerpf(raw_lx, raw_rx, cut_t)
	var trim_l: float = raw_lx
	var trim_r: float = raw_rx
	if l_in:
		trim_l = maxf(raw_lx, cut_x - 0.02)
	else:
		trim_r = minf(raw_rx, cut_x + 0.02)
	if trim_r - trim_l < 0.05:
		return Vector3(trim_l, trim_r, 0.0)
	return Vector3(trim_l, trim_r, 1.0)


static func should_mask_side_point(
	world_p: Vector3,
	is_left: bool,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData,
	wall_thickness: float = WALL_THICKNESS
) -> bool:
	if parent_circuit != null:
		return is_point_inside_course_deck(world_p, parent_circuit, wall_thickness + 0.06)
	if cutout_spur != null and course != null:
		var exit_side: float = course.spur_exit_side
		var is_exit_side: bool = (is_left and exit_side < -0.5) or (not is_left and exit_side > 0.5)
		if is_exit_side:
			return is_point_inside_course_deck(world_p, cutout_spur, -0.04, 0.8, 48.0)
	return false


static func lerp_sample_and_rg(
	smp_a: SimTypes.TrackSampleData,
	smp_b: SimTypes.TrackSampleData,
	t: float,
	wall_h: float
) -> Dictionary:
	var s_mid := SimTypes.TrackSampleData.new()
	s_mid.s = lerpf(smp_a.s, smp_b.s, t)
	s_mid.pos = smp_a.pos.lerp(smp_b.pos, t)
	s_mid.tangent = Vec3Math.safe_normalize(smp_a.tangent.lerp(smp_b.tangent, t), smp_a.tangent)
	s_mid.normal = Vec3Math.safe_normalize(smp_a.normal.lerp(smp_b.normal, t), smp_a.normal)
	s_mid.right = Vec3Math.safe_normalize(s_mid.tangent.cross(s_mid.normal), smp_a.right)
	s_mid.half_width = lerpf(smp_a.half_width, smp_b.half_width, t)
	s_mid.width_offset = lerpf(smp_a.width_offset, smp_b.width_offset, t)
	s_mid.bank_angle = lerpf(smp_a.bank_angle, smp_b.bank_angle, t)
	s_mid.is_loop = smp_a.is_loop
	var rg_mid := TrackGeometry.TrackRailGeometry.new()
	TrackGeometry.compute_track_rail_geometry_into(s_mid, wall_h, rg_mid)
	return {"smp": s_mid, "rg": rg_mid, "ao": sample_section_ao(s_mid)}


static func find_side_boundary_entry(
	smp_a: SimTypes.TrackSampleData,
	smp_b: SimTypes.TrackSampleData,
	a_masked: bool,
	is_left: bool,
	wall_h: float,
	use_top_y: bool,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData,
	wall_thickness: float = WALL_THICKNESS
) -> Dictionary:
	var lo: float = 0.0
	var hi: float = 1.0
	var best: Dictionary = {}
	for _iter in range(6):
		var mid: float = (lo + hi) * 0.5
		best = lerp_sample_and_rg(smp_a, smp_b, mid, wall_h)
		var sm: SimTypes.TrackSampleData = best["smp"]
		var rgm: TrackGeometry.TrackRailGeometry = best["rg"]
		var x_pos: float = (rgm.left_wall_x - wall_thickness * 0.5) if is_left else (rgm.right_wall_x + wall_thickness * 0.5)
		var y_pos: float = (rgm.left_top_y if is_left else rgm.right_top_y) if use_top_y else (rgm.left_floor_y if is_left else rgm.right_floor_y)
		var wp: Vector3 = sm.pos + rgm.flat_right * x_pos + rgm.flat_up * y_pos
		var broken_m: bool = (
			course != null
			and not course.hazards.is_empty()
			and TrackHazards.is_side_broken_at(course.hazards, sm.s, is_left)
		)
		var m_masked: bool = broken_m or should_mask_side_point(wp, is_left, course, parent_circuit, cutout_spur, wall_thickness)
		if m_masked == a_masked:
			lo = mid
		else:
			hi = mid
	return best
