class_name EmergencyParts extends RefCounted
## Emergency vehicle chassis builders (police-cruiser, fire-truck, ambulance, monster-truck),
## shared outward-wound CW geometry primitives with UV2 material tags, and a 1-draw-call
## GPU-strobed emergency lightbar rig (car_lightbar.gdshader, zero OmniLight3Ds).

const LIGHTBAR_ANCHORS: Dictionary = {
	"twin-mill": Vector3(0.0, 0.545, -0.22),
	"apex-proto": Vector3(0.0, 0.535, -0.06),
	"baja-gt": Vector3(0.0, 0.575, -0.04),
	"viviva-auto": Vector3(0.0, 0.548, -0.09),
	"police-cruiser": Vector3(0.0, 0.555, -0.04),
	"fire-truck": Vector3(0.0, 0.675, 0.36),
	"ambulance": Vector3(0.0, 0.635, 0.18),
	"monster-truck": Vector3(0.0, 0.725, 0.04),
	"santa-camper": Vector3(0.0, 0.65, -0.06),
	"apollo-gt": Vector3(0.0, 0.356, -0.04),
	"phoenix-71": Vector3(0.0, 0.446, -0.06),
	"saba-v12": Vector3(0.0, 0.444, -0.06),
	"phoenix-police": Vector3(0.0, 0.446, -0.06),
	"saba-police": Vector3(0.0, 0.444, -0.06),
	"apollo-police": Vector3(0.0, 0.356, -0.04),
	"gallo-99": Vector3(0.0, 0.457, -0.06),
	"gallo-police": Vector3(0.0, 0.457, -0.06),
	"challenger-srt": Vector3(0.0, 0.424, -0.06),
}

const LIGHTBAR_SPECS: Dictionary = {
	"police-rb": {"left": Color("#FF1E38"), "right": Color("#1D7BFF"), "double_pulse": false},
	"fire-red": {"left": Color("#FF2424"), "right": Color("#FFF5E6"), "double_pulse": false},
	"ambulance-rbw": {"left": Color("#FF1E38"), "right": Color("#93C5FD"), "double_pulse": false},
	"amber-hazard": {"left": Color("#FFAA00"), "right": Color("#FFC83D"), "double_pulse": true},
}

const HEADLIGHT_OFFSETS: Dictionary = {
	"twin-mill": [Vector3(0.20, 0.20, 0.66), Vector3(-0.20, 0.20, 0.66)],
	"apex-proto": [Vector3(0.20, 0.182, 0.666), Vector3(-0.20, 0.182, 0.666)],
	"baja-gt": [Vector3(0.20, 0.20, 0.66), Vector3(-0.20, 0.20, 0.66)],
	"viviva-auto": [Vector3(0.205, 0.222, 0.674), Vector3(-0.205, 0.222, 0.674)],
	"police-cruiser": [Vector3(0.22, 0.23, 0.68), Vector3(-0.22, 0.23, 0.68)],
	"fire-truck": [Vector3(0.24, 0.26, 0.675), Vector3(-0.24, 0.26, 0.675)],
	"ambulance": [Vector3(0.21, 0.26, 0.675), Vector3(-0.21, 0.26, 0.675)],
	"monster-truck": [Vector3(0.22, 0.42, 0.67), Vector3(-0.22, 0.42, 0.67)],
	"santa-camper": [Vector3(0.215, 0.288, 0.684), Vector3(-0.215, 0.288, 0.684)],
	"apollo-gt": [Vector3(0.22, 0.21, 0.62), Vector3(-0.22, 0.21, 0.62)],
	"phoenix-71": [Vector3(0.22, 0.23, 0.66), Vector3(-0.22, 0.23, 0.66)],
	"saba-v12": [Vector3(0.22, 0.22, 0.66), Vector3(-0.22, 0.22, 0.66)],
	"phoenix-police": [Vector3(0.22, 0.23, 0.66), Vector3(-0.22, 0.23, 0.66)],
	"saba-police": [Vector3(0.22, 0.22, 0.66), Vector3(-0.22, 0.22, 0.66)],
	"apollo-police": [Vector3(0.22, 0.21, 0.62), Vector3(-0.22, 0.21, 0.62)],
	"gallo-99": [Vector3(0.22, 0.23, 0.66), Vector3(-0.22, 0.23, 0.66)],
	"gallo-police": [Vector3(0.22, 0.23, 0.66), Vector3(-0.22, 0.23, 0.66)],
	"challenger-srt": [Vector3(0.21, 0.22, 0.63), Vector3(-0.21, 0.22, 0.63)],
}

const COL_DARK_TRIM: Color = Color(0.07, 0.08, 0.11, 1.0)
const COL_CHROME: Color = Color(0.88, 0.91, 0.95, 1.0)
const COL_GLASS: Color = Color(0.07, 0.16, 0.30, 1.0)


class PartAccum extends RefCounted:
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	var indices: PackedInt32Array = PackedInt32Array()

	func is_empty() -> bool:
		return verts.is_empty() or indices.is_empty()

	func push_vertex(v: Vector3, n: Vector3, uv: Vector2, col: Color, uv2: Vector2 = Vector2.ZERO) -> int:
		var idx: int = verts.size()
		verts.append(v)
		normals.append(n)
		uvs.append(uv)
		uv2s.append(uv2)
		colors.append(col)
		return idx

	func push_tri_oriented(i0: int, i1: int, i2: int, expected_normal: Vector3) -> void:
		var p0: Vector3 = verts[i0]
		var p1: Vector3 = verts[i1]
		var p2: Vector3 = verts[i2]
		var face_n: Vector3 = (p2 - p0).cross(p1 - p0)
		if face_n.dot(expected_normal) >= 0.0:
			indices.append(i0)
			indices.append(i1)
			indices.append(i2)
		else:
			indices.append(i0)
			indices.append(i2)
			indices.append(i1)

	func add_box(
		center: Vector3,
		size: Vector3,
		col: Color,
		xform: Transform3D = Transform3D.IDENTITY,
		fixed_uv: Vector2 = Vector2(-1.0, -1.0),
		uv2_val: Vector2 = Vector2.ZERO
	) -> void:
		var hx: float = size.x * 0.5
		var hy: float = size.y * 0.5
		var hz: float = size.z * 0.5
		_add_face(center + Vector3(0.0, 0.0, hz), Vector3(hx, 0.0, 0.0), Vector3(0.0, hy, 0.0), Vector3.BACK, col, xform, fixed_uv, uv2_val)
		_add_face(center + Vector3(0.0, 0.0, -hz), Vector3(-hx, 0.0, 0.0), Vector3(0.0, hy, 0.0), Vector3.FORWARD, col, xform, fixed_uv, uv2_val)
		_add_face(center + Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, -hz), Vector3(0.0, hy, 0.0), Vector3.RIGHT, col, xform, fixed_uv, uv2_val)
		_add_face(center + Vector3(-hx, 0.0, 0.0), Vector3(0.0, 0.0, hz), Vector3(0.0, hy, 0.0), Vector3.LEFT, col, xform, fixed_uv, uv2_val)
		_add_face(center + Vector3(0.0, hy, 0.0), Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, -hz), Vector3.UP, col, xform, fixed_uv, uv2_val)
		_add_face(center + Vector3(0.0, -hy, 0.0), Vector3(hx, 0.0, 0.0), Vector3(0.0, 0.0, hz), Vector3.DOWN, col, xform, fixed_uv, uv2_val)

	func _add_face(
		face_center: Vector3,
		u_vec: Vector3,
		v_vec: Vector3,
		normal_local: Vector3,
		col: Color,
		xform: Transform3D,
		fixed_uv: Vector2,
		uv2_val: Vector2
	) -> void:
		var wn: Vector3 = (xform.basis * normal_local).normalized()
		var use_fixed: bool = fixed_uv.x >= 0.0
		var uv0: Vector2 = fixed_uv if use_fixed else Vector2(0.0, 1.0)
		var uv1: Vector2 = fixed_uv if use_fixed else Vector2(0.0, 0.0)
		var uv2: Vector2 = fixed_uv if use_fixed else Vector2(1.0, 0.0)
		var uv3: Vector2 = fixed_uv if use_fixed else Vector2(1.0, 1.0)
		var i0: int = push_vertex(xform * (face_center - u_vec - v_vec), wn, uv0, col, uv2_val)
		var i1: int = push_vertex(xform * (face_center - u_vec + v_vec), wn, uv1, col, uv2_val)
		var i2: int = push_vertex(xform * (face_center + u_vec + v_vec), wn, uv2, col, uv2_val)
		var i3: int = push_vertex(xform * (face_center + u_vec - v_vec), wn, uv3, col, uv2_val)
		indices.append(i0)
		indices.append(i1)
		indices.append(i2)
		indices.append(i0)
		indices.append(i2)
		indices.append(i3)

	func add_cylinder(
		r_top: float,
		r_bot: float,
		height: float,
		segs: int,
		col: Color,
		xform: Transform3D = Transform3D.IDENTITY,
		fixed_uv: Vector2 = Vector2(-1.0, -1.0),
		uv2_val: Vector2 = Vector2.ZERO
	) -> void:
		var hy: float = height * 0.5
		var slope_y: float = (r_bot - r_top) / maxf(1e-4, height)
		var side_start: int = verts.size()
		var use_fixed: bool = fixed_uv.x >= 0.0

		for i in range(segs + 1):
			var u: float = float(i) / float(segs)
			var ang: float = u * TAU
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			var wn: Vector3 = (xform.basis * Vector3(ca, slope_y, sa).normalized()).normalized()
			var uv_b: Vector2 = fixed_uv if use_fixed else Vector2(u, 1.0)
			var uv_t: Vector2 = fixed_uv if use_fixed else Vector2(u, 0.0)
			push_vertex(xform * Vector3(ca * r_bot, -hy, sa * r_bot), wn, uv_b, col, uv2_val)
			push_vertex(xform * Vector3(ca * r_top, hy, sa * r_top), wn, uv_t, col, uv2_val)

		for i in range(segs):
			var b: int = side_start + i * 2
			indices.append(b)
			indices.append(b + 2)
			indices.append(b + 3)
			indices.append(b)
			indices.append(b + 3)
			indices.append(b + 1)

		var uv_c: Vector2 = fixed_uv if use_fixed else Vector2(0.5, 0.5)
		if r_top > 1e-4:
			var top_n: Vector3 = (xform.basis * Vector3.UP).normalized()
			var c_top: int = push_vertex(xform * Vector3(0.0, hy, 0.0), top_n, uv_c, col, uv2_val)
			var ring_top: int = verts.size()
			for i in range(segs + 1):
				var ang: float = (float(i) / float(segs)) * TAU
				push_vertex(xform * Vector3(cos(ang) * r_top, hy, sin(ang) * r_top), top_n, uv_c, col, uv2_val)
			for i in range(segs):
				indices.append(c_top)
				indices.append(ring_top + i)
				indices.append(ring_top + i + 1)

		if r_bot > 1e-4:
			var bot_n: Vector3 = (xform.basis * Vector3.DOWN).normalized()
			var c_bot: int = push_vertex(xform * Vector3(0.0, -hy, 0.0), bot_n, uv_c, col, uv2_val)
			var ring_bot: int = verts.size()
			for i in range(segs + 1):
				var ang: float = (float(i) / float(segs)) * TAU
				push_vertex(xform * Vector3(cos(ang) * r_bot, -hy, sin(ang) * r_bot), bot_n, uv_c, col, uv2_val)
			for i in range(segs):
				indices.append(c_bot)
				indices.append(ring_bot + i + 1)
				indices.append(ring_bot + i)

	func add_extruded_zy_profile(
		pts_zy: PackedVector2Array,
		width: float,
		bevel: float,
		col: Color,
		offset: Vector3 = Vector3.ZERO
	) -> void:
		var count: int = pts_zy.size()
		if count < 3:
			return

		var tris: PackedInt32Array = Geometry2D.triangulate_polygon(pts_zy)
		if tris.is_empty():
			return

		var centroid := Vector2.ZERO
		var signed_area: float = 0.0
		for i in range(count):
			var p0: Vector2 = pts_zy[i]
			var p1: Vector2 = pts_zy[(i + 1) % count]
			centroid += p0
			signed_area += p0.x * p1.y - p1.x * p0.y
		centroid /= float(count)
		var ccw_sign: float = 1.0 if signed_area >= 0.0 else -1.0

		var half_w: float = width * 0.5
		var bev: float = clampf(bevel, 0.0, half_w * 0.45)
		var inner_x: float = half_w - bev

		var inset_pts := PackedVector2Array()
		inset_pts.resize(count)
		for i in range(count):
			var p: Vector2 = pts_zy[i]
			if bev > 1e-4:
				var d: Vector2 = (centroid - p)
				var len_d: float = d.length()
				inset_pts[i] = p + (d / len_d) * minf(bev * 0.75, len_d * 0.25) if len_d > 1e-4 else p
			else:
				inset_pts[i] = p

		# Left cap (+X) and Right cap (-X).
		var left_cap_start: int = verts.size()
		for i in range(count):
			var p: Vector2 = inset_pts[i]
			push_vertex(offset + Vector3(half_w, p.y, p.x), Vector3.RIGHT, Vector2(0.5, 0.5), col)
		var right_cap_start: int = verts.size()
		for i in range(count):
			var p: Vector2 = inset_pts[i]
			push_vertex(offset + Vector3(-half_w, p.y, p.x), Vector3.LEFT, Vector2(0.5, 0.5), col)

		var tri_count: int = tris.size()
		var t_idx: int = 0
		while t_idx + 2 < tri_count:
			var a: int = tris[t_idx]
			var b: int = tris[t_idx + 1]
			var c: int = tris[t_idx + 2]
			push_tri_oriented(left_cap_start + a, left_cap_start + b, left_cap_start + c, Vector3.RIGHT)
			push_tri_oriented(right_cap_start + a, right_cap_start + b, right_cap_start + c, Vector3.LEFT)
			t_idx += 3

		# Perimeter strips (left bevel, main waist, right bevel).
		for i in range(count):
			var next_i: int = (i + 1) % count
			var p0: Vector2 = pts_zy[i]
			var p1: Vector2 = pts_zy[next_i]
			var edge := p1 - p0
			if edge.length_squared() < 1e-8:
				continue
			# Outward 2D normal in (z, y) when polygon is CCW: (edge.y, -edge.x).
			var n2: Vector2 = Vector2(edge.y, -edge.x).normalized() * ccw_sign
			var n_waist := Vector3(0.0, n2.y, n2.x)

			var v0: int = push_vertex(offset + Vector3(inner_x, p0.y, p0.x), n_waist, Vector2(0.0, 0.0), col)
			var v1: int = push_vertex(offset + Vector3(inner_x, p1.y, p1.x), n_waist, Vector2(1.0, 0.0), col)
			var v2: int = push_vertex(offset + Vector3(-inner_x, p1.y, p1.x), n_waist, Vector2(1.0, 1.0), col)
			var v3: int = push_vertex(offset + Vector3(-inner_x, p0.y, p0.x), n_waist, Vector2(0.0, 1.0), col)
			push_tri_oriented(v0, v1, v2, n_waist)
			push_tri_oriented(v0, v2, v3, n_waist)

			if bev > 1e-4:
				var q0: Vector2 = inset_pts[i]
				var q1: Vector2 = inset_pts[next_i]
				var n_bl := Vector3(0.45, n2.y * 0.89, n2.x * 0.89).normalized()
				var bl0: int = push_vertex(offset + Vector3(half_w, q0.y, q0.x), n_bl, Vector2(0.0, 0.0), col)
				var bl1: int = push_vertex(offset + Vector3(half_w, q1.y, q1.x), n_bl, Vector2(1.0, 0.0), col)
				var bl2: int = push_vertex(offset + Vector3(inner_x, p1.y, p1.x), n_bl, Vector2(1.0, 1.0), col)
				var bl3: int = push_vertex(offset + Vector3(inner_x, p0.y, p0.x), n_bl, Vector2(0.0, 1.0), col)
				push_tri_oriented(bl0, bl1, bl2, n_bl)
				push_tri_oriented(bl0, bl2, bl3, n_bl)

				var n_br := Vector3(-0.45, n2.y * 0.89, n2.x * 0.89).normalized()
				var br0: int = push_vertex(offset + Vector3(-inner_x, p0.y, p0.x), n_br, Vector2(0.0, 0.0), col)
				var br1: int = push_vertex(offset + Vector3(-inner_x, p1.y, p1.x), n_br, Vector2(1.0, 0.0), col)
				var br2: int = push_vertex(offset + Vector3(-half_w, q1.y, q1.x), n_br, Vector2(1.0, 1.0), col)
				var br3: int = push_vertex(offset + Vector3(-half_w, q0.y, q0.x), n_br, Vector2(0.0, 1.0), col)
				push_tri_oriented(br0, br1, br2, n_br)
				push_tri_oriented(br0, br2, br3, n_br)

	func apply_top_down_car_uvs(start_idx: int = 0, end_idx: int = -1) -> void:
		var limit: int = verts.size() if end_idx < 0 else mini(verts.size(), end_idx)
		for i in range(start_idx, limit):
			var v: Vector3 = verts[i]
			var n: Vector3 = normals[i]
			var v_uv: float = clampf((0.70 - v.z) / 1.40, 0.0, 1.0)
			var u: float
			if absf(n.x) > 0.72:
				# Unwrap vertical side doors across the outer U band [0.02..0.16] / [0.84..0.98]
				# so side emblems (police badges, ambulance crosses) render unstretched.
				var y_frac: float = clampf((v.y - 0.13) / 0.50, 0.0, 1.0)
				u = lerpf(0.02, 0.16, y_frac) if v.x < 0.0 else lerpf(0.98, 0.84, y_frac)
			else:
				u = clampf((v.x + 0.36) / 0.72, 0.02, 0.98)
			uvs[i] = Vector2(u, v_uv)

	func tag_uv2_and_whiten(uv2_val: Vector2) -> void:
		var count: int = verts.size()
		if uv2s.size() != count:
			uv2s.resize(count)
		for i in range(count):
			uv2s[i] = uv2_val
			colors[i] = Color.WHITE

	func tag_hardware_uv2_and_whiten(is_sunroof: bool = false) -> void:
		var count: int = verts.size()
		if uv2s.size() != count:
			uv2s.resize(count)
		var sunroof_flag: float = 1.0 if is_sunroof else 0.0
		for i in range(count):
			var c: Color = colors[i]
			var mat_id: float = CarMaterials.MAT_DARK_TRIM
			if c.r > 0.5:
				mat_id = CarMaterials.MAT_CHROME
			elif c.b > 0.20:
				mat_id = CarMaterials.MAT_GLASS
			uv2s[i] = Vector2(mat_id, sunroof_flag)
			colors[i] = Color.WHITE

	func commit_to_mesh(mesh: ArrayMesh, mat: Material) -> int:
		if is_empty():
			return -1
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		if uv2s.size() == verts.size():
			arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var surf_idx: int = mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mat != null:
			mesh.surface_set_material(surf_idx, mat)
		return surf_idx


class ChassisBuckets extends RefCounted:
	var paint: PartAccum = PartAccum.new()
	var accent: PartAccum = PartAccum.new()
	var hardware: PartAccum = PartAccum.new()
	var sunroof: PartAccum = PartAccum.new()


class LightbarRig extends Node3D:
	## Collapsed 1-draw-call emergency lightbar rig powered by car_lightbar.gdshader,
	## plus an optional batched ground-bounce siren wash via car_siren_glow.gdshader.
	var _lightbars_mm: MultiMeshInstance3D = null
	var _siren_glow_mm: MultiMeshInstance3D = null
	var _shader_mat: ShaderMaterial = null
	var _siren_glow_mat: ShaderMaterial = null
	var _lightbar_racer_indices: PackedInt32Array = PackedInt32Array()
	var _glow_racer_indices: PackedInt32Array = PackedInt32Array()
	var _all_anchors: Array[Vector3] = []
	var _last_lighting_mode: String = ""
	var _last_lights_enabled: int = -1

	var _scratch_xf: Transform3D = Transform3D.IDENTITY
	var _hidden_xf: Transform3D = Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -500.0, 0.0))

	func get_shader_material() -> ShaderMaterial:
		return _shader_mat

	func get_multimesh_instance() -> MultiMeshInstance3D:
		return _lightbars_mm

	func get_siren_glow_instance() -> MultiMeshInstance3D:
		return _siren_glow_mm

	func setup(racers: Array, shared_shader_mat: ShaderMaterial = null) -> void:
		teardown()
		_shader_mat = shared_shader_mat

		var lb_specs: Array[Dictionary] = []
		var lb_phases: PackedFloat32Array = PackedFloat32Array()
		var glow_specs: Array[Dictionary] = []
		var glow_phases: PackedFloat32Array = PackedFloat32Array()
		for i in range(racers.size()):
			var r := racers[i] as SimTypes.RacerStateData
			if r == null or r.customization == null:
				continue
			var lb: String = r.customization.lightbar
			if not LIGHTBAR_SPECS.has(lb):
				continue
			var spec: Dictionary = LIGHTBAR_SPECS[lb] as Dictionary
			var phase_norm: float = EmergencyParts.compute_strobe_phase_norm(i)
			_glow_racer_indices.append(i)
			glow_specs.append(spec)
			glow_phases.append(phase_norm)
			if not CarChassisCatalog.has_integrated_strobes(r.customization.chassis):
				_lightbar_racer_indices.append(i)
				_all_anchors.append(EmergencyParts.get_lightbar_anchor(r.customization.chassis))
				lb_specs.append(spec)
				lb_phases.append(phase_norm)

		var glow_count: int = _glow_racer_indices.size()
		if glow_count == 0:
			return

		if _shader_mat == null:
			_shader_mat = ShaderMaterial.new()
			_shader_mat.shader = CarMaterials.CAR_LIGHTBAR_SHADER
		_siren_glow_mat = CarMaterials.create_siren_glow_material()

		var lb_count: int = _lightbar_racer_indices.size()
		if lb_count > 0:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = EmergencyParts._get_shared_lightbar_mesh()
			mm.instance_count = lb_count
			for k in range(lb_count):
				var spec: Dictionary = lb_specs[k]
				var left_lin: Color = (spec["left"] as Color).srgb_to_linear()
				var right_lin: Color = (spec["right"] as Color).srgb_to_linear()
				var dbl: float = 1.0 if bool(spec.get("double_pulse", false)) else 0.0
				mm.set_instance_transform(k, _hidden_xf)
				mm.set_instance_color(k, Color(left_lin.r, left_lin.g, left_lin.b, lb_phases[k]))
				mm.set_instance_custom_data(k, Color(right_lin.r, right_lin.g, right_lin.b, dbl))
			_lightbars_mm = MultiMeshInstance3D.new()
			_lightbars_mm.name = "PackLightbars"
			_lightbars_mm.multimesh = mm
			_lightbars_mm.material_override = _shader_mat
			_lightbars_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_lightbars_mm.custom_aabb = AABB(Vector3(-8000.0, -500.0, -8000.0), Vector3(16000.0, 2000.0, 16000.0))
			add_child(_lightbars_mm)

		var g_mm := MultiMesh.new()
		g_mm.transform_format = MultiMesh.TRANSFORM_3D
		g_mm.use_colors = true
		g_mm.use_custom_data = true
		g_mm.mesh = CarChassisCatalog.get_siren_glow_mesh()
		g_mm.instance_count = glow_count
		for k in range(glow_count):
			var spec: Dictionary = glow_specs[k]
			var left_lin: Color = (spec["left"] as Color).srgb_to_linear()
			var right_lin: Color = (spec["right"] as Color).srgb_to_linear()
			var dbl: float = 1.0 if bool(spec.get("double_pulse", false)) else 0.0
			g_mm.set_instance_transform(k, _hidden_xf)
			g_mm.set_instance_color(k, Color(left_lin.r, left_lin.g, left_lin.b, glow_phases[k]))
			g_mm.set_instance_custom_data(k, Color(right_lin.r, right_lin.g, right_lin.b, dbl))

		_siren_glow_mm = MultiMeshInstance3D.new()
		_siren_glow_mm.name = "PackSirenGlow"
		_siren_glow_mm.multimesh = g_mm
		_siren_glow_mm.material_override = _siren_glow_mat
		_siren_glow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_siren_glow_mm.custom_aabb = AABB(Vector3(-8000.0, -500.0, -8000.0), Vector3(16000.0, 2000.0, 16000.0))
		add_child(_siren_glow_mm)
		_last_lighting_mode = ""
		_last_lights_enabled = -1

	func update(
		elapsed: float,
		body_xforms: Array[Transform3D],
		visible_flags: PackedByteArray,
		lighting_mode: String,
		emergency_lights_enabled: bool,
		car_xforms: Array[Transform3D] = [],
		grounded_flags: PackedByteArray = PackedByteArray()
	) -> void:
		if _lightbars_mm == null and _siren_glow_mm == null:
			return

		var glow_int: float = CarMaterials.siren_glow_intensity(lighting_mode)
		if _shader_mat != null:
			_shader_mat.set_shader_parameter("strobe_time", elapsed)
		if _siren_glow_mat != null:
			_siren_glow_mat.set_shader_parameter("strobe_time", elapsed)
		if lighting_mode != _last_lighting_mode:
			_last_lighting_mode = lighting_mode
			var is_dim: bool = lighting_mode == "sunset" or lighting_mode == "night"
			if _shader_mat != null:
				_shader_mat.set_shader_parameter("peak_energy", CarMaterials.lightbar_peak_energy(lighting_mode))
				_shader_mat.set_shader_parameter("dim_energy", 0.25 if is_dim else 0.35)
			if _siren_glow_mat != null:
				_siren_glow_mat.set_shader_parameter("glow_intensity", glow_int)
		var en_state: int = 1 if emergency_lights_enabled else 0
		if en_state != _last_lights_enabled:
			_last_lights_enabled = en_state
			var en_f: float = float(en_state)
			if _shader_mat != null:
				_shader_mat.set_shader_parameter("lights_enabled", en_f)
			if _siren_glow_mat != null:
				_siren_glow_mat.set_shader_parameter("lights_enabled", en_f)

		if _lightbars_mm != null:
			var mm := _lightbars_mm.multimesh
			for k in range(_lightbar_racer_indices.size()):
				var r_idx: int = _lightbar_racer_indices[k]
				if r_idx >= visible_flags.size() or visible_flags[r_idx] == 0:
					mm.set_instance_transform(k, _hidden_xf)
					continue
				var body_xf: Transform3D = body_xforms[r_idx]
				var anc: Vector3 = _all_anchors[k]
				_scratch_xf.basis = body_xf.basis
				_scratch_xf.origin = body_xf * anc
				mm.set_instance_transform(k, _scratch_xf)

		if _siren_glow_mm != null:
			var g_mm: MultiMesh = _siren_glow_mm.multimesh
			var use_car_xf: bool = not car_xforms.is_empty()
			var any_glow: bool = false
			for k in range(_glow_racer_indices.size()):
				var r_idx: int = _glow_racer_indices[k]
				if r_idx >= visible_flags.size() or visible_flags[r_idx] == 0:
					g_mm.set_instance_transform(k, _hidden_xf)
					continue
				var is_grounded: bool = grounded_flags.is_empty() or (r_idx < grounded_flags.size() and grounded_flags[r_idx] == 1)
				if emergency_lights_enabled and is_grounded and glow_int > 0.01:
					g_mm.set_instance_transform(k, car_xforms[r_idx] if (use_car_xf and r_idx < car_xforms.size()) else body_xforms[r_idx])
					any_glow = true
				else:
					g_mm.set_instance_transform(k, _hidden_xf)
			_siren_glow_mm.visible = any_glow

	func teardown() -> void:
		_lightbar_racer_indices.resize(0)
		_glow_racer_indices.resize(0)
		_all_anchors.clear()
		_lightbars_mm = null
		_siren_glow_mm = null
		_siren_glow_mat = null
		_last_lighting_mode = ""
		_last_lights_enabled = -1
		for child in get_children():
			remove_child(child)
			if child.is_inside_tree():
				child.queue_free()
			else:
				child.free()


static func compute_strobe_phase_norm(racer_index: int) -> float:
	return fposmod(float(racer_index) * 0.29, 1.0)


static var _emergency_builders: Dictionary = {}
static var _shared_lightbar_mesh: ArrayMesh = null


static func _get_shared_lightbar_mesh() -> ArrayMesh:
	if _shared_lightbar_mesh == null:
		# Single-surface combined lightbar: UV.x = 0.0 (dark base), 0.5 (left lens), 1.0 (right lens).
		var acc := PartAccum.new()
		acc.add_box(Vector3.ZERO, Vector3(0.42, 0.036, 0.11), Color.WHITE, Transform3D.IDENTITY, Vector2(0.0, 0.0))
		acc.add_box(Vector3(0.105, 0.032, 0.0), Vector3(0.185, 0.058, 0.105), Color.WHITE, Transform3D.IDENTITY, Vector2(0.5, 0.0))
		acc.add_box(Vector3(-0.105, 0.032, 0.0), Vector3(0.185, 0.058, 0.105), Color.WHITE, Transform3D.IDENTITY, Vector2(1.0, 0.0))
		_shared_lightbar_mesh = ArrayMesh.new()
		acc.commit_to_mesh(_shared_lightbar_mesh, null)
	return _shared_lightbar_mesh


static func _ensure_builders() -> void:
	if not _emergency_builders.is_empty():
		return
	_emergency_builders = {
		"police-cruiser": Callable(EmergencyParts, "_build_police_cruiser"),
		"fire-truck": Callable(EmergencyParts, "_build_fire_truck"),
		"ambulance": Callable(EmergencyParts, "_build_ambulance"),
		"monster-truck": Callable(EmergencyParts, "_build_monster_truck"),
	}


static func is_emergency_chassis(chassis_id: String) -> bool:
	_ensure_builders()
	return _emergency_builders.has(chassis_id)


static func get_lightbar_anchor(chassis_id: String) -> Vector3:
	return LIGHTBAR_ANCHORS.get(chassis_id, LIGHTBAR_ANCHORS["police-cruiser"]) as Vector3


static func get_headlight_offsets(chassis_id: String) -> Array:
	return HEADLIGHT_OFFSETS.get(chassis_id, HEADLIGHT_OFFSETS["apex-proto"]) as Array


static func build_emergency_chassis(chassis_id: String, buckets: ChassisBuckets) -> void:
	_ensure_builders()
	var fn: Callable = _emergency_builders.get(chassis_id, _emergency_builders["police-cruiser"])
	var roof_info: Dictionary = fn.call(buckets)
	var roof_y: float = float(roof_info["y"])
	var roof_z: float = float(roof_info["z"])
	buckets.sunroof.add_box(Vector3(0.0, roof_y + 0.010, roof_z), Vector3(0.28, 0.014, 0.22), COL_DARK_TRIM)
	buckets.sunroof.add_box(Vector3(0.0, roof_y + 0.014, roof_z), Vector3(0.22, 0.018, 0.18), COL_GLASS)


static func attach_standalone_lightbar(
	parent: Node3D,
	custom: SimTypes.CarCustomizationData
) -> Dictionary:
	if parent == null or custom == null or not LIGHTBAR_SPECS.has(custom.lightbar):
		return {}
	var spec: Dictionary = LIGHTBAR_SPECS[custom.lightbar]
	var anchor: Vector3 = get_lightbar_anchor(custom.chassis)

	var base_acc := PartAccum.new()
	base_acc.add_box(Vector3(0.0, anchor.y, anchor.z), Vector3(0.42, 0.036, 0.11), COL_DARK_TRIM)
	var base_mesh := ArrayMesh.new()
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color("#181C24")
	base_mat.roughness = 0.55
	base_mat.metallic = 0.35
	base_acc.commit_to_mesh(base_mesh, base_mat)
	var base_inst := MeshInstance3D.new()
	base_inst.mesh = base_mesh
	base_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(base_inst)

	var left_mat := StandardMaterial3D.new()
	left_mat.albedo_color = spec["left"] as Color
	left_mat.emission_enabled = true
	left_mat.emission = spec["left"] as Color
	left_mat.emission_energy_multiplier = 2.0

	var right_mat := StandardMaterial3D.new()
	right_mat.albedo_color = spec["right"] as Color
	right_mat.emission_enabled = true
	right_mat.emission = spec["right"] as Color
	right_mat.emission_energy_multiplier = 2.0

	var lens_acc := PartAccum.new()
	lens_acc.add_box(Vector3.ZERO, Vector3(0.185, 0.058, 0.105), Color.WHITE)
	var lens_mesh := ArrayMesh.new()
	lens_acc.commit_to_mesh(lens_mesh, null)

	var left_inst := MeshInstance3D.new()
	left_inst.mesh = lens_mesh
	left_inst.material_override = left_mat
	left_inst.position = Vector3(0.105, anchor.y + 0.032, anchor.z)
	left_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(left_inst)

	var right_inst := MeshInstance3D.new()
	right_inst.mesh = lens_mesh
	right_inst.material_override = right_mat
	right_inst.position = Vector3(-0.105, anchor.y + 0.032, anchor.z)
	right_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(right_inst)

	return {"left_mat": left_mat, "right_mat": right_mat}


static func _add_underbody(hw: PartAccum, y_offset: float, width: float) -> void:
	# Step underbody, front splitter, and rear diffuser in X and Z so no faces are coplanar.
	hw.add_box(Vector3(0.0, 0.125 + y_offset, 0.0), Vector3(width + 0.02, 0.075, 1.30), COL_CHROME)
	hw.add_box(Vector3(0.0, 0.11 + y_offset, 0.63), Vector3(width + 0.06, 0.04, 0.12), COL_DARK_TRIM)
	hw.add_box(Vector3(0.0, 0.11 + y_offset, -0.64), Vector3(width - 0.04, 0.06, 0.14), COL_DARK_TRIM)
	var ex_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		ex_xf.origin = Vector3(side * 0.15, 0.11 + y_offset, -0.69)
		hw.add_cylinder(0.032, 0.032, 0.12, 8, COL_CHROME, ex_xf)


static func _build_police_cruiser(b: ChassisBuckets) -> Dictionary:
	_add_underbody(b.hardware, 0.0, 0.60)
	var body_pts := PackedVector2Array([
		Vector2(-0.67, 0.13),
		Vector2(0.67, 0.13),
		Vector2(0.70, 0.19),
		Vector2(0.67, 0.27),
		Vector2(0.42, 0.315),
		Vector2(0.14, 0.325),
		Vector2(-0.46, 0.325),
		Vector2(-0.66, 0.305),
		Vector2(-0.68, 0.24),
	])
	b.paint.add_extruded_zy_profile(body_pts, 0.60, 0.025, Color.WHITE)

	var cabin_pts := PackedVector2Array([
		Vector2(0.34, 0.31),
		Vector2(0.18, 0.515),
		Vector2(-0.28, 0.515),
		Vector2(-0.50, 0.315),
	])
	b.hardware.add_extruded_zy_profile(cabin_pts, 0.48, 0.018, COL_GLASS)
	b.paint.add_box(Vector3(0.0, 0.525, -0.05), Vector3(0.51, 0.045, 0.47), Color.WHITE)

	# Flared arches, V-angled interceptor push-bar bullbar, A-pillar spotlights, grille, & mirrors.
	CarChassisCatalog.add_wheel_arch_flares(b.paint, 0.30, false, Color.WHITE)
	b.hardware.add_box(Vector3(0.0, 0.24, 0.695), Vector3(0.32, 0.078, 0.036), COL_DARK_TRIM)
	b.hardware.add_box(Vector3(0.0, 0.26, 0.728), Vector3(0.42, 0.034, 0.056), COL_DARK_TRIM)
	b.hardware.add_box(Vector3(0.0, 0.16, 0.728), Vector3(0.42, 0.034, 0.056), COL_DARK_TRIM)
	b.hardware.add_box(Vector3(0.0, 0.23, -0.672), Vector3(0.22, 0.048, 0.028), COL_DARK_TRIM)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.17, 0.21, 0.708), Vector3(0.045, 0.175, 0.082), COL_DARK_TRIM)
		# Headlight wrap guards.
		b.hardware.add_box(Vector3(side * 0.255, 0.266, 0.712), Vector3(0.11, 0.018, 0.026), COL_DARK_TRIM)
		# Twin A-pillar chrome searchlight spotlights.
		b.hardware.add_box(Vector3(side * 0.295, 0.375, 0.26), Vector3(0.024, 0.065, 0.024), COL_DARK_TRIM)
		b.hardware.add_cylinder(0.030, 0.026, 0.052, 8, COL_CHROME, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(side * 0.312, 0.405, 0.28)))
		b.paint.add_box(Vector3(side * 0.345, 0.34, 0.18), Vector3(0.055, 0.038, 0.048), Color.WHITE)
		b.hardware.add_box(Vector3(side * 0.335, 0.28, -0.08), Vector3(0.025, 0.018, 0.068), COL_CHROME)

	b.hardware.add_box(Vector3(0.0, 0.555, -0.04), Vector3(0.44, 0.028, 0.12), COL_DARK_TRIM)
	b.accent.add_box(Vector3(0.0, 0.348, -0.585), Vector3(0.57, 0.024, 0.095), Color.WHITE, Transform3D.IDENTITY, CarChassisCatalog.ACCENT_UV)
	return {"y": 0.54, "z": -0.05}


static func _build_fire_truck(b: ChassisBuckets) -> Dictionary:
	_add_underbody(b.hardware, 0.02, 0.64)
	# Forward cab-over engine cab.
	b.paint.add_box(Vector3(0.0, 0.41, 0.42), Vector3(0.64, 0.46, 0.48), Color.WHITE)
	b.hardware.add_box(Vector3(0.0, 0.51, 0.65), Vector3(0.58, 0.19, 0.04), COL_GLASS)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.315, 0.51, 0.45), Vector3(0.03, 0.17, 0.32), COL_GLASS)
		b.hardware.add_box(Vector3(side * 0.33, 0.33, -0.05), Vector3(0.025, 0.22, 0.26), COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.33, 0.33, -0.38), Vector3(0.025, 0.22, 0.26), COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.35, 0.49, 0.55), Vector3(0.04, 0.09, 0.04), COL_DARK_TRIM)

	# Chrome grille, bumper with tow hooks, twin roof air horns, hose reels, deck gun & 9-rung ladder.
	b.hardware.add_box(Vector3(0.0, 0.28, 0.672), Vector3(0.46, 0.16, 0.04), COL_CHROME)
	b.hardware.add_box(Vector3(0.0, 0.165, 0.684), Vector3(0.68, 0.088, 0.092), COL_CHROME)
	var horn_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.18, 0.165, 0.735), Vector3(0.04, 0.04, 0.03), COL_DARK_TRIM)
		horn_xf.origin = Vector3(side * 0.20, 0.655, 0.50)
		b.hardware.add_cylinder(0.018, 0.028, 0.14, 8, COL_CHROME, horn_xf)
		# Side-mounted hose reels.
		b.hardware.add_cylinder(0.068, 0.068, 0.046, 10, COL_CHROME, Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(side * 0.342, 0.48, -0.10)))

	# Rear rescue box + roof chrome ladder rails & 9 rungs.
	b.paint.add_box(Vector3(0.0, 0.39, -0.26), Vector3(0.65, 0.42, 0.86), Color.WHITE)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.16, 0.66, -0.18), Vector3(0.04, 0.075, 0.96), COL_CHROME)
	for i in range(9):
		var rz: float = -0.60 + (float(i) / 8.0) * 0.84
		b.hardware.add_box(Vector3(0.0, 0.665, rz), Vector3(0.30, 0.022, 0.024), COL_CHROME)

	# Roof deck-gun water turret.
	b.hardware.add_cylinder(0.048, 0.058, 0.08, 8, COL_CHROME, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.64, 0.14)))
	b.hardware.add_cylinder(0.024, 0.032, 0.16, 8, COL_CHROME, Transform3D(Basis(Vector3.RIGHT, 1.25), Vector3(0.0, 0.69, 0.18)))

	b.accent.add_box(Vector3(0.0, 0.25, -0.26), Vector3(0.66, 0.055, 0.85), Color.WHITE, Transform3D.IDENTITY, CarChassisCatalog.ACCENT_UV)
	b.hardware.add_box(Vector3(0.0, 0.64, -0.58), Vector3(0.22, 0.12, 0.16), COL_CHROME)
	return {"y": 0.64, "z": 0.42}


static func _build_ambulance(b: ChassisBuckets) -> Dictionary:
	_add_underbody(b.hardware, 0.01, 0.62)
	b.paint.add_box(Vector3(0.0, 0.28, 0.44), Vector3(0.60, 0.24, 0.46), Color.WHITE)
	var glass_xf := Transform3D(Basis(Vector3.RIGHT, -0.34), Vector3(0.0, 0.47, 0.36))
	b.hardware.add_box(Vector3.ZERO, Vector3(0.54, 0.21, 0.22), COL_GLASS, glass_xf)
	b.paint.add_box(Vector3(0.0, 0.56, 0.25), Vector3(0.58, 0.06, 0.26), Color.WHITE)

	# Tall boxy EMS patient module + roof AC unit + rear step bumper + slatted grille.
	b.paint.add_box(Vector3(0.0, 0.425, -0.26), Vector3(0.66, 0.49, 0.82), Color.WHITE)
	b.accent.add_box(Vector3(0.0, 0.38, -0.26), Vector3(0.675, 0.085, 0.83), Color.WHITE, Transform3D.IDENTITY, CarChassisCatalog.ACCENT_UV)
	b.accent.add_box(Vector3(0.0, 0.675, -0.26), Vector3(0.44, 0.03, 0.44), Color.WHITE, Transform3D.IDENTITY, CarChassisCatalog.ACCENT_UV)
	b.hardware.add_box(Vector3(0.0, 0.695, -0.46), Vector3(0.28, 0.048, 0.22), COL_CHROME)
	b.hardware.add_box(Vector3(0.0, 0.26, 0.672), Vector3(0.38, 0.11, 0.024), COL_DARK_TRIM)
	for g_idx in range(3):
		b.hardware.add_box(Vector3(0.0, 0.225 + float(g_idx) * 0.034, 0.684), Vector3(0.34, 0.014, 0.014), COL_CHROME)

	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.15, 0.51, -0.665), Vector3(0.22, 0.16, 0.03), COL_GLASS)
		b.hardware.add_box(Vector3(side * 0.335, 0.62, -0.26), Vector3(0.025, 0.05, 0.24), COL_DARK_TRIM)
		b.hardware.add_box(Vector3(side * 0.346, 0.62, -0.26), Vector3(0.014, 0.032, 0.18), COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.34, 0.44, 0.42), Vector3(0.045, 0.08, 0.035), COL_DARK_TRIM)
	b.hardware.add_box(Vector3(0.0, 0.17, 0.674), Vector3(0.62, 0.07, 0.08), COL_CHROME)
	b.hardware.add_box(Vector3(0.0, 0.155, -0.685), Vector3(0.66, 0.055, 0.075), COL_CHROME)
	return {"y": 0.67, "z": -0.24}


static func _build_monster_truck(b: ChassisBuckets) -> Dictionary:
	_add_underbody(b.hardware, 0.11, 0.56)
	b.hardware.add_box(Vector3(0.0, 0.24, 0.0), Vector3(0.44, 0.10, 0.96), COL_DARK_TRIM)

	# Raised muscular pickup body + cab + open bed + solid axles + coil-over shocks + vertical stacks.
	b.paint.add_box(Vector3(0.0, 0.40, 0.0), Vector3(0.64, 0.21, 1.32), Color.WHITE)
	b.hardware.add_box(Vector3(0.0, 0.58, 0.04), Vector3(0.54, 0.19, 0.44), COL_GLASS)
	b.paint.add_box(Vector3(0.0, 0.68, 0.04), Vector3(0.57, 0.055, 0.42), Color.WHITE)
	b.hardware.add_box(Vector3(0.0, 0.505, -0.40), Vector3(0.52, 0.04, 0.42), COL_DARK_TRIM)

	# Solid front/rear axle housings & center differential pumpkins.
	var axle_xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO)
	for az in [-0.40, 0.41]:
		axle_xf.origin = Vector3(0.0, 0.225, az)
		b.hardware.add_cylinder(0.036, 0.036, 0.68, 8, COL_DARK_TRIM, axle_xf)
		b.hardware.add_box(Vector3(0.0, 0.225, az), Vector3(0.14, 0.13, 0.14), COL_DARK_TRIM)

	var bar_xf := Transform3D.IDENTITY
	var slant_xf := Transform3D(Basis(Vector3.RIGHT, 0.55), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		bar_xf.origin = Vector3(side * 0.24, 0.60, -0.24)
		b.hardware.add_cylinder(0.028, 0.028, 0.26, 8, COL_CHROME, bar_xf)
		slant_xf.origin = Vector3(side * 0.24, 0.58, -0.34)
		b.hardware.add_cylinder(0.028, 0.028, 0.26, 8, COL_CHROME, slant_xf)
		b.hardware.add_box(Vector3(side * 0.35, 0.54, 0.22), Vector3(0.04, 0.06, 0.04), COL_DARK_TRIM)
		# Vertical chrome exhaust stacks behind cab.
		bar_xf.origin = Vector3(side * 0.295, 0.58, -0.18)
		b.hardware.add_cylinder(0.024, 0.024, 0.34, 8, COL_CHROME, bar_xf)
		# Lifted coil-over shock absorbers (accent colored).
		for sz in [-0.36, 0.37]:
			bar_xf.origin = Vector3(side * 0.22, 0.29, sz)
			b.accent.add_cylinder(0.026, 0.026, 0.18, 6, Color.WHITE, bar_xf, CarChassisCatalog.ACCENT_UV)
		# Lower 4-link ladder bars.
		b.hardware.add_box(Vector3(side * 0.18, 0.21, 0.0), Vector3(0.032, 0.032, 0.78), COL_DARK_TRIM)

	var cross_xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.0, 0.72, -0.24))
	b.hardware.add_cylinder(0.028, 0.028, 0.52, 8, COL_CHROME, cross_xf)
	# Front bullbar & skid plate + hood supercharger scoop.
	b.hardware.add_box(Vector3(0.0, 0.34, 0.676), Vector3(0.58, 0.12, 0.065), COL_CHROME)
	b.hardware.add_box(Vector3(0.0, 0.26, 0.62), Vector3(0.42, 0.04, 0.18), COL_CHROME)
	b.hardware.add_box(Vector3(0.0, 0.54, 0.42), Vector3(0.24, 0.11, 0.24), COL_CHROME)
	b.accent.add_box(Vector3(0.0, 0.58, 0.48), Vector3(0.18, 0.055, 0.14), Color.WHITE, Transform3D.IDENTITY, CarChassisCatalog.ACCENT_UV)
	return {"y": 0.71, "z": 0.04}
