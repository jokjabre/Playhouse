class_name TrackMeshBuilder extends RefCounted
## Pure mesh builder producing outward-wound ArrayMesh geometry for TrackChunkSliceData
## (track decks, loop decks, side guardrails, optional water troughs) and reusable prop meshes
## for MultiMeshInstance3D batching.

const SURFACE_REGULAR_FLOOR: int = 0
const SURFACE_LOOP_FLOOR: int = 1
const SURFACE_REGULAR_RAILS: int = 2
const SURFACE_LOOP_RAILS: int = 3
const SURFACE_WATER_TROUGH: int = 4

const WALL_THICKNESS: float = 0.13
const FLOOR_THICKNESS: float = 0.14
const RIM_HEIGHT: float = 0.055
const PYLON_SPACING_M: float = 5.25
const PIER_SPACING_M: float = 18.0
const SEABED_DEPTH: float = 5.5
const SAFETY_FENCE_HEIGHT: float = 1.65


class ChunkBuildResult extends RefCounted:
	var chunk_id: int = 0
	var s_start: float = 0.0
	var s_end: float = 0.0
	var mesh: ArrayMesh = null
	var surface_kinds: PackedInt32Array = PackedInt32Array()
	var surface_arrays: Array[Array] = []
	var aabb: AABB = AABB()

	var pylon_transforms: Array[Transform3D] = []
	var pylon_colors: Array[Color] = []
	var pier_transforms: Array[Transform3D] = []
	var pier_colors: Array[Color] = []
	var foam_transforms: Array[Transform3D] = []
	var booster_transforms: Array[Transform3D] = []
	var booster_pad_transforms: Array[Transform3D] = []
	var roller_base_transforms: Array[Transform3D] = []
	var roller_spin_dirs: PackedFloat32Array = PackedFloat32Array()
	var jump_lip_transforms: Array[Transform3D] = []
	var jump_beacon_transforms: Array[Transform3D] = []
	var loop_clamp_transforms: Array[Transform3D] = []
	var loop_clamp_colors: Array[Color] = []


class SafetyBarrierBuildResult extends RefCounted:
	var mesh: ArrayMesh = null
	var mesh_arrays: Array = []
	var post_transforms: Array[Transform3D] = []


class _MeshAccum extends RefCounted:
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


static func build_chunk_mesh(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	materials: TrackMaterials,
	rail_height: float = 0.87,
	commit_mesh: bool = true
) -> ChunkBuildResult:
	var result := ChunkBuildResult.new()
	result.chunk_id = slice.id
	result.s_start = slice.s_start
	result.s_end = slice.s_end

	var mesh: ArrayMesh = ArrayMesh.new() if commit_mesh else null
	result.mesh = mesh
	if course == null or course.samples.is_empty():
		return result

	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var s_idx0: int = clampi(slice.sample_start_index, 0, samples.size() - 1)
	var s_idx1: int = clampi(slice.sample_end_index, s_idx0, samples.size() - 1)
	if s_idx1 - s_idx0 < 1:
		return result

	var lanes: int = clampi(course.track_lanes if course.track_lanes > 0 else roundi(course.track_half_width / 0.7), 1, 10)
	var floor_steps: int = lanes * 2 if lanes <= 2 else lanes
	var wall_h: float = clampf(rail_height, 0.25, 1.0)
	var rg_pool: Array[TrackGeometry.TrackRailGeometry] = []
	var floor_under_arr := PackedFloat32Array()
	var sec_ao_arr := PackedFloat32Array()

	var reg_floor := _MeshAccum.new()
	var loop_floor := _MeshAccum.new()
	var reg_rails := _MeshAccum.new()
	var loop_rails := _MeshAccum.new()

	var sub_runs: Array[Dictionary] = _split_sample_runs(samples, s_idx0, s_idx1)
	for sub in sub_runs:
		var is_loop: bool = bool(sub["is_loop"])
		var run_samples: Array[SimTypes.TrackSampleData] = sub["samples"]
		var cap_start: bool = bool(sub["cap_start"])
		var cap_end: bool = bool(sub["cap_end"])
		var floor_acc: _MeshAccum = loop_floor if is_loop else reg_floor
		var rail_acc: _MeshAccum = loop_rails if is_loop else reg_rails

		_precompute_run_geometry(run_samples, wall_h, rg_pool, floor_under_arr, sec_ao_arr)
		_append_closed_floor_run(floor_acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, floor_steps, cap_start, cap_end)
		_append_closed_rails_run(rail_acc, run_samples, rg_pool, sec_ao_arr, cap_start, cap_end)

	_commit_surface_if_nonempty(mesh, reg_floor, materials.track_mat, SURFACE_REGULAR_FLOOR, result)
	_commit_surface_if_nonempty(mesh, loop_floor, materials.loop_floor_mat, SURFACE_LOOP_FLOOR, result)
	_commit_surface_if_nonempty(mesh, reg_rails, materials.rail_mat, SURFACE_REGULAR_RAILS, result)
	_commit_surface_if_nonempty(mesh, loop_rails, materials.loop_rail_mat, SURFACE_LOOP_RAILS, result)

	_collect_chunk_props(course, slice, samples, s_idx0, s_idx1, result)
	return result


static func _precompute_run_geometry(
	run_samples: Array[SimTypes.TrackSampleData],
	wall_h: float,
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array
) -> void:
	var n: int = run_samples.size()
	while rg_pool.size() < n:
		rg_pool.append(TrackGeometry.TrackRailGeometry.new())
	if floor_under_arr.size() < n:
		floor_under_arr.resize(n)
	if sec_ao_arr.size() < n:
		sec_ao_arr.resize(n)

	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		TrackGeometry.compute_track_rail_geometry_into(smp, wall_h, rg)
		floor_under_arr[i] = FLOOR_THICKNESS / maxf(0.6, cos(rg.bank_angle))
		sec_ao_arr[i] = _sample_section_ao(smp)


static func _commit_surface_if_nonempty(
	mesh: ArrayMesh,
	acc: _MeshAccum,
	mat: Material,
	surface_kind: int,
	result: ChunkBuildResult
) -> void:
	if acc.is_empty():
		return
	var arrays: Array = acc.build_arrays()
	if arrays.is_empty():
		return
	if mesh != null:
		var surf_idx: int = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mat != null:
			mesh.surface_set_material(surf_idx, mat)
	result.surface_kinds.append(surface_kind)
	result.surface_arrays.append(arrays)
	if result.aabb.size == Vector3.ZERO and result.aabb.position == Vector3.ZERO:
		result.aabb = acc.aabb
	else:
		result.aabb = result.aabb.merge(acc.aabb)


static func _split_sample_runs(
	samples: Array[SimTypes.TrackSampleData],
	start_idx: int,
	end_idx: int
) -> Array[Dictionary]:
	var runs: Array[Array] = []
	var cur: Array[SimTypes.TrackSampleData] = []
	var cur_starts_gap: bool = start_idx == 0 or samples[start_idx - 1].is_gap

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
				cur_starts_gap = (i == 0) or samples[i - 1].is_gap
			cur.append(smp)

	if cur.size() >= 2:
		var ends_at_gap: bool = (end_idx >= samples.size() - 1) or samples[end_idx + 1].is_gap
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


static func _sample_section_ao(smp: SimTypes.TrackSampleData) -> float:
	var canopy_ao: float = 0.92 if smp.is_booster else 1.0
	var loop_ao: float = 1.0
	if smp.is_loop and smp.normal.y < 0.2:
		loop_ao = 0.94 + 0.05 * maxf(0.0, smp.normal.y + 1.0) * 0.5
	return canopy_ao * loop_ao


static func _append_closed_floor_run(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array,
	floor_steps: int,
	cap_start: bool,
	cap_end: bool
) -> void:
	var n: int = run_samples.size()
	var top_cols: int = floor_steps + 3

	var top_start: int = acc.verts.size()
	var right_start: int = 0
	var bot_start: int = 0
	var left_start: int = 0
	var inv_floor_steps: float = 1.0 / float(floor_steps)

	# 1. Top driving surface (left -> right, +flat_right cross tangent = +flat_up).
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var v_coord: float = smp.s * 0.25
		var outer_ao: float = 0.88 * sec_ao
		var outer_col := Color(outer_ao, outer_ao, outer_ao, 1.0)

		var p_left_outer := smp.pos + rg.flat_right * (rg.left_wall_x - WALL_THICKNESS) + rg.flat_up * (rg.left_floor_y - 0.005)
		acc.push_vertex(p_left_outer, rg.flat_up, Vector2(0.02, v_coord), outer_col)

		for k in range(floor_steps + 1):
			var frac: float = float(k) * inv_floor_steps
			var edge_dist: float = minf(frac, 1.0 - frac)
			var corner_ao: float = (0.82 if edge_dist < 0.01 else (0.94 if edge_dist < 0.26 else 1.0)) * sec_ao
			var lx: float = lerpf(rg.left_wall_x, rg.right_wall_x, frac)
			var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, frac)
			var pt := smp.pos + rg.flat_right * lx + rg.flat_up * ly
			acc.push_vertex(pt, rg.flat_up, Vector2(0.2 + 0.6 * frac, v_coord), Color(corner_ao, corner_ao, corner_ao, 1.0))

		var p_right_outer := smp.pos + rg.flat_right * (rg.right_wall_x + WALL_THICKNESS) + rg.flat_up * (rg.right_floor_y - 0.005)
		acc.push_vertex(p_right_outer, rg.flat_up, Vector2(0.98, v_coord), outer_col)

	_stitch_quad_strip(acc, top_start, n, top_cols)

	# 2. Right outer edge (top -> bottom, -flat_up cross tangent = +flat_right).
	right_start = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var floor_under: float = floor_under_arr[i]
		var sec_ao: float = sec_ao_arr[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var rx: float = rg.right_wall_x + WALL_THICKNESS
		var pt_top := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - 0.005)
		var pt_bot := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - floor_under)
		acc.push_vertex(pt_top, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
		acc.push_vertex(pt_bot, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
	_stitch_quad_strip(acc, right_start, n, 2)

	# 3. Bottom underside (right -> left, -flat_right cross tangent = -flat_up).
	bot_start = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var floor_under: float = floor_under_arr[i]
		var sec_ao: float = sec_ao_arr[i] * 0.78
		var v_coord: float = smp.s * 0.25
		var bot_col := Color(sec_ao, sec_ao, sec_ao, 1.0)
		var p_r := smp.pos + rg.flat_right * (rg.right_wall_x + WALL_THICKNESS) + rg.flat_up * (rg.right_floor_y - floor_under)
		var p_l := smp.pos + rg.flat_right * (rg.left_wall_x - WALL_THICKNESS) + rg.flat_up * (rg.left_floor_y - floor_under)
		acc.push_vertex(p_r, -rg.flat_up, Vector2(0.12, v_coord), bot_col)
		acc.push_vertex(p_l, -rg.flat_up, Vector2(0.02, v_coord), bot_col)
	_stitch_quad_strip(acc, bot_start, n, 2)

	# 4. Left outer edge (bottom -> top, +flat_up cross tangent = -flat_right).
	left_start = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var floor_under: float = floor_under_arr[i]
		var sec_ao: float = sec_ao_arr[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var lx: float = rg.left_wall_x - WALL_THICKNESS
		var pt_bot := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - floor_under)
		var pt_top := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - 0.005)
		acc.push_vertex(pt_bot, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
		acc.push_vertex(pt_top, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
	_stitch_quad_strip(acc, left_start, n, 2)

	if cap_start:
		_append_rect_end_cap(acc, run_samples[0], rg_pool[0], floor_under_arr[0], true)
	if cap_end:
		_append_rect_end_cap(acc, run_samples[n - 1], rg_pool[n - 1], floor_under_arr[n - 1], false)


static func _append_rect_end_cap(
	acc: _MeshAccum,
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	floor_under: float,
	is_start: bool
) -> void:
	var lx: float = rg.left_wall_x - WALL_THICKNESS
	var rx: float = rg.right_wall_x + WALL_THICKNESS
	var tl := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - 0.005)
	var tr := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - 0.005)
	var br := smp.pos + rg.flat_right * rx + rg.flat_up * (rg.right_floor_y - floor_under)
	var bl := smp.pos + rg.flat_right * lx + rg.flat_up * (rg.left_floor_y - floor_under)
	var nrm: Vector3 = -smp.tangent if is_start else smp.tangent
	var col := Color(0.84, 0.84, 0.84, 1.0)
	var i_tl: int = acc.push_vertex(tl, nrm, Vector2(0.02, 0.0), col)
	var i_tr: int = acc.push_vertex(tr, nrm, Vector2(0.14, 0.0), col)
	var i_br: int = acc.push_vertex(br, nrm, Vector2(0.14, 0.2), col)
	var i_bl: int = acc.push_vertex(bl, nrm, Vector2(0.02, 0.2), col)
	if is_start:
		# Looking against +tangent (toward -tangent): tr is left, tl is right -> bl -> tl -> tr -> br is CW.
		acc.push_quad_cw(i_bl, i_tl, i_tr, i_br)
	else:
		acc.push_quad_cw(i_br, i_tr, i_tl, i_bl)


static func _append_closed_rails_run(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	sec_ao_arr: PackedFloat32Array,
	cap_start: bool,
	cap_end: bool
) -> void:
	_append_single_rail_run(acc, run_samples, rg_pool, sec_ao_arr, true, cap_start, cap_end)
	_append_single_rail_run(acc, run_samples, rg_pool, sec_ao_arr, false, cap_start, cap_end)


static func _append_single_rail_run(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	sec_ao_arr: PackedFloat32Array,
	is_left: bool,
	cap_start: bool,
	cap_end: bool
) -> void:
	var n: int = run_samples.size()
	var outer_start: int = acc.verts.size()
	var top_start: int = 0
	var inner_start: int = 0
	var bot_start: int = 0

	# Outer vertical face (bottom -> rim_base -> top on left; top -> rim_base -> bottom on right).
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_outer: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else (rg.right_wall_x + WALL_THICKNESS)
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var y_rim: float = maxf(y_bot + 0.04, y_top - RIM_HEIGHT)
		var nrm: Vector3 = -rg.flat_right if is_left else rg.flat_right
		var v_coord: float = smp.s * 0.25

		var wall_col := Color(0.90 * sec_ao, 0.90 * sec_ao, 0.90 * sec_ao, 0.44)
		var rim_col := Color(0.95 * sec_ao, 0.88 * sec_ao, 0.82 * sec_ao, 1.0)
		var base_p := smp.pos + rg.flat_right * x_outer

		if is_left:
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
		else:
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
	_stitch_quad_strip(acc, outer_start, n, 3)

	# Top rim crest (left -> right, +flat_up).
	top_start = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_l: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else rg.right_wall_x
		var x_r: float = rg.left_wall_x if is_left else (rg.right_wall_x + WALL_THICKNESS)
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var rim_ao: float = minf(1.0, sec_ao * 1.04)
		var rim_col := Color(1.0 * rim_ao, 0.93 * rim_ao, 0.87 * rim_ao, 1.0)
		var v_coord: float = smp.s * 0.25
		var top_off := smp.pos + rg.flat_up * y_top
		acc.push_vertex(top_off + rg.flat_right * x_l, rg.flat_up, Vector2(0.0, v_coord), rim_col)
		acc.push_vertex(top_off + rg.flat_right * x_r, rg.flat_up, Vector2(1.0, v_coord), rim_col)
	_stitch_quad_strip(acc, top_start, n, 2)

	# Inner vertical face (top -> rim_base -> bottom on left; bottom -> rim_base -> top on right).
	inner_start = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i]
		var x_inner: float = rg.left_wall_x if is_left else rg.right_wall_x
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var y_top: float = rg.left_top_y if is_left else rg.right_top_y
		var y_rim: float = maxf(y_bot + 0.04, y_top - RIM_HEIGHT)
		var nrm: Vector3 = rg.flat_right if is_left else -rg.flat_right
		var v_coord: float = smp.s * 0.25

		var wall_col := Color(0.92 * sec_ao, 0.92 * sec_ao, 0.92 * sec_ao, 0.44)
		var rim_col := Color(0.95 * sec_ao, 0.88 * sec_ao, 0.82 * sec_ao, 1.0)
		var base_p := smp.pos + rg.flat_right * x_inner

		if is_left:
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
		else:
			acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(0.0, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_rim, nrm, Vector2(0.8, v_coord), wall_col)
			acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(1.0, v_coord), rim_col)
	_stitch_quad_strip(acc, inner_start, n, 3)

	# Bottom edge (right -> left, -flat_up).
	bot_start = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var sec_ao: float = sec_ao_arr[i] * 0.78
		var x_l: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else rg.right_wall_x
		var x_r: float = rg.left_wall_x if is_left else (rg.right_wall_x + WALL_THICKNESS)
		var y_bot: float = rg.left_floor_y if is_left else rg.right_floor_y
		var bot_col := Color(sec_ao, sec_ao, sec_ao, 0.50)
		var v_coord: float = smp.s * 0.25
		var bot_off := smp.pos + rg.flat_up * y_bot
		acc.push_vertex(bot_off + rg.flat_right * x_r, -rg.flat_up, Vector2(1.0, v_coord), bot_col)
		acc.push_vertex(bot_off + rg.flat_right * x_l, -rg.flat_up, Vector2(0.0, v_coord), bot_col)
	_stitch_quad_strip(acc, bot_start, n, 2)

	if cap_start:
		_append_rail_end_cap(acc, run_samples[0], rg_pool[0], is_left, true)
	if cap_end:
		_append_rail_end_cap(acc, run_samples[n - 1], rg_pool[n - 1], is_left, false)


static func _append_rail_end_cap(
	acc: _MeshAccum,
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	is_left: bool,
	is_start: bool
) -> void:
	var x_l: float = (rg.left_wall_x - WALL_THICKNESS) if is_left else rg.right_wall_x
	var x_r: float = rg.left_wall_x if is_left else (rg.right_wall_x + WALL_THICKNESS)
	var y_b: float = rg.left_floor_y if is_left else rg.right_floor_y
	var y_t: float = rg.left_top_y if is_left else rg.right_top_y
	var tl := smp.pos + rg.flat_right * x_l + rg.flat_up * y_t
	var tr := smp.pos + rg.flat_right * x_r + rg.flat_up * y_t
	var br := smp.pos + rg.flat_right * x_r + rg.flat_up * y_b
	var bl := smp.pos + rg.flat_right * x_l + rg.flat_up * y_b
	var nrm: Vector3 = -smp.tangent if is_start else smp.tangent
	var col := Color(0.90, 0.90, 0.90, 0.65)
	var i_tl: int = acc.push_vertex(tl, nrm, Vector2(0.0, 0.0), col)
	var i_tr: int = acc.push_vertex(tr, nrm, Vector2(1.0, 0.0), col)
	var i_br: int = acc.push_vertex(br, nrm, Vector2(1.0, 1.0), col)
	var i_bl: int = acc.push_vertex(bl, nrm, Vector2(0.0, 1.0), col)
	if is_start:
		acc.push_quad_cw(i_bl, i_tl, i_tr, i_br)
	else:
		acc.push_quad_cw(i_br, i_tr, i_tl, i_bl)


static func _stitch_quad_strip(acc: _MeshAccum, base_start: int, n: int, p_len: int) -> void:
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


static func _scale_basis_local(b: Basis, s: Vector3) -> Basis:
	return Basis(b.x * s.x, b.y * s.y, b.z * s.z)


static func _sample_basis(smp: SimTypes.TrackSampleData) -> Basis:
	if (
		smp.right.length_squared() < 1e-6
		or smp.normal.length_squared() < 1e-6
		or smp.tangent.length_squared() < 1e-6
	):
		return Basis.IDENTITY
	return Basis(-smp.right, smp.normal, smp.tangent).orthonormalized()


static func _collect_chunk_props(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	samples: Array[SimTypes.TrackSampleData],
	s_idx0: int,
	s_idx1: int,
	result: ChunkBuildResult
) -> void:
	var hw: float = course.track_half_width
	var smp_scratch := SimTypes.TrackSampleData.new()

	# 1. Guardrail support pylons / snap-connector ties (half-open [s_start, s_end)).
	var first_pylon_s: float = maxf(3.0, ceil((slice.s_start - 1e-4) / PYLON_SPACING_M) * PYLON_SPACING_M)
	var pylon_limit_s: float = slice.s_end - 0.5 if course.is_endless_demo else minf(slice.s_end, course.total_length - 2.0)
	var s_cursor: float = first_pylon_s
	var tie_idx: int = 0
	while s_cursor < pylon_limit_s - 1e-4:
		TrackGeometry.sample_track_at_s_into(course, s_cursor, smp_scratch)
		if not smp_scratch.is_gap and not smp_scratch.is_booster:
			var b: Basis = _sample_basis(smp_scratch)
			result.pylon_transforms.append(Transform3D(b, smp_scratch.pos))
			var col := Color("#5C85BC") if (tie_idx % 2 == 0) else Color("#4C74AA")
			result.pylon_colors.append(col)
			tie_idx += 1
		s_cursor += PYLON_SPACING_M

	# 2. Motorized flywheel booster gates in this chunk.
	var b0: int = clampi(slice.booster_start_index, 0, course.boosters.size())
	var b1: int = clampi(slice.booster_end_index, b0, course.boosters.size())
	for bi in range(b0, b1):
		var bp := course.boosters[bi]
		TrackGeometry.sample_track_at_s_into(course, bp.s_mid, smp_scratch)
		var b: Basis = _sample_basis(smp_scratch)
		var base_xf := Transform3D(b, smp_scratch.pos)
		result.booster_transforms.append(base_xf)
		result.booster_pad_transforms.append(Transform3D(b, smp_scratch.pos + smp_scratch.normal * 0.035))
		for side in [-1.0, 1.0]:
			var roller_pos: Vector3 = smp_scratch.pos + b.x * (side * (hw + 0.10)) + b.y * 0.34
			result.roller_base_transforms.append(Transform3D(b, roller_pos))
			result.roller_spin_dirs.append(side)

	# 3. Jump takeoff lip hazard markers & twin beacon posts.
	for i in range(s_idx0, s_idx1):
		if not samples[i].is_gap and samples[i + 1].is_gap:
			var lip := samples[i]
			var b: Basis = _sample_basis(lip)
			var lip_pos: Vector3 = lip.pos + lip.normal * 0.035 - lip.tangent * 0.65
			result.jump_lip_transforms.append(Transform3D(b, lip_pos))
			for side in [-1.0, 1.0]:
				var post_pos: Vector3 = lip.pos + lip.right * (side * (hw + 0.24)) + lip.normal * 0.42 - lip.tangent * 0.35
				result.jump_beacon_transforms.append(Transform3D(b, post_pos))

	# 4. Loop base clamps & vertical struts (batched into single unit-box MultiMesh!).
	var l0: int = clampi(slice.loop_start_index, 0, course.loops.size())
	var l1: int = clampi(slice.loop_end_index, l0, course.loops.size())
	for li in range(l0, l1):
		var lp := course.loops[li]
		TrackGeometry.sample_track_at_s_into(course, lp.s_start, smp_scratch)
		var b: Basis = _sample_basis(smp_scratch)
		var local_shift: float = -lp.lateral_shift
		var span_x: float = absf(local_shift) + hw * 2.0 + 1.4

		# Base plate.
		var base_b := _scale_basis_local(b, Vector3(span_x, 0.28, 3.4))
		var base_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (-0.28)
		result.loop_clamp_transforms.append(Transform3D(base_b, base_p))
		result.loop_clamp_colors.append(Color("#3C689C"))

		# Vertical support strut.
		var strut_h: float = lp.radius * 2.0 + 0.28
		var strut_b := _scale_basis_local(b, Vector3(0.32, strut_h, 0.32))
		var strut_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (lp.radius - 0.1)
		result.loop_clamp_transforms.append(Transform3D(strut_b, strut_p))
		result.loop_clamp_colors.append(Color("#3C689C"))

		# Top accent clamp.
		var top_b := _scale_basis_local(b, Vector3(absf(local_shift) + 0.85, 0.24, 0.65))
		var top_p := smp_scratch.pos + b.x * (local_shift * 0.5) + b.y * (lp.radius * 2.0 + 0.22)
		result.loop_clamp_transforms.append(Transform3D(top_b, top_p))
		result.loop_clamp_colors.append(Color("#D4A93D"))

		if not course.is_endless_demo:
			var pier_h: float = maxf(0.5, smp_scratch.pos.y - 0.35 + SEABED_DEPTH)
			var pier_p := Vector3(
				smp_scratch.pos.x + b.x.x * (local_shift * 0.5),
				smp_scratch.pos.y - 0.35 - pier_h * 0.5,
				smp_scratch.pos.z + b.x.z * (local_shift * 0.5)
			)
			result.pier_transforms.append(Transform3D(Basis.from_scale(Vector3(1.15, pier_h, 1.15)), pier_p))
			result.pier_colors.append(Color("#3C689C"))
			result.foam_transforms.append(Transform3D(Basis.from_scale(Vector3(1.4, 1.0, 1.4)), Vector3(pier_p.x, 0.06, pier_p.z)))

	# 5. Sky-pier support columns & water foam rings (only for ocean tracks).
	if not course.is_endless_demo:
		var first_pier_s: float = maxf(3.0, ceil((slice.s_start - 1e-4) / PIER_SPACING_M) * PIER_SPACING_M)
		var pier_end: float = minf(slice.s_end, course.total_length - 12.0)
		var ps: float = first_pier_s
		while ps < pier_end - 1e-4:
			TrackGeometry.sample_track_at_s_into(course, ps, smp_scratch)
			if not smp_scratch.is_gap and not smp_scratch.is_loop:
				var top_y: float = smp_scratch.pos.y - FLOOR_THICKNESS - 0.26
				if top_y >= 0.35:
					var total_h: float = top_y + SEABED_DEPTH
					var col_pos := Vector3(smp_scratch.pos.x, top_y - total_h * 0.5, smp_scratch.pos.z)
					result.pier_transforms.append(Transform3D(Basis.from_scale(Vector3(1.0, total_h, 1.0)), col_pos))
					result.pier_colors.append(Color("#6B94C7"))
					result.foam_transforms.append(Transform3D(Basis.IDENTITY, Vector3(smp_scratch.pos.x, 0.06, smp_scratch.pos.z)))
			ps += PIER_SPACING_M


static func build_pylon_clip_mesh(hw: float) -> ArrayMesh:
	var acc := _MeshAccum.new()
	var clip_col := Color("#5C85BC")
	var brace_col := Color("#476E9E")
	# Under-deck cross tie.
	acc.add_box(Vector3(0.0, -0.17, 0.0), Vector3(hw * 2.0 + 0.38, 0.16, 0.44), clip_col)
	# Twin guardrail support pylons gripping outer walls.
	for side in [-1.0, 1.0]:
		acc.add_box(Vector3(side * (hw + 0.19), 0.16, 0.0), Vector3(0.11, 0.54, 0.24), brace_col)
		acc.add_box(Vector3(side * (hw + 0.24), -0.05, 0.0), Vector3(0.16, 0.18, 0.34), clip_col)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_pier_column_mesh() -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_cylinder(0.26, 0.38, 1.0, 8, Color.WHITE, Transform3D.IDENTITY, false)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_foam_ring_mesh() -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_ring(0.45, 0.96, 16, Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_booster_gate_mesh(hw: float, materials: TrackMaterials) -> ArrayMesh:
	var body := _MeshAccum.new()
	var gold := Color("#D4A93D")
	var trim := Color("#1E2430")
	for side in [-1.0, 1.0]:
		body.add_box(Vector3(side * (hw + 0.60), 0.42, 0.0), Vector3(0.95, 1.05, 3.2), gold)
		body.add_box(Vector3(side * (hw + 0.60), 0.72, 0.0), Vector3(0.98, 0.20, 2.8), trim)
		body.add_box(Vector3(side * (hw + 0.75), 1.15, 0.0), Vector3(0.24, 1.15, 0.32), trim)
	body.add_box(Vector3(0.0, 1.68, 0.0), Vector3(hw * 2.0 + 2.2, 0.24, 0.65), trim)

	var glow := _MeshAccum.new()
	glow.add_box(Vector3(0.0, 1.54, 0.0), Vector3(hw * 1.8, 0.10, 0.28), Color.WHITE)

	var mesh := ArrayMesh.new()
	body.commit_to_mesh(mesh, materials.booster_body_mat)
	glow.commit_to_mesh(mesh, materials.booster_glow_mat)
	return mesh


static func build_booster_pad_mesh(hw: float) -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_plane_xz(hw * 1.72, 4.2, Color.WHITE, 0.0, false)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_roller_mesh() -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_cylinder(0.42, 0.42, 0.45, 12, Color.WHITE, Transform3D.IDENTITY, true)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_jump_lip_mesh(hw: float) -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_plane_xz(hw * 1.85, 1.35, Color.WHITE, 0.0, false)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_jump_beacon_mesh() -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_box(Vector3.ZERO, Vector3(0.16, 0.78, 0.20), Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_unit_box_mesh() -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_start_and_finish_meshes(
	course: SimTypes.TrackCourseData,
	materials: TrackMaterials
) -> Dictionary:
	if course == null or course.samples.is_empty():
		return {
			"gantry_mesh": ArrayMesh.new(),
			"banner_mesh": null,
			"lamp_mesh": ArrayMesh.new(),
			"lamp_xforms": [] as Array[Transform3D],
			"buoy_mesh": ArrayMesh.new(),
			"buoy_xforms": [] as Array[Transform3D],
			"buoy_foam_xforms": [] as Array[Transform3D],
		}
	var hw: float = course.track_half_width
	var smp := SimTypes.TrackSampleData.new()

	# Merged dark gantry frame for start gate (+ finish arch pillars when non-endless).
	var gantry_acc := _MeshAccum.new()
	var slate := Color("#1E293B")
	var start_s: float = course.start_gate_s if course.start_gate_s > 0.0 else 12.6
	TrackGeometry.sample_track_at_s_into(course, start_s, smp)
	var start_xf := Transform3D(_sample_basis(smp), smp.pos)

	for side in [-1.0, 1.0]:
		gantry_acc.add_box(Vector3(side * (hw + 0.30), 1.25, 0.0), Vector3(0.32, 2.7, 0.40), slate, start_xf)
	gantry_acc.add_box(Vector3(0.0, 2.55, 0.0), Vector3(hw * 2.0 + 0.90, 0.60, 0.46), slate, start_xf)

	var lamp_spacing: float = minf(0.85, maxf(0.45, hw * 0.45))
	var lamp_xforms: Array[Transform3D] = []
	for l in range(3):
		var local_p := Vector3(float(l - 1) * lamp_spacing, 2.55, -0.25)
		lamp_xforms.append(Transform3D(start_xf.basis, start_xf * local_p))

	var banner_mesh: ArrayMesh = null
	var buoy_xforms: Array[Transform3D] = []
	var buoy_foam_xforms: Array[Transform3D] = []

	if not course.is_endless_demo:
		var arch_course: SimTypes.TrackCourseData = course
		var should_draw_finish_arch: bool = true
		if course.is_closed_loop:
			if course.finish_spur != null and not course.finish_spur.samples.is_empty():
				arch_course = course.finish_spur
			else:
				should_draw_finish_arch = false
		var arch_hw: float = hw
		if should_draw_finish_arch:
			var arch_inset: float = clampf(arch_course.finish_arch_inset, 0.4, maxf(0.4, arch_course.total_length - 2.0))
			var arch_s: float = maxf(2.0, arch_course.total_length - arch_inset)
			TrackGeometry.sample_track_at_s_into(arch_course, arch_s, smp)
			arch_hw = maxf(arch_course.track_half_width, smp.half_width)
			var arch_xf := Transform3D(_sample_basis(smp), smp.pos)
			for side in [-1.0, 1.0]:
				gantry_acc.add_box(Vector3(side * (arch_hw + 0.34), 1.60, 0.0), Vector3(0.36, 3.4, 0.44), slate, arch_xf)

			var banner_acc := _MeshAccum.new()
			banner_acc.add_box(Vector3(0.0, 3.0, 0.0), Vector3(arch_hw * 2.0 + 1.05, 1.02, 0.48), Color.WHITE, arch_xf)
			banner_mesh = ArrayMesh.new()
			banner_acc.commit_to_mesh(banner_mesh, materials.checkered_mat)

		if course.show_ocean_buoys and course.splash_zone != null:
			var sz := course.splash_zone
			var side_x: float = -sz.entry_forward.z
			var side_z: float = sz.entry_forward.x
			var buoy_span: float = maxf(6.2, arch_hw + 4.8)
			for side in [-1.0, 1.0]:
				var bx: float = sz.center.x + side_x * side * buoy_span + sz.entry_forward.x * 1.5
				var bz: float = sz.center.z + side_z * side * buoy_span + sz.entry_forward.z * 1.5
				buoy_xforms.append(Transform3D(Basis.IDENTITY, Vector3(bx, 0.0, bz)))
				buoy_foam_xforms.append(Transform3D(Basis.from_scale(Vector3(1.65, 1.0, 1.65)), Vector3(bx, 0.06, bz)))

	var gantry_mesh := ArrayMesh.new()
	gantry_acc.commit_to_mesh(gantry_mesh, materials.gantry_mat)

	var lamp_mesh := ArrayMesh.new()
	var lamp_acc := _MeshAccum.new()
	lamp_acc.add_cylinder(0.16, 0.16, 0.14, 12, Color.WHITE, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO), true)
	lamp_acc.commit_to_mesh(lamp_mesh, materials.start_light_mat)

	var buoy_mesh := ArrayMesh.new()
	var buoy_acc := _MeshAccum.new()
	buoy_acc.add_cylinder(0.85, 0.95, 0.65, 14, Color("#F8FAFC"), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.18, 0.0)), true)
	buoy_acc.add_cylinder(0.02, 0.68, 1.25, 14, Color("#D46732"), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.10, 0.0)), true)
	buoy_acc.commit_to_mesh(buoy_mesh, materials.buoy_mat)

	return {
		"gantry_mesh": gantry_mesh,
		"banner_mesh": banner_mesh,
		"lamp_mesh": lamp_mesh,
		"lamp_xforms": lamp_xforms,
		"buoy_mesh": buoy_mesh,
		"buoy_xforms": buoy_xforms,
		"buoy_foam_xforms": buoy_foam_xforms,
	}


static func build_water_trough_mesh(
	samples: Array[SimTypes.TrackSampleData],
	materials: TrackMaterials,
	water_offset_y: float = 0.045
) -> ArrayMesh:
	var acc := _MeshAccum.new()
	var n: int = samples.size()
	if n < 2:
		return ArrayMesh.new()

	var start: int = 0
	for i in range(n):
		var smp := samples[i]
		var w: float = maxf(0.5, smp.half_width - 0.14)
		var v_coord: float = smp.s * 0.3
		var c := Color(0.9, 0.96, 1.0, 0.55)
		acc.push_vertex(smp.pos - smp.right * w + smp.normal * water_offset_y, smp.normal, Vector2(0.0, v_coord), c)
		acc.push_vertex(smp.pos + smp.right * w + smp.normal * water_offset_y, smp.normal, Vector2(1.0, v_coord), c)
	_stitch_quad_strip(acc, start, n, 2)

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, materials.water_trough_mat)
	return mesh


static func build_fence_post_mesh() -> ArrayMesh:
	var acc := _MeshAccum.new()
	var collar_col := Color("#334155")
	var post_col := Color("#64748B")
	var bracket_col := Color("#475569")
	var cap_col := Color("#7DD3FC")
	acc.add_box(Vector3(0.0, 0.04, 0.0), Vector3(0.13, 0.10, 0.16), collar_col)
	acc.add_box(Vector3(0.0, SAFETY_FENCE_HEIGHT * 0.5, 0.0), Vector3(0.08, SAFETY_FENCE_HEIGHT, 0.09), post_col)
	acc.add_box(Vector3(0.0, SAFETY_FENCE_HEIGHT * 0.55, 0.0), Vector3(0.11, 0.07, 0.11), bracket_col)
	acc.add_box(Vector3(0.0, SAFETY_FENCE_HEIGHT + 0.02, 0.0), Vector3(0.12, 0.09, 0.12), cap_col)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func _append_opaque_fence_bar_strip(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool,
	h_lo: float,
	h_hi: float,
	col: Color
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	var start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_base: float = rg.left_top_y if is_left else rg.right_top_y
		var nrm: Vector3 = -rg.flat_right if is_left else rg.flat_right
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_lo), nrm, Vector2(u_coord, 0.0), col)
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_hi), nrm, Vector2(u_coord, 1.0), col)
	_stitch_quad_strip(acc, start, n, 2)


static func _append_opaque_fence_bars(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool
) -> void:
	_append_opaque_fence_bar_strip(acc, run_samples, rg_pool, is_left, SAFETY_FENCE_HEIGHT - 0.11, SAFETY_FENCE_HEIGHT, Color(0.88, 0.96, 1.0, 1.0))
	_append_opaque_fence_bar_strip(acc, run_samples, rg_pool, is_left, SAFETY_FENCE_HEIGHT * 0.66 - 0.032, SAFETY_FENCE_HEIGHT * 0.66 + 0.032, Color(0.68, 0.90, 1.0, 1.0))
	_append_opaque_fence_bar_strip(acc, run_samples, rg_pool, is_left, SAFETY_FENCE_HEIGHT * 0.33 - 0.032, SAFETY_FENCE_HEIGHT * 0.33 + 0.032, Color(0.62, 0.86, 0.98, 1.0))


static func _append_fence_ribbon_strip(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	var start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_bot: float = (rg.left_top_y if is_left else rg.right_top_y) - 0.02
		var y_top: float = (rg.left_top_y if is_left else rg.right_top_y) + SAFETY_FENCE_HEIGHT
		var nrm: Vector3 = -rg.flat_right if is_left else rg.flat_right
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * y_bot, nrm, Vector2(u_coord, 0.0), Color.WHITE)
		acc.push_vertex(base_p + rg.flat_up * y_top, nrm, Vector2(u_coord, 1.0), Color.WHITE)
	_stitch_quad_strip(acc, start, n, 2)


static func _append_fence_posts_at_sample(
	out_xforms: Array[Transform3D],
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry
) -> void:
	var b := Basis(-rg.flat_right, rg.flat_up, smp.tangent).orthonormalized()
	var left_x: float = rg.left_wall_x - WALL_THICKNESS * 0.5
	var right_x: float = rg.right_wall_x + WALL_THICKNESS * 0.5
	out_xforms.append(Transform3D(b, smp.pos + rg.flat_right * left_x + rg.flat_up * rg.left_top_y))
	out_xforms.append(Transform3D(b, smp.pos + rg.flat_right * right_x + rg.flat_up * rg.right_top_y))


static func build_safety_barrier_chunk(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	materials: TrackMaterials,
	rail_height: float = 0.87,
	opaque_bars_only: bool = false,
	commit_mesh: bool = true
) -> SafetyBarrierBuildResult:
	var result := SafetyBarrierBuildResult.new()
	if course == null or course.samples.is_empty() or slice == null:
		return result

	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var s_idx0: int = clampi(slice.sample_start_index, 0, samples.size() - 1)
	var s_idx1: int = clampi(slice.sample_end_index, s_idx0, samples.size() - 1)
	if s_idx1 - s_idx0 < 1:
		return result

	var wall_h: float = clampf(rail_height, 0.25, 1.0)
	var rg_pool: Array[TrackGeometry.TrackRailGeometry] = []
	var floor_under_arr := PackedFloat32Array()
	var sec_ao_arr := PackedFloat32Array()
	var acc := _MeshAccum.new()

	var sub_runs: Array[Dictionary] = _split_sample_runs(samples, s_idx0, s_idx1)
	for sub in sub_runs:
		var run_samples: Array[SimTypes.TrackSampleData] = sub["samples"]
		var cap_start: bool = bool(sub["cap_start"])
		var cap_end: bool = bool(sub["cap_end"])
		var n: int = run_samples.size()
		if n < 2:
			continue

		_precompute_run_geometry(run_samples, wall_h, rg_pool, floor_under_arr, sec_ao_arr)
		if opaque_bars_only:
			_append_opaque_fence_bars(acc, run_samples, rg_pool, true)
			_append_opaque_fence_bars(acc, run_samples, rg_pool, false)
		else:
			_append_fence_ribbon_strip(acc, run_samples, rg_pool, true)
			_append_fence_ribbon_strip(acc, run_samples, rg_pool, false)

		var s_first: float = run_samples[0].s
		var s_last: float = run_samples[n - 1].s
		if cap_start and not run_samples[0].is_booster:
			_append_fence_posts_at_sample(result.post_transforms, run_samples[0], rg_pool[0])

		var next_post_s: float = maxf(3.0, ceil((s_first - 1e-4) / PYLON_SPACING_M) * PYLON_SPACING_M)
		for i in range(n):
			var smp := run_samples[i]
			if smp.s + 1e-4 < next_post_s:
				continue
			while next_post_s <= smp.s + 1e-4:
				next_post_s += PYLON_SPACING_M
			if smp.is_booster:
				continue
			if cap_start and smp.s - s_first < 1.2:
				continue
			if cap_end and s_last - smp.s < 1.2:
				continue
			_append_fence_posts_at_sample(result.post_transforms, smp, rg_pool[i])

		if cap_end and not run_samples[n - 1].is_booster:
			_append_fence_posts_at_sample(result.post_transforms, run_samples[n - 1], rg_pool[n - 1])

	if not acc.is_empty():
		var arrays: Array = acc.build_arrays()
		result.mesh_arrays = arrays
		if commit_mesh and not arrays.is_empty():
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			if materials != null:
				var mat: Material = materials.safety_barrier_opaque_mat if opaque_bars_only else materials.safety_barrier_mat
				mesh.surface_set_material(0, mat)
			result.mesh = mesh

	return result
