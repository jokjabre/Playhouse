class_name SantaCamperBuilder extends RefCounted
## Procedural 3D mesh builder for the customizable "santa-camper" holiday van chassis.
## Inspired by a cozy workshop holiday camper with arched cab brow, heart emblem,
## branching reindeer antlers, drooping rear Santa hat, candy-cane side stripes, and
## roofline string lights. Every primary and accent surface uses MAT_PAINT / MAT_ACCENT
## so the entire vehicle recolors cleanly through Garage & Pack Builder settings.

const BODY_W: float = 0.60
const CAB_ARCH_Z: float = 0.20
const CAB_ARCH_LEN: float = 0.25
const CAB_ARCH_BASE_Y: float = 0.615
const CAB_ARCH_H: float = 0.115


static func build_santa_camper(b: EmergencyParts.ChassisBuckets) -> Dictionary:
	_add_underbody_and_exhaust(b)
	_add_main_body_and_fenders(b)
	_add_cab_greenhouse_and_doors(b)
	_add_arched_cab_brow_and_heart(b)
	_add_reindeer_antlers(b)
	_add_camper_windows_and_candy_panel(b)
	_add_santa_hat(b)
	_add_roofline_cord_and_accent_bulbs(b)
	_add_front_and_rear_trim(b)
	return {"y": 0.64, "z": -0.08}


static func build_santa_camper_lights(lights: EmergencyParts.PartAccum) -> void:
	# Glowing festive roofline bulbs (alternating warm gold MAT_HEADLIGHT & crimson MAT_TAILLIGHT).
	# Accent-colored bulbs are added in _add_roofline_cord_and_accent_bulbs so they recolor with accentHex.
	const BULB_ZS: Array[float] = [-0.52, -0.41, -0.30, -0.19, -0.08, 0.03]
	for side in [-1.0, 1.0]:
		var bx: float = side * 0.318
		for i in range(BULB_ZS.size()):
			var mod3: int = i % 3
			if mod3 == 2:
				continue
			var mat_id: float = CarMaterials.MAT_HEADLIGHT if mod3 == 0 else CarMaterials.MAT_TAILLIGHT
			lights.add_box(
				Vector3(bx, 0.602, BULB_ZS[i]),
				Vector3(0.022, 0.030, 0.022),
				Color.WHITE,
				Transform3D.IDENTITY,
				Vector2(0.5, 0.5),
				Vector2(mat_id, 0.0)
			)

	# Small warm lower front turn/fog lamps beneath round headlights.
	for side in [-1.0, 1.0]:
		lights.add_box(
			Vector3(side * 0.215, 0.225, 0.676),
			Vector3(0.065, 0.028, 0.032),
			Color.WHITE,
			Transform3D.IDENTITY,
			Vector2(0.5, 0.5),
			Vector2(CarMaterials.MAT_HEADLIGHT, 0.0)
		)


static func _add_underbody_and_exhaust(b: EmergencyParts.ChassisBuckets) -> void:
	var hw := b.hardware
	# Narrow inner floor pan so front & rear tires have generous wheel-well clearance.
	hw.add_box(Vector3(0.0, 0.135, 0.0), Vector3(0.46, 0.070, 1.28), EmergencyParts.COL_DARK_TRIM)
	hw.add_box(Vector3(0.0, 0.145, -0.08), Vector3(0.42, 0.055, 0.44), EmergencyParts.COL_CHROME)

	var ex_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		ex_xf.origin = Vector3(side * 0.15, 0.135, -0.68)
		hw.add_cylinder(0.028, 0.028, 0.12, 8, EmergencyParts.COL_CHROME, ex_xf)


static func _make_wheel_arch_profile(
	inner_r: float,
	outer_r: float,
	half_span_deg: float,
	segs: int
) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var span: float = deg_to_rad(half_span_deg)
	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		var ang: float = lerpf(-span, span, t)
		pts.append(Vector2(sin(ang) * outer_r, cos(ang) * outer_r))
	for i in range(segs, -1, -1):
		var t: float = float(i) / float(segs)
		var ang: float = lerpf(-span, span, t)
		pts.append(Vector2(sin(ang) * inner_r, cos(ang) * inner_r))
	return pts


static func _add_main_body_and_fenders(b: EmergencyParts.ChassisBuckets) -> void:
	# Continuous beveled ZY profile with true wheel-arch cutouts, rounded retro hood, and tall rear camper box.
	var body_pts := PackedVector2Array([
		Vector2(-0.64, 0.175),
		Vector2(-0.59, 0.175),
		Vector2(-0.56, 0.285),
		Vector2(-0.48, 0.358),
		Vector2(-0.40, 0.378),
		Vector2(-0.32, 0.358),
		Vector2(-0.24, 0.285),
		Vector2(-0.21, 0.175),
		Vector2(0.22, 0.175),
		Vector2(0.25, 0.270),
		Vector2(0.33, 0.342),
		Vector2(0.41, 0.362),
		Vector2(0.49, 0.342),
		Vector2(0.57, 0.270),
		Vector2(0.60, 0.175),
		Vector2(0.665, 0.185),
		Vector2(0.685, 0.250),
		Vector2(0.665, 0.340),
		Vector2(0.605, 0.382),
		Vector2(0.345, 0.398),
		Vector2(0.075, 0.392),
		Vector2(0.065, 0.615),
		Vector2(0.020, 0.642),
		Vector2(-0.605, 0.642),
		Vector2(-0.645, 0.612),
	])
	b.paint.add_extruded_zy_profile(body_pts, BODY_W, 0.022, Color.WHITE)

	# Raised rounded retro hood center crown.
	var hood_pts := PackedVector2Array([
		Vector2(0.33, 0.375),
		Vector2(0.62, 0.370),
		Vector2(0.655, 0.395),
		Vector2(0.615, 0.425),
		Vector2(0.345, 0.432),
	])
	b.paint.add_extruded_zy_profile(hood_pts, 0.36, 0.022, Color.WHITE)

	# Sculpted diecast flared wheel-arch fender lips clearing actual front/rear tire radii.
	var front_fender_pts := _make_wheel_arch_profile(0.177, 0.219, 82.0, 5)
	var rear_fender_pts := _make_wheel_arch_profile(0.190, 0.232, 82.0, 5)
	var f_x: float = BODY_W * 0.5 + 0.012
	b.paint.add_extruded_zy_profile(front_fender_pts, 0.082, 0.012, Color.WHITE, Vector3(-f_x, 0.165, 0.41))
	b.paint.add_extruded_zy_profile(front_fender_pts, 0.082, 0.012, Color.WHITE, Vector3(f_x, 0.165, 0.41))
	b.paint.add_extruded_zy_profile(rear_fender_pts, 0.088, 0.012, Color.WHITE, Vector3(-(f_x + 0.008), 0.180, -0.40))
	b.paint.add_extruded_zy_profile(rear_fender_pts, 0.088, 0.012, Color.WHITE, Vector3(f_x + 0.008, 0.180, -0.40))

	# Cab roof cap seamlessly bridging rear camper roof to front cab arch.
	b.paint.add_box(Vector3(0.0, 0.618, 0.18), Vector3(0.58, 0.048, 0.30), Color.WHITE)


static func _add_cab_greenhouse_and_doors(b: EmergencyParts.ChassisBuckets) -> void:
	# Sloped front windshield & cab greenhouse (MAT_GLASS).
	var cab_glass_pts := PackedVector2Array([
		Vector2(0.07, 0.385),
		Vector2(0.355, 0.385),
		Vector2(0.285, 0.595),
		Vector2(0.07, 0.595),
	])
	b.hardware.add_extruded_zy_profile(cab_glass_pts, 0.52, 0.016, EmergencyParts.COL_GLASS)

	# Chrome windshield surround frame on front face.
	var ws_xf := Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(0.0, 0.492, 0.325))
	b.hardware.add_box(Vector3(0.0, 0.098, 0.0), Vector3(0.50, 0.020, 0.022), EmergencyParts.COL_CHROME, ws_xf)
	b.hardware.add_box(Vector3(0.0, -0.098, 0.0), Vector3(0.50, 0.020, 0.022), EmergencyParts.COL_CHROME, ws_xf)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.245, 0.0, 0.0), Vector3(0.022, 0.21, 0.022), EmergencyParts.COL_CHROME, ws_xf)

	# Contrasting MAT_ACCENT cab doors & door window pillars (Version 2's iconic two-tone cab doors!).
	for side in [-1.0, 1.0]:
		var dx: float = side * (BODY_W * 0.5 + 0.008)
		# Lower cab door panel between rear camper box and front wheel arch.
		b.accent.add_box(
			Vector3(dx, 0.285, 0.145),
			Vector3(0.024, 0.205, 0.185),
			Color.WHITE,
			Transform3D.IDENTITY,
			CarChassisCatalog.ACCENT_UV
		)
		# Upper door belt strip & rear B-pillar.
		b.accent.add_box(
			Vector3(dx, 0.398, 0.195),
			Vector3(0.022, 0.036, 0.255),
			Color.WHITE,
			Transform3D.IDENTITY,
			CarChassisCatalog.ACCENT_UV
		)
		b.accent.add_box(
			Vector3(dx, 0.505, 0.082),
			Vector3(0.026, 0.195, 0.034),
			Color.WHITE,
			Transform3D.IDENTITY,
			CarChassisCatalog.ACCENT_UV
		)
		# Slanted A-pillar in accent color.
		var ap_xf := Transform3D(Basis(Vector3.RIGHT, -0.32), Vector3(side * 0.278, 0.495, 0.312))
		b.accent.add_box(Vector3.ZERO, Vector3(0.032, 0.225, 0.036), Color.WHITE, ap_xf, CarChassisCatalog.ACCENT_UV)

		# Chrome door handle & side mirror.
		b.hardware.add_box(Vector3(side * 0.324, 0.365, 0.12), Vector3(0.018, 0.018, 0.062), EmergencyParts.COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.338, 0.445, 0.265), Vector3(0.042, 0.058, 0.034), EmergencyParts.COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.312, 0.432, 0.265), Vector3(0.036, 0.018, 0.018), EmergencyParts.COL_DARK_TRIM)


static func _add_arched_cab_brow_and_heart(b: EmergencyParts.ChassisBuckets) -> void:
	# Iconic semi-circular dome arch atop the cab roof (MAT_PAINT outer shell + MAT_ACCENT front crescent).
	_add_extruded_xy_arch(b.paint, CAB_ARCH_Z, CAB_ARCH_LEN, 0.265, CAB_ARCH_BASE_Y, CAB_ARCH_H, 8, Color.WHITE)
	_add_extruded_xy_arch(
		b.accent,
		CAB_ARCH_Z + CAB_ARCH_LEN * 0.5 + 0.004,
		0.018,
		0.225,
		CAB_ARCH_BASE_Y + 0.008,
		CAB_ARCH_H - 0.022,
		8,
		Color.WHITE,
		CarChassisCatalog.ACCENT_UV
	)

	# Sculpted 3D chrome Heart Emblem centered on the front of the arched cab brow.
	_add_heart_emblem(b.hardware, Vector3(0.0, CAB_ARCH_BASE_Y + 0.055, CAB_ARCH_Z + CAB_ARCH_LEN * 0.5 + 0.024), 0.052, 0.026)


static func _add_reindeer_antlers(b: EmergencyParts.ChassisBuckets) -> void:
	# Twin branching reindeer antlers sprouting from the left & right shoulders of the cab arch.
	var hw := b.hardware
	for side in [-1.0, 1.0]:
		var base_p := Vector3(side * 0.165, 0.688, 0.205)
		var mid_p := Vector3(side * 0.258, 0.805, 0.195)
		var tip_p := Vector3(side * 0.332, 0.935, 0.208)

		# Sculpted mounting collar ring on the cab arch.
		_add_tapered_limb(hw, base_p - Vector3(side * 0.018, 0.022, 0.0), base_p + Vector3(side * 0.012, 0.016, 0.0), 0.040, 0.035, 6, EmergencyParts.COL_CHROME)

		# Main curved antler beam (two smoothly joined tapered segments).
		_add_tapered_limb(hw, base_p, mid_p, 0.030, 0.025, 6, EmergencyParts.COL_CHROME)
		_add_tapered_limb(hw, mid_p, tip_p, 0.025, 0.015, 6, EmergencyParts.COL_CHROME)

		# Brow tine (pointing upward & forward).
		var brow_base := base_p.lerp(mid_p, 0.52)
		var brow_tip := brow_base + Vector3(side * 0.018, 0.105, 0.075)
		_add_tapered_limb(hw, brow_base, brow_tip, 0.020, 0.011, 5, EmergencyParts.COL_CHROME)

		# Inner crown tine (pointing upward & slightly inward).
		var inner_tip := mid_p + Vector3(-side * 0.032, 0.125, 0.010)
		_add_tapered_limb(hw, mid_p, inner_tip, 0.020, 0.011, 5, EmergencyParts.COL_CHROME)

		# Rear upper tine (pointing upward & slightly back).
		var rear_base := mid_p.lerp(tip_p, 0.46)
		var rear_tip := rear_base + Vector3(side * 0.038, 0.100, -0.056)
		_add_tapered_limb(hw, rear_base, rear_tip, 0.018, 0.010, 5, EmergencyParts.COL_CHROME)


static func _add_camper_windows_and_candy_panel(b: EmergencyParts.ChassisBuckets) -> void:
	for side in [-1.0, 1.0]:
		var wx: float = side * (BODY_W * 0.5 + 0.005)
		# Split horizontal side window with chrome bezel & vertical center divider.
		b.hardware.add_box(Vector3(wx, 0.520, -0.295), Vector3(0.020, 0.145, 0.520), EmergencyParts.COL_CHROME)
		b.hardware.add_box(Vector3(wx + side * 0.005, 0.520, -0.420), Vector3(0.016, 0.115, 0.225), EmergencyParts.COL_GLASS)
		b.hardware.add_box(Vector3(wx + side * 0.005, 0.520, -0.170), Vector3(0.016, 0.115, 0.225), EmergencyParts.COL_GLASS)

		# Upper full-length candy-cane side ribbon tucked cleanly between window & rear fender flare.
		b.hardware.add_box(Vector3(wx, 0.415, -0.295), Vector3(0.018, 0.054, 0.540), EmergencyParts.COL_CHROME)
		# Lower rectangular candy-cane panel ahead of the rear wheel arch (matches Version 2's lower panel).
		b.hardware.add_box(Vector3(wx, 0.285, -0.090), Vector3(0.018, 0.165, 0.215), EmergencyParts.COL_CHROME)

		# Crisp diagonal MAT_ACCENT candy-cane stripes across the upper ribbon & lower panel.
		var stripe_basis := Basis(Vector3.RIGHT, 0.58 * side)
		for i in range(6):
			var sz: float = -0.525 + float(i) * 0.090
			var s_xf := Transform3D(stripe_basis, Vector3(wx + side * 0.006, 0.415, sz))
			b.accent.add_box(Vector3.ZERO, Vector3(0.014, 0.044, 0.026), Color.WHITE, s_xf, CarChassisCatalog.ACCENT_UV)
		for j in range(3):
			var lz: float = -0.155 + float(j) * 0.065
			var l_xf := Transform3D(stripe_basis, Vector3(wx + side * 0.006, 0.285, lz))
			b.accent.add_box(Vector3.ZERO, Vector3(0.014, 0.128, 0.026), Color.WHITE, l_xf, CarChassisCatalog.ACCENT_UV)

	# Rear twin camper door windows.
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.145, 0.520, -0.648), Vector3(0.215, 0.145, 0.020), EmergencyParts.COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.145, 0.520, -0.654), Vector3(0.180, 0.112, 0.016), EmergencyParts.COL_GLASS)


static func _add_santa_hat(b: EmergencyParts.ChassisBuckets) -> void:
	# Fluffy collar cuff sitting snugly on the rear roof (tilted slightly back like Version 2).
	var cuff_xf := Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.0, 0.662, -0.455))
	b.hardware.add_cylinder(0.178, 0.192, 0.068, 12, EmergencyParts.COL_CHROME, cuff_xf)
	# Soft top rim puff on cuff.
	var cuff_top_xf := Transform3D(Basis(Vector3.RIGHT, -0.16), Vector3(0.0, 0.692, -0.460))
	b.hardware.add_cylinder(0.155, 0.178, 0.026, 12, EmergencyParts.COL_CHROME, cuff_top_xf)

	# Curved 4-segment drooping Santa hat body (MAT_ACCENT so it recolors with accentHex!).
	var p0 := Vector3(0.0, 0.680, -0.455)
	var p1 := Vector3(0.0, 0.795, -0.485)
	var p2 := Vector3(0.0, 0.848, -0.568)
	var p3 := Vector3(0.0, 0.790, -0.658)
	var p4 := Vector3(0.0, 0.668, -0.712)
	_add_tapered_limb(b.accent, p0, p1, 0.155, 0.125, 8, Color.WHITE, CarChassisCatalog.ACCENT_UV)
	_add_tapered_limb(b.accent, p1, p2, 0.126, 0.090, 8, Color.WHITE, CarChassisCatalog.ACCENT_UV)
	_add_tapered_limb(b.accent, p2, p3, 0.091, 0.052, 7, Color.WHITE, CarChassisCatalog.ACCENT_UV)
	_add_tapered_limb(b.accent, p3, p4, 0.053, 0.024, 6, Color.WHITE, CarChassisCatalog.ACCENT_UV)

	# Fluffy pom-pom dangling playfully behind the rear roof edge.
	_add_lowpoly_sphere(b.hardware, Vector3(0.0, 0.630, -0.725), 0.052, EmergencyParts.COL_CHROME)


static func _add_roofline_cord_and_accent_bulbs(b: EmergencyParts.ChassisBuckets) -> void:
	const BULB_ZS: Array[float] = [-0.52, -0.41, -0.30, -0.19, -0.08, 0.03]
	for side in [-1.0, 1.0]:
		var cx: float = side * 0.312
		# Dark string cord running neatly along both upper camper eaves.
		b.hardware.add_box(Vector3(cx, 0.622, -0.245), Vector3(0.016, 0.014, 0.610), EmergencyParts.COL_DARK_TRIM)
		# Tiny bulb sockets & every 3rd bulb tagged as MAT_ACCENT so string lights harmonize with accentHex.
		for i in range(BULB_ZS.size()):
			var bz: float = BULB_ZS[i]
			b.hardware.add_box(Vector3(side * 0.318, 0.618, bz), Vector3(0.014, 0.014, 0.014), EmergencyParts.COL_DARK_TRIM)
			if i % 3 == 2:
				b.accent.add_box(
					Vector3(side * 0.318, 0.602, bz),
					Vector3(0.022, 0.030, 0.022),
					Color.WHITE,
					Transform3D.IDENTITY,
					CarChassisCatalog.ACCENT_UV
				)


static func _add_front_and_rear_trim(b: EmergencyParts.ChassisBuckets) -> void:
	var hw := b.hardware
	# Retro horizontal-slat chrome grille & surround.
	hw.add_box(Vector3(0.0, 0.275, 0.678), Vector3(0.28, 0.135, 0.026), EmergencyParts.COL_DARK_TRIM)
	for g in range(4):
		var gy: float = 0.228 + float(g) * 0.030
		hw.add_box(Vector3(0.0, gy, 0.690), Vector3(0.25, 0.014, 0.016), EmergencyParts.COL_CHROME)

	# Chrome headlight bezels around front headlights.
	var hl_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		hl_xf.origin = Vector3(side * 0.215, 0.288, 0.672)
		hw.add_cylinder(0.056, 0.056, 0.030, 8, EmergencyParts.COL_CHROME, hl_xf)

	# Chunky rounded chrome front & rear bumpers.
	hw.add_box(Vector3(0.0, 0.172, 0.695), Vector3(0.64, 0.068, 0.075), EmergencyParts.COL_CHROME)
	hw.add_box(Vector3(0.0, 0.172, -0.668), Vector3(0.64, 0.068, 0.070), EmergencyParts.COL_CHROME)


static func _add_tapered_limb(
	acc: EmergencyParts.PartAccum,
	p0: Vector3,
	p1: Vector3,
	r0: float,
	r1: float,
	segs: int,
	col: Color,
	fixed_uv: Vector2 = Vector2(-1.0, -1.0)
) -> void:
	var delta: Vector3 = p1 - p0
	var length: float = delta.length()
	if length < 0.0005:
		return
	var y_axis: Vector3 = delta / length
	var ref: Vector3 = Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
	var x_axis: Vector3 = ref.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	var xf := Transform3D(basis, (p0 + p1) * 0.5)
	acc.add_cylinder(r1, r0, length, segs, col, xf, fixed_uv)


static func _add_lowpoly_sphere(
	acc: EmergencyParts.PartAccum,
	center: Vector3,
	radius: float,
	col: Color
) -> void:
	# Compact 3-tier faceted sphere (24 side quads + caps = 64 tris) for fluffy pom-pom.
	var mid_h: float = radius * 0.82
	var cap_h: float = radius * 0.48
	var r_mid: float = radius * 0.88
	var r_tip: float = radius * 0.42
	acc.add_cylinder(r_mid, r_mid, mid_h, 6, col, Transform3D(Basis.IDENTITY, center))
	acc.add_cylinder(r_tip, r_mid, cap_h, 6, col, Transform3D(Basis.IDENTITY, center + Vector3(0.0, (mid_h + cap_h) * 0.42, 0.0)))
	acc.add_cylinder(r_mid, r_tip, cap_h, 6, col, Transform3D(Basis.IDENTITY, center - Vector3(0.0, (mid_h + cap_h) * 0.42, 0.0)))


static func _add_extruded_xy_arch(
	acc: EmergencyParts.PartAccum,
	center_z: float,
	length_z: float,
	half_w: float,
	base_y: float,
	arch_h: float,
	segs: int,
	col: Color,
	fixed_uv: Vector2 = Vector2(-1.0, -1.0)
) -> void:
	# Extrudes a flat-bottomed semicircular arch in XY along the Z axis.
	var pts := PackedVector2Array()
	for i in range(segs + 1):
		var ang: float = (float(i) / float(segs)) * PI
		pts.append(Vector2(cos(ang) * half_w, base_y + sin(ang) * arch_h))
	_add_extruded_xy_polygon(acc, pts, center_z, length_z, col, fixed_uv)


static func _add_heart_emblem(
	acc: EmergencyParts.PartAccum,
	center: Vector3,
	scale_r: float,
	thickness: float
) -> void:
	# Symmetrical 12-point heart outline in XY extruded along Z.
	var pts := PackedVector2Array([
		Vector2(0.0, -1.00),
		Vector2(-0.58, -0.42),
		Vector2(-0.98, 0.14),
		Vector2(-0.92, 0.66),
		Vector2(-0.56, 0.96),
		Vector2(-0.18, 0.88),
		Vector2(0.0, 0.56),
		Vector2(0.18, 0.88),
		Vector2(0.56, 0.96),
		Vector2(0.92, 0.66),
		Vector2(0.98, 0.14),
		Vector2(0.58, -0.42),
	])
	for i in range(pts.size()):
		pts[i] = Vector2(center.x + pts[i].x * scale_r, center.y + pts[i].y * scale_r)
	_add_extruded_xy_polygon(acc, pts, center.z, thickness, EmergencyParts.COL_CHROME)


static func _add_extruded_xy_polygon(
	acc: EmergencyParts.PartAccum,
	pts_xy: PackedVector2Array,
	center_z: float,
	length_z: float,
	col: Color,
	fixed_uv: Vector2 = Vector2(-1.0, -1.0)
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
	var uv_use: Vector2 = fixed_uv if fixed_uv.x >= 0.0 else Vector2(0.5, 0.5)

	# Front cap (+Z)
	var f_start: int = acc.verts.size()
	for i in range(count):
		var p: Vector2 = pts_xy[i]
		acc.push_vertex(Vector3(p.x, p.y, z_front), Vector3.BACK, uv_use, col)
	for t in range(0, tris.size(), 3):
		acc.push_tri_oriented(f_start + tris[t], f_start + tris[t + 1], f_start + tris[t + 2], Vector3.BACK)

	# Back cap (-Z)
	var b_start: int = acc.verts.size()
	for i in range(count):
		var p: Vector2 = pts_xy[i]
		acc.push_vertex(Vector3(p.x, p.y, z_back), Vector3.FORWARD, uv_use, col)
	for t in range(0, tris.size(), 3):
		acc.push_tri_oriented(b_start + tris[t], b_start + tris[t + 2], b_start + tris[t + 1], Vector3.FORWARD)

	# Perimeter side quads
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
