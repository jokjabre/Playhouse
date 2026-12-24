class_name TrackMeshBuilder extends RefCounted
## Pure mesh builder producing outward-wound ArrayMesh geometry for TrackChunkSliceData
## (track decks, loop decks, side guardrails) and reusable prop meshes
## for MultiMeshInstance3D batching.

const SURFACE_REGULAR_FLOOR: int = 0
const SURFACE_LOOP_FLOOR: int = 1
const SURFACE_REGULAR_RAILS: int = 2
const SURFACE_LOOP_RAILS: int = 3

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
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null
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

	var sub_runs: Array[Dictionary] = _split_sample_runs(samples, s_idx0, s_idx1, course.is_closed_loop)
	for sub in sub_runs:
		var is_loop: bool = bool(sub["is_loop"])
		var run_samples: Array[SimTypes.TrackSampleData] = sub["samples"]
		var cap_start: bool = bool(sub["cap_start"])
		var cap_end: bool = bool(sub["cap_end"])
		var floor_acc: _MeshAccum = loop_floor if is_loop else reg_floor
		var rail_acc: _MeshAccum = loop_rails if is_loop else reg_rails

		_precompute_run_geometry(run_samples, wall_h, rg_pool, floor_under_arr, sec_ao_arr)
		var run_has_hazards: bool = (
			not is_loop
			and not course.hazards.is_empty()
			and TrackHazards.has_hazard_in_range(course.hazards, run_samples[0].s, run_samples[run_samples.size() - 1].s)
		)
		if parent_circuit != null:
			_append_closed_floor_run_masked(
				floor_acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, floor_steps, cap_end, parent_circuit
			)
		elif run_has_hazards:
			TrackHazardMesh.append_floor_with_hazards(
				floor_acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, floor_steps, cap_start, cap_end, course.hazards
			)
		else:
			_append_closed_floor_run(floor_acc, run_samples, rg_pool, floor_under_arr, sec_ao_arr, floor_steps, cap_start, cap_end)
		if parent_circuit != null or cutout_spur != null:
			_append_closed_rails_run_masked(
				rail_acc, run_samples, rg_pool, sec_ao_arr, cap_start, cap_end, wall_h, course, parent_circuit, cutout_spur
			)
		elif run_has_hazards:
			TrackHazardMesh.append_rails_with_hazards(
				rail_acc, run_samples, rg_pool, sec_ao_arr, cap_start, cap_end, course.hazards, wall_h
			)
		else:
			_append_closed_rails_run(rail_acc, run_samples, rg_pool, sec_ao_arr, cap_start, cap_end)

	_commit_surface_if_nonempty(mesh, reg_floor, materials.track_mat, SURFACE_REGULAR_FLOOR, result)
	_commit_surface_if_nonempty(mesh, loop_floor, materials.loop_floor_mat, SURFACE_LOOP_FLOOR, result)
	_commit_surface_if_nonempty(mesh, reg_rails, materials.rail_mat, SURFACE_REGULAR_RAILS, result)
	_commit_surface_if_nonempty(mesh, loop_rails, materials.loop_rail_mat, SURFACE_LOOP_RAILS, result)

	_collect_chunk_props(course, slice, samples, s_idx0, s_idx1, result, parent_circuit)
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


static func _sample_section_ao(smp: SimTypes.TrackSampleData) -> float:
	var loop_ao: float = 1.0
	if smp.is_loop and smp.normal.y < 0.2:
		loop_ao = 0.94 + 0.05 * maxf(0.0, smp.normal.y + 1.0) * 0.5
	return loop_ao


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


static func _compute_trimmed_floor_span(
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	parent_circuit: SimTypes.TrackCourseData
) -> Vector3:
	# Returns Vector3(trim_l, trim_r, valid_flag) where valid_flag > 0.5 means visible.
	var raw_lx: float = rg.left_wall_x - WALL_THICKNESS
	var raw_rx: float = rg.right_wall_x + WALL_THICKNESS
	var edge_margin: float = WALL_THICKNESS + 0.03
	var cut_margin: float = WALL_THICKNESS - 0.01
	var p_l: Vector3 = smp.pos + rg.flat_right * raw_lx + rg.flat_up * rg.left_floor_y
	var p_r: Vector3 = smp.pos + rg.flat_right * raw_rx + rg.flat_up * rg.right_floor_y
	var p_m: Vector3 = smp.pos + rg.flat_up * ((rg.left_floor_y + rg.right_floor_y) * 0.5)
	var l_in: bool = _is_point_inside_course_deck(p_l, parent_circuit, edge_margin)
	var r_in: bool = _is_point_inside_course_deck(p_r, parent_circuit, edge_margin)
	if l_in and r_in:
		return Vector3(raw_lx, raw_rx, 0.0)
	if not l_in and not r_in:
		if _is_point_inside_course_deck(p_m, parent_circuit, edge_margin):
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
		var mid_in: bool = _is_point_inside_course_deck(mp, parent_circuit, cut_margin)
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


static func _append_trimmed_floor_subrun(
	acc: _MeshAccum,
	seg_samples: Array[SimTypes.TrackSampleData],
	seg_rgs: Array[TrackGeometry.TrackRailGeometry],
	seg_under: PackedFloat32Array,
	seg_ao: PackedFloat32Array,
	seg_lx: PackedFloat32Array,
	seg_rx: PackedFloat32Array,
	floor_steps: int,
	cap_end: bool
) -> void:
	var n: int = seg_samples.size()
	if n < 2:
		return
	var cols: int = floor_steps + 1
	var inv_steps: float = 1.0 / float(floor_steps)

	# 1. Top driving surface clipped cleanly to [trim_l, trim_r] while preserving lane UV alignment.
	var top_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var sec_ao: float = seg_ao[i]
		var v_coord: float = smp.s * 0.25
		var tl: float = seg_lx[i]
		var tr: float = seg_rx[i]
		var full_span: float = maxf(1e-4, rg.right_wall_x - rg.left_wall_x)
		for k in range(cols):
			var local_frac: float = float(k) * inv_steps
			var lx: float = lerpf(tl, tr, local_frac)
			var wall_frac: float = clampf((lx - rg.left_wall_x) / full_span, 0.0, 1.0)
			var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, wall_frac)
			var u_coord: float = clampf(0.2 + 0.6 * ((lx - rg.left_wall_x) / full_span), 0.02, 0.98)
			var edge_dist: float = minf(wall_frac, 1.0 - wall_frac)
			var corner_ao: float = (0.86 if edge_dist < 0.02 else (0.94 if edge_dist < 0.24 else 1.0)) * sec_ao
			var pt := smp.pos + rg.flat_right * lx + rg.flat_up * ly
			acc.push_vertex(pt, rg.flat_up, Vector2(u_coord, v_coord), Color(corner_ao, corner_ao, corner_ao, 1.0))
	_stitch_quad_strip(acc, top_start, n, cols)

	# 2. Right outer edge.
	var right_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var floor_under: float = seg_under[i]
		var sec_ao: float = seg_ao[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var rx: float = seg_rx[i]
		var wall_frac: float = clampf((rx - rg.left_wall_x) / maxf(1e-4, rg.right_wall_x - rg.left_wall_x), 0.0, 1.0)
		var ry: float = lerpf(rg.left_floor_y, rg.right_floor_y, wall_frac)
		var pt_top := smp.pos + rg.flat_right * rx + rg.flat_up * (ry - 0.005)
		var pt_bot := smp.pos + rg.flat_right * rx + rg.flat_up * (ry - floor_under)
		acc.push_vertex(pt_top, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
		acc.push_vertex(pt_bot, rg.flat_right, Vector2(0.98, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
	_stitch_quad_strip(acc, right_start, n, 2)

	# 3. Bottom underside.
	var bot_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var floor_under: float = seg_under[i]
		var sec_ao: float = seg_ao[i] * 0.78
		var v_coord: float = smp.s * 0.25
		var bot_col := Color(sec_ao, sec_ao, sec_ao, 1.0)
		var lx: float = seg_lx[i]
		var rx: float = seg_rx[i]
		var full_span: float = maxf(1e-4, rg.right_wall_x - rg.left_wall_x)
		var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, clampf((lx - rg.left_wall_x) / full_span, 0.0, 1.0))
		var ry: float = lerpf(rg.left_floor_y, rg.right_floor_y, clampf((rx - rg.left_wall_x) / full_span, 0.0, 1.0))
		var p_r := smp.pos + rg.flat_right * rx + rg.flat_up * (ry - floor_under)
		var p_l := smp.pos + rg.flat_right * lx + rg.flat_up * (ly - floor_under)
		acc.push_vertex(p_r, -rg.flat_up, Vector2(0.12, v_coord), bot_col)
		acc.push_vertex(p_l, -rg.flat_up, Vector2(0.02, v_coord), bot_col)
	_stitch_quad_strip(acc, bot_start, n, 2)

	# 4. Left outer edge.
	var left_start: int = acc.verts.size()
	for i in range(n):
		var smp := seg_samples[i]
		var rg := seg_rgs[i]
		var floor_under: float = seg_under[i]
		var sec_ao: float = seg_ao[i] * 0.86
		var v_coord: float = smp.s * 0.25
		var lx: float = seg_lx[i]
		var wall_frac: float = clampf((lx - rg.left_wall_x) / maxf(1e-4, rg.right_wall_x - rg.left_wall_x), 0.0, 1.0)
		var ly: float = lerpf(rg.left_floor_y, rg.right_floor_y, wall_frac)
		var pt_bot := smp.pos + rg.flat_right * lx + rg.flat_up * (ly - floor_under)
		var pt_top := smp.pos + rg.flat_right * lx + rg.flat_up * (ly - 0.005)
		acc.push_vertex(pt_bot, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao * 0.88, sec_ao * 0.88, sec_ao * 0.88, 1.0))
		acc.push_vertex(pt_top, -rg.flat_right, Vector2(0.02, v_coord), Color(sec_ao, sec_ao, sec_ao, 1.0))
	_stitch_quad_strip(acc, left_start, n, 2)

	if cap_end:
		_append_rect_end_cap(acc, seg_samples[n - 1], seg_rgs[n - 1], seg_under[n - 1], false)


static func _append_closed_floor_run_masked(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	floor_under_arr: PackedFloat32Array,
	sec_ao_arr: PackedFloat32Array,
	floor_steps: int,
	cap_end: bool,
	parent_circuit: SimTypes.TrackCourseData
) -> void:
	var n: int = run_samples.size()
	var seg_samples: Array[SimTypes.TrackSampleData] = []
	var seg_rgs: Array[TrackGeometry.TrackRailGeometry] = []
	var seg_under := PackedFloat32Array()
	var seg_ao := PackedFloat32Array()
	var seg_lx := PackedFloat32Array()
	var seg_rx := PackedFloat32Array()

	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var span := _compute_trimmed_floor_span(smp, rg, parent_circuit)
		if span.z > 0.5:
			seg_samples.append(smp)
			seg_rgs.append(rg)
			seg_under.append(floor_under_arr[i])
			seg_ao.append(sec_ao_arr[i])
			seg_lx.append(span.x)
			seg_rx.append(span.y)
		elif seg_samples.size() >= 2:
			_append_trimmed_floor_subrun(acc, seg_samples, seg_rgs, seg_under, seg_ao, seg_lx, seg_rx, floor_steps, false)
			seg_samples.clear()
			seg_rgs.clear()
			seg_under.clear()
			seg_ao.clear()
			seg_lx.clear()
			seg_rx.clear()
		else:
			seg_samples.clear()
			seg_rgs.clear()
			seg_under.clear()
			seg_ao.clear()
			seg_lx.clear()
			seg_rx.clear()

	if seg_samples.size() >= 2:
		_append_trimmed_floor_subrun(acc, seg_samples, seg_rgs, seg_under, seg_ao, seg_lx, seg_rx, floor_steps, cap_end)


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


static func _should_mask_side_point(
	world_p: Vector3,
	is_left: bool,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData
) -> bool:
	if parent_circuit != null:
		return _is_point_inside_course_deck(world_p, parent_circuit, WALL_THICKNESS + 0.06)
	if cutout_spur != null and course != null:
		var exit_side: float = course.spur_exit_side
		var is_exit_side: bool = (is_left and exit_side < -0.5) or (not is_left and exit_side > 0.5)
		if is_exit_side:
			return _is_point_inside_course_deck(world_p, cutout_spur, -0.04, 0.8, 48.0)
	return false


static func _lerp_sample_and_rg(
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
	return {"smp": s_mid, "rg": rg_mid, "ao": _sample_section_ao(s_mid)}


static func _find_side_boundary_entry(
	smp_a: SimTypes.TrackSampleData,
	smp_b: SimTypes.TrackSampleData,
	a_masked: bool,
	is_left: bool,
	wall_h: float,
	use_top_y: bool,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData
) -> Dictionary:
	var lo: float = 0.0
	var hi: float = 1.0
	var best: Dictionary = {}
	for _iter in range(6):
		var mid: float = (lo + hi) * 0.5
		best = _lerp_sample_and_rg(smp_a, smp_b, mid, wall_h)
		var sm: SimTypes.TrackSampleData = best["smp"]
		var rgm: TrackGeometry.TrackRailGeometry = best["rg"]
		var x_pos: float = (rgm.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rgm.right_wall_x + WALL_THICKNESS * 0.5)
		var y_pos: float = (rgm.left_top_y if is_left else rgm.right_top_y) if use_top_y else (rgm.left_floor_y if is_left else rgm.right_floor_y)
		var wp: Vector3 = sm.pos + rgm.flat_right * x_pos + rgm.flat_up * y_pos
		var broken_m: bool = (
			course != null
			and not course.hazards.is_empty()
			and TrackHazards.is_side_broken_at(course.hazards, sm.s, is_left)
		)
		var m_masked: bool = broken_m or _should_mask_side_point(wp, is_left, course, parent_circuit, cutout_spur)
		if m_masked == a_masked:
			lo = mid
		else:
			hi = mid
	return best


static func _append_closed_rails_run_masked(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	sec_ao_arr: PackedFloat32Array,
	cap_start: bool,
	cap_end: bool,
	wall_h: float,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData
) -> void:
	for is_left in [true, false]:
		var n: int = run_samples.size()
		var seg_samples: Array[SimTypes.TrackSampleData] = []
		var seg_rgs: Array[TrackGeometry.TrackRailGeometry] = []
		var seg_ao := PackedFloat32Array()
		var prev_masked: bool = false
		var seg_cap_start: bool = cap_start

		for i in range(n):
			var smp := run_samples[i]
			var rg := rg_pool[i]
			var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
			var y_pos: float = rg.left_floor_y if is_left else rg.right_floor_y
			var world_p := smp.pos + rg.flat_right * x_pos + rg.flat_up * y_pos
			var broken_here: bool = (
				course != null
				and not course.hazards.is_empty()
				and TrackHazards.is_side_broken_at(course.hazards, smp.s, is_left)
			)
			var masked: bool = broken_here or _should_mask_side_point(world_p, is_left, course, parent_circuit, cutout_spur)

			if not masked:
				if i > 0 and prev_masked:
					var bnd := _find_side_boundary_entry(
						run_samples[i - 1], smp, true, is_left, wall_h, false, course, parent_circuit, cutout_spur
					)
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					seg_ao.append(float(bnd["ao"]))
					seg_cap_start = true
				elif seg_samples.is_empty():
					seg_cap_start = cap_start and i == 0
				seg_samples.append(smp)
				seg_rgs.append(rg)
				seg_ao.append(sec_ao_arr[i])
			else:
				if i > 0 and not prev_masked and not seg_samples.is_empty():
					var bnd := _find_side_boundary_entry(
						run_samples[i - 1], smp, false, is_left, wall_h, false, course, parent_circuit, cutout_spur
					)
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					seg_ao.append(float(bnd["ao"]))
					if seg_samples.size() >= 2:
						_append_single_rail_run(acc, seg_samples, seg_rgs, seg_ao, is_left, seg_cap_start, true)
				seg_samples.clear()
				seg_rgs.clear()
				seg_ao.clear()
			prev_masked = masked

		if seg_samples.size() >= 2:
			_append_single_rail_run(acc, seg_samples, seg_rgs, seg_ao, is_left, seg_cap_start, cap_end)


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
	result: ChunkBuildResult,
	parent_circuit: SimTypes.TrackCourseData = null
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
		if not smp_scratch.is_gap:
			var pylon_blocked: bool = false
			if parent_circuit != null:
				var p_l: Vector3 = smp_scratch.pos + smp_scratch.right * (smp_scratch.width_offset - smp_scratch.half_width - 0.30)
				var p_r: Vector3 = smp_scratch.pos + smp_scratch.right * (smp_scratch.width_offset + smp_scratch.half_width + 0.30)
				pylon_blocked = (
					_is_point_inside_course_deck(smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset, parent_circuit, WALL_THICKNESS + 0.25)
					or _is_point_inside_course_deck(p_l, parent_circuit, WALL_THICKNESS + 0.25)
					or _is_point_inside_course_deck(p_r, parent_circuit, WALL_THICKNESS + 0.25)
				)
			if not pylon_blocked and not course.hazards.is_empty():
				if (
					TrackHazards.get_broken_side_mask(course.hazards, s_cursor) != 0
					or TrackHazards.has_hole_in_range(course.hazards, s_cursor - 0.45, s_cursor + 0.45)
				):
					pylon_blocked = true
			if not pylon_blocked:
				var b: Basis = _sample_basis(smp_scratch)
				var width_ratio: float = clampf(smp_scratch.half_width / maxf(0.1, hw), 0.15, 2.5)
				if absf(width_ratio - 1.0) > 0.01:
					b = _scale_basis_local(b, Vector3(width_ratio, 1.0, 1.0))
				var tie_pos: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
				result.pylon_transforms.append(Transform3D(b, tie_pos))
				var col := Color("#5C85BC") if (tie_idx % 2 == 0) else Color("#4C74AA")
				result.pylon_colors.append(col)
				tie_idx += 1
		s_cursor += PYLON_SPACING_M

	# 2. Jump takeoff lip hazard markers & twin beacon posts.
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
				var deck_center: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
				var pier_blocked: bool = (
					parent_circuit != null
					and _is_point_inside_course_deck(deck_center, parent_circuit, 1.8)
				)
				var top_y: float = deck_center.y - FLOOR_THICKNESS - 0.28
				if not pier_blocked and top_y >= 0.35:
					var total_h: float = top_y + SEABED_DEPTH
					var col_pos := Vector3(deck_center.x, top_y - total_h * 0.5, deck_center.z)
					result.pier_transforms.append(Transform3D(Basis.from_scale(Vector3(1.0, total_h, 1.0)), col_pos))
					result.pier_colors.append(Color("#4E739E"))
					result.foam_transforms.append(Transform3D(Basis.IDENTITY, Vector3(deck_center.x, 0.06, deck_center.z)))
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
	acc.add_cylinder(0.25, 0.37, 1.0, 8, Color.WHITE, Transform3D.IDENTITY, false)
	# Subtle dark collar right beneath the deck so piers anchor visually instead of flaring through lanes.
	acc.add_cylinder(0.36, 0.32, 0.045, 8, Color(0.24, 0.34, 0.46), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.478, 0.0)), true)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_foam_ring_mesh() -> ArrayMesh:
	var acc := _MeshAccum.new()
	acc.add_ring(0.45, 0.96, 16, Color.WHITE)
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
	var slate := Color("#475569")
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
		var should_draw_finale_arch: bool = true
		if course.is_closed_loop:
			if course.finale_spur != null and not course.finale_spur.samples.is_empty():
				arch_course = course.finale_spur
			else:
				should_draw_finale_arch = false
		var arch_hw: float = hw
		if should_draw_finale_arch:
			var arch_inset: float = clampf(arch_course.finale_arch_inset, 0.4, maxf(0.4, arch_course.total_length - 2.0))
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
			var buoy_y: float = sz.water_level
			for side in [-1.0, 1.0]:
				var bx: float = sz.center.x + side_x * side * buoy_span + sz.entry_forward.x * 1.5
				var bz: float = sz.center.z + side_z * side * buoy_span + sz.entry_forward.z * 1.5
				buoy_xforms.append(Transform3D(Basis.IDENTITY, Vector3(bx, buoy_y, bz)))
				buoy_foam_xforms.append(Transform3D(Basis.from_scale(Vector3(1.65, 1.0, 1.65)), Vector3(bx, buoy_y + 0.06, bz)))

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
	var start_neg: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_base: float = rg.left_top_y if is_left else rg.right_top_y
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_lo), -rg.flat_right, Vector2(u_coord, 0.0), col)
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_hi), -rg.flat_right, Vector2(u_coord, 1.0), col)
	_stitch_quad_strip(acc, start_neg, n, 2)

	var start_pos: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_base: float = rg.left_top_y if is_left else rg.right_top_y
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_hi), rg.flat_right, Vector2(u_coord, 1.0), col)
		acc.push_vertex(base_p + rg.flat_up * (y_base + h_lo), rg.flat_right, Vector2(u_coord, 0.0), col)
	_stitch_quad_strip(acc, start_pos, n, 2)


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
	# Emit both -flat_right and +flat_right CW-wound faces matching _append_single_rail_run so
	# cull_back renders strictly the camera-facing side with zero double-blending or driver quirks.
	var start_neg: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_bot: float = (rg.left_top_y if is_left else rg.right_top_y) - 0.02
		var y_top: float = (rg.left_top_y if is_left else rg.right_top_y) + SAFETY_FENCE_HEIGHT
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * y_bot, -rg.flat_right, Vector2(u_coord, 0.0), Color.WHITE)
		acc.push_vertex(base_p + rg.flat_up * y_top, -rg.flat_right, Vector2(u_coord, 1.0), Color.WHITE)
	_stitch_quad_strip(acc, start_neg, n, 2)

	var start_pos: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_bot: float = (rg.left_top_y if is_left else rg.right_top_y) - 0.02
		var y_top: float = (rg.left_top_y if is_left else rg.right_top_y) + SAFETY_FENCE_HEIGHT
		var u_coord: float = smp.s * 0.35
		var base_p := smp.pos + rg.flat_right * x_pos
		acc.push_vertex(base_p + rg.flat_up * y_top, rg.flat_right, Vector2(u_coord, 1.0), Color.WHITE)
		acc.push_vertex(base_p + rg.flat_up * y_bot, rg.flat_right, Vector2(u_coord, 0.0), Color.WHITE)
	_stitch_quad_strip(acc, start_pos, n, 2)


static func _append_single_fence_post(
	out_xforms: Array[Transform3D],
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	is_left: bool
) -> void:
	var b := Basis(-rg.flat_right, rg.flat_up, smp.tangent).orthonormalized()
	var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
	var y_top: float = rg.left_top_y if is_left else rg.right_top_y
	out_xforms.append(Transform3D(b, smp.pos + rg.flat_right * x_pos + rg.flat_up * y_top))


static func _append_fence_posts_at_sample(
	out_xforms: Array[Transform3D],
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry
) -> void:
	_append_single_fence_post(out_xforms, smp, rg, true)
	_append_single_fence_post(out_xforms, smp, rg, false)


static func _is_point_inside_course_deck(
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


static func _is_point_inside_circuit_deck(
	pt: Vector3,
	parent_circuit: SimTypes.TrackCourseData
) -> bool:
	return _is_point_inside_course_deck(pt, parent_circuit, WALL_THICKNESS + 0.06)


static func _append_fence_side_masked(
	acc: _MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	rg_pool: Array[TrackGeometry.TrackRailGeometry],
	is_left: bool,
	opaque_bars_only: bool,
	wall_h: float,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData,
	out_post_xforms: Array[Transform3D]
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	var has_broken: bool = (
		course != null
		and not course.hazards.is_empty()
		and TrackHazards.has_broken_side_in_range(course.hazards, run_samples[0].s, run_samples[n - 1].s)
	)
	if parent_circuit == null and cutout_spur == null and not has_broken:
		if opaque_bars_only:
			_append_opaque_fence_bars(acc, run_samples, rg_pool, is_left)
		else:
			_append_fence_ribbon_strip(acc, run_samples, rg_pool, is_left)
		return

	var seg_samples: Array[SimTypes.TrackSampleData] = []
	var seg_rgs: Array[TrackGeometry.TrackRailGeometry] = []
	var prev_masked: bool = false
	for i in range(n):
		var smp := run_samples[i]
		var rg := rg_pool[i]
		var x_pos: float = (rg.left_wall_x - WALL_THICKNESS * 0.5) if is_left else (rg.right_wall_x + WALL_THICKNESS * 0.5)
		var y_base: float = rg.left_top_y if is_left else rg.right_top_y
		var world_p := smp.pos + rg.flat_right * x_pos + rg.flat_up * y_base
		var broken_here: bool = has_broken and TrackHazards.is_side_broken_at(course.hazards, smp.s, is_left)
		var circuit_masked: bool = (
			(parent_circuit != null or cutout_spur != null)
			and _should_mask_side_point(world_p, is_left, course, parent_circuit, cutout_spur)
		)
		var masked: bool = broken_here or circuit_masked
		if not masked:
			if i > 0 and prev_masked:
				var bnd: Dictionary = _resolve_fence_boundary_entry(
					run_samples[i - 1], smp, true, is_left, wall_h, course, parent_circuit, cutout_spur, has_broken
				)
				if not bnd.is_empty():
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					if has_broken and TrackHazards.is_side_broken_at(course.hazards, run_samples[i - 1].s, is_left):
						_append_single_fence_post(out_post_xforms, bnd["smp"], bnd["rg"], is_left)
			seg_samples.append(smp)
			seg_rgs.append(rg)
		else:
			if i > 0 and not prev_masked and not seg_samples.is_empty():
				var bnd: Dictionary = _resolve_fence_boundary_entry(
					run_samples[i - 1], smp, false, is_left, wall_h, course, parent_circuit, cutout_spur, has_broken
				)
				if not bnd.is_empty():
					seg_samples.append(bnd["smp"])
					seg_rgs.append(bnd["rg"])
					if broken_here:
						_append_single_fence_post(out_post_xforms, bnd["smp"], bnd["rg"], is_left)
				if seg_samples.size() >= 2:
					if opaque_bars_only:
						_append_opaque_fence_bars(acc, seg_samples, seg_rgs, is_left)
					else:
						_append_fence_ribbon_strip(acc, seg_samples, seg_rgs, is_left)
			seg_samples.clear()
			seg_rgs.clear()
		prev_masked = masked
	if seg_samples.size() >= 2:
		if opaque_bars_only:
			_append_opaque_fence_bars(acc, seg_samples, seg_rgs, is_left)
		else:
			_append_fence_ribbon_strip(acc, seg_samples, seg_rgs, is_left)


static func _resolve_fence_boundary_entry(
	smp_prev: SimTypes.TrackSampleData,
	smp_cur: SimTypes.TrackSampleData,
	prev_masked: bool,
	is_left: bool,
	wall_h: float,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData,
	has_broken: bool
) -> Dictionary:
	if has_broken:
		var edge_s: float = TrackHazards.find_broken_edge_s(course.hazards, smp_prev.s, smp_cur.s, is_left)
		if edge_s >= 0.0:
			var ds: float = smp_cur.s - smp_prev.s
			var t: float = clampf((edge_s - smp_prev.s) / ds, 0.0, 1.0) if ds > 1e-4 else 0.5
			return _lerp_sample_and_rg(smp_prev, smp_cur, t, wall_h)
	if parent_circuit != null or cutout_spur != null:
		return _find_side_boundary_entry(
			smp_prev, smp_cur, prev_masked, is_left, wall_h, true, course, parent_circuit, cutout_spur
		)
	return {}


static func _append_fence_posts_at_sample_masked(
	out_xforms: Array[Transform3D],
	smp: SimTypes.TrackSampleData,
	rg: TrackGeometry.TrackRailGeometry,
	course: SimTypes.TrackCourseData,
	parent_circuit: SimTypes.TrackCourseData,
	cutout_spur: SimTypes.TrackCourseData
) -> void:
	var has_broken: bool = course != null and not course.hazards.is_empty()
	if parent_circuit == null and cutout_spur == null and not has_broken:
		_append_fence_posts_at_sample(out_xforms, smp, rg)
		return
	var b := Basis(-rg.flat_right, rg.flat_up, smp.tangent).orthonormalized()
	var left_x: float = rg.left_wall_x - WALL_THICKNESS * 0.5
	var right_x: float = rg.right_wall_x + WALL_THICKNESS * 0.5
	var left_p := smp.pos + rg.flat_right * left_x + rg.flat_up * rg.left_top_y
	var right_p := smp.pos + rg.flat_right * right_x + rg.flat_up * rg.right_top_y
	var left_broken: bool = has_broken and TrackHazards.is_side_broken_at(course.hazards, smp.s, true)
	var right_broken: bool = has_broken and TrackHazards.is_side_broken_at(course.hazards, smp.s, false)
	if not left_broken and not _should_mask_side_point(left_p, true, course, parent_circuit, cutout_spur):
		out_xforms.append(Transform3D(b, left_p))
	if not right_broken and not _should_mask_side_point(right_p, false, course, parent_circuit, cutout_spur):
		out_xforms.append(Transform3D(b, right_p))


static func build_safety_barrier_chunk(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	materials: TrackMaterials,
	rail_height: float = 0.87,
	opaque_bars_only: bool = false,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	cutout_spur: SimTypes.TrackCourseData = null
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
		_append_fence_side_masked(acc, run_samples, rg_pool, true, opaque_bars_only, wall_h, course, parent_circuit, cutout_spur, result.post_transforms)
		_append_fence_side_masked(acc, run_samples, rg_pool, false, opaque_bars_only, wall_h, course, parent_circuit, cutout_spur, result.post_transforms)

		var s_first: float = run_samples[0].s
		var s_last: float = run_samples[n - 1].s
		if cap_start:
			_append_fence_posts_at_sample_masked(result.post_transforms, run_samples[0], rg_pool[0], course, parent_circuit, cutout_spur)

		var next_post_s: float = maxf(3.0, ceil((s_first - 1e-4) / PYLON_SPACING_M) * PYLON_SPACING_M)
		for i in range(n):
			var smp := run_samples[i]
			if smp.s + 1e-4 < next_post_s:
				continue
			while next_post_s <= smp.s + 1e-4:
				next_post_s += PYLON_SPACING_M
			if cap_start and smp.s - s_first < 1.2:
				continue
			if cap_end and s_last - smp.s < 1.2:
				continue
			_append_fence_posts_at_sample_masked(result.post_transforms, smp, rg_pool[i], course, parent_circuit, cutout_spur)

		if cap_end:
			_append_fence_posts_at_sample_masked(result.post_transforms, run_samples[n - 1], rg_pool[n - 1], course, parent_circuit, cutout_spur)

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
