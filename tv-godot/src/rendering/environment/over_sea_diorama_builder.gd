class_name OverSeaDioramaBuilder extends RefCounted
## Procedural maritime diorama geometry builder for Over Sea:
## - 8 multi-tiered coastal/volcanic islands + 2 craggy sea-stacks ringing the horizon
## - Coastal headland with striped lighthouse, keeper's cottage & twin rotating beacon cones
## - Stylized sailboats (placed strictly clear of track & splash zone)
## - Layered cumulus cloud clusters & wheeling seagull silhouettes

const COL_FOAM := Color(0.92, 0.98, 1.0)
const COL_SAND := Color(0.89, 0.80, 0.60)
const COL_ROCK := Color(0.42, 0.41, 0.40)
const COL_ROCK_DARK := Color(0.30, 0.31, 0.33)
const COL_GRASS_A := Color(0.28, 0.56, 0.30)
const COL_GRASS_B := Color(0.35, 0.62, 0.32)
const COL_TREE_DARK := Color(0.18, 0.42, 0.24)
const COL_TREE_LIGHT := Color(0.25, 0.50, 0.28)
const COL_TRUNK := Color(0.38, 0.27, 0.18)

const COL_LH_WHITE := Color(0.94, 0.93, 0.90)
const COL_LH_RED := Color(0.82, 0.18, 0.16)
const COL_IRON := Color(0.16, 0.19, 0.24)

const BOAT_HULL_COLORS: Array[Color] = [
	Color(0.86, 0.24, 0.20),
	Color(0.18, 0.48, 0.78),
	Color(0.94, 0.72, 0.20),
	Color(0.22, 0.62, 0.48),
	Color(0.92, 0.46, 0.18),
]


static func compute_course_footprint(course: SimTypes.TrackCourseData) -> Dictionary:
	if course == null or course.samples.is_empty():
		return {"center": Vector3.ZERO, "radius": 120.0}
	var sum_x: float = 0.0
	var sum_z: float = 0.0
	var n: int = course.samples.size()
	var step: int = maxi(1, n / 64)
	var count: int = 0
	var i: int = 0
	while i < n:
		var s_pos: Vector3 = course.samples[i].pos
		sum_x += s_pos.x
		sum_z += s_pos.z
		count += 1
		i += step
	var cx: float = sum_x / float(maxi(1, count))
	var cz: float = sum_z / float(maxi(1, count))
	var max_r: float = 80.0
	i = 0
	while i < n:
		var p: Vector3 = course.samples[i].pos
		var d: float = Vector2(p.x - cx, p.z - cz).length()
		if d > max_r:
			max_r = d
		i += step
	return {"center": Vector3(cx, 0.0, cz), "radius": max_r}


static func build_coastal_islands_mesh(center: Vector3, safe_radius: float, ocean_y: float) -> ArrayMesh:
	var acc := EmergencyParts.PartAccum.new()
	var rng := DeterministicRng.new(31089)
	const ISLAND_COUNT: int = 8
	for i in range(ISLAND_COUNT):
		var ang: float = (float(i) / float(ISLAND_COUNT)) * TAU + (rng.next_float() - 0.5) * 0.28
		# Keep lighthouse headland sector (~0.62 rad) clear.
		if absf(wrapf(ang - 0.62, -PI, PI)) < 0.34:
			ang += 0.42
		var dist: float = safe_radius + 145.0 + rng.next_float() * 290.0
		var ix: float = center.x + cos(ang) * dist
		var iz: float = center.z + sin(ang) * dist
		var rad: float = 28.0 + rng.next_float() * 38.0
		var peak_h: float = 16.0 + rng.next_float() * 34.0
		_add_island(acc, Vector3(ix, ocean_y, iz), rad, peak_h, rng, i % 2 == 0)

	# 2 dramatic craggy sea-stacks.
	for s in range(2):
		var ang_s: float = -1.15 + float(s) * 2.45
		var dist_s: float = safe_radius + 135.0 + float(s) * 65.0
		var sx: float = center.x + cos(ang_s) * dist_s
		var sz: float = center.z + sin(ang_s) * dist_s
		acc.add_cylinder(16.0, 19.0, 0.4, 9, COL_FOAM, Transform3D(Basis.IDENTITY, Vector3(sx, ocean_y + 0.12, sz)))
		acc.add_cylinder(9.5, 14.5, 18.0, 8, COL_ROCK_DARK, Transform3D(Basis.IDENTITY, Vector3(sx, ocean_y + 9.0, sz)))
		acc.add_cylinder(4.2, 8.8, 16.0, 7, COL_ROCK, Transform3D(Basis.IDENTITY, Vector3(sx + 1.4, ocean_y + 24.0, sz - 0.8)))
		acc.add_cylinder(5.5, 6.2, 2.2, 7, COL_GRASS_A, Transform3D(Basis.IDENTITY, Vector3(sx + 1.4, ocean_y + 32.0, sz - 0.8)))

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func _add_island(
	acc: EmergencyParts.PartAccum,
	base: Vector3,
	rad: float,
	peak_h: float,
	rng: DeterministicRng,
	is_lush: bool
) -> void:
	# Shoreline foam skirt + sandy beach terrace.
	acc.add_cylinder(rad * 1.12, rad * 1.18, 0.35, 12, COL_FOAM, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 0.12, 0.0)))
	acc.add_cylinder(rad * 0.90, rad * 1.06, 3.2, 11, COL_SAND, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 1.6, 0.0)))
	# Lower rock cliff + lush green mid-slope.
	acc.add_cylinder(rad * 0.66, rad * 0.86, peak_h * 0.44, 10, COL_ROCK if is_lush else COL_ROCK_DARK, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 3.0 + peak_h * 0.22, 0.0)))
	acc.add_cylinder(rad * 0.46, rad * 0.64, peak_h * 0.34, 9, COL_GRASS_A if is_lush else COL_GRASS_B, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 3.0 + peak_h * 0.52, 0.0)))
	# Offset secondary crest/peak for organic silhouette.
	var ox: float = (rng.next_float() - 0.5) * rad * 0.36
	var oz: float = (rng.next_float() - 0.5) * rad * 0.36
	acc.add_cylinder(rad * 0.16, rad * 0.42, peak_h * 0.48, 8, COL_ROCK if not is_lush else COL_GRASS_B, Transform3D(Basis.IDENTITY, base + Vector3(ox, 3.0 + peak_h * 0.78, oz)))
	# Stylized coastal tree clusters along the mid-terrace.
	var tree_count: int = 5
	for t in range(tree_count):
		var ta: float = (float(t) / float(tree_count)) * TAU + rng.next_float() * 0.5
		var td: float = rad * (0.48 + rng.next_float() * 0.22)
		var tp := base + Vector3(cos(ta) * td, 3.2 + peak_h * 0.40, sin(ta) * td)
		acc.add_cylinder(0.8, 1.1, 4.5, 5, COL_TRUNK, Transform3D(Basis.IDENTITY, tp + Vector3(0.0, 2.2, 0.0)))
		acc.add_cylinder(0.4, 4.2, 9.0, 6, COL_TREE_DARK if (t % 2 == 0) else COL_TREE_LIGHT, Transform3D(Basis.IDENTITY, tp + Vector3(0.0, 6.8, 0.0)))


static func build_lighthouse_headland(center: Vector3, safe_radius: float, ocean_y: float) -> Dictionary:
	var dist: float = safe_radius + 175.0
	var base := Vector3(center.x + cos(0.62) * dist, ocean_y, center.z + sin(0.62) * dist)
	var acc := EmergencyParts.PartAccum.new()

	# Rocky headland promontory + foam collar + stone seawall.
	acc.add_cylinder(28.0, 31.0, 0.4, 12, COL_FOAM, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 0.14, 0.0)))
	acc.add_cylinder(21.0, 26.0, 7.0, 10, COL_ROCK_DARK, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 3.5, 0.0)))
	acc.add_cylinder(16.5, 20.5, 5.5, 10, COL_GRASS_A, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 9.5, 0.0)))
	acc.add_cylinder(12.2, 13.5, 2.2, 10, COL_ROCK, Transform3D(Basis.IDENTITY, base + Vector3(0.0, 13.2, 0.0)))

	# Tapered red-and-white striped lighthouse tower (~24m above plateau).
	var tower_y: float = base.y + 14.2
	for band in range(5):
		var t0: float = float(band) / 5.0
		var t1: float = float(band + 1) / 5.0
		var r_bot: float = lerpf(4.6, 2.8, t0)
		var r_top: float = lerpf(4.6, 2.8, t1)
		var bh: float = 4.6
		var col: Color = COL_LH_WHITE if (band % 2 == 0) else COL_LH_RED
		acc.add_cylinder(r_top, r_bot, bh, 12, col, Transform3D(Basis.IDENTITY, Vector3(base.x, tower_y + float(band) * bh + bh * 0.5, base.z)))

	var gallery_y: float = tower_y + 23.2
	# Dark iron gallery deck + railing + lantern cupola dome.
	acc.add_cylinder(3.8, 3.6, 0.9, 12, COL_IRON, Transform3D(Basis.IDENTITY, Vector3(base.x, gallery_y, base.z)))
	acc.add_cylinder(2.2, 2.2, 3.6, 10, Color(0.95, 0.92, 0.78), Transform3D(Basis.IDENTITY, Vector3(base.x, gallery_y + 2.2, base.z)))
	acc.add_cylinder(0.2, 2.9, 2.8, 12, COL_LH_RED, Transform3D(Basis.IDENTITY, Vector3(base.x, gallery_y + 5.2, base.z)))
	# 4 lantern mullions framing glass.
	for m in range(4):
		var ma: float = float(m) * PI * 0.5
		acc.add_box(Vector3(base.x + cos(ma) * 2.25, gallery_y + 2.2, base.z + sin(ma) * 2.25), Vector3(0.32, 3.8, 0.32), COL_IRON)

	# Keeper's cottage beside the tower.
	var cot_pos := Vector3(base.x + 8.0, base.y + 14.8, base.z - 4.2)
	acc.add_box(cot_pos, Vector3(7.4, 4.6, 5.2), COL_LH_WHITE)
	acc.add_box(cot_pos + Vector3(0.0, 3.1, 0.0), Vector3(8.2, 1.8, 5.9), COL_LH_RED)

	var static_mesh := ArrayMesh.new()
	acc.commit_to_mesh(static_mesh, null)

	# Beacon mesh: twin opposite open volumetric cones centered at local origin for smooth Y rotation.
	var b_acc := EmergencyParts.PartAccum.new()
	const SEGS: int = 12
	const R0: float = 1.1
	const R1: float = 10.5
	const REACH: float = 52.0
	for dir_val in [-1.0, 1.0]:
		var dir_x: float = float(dir_val)
		var p0 := Vector3(dir_x * 1.4, 0.0, 0.0)
		var p1 := Vector3(dir_x * REACH, -3.5, 0.0)
		var delta: Vector3 = p1 - p0
		var cone_len: float = delta.length()
		var axis: Vector3 = delta / cone_len
		var r_vec: Vector3 = Vector3.UP.cross(axis).normalized()
		var u_vec: Vector3 = axis.cross(r_vec).normalized()
		var slope: float = (R1 - R0) / cone_len
		var start_v: int = b_acc.verts.size()
		for i in range(SEGS + 1):
			var u: float = float(i) / float(SEGS)
			var ang: float = u * TAU
			var radial: Vector3 = r_vec * cos(ang) + u_vec * sin(ang)
			var nrm: Vector3 = (radial - axis * slope).normalized()
			b_acc.push_vertex(p0 + radial * R0, nrm, Vector2(u, 0.0), Color.WHITE)
			b_acc.push_vertex(p1 + radial * R1, nrm, Vector2(u, 1.0), Color.WHITE)
		for i in range(SEGS):
			var b: int = start_v + i * 2
			b_acc.push_tri_oriented(b, b + 2, b + 3, b_acc.normals[b])
			b_acc.push_tri_oriented(b, b + 3, b + 1, b_acc.normals[b])

	var beacon_mesh := ArrayMesh.new()
	b_acc.commit_to_mesh(beacon_mesh, null)

	return {
		"static_mesh": static_mesh,
		"beacon_mesh": beacon_mesh,
		"beacon_origin": Vector3(base.x, gallery_y + 2.2, base.z),
	}


static func build_sailboat_mesh() -> ArrayMesh:
	var acc := EmergencyParts.PartAccum.new()
	# Hull body + dark waterline + teak deck + cabin + mast + triangular mainsail & jib.
	var hull_pts := PackedVector2Array([
		Vector2(-3.2, 0.0),
		Vector2(2.4, 0.0),
		Vector2(3.5, 1.05),
		Vector2(2.6, 1.25),
		Vector2(-2.9, 1.20),
		Vector2(-3.4, 0.72),
	])
	acc.add_extruded_zy_profile(hull_pts, 2.2, 0.14, Color.WHITE)
	acc.add_box(Vector3(0.0, 1.24, -0.2), Vector3(1.85, 0.16, 5.2), Color(0.76, 0.58, 0.38))
	acc.add_box(Vector3(0.0, 1.56, -0.65), Vector3(1.35, 0.56, 2.1), COL_LH_WHITE)
	# Mast.
	acc.add_cylinder(0.09, 0.12, 7.6, 6, Color(0.88, 0.89, 0.92), Transform3D(Basis.IDENTITY, Vector3(0.0, 5.0, 0.45)))
	# Mainsail (aft of mast, subtle double-sided wedge) + jib (forward of mast).
	var sail_col := Color(0.98, 0.97, 0.95)
	var m_pts := PackedVector2Array([
		Vector2(0.32, 1.95),
		Vector2(-2.85, 1.95),
		Vector2(0.32, 8.6),
	])
	acc.add_extruded_zy_profile(m_pts, 0.12, 0.0, sail_col)
	var j_pts := PackedVector2Array([
		Vector2(0.58, 1.90),
		Vector2(3.05, 1.65),
		Vector2(0.58, 7.6),
	])
	acc.add_extruded_zy_profile(j_pts, 0.10, 0.0, sail_col.darkened(0.03))
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func generate_sailboat_placements(
	course: SimTypes.TrackCourseData,
	center: Vector3,
	safe_radius: float,
	ocean_y: float,
	splash_center: Vector3,
	splash_radius: float
) -> Array[Dictionary]:
	var rng := DeterministicRng.new(55213)
	var out: Array[Dictionary] = []
	var decimated_pts := PackedVector2Array()
	if course != null and not course.samples.is_empty():
		var step: int = maxi(1, course.samples.size() / 96)
		var i: int = 0
		while i < course.samples.size():
			var p: Vector3 = course.samples[i].pos
			decimated_pts.append(Vector2(p.x, p.z))
			i += step

	var attempts: int = 0
	while out.size() < 12 and attempts < 200:
		attempts += 1
		var ang: float = rng.next_float() * TAU
		var dist: float = 70.0 + rng.next_float() * maxf(180.0, safe_radius * 1.15)
		var bx: float = center.x + cos(ang) * dist
		var bz: float = center.z + sin(ang) * dist
		if Vector2(bx - splash_center.x, bz - splash_center.z).length() < splash_radius + 24.0:
			continue
		var clear_track: bool = true
		for pt in decimated_pts:
			if Vector2(bx - pt.x, bz - pt.y).length() < 38.0:
				clear_track = false
				break
		if not clear_track:
			continue
		out.append({
			"pos": Vector3(bx, ocean_y - 0.15, bz),
			"yaw": rng.next_float() * TAU,
			"scale": 0.9 + rng.next_float() * 0.55,
			"phase": rng.next_float() * TAU,
			"color": BOAT_HULL_COLORS[out.size() % BOAT_HULL_COLORS.size()],
		})
	return out


static func generate_endless_sailboat_placements(
	ocean_y: float,
	tile_size: float = 640.0,
	boat_count: int = 14
) -> Array[Dictionary]:
	var rng := DeterministicRng.new(55219)
	var out: Array[Dictionary] = []
	const GRID_SIDE: int = 4
	var cell_size: float = tile_size / float(GRID_SIDE)
	var half_tile: float = tile_size * 0.5
	var jitter: float = cell_size * 0.24
	var target_count: int = mini(boat_count, GRID_SIDE * GRID_SIDE)

	# Build stratified cells across [-half_tile, half_tile] so wrapped boats never clump.
	for gy in range(GRID_SIDE):
		for gx in range(GRID_SIDE):
			if out.size() >= target_count:
				break
			# Skip two opposite inner corners to break grid regularity.
			if (gx == 1 and gy == 1) or (gx == 2 and gy == 2):
				continue
			var cx: float = -half_tile + (float(gx) + 0.5) * cell_size
			var cz: float = -half_tile + (float(gy) + 0.5) * cell_size
			var bx: float = cx + (rng.next_float() * 2.0 - 1.0) * jitter
			var bz: float = cz + (rng.next_float() * 2.0 - 1.0) * jitter
			out.append({
				"pos": Vector3(bx, ocean_y - 0.15, bz),
				"yaw": rng.next_float() * TAU,
				"scale": 0.95 + rng.next_float() * 0.55,
				"phase": rng.next_float() * TAU,
				"color": BOAT_HULL_COLORS[out.size() % BOAT_HULL_COLORS.size()],
			})
	return out


static func generate_cloud_placements(
	total_count: int = 34,
	horizon_count: int = 20
) -> Array[Dictionary]:
	var rng := DeterministicRng.new(99107)
	var out: Array[Dictionary] = []
	var clamped_horizon: int = clampi(horizon_count, 1, maxi(1, total_count - 1))
	var upper_count: int = maxi(1, total_count - clamped_horizon)
	for i in range(total_count):
		var is_horizon_band: bool = i < clamped_horizon
		var ca: float
		var cd: float
		var cy: float
		var cs: float
		var c_scale: Vector3
		if is_horizon_band:
			ca = (float(i) / float(clamped_horizon)) * TAU + (rng.next_float() - 0.5) * 0.24
			cd = 420.0 + rng.next_float() * 460.0
			cy = 34.0 + rng.next_float() * 50.0
			cs = 1.55 + rng.next_float() * 1.95
			c_scale = Vector3(cs * 1.9, cs * 0.65, cs * 1.2)
		else:
			var ui: int = i - clamped_horizon
			ca = (float(ui) / float(upper_count)) * TAU + 0.17 + (rng.next_float() - 0.5) * 0.26
			cd = 340.0 + rng.next_float() * 440.0
			cy = 115.0 + rng.next_float() * 80.0
			cs = 1.6 + rng.next_float() * 2.2
			c_scale = Vector3(cs * 1.45, cs * 0.85, cs)
		out.append({
			"pos": Vector3(cos(ca) * cd, cy, sin(ca) * cd),
			"scale": c_scale,
			"yaw": rng.next_float() * TAU,
			"custom": Color(rng.next_float(), 0.65 + rng.next_float() * 0.7, rng.next_float(), 0.0),
		})
	return out


static func build_cloud_cluster_mesh() -> ArrayMesh:
	var acc := EmergencyParts.PartAccum.new()
	var puffs: Array[Vector4] = [
		Vector4(0.0, 2.0, 0.0, 14.0),
		Vector4(-12.0, 0.0, 2.0, 10.5),
		Vector4(13.0, 0.5, -2.0, 11.0),
		Vector4(-5.5, 6.2, -2.5, 9.5),
		Vector4(6.5, 5.5, 2.2, 8.8),
	]
	for pf in puffs:
		var r: float = pf.w
		acc.add_cylinder(r * 0.85, r, r * 0.65, 8, Color.WHITE, Transform3D(Basis.IDENTITY, Vector3(pf.x, pf.y, pf.z)))
		acc.add_cylinder(r * 0.52, r * 0.85, r * 0.42, 8, Color.WHITE, Transform3D(Basis.IDENTITY, Vector3(pf.x, pf.y + r * 0.50, pf.z)))
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_seagull_mesh() -> ArrayMesh:
	var acc := EmergencyParts.PartAccum.new()
	var white := Color(0.95, 0.96, 0.98)
	# Swept V-wing silhouette (compact 2-wing + tiny tail).
	var l_xf := Transform3D(Basis(Vector3.FORWARD, 0.28) * Basis(Vector3.UP, -0.22), Vector3(-0.75, 0.16, -0.08))
	var r_xf := Transform3D(Basis(Vector3.FORWARD, -0.28) * Basis(Vector3.UP, 0.22), Vector3(0.75, 0.16, -0.08))
	acc.add_box(Vector3.ZERO, Vector3(1.5, 0.08, 0.32), white, l_xf)
	acc.add_box(Vector3.ZERO, Vector3(1.5, 0.08, 0.32), white, r_xf)
	acc.add_box(Vector3(0.0, 0.0, 0.0), Vector3(0.22, 0.16, 0.72), white)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh
