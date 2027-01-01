class_name CarChassisCatalog extends RefCounted
## Cached unified single-surface chassis mesh builders and shared pack primitives.
## Merges body paint, accent parts, dark trim, chrome, glass, optional sunroof,
## headlights, and taillights into ONE ArrayMesh per chassis via UV2 material tags.

const BODY_V_SCALE: float = 1.0
const ACCENT_UV: Vector2 = Vector2(0.5, 0.5)


class ChassisMeshes extends RefCounted:
	var paint_mesh: ArrayMesh = null
	var hardware_mesh: ArrayMesh = null
	var sunroof_mesh: ArrayMesh = null
	var baked_albedo_tex: Texture2D = null
	var baked_strobe_tex: Texture2D = null
	var has_integrated_strobes: bool = false
	var wheel_mesh: ArrayMesh = null
	var wheel_albedo_tex: Texture2D = null


const GLB_CHASSIS_PATHS: Dictionary = {
	"apollo-gt": "res://assets/models/apollo-gt.glb",
	"phoenix-71": "res://assets/models/phoenix-71.glb",
	"saba-v12": "res://assets/models/saba-v12.glb",
	"apollo-police": "res://assets/models/apollo-police.glb",
	"phoenix-police": "res://assets/models/phoenix-police.glb",
	"saba-police": "res://assets/models/saba-police.glb",
	"gallo-99": "res://assets/models/gallo-99.glb",
	"gallo-police": "res://assets/models/gallo-police.glb",
	"challenger-srt": "res://assets/models/challenger-srt.glb",
}

static var _chassis_cache: Dictionary = {}
static var _chassis_builders: Dictionary = {}
static var _wheel_mesh: ArrayMesh = null
static var _unit_box_mesh: ArrayMesh = null
static var _shadow_disc_mesh: ArrayMesh = null
static var _flame_mesh: ArrayMesh = null
static var _shadow_proxy_mesh: ArrayMesh = null
static var _headlight_beam_mesh: ArrayMesh = null
static var _siren_glow_mesh: ArrayMesh = null
static var _contact_shadow_tex: ImageTexture = null


static func _ensure_chassis_builders() -> void:
	if not _chassis_builders.is_empty():
		return
	_chassis_builders = {
		"twin-mill": Callable(CarChassisCatalog, "_build_twin_mill_parts"),
		"apex-proto": Callable(CarChassisCatalog, "_build_apex_proto_parts"),
		"baja-gt": Callable(CarChassisCatalog, "_build_baja_gt_parts"),
		"viviva-auto": Callable(CarChassisCatalog, "_build_viviva_auto_parts"),
		"santa-camper": Callable(CarChassisCatalog, "_build_santa_camper_parts"),
	}


static func has_integrated_strobes(chassis_id: String) -> bool:
	if _chassis_cache.has(chassis_id):
		var cached := _chassis_cache[chassis_id] as ChassisMeshes
		return cached != null and cached.has_integrated_strobes
	if not GLB_CHASSIS_PATHS.has(chassis_id):
		return false
	var cm := get_or_build_chassis_meshes(chassis_id)
	return cm != null and cm.has_integrated_strobes


static func get_or_build_chassis_meshes(chassis_id: String) -> ChassisMeshes:
	if _chassis_cache.has(chassis_id):
		return _chassis_cache[chassis_id] as ChassisMeshes

	if GLB_CHASSIS_PATHS.has(chassis_id):
		var asset := GlbChassisLoader.load_chassis_asset(str(GLB_CHASSIS_PATHS[chassis_id]))
		if asset != null and asset.mesh != null:
			var glb_cm := ChassisMeshes.new()
			glb_cm.paint_mesh = asset.mesh
			glb_cm.hardware_mesh = null
			glb_cm.sunroof_mesh = null
			glb_cm.baked_albedo_tex = asset.albedo_tex
			glb_cm.baked_strobe_tex = asset.strobe_mask_tex
			glb_cm.has_integrated_strobes = asset.has_integrated_strobes
			glb_cm.wheel_mesh = asset.wheel_mesh
			glb_cm.wheel_albedo_tex = asset.wheel_albedo_tex
			_chassis_cache[chassis_id] = glb_cm
			return glb_cm

	var buckets := EmergencyParts.ChassisBuckets.new()
	if EmergencyParts.is_emergency_chassis(chassis_id):
		EmergencyParts.build_emergency_chassis(chassis_id, buckets)
	else:
		_ensure_chassis_builders()
		var builder: Callable = _chassis_builders.get(chassis_id, _chassis_builders["apex-proto"])
		builder.call(buckets)

	# 1. Compute top-down + side-door UVs on body paint and tag material IDs into UV2.
	buckets.paint.apply_top_down_car_uvs(0, buckets.paint.verts.size())
	buckets.paint.tag_uv2_and_whiten(Vector2(CarMaterials.MAT_PAINT, 0.0))

	buckets.accent.tag_uv2_and_whiten(Vector2(CarMaterials.MAT_ACCENT, 0.0))
	buckets.hardware.tag_hardware_uv2_and_whiten(false)
	buckets.sunroof.tag_hardware_uv2_and_whiten(true)

	# 2. Bake per-chassis headlights and twin/blade taillight clusters directly into the unified mesh.
	var lights := EmergencyParts.PartAccum.new()
	var hl_pair: Array = EmergencyParts.get_headlight_offsets(chassis_id)
	var hl_size: Vector3 = Vector3(0.13, 0.055, 0.04)
	if chassis_id == "santa-camper":
		hl_size = Vector3(0.085, 0.085, 0.032)
	elif chassis_id == "apex-proto":
		hl_size = Vector3(0.135, 0.036, 0.036)
	elif chassis_id == "viviva-auto":
		hl_size = Vector3(0.122, 0.028, 0.024)
	for h_side in range(mini(2, hl_pair.size())):
		var hl_off: Vector3 = hl_pair[h_side] as Vector3
		lights.add_box(
			hl_off,
			hl_size,
			Color.WHITE,
			Transform3D.IDENTITY,
			Vector2(0.5, 0.5),
			Vector2(CarMaterials.MAT_HEADLIGHT, 0.0)
		)
	if chassis_id == "baja-gt":
		# Roof-mounted 4-lamp rally light pod lenses.
		for lx in [-0.15, -0.05, 0.05, 0.15]:
			lights.add_box(
				Vector3(lx, 0.568, 0.155),
				Vector3(0.058, 0.048, 0.026),
				Color.WHITE,
				Transform3D.IDENTITY,
				Vector2(0.5, 0.5),
				Vector2(CarMaterials.MAT_HEADLIGHT, 0.0)
			)
	var tail_y: float = 0.36 if chassis_id == "monster-truck" else (0.28 if chassis_id == "santa-camper" else 0.23)
	if chassis_id == "apex-proto":
		# Sleek full-width LED blade + brighter twin outer brake clusters.
		lights.add_box(
			Vector3(0.0, tail_y, -0.662),
			Vector3(0.52, 0.022, 0.032),
			Color.WHITE,
			Transform3D.IDENTITY,
			Vector2(0.5, 0.5),
			Vector2(CarMaterials.MAT_TAILLIGHT, 0.0)
		)
		for side in [-1.0, 1.0]:
			lights.add_box(
				Vector3(side * 0.20, tail_y, -0.666),
				Vector3(0.14, 0.048, 0.036),
				Color.WHITE,
				Transform3D.IDENTITY,
				Vector2(0.5, 0.5),
				Vector2(CarMaterials.MAT_TAILLIGHT, 0.0)
			)
	elif chassis_id == "viviva-auto":
		VivivaAutoBuilder.build_viviva_auto_lights(lights)
	elif chassis_id == "santa-camper":
		lights.add_box(
			Vector3(0.0, tail_y, -0.66),
			Vector3(0.48, 0.045, 0.04),
			Color.WHITE,
			Transform3D.IDENTITY,
			Vector2(0.5, 0.5),
			Vector2(CarMaterials.MAT_TAILLIGHT, 0.0)
		)
		SantaCamperBuilder.build_santa_camper_lights(lights)
	else:
		# Split twin sculpted left/right taillight clusters framing a dark trim center strip.
		var tail_x: float = 0.20 if chassis_id != "monster-truck" else 0.22
		var tail_z: float = -0.688 if chassis_id == "fire-truck" else (-0.675 if chassis_id == "police-cruiser" else -0.664)
		for side in [-1.0, 1.0]:
			lights.add_box(
				Vector3(side * tail_x, tail_y, tail_z),
				Vector3(0.16, 0.046, 0.038),
				Color.WHITE,
				Transform3D.IDENTITY,
				Vector2(0.5, 0.5),
				Vector2(CarMaterials.MAT_TAILLIGHT, 0.0)
			)

	# 3. Merge everything into ONE single-surface ArrayMesh (1 draw call per chassis!).
	_append_part_accum(buckets.paint, buckets.accent)
	_append_part_accum(buckets.paint, buckets.hardware)
	_append_part_accum(buckets.paint, buckets.sunroof)
	_append_part_accum(buckets.paint, lights)

	var cm := ChassisMeshes.new()
	cm.paint_mesh = ArrayMesh.new()
	buckets.paint.commit_to_mesh(cm.paint_mesh, null)
	cm.hardware_mesh = null
	cm.sunroof_mesh = null

	_chassis_cache[chassis_id] = cm
	return cm


static func _append_part_accum(dst: EmergencyParts.PartAccum, src: EmergencyParts.PartAccum) -> void:
	if src == null or src.is_empty():
		return
	var offset: int = dst.verts.size()
	dst.verts.append_array(src.verts)
	dst.normals.append_array(src.normals)
	dst.uvs.append_array(src.uvs)
	dst.uv2s.append_array(src.uv2s)
	dst.colors.append_array(src.colors)
	for idx in src.indices:
		dst.indices.append(offset + idx)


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


static func add_wheel_arch_flares(
	acc: EmergencyParts.PartAccum,
	body_half_w: float,
	is_monster: bool = false,
	col: Color = Color.WHITE
) -> void:
	# Generous inner radius clears steered front wheels (up to +/-0.45 rad).
	var scale_w: float = 1.38 if is_monster else 1.0
	var f_inner: float = 0.184 * scale_w
	var f_outer: float = 0.224 * scale_w
	var r_inner: float = 0.194 * scale_w
	var r_outer: float = 0.236 * scale_w
	var fy: float = 0.225 if is_monster else 0.165
	var ry: float = 0.235 if is_monster else 0.180
	var f_pts := _make_arch_profile(f_inner, f_outer, 78.0, 6)
	var r_pts := _make_arch_profile(r_inner, r_outer, 78.0, 6)
	var f_x: float = body_half_w + 0.014
	var flare_w: float = 0.078 if not is_monster else 0.095
	for side in [-1.0, 1.0]:
		acc.add_extruded_zy_profile(f_pts, flare_w, 0.010, col, Vector3(side * f_x, fy, 0.41))
		acc.add_extruded_zy_profile(r_pts, flare_w + 0.008, 0.010, col, Vector3(side * (f_x + 0.006), ry, -0.40))


static func _add_sport_underbody_and_fenders(b: EmergencyParts.ChassisBuckets, body_width: float) -> void:
	var hw := b.hardware
	# Keep rocker skirt clear of steered front wheels (z in [-0.20..0.22]) and stepped non-coplanar.
	hw.add_box(Vector3(0.0, 0.127, 0.01), Vector3(body_width + 0.036, 0.068, 0.42), EmergencyParts.COL_CHROME)
	hw.add_box(Vector3(0.0, 0.114, 0.0), Vector3(body_width - 0.06, 0.056, 1.26), EmergencyParts.COL_DARK_TRIM)
	# Front splitter with upturned aero end-canards.
	hw.add_box(Vector3(0.0, 0.095, 0.625), Vector3(body_width + 0.09, 0.032, 0.16), EmergencyParts.COL_DARK_TRIM)
	hw.add_box(Vector3(0.0, 0.152, 0.676), Vector3(body_width * 0.60, 0.052, 0.036), EmergencyParts.COL_DARK_TRIM)
	# Rear diffuser + 3 vertical aero strakes.
	hw.add_box(Vector3(0.0, 0.108, -0.625), Vector3(body_width + 0.02, 0.056, 0.14), EmergencyParts.COL_DARK_TRIM)
	for sx in [-0.14, 0.0, 0.14]:
		hw.add_box(Vector3(sx, 0.102, -0.672), Vector3(0.020, 0.062, 0.075), EmergencyParts.COL_DARK_TRIM)

	var ex_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		# Front splitter side endplates.
		hw.add_box(Vector3(side * (body_width * 0.5 + 0.048), 0.122, 0.635), Vector3(0.018, 0.064, 0.12), EmergencyParts.COL_DARK_TRIM)
		# Dual chrome exhaust tips with dark inner ports.
		ex_xf.origin = Vector3(side * 0.14, 0.112, -0.684)
		hw.add_cylinder(0.034, 0.034, 0.11, 10, EmergencyParts.COL_CHROME, ex_xf)
		ex_xf.origin = Vector3(side * 0.14, 0.112, -0.735)
		hw.add_cylinder(0.022, 0.022, 0.018, 8, EmergencyParts.COL_DARK_TRIM, ex_xf)
		# Aerodynamic side mirrors on stalks.
		hw.add_box(Vector3(side * (body_width * 0.5 + 0.022), 0.322, 0.18), Vector3(0.042, 0.016, 0.024), EmergencyParts.COL_DARK_TRIM)
		b.paint.add_box(Vector3(side * (body_width * 0.5 + 0.048), 0.335, 0.175), Vector3(0.056, 0.032, 0.048), Color.WHITE)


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

	var pillar_side_x: float = cabin_w * 0.5 - 0.004
	for side in [-1.0, 1.0]:
		var a_xf := Transform3D(Basis(Vector3.RIGHT, -a_rot_x), Vector3(side * pillar_side_x, 0.385, a_z))
		b.paint.add_box(Vector3.ZERO, Vector3(0.026, 0.23, 0.028), Color.WHITE, a_xf)
		var c_xf := Transform3D(Basis(Vector3.RIGHT, -c_rot_x), Vector3(side * pillar_side_x, 0.385, c_z))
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

	# Signature twin ribbed supercharger blowers, triple-port scoops, side pipes, and rear louvers.
	var scoop_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		# Ribbed supercharger block + dark pulley snout.
		b.hardware.add_box(Vector3(side * 0.145, 0.33, 0.34), Vector3(0.132, 0.126, 0.32), EmergencyParts.COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.145, 0.34, 0.34), Vector3(0.146, 0.022, 0.28), EmergencyParts.COL_CHROME)
		b.hardware.add_box(Vector3(side * 0.145, 0.30, 0.34), Vector3(0.146, 0.022, 0.28), EmergencyParts.COL_CHROME)
		scoop_xf.origin = Vector3(side * 0.145, 0.388, 0.46)
		b.accent.add_cylinder(0.044, 0.052, 0.11, 10, Color.WHITE, scoop_xf, ACCENT_UV)
		b.hardware.add_box(Vector3(side * 0.145, 0.388, 0.514), Vector3(0.072, 0.042, 0.016), EmergencyParts.COL_DARK_TRIM)
		# Classic hot-rod side-exit chrome exhaust pipes along lower rockers.
		scoop_xf.origin = Vector3(side * 0.305, 0.138, 0.0)
		b.hardware.add_cylinder(0.026, 0.026, 0.56, 10, EmergencyParts.COL_CHROME, scoop_xf)
		# Raised front fender haunches framing the blowers.
		b.paint.add_box(Vector3(side * 0.238, 0.292, 0.39), Vector3(0.062, 0.042, 0.36), Color.WHITE)
	# Rear deck slats/louvers.
	for l_idx in range(4):
		var lz: float = -0.54 - float(l_idx) * 0.026
		b.hardware.add_box(Vector3(0.0, 0.308, lz), Vector3(0.32, 0.012, 0.018), EmergencyParts.COL_DARK_TRIM)
	# Rear center trim bar between split taillights.
	b.hardware.add_box(Vector3(0.0, 0.23, -0.660), Vector3(0.22, 0.048, 0.028), EmergencyParts.COL_DARK_TRIM)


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
	_add_sport_cabin(b, cabin_pts, 0.40, 0.495, -0.10, 0.34, 0.20, 0.88, -0.41, -0.96, -0.10)

	# Signature dorsal shark fin, roof air snorkel, sculpted sidepods, and swan-neck prototype wing.
	b.accent.add_box(Vector3(0.0, 0.42, -0.44), Vector3(0.028, 0.135, 0.28), Color.WHITE, Transform3D.IDENTITY, ACCENT_UV)
	b.hardware.add_box(Vector3(0.0, 0.525, -0.14), Vector3(0.095, 0.048, 0.14), EmergencyParts.COL_DARK_TRIM)
	var wing_xf := Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, 0.415, -0.605))
	b.hardware.add_box(Vector3.ZERO, Vector3(0.64, 0.030, 0.155), EmergencyParts.COL_DARK_TRIM, wing_xf)
	for side in [-1.0, 1.0]:
		# Sculpted sidepod air intakes & accent aero blades (stepped +8mm proud to avoid z-fighting).
		b.hardware.add_box(Vector3(side * 0.285, 0.215, 0.08), Vector3(0.052, 0.098, 0.26), EmergencyParts.COL_DARK_TRIM)
		b.accent.add_box(Vector3(side * 0.308, 0.215, 0.18), Vector3(0.022, 0.082, 0.078), Color.WHITE, Transform3D.IDENTITY, ACCENT_UV)
		# Swan-neck uprights + sculpted wing endplates.
		b.hardware.add_box(Vector3(side * 0.16, 0.365, -0.575), Vector3(0.026, 0.14, 0.075), EmergencyParts.COL_CHROME)
		b.accent.add_box(Vector3(side * 0.328, 0.415, -0.605), Vector3(0.022, 0.115, 0.185), Color.WHITE, Transform3D.IDENTITY, ACCENT_UV)
		# Rear aero deck ribs.
		b.hardware.add_box(Vector3(side * 0.14, 0.325, -0.44), Vector3(0.022, 0.022, 0.24), EmergencyParts.COL_DARK_TRIM)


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

	# Flared rally wheel-arch flares, hood extraction vent, roof 4-lamp light pod, and rear roll-cage.
	add_wheel_arch_flares(b.hardware, 0.29, false, EmergencyParts.COL_DARK_TRIM)
	b.hardware.add_box(Vector3(0.0, 0.312, 0.38), Vector3(0.24, 0.022, 0.14), EmergencyParts.COL_DARK_TRIM)
	b.hardware.add_box(Vector3(0.0, 0.568, 0.132), Vector3(0.42, 0.062, 0.055), EmergencyParts.COL_CHROME)
	var wing_xf := Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.0, 0.535, -0.58))
	b.accent.add_box(Vector3.ZERO, Vector3(0.67, 0.036, 0.175), Color.WHITE, wing_xf, ACCENT_UV)
	b.hardware.add_box(Vector3(0.0, 0.562, -0.24), Vector3(0.16, 0.052, 0.13), EmergencyParts.COL_DARK_TRIM)
	b.hardware.add_box(Vector3(0.0, 0.23, -0.660), Vector3(0.22, 0.048, 0.028), EmergencyParts.COL_DARK_TRIM)
	var cage_xf := Transform3D(Basis(Vector3.RIGHT, 0.58), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.22, 0.42, -0.56), Vector3(0.035, 0.18, 0.07), EmergencyParts.COL_DARK_TRIM)
		b.paint.add_box(Vector3(side * 0.335, 0.525, -0.58), Vector3(0.026, 0.138, 0.195), Color.WHITE)
		# Visible rally rear roll-cage diagonal truss bars.
		cage_xf.origin = Vector3(side * 0.16, 0.43, -0.34)
		b.hardware.add_cylinder(0.014, 0.014, 0.28, 6, EmergencyParts.COL_CHROME, cage_xf)


static func _build_viviva_auto_parts(b: EmergencyParts.ChassisBuckets) -> void:
	VivivaAutoBuilder.build_viviva_auto(b)


static func _build_santa_camper_parts(b: EmergencyParts.ChassisBuckets) -> void:
	var roof_info: Dictionary = SantaCamperBuilder.build_santa_camper(b)
	var roof_y: float = float(roof_info["y"])
	var roof_z: float = float(roof_info["z"])
	b.sunroof.add_box(Vector3(0.0, roof_y + 0.008, roof_z), Vector3(0.28, 0.014, 0.20), EmergencyParts.COL_DARK_TRIM)
	b.sunroof.add_box(Vector3(0.0, roof_y + 0.012, roof_z), Vector3(0.22, 0.018, 0.16), EmergencyParts.COL_GLASS)


static func get_wheel_mesh() -> ArrayMesh:
	if _wheel_mesh != null:
		return _wheel_mesh

	# Smooth 24-segment single-surface wheel with beveled tire shoulders, deepened metallic dish lip,
	# raised hub boss, and radial UV2 disc coords for 4 procedural rim styles in 1 pack-wide draw call.
	# Axis is local X (outer face faces +X; right-side wheels are flipped 180 deg around Y).
	var acc := EmergencyParts.PartAccum.new()
	const SEGS: int = 24
	const R_TIRE: float = 0.165
	const R_SHOULDER: float = 0.156
	const R_RIM: float = 0.112
	const HALF_W: float = 0.056
	const OUTER_W: float = 0.064
	const RIM_LIP_X: float = 0.067
	const RIM_FACE_X: float = 0.054

	# 1. Tire tread barrel (UV.x = 0.0, UV.y = angle wrap for procedural tread, UV2 = ZERO).
	var tread_start: int = acc.verts.size()
	for i in range(SEGS + 1):
		var v_ang: float = float(i) / float(SEGS)
		var ang: float = v_ang * TAU
		var cy: float = cos(ang)
		var sz: float = sin(ang)
		var n := Vector3(0.0, cy, sz)
		acc.push_vertex(Vector3(-HALF_W, cy * R_TIRE, sz * R_TIRE), n, Vector2(0.0, v_ang), Color.WHITE, Vector2.ZERO)
		acc.push_vertex(Vector3(HALF_W, cy * R_TIRE, sz * R_TIRE), n, Vector2(0.0, v_ang), Color.WHITE, Vector2.ZERO)
	for i in range(SEGS):
		var b: int = tread_start + i * 2
		acc.push_tri_oriented(b, b + 2, b + 3, acc.normals[b])
		acc.push_tri_oriented(b, b + 3, b + 1, acc.normals[b])

	# 1b. Beveled tire shoulder rings between tread and sidewall.
	for side_sign in [1.0, -1.0]:
		var sh_start: int = acc.verts.size()
		for i in range(SEGS + 1):
			var v_ang: float = float(i) / float(SEGS)
			var ang: float = v_ang * TAU
			var cy: float = cos(ang)
			var sz: float = sin(ang)
			var sn := Vector3(side_sign * 0.58, cy * 0.81, sz * 0.81).normalized()
			acc.push_vertex(Vector3(side_sign * HALF_W, cy * R_TIRE, sz * R_TIRE), sn, Vector2(0.0, v_ang), Color.WHITE, Vector2.ZERO)
			acc.push_vertex(Vector3(side_sign * OUTER_W, cy * R_SHOULDER, sz * R_SHOULDER), sn, Vector2(0.0, v_ang), Color.WHITE, Vector2(cy * 0.96, sz * 0.96))
		for i in range(SEGS):
			var b: int = sh_start + i * 2
			acc.push_tri_oriented(b, b + 2, b + 3, acc.normals[b])
			acc.push_tri_oriented(b, b + 3, b + 1, acc.normals[b])

	# 2. Tire sidewalls (+X outer, -X inner) with normalized radial disc UV2.
	var r_inner_uv: float = R_RIM / R_TIRE
	for side_sign in [1.0, -1.0]:
		var sx: float = side_sign * OUTER_W
		var sn := Vector3(side_sign, 0.0, 0.0)
		var ring_start: int = acc.verts.size()
		for i in range(SEGS + 1):
			var ang: float = (float(i) / float(SEGS)) * TAU
			var cy: float = cos(ang)
			var sz: float = sin(ang)
			acc.push_vertex(Vector3(sx, cy * R_RIM, sz * R_RIM), sn, Vector2(0.0, 0.0), Color.WHITE, Vector2(cy * r_inner_uv, sz * r_inner_uv))
			acc.push_vertex(Vector3(sx, cy * R_SHOULDER, sz * R_SHOULDER), sn, Vector2(0.0, 0.0), Color.WHITE, Vector2(cy * 0.96, sz * 0.96))
		for i in range(SEGS):
			var b: int = ring_start + i * 2
			acc.push_tri_oriented(b, b + 2, b + 3, sn)
			acc.push_tri_oriented(b, b + 3, b + 1, sn)

	# 3. Deepened metallic outer rim lip bevel + concave rim face + center hub boss (+X outer, -X inner).
	for side_sign in [1.0, -1.0]:
		var sn := Vector3(side_sign, 0.0, 0.0)
		var lip_x: float = side_sign * RIM_LIP_X
		var face_x: float = side_sign * RIM_FACE_X

		var lip_start: int = acc.verts.size()
		for i in range(SEGS + 1):
			var ang: float = (float(i) / float(SEGS)) * TAU
			var cy: float = cos(ang)
			var sz: float = sin(ang)
			var ln := Vector3(side_sign * 0.80, -cy * 0.60, -sz * 0.60).normalized()
			acc.push_vertex(Vector3(lip_x, cy * R_RIM, sz * R_RIM), ln, Vector2(1.0, 0.0), Color.WHITE, Vector2(cy, sz))
			acc.push_vertex(Vector3(face_x, cy * R_RIM * 0.88, sz * R_RIM * 0.88), ln, Vector2(1.0, 0.0), Color.WHITE, Vector2(cy * 0.88, sz * 0.88))
		for i in range(SEGS):
			var b: int = lip_start + i * 2
			acc.push_tri_oriented(b, b + 2, b + 3, sn)
			acc.push_tri_oriented(b, b + 3, b + 1, sn)

		var c_idx: int = acc.push_vertex(Vector3(face_x + side_sign * 0.011, 0.0, 0.0), sn, Vector2(1.0, 0.0), Color.WHITE, Vector2.ZERO)
		var disc_start: int = acc.verts.size()
		for i in range(SEGS + 1):
			var ang: float = (float(i) / float(SEGS)) * TAU
			var cy: float = cos(ang)
			var sz: float = sin(ang)
			acc.push_vertex(Vector3(face_x, cy * R_RIM * 0.88, sz * R_RIM * 0.88), sn, Vector2(1.0, 0.0), Color.WHITE, Vector2(cy * 0.88, sz * 0.88))
		for i in range(SEGS):
			acc.push_tri_oriented(c_idx, disc_start + i, disc_start + i + 1, sn)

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


static func _append_open_flame_cone(
	acc: EmergencyParts.PartAccum,
	x_offset: float,
	r_base: float,
	r_tip: float,
	length: float,
	segs: int,
	col: Color
) -> void:
	var start: int = acc.verts.size()
	for i in range(segs + 1):
		var u: float = float(i) / float(segs)
		var ang: float = u * TAU
		var ca: float = cos(ang)
		var sa: float = sin(ang)
		var n := Vector3(ca, sa, 0.0).normalized()
		acc.push_vertex(Vector3(x_offset + ca * r_base, sa * r_base, 0.0), n, Vector2(u, 1.0), col)
		acc.push_vertex(Vector3(x_offset + ca * r_tip, sa * r_tip, -length), n, Vector2(u, 0.0), col)
	for i in range(segs):
		var b: int = start + i * 2
		acc.indices.append(b)
		acc.indices.append(b + 2)
		acc.indices.append(b + 3)
		acc.indices.append(b)
		acc.indices.append(b + 3)
		acc.indices.append(b + 1)


static func get_flame_mesh() -> ArrayMesh:
	if _flame_mesh != null:
		return _flame_mesh
	var acc := EmergencyParts.PartAccum.new()
	# Draw outer flame cones first so the inner cores render on top.
	for side_val in [-1.0, 1.0]:
		_append_open_flame_cone(acc, float(side_val) * 0.16, 0.068, 0.008, 0.62, 10, Color(0.28, 0.56, 0.88, 0.55))
	for side_val in [-1.0, 1.0]:
		_append_open_flame_cone(acc, float(side_val) * 0.16, 0.036, 0.004, 0.38, 10, Color(0.88, 0.94, 1.0, 0.62))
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


static func get_headlight_beam_mesh() -> ArrayMesh:
	if _headlight_beam_mesh != null:
		return _headlight_beam_mesh
	var acc := EmergencyParts.PartAccum.new()
	# Twin compact open 12-segment 3D volumetric headlight cones originating directly at the car lenses.
	const SEGS: int = 12
	const R0: float = 0.048
	const R1: float = 0.30
	for side_val in [-1.0, 1.0]:
		var side: float = float(side_val)
		var p0 := Vector3(side * 0.20, 0.20, 0.665)
		var p1 := Vector3(side * 0.24, 0.14, 2.75)
		var delta: Vector3 = p1 - p0
		var cone_len: float = delta.length()
		var axis: Vector3 = delta / cone_len
		var right_v: Vector3 = Vector3.UP.cross(axis).normalized()
		var up_v: Vector3 = axis.cross(right_v).normalized()
		var slope: float = (R1 - R0) / cone_len
		var ring_start: int = acc.verts.size()
		for i in range(SEGS + 1):
			var u: float = float(i) / float(SEGS)
			var ang: float = u * TAU
			var ca: float = cos(ang)
			var sa: float = sin(ang)
			var radial: Vector3 = right_v * ca + up_v * sa
			var nrm: Vector3 = (radial - axis * slope).normalized()
			acc.push_vertex(p0 + radial * R0, nrm, Vector2(u, 0.0), Color.WHITE)
			acc.push_vertex(p1 + radial * R1, nrm, Vector2(u, 1.0), Color.WHITE)
		for i in range(SEGS):
			var b: int = ring_start + i * 2
			acc.push_tri_oriented(b, b + 2, b + 3, acc.normals[b])
			acc.push_tri_oriented(b, b + 3, b + 1, acc.normals[b])
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_headlight_beam_mesh = mesh
	return _headlight_beam_mesh


static func get_siren_glow_mesh() -> ArrayMesh:
	if _siren_glow_mesh != null:
		return _siren_glow_mesh
	var acc := EmergencyParts.PartAccum.new()
	var hx: float = 1.80
	var hz: float = 1.60
	var i0: int = acc.push_vertex(Vector3(-hx, 0.045, -hz), Vector3.UP, Vector2(0.0, 1.0), Color.WHITE)
	var i1: int = acc.push_vertex(Vector3(hx, 0.045, -hz), Vector3.UP, Vector2(1.0, 1.0), Color.WHITE)
	var i2: int = acc.push_vertex(Vector3(hx, 0.045, hz), Vector3.UP, Vector2(1.0, 0.0), Color.WHITE)
	var i3: int = acc.push_vertex(Vector3(-hx, 0.045, hz), Vector3.UP, Vector2(0.0, 0.0), Color.WHITE)
	acc.indices.append(i0)
	acc.indices.append(i1)
	acc.indices.append(i2)
	acc.indices.append(i0)
	acc.indices.append(i2)
	acc.indices.append(i3)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_siren_glow_mesh = mesh
	return _siren_glow_mesh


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
