class_name VivivaAutoBuilder extends RefCounted
## Procedural 3D mesh builder for the "viviva-auto" stylized toybox blower muscle coupe.
## Features a forward-raked fastback body with true staggered wheel-arch cutouts,
## wide flared rear haunches, recessed dark hood bay with an oversized ribbed MAT_ACCENT
## supercharger blower, aggressive hex-grille nose, clean buttonless fastback canopy,
## high-mounted matte-black GT rear wing, glowing twin-bar taillight clusters, and a
## chunky rear diffuser with quad vertically stacked exhausts.

const BODY_W: float = 0.54
const FRONT_AXLE_Y: float = 0.1485
const REAR_AXLE_Y: float = 0.2046


static func build_viviva_auto(b: EmergencyParts.ChassisBuckets) -> Dictionary:
	_add_underbody_and_rockers(b)
	_add_main_body_and_haunches(b)
	_add_fastback_cabin(b)
	_add_hood_bay_and_supercharger(b)
	_add_front_fascia(b)
	_add_rear_wing_and_diffuser(b)
	return {"y": 0.542, "z": -0.09}


static func build_viviva_auto_lights(lights: EmergencyParts.PartAccum) -> void:
	# Glowing twin-bar LED taillight clusters nestled inside the wide dark rear fascia panel:
	# upper full-side bar + lower shorter outer bar on both left and right.
	for side in [-1.0, 1.0]:
		lights.add_box(
			Vector3(side * 0.132, 0.326, -0.676),
			Vector3(0.204, 0.022, 0.018),
			Color.WHITE,
			Transform3D.IDENTITY,
			Vector2(0.5, 0.5),
			Vector2(CarMaterials.MAT_TAILLIGHT, 0.0)
		)
		lights.add_box(
			Vector3(side * 0.160, 0.288, -0.676),
			Vector3(0.148, 0.022, 0.018),
			Color.WHITE,
			Transform3D.IDENTITY,
			Vector2(0.5, 0.5),
			Vector2(CarMaterials.MAT_TAILLIGHT, 0.0)
		)


static func _make_arch_profile(
	inner_r: float,
	outer_r: float,
	half_span_deg: float,
	segs: int
) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var span: float = deg_to_rad(half_span_deg)
	for i in range(segs + 1):
		var ang: float = lerpf(-span, span, float(i) / float(segs))
		pts.append(Vector2(sin(ang) * outer_r, cos(ang) * outer_r))
	for i in range(segs, -1, -1):
		var ang: float = lerpf(-span, span, float(i) / float(segs))
		pts.append(Vector2(sin(ang) * inner_r, cos(ang) * inner_r))
	return pts


static func _add_underbody_and_rockers(b: EmergencyParts.ChassisBuckets) -> void:
	var hw := b.hardware
	# Narrow inner chassis floor pan clearing both front and big rear tires.
	hw.add_box(Vector3(0.0, 0.118, 0.0), Vector3(0.43, 0.056, 1.24), EmergencyParts.COL_DARK_TRIM)
	# Matte-black side rocker skirts tucked cleanly between wheel arches (z in [-0.17..0.22]).
	for side in [-1.0, 1.0]:
		hw.add_box(Vector3(side * 0.278, 0.128, 0.02), Vector3(0.046, 0.048, 0.37), EmergencyParts.COL_DARK_TRIM)
		# Crisp side brake-duct pocket right ahead of the oversized rear wheel arch.
		var duct_xf := Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(side * 0.280, 0.205, -0.145))
		hw.add_box(Vector3.ZERO, Vector3(0.036, 0.088, 0.072), EmergencyParts.COL_DARK_TRIM, duct_xf)
		# Sleek body-colored side mirrors on matte-black stalks.
		hw.add_box(Vector3(side * 0.288, 0.362, 0.14), Vector3(0.044, 0.016, 0.022), EmergencyParts.COL_DARK_TRIM)
		b.paint.add_box(Vector3(side * 0.312, 0.374, 0.135), Vector3(0.054, 0.030, 0.046), Color.WHITE)


static func _add_main_body_and_haunches(b: EmergencyParts.ChassisBuckets) -> void:
	# Continuous beveled ZY muscle-coupe profile with true staggered wheel-arch cutouts:
	# smaller front arch centered at (0.41, 0.149) and big meaty rear arch at (-0.40, 0.205).
	var body_pts := PackedVector2Array([
		Vector2(-0.655, 0.155),
		Vector2(-0.625, 0.155),
		Vector2(-0.608, 0.282),
		Vector2(-0.542, 0.382),
		Vector2(-0.400, 0.422),
		Vector2(-0.258, 0.382),
		Vector2(-0.192, 0.282),
		Vector2(-0.175, 0.132),
		Vector2(0.228, 0.122),
		Vector2(0.248, 0.208),
		Vector2(0.308, 0.286),
		Vector2(0.410, 0.312),
		Vector2(0.512, 0.286),
		Vector2(0.572, 0.208),
		Vector2(0.592, 0.118),
		Vector2(0.655, 0.120),
		Vector2(0.676, 0.176),
		Vector2(0.664, 0.256),
		Vector2(0.612, 0.292),
		Vector2(0.410, 0.354),
		Vector2(0.145, 0.358),
		Vector2(-0.140, 0.405),
		Vector2(-0.365, 0.468),
		Vector2(-0.575, 0.432),
		Vector2(-0.656, 0.376),
		Vector2(-0.668, 0.252),
	])
	b.paint.add_extruded_zy_profile(body_pts, BODY_W, 0.020, Color.WHITE)

	# Bold sculpted wheel-arch fender flares hugging the staggered front and oversized rear tires.
	var front_flare_pts := _make_arch_profile(0.166, 0.206, 80.0, 6)
	var rear_flare_pts := _make_arch_profile(0.220, 0.268, 82.0, 6)
	for side in [-1.0, 1.0]:
		b.paint.add_extruded_zy_profile(
			front_flare_pts,
			0.076,
			0.011,
			Color.WHITE,
			Vector3(side * 0.286, FRONT_AXLE_Y, 0.41)
		)
		b.paint.add_extruded_zy_profile(
			rear_flare_pts,
			0.104,
			0.012,
			Color.WHITE,
			Vector3(side * 0.308, REAR_AXLE_Y, -0.40)
		)

		# Sculpted muscular side haunch shoulder & diagonal door character crease.
		var crease_xf := Transform3D(Basis(Vector3.RIGHT, 0.20), Vector3(side * 0.278, 0.285, 0.03))
		b.paint.add_box(Vector3.ZERO, Vector3(0.034, 0.088, 0.42), Color.WHITE, crease_xf)
		var haunch_xf := Transform3D(Basis(Vector3.RIGHT, -0.10), Vector3(side * 0.282, 0.398, -0.43))
		b.paint.add_box(Vector3.ZERO, Vector3(0.056, 0.118, 0.38), Color.WHITE, haunch_xf)


static func _add_fastback_cabin(b: EmergencyParts.ChassisBuckets) -> void:
	# Clean, buttonless dark-tinted fastback glass greenhouse.
	var cabin_pts := PackedVector2Array([
		Vector2(0.21, 0.340),
		Vector2(0.06, 0.485),
		Vector2(-0.06, 0.534),
		Vector2(-0.22, 0.528),
		Vector2(-0.37, 0.478),
		Vector2(-0.54, 0.405),
		Vector2(-0.56, 0.355),
	])
	b.hardware.add_extruded_zy_profile(cabin_pts, 0.41, 0.020, EmergencyParts.COL_GLASS)

	# Smooth arched painted coupe roof shell.
	var roof_pts := PackedVector2Array([
		Vector2(-0.20, -0.008),
		Vector2(-0.04, 0.024),
		Vector2(0.14, -0.006),
		Vector2(0.12, -0.022),
		Vector2(-0.04, 0.004),
		Vector2(-0.18, -0.022),
	])
	b.paint.add_extruded_zy_profile(roof_pts, 0.435, 0.009, Color.WHITE, Vector3(0.0, 0.528, -0.09))

	# Swept A-pillars, thick fastback C-pillars framing the clean rear window, and dark B-pillars.
	for side in [-1.0, 1.0]:
		var a_xf := Transform3D(Basis(Vector3.RIGHT, -0.78), Vector3(side * 0.208, 0.432, 0.125))
		b.paint.add_box(Vector3.ZERO, Vector3(0.032, 0.225, 0.030), Color.WHITE, a_xf)
		var c_xf := Transform3D(Basis(Vector3.RIGHT, 0.92), Vector3(side * 0.206, 0.455, -0.375))
		b.paint.add_box(Vector3.ZERO, Vector3(0.042, 0.295, 0.048), Color.WHITE, c_xf)
		b.hardware.add_box(Vector3(side * 0.208, 0.445, -0.095), Vector3(0.022, 0.155, 0.024), EmergencyParts.COL_DARK_TRIM)

	# Optional sunroof panel (revealed when sunroof flag is enabled).
	b.sunroof.add_box(Vector3(0.0, 0.542, -0.09), Vector3(0.28, 0.014, 0.20), EmergencyParts.COL_DARK_TRIM)
	b.sunroof.add_box(Vector3(0.0, 0.546, -0.09), Vector3(0.22, 0.018, 0.16), EmergencyParts.COL_GLASS)


static func _add_hood_bay_and_supercharger(b: EmergencyParts.ChassisBuckets) -> void:
	# Sloped matte-black hood center bay flowing cleanly up from the front grille.
	var bay_xf := Transform3D(Basis(Vector3.RIGHT, 0.155), Vector3(0.0, 0.332, 0.415))
	b.hardware.add_box(Vector3.ZERO, Vector3(0.258, 0.036, 0.465), EmergencyParts.COL_DARK_TRIM, bay_xf)
	# Tapered dark cowl extension bridging the bay back toward the windshield base.
	var cowl_xf := Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0.0, 0.354, 0.215))
	b.hardware.add_box(Vector3.ZERO, Vector3(0.242, 0.026, 0.115), EmergencyParts.COL_DARK_TRIM, cowl_xf)

	# Oversized MAT_ACCENT supercharger blower (bright yellow by default, recolorable via accentHex).
	var blower_xf := Transform3D(Basis(Vector3.RIGHT, 0.135), Vector3(0.0, 0.392, 0.395))
	# Chunky lower manifold base block.
	b.accent.add_box(Vector3(0.0, 0.0, 0.0), Vector3(0.206, 0.072, 0.235), Color.WHITE, blower_xf, CarChassisCatalog.ACCENT_UV)
	# 4 bold ribbed manifold intake runners along both left and right sides of the blower base.
	for side in [-1.0, 1.0]:
		for i in range(4):
			var rz: float = -0.078 + float(i) * 0.052
			b.accent.add_box(
				Vector3(side * 0.112, -0.004, rz),
				Vector3(0.030, 0.060, 0.034),
				Color.WHITE,
				blower_xf,
				CarChassisCatalog.ACCENT_UV
			)

	# Upper wide ribbed supercharger scoop housing.
	b.accent.add_box(Vector3(0.0, 0.064, -0.008), Vector3(0.184, 0.066, 0.248), Color.WHITE, blower_xf, CarChassisCatalog.ACCENT_UV)
	# 5 crisp transverse cooling ribs marching across the top of the scoop.
	for r_idx in range(5):
		var tz: float = -0.095 + float(r_idx) * 0.044
		b.accent.add_box(
			Vector3(0.0, 0.100, tz),
			Vector3(0.172, 0.014, 0.022),
			Color.WHITE,
			blower_xf,
			CarChassisCatalog.ACCENT_UV
		)

	# Recessed dark-trim upper scoop air intake mouth & rounded matte-black front pulley snout dome.
	b.hardware.add_box(Vector3(0.0, 0.066, 0.118), Vector3(0.132, 0.036, 0.020), EmergencyParts.COL_DARK_TRIM, blower_xf)
	var snout_xf := blower_xf * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.0, -0.006, 0.136))
	b.hardware.add_cylinder(0.034, 0.042, 0.068, 10, EmergencyParts.COL_DARK_TRIM, snout_xf)


static func _add_front_fascia(b: EmergencyParts.ChassisBuckets) -> void:
	var hw := b.hardware
	# Bold hexagonal matte-black center muscle grille seamlessly below the hood bay.
	var grille_pts := PackedVector2Array([
		Vector2(-0.112, 0.252),
		Vector2(0.112, 0.252),
		Vector2(0.132, 0.214),
		Vector2(0.096, 0.146),
		Vector2(-0.096, 0.146),
		Vector2(-0.132, 0.214),
	])
	_add_extruded_xy_polygon(hw, grille_pts, 0.672, 0.026, EmergencyParts.COL_DARK_TRIM)
	# Subtle front chin splitter lip.
	hw.add_box(Vector3(0.0, 0.108, 0.635), Vector3(0.56, 0.026, 0.115), EmergencyParts.COL_DARK_TRIM)

	# Twin lower corner air intakes & fierce matte-black upper headlight bezels.
	for side in [-1.0, 1.0]:
		hw.add_box(Vector3(side * 0.205, 0.156, 0.668), Vector3(0.108, 0.052, 0.028), EmergencyParts.COL_DARK_TRIM)
		hw.add_box(Vector3(side * 0.205, 0.222, 0.668), Vector3(0.136, 0.044, 0.028), EmergencyParts.COL_DARK_TRIM)


static func _add_rear_wing_and_diffuser(b: EmergencyParts.ChassisBuckets) -> void:
	var hw := b.hardware
	# High-mounted matte-black GT rear wing with twin stanchions and bold angular side endplates.
	var wing_xf := Transform3D(Basis(Vector3.RIGHT, 0.10), Vector3(0.0, 0.494, -0.598))
	hw.add_box(Vector3.ZERO, Vector3(0.655, 0.026, 0.112), EmergencyParts.COL_DARK_TRIM, wing_xf)
	for side in [-1.0, 1.0]:
		var stanchion_xf := Transform3D(Basis(Vector3.RIGHT, -0.22), Vector3(side * 0.165, 0.448, -0.565))
		hw.add_box(Vector3.ZERO, Vector3(0.026, 0.095, 0.068), EmergencyParts.COL_DARK_TRIM, stanchion_xf)
		var endplate_xf := Transform3D(Basis(Vector3.RIGHT, -0.14), Vector3(side * 0.332, 0.498, -0.596))
		hw.add_box(Vector3.ZERO, Vector3(0.022, 0.094, 0.146), EmergencyParts.COL_DARK_TRIM, endplate_xf)

	# Wide matte-black recessed rear tail-panel bezel framing the twin-bar glowing taillights.
	hw.add_box(Vector3(0.0, 0.308, -0.664), Vector3(0.495, 0.104, 0.024), EmergencyParts.COL_DARK_TRIM)

	# Chunky matte-black lower rear diffuser + 3 aero strakes + quad vertically stacked exhausts.
	hw.add_box(Vector3(0.0, 0.168, -0.654), Vector3(0.455, 0.098, 0.056), EmergencyParts.COL_DARK_TRIM)
	for sx in [-0.095, 0.0, 0.095]:
		hw.add_box(Vector3(sx, 0.162, -0.684), Vector3(0.018, 0.088, 0.028), EmergencyParts.COL_DARK_TRIM)

	var ex_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		for ey in [0.146, 0.192]:
			ex_xf.origin = Vector3(side * 0.186, ey, -0.676)
			hw.add_cylinder(0.021, 0.021, 0.048, 8, EmergencyParts.COL_DARK_TRIM, ex_xf)
			ex_xf.origin = Vector3(side * 0.186, ey, -0.696)
			hw.add_cylinder(0.016, 0.016, 0.012, 8, EmergencyParts.COL_CHROME, ex_xf)
			ex_xf.origin = Vector3(side * 0.186, ey, -0.701)
			hw.add_cylinder(0.011, 0.011, 0.008, 8, EmergencyParts.COL_DARK_TRIM, ex_xf)


static func _add_extruded_xy_polygon(
	acc: EmergencyParts.PartAccum,
	pts_xy: PackedVector2Array,
	center_z: float,
	length_z: float,
	col: Color
) -> void:
	var count: int = pts_xy.size()
	if count < 3:
		return
	var tris: PackedInt32Array = Geometry2D.triangulate_polygon(pts_xy)
	if tris.is_empty():
		return

	var signed_area: float = 0.0
	for i in range(count):
		var p0: Vector2 = pts_xy[i]
		var p1: Vector2 = pts_xy[(i + 1) % count]
		signed_area += p0.x * p1.y - p1.x * p0.y
	var ccw_sign: float = 1.0 if signed_area >= 0.0 else -1.0

	var z_front: float = center_z + length_z * 0.5
	var z_back: float = center_z - length_z * 0.5
	var uv_use := Vector2(0.5, 0.5)

	var f_start: int = acc.verts.size()
	for i in range(count):
		var p: Vector2 = pts_xy[i]
		acc.push_vertex(Vector3(p.x, p.y, z_front), Vector3.BACK, uv_use, col)
	for t in range(0, tris.size(), 3):
		acc.push_tri_oriented(f_start + tris[t], f_start + tris[t + 1], f_start + tris[t + 2], Vector3.BACK)

	var b_start: int = acc.verts.size()
	for i in range(count):
		var p: Vector2 = pts_xy[i]
		acc.push_vertex(Vector3(p.x, p.y, z_back), Vector3.FORWARD, uv_use, col)
	for t in range(0, tris.size(), 3):
		acc.push_tri_oriented(b_start + tris[t], b_start + tris[t + 2], b_start + tris[t + 1], Vector3.FORWARD)

	for i in range(count):
		var j: int = (i + 1) % count
		var p0: Vector2 = pts_xy[i]
		var p1: Vector2 = pts_xy[j]
		var edge: Vector2 = p1 - p0
		var out_2d: Vector2 = Vector2(edge.y, -edge.x) * ccw_sign
		var out_n: Vector3 = Vector3(out_2d.x, out_2d.y, 0.0).normalized()
		if out_n.length_squared() < 0.001:
			out_n = Vector3.UP
		var v0: int = acc.push_vertex(Vector3(p0.x, p0.y, z_front), out_n, uv_use, col)
		var v1: int = acc.push_vertex(Vector3(p1.x, p1.y, z_front), out_n, uv_use, col)
		var v2: int = acc.push_vertex(Vector3(p1.x, p1.y, z_back), out_n, uv_use, col)
		var v3: int = acc.push_vertex(Vector3(p0.x, p0.y, z_back), out_n, uv_use, col)
		acc.push_tri_oriented(v0, v1, v2, out_n)
		acc.push_tri_oriented(v0, v2, v3, out_n)
