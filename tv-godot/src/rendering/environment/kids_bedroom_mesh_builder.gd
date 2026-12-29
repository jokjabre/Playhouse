class_name KidsBedroomMeshBuilder extends RefCounted
## Modular procedural 3D geometry builder for the enclosed "kids-bedroom" stage.
## Reads all spatial coordinates directly from KidsBedroomBlueprint so rendered
## furniture, window aperture, and the permanent East-wall Collector Shelf match
## collision volumes and ScriptedSlotFinale.compute_slot_transform() 1:1.

# Palette anchors (slightly lower saturation & deeper value than track/cars so racers always pop first)
const COL_WALL_CREAM := Color(0.845, 0.795, 0.725)
const COL_WALL_ACCENT := Color(0.755, 0.710, 0.650)
const COL_TRIM_WHITE := Color(0.910, 0.890, 0.855)
const COL_CEILING := Color(0.865, 0.845, 0.810)
const COL_FLOOR_OAK_A := Color(0.625, 0.425, 0.250)
const COL_FLOOR_OAK_B := Color(0.575, 0.382, 0.222)
const COL_FLOOR_OAK_C := Color(0.665, 0.460, 0.278)
const COL_RUG_BLUE := Color(0.185, 0.415, 0.640)
const COL_RUG_GOLD := Color(0.785, 0.555, 0.180)
const COL_RUG_CORAL := Color(0.725, 0.295, 0.215)
const COL_RUG_CREAM := Color(0.825, 0.785, 0.720)

const COL_BIRCH := Color(0.855, 0.725, 0.555)
const COL_BIRCH_DARK := Color(0.690, 0.560, 0.400)
const COL_PAINTED_WHITE := Color(0.935, 0.920, 0.895)
const COL_QUILT_DENIM := Color(0.285, 0.440, 0.635)
const COL_QUILT_TERRA := Color(0.785, 0.405, 0.295)
const COL_QUILT_STRIPE := Color(0.920, 0.865, 0.765)
const COL_PILLOW := Color(0.965, 0.955, 0.935)
const COL_DARK_METAL := Color(0.240, 0.275, 0.335)
const COL_MONITOR_SCREEN := Color(0.145, 0.205, 0.295)

const COL_SHELF_FRAME := Color(0.24, 0.29, 0.37)
const COL_SHELF_FRAME_NIGHT := Color(0.13, 0.16, 0.24)
const COL_SHELF_DECK := Color(0.37, 0.43, 0.52)
const COL_SHELF_DECK_NIGHT := Color(0.22, 0.26, 0.35)
const COL_SHELF_ACCENT := Color(0.95, 0.44, 0.12)
const COL_SHELF_LED := Color(0.30, 0.84, 1.0)

const COL_EXT_GRASS := Color(0.37, 0.61, 0.35)
const COL_EXT_HILL := Color(0.31, 0.52, 0.33)
const COL_EXT_TRUNK := Color(0.38, 0.27, 0.19)
const COL_EXT_TREE_A := Color(0.29, 0.54, 0.30)
const COL_EXT_TREE_B := Color(0.36, 0.62, 0.34)
const COL_EXT_HOUSE := Color(0.76, 0.69, 0.60)
const COL_EXT_HOUSE_B := Color(0.67, 0.72, 0.78)
const COL_EXT_ROOF := Color(0.49, 0.30, 0.25)


## Builds the single merged inward-facing room shell (4 walls with framed -Z double-casement
## window aperture, mullions, sill, ceiling, crown molding, baseboards, planked honey-oak floor,
## and woven color-block play rug).
static func build_room_shell_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lo: Vector3 = KidsBedroomBlueprint.ROOM_MIN
	var hi: Vector3 = lo + KidsBedroomBlueprint.ROOM_SIZE
	var wx0: float = KidsBedroomBlueprint.WINDOW_MIN_X
	var wx1: float = KidsBedroomBlueprint.WINDOW_MAX_X
	var wy0: float = KidsBedroomBlueprint.WINDOW_MIN_Y
	var wy1: float = KidsBedroomBlueprint.WINDOW_MAX_Y

	# Inward-facing ceiling (+Y -> normal -Y)
	_append_oriented_quad(
		st,
		Vector3(lo.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, hi.z),
		Vector3(lo.x, hi.y, hi.z),
		Vector3.DOWN,
		COL_CEILING
	)

	# 4 inward-facing walls:
	# South wall (+Z, normal -Z)
	_append_oriented_quad(
		st,
		Vector3(lo.x, lo.y, hi.z),
		Vector3(hi.x, lo.y, hi.z),
		Vector3(hi.x, hi.y, hi.z),
		Vector3(lo.x, hi.y, hi.z),
		Vector3.FORWARD,
		COL_WALL_CREAM
	)
	# West wall (-X, normal +X)
	_append_oriented_quad(
		st,
		Vector3(lo.x, lo.y, lo.z),
		Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, hi.z),
		Vector3(lo.x, hi.y, lo.z),
		Vector3.RIGHT,
		COL_WALL_ACCENT
	)
	# East wall (+X, normal -X)
	_append_oriented_quad(
		st,
		Vector3(hi.x, lo.y, hi.z),
		Vector3(hi.x, lo.y, lo.z),
		Vector3(hi.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, hi.z),
		Vector3.LEFT,
		COL_WALL_CREAM
	)
	# North window wall (-Z, normal +Z): 4 panels framing true open aperture
	_append_oriented_quad(st, Vector3(lo.x, lo.y, lo.z), Vector3(wx0, lo.y, lo.z), Vector3(wx0, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z), Vector3.BACK, COL_WALL_CREAM)
	_append_oriented_quad(st, Vector3(wx1, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(wx1, hi.y, lo.z), Vector3.BACK, COL_WALL_CREAM)
	_append_oriented_quad(st, Vector3(wx0, lo.y, lo.z), Vector3(wx1, lo.y, lo.z), Vector3(wx1, wy0, lo.z), Vector3(wx0, wy0, lo.z), Vector3.BACK, COL_WALL_CREAM)
	_append_oriented_quad(st, Vector3(wx0, wy1, lo.z), Vector3(wx1, wy1, lo.z), Vector3(wx1, hi.y, lo.z), Vector3(wx0, hi.y, lo.z), Vector3.BACK, COL_WALL_CREAM)

	# Soft lower wainscot band along walls for depth & scale cues
	_append_wainscot_and_trim(st, lo, hi, wx0, wx1)

	# Double-casement window frame, deep interior sill, and mullions (casts crisp shadow grid!)
	_append_window_frame(st, lo.z, wx0, wx1, wy0, wy1)

	return st.commit()


## Separate planked honey-oak hardwood floor mesh (material_style = 1.0 in world_prop.gdshader).
static func build_hardwood_floor_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo: Vector3 = KidsBedroomBlueprint.ROOM_MIN
	var hi: Vector3 = lo + KidsBedroomBlueprint.ROOM_SIZE
	_append_planked_floor(st, lo, hi)
	return st.commit()


## Separate woven color-block play rug mesh with edge fringes (material_style = 2.0).
static func build_play_rug_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_play_rug(st)
	# Soft woven cream fringe tassels along the -Z and +Z rug ends.
	for fx in range(13):
		var x_pos: float = -10.8 + float(fx) * 2.15
		_append_oriented_quad(st, Vector3(x_pos - 0.35, 0.032, -19.2), Vector3(x_pos + 0.35, 0.032, -19.2), Vector3(x_pos + 0.35, 0.032, -18.0), Vector3(x_pos - 0.35, 0.032, -18.0), Vector3.UP, COL_RUG_CREAM)
		_append_oriented_quad(st, Vector3(x_pos - 0.35, 0.032, 16.0), Vector3(x_pos + 0.35, 0.032, 16.0), Vector3(x_pos + 0.35, 0.032, 17.2), Vector3(x_pos - 0.35, 0.032, 17.2), Vector3.UP, COL_RUG_CREAM)
	return st.commit()


static func _append_wainscot_and_trim(
	st: SurfaceTool,
	lo: Vector3,
	hi: Vector3,
	wx0: float,
	wx1: float
) -> void:
	const BASE_H: float = 1.6
	const BASE_D: float = 0.45
	const CROWN_H: float = 1.1
	const CROWN_D: float = 0.55
	var room_w: float = hi.x - lo.x
	var room_d: float = hi.z - lo.z

	# Baseboards around all 4 walls
	_append_box(st, Vector3(0.0, BASE_H * 0.5, hi.z - BASE_D * 0.5), Vector3(room_w, BASE_H, BASE_D), COL_TRIM_WHITE)
	_append_box(st, Vector3(0.0, BASE_H * 0.5, lo.z + BASE_D * 0.5), Vector3(room_w, BASE_H, BASE_D), COL_TRIM_WHITE)
	_append_box(st, Vector3(lo.x + BASE_D * 0.5, BASE_H * 0.5, 0.0), Vector3(BASE_D, BASE_H, room_d), COL_TRIM_WHITE)
	_append_box(st, Vector3(hi.x - BASE_D * 0.5, BASE_H * 0.5, 0.0), Vector3(BASE_D, BASE_H, room_d), COL_TRIM_WHITE)

	# Subtle crown molding along ceiling perimeter
	_append_box(st, Vector3(0.0, hi.y - CROWN_H * 0.5, hi.z - CROWN_D * 0.5), Vector3(room_w, CROWN_H, CROWN_D), COL_TRIM_WHITE)
	_append_box(st, Vector3(0.0, hi.y - CROWN_H * 0.5, lo.z + CROWN_D * 0.5), Vector3(room_w, CROWN_H, CROWN_D), COL_TRIM_WHITE)
	_append_box(st, Vector3(lo.x + CROWN_D * 0.5, hi.y - CROWN_H * 0.5, 0.0), Vector3(CROWN_D, CROWN_H, room_d), COL_TRIM_WHITE)
	_append_box(st, Vector3(hi.x - CROWN_D * 0.5, hi.y - CROWN_H * 0.5, 0.0), Vector3(CROWN_D, CROWN_H, room_d), COL_TRIM_WHITE)

	# Chair-rail accent stripe along non-window walls at y = 10.5
	var rail_col := Color(0.98, 0.96, 0.92)
	_append_box(st, Vector3(0.0, 10.5, hi.z - 0.25), Vector3(room_w, 0.65, 0.5), rail_col)
	_append_box(st, Vector3(lo.x + 0.25, 10.5, 0.0), Vector3(0.5, 0.65, room_d), rail_col)
	_append_box(st, Vector3(hi.x - 0.25, 10.5, 0.0), Vector3(0.5, 0.65, room_d), rail_col)
	_append_box(st, Vector3((lo.x + wx0) * 0.5, 10.5, lo.z + 0.25), Vector3(wx0 - lo.x, 0.65, 0.5), rail_col)
	_append_box(st, Vector3((wx1 + hi.x) * 0.5, 10.5, lo.z + 0.25), Vector3(hi.x - wx1, 0.65, 0.5), rail_col)


static func _append_window_frame(
	st: SurfaceTool,
	wall_z: float,
	wx0: float,
	wx1: float,
	wy0: float,
	wy1: float
) -> void:
	var win_w: float = wx1 - wx0
	var win_h: float = wy1 - wy0
	var mid_x: float = (wx0 + wx1) * 0.5
	var mid_y: float = (wy0 + wy1) * 0.5
	var frame_t: float = 1.6
	var frame_d: float = 2.6
	var z_mid: float = wall_z + 0.65

	# Outer casing (top, bottom sill protruding inward, left, right)
	_append_box(st, Vector3(mid_x, wy1 + frame_t * 0.45, z_mid), Vector3(win_w + frame_t * 2.2, frame_t, frame_d), COL_TRIM_WHITE)
	_append_box(st, Vector3(mid_x, wy0 - frame_t * 0.42, wall_z + 1.35), Vector3(win_w + frame_t * 2.8, frame_t * 0.95, 3.8), COL_TRIM_WHITE)
	_append_box(st, Vector3(wx0 - frame_t * 0.45, mid_y, z_mid), Vector3(frame_t, win_h + frame_t * 0.2, frame_d), COL_TRIM_WHITE)
	_append_box(st, Vector3(wx1 + frame_t * 0.45, mid_y, z_mid), Vector3(frame_t, win_h + frame_t * 0.2, frame_d), COL_TRIM_WHITE)

	# Double-casement central vertical divider + side mullions + horizontal transom
	_append_box(st, Vector3(mid_x, mid_y, wall_z + 0.35), Vector3(1.4, win_h, 1.8), COL_TRIM_WHITE)
	_append_box(st, Vector3(mid_x - win_w * 0.25, mid_y, wall_z + 0.25), Vector3(0.6, win_h, 1.0), COL_TRIM_WHITE)
	_append_box(st, Vector3(mid_x + win_w * 0.25, mid_y, wall_z + 0.25), Vector3(0.6, win_h, 1.0), COL_TRIM_WHITE)
	_append_box(st, Vector3(mid_x, mid_y + 1.0, wall_z + 0.25), Vector3(win_w, 0.75, 1.1), COL_TRIM_WHITE)

	# Soft sky-blue & mustard side curtain panels framing the left/right edges of the window
	var curtain_col := Color(0.415, 0.615, 0.795)
	var curtain_fold := Color(0.355, 0.545, 0.725)
	var curtain_rod := Color(0.76, 0.64, 0.46)
	_append_box(st, Vector3(mid_x, wy1 + 2.5, wall_z + 2.2), Vector3(win_w + 13.0, 0.7, 0.7), curtain_rod)
	for side_s in [-1.0, 1.0]:
		var cx: float = (wx0 - 2.6) if side_s < 0.0 else (wx1 + 2.6)
		_append_box(st, Vector3(cx, mid_y - 1.5, wall_z + 2.2), Vector3(4.8, win_h + 7.5, 1.1), curtain_col)
		_append_box(st, Vector3(cx + side_s * 1.4, mid_y - 1.5, wall_z + 2.65), Vector3(1.5, win_h + 7.5, 0.6), curtain_fold)


static func _append_planked_floor(st: SurfaceTool, lo: Vector3, hi: Vector3) -> void:
	var plank_count_z: int = 10
	var z_step: float = (hi.z - lo.z) / float(plank_count_z)
	var room_w: float = hi.x - lo.x
	for iz in range(plank_count_z):
		var z0: float = lo.z + float(iz) * z_step
		var z1: float = z0 + z_step
		var col: Color = COL_FLOOR_OAK_A if (iz % 3 == 0) else (COL_FLOOR_OAK_B if (iz % 3 == 1) else COL_FLOOR_OAK_C)
		var split_x: float = lerpf(lo.x + 18.0, hi.x - 18.0, float((iz * 37) % 100) / 100.0)
		_append_oriented_quad(
			st,
			Vector3(lo.x, 0.0, z0),
			Vector3(split_x, 0.0, z0),
			Vector3(split_x, 0.0, z1),
			Vector3(lo.x, 0.0, z1),
			Vector3.UP,
			col
		)
		var alt_col: Color = col.lightened(0.05) if (iz % 2 == 0) else col.darkened(0.05)
		_append_oriented_quad(
			st,
			Vector3(split_x, 0.0, z0),
			Vector3(hi.x, 0.0, z0),
			Vector3(hi.x, 0.0, z1),
			Vector3(split_x, 0.0, z1),
			Vector3.UP,
			alt_col
		)
	# Subtle plank seam center line along X
	for ix in range(1, 5):
		var x_pos: float = lo.x + room_w * (float(ix) / 5.0)
		_append_oriented_quad(
			st,
			Vector3(x_pos - 0.08, 0.004, lo.z),
			Vector3(x_pos + 0.08, 0.004, lo.z),
			Vector3(x_pos + 0.08, 0.004, hi.z),
			Vector3(x_pos - 0.08, 0.004, hi.z),
			Vector3.UP,
			COL_FLOOR_OAK_B.darkened(0.22)
		)


static func _append_play_rug(st: SurfaceTool) -> void:
	var rug_y: float = 0.03
	var r_x0: float = -12.0
	var r_x1: float = 16.0
	var r_z0: float = -18.0
	var r_z1: float = 16.0

	# Cream outer border
	_append_oriented_quad(st, Vector3(r_x0, rug_y, r_z0), Vector3(r_x1, rug_y, r_z0), Vector3(r_x1, rug_y, r_z1), Vector3(r_x0, rug_y, r_z1), Vector3.UP, COL_RUG_CREAM)

	# Color-block inner panels
	var ry: float = rug_y + 0.015
	_append_oriented_quad(st, Vector3(r_x0 + 1.8, ry, r_z0 + 1.8), Vector3(1.5, ry, r_z0 + 1.8), Vector3(1.5, ry, 2.0), Vector3(r_x0 + 1.8, ry, 2.0), Vector3.UP, COL_RUG_BLUE)
	_append_oriented_quad(st, Vector3(2.2, ry, r_z0 + 1.8), Vector3(r_x1 - 1.8, ry, r_z0 + 1.8), Vector3(r_x1 - 1.8, ry, -1.5), Vector3(2.2, ry, -1.5), Vector3.UP, COL_RUG_GOLD)
	_append_oriented_quad(st, Vector3(r_x0 + 1.8, ry, 2.8), Vector3(6.5, ry, 2.8), Vector3(6.5, ry, r_z1 - 1.8), Vector3(r_x0 + 1.8, ry, r_z1 - 1.8), Vector3.UP, COL_RUG_CORAL)
	_append_oriented_quad(st, Vector3(7.3, ry, -0.7), Vector3(r_x1 - 1.8, ry, -0.7), Vector3(r_x1 - 1.8, ry, r_z1 - 1.8), Vector3(7.3, ry, r_z1 - 1.8), Vector3.UP, COL_RUG_BLUE.lightened(0.14))


## Builds stylized rolling backyard hills, trees, and distant roofline silhouettes
## outside the -Z window aperture framing the live SkyDome.
static func build_exterior_vista_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Ground lawn plane outside the window
	_append_oriented_quad(
		st,
		Vector3(-220.0, 2.0, -240.0),
		Vector3(220.0, 2.0, -240.0),
		Vector3(220.0, 2.0, -40.5),
		Vector3(-220.0, 2.0, -40.5),
		Vector3.UP,
		COL_EXT_GRASS
	)

	# Gentle distant backyard hills
	_append_box(st, Vector3(-42.0, 7.0, -108.0), Vector3(82.0, 14.0, 32.0), COL_EXT_HILL)
	_append_box(st, Vector3(34.0, 9.0, -118.0), Vector3(96.0, 18.0, 36.0), COL_EXT_HILL.lightened(0.06))
	_append_box(st, Vector3(0.0, 10.5, -148.0), Vector3(220.0, 22.0, 42.0), COL_EXT_HILL.darkened(0.08))

	# Stylized trees visible right through the window panes
	var trees: Array[Dictionary] = [
		{"x": -30.0, "z": -66.0, "h": 24.0, "r": 10.5, "c": COL_EXT_TREE_A},
		{"x": -14.0, "z": -78.0, "h": 21.0, "r": 8.5, "c": COL_EXT_TREE_B},
		{"x": 18.0, "z": -72.0, "h": 26.0, "r": 11.0, "c": COL_EXT_TREE_A},
		{"x": 34.0, "z": -68.0, "h": 22.0, "r": 9.0, "c": COL_EXT_TREE_B},
		{"x": 2.0, "z": -92.0, "h": 20.0, "r": 9.5, "c": COL_EXT_TREE_A.lightened(0.08)},
	]
	for t in trees:
		var tx: float = float(t["x"])
		var tz: float = float(t["z"])
		var th: float = float(t["h"])
		var tr: float = float(t["r"])
		var tc: Color = t["c"] as Color
		_append_box(st, Vector3(tx, th * 0.35, tz), Vector3(2.8, th * 0.7, 2.8), COL_EXT_TRUNK)
		_append_box(st, Vector3(tx, th * 0.78, tz), Vector3(tr * 1.45, tr * 1.15, tr * 1.25), tc)
		_append_box(st, Vector3(tx + tr * 0.32, th * 0.92, tz - 1.5), Vector3(tr * 1.0, tr * 0.85, tr * 0.95), tc.lightened(0.10))

	# Distant cozy neighborhood houses & pitched roofs
	var houses: Array[Dictionary] = [
		{"x": -20.0, "z": -102.0, "w": 18.0, "h": 15.0, "c": COL_EXT_HOUSE},
		{"x": 8.0, "z": -106.0, "w": 22.0, "h": 17.0, "c": COL_EXT_HOUSE_B},
		{"x": 36.0, "z": -110.0, "w": 18.0, "h": 14.0, "c": COL_EXT_HOUSE},
	]
	for h in houses:
		var hx: float = float(h["x"])
		var hz: float = float(h["z"])
		var hw: float = float(h["w"])
		var hh: float = float(h["h"])
		var hc: Color = h["c"] as Color
		_append_box(st, Vector3(hx, 2.0 + hh * 0.5, hz), Vector3(hw, hh, 12.0), hc)
		# Stepped pitched roof silhouette
		_append_box(st, Vector3(hx, 2.0 + hh + 2.0, hz), Vector3(hw + 2.2, 4.0, 14.0), COL_EXT_ROOF)
		_append_box(st, Vector3(hx, 2.0 + hh + 5.0, hz), Vector3(hw * 0.72, 2.8, 10.5), COL_EXT_ROOF.darkened(0.06))

	return st.commit()


## Returns per-obstacle ArrayMeshes keyed by KidsBedroomBlueprint obstacle ID so each
## occludable prop gets its own world_prop.gdshader ShaderMaterial driven by CameraOcclusionProber.
static func build_occludable_furniture_meshes() -> Dictionary:
	return {
		"bed-mattress": _build_bed_mesh(),
		"study-desk-top": _build_study_desk_mesh(),
		"study-chair": _build_study_chair_mesh(),
		"bookshelf-unit": _build_bookshelf_mesh(),
	}


static func _build_bed_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Lofted wooden bed frame & mattress matched 1:1 to BED_MATTRESS_CENTER / HALF
	var mc: Vector3 = KidsBedroomBlueprint.BED_MATTRESS_CENTER
	var ms: Vector3 = KidsBedroomBlueprint.BED_MATTRESS_HALF * 2.0
	# Frame rail box (lower half of mattress envelope)
	_append_box(st, mc + Vector3(0.0, -1.6, 0.0), Vector3(ms.x, 2.6, ms.z), COL_BIRCH)
	# Mattress & crisp sheet
	_append_box(st, mc + Vector3(0.0, 0.85, 0.0), Vector3(ms.x - 0.8, 2.2, ms.z - 0.8), COL_PILLOW)
	# Patchwork denim & terracotta quilt covering lower 72% of bed
	_append_box(st, mc + Vector3(0.0, 1.45, 5.4), Vector3(ms.x - 0.2, 2.15, ms.z * 0.68), COL_QUILT_DENIM)
	_append_box(st, mc + Vector3(0.0, 2.58, 1.4), Vector3(ms.x - 0.1, 0.35, 3.8), COL_QUILT_STRIPE)
	_append_box(st, mc + Vector3(0.0, 2.58, 11.2), Vector3(ms.x - 0.1, 0.35, 9.6), COL_QUILT_TERRA)
	# Soft pillows at headboard end (-Z side of bed along -X wall)
	_append_box(st, mc + Vector3(-5.8, 2.65, -8.5), Vector3(8.5, 1.7, 9.0), COL_PILLOW)
	_append_box(st, mc + Vector3(-5.8, 2.65, 4.5), Vector3(8.5, 1.7, 9.0), COL_PILLOW.darkened(0.04))

	# 4 corner legs matched 1:1 to BED_LEG_*
	var leg_s: Vector3 = KidsBedroomBlueprint.BED_LEG_HALF * 2.0
	_append_box(st, KidsBedroomBlueprint.BED_LEG_NW_CENTER, leg_s, COL_BIRCH_DARK)
	_append_box(st, KidsBedroomBlueprint.BED_LEG_NE_CENTER, leg_s, COL_BIRCH_DARK)
	_append_box(st, KidsBedroomBlueprint.BED_LEG_SW_CENTER, leg_s, COL_BIRCH_DARK)
	_append_box(st, KidsBedroomBlueprint.BED_LEG_SE_CENTER, leg_s, COL_BIRCH_DARK)

	# Headboard matched 1:1 to BED_HEADBOARD_CENTER / HALF
	var hc: Vector3 = KidsBedroomBlueprint.BED_HEADBOARD_CENTER
	var hs: Vector3 = KidsBedroomBlueprint.BED_HEADBOARD_HALF * 2.0
	_append_box(st, hc, hs, COL_BIRCH)
	_append_box(st, hc + Vector3(0.95, 2.0, 0.0), Vector3(0.9, hs.y * 0.52, hs.z - 4.0), COL_PAINTED_WHITE)

	return st.commit()


static func _build_study_desk_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Desktop slab matched 1:1 to STUDY_DESK_TOP
	var tc: Vector3 = KidsBedroomBlueprint.STUDY_DESK_TOP_CENTER
	var ts: Vector3 = KidsBedroomBlueprint.STUDY_DESK_TOP_HALF * 2.0
	_append_box(st, tc, ts, COL_BIRCH)

	# Left slab leg matched 1:1 to STUDY_DESK_LEG
	_append_box(st, KidsBedroomBlueprint.STUDY_DESK_LEG_CENTER, KidsBedroomBlueprint.STUDY_DESK_LEG_HALF * 2.0, COL_PAINTED_WHITE)

	# Right drawer pedestal matched 1:1 to STUDY_DESK_PEDESTAL
	var pc: Vector3 = KidsBedroomBlueprint.STUDY_DESK_PEDESTAL_CENTER
	var ps: Vector3 = KidsBedroomBlueprint.STUDY_DESK_PEDESTAL_HALF * 2.0
	_append_box(st, pc, ps, COL_PAINTED_WHITE)
	# 3 drawer fronts + birch knobs
	for di in range(3):
		var dy: float = 2.2 + float(di) * 3.3
		_append_box(st, Vector3(pc.x, dy, pc.z + ps.z * 0.5 + 0.16), Vector3(ps.x - 1.2, 2.5, 0.35), COL_WALL_CREAM)
		_append_box(st, Vector3(pc.x, dy, pc.z + ps.z * 0.5 + 0.45), Vector3(1.8, 0.45, 0.35), COL_BIRCH_DARK)

	# Desk surface props (monitor, stacked books, pencil cup) tucked along the back north edge
	# (Z <= -33.4) so the downhill starting lane along Z = -28.0 stays completely clear.
	var top_y: float = tc.y + KidsBedroomBlueprint.STUDY_DESK_TOP_HALF.y
	var back_z: float = tc.z - 6.5
	_append_box(st, Vector3(tc.x + 1.5, top_y + 0.35, back_z + 0.1), Vector3(4.5, 0.7, 1.8), COL_DARK_METAL)
	_append_box(st, Vector3(tc.x + 1.5, top_y + 2.0, back_z - 0.1), Vector3(1.1, 2.8, 0.8), COL_DARK_METAL)
	_append_box(st, Vector3(tc.x + 1.5, top_y + 5.2, back_z - 0.1), Vector3(10.5, 6.2, 0.8), COL_DARK_METAL)
	_append_box(st, Vector3(tc.x + 1.5, top_y + 5.2, back_z + 0.35), Vector3(9.4, 5.2, 0.15), COL_MONITOR_SCREEN)
	# Colorful book stack tucked at back-left corner
	_append_box(st, Vector3(tc.x - 11.2, top_y + 0.6, back_z + 0.1), Vector3(4.4, 1.2, 2.2), Color(0.84, 0.31, 0.27))
	_append_box(st, Vector3(tc.x - 10.9, top_y + 1.65, back_z + 0.05), Vector3(3.9, 0.9, 2.0), Color(0.24, 0.52, 0.78))
	_append_box(st, Vector3(tc.x - 11.4, top_y + 2.45, back_z + 0.0), Vector3(3.4, 0.7, 1.8), Color(0.92, 0.71, 0.22))
	# Pencil cup tucked at back-right corner
	_append_box(st, Vector3(tc.x + 12.8, top_y + 1.2, back_z + 0.3), Vector3(1.6, 2.4, 1.6), Color(0.32, 0.68, 0.58))

	return st.commit()


static func _build_study_chair_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cc: Vector3 = KidsBedroomBlueprint.STUDY_CHAIR_CENTER
	var rot := Basis(Vector3.UP, 0.38)
	var chair_col := Color(0.29, 0.52, 0.74)

	# 5-star caster base
	_append_oriented_box(st, Vector3(cc.x, 0.65, cc.z), Vector3(5.6, 0.55, 0.75), COL_DARK_METAL, rot)
	_append_oriented_box(st, Vector3(cc.x, 0.65, cc.z), Vector3(0.75, 0.55, 5.6), COL_DARK_METAL, rot)
	# Pneumatic stem
	_append_oriented_box(st, Vector3(cc.x, 3.1, cc.z), Vector3(0.95, 4.6, 0.95), COL_DARK_METAL, rot)
	# Cushioned seat
	_append_oriented_box(st, Vector3(cc.x, 5.8, cc.z), Vector3(5.8, 1.2, 5.8), chair_col, rot)
	# Curved-feel backrest
	var back_pos: Vector3 = Vector3(cc.x, 10.0, cc.z) + rot * Vector3(0.0, 0.0, 2.45)
	_append_oriented_box(st, back_pos, Vector3(5.4, 6.2, 1.05), chair_col.lightened(0.06), rot)

	return st.commit()


static func _build_bookshelf_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var bc: Vector3 = KidsBedroomBlueprint.BOOKSHELF_UNIT_CENTER
	var bs: Vector3 = KidsBedroomBlueprint.BOOKSHELF_UNIT_HALF * 2.0

	# Back & side panels
	_append_box(st, Vector3(bc.x + bs.x * 0.5 - 0.5, bc.y, bc.z), Vector3(1.0, bs.y, bs.z), COL_BIRCH_DARK)
	_append_box(st, Vector3(bc.x, bc.y, bc.z - bs.z * 0.5 + 0.5), Vector3(bs.x, bs.y, 1.0), COL_BIRCH)
	_append_box(st, Vector3(bc.x, bc.y, bc.z + bs.z * 0.5 - 0.5), Vector3(bs.x, bs.y, 1.0), COL_BIRCH)

	# 5 horizontal shelves
	var book_colors: Array[Color] = [
		Color(0.84, 0.34, 0.28),
		Color(0.24, 0.53, 0.78),
		Color(0.92, 0.70, 0.24),
		Color(0.32, 0.66, 0.45),
		Color(0.59, 0.40, 0.72),
	]
	for si in range(5):
		var sy: float = 0.6 + float(si) * 6.7
		_append_box(st, Vector3(bc.x, sy, bc.z), Vector3(bs.x, 0.9, bs.z), COL_BIRCH)
		if si < 4:
			# Stylized book spines & toy storage bins per shelf
			for bi in range(4):
				var bz: float = bc.z - 5.2 + float(bi) * 3.4
				var bh: float = 3.2 + float((si + bi) % 3) * 0.85
				var col: Color = book_colors[(si * 3 + bi) % book_colors.size()]
				_append_box(st, Vector3(bc.x - 0.8, sy + 0.45 + bh * 0.5, bz), Vector3(5.6, bh, 2.5), col)

	return st.commit()


static func _append_floor_blocks_a(st: SurfaceTool) -> void:
	var c: Vector3 = KidsBedroomBlueprint.FLOOR_BLOCKS_A_CENTER
	var colors: Array[Color] = [
		Color(0.88, 0.34, 0.28),
		Color(0.25, 0.58, 0.84),
		Color(0.94, 0.73, 0.22),
		Color(0.34, 0.72, 0.46),
	]
	# Stacked wooden alphabet blocks inside FLOOR_BLOCKS_A volume
	_append_oriented_box(st, Vector3(c.x - 1.0, 1.15, c.z + 0.8), Vector3(2.3, 2.3, 2.3), colors[0], Basis(Vector3.UP, 0.22))
	_append_oriented_box(st, Vector3(c.x + 1.1, 1.15, c.z - 0.9), Vector3(2.3, 2.3, 2.3), colors[1], Basis(Vector3.UP, -0.31))
	_append_oriented_box(st, Vector3(c.x + 0.9, 1.05, c.z + 1.1), Vector3(2.1, 2.1, 2.1), colors[2], Basis(Vector3.UP, 0.45))
	_append_oriented_box(st, Vector3(c.x - 0.1, 3.35, c.z + 0.1), Vector3(2.1, 2.1, 2.1), colors[3], Basis(Vector3.UP, 0.12))


static func _append_floor_blocks_b(st: SurfaceTool) -> void:
	var c: Vector3 = KidsBedroomBlueprint.FLOOR_BLOCKS_B_CENTER
	var ring_cols: Array[Color] = [
		Color(0.87, 0.33, 0.27),
		Color(0.94, 0.58, 0.20),
		Color(0.94, 0.79, 0.24),
		Color(0.33, 0.72, 0.45),
		Color(0.24, 0.55, 0.83),
	]
	# Oversized wooden ring-stacker toy spire
	_append_box(st, Vector3(c.x, 0.45, c.z), Vector3(4.6, 0.9, 4.6), COL_BIRCH)
	for ri in range(5):
		var rw: float = 4.2 - float(ri) * 0.55
		var ry: float = 1.35 + float(ri) * 0.88
		_append_oriented_box(st, Vector3(c.x, ry, c.z), Vector3(rw, 0.82, rw), ring_cols[ri], Basis(Vector3.UP, float(ri) * 0.38))
	# Rounded-feel wooden finial cap
	_append_box(st, Vector3(c.x, 5.65, c.z), Vector3(1.5, 1.1, 1.5), Color(0.78, 0.28, 0.42))


## Builds non-occluding wall-flush furniture & decor (nightstand, toy-chest, framed posters).
static func build_static_decor_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Nightstand matched 1:1 to NIGHTSTAND_CENTER / HALF
	var nc: Vector3 = KidsBedroomBlueprint.NIGHTSTAND_CENTER
	var ns: Vector3 = KidsBedroomBlueprint.NIGHTSTAND_HALF * 2.0
	_append_box(st, nc, ns, COL_PAINTED_WHITE)
	_append_box(st, Vector3(nc.x, nc.y + ns.y * 0.5 + 0.35, nc.z), Vector3(ns.x + 0.8, 0.7, ns.z + 0.8), COL_BIRCH)
	_append_box(st, Vector3(nc.x, 6.2, nc.z + ns.z * 0.5 + 0.2), Vector3(ns.x - 1.8, 3.0, 0.4), COL_WALL_CREAM)
	_append_box(st, Vector3(nc.x, 6.2, nc.z + ns.z * 0.5 + 0.55), Vector3(1.8, 0.5, 0.4), COL_BIRCH_DARK)
	# Lamp base pedestal (glowing shade lives in night_emissive_mesh)
	var lamp_top: float = nc.y + ns.y * 0.5 + 0.7
	_append_box(st, Vector3(nc.x - 0.8, lamp_top + 1.4, nc.z - 0.8), Vector3(2.2, 2.8, 2.2), COL_BIRCH_DARK)

	# Colorful toy chest matched 1:1 to TOY_CHEST_CENTER / HALF
	var tc: Vector3 = KidsBedroomBlueprint.TOY_CHEST_CENTER
	var ts: Vector3 = KidsBedroomBlueprint.TOY_CHEST_HALF * 2.0
	_append_box(st, tc + Vector3(0.0, -0.4, 0.0), Vector3(ts.x, ts.y - 0.8, ts.z), Color(0.28, 0.54, 0.76))
	_append_box(st, Vector3(tc.x, ts.y - 0.4, tc.z), Vector3(ts.x + 0.8, 0.8, ts.z + 0.8), Color(0.92, 0.68, 0.22))
	_append_box(st, Vector3(tc.x, tc.y, tc.z - ts.z * 0.5 - 0.18), Vector3(ts.x - 2.6, 2.0, 0.35), Color(0.95, 0.92, 0.86))

	# Framed playful race/space posters on West (-X) and South (+Z) walls + corkboard near desk.
	_append_wall_poster(st, Vector3(-47.65, 25.0, 4.0), Vector3(0.5, 11.0, 15.0), Color(0.24, 0.52, 0.80), Color(0.95, 0.55, 0.22))
	_append_wall_poster(st, Vector3(-16.0, 24.0, 39.65), Vector3(13.0, 10.0, 0.5), Color(0.86, 0.39, 0.30), Color(0.96, 0.82, 0.34))
	_append_wall_poster(st, Vector3(14.0, 24.0, 39.65), Vector3(11.0, 12.0, 0.5), Color(0.14, 0.22, 0.38), Color(0.96, 0.84, 0.36))
	# Checkered flag stripe accent on the South racing poster.
	for ci in range(4):
		var cx: float = -19.0 + float(ci) * 2.0
		_append_box(st, Vector3(cx, 25.6, 39.28), Vector3(1.0, 1.0, 0.14), Color(0.96, 0.96, 0.96))
		_append_box(st, Vector3(cx + 1.0, 24.6, 39.28), Vector3(1.0, 1.0, 0.14), Color(0.12, 0.14, 0.18))
	# Corkboard with colorful pinned notes beside the study desk on East wall (+X).
	_append_box(st, Vector3(47.65, 23.0, -24.0), Vector3(0.5, 8.5, 11.0), COL_BIRCH_DARK)
	_append_box(st, Vector3(47.42, 23.0, -24.0), Vector3(0.28, 7.3, 9.8), Color(0.72, 0.52, 0.33))
	_append_box(st, Vector3(47.22, 24.4, -26.2), Vector3(0.12, 2.2, 2.2), Color(0.98, 0.90, 0.44))
	_append_box(st, Vector3(47.22, 23.8, -22.2), Vector3(0.12, 2.6, 2.4), Color(0.42, 0.78, 0.96))
	_append_box(st, Vector3(47.22, 21.2, -24.6), Vector3(0.12, 2.0, 2.8), Color(0.96, 0.56, 0.52))

	# Sculpted architect desk lamp base & arm tucked at back-left corner (Z <= -34.0, clear of starting lane).
	var dc: Vector3 = KidsBedroomBlueprint.STUDY_DESK_TOP_CENTER
	var d_top_y: float = dc.y + KidsBedroomBlueprint.STUDY_DESK_TOP_HALF.y
	_append_box(st, Vector3(dc.x - 12.6, d_top_y + 0.35, -34.4), Vector3(2.8, 0.7, 2.8), COL_DARK_METAL)
	_append_oriented_box(st, Vector3(dc.x - 12.4, d_top_y + 3.2, -34.4), Vector3(0.55, 5.4, 0.55), COL_DARK_METAL, Basis(Vector3.FORWARD, -0.22))
	_append_oriented_box(st, Vector3(dc.x - 10.6, d_top_y + 6.4, -34.2), Vector3(0.5, 4.4, 0.5), COL_DARK_METAL, Basis(Vector3.FORWARD, 0.65))

	# Far-corner wooden toy blocks batched here to avoid extra per-prop draw calls & shadow passes.
	_append_floor_blocks_a(st)
	_append_floor_blocks_b(st)

	return st.commit()


static func _append_wall_poster(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	bg_col: Color,
	accent_col: Color
) -> void:
	_append_box(st, center, size, COL_BIRCH_DARK)
	var inner_off: Vector3 = Vector3(0.2, 0.0, 0.0) if size.x < size.z else Vector3(0.0, 0.0, -0.2)
	var inner_size: Vector3 = Vector3(
		size.x if size.x < size.z else size.x - 1.4,
		size.y - 1.4,
		size.z - 1.4 if size.x < size.z else size.z
	)
	_append_box(st, center + inner_off, inner_size, bg_col)
	var stripe_size: Vector3 = Vector3(
		inner_size.x,
		inner_size.y * 0.28,
		inner_size.z * 0.72 if size.x < size.z else inner_size.z
	)
	if size.x >= size.z:
		stripe_size.x = inner_size.x * 0.72
	_append_box(st, center + inner_off * 1.45, stripe_size, accent_col)


## Builds the permanent East-wall 4×4 Collector Shelf aligned 1:1 with
## ScriptedSlotFinale.compute_slot_transform(native_pad, idx).
## Returns { "cabinet_mesh": ArrayMesh, "led_mesh": ArrayMesh, "background_display_mesh": ArrayMesh }.
static func build_permanent_collector_shelf_meshes(
	native_pad: LocationBlueprint.FinalePadSlot,
	lighting_mode: String
) -> Dictionary:
	var pad: LocationBlueprint.FinalePadSlot = native_pad if native_pad != null else KidsBedroomBlueprint.create_native_shelf_pad()
	var b: AABB = pad.pad_bounds
	var fp: Dictionary = FinaleRigProvider._compute_oriented_footprint(pad)
	var basis: Basis = fp["basis"]
	var fwd: Vector3 = fp["fwd"]
	var right: Vector3 = fp["right"]

	var slot_00: FinaleTypes.FinaleSlotTransform = ScriptedSlotFinale.compute_slot_transform(pad, 0)
	var slot_30: FinaleTypes.FinaleSlotTransform = ScriptedSlotFinale.compute_slot_transform(pad, 3)
	var slot_03: FinaleTypes.FinaleSlotTransform = ScriptedSlotFinale.compute_slot_transform(pad, 12)
	var col_step: float = maxf(1.8, slot_00.landing_pos.distance_to(slot_30.landing_pos) / 3.0)
	var row_step: float = maxf(1.2, (slot_03.landing_pos.y - slot_00.landing_pos.y) / 3.0)
	var case_width: float = minf(col_step * 4.0 + 0.4, maxf(float(fp["width"]), maxf(b.size.x, b.size.z)) - 0.3)
	var case_height: float = minf(row_step * 4.0 + 0.5, b.size.y - 0.3)
	var shelf_depth: float = ScriptedSlotFinale.SHELF_DEPTH_M
	var center_xz: Vector3 = (slot_00.landing_pos + slot_30.landing_pos) * 0.5
	var bottom_y: float = slot_00.landing_pos.y - 0.24
	var mid_y: float = bottom_y + case_height * 0.5

	var is_night: bool = (lighting_mode == "night")
	var frame_col: Color = COL_SHELF_FRAME_NIGHT if is_night else COL_SHELF_FRAME
	var deck_col: Color = COL_SHELF_DECK_NIGHT if is_night else COL_SHELF_DECK

	# Cabinet ArrayMesh (decks, dividers, backwall, wall mount brackets, plinth lip)
	var st_cab := SurfaceTool.new()
	st_cab.begin(Mesh.PRIMITIVE_TRIANGLES)

	var plinth_w: float = case_width + 1.4
	var plinth_d: float = shelf_depth + 2.2
	var plinth_h: float = 0.50
	var plinth_center_xz: Vector3 = Vector3(center_xz.x, 0.0, center_xz.z) - fwd * 0.35
	_append_oriented_box(st_cab, Vector3(plinth_center_xz.x, bottom_y - plinth_h * 0.5 - 0.08, plinth_center_xz.z), Vector3(plinth_w, plinth_h, plinth_d), frame_col, basis)
	_append_oriented_box(st_cab, Vector3(plinth_center_xz.x, bottom_y - 0.06, plinth_center_xz.z) - fwd * (plinth_d * 0.5 - 0.16), Vector3(plinth_w, 0.16, 0.32), COL_SHELF_ACCENT, basis)
	# Subtle front glass-lip display rail along bottom edge of each row.
	for row_lip in range(ScriptedSlotFinale.SLOT_ROWS):
		var lip_y: float = bottom_y + float(row_lip) * row_step + 0.16
		var lip_pos: Vector3 = FinaleRigProvider._clamp_point_in_bounds(Vector3(center_xz.x, lip_y, center_xz.z) - fwd * (shelf_depth * 0.46), b, 0.18)
		_append_oriented_box(st_cab, lip_pos, Vector3(case_width - 0.4, 0.09, 0.06), Color(0.62, 0.78, 0.90), basis)

	# Heavy-duty wall mounting brackets anchoring shelf solidly to the East wall (x = 48.0)
	for side_z in [-6.0, 6.0]:
		_append_oriented_box(st_cab, Vector3(center_xz.x + 3.4, bottom_y - 1.3, center_xz.z + float(side_z)), Vector3(2.8, 1.8, 0.6), COL_BIRCH_DARK, basis)

	for row in range(ScriptedSlotFinale.SLOT_ROWS + 1):
		var deck_y: float = bottom_y + float(row) * row_step
		var deck_pos: Vector3 = FinaleRigProvider._clamp_point_in_bounds(Vector3(center_xz.x, deck_y, center_xz.z), b, 0.2)
		var col: Color = COL_SHELF_ACCENT if row == ScriptedSlotFinale.SLOT_ROWS else deck_col
		_append_oriented_box(st_cab, deck_pos, Vector3(case_width, 0.18, shelf_depth), col, basis)

	for col_i in range(ScriptedSlotFinale.SLOT_COLS + 1):
		var offset_x: float = (float(col_i) - float(ScriptedSlotFinale.SLOT_COLS) * 0.5) * col_step
		var wall_pos: Vector3 = FinaleRigProvider._clamp_point_in_bounds(Vector3(center_xz.x, mid_y, center_xz.z) + right * offset_x, b, 0.2)
		var wall_thick: float = 0.24 if (col_i == 0 or col_i == ScriptedSlotFinale.SLOT_COLS) else 0.14
		_append_oriented_box(st_cab, wall_pos, Vector3(wall_thick, case_height, shelf_depth), frame_col, basis)

	var back_pos: Vector3 = FinaleRigProvider._clamp_point_in_bounds(Vector3(center_xz.x, mid_y, center_xz.z) + fwd * (shelf_depth * 0.5 + 0.08), b, 0.18)
	_append_oriented_box(st_cab, back_pos, Vector3(case_width, case_height, 0.22), frame_col, basis)

	# LED strip ArrayMesh along each shelf ceiling rim
	var st_led := SurfaceTool.new()
	st_led.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner_led_w: float = maxf(0.65, col_step - 0.50)
	for row in range(ScriptedSlotFinale.SLOT_ROWS):
		var strip_y: float = bottom_y + float(row + 1) * row_step - 0.16
		for col_i in range(ScriptedSlotFinale.SLOT_COLS):
			var col_x: float = (float(col_i) - (float(ScriptedSlotFinale.SLOT_COLS) - 1.0) * 0.5) * col_step
			var strip_pos: Vector3 = FinaleRigProvider._clamp_point_in_bounds(Vector3(center_xz.x, strip_y, center_xz.z) + right * col_x - fwd * (shelf_depth * 0.40), b, 0.18)
			_append_oriented_box(st_led, strip_pos, Vector3(inner_led_w, 0.10, 0.12), COL_SHELF_LED, basis)

	# Decorative static parked die-cast cars & trophies (shown when finale != shelf-slot)
	var st_bg := SurfaceTool.new()
	st_bg.begin(Mesh.PRIMITIVE_TRIANGLES)
	var toy_colors: Array[Color] = [
		Color(0.92, 0.28, 0.26),
		Color(0.20, 0.62, 0.94),
		Color(0.96, 0.78, 0.22),
		Color(0.26, 0.74, 0.44),
		Color(0.76, 0.36, 0.86),
		Color(0.95, 0.48, 0.18),
	]
	var deco_slots: Array[int] = [0, 2, 5, 7, 9, 10, 13, 15]
	for idx_i in range(deco_slots.size()):
		var s_idx: int = deco_slots[idx_i]
		var tr: FinaleTypes.FinaleSlotTransform = ScriptedSlotFinale.compute_slot_transform(pad, s_idx)
		var pos: Vector3 = tr.landing_pos
		if idx_i % 3 == 1:
			# Stylized gold cup trophy
			var gold := Color(0.96, 0.79, 0.24)
			_append_oriented_box(st_bg, pos + Vector3(0.0, 0.15, 0.0), Vector3(0.95, 0.3, 0.95), Color(0.26, 0.22, 0.18), basis)
			_append_oriented_box(st_bg, pos + Vector3(0.0, 0.52, 0.0), Vector3(0.32, 0.5, 0.32), gold, basis)
			_append_oriented_box(st_bg, pos + Vector3(0.0, 0.95, 0.0), Vector3(0.85, 0.55, 0.85), gold, basis)
		else:
			# Stylized miniature parked car silhouette
			var cc: Color = toy_colors[idx_i % toy_colors.size()]
			_append_oriented_box(st_bg, pos + Vector3(0.0, 0.32, 0.0), Vector3(1.15, 0.42, 2.2), cc, basis)
			_append_oriented_box(st_bg, pos + Vector3(0.0, 0.64, -0.15), Vector3(0.92, 0.34, 1.15), cc.lightened(0.18), basis)

	return {
		"cabinet_mesh": st_cab.commit(),
		"led_mesh": st_led.commit(),
		"background_display_mesh": st_bg.commit(),
	}


## Single MultiMeshInstance3D batching small floor toy bricks around safe non-blocking zones.
static func build_clutter_multimesh() -> MultiMeshInstance3D:
	var brick_mesh := BoxMesh.new()
	brick_mesh.size = Vector3(1.0, 0.55, 0.55)

	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var rng := DeterministicRng.new(77031)
	var palette: Array[Color] = [
		Color(0.88, 0.32, 0.28),
		Color(0.22, 0.58, 0.88),
		Color(0.95, 0.76, 0.22),
		Color(0.30, 0.72, 0.44),
		Color(0.92, 0.52, 0.22),
	]
	var spots: Array[Vector2] = [
		Vector2(-38.0, 26.0), Vector2(-41.0, 12.0), Vector2(-14.0, 28.0),
		Vector2(-6.0, 32.0), Vector2(36.0, 32.0), Vector2(40.0, 28.0),
		Vector2(-38.0, -34.0), Vector2(-34.0, -35.0), Vector2(18.0, 34.0),
		Vector2(-40.0, -20.0), Vector2(32.0, -14.0), Vector2(28.0, 34.0),
		Vector2(-16.0, 22.0), Vector2(16.0, 34.0), Vector2(4.0, 35.0),
		Vector2(-24.0, -34.0), Vector2(-36.0, 34.0), Vector2(10.0, -35.0),
	]
	for i in range(spots.size()):
		var sp: Vector2 = spots[i]
		var yaw: float = rng.next_float() * TAU
		var s: float = 0.75 + rng.next_float() * 0.7
		var b := Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s))
		transforms.append(Transform3D(b, Vector3(sp.x, 0.28 * s, sp.y)))
		colors.append(palette[i % palette.size()])

	return PropBatchHelper.create_multimesh_batch(
		brick_mesh,
		transforms,
		colors,
		null,
		"FloorClutterBatch"
	)


## Builds translucent angled window sunbeam/moonbeam shaft prisms plus a soft floor light-patch.
static func build_window_light_shafts_mesh(lighting_mode: String = "day") -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var is_sunset: bool = (lighting_mode == "sunset")
	var is_night: bool = (lighting_mode == "night")
	var beam_col: Color = (
		Color(0.66, 0.78, 1.0, 0.08) if is_night
		else (Color(1.0, 0.69, 0.42, 0.10) if is_sunset else Color(1.0, 0.96, 0.89, 0.08))
	)
	var tip_col := Color(beam_col.r, beam_col.g, beam_col.b, 0.015)
	var patch_col: Color = (
		Color(0.66, 0.78, 1.0, 0.18) if is_night
		else (Color(1.0, 0.72, 0.42, 0.22) if is_sunset else Color(1.0, 0.97, 0.88, 0.20))
	)

	var wz: float = KidsBedroomBlueprint.ROOM_MIN.z + 0.6
	var shift_x: float = -10.0 if is_sunset else 8.0
	var reach_z: float = 34.0 if is_sunset else 20.0

	# 3 soft diagonal shaft ribbons pouring from window panes into the bedroom
	var pane_xs: Array[float] = [-14.0, 0.0, 14.0]
	for px in pane_xs:
		var top_a := Vector3(px - 4.2, 31.0, wz)
		var top_b := Vector3(px + 4.2, 31.0, wz)
		var bot_b := Vector3(px + 5.8 + shift_x, 0.15, reach_z)
		var bot_a := Vector3(px - 5.8 + shift_x, 0.15, reach_z)
		_append_gradient_quad(st, top_a, top_b, bot_b, bot_a, beam_col, tip_col)

	# Projected soft floor window light-patch (sits cleanly above rug at y = 0.06)
	var patch_y: float = 0.065
	var pcx: float = shift_x * 0.65
	var pcz: float = -8.0 if not is_sunset else 4.0
	var pz_half: float = 13.0 if not is_sunset else 18.0
	for gx in [-8.5, 8.5]:
		for gz in [-pz_half * 0.48, pz_half * 0.48]:
			_append_oriented_quad(
				st,
				Vector3(pcx + float(gx) - 7.5, patch_y, pcz + float(gz) - pz_half * 0.42),
				Vector3(pcx + float(gx) + 7.5, patch_y, pcz + float(gz) - pz_half * 0.42),
				Vector3(pcx + float(gx) + 7.5, patch_y, pcz + float(gz) + pz_half * 0.42),
				Vector3(pcx + float(gx) - 7.5, patch_y, pcz + float(gz) + pz_half * 0.42),
				Vector3.UP,
				patch_col
			)

	return st.commit()


## Builds unshaded warm emissive accents (bedside lampshade, fairy/star string lights
## along headboard and window casing, plus tiny distant neighborhood windows).
static func build_night_emissive_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lamp_glow := Color(1.0, 0.78, 0.44)
	var fairy_warm := Color(1.0, 0.87, 0.62)
	var fairy_soft := Color(1.0, 0.74, 0.50)

	# Glowing bedside nightstand lampshade
	var nc: Vector3 = KidsBedroomBlueprint.NIGHTSTAND_CENTER
	var lamp_y: float = nc.y + KidsBedroomBlueprint.NIGHTSTAND_HALF.y + 4.4
	_append_box(st, Vector3(nc.x - 0.8, lamp_y, nc.z - 0.8), Vector3(5.2, 3.6, 5.2), lamp_glow)

	# Glowing architect study-desk lamp shade & warm bulb.
	var dc: Vector3 = KidsBedroomBlueprint.STUDY_DESK_TOP_CENTER
	var d_top_y: float = dc.y + KidsBedroomBlueprint.STUDY_DESK_TOP_HALF.y
	_append_box(st, Vector3(dc.x - 9.0, d_top_y + 7.4, -34.0), Vector3(2.8, 1.4, 2.8), Color(1.0, 0.86, 0.56))

	# 28 phosphor-green / pale-cyan glow-in-the-dark ceiling stars & crescent moon (Night cozy diorama).
	var star_rng := DeterministicRng.new(88211)
	var star_a := Color(0.56, 0.96, 0.72)
	var star_b := Color(0.68, 0.92, 1.0)
	for si in range(28):
		var sx: float = -38.0 + star_rng.next_float() * 76.0
		var sz: float = -32.0 + star_rng.next_float() * 64.0
		var s_sz: float = 0.75 + star_rng.next_float() * 0.85
		_append_box(st, Vector3(sx, KidsBedroomBlueprint.CEILING_Y - 0.12, sz), Vector3(s_sz, 0.14, s_sz), star_a if (si % 2 == 0) else star_b)
	_append_box(st, Vector3(-12.0, KidsBedroomBlueprint.CEILING_Y - 0.14, -8.0), Vector3(2.8, 0.16, 2.8), Color(0.92, 0.98, 0.78))

	# Fairy string bulbs draped across the top of the window casing
	var wz: float = KidsBedroomBlueprint.ROOM_MIN.z + 2.8
	for i in range(9):
		var u: float = float(i) / 8.0
		var fx: float = lerpf(KidsBedroomBlueprint.WINDOW_MIN_X, KidsBedroomBlueprint.WINDOW_MAX_X, u)
		var fy: float = KidsBedroomBlueprint.WINDOW_MAX_Y + 0.9 - sin(u * PI) * 2.1
		_append_box(st, Vector3(fx, fy, wz), Vector3(0.75, 0.75, 0.75), fairy_warm if i % 2 == 0 else fairy_soft)

	# Fairy lights draped along the lofted bed headboard
	var hc: Vector3 = KidsBedroomBlueprint.BED_HEADBOARD_CENTER
	for i in range(7):
		var u: float = float(i) / 6.0
		var fz: float = lerpf(hc.z - 16.0, hc.z + 16.0, u)
		var fy: float = hc.y + 9.2 - sin(u * PI) * 1.4
		_append_box(st, Vector3(hc.x + 1.8, fy, fz), Vector3(0.65, 0.65, 0.65), fairy_warm)

	# Tiny warm lit house windows outside the bedroom window
	var win_spots: Array[Vector3] = [
		Vector3(-24.0, 10.5, -95.8),
		Vector3(-16.0, 10.5, -95.8),
		Vector3(3.0, 12.0, -99.8),
		Vector3(12.0, 12.0, -99.8),
		Vector3(36.0, 10.0, -103.8),
	]
	for ws in win_spots:
		_append_box(st, ws, Vector3(2.8, 3.0, 0.4), Color(1.0, 0.84, 0.52))

	return st.commit()


## 72 floating dust motes drifting lazily through the -Z window light shafts (GPU animated).
static func build_dust_motes_multimesh(mote_mat: ShaderMaterial) -> MultiMeshInstance3D:
	const MOTE_COUNT: int = 72
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = MOTE_COUNT
	var rng := DeterministicRng.new(61243)
	for i in range(MOTE_COUNT):
		var px: float = -22.0 + rng.next_float() * 44.0
		var py: float = 4.0 + rng.next_float() * 26.0
		var pz: float = -38.0 + rng.next_float() * 50.0
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(px, py, pz)))
		mm.set_instance_custom_data(i, Color(
			rng.next_float(),
			0.55 + rng.next_float() * 0.9,
			0.9 + rng.next_float() * 1.4,
			0.22 + rng.next_float() * 0.24
		))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BedroomDustMotes"
	mmi.multimesh = mm
	mmi.material_override = mote_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-48.0, 0.0, -40.0), Vector3(96.0, 42.0, 80.0))
	return mmi


# ---------------------------------------------------------------------------
# Geometry Helpers (Godot 4 CW front-face winding verified automatically)
# ---------------------------------------------------------------------------

static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	FinaleRigProvider._append_oriented_box(st, center, size, color, Basis.IDENTITY)


static func _append_oriented_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	color: Color,
	basis: Basis
) -> void:
	FinaleRigProvider._append_oriented_box(st, center, size, color, basis)


static func _append_oriented_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	desired_normal: Vector3,
	color: Color
) -> void:
	# Godot 4 uses CW winding for front faces -> cross(b-a, c-a) points opposite desired_normal.
	var geom_n: Vector3 = (b - a).cross(c - a)
	if geom_n.dot(desired_normal) > 0.0:
		FinaleRigProvider._append_quad(st, a, d, c, b, desired_normal, color)
	else:
		FinaleRigProvider._append_quad(st, a, b, c, d, desired_normal, color)


static func _append_gradient_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	col_top: Color,
	col_bot: Color
) -> void:
	var n: Vector3 = (c - a).cross(b - a).normalized()
	st.set_color(col_top)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_color(col_top)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_color(col_bot)
	st.set_normal(n)
	st.add_vertex(c)

	st.set_color(col_top)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_color(col_bot)
	st.set_normal(n)
	st.add_vertex(c)
	st.set_color(col_bot)
	st.set_normal(n)
	st.add_vertex(d)
