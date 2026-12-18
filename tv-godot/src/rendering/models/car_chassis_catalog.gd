class_name CarChassisCatalog extends RefCounted
## Cached procedural mesh builders for sport chassis silhouettes and shared pack primitives.
## Also defines the UV contract constants shared with car_paint.gdshader and EmergencyParts.

const BODY_V_SCALE: float = 0.895
const ACCENT_UV: Vector2 = Vector2(0.5, 0.97)


class ChassisMeshes extends RefCounted:
	var paint_mesh: ArrayMesh = null
	var hardware_mesh: ArrayMesh = null
	var sunroof_mesh: ArrayMesh = null


static var _chassis_cache: Dictionary = {}
static var _chassis_builders: Dictionary = {}
static var _wheel_mesh: ArrayMesh = null
static var _unit_box_mesh: ArrayMesh = null
static var _shadow_disc_mesh: ArrayMesh = null
static var _flame_mesh: ArrayMesh = null
static var _shadow_proxy_mesh: ArrayMesh = null
static var _contact_shadow_tex: ImageTexture = null


static func _ensure_chassis_builders() -> void:
	if not _chassis_builders.is_empty():
		return
	_chassis_builders = {
		"twin-mill": Callable(CarChassisCatalog, "_build_twin_mill_parts"),
		"apex-proto": Callable(CarChassisCatalog, "_build_apex_proto_parts"),
		"baja-gt": Callable(CarChassisCatalog, "_build_baja_gt_parts"),
	}


static func get_or_build_chassis_meshes(chassis_id: String) -> ChassisMeshes:
	if _chassis_cache.has(chassis_id):
		return _chassis_cache[chassis_id] as ChassisMeshes

	var buckets := EmergencyParts.ChassisBuckets.new()
	if EmergencyParts.is_emergency_chassis(chassis_id):
		EmergencyParts.build_emergency_chassis(chassis_id, buckets)
	else:
		_ensure_chassis_builders()
		var builder: Callable = _chassis_builders.get(chassis_id, _chassis_builders["apex-proto"])
		builder.call(buckets)

	# Compute top-down UVs for body paint BEFORE merging accent parts (which use ACCENT_UV).
	buckets.paint.apply_top_down_car_uvs(0, buckets.paint.verts.size())
	_append_part_accum(buckets.paint, buckets.accent)

	var cm := ChassisMeshes.new()
	cm.paint_mesh = ArrayMesh.new()
	buckets.paint.commit_to_mesh(cm.paint_mesh, null)

	cm.hardware_mesh = ArrayMesh.new()
	buckets.hardware.commit_to_mesh(cm.hardware_mesh, null)

	if not buckets.sunroof.is_empty():
		cm.sunroof_mesh = ArrayMesh.new()
		buckets.sunroof.commit_to_mesh(cm.sunroof_mesh, null)

	_chassis_cache[chassis_id] = cm
	return cm


static func _append_part_accum(dst: EmergencyParts.PartAccum, src: EmergencyParts.PartAccum) -> void:
	if src == null or src.is_empty():
		return
	var offset: int = dst.verts.size()
	dst.verts.append_array(src.verts)
	dst.normals.append_array(src.normals)
	dst.uvs.append_array(src.uvs)
	dst.colors.append_array(src.colors)
	for idx in src.indices:
		dst.indices.append(offset + idx)


static func _add_sport_underbody_and_fenders(b: EmergencyParts.ChassisBuckets, body_width: float) -> void:
	var hw := b.hardware
	hw.add_box(Vector3(0.0, 0.125, 0.0), Vector3(0.58, 0.075, 1.32), EmergencyParts.COL_CHROME)
	hw.add_box(Vector3(0.0, 0.095, 0.62), Vector3(0.62, 0.035, 0.16), EmergencyParts.COL_DARK_TRIM)
	hw.add_box(Vector3(0.0, 0.11, -0.62), Vector3(0.56, 0.06, 0.14), EmergencyParts.COL_DARK_TRIM)

	var ex_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		ex_xf.origin = Vector3(side * 0.14, 0.11, -0.68)
		hw.add_cylinder(0.032, 0.032, 0.12, 8, EmergencyParts.COL_CHROME, ex_xf)

	# Sculpted arched wheel-flare fenders.
	var fender_pts := PackedVector2Array([
		Vector2(-0.18, -0.065),
		Vector2(-0.15, 0.02),
		Vector2(-0.08, 0.072),
		Vector2(0.0, 0.092),
		Vector2(0.08, 0.072),
		Vector2(0.15, 0.02),
		Vector2(0.18, -0.065),
		Vector2(0.13, -0.065),
		Vector2(0.08, 0.018),
		Vector2(0.0, 0.035),
		Vector2(-0.08, 0.018),
		Vector2(-0.13, -0.065),
	])
	var f_x: float = body_width * 0.5 + 0.005
	b.paint.add_extruded_zy_profile(fender_pts, 0.085, 0.012, Color.WHITE, Vector3(-f_x, 0.225, 0.41))
	b.paint.add_extruded_zy_profile(fender_pts, 0.085, 0.012, Color.WHITE, Vector3(f_x, 0.225, 0.41))
	b.paint.add_extruded_zy_profile(fender_pts, 0.090, 0.012, Color.WHITE, Vector3(-(f_x + 0.01), 0.24, -0.40))
	b.paint.add_extruded_zy_profile(fender_pts, 0.090, 0.012, Color.WHITE, Vector3(f_x + 0.01, 0.24, -0.40))


static func _add_sport_cabin(
	b: EmergencyParts.ChassisBuckets,
	cabin_pts: PackedVector2Array,
	cabin_w: float,
	roof_y: float,
	roof_z: float,
	roof_len: float,
	a_z: float,
	a_rot_x: float,
	c_z: float,
	c_rot_x: float,
	b_z: float
) -> void:
	b.hardware.add_extruded_zy_profile(cabin_pts, cabin_w, 0.020, EmergencyParts.COL_GLASS)

	var half_rl: float = roof_len * 0.52
	var roof_pts := PackedVector2Array([
		Vector2(-half_rl, -0.008),
		Vector2(0.0, 0.022),
		Vector2(half_rl, -0.008),
		Vector2(half_rl - 0.02, -0.022),
		Vector2(0.0, 0.002),
		Vector2(-half_rl + 0.02, -0.022),
	])
	b.paint.add_extruded_zy_profile(roof_pts, cabin_w + 0.018, 0.008, Color.WHITE, Vector3(0.0, roof_y + 0.008, roof_z))

	var pillar_side_x: float = cabin_w * 0.5 + 0.015
	for side in [-1.0, 1.0]:
		var a_xf := Transform3D(Basis(Vector3.RIGHT, a_rot_x), Vector3(side * pillar_side_x, 0.385, a_z))
		b.paint.add_box(Vector3.ZERO, Vector3(0.026, 0.23, 0.028), Color.WHITE, a_xf)
		var c_xf := Transform3D(Basis(Vector3.RIGHT, c_rot_x), Vector3(side * pillar_side_x, 0.385, c_z))
		b.paint.add_box(Vector3.ZERO, Vector3(0.026, 0.23, 0.028), Color.WHITE, c_xf)
		b.hardware.add_box(Vector3(side * (pillar_side_x + 0.004), 0.39, b_z), Vector3(0.024, 0.18, 0.026), EmergencyParts.COL_DARK_TRIM)

	b.sunroof.add_box(Vector3(0.0, roof_y + 0.013, roof_z), Vector3(cabin_w * 0.70, 0.016, roof_len * 0.68), EmergencyParts.COL_DARK_TRIM)
	b.sunroof.add_box(Vector3(0.0, roof_y + 0.017, roof_z), Vector3(cabin_w * 0.58, 0.020, roof_len * 0.56), EmergencyParts.COL_GLASS)


static func _build_twin_mill_parts(b: EmergencyParts.ChassisBuckets) -> void:
	_add_sport_underbody_and_fenders(b, 0.54)
	var body_pts := PackedVector2Array([
		Vector2(-0.65, 0.13),
		Vector2(0.66, 0.13),
		Vector2(0.68, 0.19),
		Vector2(0.66, 0.245),
		Vector2(0.42, 0.295),
		Vector2(0.08, 0.30),
		Vector2(-0.34, 0.298),
		Vector2(-0.61, 0.302),
		Vector2(-0.67, 0.24),
	])
	b.paint.add_extruded_zy_profile(body_pts, 0.54, 0.024, Color.WHITE)

	var cabin_pts := PackedVector2Array([
		Vector2(0.07, 0.27),
		Vector2(-0.04, 0.42),
		Vector2(-0.14, 0.495),
		Vector2(-0.26, 0.515),
		Vector2(-0.38, 0.475),
		Vector2(-0.51, 0.40),
		Vector2(-0.61, 0.27),
	])
	_add_sport_cabin(b, cabin_pts, 0.42, 0.505, -0.26, 0.26, -0.04, 0.74, -0.49, -0.74, -0.26)

	# Signature twin supercharger blowers & intake scoops on the hood.
	var scoop_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.145, 0.33, 0.34), Vector3(0.13, 0.13, 0.32), EmergencyParts.COL_CHROME)
		scoop_xf.origin = Vector3(side * 0.145, 0.38, 0.46)
		b.accent.add_cylinder(0.04, 0.05, 0.10, 10, Color.WHITE, scoop_xf, ACCENT_UV)


static func _build_apex_proto_parts(b: EmergencyParts.ChassisBuckets) -> void:
	_add_sport_underbody_and_fenders(b, 0.54)
	var body_pts := PackedVector2Array([
		Vector2(-0.65, 0.12),
		Vector2(0.66, 0.12),
		Vector2(0.69, 0.16),
		Vector2(0.67, 0.20),
		Vector2(0.44, 0.26),
		Vector2(0.20, 0.30),
		Vector2(-0.08, 0.32),
		Vector2(-0.48, 0.315),
		Vector2(-0.66, 0.27),
	])
	b.paint.add_extruded_zy_profile(body_pts, 0.54, 0.024, Color.WHITE)

	var cabin_pts := PackedVector2Array([
		Vector2(0.35, 0.27),
		Vector2(0.20, 0.42),
		Vector2(0.06, 0.485),
		Vector2(-0.10, 0.51),
		Vector2(-0.26, 0.475),
		Vector2(-0.44, 0.41),
		Vector2(-0.57, 0.28),
	])
	_add_sport_cabin(b, cabin_pts, 0.40, 0.495, -0.10, 0.34, 0.20, 0.65, -0.41, -0.68, -0.10)

	# Signature dorsal shark fin + rear prototype race wing.
	b.accent.add_box(Vector3(0.0, 0.42, -0.44), Vector3(0.03, 0.13, 0.26), Color.WHITE, Transform3D.IDENTITY, ACCENT_UV)
	var wing_xf := Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, 0.41, -0.60))
	b.hardware.add_box(Vector3.ZERO, Vector3(0.62, 0.032, 0.15), EmergencyParts.COL_DARK_TRIM, wing_xf)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.24, 0.33, -0.58), Vector3(0.03, 0.14, 0.08), EmergencyParts.COL_CHROME)


static func _build_baja_gt_parts(b: EmergencyParts.ChassisBuckets) -> void:
	_add_sport_underbody_and_fenders(b, 0.58)
	var body_pts := PackedVector2Array([
		Vector2(-0.63, 0.13),
		Vector2(0.64, 0.13),
		Vector2(0.67, 0.19),
		Vector2(0.64, 0.265),
		Vector2(0.38, 0.312),
		Vector2(0.12, 0.32),
		Vector2(-0.26, 0.335),
		Vector2(-0.56, 0.325),
		Vector2(-0.64, 0.265),
	])
	b.paint.add_extruded_zy_profile(body_pts, 0.58, 0.025, Color.WHITE)

	var cabin_pts := PackedVector2Array([
		Vector2(0.35, 0.29),
		Vector2(0.23, 0.45),
		Vector2(0.12, 0.525),
		Vector2(-0.08, 0.545),
		Vector2(-0.28, 0.525),
		Vector2(-0.43, 0.45),
		Vector2(-0.55, 0.31),
	])
	_add_sport_cabin(b, cabin_pts, 0.46, 0.535, -0.08, 0.42, 0.23, 0.72, -0.41, -0.78, -0.08)

	# GT roof scoop + wide rear wing & endplates.
	var wing_xf := Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.0, 0.53, -0.58))
	b.accent.add_box(Vector3.ZERO, Vector3(0.66, 0.038, 0.17), Color.WHITE, wing_xf, ACCENT_UV)
	b.hardware.add_box(Vector3(0.0, 0.562, -0.24), Vector3(0.16, 0.052, 0.13), EmergencyParts.COL_DARK_TRIM)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.22, 0.42, -0.56), Vector3(0.035, 0.18, 0.07), EmergencyParts.COL_DARK_TRIM)
		b.paint.add_box(Vector3(side * 0.33, 0.52, -0.58), Vector3(0.028, 0.13, 0.19), Color.WHITE)


static func get_wheel_mesh() -> ArrayMesh:
	if _wheel_mesh != null:
		return _wheel_mesh

	# Single-surface low-poly wheel (10 radial segments, 1 draw call):
	# UV.x = 0.0 marks matte rubber tire; UV.x = 1.0 marks metallic colored rim & spokes.
	var acc := EmergencyParts.PartAccum.new()
	var tire_xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO)
	acc.add_cylinder(0.165, 0.165, 0.125, 10, Color.WHITE, tire_xf, Vector2(0.0, 0.0))
	acc.add_cylinder(0.11, 0.11, 0.132, 10, Color.WHITE, tire_xf, Vector2(1.0, 0.0))
	acc.add_box(Vector3(0.008, 0.0, 0.0), Vector3(0.138, 0.19, 0.028), Color(0.85, 0.85, 0.85, 1.0), Transform3D.IDENTITY, Vector2(1.0, 0.0))
	acc.add_box(Vector3(0.008, 0.0, 0.0), Vector3(0.138, 0.028, 0.19), Color(0.85, 0.85, 0.85, 1.0), Transform3D.IDENTITY, Vector2(1.0, 0.0))

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_wheel_mesh = mesh
	return _wheel_mesh


static func get_unit_box_mesh() -> ArrayMesh:
	if _unit_box_mesh != null:
		return _unit_box_mesh
	var acc := EmergencyParts.PartAccum.new()
	acc.add_box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_unit_box_mesh = mesh
	return _unit_box_mesh


static func get_shadow_proxy_mesh() -> ArrayMesh:
	if _shadow_proxy_mesh != null:
		return _shadow_proxy_mesh
	var acc := EmergencyParts.PartAccum.new()
	acc.add_box(Vector3.ZERO, Vector3(0.62, 0.40, 1.32), Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_shadow_proxy_mesh = mesh
	return _shadow_proxy_mesh


static func get_flame_mesh() -> ArrayMesh:
	if _flame_mesh != null:
		return _flame_mesh
	var acc := EmergencyParts.PartAccum.new()
	var cone_xf := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		cone_xf.origin = Vector3(side * 0.14, 0.0, -0.19)
		acc.add_cylinder(0.005, 0.06, 0.38, 8, Color(0.22, 0.74, 0.97, 0.85), cone_xf)
		cone_xf.origin = Vector3(side * 0.14, 0.0, -0.12)
		acc.add_cylinder(0.005, 0.032, 0.24, 8, Color(1.0, 0.98, 0.92, 0.95), cone_xf)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_flame_mesh = mesh
	return _flame_mesh


static func get_shadow_disc_mesh() -> ArrayMesh:
	if _shadow_disc_mesh != null:
		return _shadow_disc_mesh
	var acc := EmergencyParts.PartAccum.new()
	var hx: float = 0.475
	var hz: float = 0.825
	var i0: int = acc.push_vertex(Vector3(-hx, 0.0, -hz), Vector3.UP, Vector2(0.0, 1.0), Color.WHITE)
	var i1: int = acc.push_vertex(Vector3(hx, 0.0, -hz), Vector3.UP, Vector2(1.0, 1.0), Color.WHITE)
	var i2: int = acc.push_vertex(Vector3(hx, 0.0, hz), Vector3.UP, Vector2(1.0, 0.0), Color.WHITE)
	var i3: int = acc.push_vertex(Vector3(-hx, 0.0, hz), Vector3.UP, Vector2(0.0, 0.0), Color.WHITE)
	acc.indices.append(i0)
	acc.indices.append(i1)
	acc.indices.append(i2)
	acc.indices.append(i0)
	acc.indices.append(i2)
	acc.indices.append(i3)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_shadow_disc_mesh = mesh
	return _shadow_disc_mesh


static func get_contact_shadow_texture() -> ImageTexture:
	if _contact_shadow_tex != null:
		return _contact_shadow_tex
	const S: int = 64
	var bytes := PackedByteArray()
	bytes.resize(S * S * 4)
	for y in range(S):
		var ny: float = (float(y) + 0.5) / float(S) * 2.0 - 1.0
		for x in range(S):
			var nx: float = (float(x) + 0.5) / float(S) * 2.0 - 1.0
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = clampf(1.0 - smoothstep(0.18, 0.95, d), 0.0, 1.0) * 0.65
			var idx: int = (y * S + x) * 4
			bytes[idx] = 15
			bytes[idx + 1] = 23
			bytes[idx + 2] = 42
			bytes[idx + 3] = int(a * 255.0)
	var img := Image.create_from_data(S, S, false, Image.FORMAT_RGBA8, bytes)
	_contact_shadow_tex = ImageTexture.create_from_image(img)
	return _contact_shadow_tex
