class_name BackyardMeshBuilder extends RefCounted
## Modular procedural 3D diorama builder for the reusable outdoor "backyard" stage.
## Reads all spatial coordinates directly from BackyardBlueprint so rendered deck,
## cinder-block/brick stacks, stone pavers, hedges, planters, and perimeter fence
## match collision volumes and patio-pad 1:1 with zero drift.

# Palette anchors matching stage-backyard.md & plan.md Section A
const COL_DECK_WOOD_A := Color(0.353, 0.290, 0.247)     # #5A4A3F weathered plank
const COL_DECK_WOOD_B := Color(0.318, 0.258, 0.218)     # subtle plank variation
const COL_DECK_WOOD_C := Color(0.388, 0.320, 0.270)     # sunlit weathered plank
const COL_DECK_DAMP := Color(0.245, 0.200, 0.172)       # damp planks near launch spout
const COL_DECK_JOIST := Color(0.275, 0.222, 0.188)      # fascia & timber joists

const COL_PAVER_BASE := Color(0.482, 0.502, 0.525)      # #7B8086 interlocking grey stone
const COL_PAVER_MORTAR := Color(0.310, 0.325, 0.345)    # recessed mortar seam bed
const COL_CINDER_BLOCK := Color(0.604, 0.627, 0.651)    # #9AA0A6 porous concrete
const COL_CINDER_CORE := Color(0.235, 0.250, 0.268)     # recessed hollow core shadow
const COL_RED_BRICK_A := Color(0.659, 0.302, 0.231)     # #A84D3B terracotta clay
const COL_RED_BRICK_B := Color(0.585, 0.258, 0.198)     # warm clay variation
const COL_RED_BRICK_C := Color(0.710, 0.348, 0.268)     # sunlit brick accent

const COL_FENCE_SLAT_A := Color(0.549, 0.404, 0.278)    # #8C6747 wooden slat fence
const COL_FENCE_POST := Color(0.455, 0.328, 0.220)      # darker fence posts & rails

const COL_GRASS_BASE := Color(0.305, 0.515, 0.245)      # sunlit backyard lawn
const COL_GRASS_DARK := Color(0.245, 0.435, 0.200)      # shaded lawn under deck/hedges
const COL_GRASS_WARM := Color(0.355, 0.565, 0.265)      # bright sunny lawn highlight
const COL_PEBBLE_BED := Color(0.565, 0.548, 0.505)      # river-stone border around deck

const COL_HEDGE_BASE := Color(0.243, 0.478, 0.220)      # #3E7A38 garden foliage
const COL_HEDGE_DARK := Color(0.175, 0.365, 0.165)      # deep canopy shadow
const COL_HEDGE_LIGHT := Color(0.335, 0.595, 0.275)     # sunny crown highlight
const COL_PLANTER_CLAY := Color(0.685, 0.345, 0.235)    # terracotta garden pots
const COL_PLANTER_RIM := Color(0.745, 0.395, 0.275)     # pot rim highlight
const COL_SOIL_DARK := Color(0.235, 0.185, 0.145)       # potting soil

const COL_BULB_WARM := Color(1.0, 0.88, 0.58)           # cozy patio string lights (night/sunset)


## Builds the lawn ground plane, outer neighborhood meadow skirt, pebble bed under the deck,
## and recessed dark mortar bed under the lower stone patio.
static func build_ground_and_lawn_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Outer suburban lawn skirt extending to horizon so open-sky cameras never see void.
	_append_oriented_quad(
		st,
		Vector3(-420.0, -0.18, -420.0),
		Vector3(420.0, -0.18, -420.0),
		Vector3(420.0, -0.18, 420.0),
		Vector3(-420.0, -0.18, 420.0),
		Vector3.UP,
		COL_GRASS_DARK
	)

	# Playable backyard lawn bed at y = -0.02 (tactile tonal patchwork across the yard).
	var lo: Vector3 = BackyardBlueprint.YARD_MIN
	var hi: Vector3 = lo + BackyardBlueprint.YARD_SIZE
	const GRID_X: int = 8
	const GRID_Z: int = 7
	var cell_w: float = (hi.x - lo.x) / float(GRID_X)
	var cell_d: float = (hi.z - lo.z) / float(GRID_Z)
	for ix in range(GRID_X):
		for iz in range(GRID_Z):
			var x0: float = lo.x + float(ix) * cell_w
			var x1: float = x0 + cell_w
			var z0: float = lo.z + float(iz) * cell_d
			var z1: float = z0 + cell_d
			var tint_idx: int = (ix * 3 + iz * 5) % 3
			var grass_col: Color = (
				COL_GRASS_BASE if tint_idx == 0
				else (COL_GRASS_WARM if tint_idx == 1 else COL_GRASS_BASE.darkened(0.06))
			)
			# Softly darken under deck footprint for grounded ambient occlusion.
			var cx: float = (x0 + x1) * 0.5
			var cz: float = (z0 + z1) * 0.5
			if cx < -30.0 and cz < 6.0 and cz > -50.0:
				grass_col = COL_GRASS_DARK
			_append_oriented_quad(
				st,
				Vector3(x0, -0.02, z0),
				Vector3(x1, -0.02, z0),
				Vector3(x1, -0.02, z1),
				Vector3(x0, -0.02, z1),
				Vector3.UP,
				grass_col
			)

	# Pebble drainage apron framing the raised deck base & brick/cinder stacks.
	_append_oriented_quad(
		st,
		Vector3(-76.0, -0.005, -58.0),
		Vector3(-29.0, -0.005, -58.0),
		Vector3(-29.0, -0.005, 14.0),
		Vector3(-76.0, -0.005, 14.0),
		Vector3.UP,
		COL_PEBBLE_BED
	)

	# Recessed dark mortar base beneath the interlocking grey patio pavers.
	_append_oriented_quad(
		st,
		Vector3(BackyardBlueprint.PATIO_MIN_X - 0.5, -0.008, BackyardBlueprint.PATIO_MIN_Z - 0.5),
		Vector3(BackyardBlueprint.PATIO_MAX_X + 0.5, -0.008, BackyardBlueprint.PATIO_MIN_Z - 0.5),
		Vector3(BackyardBlueprint.PATIO_MAX_X + 0.5, -0.008, BackyardBlueprint.PATIO_MAX_Z + 0.5),
		Vector3(BackyardBlueprint.PATIO_MIN_X - 0.5, -0.008, BackyardBlueprint.PATIO_MAX_Z + 0.5),
		Vector3.UP,
		COL_PAVER_MORTAR
	)

	return st.commit()


## Builds a single-draw-call MultiMeshInstance3D of interlocking cool grey stone patio pavers
## seated flush at y = 0.0 across the lower patio with recessed mortar joints.
static func build_stone_pavers_multimesh() -> MultiMeshInstance3D:
	var slab := BoxMesh.new()
	slab.size = Vector3(1.0, 1.0, 1.0)

	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var rng := DeterministicRng.new(71209)

	const PAVER_X: float = 4.6
	const PAVER_Z: float = 4.6
	const GAP: float = 0.24
	const SLAB_H: float = 0.06
	var x_min: float = BackyardBlueprint.PATIO_MIN_X
	var x_max: float = BackyardBlueprint.PATIO_MAX_X
	var z_min: float = BackyardBlueprint.PATIO_MIN_Z
	var z_max: float = BackyardBlueprint.PATIO_MAX_Z

	var row: int = 0
	var z: float = z_min + PAVER_Z * 0.5
	while z <= z_max - PAVER_Z * 0.35:
		var stagger: float = (PAVER_X * 0.5) if (row % 2 == 1) else 0.0
		var x: float = x_min + PAVER_X * 0.5 + stagger
		while x <= x_max - PAVER_X * 0.35:
			var sx: float = PAVER_X - GAP
			var sz: float = PAVER_Z - GAP
			var basis := Basis.from_scale(Vector3(sx, SLAB_H, sz))
			transforms.append(Transform3D(basis, Vector3(x, -0.03 + SLAB_H * 0.5, z)))
			var v: float = (rng.next_float() - 0.5) * 0.085
			colors.append(Color(
				clampf(COL_PAVER_BASE.r + v, 0.0, 1.0),
				clampf(COL_PAVER_BASE.g + v, 0.0, 1.0),
				clampf(COL_PAVER_BASE.b + v * 0.95, 0.0, 1.0)
			))
			x += PAVER_X
		z += PAVER_Z
		row += 1

	# Stepping-stone patio walk leading from the deck apron toward the main patio.
	for si in range(4):
		var sx_pos: float = -24.0 + float(si) * 8.2
		var sz_pos: float = 24.0 + sin(float(si) * 0.9) * 2.2
		var basis := Basis.from_scale(Vector3(5.6, SLAB_H, 4.4))
		transforms.append(Transform3D(basis, Vector3(sx_pos, -0.03 + SLAB_H * 0.5, sz_pos)))
		colors.append(COL_PAVER_BASE.lightened(0.03))

	var mat := PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.82, 0.0, 0.0)
	var mmi := PropBatchHelper.create_multimesh_batch(slab, transforms, colors, mat, "BackyardStonePavers")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Builds the raised weathered wooden deck planks & timber rim joists matching wooden-deck 1:1.
static func build_wooden_deck_timber_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c: Vector3 = BackyardBlueprint.DECK_CENTER
	var h: Vector3 = BackyardBlueprint.DECK_HALF
	var x0: float = c.x - h.x
	var x1: float = c.x + h.x
	var z0: float = c.z - h.z
	var z1: float = c.z + h.z
	var top_y: float = c.y + h.y

	# Heavy timber fascia / rim-joist frame underneath the deck planks (y = top_y - 2.35..top_y - 0.55)
	var joist_h: float = 1.85
	var joist_y: float = top_y - 0.55 - joist_h * 0.5
	var deck_w: float = h.x * 2.0
	var deck_d: float = h.z * 2.0
	_append_box(st, Vector3(c.x, joist_y, z0 + 0.55), Vector3(deck_w - 0.2, joist_h, 1.1), COL_DECK_JOIST)
	_append_box(st, Vector3(c.x, joist_y, z1 - 0.55), Vector3(deck_w - 0.2, joist_h, 1.1), COL_DECK_JOIST)
	_append_box(st, Vector3(x0 + 0.55, joist_y, c.z), Vector3(1.1, joist_h, deck_d - 2.2), COL_DECK_JOIST)
	_append_box(st, Vector3(x1 - 0.55, joist_y, c.z), Vector3(1.1, joist_h, deck_d - 2.2), COL_DECK_JOIST)
	# Mid cross-joist beams for sturdy underside view
	for jx in [-62.0, -50.0, -39.0]:
		_append_box(st, Vector3(jx, joist_y, c.z), Vector3(0.8, joist_h - 0.25, deck_d - 2.4), COL_DECK_JOIST.darkened(0.08))

	# Individual top weathered timber deck planks with crisp recessed plank seams (top flush at DECK_TOP_Y)
	const PLANK_COUNT: int = 20
	const PLANK_THICK: float = 0.55
	const SEAM_GAP: float = 0.14
	var plank_pitch: float = deck_d / float(PLANK_COUNT)
	var plank_y: float = top_y - PLANK_THICK * 0.5
	for i in range(PLANK_COUNT):
		var pz: float = z0 + (float(i) + 0.5) * plank_pitch
		var p_col: Color = (
			COL_DECK_WOOD_A if (i % 3 == 0)
			else (COL_DECK_WOOD_B if (i % 3 == 1) else COL_DECK_WOOD_C)
		)
		# Subtle damp darkening on planks right under the watering-can start mouth
		if absf(pz - BackyardBlueprint.ELEVATED_START_POS.z) < 5.5:
			p_col = p_col.lerp(COL_DECK_DAMP, 0.42)
		_append_box(st, Vector3(c.x, plank_y, pz), Vector3(deck_w, PLANK_THICK, plank_pitch - SEAM_GAP), p_col)

	return st.commit()


## Builds the hollow-core concrete cinder-block piers supporting the wooden deck AND the
## launch framing masonry stacks (cinder-block-stack-a and red clay brick cinder-block-stack-b).
static func build_masonry_and_deck_piers_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c: Vector3 = BackyardBlueprint.DECK_CENTER
	var h: Vector3 = BackyardBlueprint.DECK_HALF
	var pier_top_y: float = c.y + h.y - 2.4
	var x_cols: Array[float] = [c.x - h.x + 2.4, c.x, c.x + h.x - 2.4]
	var z_rows: Array[float] = [c.z - h.z + 2.4, c.z - 6.0, c.z + 8.0, c.z + h.z - 2.4]

	# Stacked hollow-core cinder-block piers under deck rim & center joists (flush on y = 0.0)
	const BLOCK_H: float = 2.4
	var courses: int = int(round(pier_top_y / BLOCK_H))
	for px in x_cols:
		for pz in z_rows:
			for ci in range(courses):
				var by: float = (float(ci) + 0.5) * BLOCK_H
				var shade: Color = COL_CINDER_BLOCK.darkened(0.04 * float((ci + int(absf(px))) % 3))
				_append_cinder_block(st, Vector3(px, by, pz), Vector3(3.4, BLOCK_H - 0.08, 2.2), shade, ci % 2 == 1)

	# Obstacle 1: cinder-block-stack-a (grey hollow-core concrete blocks beside SE deck corner)
	var sa: Vector3 = BackyardBlueprint.CINDER_STACK_A_CENTER
	var sah: Vector3 = BackyardBlueprint.CINDER_STACK_A_HALF
	var sa_base_y: float = sa.y - sah.y
	var sa_rows: int = 3
	var sa_bh: float = (sah.y * 2.0) / float(sa_rows)
	for ri in range(sa_rows):
		var y_mid: float = sa_base_y + (float(ri) + 0.5) * sa_bh
		var col_s: Color = COL_CINDER_BLOCK.darkened(0.03 * float(ri))
		_append_cinder_block(
			st,
			Vector3(sa.x - 1.6, y_mid, sa.z - 1.4 + float(ri % 2) * 0.35),
			Vector3(4.2, sa_bh - 0.08, 2.6),
			col_s,
			false
		)
		if ri < 2:
			_append_cinder_block(
				st,
				Vector3(sa.x + 1.4, y_mid, sa.z + 1.5 - float(ri % 2) * 0.25),
				Vector3(3.8, sa_bh - 0.08, 2.5),
				col_s.lightened(0.03),
				true
			)

	# Small warm red-brick accent neatly tucked inside the front corner of stack-a for 3/4 framing
	for bi in range(4):
		var bx: float = sa.x + 1.8
		var by: float = sa_base_y + 0.45 + float(bi) * 0.85
		var bz: float = sa.z - 2.1 + float(bi % 2) * 0.22
		var b_col: Color = COL_RED_BRICK_A if bi % 2 == 0 else COL_RED_BRICK_C
		_append_box(st, Vector3(bx, by, bz), Vector3(2.4, 0.78, 1.35), b_col)

	# Obstacle 2: cinder-block-stack-b (neat terracotta red clay brick stack beside NE deck corner)
	var sb: Vector3 = BackyardBlueprint.BRICK_STACK_B_CENTER
	var sbh: Vector3 = BackyardBlueprint.BRICK_STACK_B_HALF
	var sb_base_y: float = sb.y - sbh.y
	const BRICK_LAYERS: int = 4
	var layer_h: float = (sbh.y * 2.0) / float(BRICK_LAYERS)
	for li in range(BRICK_LAYERS):
		var ly: float = sb_base_y + (float(li) + 0.5) * layer_h
		var rotated: bool = (li % 2 == 1)
		for k in range(3):
			var offset: float = (float(k) - 1.0) * 2.35
			var pos := Vector3(sb.x + (0.0 if rotated else offset), ly, sb.z + (offset if rotated else 0.0))
			var sz := Vector3(6.6 if rotated else 2.15, layer_h - 0.08, 2.15 if rotated else 6.6)
			var bcol: Color = (
				COL_RED_BRICK_A if (li + k) % 3 == 0
				else (COL_RED_BRICK_B if (li + k) % 3 == 1 else COL_RED_BRICK_C)
			)
			_append_box(st, pos, sz, bcol)

	return st.commit()


## Builds a batched MultiMeshInstance3D of wooden dog-ear fence slats enclosing the backyard.
static func build_fence_slats_multimesh() -> MultiMeshInstance3D:
	var slat := BoxMesh.new()
	slat.size = Vector3(1.0, 1.0, 1.0)

	var lo: Vector3 = BackyardBlueprint.YARD_MIN
	var hi: Vector3 = lo + BackyardBlueprint.YARD_SIZE
	var inset: float = BackyardBlueprint.FENCE_INSET_M
	var x0: float = lo.x + inset
	var x1: float = hi.x - inset
	var z0: float = lo.z + inset
	var z1: float = hi.z - inset
	var fh: float = BackyardBlueprint.FENCE_HEIGHT_M

	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var rng := DeterministicRng.new(88421)

	const SLAT_PITCH: float = 2.0
	const SLAT_W: float = 1.78
	const SLAT_T: float = 0.32

	# North (-Z) and South (+Z) fence runs
	var x: float = x0 + SLAT_PITCH * 0.5
	while x < x1:
		for fz in [z0, z1]:
			var h_var: float = fh + (rng.next_float() - 0.5) * 0.32
			var basis := Basis.from_scale(Vector3(SLAT_W, h_var, SLAT_T))
			transforms.append(Transform3D(basis, Vector3(x, h_var * 0.5, fz)))
			var v: float = (rng.next_float() - 0.5) * 0.08
			colors.append(Color(
				clampf(COL_FENCE_SLAT_A.r + v, 0.0, 1.0),
				clampf(COL_FENCE_SLAT_A.g + v * 0.85, 0.0, 1.0),
				clampf(COL_FENCE_SLAT_A.b + v * 0.7, 0.0, 1.0)
			))
		x += SLAT_PITCH

	# West (-X) and East (+X) fence runs
	var z: float = z0 + SLAT_PITCH * 0.5
	while z < z1:
		for fx in [x0, x1]:
			var h_var: float = fh + (rng.next_float() - 0.5) * 0.32
			var basis := Basis.from_scale(Vector3(SLAT_T, h_var, SLAT_W))
			transforms.append(Transform3D(basis, Vector3(fx, h_var * 0.5, z)))
			var v: float = (rng.next_float() - 0.5) * 0.08
			colors.append(Color(
				clampf(COL_FENCE_SLAT_A.r + v, 0.0, 1.0),
				clampf(COL_FENCE_SLAT_A.g + v * 0.85, 0.0, 1.0),
				clampf(COL_FENCE_SLAT_A.b + v * 0.7, 0.0, 1.0)
			))
		z += SLAT_PITCH

	var mat := PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.80, 0.0, 5.0)
	var mmi := PropBatchHelper.create_multimesh_batch(slat, transforms, colors, mat, "BackyardFenceSlats")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Builds the merged vertical fence posts and horizontal stringer rails in 1 draw call.
static func build_fence_frame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var lo: Vector3 = BackyardBlueprint.YARD_MIN
	var hi: Vector3 = lo + BackyardBlueprint.YARD_SIZE
	var inset: float = BackyardBlueprint.FENCE_INSET_M
	var x0: float = lo.x + inset
	var x1: float = hi.x - inset
	var z0: float = lo.z + inset
	var z1: float = hi.z - inset
	var fh: float = BackyardBlueprint.FENCE_HEIGHT_M

	# Horizontal stringers along all 4 fence walls (interior face)
	var rail_w: float = x1 - x0
	var rail_d: float = z1 - z0
	for ry in [fh * 0.25, fh * 0.74]:
		_append_box(st, Vector3((x0 + x1) * 0.5, ry, z0 + 0.42), Vector3(rail_w, 0.55, 0.52), COL_FENCE_POST)
		_append_box(st, Vector3((x0 + x1) * 0.5, ry, z1 - 0.42), Vector3(rail_w, 0.55, 0.52), COL_FENCE_POST)
		_append_box(st, Vector3(x0 + 0.42, ry, (z0 + z1) * 0.5), Vector3(0.52, 0.55, rail_d), COL_FENCE_POST)
		_append_box(st, Vector3(x1 - 0.42, ry, (z0 + z1) * 0.5), Vector3(0.52, 0.55, rail_d), COL_FENCE_POST)

	# Sturdy vertical fence posts every 16m
	var px: float = x0
	while px <= x1 + 0.1:
		for pz in [z0 + 0.45, z1 - 0.45]:
			_append_box(st, Vector3(px, (fh + 0.6) * 0.5, pz), Vector3(1.1, fh + 0.6, 1.1), COL_FENCE_POST)
		px += 16.0

	var pz2: float = z0 + 16.0
	while pz2 <= z1 - 15.0:
		for px2 in [x0 + 0.45, x1 - 0.45]:
			_append_box(st, Vector3(px2, (fh + 0.6) * 0.5, pz2), Vector3(1.1, fh + 0.6, 1.1), COL_FENCE_POST)
		pz2 += 16.0

	return st.commit()


## Builds a single-draw-call MultiMeshInstance3D of stylized rounded foliage clusters populating
## garden-hedge-west, garden-hedge-east, and lush greenery peeking over the perimeter fence.
static func build_garden_hedges_multimesh() -> MultiMeshInstance3D:
	var puff := SphereMesh.new()
	puff.radius = 1.0
	puff.height = 2.0
	puff.radial_segments = 10
	puff.rings = 6

	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var rng := DeterministicRng.new(33419)

	# Populate the two collision-matched descent corridor hedges 1:1
	_append_hedge_volume_puffs(
		transforms, colors, rng,
		BackyardBlueprint.HEDGE_WEST_CENTER, BackyardBlueprint.HEDGE_WEST_HALF, 26
	)
	_append_hedge_volume_puffs(
		transforms, colors, rng,
		BackyardBlueprint.HEDGE_EAST_CENTER, BackyardBlueprint.HEDGE_EAST_HALF, 24
	)

	# Lush greenery & distant tree crowns peeking over the fence perimeter (strictly outside yard bounds)
	var lo: Vector3 = BackyardBlueprint.YARD_MIN
	var hi: Vector3 = lo + BackyardBlueprint.YARD_SIZE
	for i in range(28):
		var side: int = i % 4
		var t: float = (float(i / 4) + 0.5) / 7.0
		var pos := Vector3.ZERO
		if side == 0:
			pos = Vector3(lerpf(lo.x + 8.0, hi.x - 8.0, t), 9.5 + rng.next_float() * 4.5, lo.z - 5.0 - rng.next_float() * 8.0)
		elif side == 1:
			pos = Vector3(lerpf(lo.x + 8.0, hi.x - 8.0, t), 9.5 + rng.next_float() * 4.5, hi.z + 5.0 + rng.next_float() * 8.0)
		elif side == 2:
			pos = Vector3(lo.x - 5.0 - rng.next_float() * 8.0, 10.0 + rng.next_float() * 5.0, lerpf(lo.z + 10.0, hi.z - 10.0, t))
		else:
			pos = Vector3(hi.x + 5.0 + rng.next_float() * 8.0, 10.0 + rng.next_float() * 5.0, lerpf(lo.z + 10.0, hi.z - 10.0, t))
		var rx: float = 5.5 + rng.next_float() * 5.5
		var ry: float = 4.5 + rng.next_float() * 4.0
		var rz: float = 5.5 + rng.next_float() * 5.5
		var yaw: float = rng.next_float() * TAU
		transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(rx, ry, rz)), pos))
		var col: Color = COL_HEDGE_BASE.lerp(COL_HEDGE_LIGHT if i % 2 == 0 else COL_HEDGE_DARK, 0.32 + rng.next_float() * 0.25)
		colors.append(col)

	var mat := PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.75, 0.0, 0.0)
	var mmi := PropBatchHelper.create_multimesh_batch(puff, transforms, colors, mat, "BackyardGardenHedges")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Builds the two terracotta planters (patio-planter-a & patio-planter-b) with leafy ferns 1:1.
static func build_planters_mesh() -> ArrayMesh:
	var acc := EmergencyParts.PartAccum.new()
	var planter_specs := [
		{
			"center": BackyardBlueprint.PLANTER_A_CENTER,
			"radius": BackyardBlueprint.PLANTER_A_RADIUS,
			"hh": BackyardBlueprint.PLANTER_A_HALF_HEIGHT,
		},
		{
			"center": BackyardBlueprint.PLANTER_B_CENTER,
			"radius": BackyardBlueprint.PLANTER_B_RADIUS,
			"hh": BackyardBlueprint.PLANTER_B_HALF_HEIGHT,
		},
	]
	for spec in planter_specs:
		var c: Vector3 = spec["center"] as Vector3
		var r: float = float(spec["radius"])
		var hh: float = float(spec["hh"])
		var base_y: float = c.y - hh
		var pot_h: float = hh * 1.45
		# Tapered terracotta pot body
		acc.add_cylinder(
			r * 0.94, r * 0.70, pot_h, 12, COL_PLANTER_CLAY,
			Transform3D(Basis.IDENTITY, Vector3(c.x, base_y + pot_h * 0.5, c.z))
		)
		# Rolled terracotta top rim
		acc.add_cylinder(
			r * 1.0, r * 0.96, 0.65, 12, COL_PLANTER_RIM,
			Transform3D(Basis.IDENTITY, Vector3(c.x, base_y + pot_h - 0.15, c.z))
		)
		# Dark potting soil disc
		acc.add_cylinder(
			r * 0.86, r * 0.86, 0.18, 10, COL_SOIL_DARK,
			Transform3D(Basis.IDENTITY, Vector3(c.x, base_y + pot_h + 0.08, c.z))
		)
		# Stylized leafy fern / shrub fronds crowning the pot (kept inside cylinder top)
		var crown_y: float = base_y + pot_h + 0.45
		for fi in range(7):
			var ang: float = float(fi) * (TAU / 7.0) + 0.2
			var frond_basis := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, 0.48)
			var frond_pos := Vector3(c.x + cos(ang) * r * 0.36, crown_y + 0.65, c.z + sin(ang) * r * 0.36)
			var f_col: Color = COL_HEDGE_LIGHT if fi % 2 == 0 else COL_HEDGE_BASE
			acc.add_box(frond_pos, Vector3(0.95, 2.2, 0.26), f_col, frond_basis)
		acc.add_box(Vector3(c.x, crown_y + 0.8, c.z), Vector3(1.8, 1.8, 1.8), COL_HEDGE_LIGHT)

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


## Builds a detail-tier clutter MultiMeshInstance3D of grass tufts, garden pebbles, and soft
## flower accents tucked around the deck border and hedge skirts (never blocking patio sightlines).
static func build_yard_clutter_multimesh() -> MultiMeshInstance3D:
	var tuft := BoxMesh.new()
	tuft.size = Vector3(1.0, 1.0, 1.0)

	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var rng := DeterministicRng.new(91823)

	var flower_palette: Array[Color] = [
		Color(0.95, 0.82, 0.25),
		Color(0.92, 0.48, 0.56),
		Color(0.96, 0.95, 0.88),
	]

	# Grass tufts & pebbles scattered across the lawn corridor (x: -32..+10) and deck skirt
	for i in range(64):
		var gx: float = lerpf(-32.0, 9.0, rng.next_float())
		var gz: float = lerpf(-56.0, 56.0, rng.next_float())
		var yaw: float = rng.next_float() * TAU
		if i % 4 == 0:
			# Smooth river pebble
			var pw: float = 0.55 + rng.next_float() * 0.65
			var ph: float = 0.24 + rng.next_float() * 0.22
			transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(pw, ph, pw * 0.82)), Vector3(gx, ph * 0.45, gz)))
			colors.append(COL_PEBBLE_BED.lerp(COL_CINDER_BLOCK, rng.next_float() * 0.5))
		else:
			# Stylized grass blade cluster
			var gw: float = 0.65 + rng.next_float() * 0.75
			var gh: float = 0.45 + rng.next_float() * 0.70
			transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(gw, gh, gw * 0.45)), Vector3(gx, gh * 0.45, gz)))
			colors.append(COL_GRASS_WARM if i % 2 == 0 else COL_HEDGE_BASE)

	# Soft garden flower dots along hedge fronts
	for fi in range(18):
		var is_west: bool = (fi < 9)
		var hc: Vector3 = BackyardBlueprint.HEDGE_WEST_CENTER if is_west else BackyardBlueprint.HEDGE_EAST_CENTER
		var hh: Vector3 = BackyardBlueprint.HEDGE_WEST_HALF if is_west else BackyardBlueprint.HEDGE_EAST_HALF
		var fx: float = hc.x + (rng.next_float() * 2.0 - 1.0) * (hh.x - 2.0)
		var fz: float = hc.z + (hh.z + 0.6 if is_west else -hh.z - 0.6)
		var fy: float = 1.2 + rng.next_float() * 2.2
		var fs: float = 0.52 + rng.next_float() * 0.30
		transforms.append(Transform3D(Basis.from_scale(Vector3(fs, fs, fs)), Vector3(fx, fy, fz)))
		colors.append(flower_palette[fi % flower_palette.size()])

	var mat := PropBatchHelper.create_world_prop_material(Color.WHITE, null, true, 0.78, 0.0, 0.0)
	var mmi := PropBatchHelper.create_multimesh_batch(tuft, transforms, colors, mat, "BackyardClutter")
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


## Builds warm patio string-light bulbs along the deck rim & fence top (visible in sunset/night).
static func build_patio_string_lights_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var c: Vector3 = BackyardBlueprint.DECK_CENTER
	var h: Vector3 = BackyardBlueprint.DECK_HALF
	var deck_x: float = c.x + h.x + 0.3
	var deck_y: float = c.y + h.y - 0.7
	for i in range(9):
		var bz: float = lerpf(c.z - h.z + 2.5, c.z + h.z - 2.5, float(i) / 8.0)
		var sag: float = sin(float(i) / 8.0 * PI) * 0.75
		_append_box(st, Vector3(deck_x, deck_y - sag, bz), Vector3(0.55, 0.55, 0.55), COL_BULB_WARM)

	var hi: Vector3 = BackyardBlueprint.YARD_MIN + BackyardBlueprint.YARD_SIZE
	var lo: Vector3 = BackyardBlueprint.YARD_MIN
	var lamp_y: float = BackyardBlueprint.FENCE_HEIGHT_M + 0.55
	for j in range(7):
		var lx: float = lerpf(-24.0, hi.x - 10.0, float(j) / 6.0)
		_append_box(st, Vector3(lx, lamp_y, lo.z + BackyardBlueprint.FENCE_INSET_M + 0.5), Vector3(0.75, 0.75, 0.75), COL_BULB_WARM)
		_append_box(st, Vector3(lx, lamp_y, hi.z - BackyardBlueprint.FENCE_INSET_M - 0.5), Vector3(0.75, 0.75, 0.75), COL_BULB_WARM)

	return st.commit()


static func _append_hedge_volume_puffs(
	transforms: Array[Transform3D],
	colors: PackedColorArray,
	rng: DeterministicRng,
	center: Vector3,
	half_ext: Vector3,
	count: int
) -> void:
	for i in range(count):
		var u: float = (float(i) + 0.5) / float(count)
		var px: float = center.x + lerpf(-half_ext.x + 2.0, half_ext.x - 2.0, u) + (rng.next_float() - 0.5) * 2.4
		var pz: float = center.z + (rng.next_float() - 0.5) * (half_ext.z * 1.15)
		var top_layer: bool = (i % 3 == 0)
		var py: float = (center.y + half_ext.y * 0.25) if top_layer else (center.y - half_ext.y * 0.22)
		var rx: float = 3.2 + rng.next_float() * 2.4
		var ry: float = (2.4 + rng.next_float() * 1.4) if top_layer else (2.6 + rng.next_float() * 1.2)
		var rz: float = 3.0 + rng.next_float() * 2.0
		var yaw: float = rng.next_float() * TAU
		transforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(rx, ry, rz)), Vector3(px, py, pz)))
		var col: Color = COL_HEDGE_LIGHT if top_layer else (COL_HEDGE_BASE if i % 2 == 0 else COL_HEDGE_DARK)
		colors.append(col)


static func _append_cinder_block(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	color: Color,
	rotated_90: bool = false
) -> void:
	var sx: float = size.z if rotated_90 else size.x
	var sz: float = size.x if rotated_90 else size.z
	_append_box(st, center, Vector3(sx, size.y, sz), color)
	# Recessed dark hollow-core cavities on visible side faces for authentic cinder-block silhouette
	if not rotated_90:
		var hole_w: float = sx * 0.26
		var hole_h: float = size.y * 0.56
		for sgn in [-1.0, 1.0]:
			_append_box(
				st,
				Vector3(center.x + sgn * sx * 0.23, center.y, center.z),
				Vector3(hole_w, hole_h, sz + 0.06),
				COL_CINDER_CORE
			)
	else:
		var hole_d: float = sz * 0.26
		var hole_h: float = size.y * 0.56
		for sgn in [-1.0, 1.0]:
			_append_box(
				st,
				Vector3(center.x, center.y, center.z + sgn * sz * 0.23),
				Vector3(sx + 0.06, hole_h, hole_d),
				COL_CINDER_CORE
			)


static func _append_box(st: SurfaceTool, center: Vector3, size: Vector3, color: Color) -> void:
	FinaleRigProvider._append_oriented_box(st, center, size, color, Basis.IDENTITY)


static func _append_oriented_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	normal: Vector3,
	color: Color
) -> void:
	FinaleRigProvider._append_quad(st, a, b, c, d, normal, color)
