class_name TrackCircuitBuilder extends RefCounted
## Pure RefCounted closed-loop 3D circuit generator with C1 Hermite/Catmull-Rom closure,
## style/length/width/elevation shaping, obstacle-aware control stations, and optional
## tangent-matched finale spurs.

const SAMPLE_SPACING_M: float = 0.65
const CLEARANCE_HEIGHT_M: float = 1.6


static func build_circuit(
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	style_id: String = "mixed",
	width_meters: float = 9.8,
	p_seed: int = 12345,
	course_id: String = "",
	course_name: String = "",
	subtitle: String = "",
	difficulty: String = "",
	build_finale_spur: bool = true,
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	min_length: float = 0.0,
	max_length: float = 0.0,
	elevation_profile: String = "rolling",
	narrowings_intensity: int = 4,
	hazards_intensity: int = 4,
	disabled_hazards: PackedStringArray = PackedStringArray(),
	track_type_id: String = "toy-plastic",
	rail_height_meters: float = 0.36,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M,
	finale_id: String = ""
) -> SimTypes.TrackCourseData:
	var bp := blueprint if blueprint != null else OverSeaBlueprint.create()
	var car_w_m: float = TrackGeometry.clamp_car_width(car_width_meters)
	var cat := SceneCatalogLoader.load_catalog()
	var track_meta: SceneCatalogLoader.TrackTypeMeta = cat.get_track_type(track_type_id) if cat != null else null
	var width_m: float = TrackGeometry.effective_track_width(width_meters, car_w_m, track_meta)
	var half_width: float = width_m * 0.5
	var eff_track_type_id: String = track_meta.id if track_meta != null else SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID
	var eff_rail_h: float = clampf(
		rail_height_meters if rail_height_meters > 0.0 else (track_meta.default_rail_height_meters if track_meta != null else 0.36),
		SceneCatalogLoader.MIN_RAIL_HEIGHT_M,
		SceneCatalogLoader.MAX_RAIL_HEIGHT_M
	)
	var eff_ceiling_h: float = maxf(0.0, track_meta.ceiling_height_meters if track_meta != null else 0.0)
	var max_bank_deg: float = track_meta.max_bank_deg if track_meta != null else 65.0
	var supports_hazards: bool = track_meta.has_trait("supports-hazards") if track_meta != null else true
	var style: String = TrackPresets.normalize_style_id(style_id)
	var elev: String = "flat" if elevation_profile == "flat" else "rolling"
	var rng := DeterministicRng.new(p_seed)

	var stations := _build_circuit_stations(bp, half_width, rng, style, min_length, max_length, elev, endcap, finale_id)
	var course := TrackGeometry.CourseData.new()
	var cursor := TrackGeometry.BuilderCursor.new()
	cursor.s = 0.0
	cursor.segment_index = 0

	var m: int = stations.size()
	for seg_i in range(m):
		var p_prev: Vector3 = stations[(seg_i - 1 + m) % m]
		var p0: Vector3 = stations[seg_i]
		var p1: Vector3 = stations[(seg_i + 1) % m]
		var p_next: Vector3 = stations[(seg_i + 2) % m]

		var seg_start_pt := _eval_bspline(p_prev, p0, p1, p_next, 0.0)
		var seg_end_pt := _eval_bspline(p_prev, p0, p1, p_next, 1.0)
		var seg_dist: float = maxf(2.0, seg_start_pt.distance_to(seg_end_pt))
		var steps: int = maxi(10, int(ceil(seg_dist / SAMPLE_SPACING_M)))

		for step_i in range(steps):
			var u: float = float(step_i) / float(steps)
			var pos := _eval_bspline(p_prev, p0, p1, p_next, u)
			var deriv := _eval_bspline_deriv(p_prev, p0, p1, p_next, u)
			var tangent := Vec3Math.safe_normalize(deriv, Vector3.RIGHT)
			var flat_right := Vec3Math.safe_normalize(Vector3(-tangent.z, 0.0, tangent.x), Vector3.RIGHT)
			var normal := Vec3Math.safe_normalize(flat_right.cross(tangent), Vector3.UP)
			TrackGeometry._push_sample(
				cursor, course.samples, half_width, pos, tangent, normal,
				0.0, false, false, 0.0
			)
		cursor.segment_index += 1

	# Append exact closing sample matching samples[0] for C2 periodic seam continuity.
	if course.samples.size() >= 2:
		var first := course.samples[0]
		var last_before := course.samples[course.samples.size() - 1]
		var closing_ds: float = first.pos.distance_to(last_before.pos)
		cursor.s += maxf(1e-3, closing_ds)
		var close_smp := SimTypes.TrackSampleData.new()
		TrackGeometry.copy_sample_into(first, close_smp)
		close_smp.s = cursor.s
		close_smp.segment_index = cursor.segment_index
		course.samples.append(close_smp)

	TrackGeometry.recompute_curvatures(course.samples, 0, true)
	_apply_periodic_banking(course.samples, half_width, style, max_bank_deg)
	TrackRelaxer.compute_guard_intensities(course.samples, true)

	# Keep seam sample bank/normal/right synchronized with samples[0].
	if course.samples.size() >= 2:
		var f0 := course.samples[0]
		var fn := course.samples[course.samples.size() - 1]
		fn.tangent = f0.tangent
		fn.normal = f0.normal
		fn.right = f0.right
		fn.bank_angle = f0.bank_angle
		fn.curvature_normal = f0.curvature_normal
		fn.curvature_lateral = f0.curvature_lateral

	var total_len: float = course.samples[course.samples.size() - 1].s if not course.samples.is_empty() else 0.0

	course.checkpoints.clear()
	course.checkpoints.append(total_len * 0.25)
	course.checkpoints.append(total_len * 0.5)
	course.checkpoints.append(total_len * 0.75)
	course.checkpoints.append(total_len)

	var default_gate_s: float = 22.0 if width_m <= 1.8 else (15.4 if width_m <= 3.5 else 12.6)
	var gate_s: float = clampf(default_gate_s, 6.0, maxf(7.0, total_len * 0.22))

	var adj: String = TrackPresets.NAME_ADJECTIVES[absi(p_seed) % TrackPresets.NAME_ADJECTIVES.size()]
	var noun: String = TrackPresets.NAME_NOUNS[absi(int(floor(float(p_seed) / 7.0))) % TrackPresets.NAME_NOUNS.size()]
	course.id = course_id if not course_id.is_empty() else ("circuit-%s-%s-%d-%.1fm" % [bp.location_id, style, p_seed, width_m])
	course.name = course_name if not course_name.is_empty() else ("%s Circuit" % adj if style == "mixed" else "%s %s Circuit" % [adj, noun])
	course.subtitle = subtitle if not subtitle.is_empty() else ("Closed-loop %s · %s · %s" % [bp.location_id, style, elev])
	course.difficulty = difficulty if not difficulty.is_empty() else ("Pro" if style == "twisty" else "Intermediate")
	course.par_time_sec = maxf(10.0, roundf((total_len / (22.0 if style == "highway" else 18.0)) * 10.0) / 10.0)
	course.total_length = total_len
	course.lap_length = total_len
	course.topology = "circuit"
	course.is_closed_loop = true
	course.track_type_id = eff_track_type_id
	course.track_width_meters = width_m
	course.track_half_width = half_width
	course.rail_height_meters = eff_rail_h
	course.ceiling_height_meters = eff_ceiling_h
	course.car_width_meters = car_w_m
	course.start_gate_s = gate_s
	course.start_elevation = course.samples[0].pos.y if not course.samples.is_empty() else bp.min_track_y
	course.loop_count = 0
	course.jump_count = 0
	course.seed = p_seed
	course.is_procedural = true
	course.floor_y = bp.floor_y
	course.out_of_bounds_y = bp.out_of_bounds_y
	course.location_id = bp.location_id

	var first_smp := course.samples[0]
	var splash := SimTypes.OceanSplashZoneData.new()
	splash.center = Vector3(first_smp.pos.x, bp.floor_y, first_smp.pos.z)
	splash.radius = 12.0
	splash.water_level = bp.floor_y
	splash.entry_forward = Vec3Math.safe_normalize(Vector3(first_smp.tangent.x, 0.0, first_smp.tangent.z), Vector3.RIGHT)
	course.splash_zone = splash

	if endcap != null:
		course.finale_arch_inset = endcap.finale_arch_inset

	if build_finale_spur:
		_attach_finale_spur(course, bp, half_width, endcap, finale_id)

	var avoid_spur_s: float = course.spur_branch_s if course.finale_spur != null else -1.0
	var avoid_spur_r: float = (half_width * 2.5 + 14.0) if course.finale_spur != null else 0.0
	if supports_hazards:
		TrackNarrowing.apply_narrowings(
			course.samples,
			0,
			half_width,
			narrowings_intensity,
			p_seed,
			true,
			gate_s + 14.0,
			total_len - 22.0,
			avoid_spur_s,
			avoid_spur_r,
			car_w_m
		)
		var allowed_hazards := TrackHazards.filter_allowed_hazards(
			track_meta.supported_hazards if track_meta != null else PackedStringArray(),
			disabled_hazards
		)
		if track_meta == null or not allowed_hazards.is_empty():
			TrackHazards.apply_hazards(
				course,
				0,
				hazards_intensity,
				p_seed,
				true,
				gate_s + 65.0,
				total_len - 24.0,
				avoid_spur_s,
				avoid_spur_r,
				allowed_hazards
			)

	course.chunks = TrackGeometry.build_course_chunks(course)
	return course


static func _eval_bspline(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: float) -> Vector3:
	var u2: float = u * u
	var u3: float = u2 * u
	var om: float = 1.0 - u
	var b0: float = om * om * om
	var b1: float = 3.0 * u3 - 6.0 * u2 + 4.0
	var b2: float = -3.0 * u3 + 3.0 * u2 + 3.0 * u + 1.0
	var b3: float = u3
	return (p0 * b0 + p1 * b1 + p2 * b2 + p3 * b3) * (1.0 / 6.0)


static func _eval_bspline_deriv(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u: float) -> Vector3:
	var u2: float = u * u
	var om: float = 1.0 - u
	var d0: float = -3.0 * om * om
	var d1: float = 9.0 * u2 - 12.0 * u
	var d2: float = -9.0 * u2 + 6.0 * u + 3.0
	var d3: float = 3.0 * u2
	return (p0 * d0 + p1 * d1 + p2 * d2 + p3 * d3) * (1.0 / 6.0)


static func _estimate_perimeter(stations: Array[Vector3]) -> float:
	var n: int = stations.size()
	if n < 2:
		return 0.0
	var total: float = 0.0
	for i in range(n):
		total += stations[i].distance_to(stations[(i + 1) % n])
	return total


static func _build_circuit_stations(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	rng: DeterministicRng,
	style: String,
	min_length: float,
	max_length: float,
	elev: String,
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	finale_id: String = ""
) -> Array[Vector3]:
	if bp.uses_spatial_routing():
		return _build_enclosed_circuit_stations(bp, half_width, rng, style, elev, endcap, finale_id, min_length, max_length)

	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset: float = half_width + 3.0
	var avail_x: float = maxf(16.0, (max_p.x - min_p.x) - inset * 2.0)
	var avail_z: float = maxf(16.0, (max_p.z - min_p.z) - inset * 2.0)
	var center := bp.world_bounds.get_center()
	var is_open := not bp.is_enclosed and avail_x > 220.0

	var rx: float
	var rz: float
	if is_open:
		if style == "highway":
			rx = 58.0 + rng.next_float() * 18.0
			rz = 32.0 + rng.next_float() * 12.0
		elif style == "twisty":
			rx = 40.0 + rng.next_float() * 16.0
			rz = 34.0 + rng.next_float() * 14.0
		else:
			rx = 42.0 + rng.next_float() * 24.0
			rz = 30.0 + rng.next_float() * 22.0
		center = Vector3.ZERO
	else:
		rx = maxf(8.0, avail_x * 0.44)
		rz = maxf(8.0, avail_z * 0.44)

	var base_y: float = clampf(bp.min_track_y + 2.4, bp.min_track_y + 0.6, bp.max_track_y - 3.0)
	var max_hill_amp: float = 0.0 if elev == "flat" else clampf((bp.max_track_y - base_y - 2.4) * 0.45, 0.6, 5.5)

	var archetype: int = int(floor(rng.next_float() * 3.0)) % 3
	if style == "highway":
		archetype = 0
	elif style == "twisty":
		archetype = 1
	elif archetype == 2 and (rx < 24.0 or rz < 20.0 or elev == "flat" or (bp.max_track_y - bp.min_track_y) < 11.0 or not bp.obstacles.is_empty() or (half_width >= 4.5 and max_length > 0.0 and max_length < 320.0)):
		archetype = 1

	var stations: Array[Vector3] = []
	if archetype == 2:
		var count: int = 12
		var bridge_clear: float = minf(6.2, (bp.max_track_y - base_y) * 0.65)
		for i in range(count):
			# Start at the outer rim (+0.25 turn) rather than the center crossing (theta=0).
			var theta: float = (float(i) / float(count) + 0.25) * TAU
			var x: float = center.x + sin(theta) * rx
			var z: float = center.z + sin(theta) * cos(theta) * rz * 1.65
			var y: float = base_y + (0.5 + 0.5 * cos(theta)) * bridge_clear
			stations.append(Vector3(x, y, z))
	elif style == "twisty":
		var count: int = 16
		var phase: float = rng.next_float() * TAU
		for i in range(count):
			var theta: float = (float(i) / float(count)) * TAU
			var rad_mod: float = clampf(
				0.88 + 0.14 * sin(theta * 3.0 + phase) + 0.06 * cos(theta * 5.0),
				0.72,
				1.14
			)
			var x: float = center.x + cos(theta) * rx * rad_mod
			var z: float = center.z + sin(theta) * rz * rad_mod
			var y: float = base_y if elev == "flat" else (base_y + sin(theta * 2.0 + phase) * max_hill_amp * 0.7)
			stations.append(Vector3(x, y, z))
	else:
		var count: int = 12
		var kidney_pinch: float = (
			(0.02 + rng.next_float() * 0.05) if style == "highway"
			else ((0.30 + rng.next_float() * 0.12) if archetype == 1 else (0.06 + rng.next_float() * 0.08))
		)
		var phase: float = rng.next_float() * TAU
		for i in range(count):
			var theta: float = (float(i) / float(count)) * TAU
			var rad_mod: float = 1.0 - kidney_pinch * pow(maxf(0.0, sin(theta)), 2.0)
			var x: float = center.x + cos(theta) * rx * rad_mod
			var z: float = center.z + sin(theta) * rz * rad_mod
			var y: float = base_y if elev == "flat" else (base_y + sin(theta * 2.0 + phase) * max_hill_amp * 0.65)
			stations.append(Vector3(x, y, z))

	# Scale open-world circuit footprint to honor length bucket (short..marathon).
	# Account for ~4.5% B-spline convex-hull perimeter contraction and ensure figure-8 hairpins stay wide.
	var bspline_len_factor: float = 0.94 if archetype == 2 else 0.96
	var min_safe_circ: float = TAU * (half_width * (4.4 if archetype == 2 else 3.6) + 8.0)
	if is_open and max_length > 0.0:
		var lo: float = clampf(min_length if min_length > 0.0 else 120.0, 120.0, 1000.0)
		var hi: float = clampf(max_length, lo, 1000.0)
		var target_circ: float = lo + rng.next_float() * (hi - lo)
		var cur_perim: float = maxf(20.0, _estimate_perimeter(stations) * bspline_len_factor)
		var desired: float = maxf(target_circ, min_safe_circ)
		var scale: float = clampf(desired / cur_perim, 0.45, 3.8)
		for i in range(stations.size()):
			var p := stations[i]
			stations[i] = Vector3(center.x + (p.x - center.x) * scale, p.y, center.z + (p.z - center.z) * scale)
	elif is_open:
		var cur_open_perim: float = maxf(20.0, _estimate_perimeter(stations) * bspline_len_factor)
		if cur_open_perim < min_safe_circ:
			var up_scale: float = clampf(min_safe_circ / cur_open_perim, 1.0, 3.8)
			for i in range(stations.size()):
				var p := stations[i]
				stations[i] = Vector3(center.x + (p.x - center.x) * up_scale, p.y, center.z + (p.z - center.z) * up_scale)

	_smooth_tight_stations(stations, half_width, archetype == 2)

	return stations


class _FloorGrid extends RefCounted:
	var min_x: float = 0.0
	var min_z: float = 0.0
	var step: float = 2.5
	var nx: int = 0
	var nz: int = 0
	var base_y: float = 1.6
	var half_width: float = 2.1
	var walkable: PackedByteArray = PackedByteArray()
	var comp_id: PackedInt32Array = PackedInt32Array()
	var main_comp: int = -1
	var main_centroid: Vector2 = Vector2.ZERO

	func cell_to_world(ix: int, iz: int) -> Vector3:
		return Vector3(min_x + (float(ix) + 0.5) * step, base_y, min_z + (float(iz) + 0.5) * step)

	func world_to_cell(p: Vector3) -> Vector2i:
		var ix: int = clampi(int(floor((p.x - min_x) / step)), 0, nx - 1)
		var iz: int = clampi(int(floor((p.z - min_z) / step)), 0, nz - 1)
		return Vector2i(ix, iz)

	func idx(ix: int, iz: int) -> int:
		return iz * nx + ix

	func in_bounds(ix: int, iz: int) -> bool:
		return ix >= 0 and ix < nx and iz >= 0 and iz < nz

	func is_main_cell(ix: int, iz: int) -> bool:
		return in_bounds(ix, iz) and comp_id[idx(ix, iz)] == main_comp

	func find_nearest_main_cell(p: Vector3, max_radius_cells: int = 6) -> Vector2i:
		if main_comp < 0:
			return Vector2i(-1, -1)
		var c := world_to_cell(p)
		if is_main_cell(c.x, c.y):
			return c
		var best := Vector2i(-1, -1)
		var best_d2: float = INF
		for r in range(1, max_radius_cells + 1):
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if absi(dx) != r and absi(dz) != r:
						continue
					var cx: int = c.x + dx
					var cz: int = c.y + dz
					if not is_main_cell(cx, cz):
						continue
					var wp := cell_to_world(cx, cz)
					var d2: float = (wp.x - p.x) * (wp.x - p.x) + (wp.z - p.z) * (wp.z - p.z)
					if d2 < best_d2:
						best_d2 = d2
						best = Vector2i(cx, cz)
			if best.x >= 0:
				return best
		return best


static func _build_floor_grid(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	base_y: float
) -> _FloorGrid:
	var g := _FloorGrid.new()
	var min_p := bp.world_bounds.position
	var size := bp.world_bounds.size
	g.step = maxf(2.0, maxf(size.x, size.z) / 36.0)
	g.nx = maxi(4, int(ceil(size.x / g.step)))
	g.nz = maxi(4, int(ceil(size.z / g.step)))
	g.min_x = min_p.x
	g.min_z = min_p.z
	g.base_y = base_y
	g.half_width = half_width
	var total: int = g.nx * g.nz
	g.walkable.resize(total)
	g.comp_id.resize(total)
	g.comp_id.fill(-1)

	for iz in range(g.nz):
		for ix in range(g.nx):
			var wp := g.cell_to_world(ix, iz)
			g.walkable[g.idx(ix, iz)] = 1 if bp.is_point_clear(wp, half_width, CLEARANCE_HEIGHT_M) else 0

	var best_comp: int = -1
	var best_count: int = 0
	var next_comp: int = 0
	var queue: Array[Vector2i] = []
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for iz in range(g.nz):
		for ix in range(g.nx):
			var start_i: int = g.idx(ix, iz)
			if g.walkable[start_i] == 0 or g.comp_id[start_i] >= 0:
				continue
			var cid: int = next_comp
			next_comp += 1
			g.comp_id[start_i] = cid
			queue.clear()
			queue.append(Vector2i(ix, iz))
			var head: int = 0
			var sum_x: float = 0.0
			var sum_z: float = 0.0
			while head < queue.size():
				var cur: Vector2i = queue[head]
				head += 1
				var wp := g.cell_to_world(cur.x, cur.y)
				sum_x += wp.x
				sum_z += wp.z
				for d in dirs:
					var nx_c: int = cur.x + d.x
					var nz_c: int = cur.y + d.y
					if not g.in_bounds(nx_c, nz_c):
						continue
					var ni: int = g.idx(nx_c, nz_c)
					if g.walkable[ni] == 1 and g.comp_id[ni] < 0:
						g.comp_id[ni] = cid
						queue.append(Vector2i(nx_c, nz_c))
			if head > best_count:
				best_count = head
				best_comp = cid
				g.main_centroid = Vector2(sum_x / float(head), sum_z / float(head))
	g.main_comp = best_comp
	return g


static func _is_chord_clear(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	a: Vector3,
	b: Vector3,
	half_width: float,
	spacing: float = 1.2
) -> bool:
	var dist: float = a.distance_to(b)
	var steps: int = maxi(2, int(ceil(dist / spacing)))
	for i in range(steps + 1):
		var u: float = float(i) / float(steps)
		if not bp.is_point_clear(a.lerp(b, u), half_width, CLEARANCE_HEIGHT_M):
			return false
	return true


static func _find_grid_path(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	grid: _FloorGrid,
	start_pt: Vector3,
	goal_pt: Vector3
) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var sc := grid.find_nearest_main_cell(start_pt, 6)
	var gc := grid.find_nearest_main_cell(goal_pt, 6)
	if sc.x < 0 or gc.x < 0 or sc == gc:
		return out

	var total: int = grid.nx * grid.nz
	var came_from := PackedInt32Array()
	came_from.resize(total)
	came_from.fill(-1)
	var g_score := PackedFloat32Array()
	g_score.resize(total)
	g_score.fill(INF)
	var closed := PackedByteArray()
	closed.resize(total)

	var s_i: int = grid.idx(sc.x, sc.y)
	var g_i: int = grid.idx(gc.x, gc.y)
	g_score[s_i] = 0.0
	var open: Array[int] = [s_i]
	var dirs: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
	]

	var found: bool = false
	while not open.is_empty():
		var best_pos: int = 0
		var best_f: float = INF
		for oi in range(open.size()):
			var ci: int = open[oi]
			var cx: int = ci % grid.nx
			var cz: int = int(ci / grid.nx)
			var h: float = Vector2(float(gc.x - cx), float(gc.y - cz)).length()
			var f: float = g_score[ci] + h
			if f < best_f:
				best_f = f
				best_pos = oi
		var cur_i: int = open[best_pos]
		open.remove_at(best_pos)
		if cur_i == g_i:
			found = true
			break
		if closed[cur_i] == 1:
			continue
		closed[cur_i] = 1

		var ux: int = cur_i % grid.nx
		var uz: int = int(cur_i / grid.nx)
		for d in dirs:
			var vx: int = ux + d.x
			var vz: int = uz + d.y
			if not grid.is_main_cell(vx, vz):
				continue
			if d.x != 0 and d.y != 0:
				if not grid.is_main_cell(ux + d.x, uz) or not grid.is_main_cell(ux, uz + d.y):
					continue
			var vi: int = grid.idx(vx, vz)
			if closed[vi] == 1:
				continue
			var step_cost: float = 1.4142 if (d.x != 0 and d.y != 0) else 1.0
			var tent: float = g_score[cur_i] + step_cost
			if tent < g_score[vi]:
				came_from[vi] = cur_i
				g_score[vi] = tent
				if not open.has(vi):
					open.append(vi)

	if not found:
		return out

	var raw_pts: Array[Vector3] = []
	var trace_i: int = g_i
	while trace_i >= 0:
		var tx: int = trace_i % grid.nx
		var tz: int = int(trace_i / grid.nx)
		raw_pts.append(grid.cell_to_world(tx, tz))
		if trace_i == s_i:
			break
		trace_i = came_from[trace_i]
	raw_pts.reverse()
	if raw_pts.size() <= 2:
		return out

	# Greedy line-of-sight simplification keeping only essential turning waypoints.
	var anchor_idx: int = 0
	var last_idx: int = raw_pts.size() - 1
	while anchor_idx < last_idx:
		var far_idx: int = anchor_idx + 1
		var probe_idx: int = last_idx
		while probe_idx > anchor_idx + 1:
			var pa: Vector3 = start_pt if anchor_idx == 0 else raw_pts[anchor_idx]
			var pb: Vector3 = goal_pt if probe_idx == last_idx else raw_pts[probe_idx]
			if _is_chord_clear(bp, pa, pb, grid.half_width, 1.1):
				far_idx = probe_idx
				break
			probe_idx -= 1
		if far_idx < last_idx:
			out.append(raw_pts[far_idx])
		anchor_idx = far_idx
	return out


static func _build_enclosed_circuit_stations(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	rng: DeterministicRng,
	style: String,
	elev: String,
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	finale_id: String = "",
	min_length: float = 0.0,
	max_length: float = 0.0
) -> Array[Vector3]:
	if KidsBedroomRoutes.handles_blueprint(bp):
		var kb_stations := KidsBedroomRoutes.build_circuit_stations(
			bp, half_width, rng, style, elev, min_length, max_length
		)
		if finale_id != "shelf-slot":
			_rotate_stations_for_finale_exit(bp, kb_stations, half_width, endcap, finale_id)
		return kb_stations

	var floor_y_lo: float = maxf(bp.world_bounds.position.y, bp.min_track_y) + 0.1
	var ceil_y_hi: float = minf(
		bp.world_bounds.position.y + bp.world_bounds.size.y - CLEARANCE_HEIGHT_M - 0.1,
		bp.max_track_y - 0.1
	)
	var base_y: float = clampf(bp.min_track_y + 0.8, floor_y_lo, minf(ceil_y_hi, bp.min_track_y + 3.2))
	var center := bp.world_bounds.get_center()
	var center_xz := Vector2(center.x, center.z)
	var is_flat: bool = elev == "flat"
	var grid := _build_floor_grid(bp, half_width, base_y)
	var loop_center: Vector2 = grid.main_centroid if grid.main_comp >= 0 else center_xz

	var targets := _collect_grounded_anchor_stations(bp, half_width, base_y, is_flat, loop_center, grid)
	_append_perimeter_corridor_stations(bp, half_width, base_y, is_flat, style, rng, loop_center, grid, targets)
	if targets.size() < 4:
		_append_fallback_clear_ring(bp, half_width, base_y, is_flat, loop_center, targets)

	var cw: bool = rng.next_float() < 0.5
	_order_stations_around_center(targets, loop_center, cw)
	_dedupe_close_stations(targets, maxf(8.0, half_width * 2.2))
	_prune_tight_reversals(targets, half_width)
	if targets.size() < 4:
		_append_fallback_clear_ring(bp, half_width, base_y, is_flat, loop_center, targets)
		_order_stations_around_center(targets, loop_center, cw)

	var stations := _connect_targets_via_grid(bp, grid, targets, half_width)
	_dedupe_close_stations(stations, maxf(4.8, half_width * 1.15))

	if not is_flat:
		_apply_enclosed_rolling_elevation(bp, stations, half_width, base_y, rng)

	_smooth_enclosed_stations(bp, stations, half_width)
	_validate_and_repair_bspline_stations(bp, stations, half_width, true, loop_center)
	_rotate_stations_for_finale_exit(bp, stations, half_width, endcap, finale_id)
	return stations


static func _collect_grounded_anchor_stations(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	base_y: float,
	is_flat: bool,
	center_xz: Vector2,
	grid: _FloorGrid
) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var floor_y_lo: float = maxf(bp.world_bounds.position.y, bp.min_track_y) - 0.4
	var ceil_y_hi: float = minf(
		bp.world_bounds.position.y + bp.world_bounds.size.y - CLEARANCE_HEIGHT_M - 0.1,
		bp.max_track_y - 0.1
	)
	var floor_band_max_y: float = minf(ceil_y_hi, bp.min_track_y + 10.0)
	var min_sep: float = maxf(6.5, half_width * 1.6)

	for anchor in bp.anchors:
		if anchor == null or not anchor.required_segments.is_empty():
			continue
		if anchor.entry_pos.y < floor_y_lo or anchor.exit_pos.y < floor_y_lo:
			continue
		if anchor.entry_pos.y > floor_band_max_y or anchor.exit_pos.y > floor_band_max_y:
			continue

		var fracs: Array[float] = [0.0, 0.5, 1.0]
		for t in fracs:
			var raw_pt := anchor.entry_pos.lerp(anchor.exit_pos, t)
			if t > 0.1 and t < 0.9 and Vector2(raw_pt.x - center_xz.x, raw_pt.z - center_xz.y).length() < 4.5:
				continue
			var resolved := _resolve_anchor_sample_point(bp, anchor, t, raw_pt, half_width, base_y, is_flat)
			if not bp.is_point_clear(resolved, half_width, CLEARANCE_HEIGHT_M):
				continue
			if grid.main_comp >= 0:
				var cell := grid.world_to_cell(resolved)
				if not grid.is_main_cell(cell.x, cell.y):
					var snapped := grid.find_nearest_main_cell(resolved, 2)
					if snapped.x < 0:
						continue
					var wp := grid.cell_to_world(snapped.x, snapped.y)
					resolved = Vector3(wp.x, resolved.y, wp.z)
			if _is_too_close_to_any(resolved, out, min_sep):
				continue
			out.append(resolved)
	return out


static func _resolve_anchor_sample_point(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	anchor: LocationBlueprint.LandmarkAnchor,
	t: float,
	raw_pt: Vector3,
	half_width: float,
	base_y: float,
	is_flat: bool
) -> Vector3:
	var candidate := Vector3(raw_pt.x, base_y if is_flat else raw_pt.y, raw_pt.z)
	if bp.is_point_clear(candidate, half_width, CLEARANCE_HEIGHT_M):
		return candidate
	if is_flat:
		var orig := Vector3(raw_pt.x, raw_pt.y, raw_pt.z)
		if bp.is_point_clear(orig, half_width, CLEARANCE_HEIGHT_M):
			return orig

	if t <= 0.01 or t >= 0.99:
		var inward_offsets: Array[float] = [0.16, 0.28, 0.40]
		for off in inward_offsets:
			var adj_t: float = off if t <= 0.01 else (1.0 - off)
			var slide := anchor.entry_pos.lerp(anchor.exit_pos, adj_t)
			var slide_pt := Vector3(slide.x, base_y if is_flat else slide.y, slide.z)
			if bp.is_point_clear(slide_pt, half_width, CLEARANCE_HEIGHT_M):
				return slide_pt
			if is_flat and bp.is_point_clear(slide, half_width, CLEARANCE_HEIGHT_M):
				return slide

	return _make_clear_station(bp, candidate, half_width, is_flat)


static func _append_perimeter_corridor_stations(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	base_y: float,
	is_flat: bool,
	style: String,
	rng: DeterministicRng,
	center_xz: Vector2,
	grid: _FloorGrid,
	stations: Array[Vector3]
) -> void:
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset: float = half_width + 2.5
	var avail_x: float = maxf(10.0, (max_p.x - min_p.x) - inset * 2.0)
	var avail_z: float = maxf(10.0, (max_p.z - min_p.z) - inset * 2.0)
	var rx_base: float = avail_x * 0.5
	var rz_base: float = avail_z * 0.5
	var count: int = 12 if style == "twisty" else 10
	var phase: float = rng.next_float() * TAU
	var radius_scales: Array[float] = [0.76, 0.62, 0.46, 0.30]
	var min_sep: float = maxf(8.5, half_width * 2.2)

	for i in range(count):
		var theta: float = (float(i) / float(count)) * TAU + (rng.next_float() - 0.5) * 0.16
		var wave: float = (
			0.92 + 0.12 * sin(theta * 3.0 + phase) if style == "twisty"
			else 0.96 + 0.06 * sin(theta * 2.0 + phase)
		)
		for scale_f in radius_scales:
			var rx: float = rx_base * scale_f * wave
			var rz: float = rz_base * scale_f * wave
			var raw := Vector3(center_xz.x + cos(theta) * rx, base_y, center_xz.y + sin(theta) * rz)
			var clear_pt := _make_clear_station(bp, raw, half_width, true)
			if not bp.is_point_clear(clear_pt, half_width, CLEARANCE_HEIGHT_M):
				continue
			if grid.main_comp >= 0:
				var c := grid.world_to_cell(clear_pt)
				if not grid.is_main_cell(c.x, c.y):
					continue
			if _is_too_close_to_any(clear_pt, stations, min_sep):
				break
			stations.append(clear_pt)
			break


static func _prune_tight_reversals(targets: Array[Vector3], half_width: float) -> void:
	var min_gap: float = maxf(7.5, half_width * 2.4)
	var changed: bool = true
	while changed and targets.size() > 5:
		changed = false
		var n: int = targets.size()
		for i in range(n):
			var prev := targets[(i - 1 + n) % n]
			var curr := targets[i]
			var next := targets[(i + 1) % n]
			var v_in := Vector2(curr.x - prev.x, curr.z - prev.z)
			var v_out := Vector2(next.x - curr.x, next.z - curr.z)
			var l_in: float = v_in.length()
			var l_out: float = v_out.length()
			if l_in < 0.01 or l_out < 0.01:
				continue
			var turn_dot: float = v_in.dot(v_out) / (l_in * l_out)
			var opp_dist: float = prev.distance_to(next)
			if turn_dot < -0.65 and opp_dist < min_gap:
				targets.remove_at(i)
				changed = true
				break


static func _connect_targets_via_grid(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	grid: _FloorGrid,
	targets: Array[Vector3],
	half_width: float
) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var n: int = targets.size()
	for i in range(n):
		var a := targets[i]
		var b := targets[(i + 1) % n]
		out.append(a)
		if _is_chord_clear(bp, a, b, half_width, 1.15):
			continue
		var detours := _find_grid_path(bp, grid, a, b)
		for dp in detours:
			if bp.is_point_clear(dp, half_width, CLEARANCE_HEIGHT_M):
				out.append(dp)
	return out


static func _apply_enclosed_rolling_elevation(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	stations: Array[Vector3],
	half_width: float,
	base_y: float,
	rng: DeterministicRng
) -> void:
	var n: int = stations.size()
	if n < 4:
		return
	var phase: float = rng.next_float() * TAU
	var hill_amp: float = clampf((bp.max_track_y - base_y - CLEARANCE_HEIGHT_M - 1.5) * 0.14, 0.5, 2.4)
	for i in range(n):
		var p := stations[i]
		# Keep points with low overhead clearance (e.g., under-bed / under-desk) pinned low.
		var has_overhead: bool = false
		for obs in bp.obstacles:
			if obs == null or not obs.blocks_track:
				continue
			if obs.contains_point(Vector3(p.x, obs.center.y, p.z), half_width + 0.6, 0.0, 0.0) and obs.get_bottom_y() > p.y:
				has_overhead = true
				break
		if has_overhead:
			continue
		var theta: float = (float(i) / float(n)) * TAU
		var cand_y: float = base_y + maxf(0.0, sin(theta * 2.0 + phase) + 0.25) * hill_amp
		var cand := Vector3(p.x, cand_y, p.z)
		if bp.is_point_clear(cand, half_width, CLEARANCE_HEIGHT_M):
			stations[i] = cand


static func _rotate_stations_for_finale_exit(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	stations: Array[Vector3],
	half_width: float,
	endcap: FinaleTypes.FinaleEndcapSpec,
	finale_id: String
) -> void:
	if bp.finale_pads.is_empty() or stations.size() < 4:
		return
	var matching := bp.pick_matching_finale_pads(finale_id)
	var target_pad := matching[0]
	var plan := TrackRouter._build_endcap_plan(bp, target_pad, endcap, half_width)
	var goal_pos: Vector3 = plan.approach_pose.pos if (plan != null and plan.approach_pose != null) else target_pad.entry_pos
	var goal_yaw: float = plan.approach_pose.yaw if (plan != null and plan.approach_pose != null) else target_pad.entry_yaw
	var goal_fwd := Vector3(cos(goal_yaw), 0.0, sin(goal_yaw))

	var m: int = stations.size()
	var best_idx: int = 0
	var best_score: float = -INF
	var best_rev: bool = false
	for rev in [false, true]:
		var tie_pen: float = 0.35 if rev else 0.0
		for i in range(m):
			var p := stations[i]
			var next_p := stations[(i - 1 + m) % m] if rev else stations[(i + 1) % m]
			var seg_dir := Vec3Math.safe_normalize(next_p - p, Vector3.RIGHT)
			var to_goal := goal_pos - p
			var dist := to_goal.length()
			if dist < 6.0:
				continue
			var dir := to_goal / dist
			var seg_xz := Vec3Math.safe_normalize(Vector3(seg_dir.x, 0.0, seg_dir.z), Vector3.RIGHT)
			var goal_xz := Vec3Math.safe_normalize(Vector3(goal_fwd.x, 0.0, goal_fwd.z), Vector3.RIGHT)
			var hdot: float = seg_xz.dot(goal_xz)
			var rev_pen: float = maxf(0.0, -hdot) * 1.4 if dist < 28.0 else maxf(0.0, -hdot) * 0.4
			var score: float = seg_dir.dot(dir) * 2.0 + dir.dot(goal_fwd) * 1.15 - dist * 0.025 - rev_pen - tie_pen
			if score > best_score:
				best_score = score
				best_idx = i
				best_rev = rev

	if best_rev:
		stations.reverse()
		best_idx = (m - 1) - best_idx

	var start_idx: int = (best_idx - 1 + m) % m
	if start_idx == 0:
		return
	var rotated: Array[Vector3] = []
	rotated.resize(m)
	for i in range(m):
		rotated[i] = stations[(start_idx + i) % m]
	stations.clear()
	stations.append_array(rotated)


static func _append_fallback_clear_ring(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	base_y: float,
	is_flat: bool,
	center_xz: Vector2,
	stations: Array[Vector3]
) -> void:
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset: float = half_width + 2.0
	var rx: float = maxf(4.0, ((max_p.x - min_p.x) - inset * 2.0) * 0.35)
	var rz: float = maxf(4.0, ((max_p.z - min_p.z) - inset * 2.0) * 0.35)
	for i in range(8):
		var theta: float = (float(i) / 8.0) * TAU
		var raw := Vector3(center_xz.x + cos(theta) * rx, base_y, center_xz.y + sin(theta) * rz)
		var pt := _make_clear_station(bp, raw, half_width, is_flat)
		if bp.is_point_clear(pt, half_width, CLEARANCE_HEIGHT_M) and not _is_too_close_to_any(pt, stations, 4.0):
			stations.append(pt)


static func _order_stations_around_center(stations: Array[Vector3], center_xz: Vector2, cw: bool) -> void:
	stations.sort_custom(func(a: Vector3, b: Vector3) -> bool:
		var ang_a: float = atan2(a.z - center_xz.y, a.x - center_xz.x)
		var ang_b: float = atan2(b.z - center_xz.y, b.x - center_xz.x)
		return ang_a < ang_b if cw else ang_a > ang_b
	)


static func _dedupe_close_stations(stations: Array[Vector3], min_sep: float) -> void:
	var min_sep_sq: float = min_sep * min_sep
	var i: int = stations.size() - 1
	while i >= 0 and stations.size() > 4:
		var nxt: Vector3 = stations[(i + 1) % stations.size()]
		if stations[i].distance_squared_to(nxt) < min_sep_sq:
			stations.remove_at(i)
		i -= 1


static func _is_too_close_to_any(pt: Vector3, existing: Array[Vector3], min_sep: float) -> bool:
	var min_sep_sq: float = min_sep * min_sep
	for e in existing:
		if pt.distance_squared_to(e) < min_sep_sq:
			return true
	return false


static func _smooth_enclosed_stations(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	stations: Array[Vector3],
	half_width: float
) -> void:
	var n: int = stations.size()
	if n < 4:
		return
	var min_radius: float = half_width * 2.25 + 3.2
	for _pass in range(16):
		var adjusted: bool = false
		for i in range(n):
			var prev := stations[(i - 1 + n) % n]
			var curr := stations[i]
			var next := stations[(i + 1) % n]
			var a := Vector2(curr.x - prev.x, curr.z - prev.z)
			var b := Vector2(next.x - curr.x, next.z - curr.z)
			var c := Vector2(next.x - prev.x, next.z - prev.z)
			var la := a.length()
			var lb := b.length()
			var lc := c.length()
			var area2 := absf(a.x * b.y - a.y * b.x)
			if la <= 0.01 or lb <= 0.01 or lc <= 0.01 or area2 <= 1e-4:
				continue
			var radius: float = (la * lb * lc) / maxf(2.0 * area2, 1e-4)
			if radius >= min_radius:
				continue
			var cand := Vector3(
				lerpf(curr.x, (prev.x + next.x) * 0.5, 0.35),
				curr.y,
				lerpf(curr.z, (prev.z + next.z) * 0.5, 0.35)
			)
			if (
				bp.is_point_clear(cand, half_width, CLEARANCE_HEIGHT_M)
				and _is_chord_clear(bp, prev, cand, half_width, 1.4)
				and _is_chord_clear(bp, cand, next, half_width, 1.4)
			):
				stations[i] = cand
				adjusted = true
		if not adjusted:
			break


static func _make_clear_station(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	raw_pt: Vector3,
	half_width: float,
	keep_flat: bool
) -> Vector3:
	var pt := TrackRouter._clamp_to_safe_point(bp, raw_pt, half_width)
	if bp.is_point_clear(pt, half_width, CLEARANCE_HEIGHT_M):
		return pt

	var obs := bp.find_blocking_obstacle(pt, half_width, CLEARANCE_HEIGHT_M)
	if obs != null and obs.get_bottom_y() >= bp.min_track_y + CLEARANCE_HEIGHT_M + 0.6:
		var under_y: float = clampf(
			bp.min_track_y + 0.6,
			bp.min_track_y + 0.2,
			obs.get_bottom_y() - CLEARANCE_HEIGHT_M - 0.35
		)
		var under_pt := TrackRouter._clamp_to_safe_point(bp, Vector3(pt.x, under_y, pt.z), half_width)
		if bp.is_point_clear(under_pt, half_width, CLEARANCE_HEIGHT_M):
			return under_pt

	if keep_flat:
		var horiz := _nudge_horizontal_clear(bp, pt, half_width)
		if bp.is_point_clear(horiz, half_width, CLEARANCE_HEIGHT_M):
			return horiz
		var floor_y: float = clampf(bp.min_track_y + 0.8, bp.min_track_y + 0.2, bp.max_track_y - CLEARANCE_HEIGHT_M - 0.1)
		if absf(pt.y - floor_y) > 0.2:
			var horiz_floor := _nudge_horizontal_clear(bp, Vector3(pt.x, floor_y, pt.z), half_width)
			if bp.is_point_clear(horiz_floor, half_width, CLEARANCE_HEIGHT_M):
				return horiz_floor

	var nudged := TrackRouter._nudge_clear_of_obstacles(bp, pt, half_width)
	return TrackRouter._clamp_to_safe_point(bp, nudged, half_width)


static func _nudge_horizontal_clear(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	pt: Vector3,
	half_width: float
) -> Vector3:
	var out := pt
	var pad_xz: float = half_width + 0.9
	var room_c := bp.world_bounds.get_center()
	for _iter in range(6):
		var obs := bp.find_blocking_obstacle(out, half_width, CLEARANCE_HEIGHT_M)
		if obs == null:
			break
		var push_dir := Vector2(out.x - obs.center.x, out.z - obs.center.z)
		if push_dir.length_squared() < 1e-4:
			push_dir = Vector2(room_c.x - obs.center.x, room_c.z - obs.center.z)
			if push_dir.length_squared() < 1e-4:
				push_dir = Vector2(1.0, 0.0)
		push_dir = push_dir.normalized()
		var base_r: float = obs.get_bounding_radius_xz() + pad_xz + 0.6
		var base_ang: float = atan2(push_dir.y, push_dir.x)
		var found := false
		for r_mult in [1.0, 1.35, 1.8]:
			var target_r: float = base_r * r_mult
			for ang_step in [0.0, 0.7854, -0.7854, 1.5708, -1.5708, 2.3562, -2.3562, PI]:
				var ang: float = base_ang + ang_step
				var cand := TrackRouter._clamp_to_safe_point(
					bp,
					Vector3(obs.center.x + cos(ang) * target_r, out.y, obs.center.z + sin(ang) * target_r),
					half_width
				)
				if bp.is_point_clear(cand, half_width, CLEARANCE_HEIGHT_M):
					out = cand
					found = true
					break
			if found:
				break
		if found:
			break
		out = TrackRouter._clamp_to_safe_point(
			bp,
			Vector3(obs.center.x + push_dir.x * base_r, out.y, obs.center.z + push_dir.y * base_r),
			half_width
		)
	return out


static func _validate_and_repair_bspline_stations(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	stations: Array[Vector3],
	half_width: float,
	is_flat: bool,
	center_xz: Vector2
) -> void:
	var primary_us: Array[float] = [0.25, 0.5, 0.75]
	var fine_us: Array[float] = [0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875]

	for iter in range(36):
		var m: int = stations.size()
		if m < 4:
			return
		var check_us: Array[float] = primary_us if iter < 16 else fine_us
		var any_violation: bool = false
		var seg_i: int = 0

		while seg_i < stations.size():
			m = stations.size()
			var p_prev: Vector3 = stations[(seg_i - 1 + m) % m]
			var p0: Vector3 = stations[seg_i]
			var i1: int = (seg_i + 1) % m
			var p1: Vector3 = stations[i1]
			var p_next: Vector3 = stations[(seg_i + 2) % m]

			var bad_u: float = -1.0
			var bad_pos := Vector3.ZERO
			for u in check_us:
				var sample_pt := _eval_bspline(p_prev, p0, p1, p_next, u)
				if not bp.is_point_clear(sample_pt, half_width, CLEARANCE_HEIGHT_M):
					bad_u = u
					bad_pos = sample_pt
					break

			if bad_u < 0.0:
				seg_i += 1
				continue

			any_violation = true
			var obs := bp.find_blocking_obstacle(bad_pos, half_width, CLEARANCE_HEIGHT_M)
			if obs != null and obs.get_bottom_y() >= bp.min_track_y + CLEARANCE_HEIGHT_M + 0.6:
				var under_y: float = clampf(
					bp.min_track_y + 0.6,
					bp.min_track_y + 0.2,
					obs.get_bottom_y() - CLEARANCE_HEIGHT_M - 0.35
				)
				if absf(stations[seg_i].y - under_y) > 0.15 or absf(stations[i1].y - under_y) > 0.15:
					stations[seg_i] = TrackRouter._clamp_to_safe_point(
						bp, Vector3(stations[seg_i].x, under_y, stations[seg_i].z), half_width
					)
					stations[i1] = TrackRouter._clamp_to_safe_point(
						bp, Vector3(stations[i1].x, under_y, stations[i1].z), half_width
					)
					seg_i += 1
					continue

			# First try nudging the offending control point(s) outward along the clear vector
			# away from the blocking obstacle (keeps the B-spline tight around corners).
			var push_pt := _make_clear_station(bp, bad_pos, half_width, is_flat)
			var delta := push_pt - bad_pos
			var target_idx: int = seg_i if bad_u < 0.5 else i1
			var other_idx: int = i1 if target_idx == seg_i else seg_i
			var moved: bool = false
			if delta.length_squared() > 0.04 and bp.is_point_clear(push_pt, half_width, CLEARANCE_HEIGHT_M):
				var nudged_a := _make_clear_station(bp, stations[target_idx] + delta * 1.15, half_width, is_flat)
				var nudged_b := _make_clear_station(bp, stations[other_idx] + delta * 0.75, half_width, is_flat)
				if bp.is_point_clear(nudged_a, half_width, CLEARANCE_HEIGHT_M):
					stations[target_idx] = nudged_a
					moved = true
				if bp.is_point_clear(nudged_b, half_width, CLEARANCE_HEIGHT_M):
					stations[other_idx] = nudged_b
					moved = true

			# If simple outward nudging couldn't clear a sharp corner bow, insert the clear
			# point into the offending span to pull the B-spline tight against the corridor.
			if (not moved or iter >= 10) and stations.size() < 40 and bp.is_point_clear(push_pt, half_width, CLEARANCE_HEIGHT_M):
				if push_pt.distance_to(p0) >= 2.2 and push_pt.distance_to(p1) >= 2.2:
					if i1 == 0:
						stations.append(push_pt)
					else:
						stations.insert(i1, push_pt)
					break

			if not moved:
				var pull := stations[target_idx].lerp(Vector3(center_xz.x, stations[target_idx].y, center_xz.y), 0.35)
				stations[target_idx] = _make_clear_station(bp, pull, half_width, is_flat)
			seg_i += 1

		if not any_violation:
			break


static func _smooth_tight_stations(stations: Array[Vector3], half_width: float, is_bridge: bool) -> void:
	var n: int = stations.size()
	if n < 4:
		return
	var min_radius: float = half_width * (2.6 if is_bridge else 2.25) + 3.2
	var scratch: Array[Vector3] = []
	scratch.resize(n)
	for _pass in range(28):
		var adjusted: bool = false
		for i in range(n):
			var prev := stations[(i - 1 + n) % n]
			var curr := stations[i]
			var next := stations[(i + 1) % n]
			var a := Vector2(curr.x - prev.x, curr.z - prev.z)
			var b := Vector2(next.x - curr.x, next.z - curr.z)
			var c := Vector2(next.x - prev.x, next.z - prev.z)
			var la := a.length()
			var lb := b.length()
			var lc := c.length()
			var area2 := absf(a.x * b.y - a.y * b.x)
			var tight: bool = false
			if la > 0.01 and lb > 0.01 and lc > 0.01:
				var radius := (la * lb * lc) / maxf(2.0 * area2, 1e-4)
				if area2 > 1e-4 and radius < min_radius:
					tight = true
			if tight:
				var mid_x: float = (prev.x + next.x) * 0.5
				var mid_z: float = (prev.z + next.z) * 0.5
				# Preserve Y on bridge stations so figure-8 overpass clearance never collapses.
				scratch[i] = Vector3(lerpf(curr.x, mid_x, 0.36 if is_bridge else 0.42), curr.y, lerpf(curr.z, mid_z, 0.36 if is_bridge else 0.42))
				adjusted = true
			else:
				scratch[i] = curr
		if not adjusted:
			break
		for i in range(n):
			stations[i] = scratch[i]


static func _apply_periodic_banking(
	samples: Array[SimTypes.TrackSampleData],
	half_width: float,
	style: String,
	max_bank_deg_limit: float = 65.0
) -> void:
	var n: int = samples.size()
	if n < 3:
		return
	var has_dup_seam: bool = samples[0].pos.distance_squared_to(samples[n - 1].pos) < 0.09
	var ring_n: int = (n - 1) if has_dup_seam else n
	if ring_n < 3:
		return

	var base_max_deg: float = 36.0 if style == "twisty" else (18.0 if style == "highway" else 30.0)
	var max_deg: float = minf(base_max_deg, maxf(0.0, max_bank_deg_limit))
	var bank_gain: float = 7.4 if style == "twisty" else (4.2 if style == "highway" else 5.6)
	var max_bank: float = minf(deg_to_rad(max_deg), atan(1.65 / maxf(1.4, half_width)))

	var banks := PackedFloat32Array()
	var scratch := PackedFloat32Array()
	banks.resize(ring_n)
	scratch.resize(ring_n)
	for i in range(ring_n):
		banks[i] = clampf(-samples[i].curvature_lateral * bank_gain, -max_bank, max_bank)

	# Multi-pass periodic binomial smoothing keeps cross-track banking transitions C2-smooth
	# so outer/inner lanes never step or launch cars across inflection points or bank clamps.
	for _pass in range(28):
		for i in range(ring_n):
			var prev_b: float = banks[(i - 1 + ring_n) % ring_n]
			var curr_b: float = banks[i]
			var next_b: float = banks[(i + 1) % ring_n]
			scratch[i] = prev_b * 0.25 + curr_b * 0.5 + next_b * 0.25
		for i in range(ring_n):
			banks[i] = scratch[i]

	for i in range(n):
		var smp := samples[i]
		var bank: float = banks[0] if (has_dup_seam and i == n - 1) else banks[i % ring_n]
		smp.bank_angle = bank
		var flat_right := Vec3Math.safe_normalize(Vector3(-smp.tangent.z, 0.0, smp.tangent.x), Vector3.RIGHT)
		var base_up := Vec3Math.safe_normalize(flat_right.cross(smp.tangent), Vector3.UP)
		if absf(bank) > 1e-4:
			smp.normal = TrackGeometry.rotate_around_axis(base_up, smp.tangent, -bank)
			smp.right = Vec3Math.safe_normalize(smp.tangent.cross(smp.normal), Vector3.RIGHT)
		else:
			smp.bank_angle = 0.0
			smp.normal = base_up
			smp.right = flat_right


static func _attach_finale_spur(
	course: TrackGeometry.CourseData,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	finale_id: String = ""
) -> void:
	var n: int = course.samples.size()
	if n < 8:
		return

	var target_pad: LocationBlueprint.FinalePadSlot = null
	var is_dynamic_pad: bool = false
	var branch_idx: int = 0
	var endcap_plan: TrackRouter._EndcapPlan = null
	if not bp.finale_pads.is_empty():
		var matching_pads := bp.pick_matching_finale_pads(finale_id)
		target_pad = matching_pads[0]
		endcap_plan = TrackRouter._build_endcap_plan(bp, target_pad, endcap, half_width)
		var goal_pos: Vector3 = endcap_plan.approach_pose.pos if (endcap_plan != null and endcap_plan.approach_pose != null) else target_pad.entry_pos
		var goal_yaw: float = endcap_plan.approach_pose.yaw if (endcap_plan != null and endcap_plan.approach_pose != null) else target_pad.entry_yaw
		var goal_fwd := Vector3(cos(goal_yaw), 0.0, sin(goal_yaw))
		branch_idx = int(floor(float(n) * 0.78))
		var best_score: float = -INF
		for i in range(0, n - 1, 2):
			var smp := course.samples[i]
			var to_goal := goal_pos - smp.pos
			var dist := to_goal.length()
			if dist < 6.0:
				continue
			var dir := to_goal / dist
			var align: float = smp.tangent.dot(dir)
			var goal_align: float = dir.dot(goal_fwd)
			var branch_fwd_xz := Vector2(smp.tangent.x, smp.tangent.z).normalized()
			var goal_fwd_xz := Vector2(goal_fwd.x, goal_fwd.z).normalized()
			var heading_dot: float = branch_fwd_xz.dot(goal_fwd_xz)
			var short_pen: float = 1.5 if dist < 9.0 else 0.0
			var reversal_pen: float = 0.0
			if heading_dot < 0.0 and dist < 24.0:
				reversal_pen = (0.0 - heading_dot) * (24.0 - dist) * 0.45
			elif heading_dot < -0.35:
				reversal_pen = (-0.35 - heading_dot) * 2.5
			var late_pen: float = maxf(0.0, smp.s - 28.0) * 0.018
			var score: float = align * 2.0 + goal_align * 1.15 - dist * 0.02 - short_pen - reversal_pen - late_pen
			if score > best_score:
				best_score = score
				branch_idx = i
	else:
		is_dynamic_pad = true
		var preferred_branch_s: float = (course.start_gate_s if course.start_gate_s > 0.0 else 12.6) + 2.2
		var chosen := _select_clear_outward_pad(course.samples, half_width, bp, endcap, preferred_branch_s)
		branch_idx = int(chosen["branch_idx"])
		target_pad = chosen["pad"] as LocationBlueprint.FinalePadSlot

	var branch_smp := course.samples[branch_idx]
	var spur := _build_spur_course(course, branch_smp, target_pad, half_width, bp, endcap, is_dynamic_pad, endcap_plan)

	course.finale_spur = spur
	course.spur_branch_s = branch_smp.s
	course.spur_exit_side = _compute_spur_exit_side(branch_smp, spur)
	course.finale_pad = spur.finale_pad
	var final_pad := spur.finale_pad as LocationBlueprint.FinalePadSlot
	if final_pad != null:
		var pad_c := final_pad.pad_bounds.get_center()
		# Keep global ocean/water surface at location floor_y (bp.floor_y) so elevated
		# finale pads (photoshoot runway, display shelf) do not flood the circuit or pad.
		course.splash_zone.center = Vector3(pad_c.x, bp.floor_y, pad_c.z)
		course.splash_zone.water_level = bp.floor_y
		course.splash_zone.entry_forward = Vector3(cos(final_pad.entry_yaw), 0.0, sin(final_pad.entry_yaw))


static func _compute_spur_exit_side(
	branch_smp: SimTypes.TrackSampleData,
	spur: TrackGeometry.CourseData
) -> float:
	if branch_smp == null or spur == null or spur.samples.size() < 4:
		return 0.0
	var probe_idx: int = mini(spur.samples.size() - 1, maxi(3, int(spur.samples.size() / 3)))
	var rel: Vector3 = spur.samples[probe_idx].pos - branch_smp.pos
	var flat_right := Vec3Math.safe_normalize(Vector3(-branch_smp.tangent.z, 0.0, branch_smp.tangent.x), Vector3.RIGHT)
	var side_dot: float = rel.dot(flat_right)
	if absf(side_dot) < 1e-3:
		return 1.0
	return 1.0 if side_dot >= 0.0 else -1.0


static func _spur_tangent_scales(dist: float, smooth_offramp: bool) -> Vector2:
	if not smooth_offramp:
		var s: float = TrackRouter._hermite_tangent_scale(dist)
		return Vector2(s, s)
	# Generous tangent handles keep initial curvature gentle (R ~ 32..48m) instead of a tight S-kink.
	return Vector2(clampf(dist * 0.92, 8.0, 56.0), clampf(dist * 0.85, 8.0, 52.0))


static func _append_smooth_spur_span(
	p0: TrackRouter._Pose,
	p1: TrackRouter._Pose,
	half_width: float,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData],
	start_tangent_3d: Vector3 = Vector3.ZERO
) -> void:
	var dist := p0.pos.distance_to(p1.pos)
	if dist < 0.05:
		return
	var scales := _spur_tangent_scales(dist, true)
	var m0_dir: Vector3 = (
		start_tangent_3d.normalized()
		if start_tangent_3d.length_squared() > 1e-4
		else Vector3(cos(p0.yaw), 0.0, sin(p0.yaw))
	)
	var m0 := m0_dir * scales.x
	var m1 := Vector3(cos(p1.yaw), 0.0, sin(p1.yaw)) * scales.y
	var steps: int = maxi(10, int(ceil(dist / SAMPLE_SPACING_M)))

	for i in range(steps + 1):
		if i == 0 and not samples.is_empty():
			continue
		var u: float = float(i) / float(steps)
		var pos := TrackRouter._eval_hermite(p0.pos, m0, p1.pos, m1, u)
		var deriv := TrackRouter._eval_hermite_deriv(p0.pos, m0, p1.pos, m1, u)
		var tangent := Vec3Math.safe_normalize(deriv, Vector3(cos(p1.yaw), 0.0, sin(p1.yaw)))
		var flat_right := Vec3Math.safe_normalize(Vector3(-tangent.z, 0.0, tangent.x), Vector3.RIGHT)
		var normal := Vec3Math.safe_normalize(flat_right.cross(tangent), Vector3.UP)
		TrackGeometry._push_sample(
			cursor, samples, half_width, pos, tangent, normal,
			0.0, false, false, 0.0
		)

	cursor.pos = p1.pos
	cursor.yaw = p1.yaw
	cursor.segment_index += 1


static func _project_onto_parent_circuit(
	world_pos: Vector3,
	parent_samples: Array[SimTypes.TrackSampleData],
	ring_n: int,
	hint_idx: int,
	out_smp: SimTypes.TrackSampleData
) -> int:
	var best_idx: int = hint_idx % ring_n
	var best_d2: float = INF
	var window: int = mini(ring_n, 80)
	var start_off: int = -10
	for off in range(start_off, window):
		var idx: int = (hint_idx + off + ring_n * 4) % ring_n
		var p := parent_samples[idx].pos
		var dx: float = world_pos.x - p.x
		var dz: float = world_pos.z - p.z
		var d2: float = dx * dx + dz * dz
		if d2 < best_d2:
			best_d2 = d2
			best_idx = idx

	var cur := parent_samples[best_idx]
	var prev_i: int = (best_idx - 1 + ring_n) % ring_n
	var next_i: int = (best_idx + 1) % ring_n
	var prev := parent_samples[prev_i]
	var nxt := parent_samples[next_i]

	var seg_a := cur
	var seg_b := nxt
	var ab := Vector2(nxt.pos.x - cur.pos.x, nxt.pos.z - cur.pos.z)
	var ap := Vector2(world_pos.x - cur.pos.x, world_pos.z - cur.pos.z)
	var t_proj: float = ap.dot(ab) / maxf(1e-6, ab.length_squared())
	if t_proj < 0.0:
		seg_a = prev
		seg_b = cur
		var pb := Vector2(cur.pos.x - prev.pos.x, cur.pos.z - prev.pos.z)
		var pp := Vector2(world_pos.x - prev.pos.x, world_pos.z - prev.pos.z)
		t_proj = clampf(pp.dot(pb) / maxf(1e-6, pb.length_squared()), 0.0, 1.0)
	else:
		t_proj = clampf(t_proj, 0.0, 1.0)

	out_smp.pos = seg_a.pos.lerp(seg_b.pos, t_proj)
	out_smp.tangent = Vec3Math.safe_normalize(seg_a.tangent.lerp(seg_b.tangent, t_proj), seg_a.tangent)
	out_smp.right = Vec3Math.safe_normalize(seg_a.right.lerp(seg_b.right, t_proj), seg_a.right)
	out_smp.bank_angle = lerpf(seg_a.bank_angle, seg_b.bank_angle, t_proj)
	out_smp.half_width = lerpf(seg_a.half_width, seg_b.half_width, t_proj)
	return best_idx


static func _conform_spur_to_parent_weld(
	course: TrackGeometry.CourseData,
	spur: TrackGeometry.CourseData,
	branch_smp: SimTypes.TrackSampleData,
	target_pad: LocationBlueprint.FinalePadSlot,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	routed_end_idx: int = -1,
	preserve_routed_profile: bool = false
) -> void:
	var n_spur: int = spur.samples.size()
	var n_main: int = course.samples.size()
	if n_spur < 4 or n_main < 4:
		return

	var has_dup_seam: bool = course.samples[0].pos.distance_squared_to(course.samples[n_main - 1].pos) < 0.09
	var ring_n: int = (n_main - 1) if has_dup_seam else n_main
	if ring_n < 3:
		return

	var branch_idx: int = _find_sample_index_near_s(course.samples, branch_smp.s) % ring_n
	var exit_sign: float = _compute_spur_exit_side(branch_smp, spur)
	if absf(exit_sign) < 0.5:
		exit_sign = 1.0

	var limit_idx: int = clampi(routed_end_idx if (preserve_routed_profile and routed_end_idx >= 0) else n_spur - 1, 1, n_spur - 1)
	var spur_len: float = spur.samples[limit_idx].s
	var dock_s: float = maxf(spur_len * 0.68, spur_len - 2.6)

	var parent_edge_arr: Array[Vector3] = []
	var parent_bank_arr := PackedFloat32Array()
	var lat_m_arr := PackedFloat32Array()
	parent_edge_arr.resize(n_spur)
	parent_bank_arr.resize(n_spur)
	lat_m_arr.resize(n_spur)

	var hint_idx: int = branch_idx
	var proj_smp := SimTypes.TrackSampleData.new()
	var sep_idx: int = -1
	for i in range(n_spur):
		var ss := spur.samples[i]
		hint_idx = _project_onto_parent_circuit(ss.pos, course.samples, ring_n, hint_idx, proj_smp)
		var p_flat_r := Vec3Math.safe_normalize(Vector3(-proj_smp.tangent.z, 0.0, proj_smp.tangent.x), Vector3.RIGHT)
		var rel_xz := Vector3(ss.pos.x - proj_smp.pos.x, 0.0, ss.pos.z - proj_smp.pos.z)
		var lat_m: float = rel_xz.dot(p_flat_r)
		var ov_lim: float = proj_smp.half_width + ss.half_width + 0.35
		parent_edge_arr[i] = proj_smp.pos + proj_smp.right * (exit_sign * proj_smp.half_width)
		parent_bank_arr[i] = proj_smp.bank_angle
		lat_m_arr[i] = lat_m
		if sep_idx < 0 and i <= limit_idx and absf(lat_m) >= ov_lim:
			sep_idx = i

	if sep_idx < 0:
		sep_idx = mini(limit_idx - 1, maxi(2, int(floor(float(limit_idx) * 0.45))))
	# Ensure enough remaining runway to transition smoothly to target_pad.entry_pos.y (or routed tail).
	var max_sep_s: float = maxf(2.0, minf(dock_s - 4.0, spur_len * 0.72))
	while sep_idx > 2 and spur.samples[sep_idx].s > max_sep_s:
		sep_idx -= 1

	var sep_s: float = maxf(0.5, spur.samples[sep_idx].s)
	var min_edge_floor: float = 0.25 if bp == null else maxf(0.25, bp.floor_y + 0.25)
	var max_edge_ceil: float = 999.0 if bp == null else minf(
		bp.world_bounds.position.y + bp.world_bounds.size.y - CLEARANCE_HEIGHT_M - 0.1,
		bp.max_track_y - 0.1
	)

	# Phase 1: Weld zone [0 .. sep_idx]. Keep the spur's trimmed weld seam exactly coplanar
	# with the parent circuit's 3D outer edge while smoothly leveling banking from parent_bank to 0.
	var weld_y := PackedFloat32Array()
	var spur_bank := PackedFloat32Array()
	weld_y.resize(n_spur)
	spur_bank.resize(n_spur)
	for i in range(n_spur):
		var ss := spur.samples[i]
		var u_ov: float = clampf(ss.s / sep_s, 0.0, 1.0)
		var bank_fade: float = 1.0 - TrackGeometry.smoothstep01(u_ov)
		var p_bank: float = parent_bank_arr[i]
		var s_bank: float = p_bank * bank_fade
		spur_bank[i] = s_bank
		if i <= sep_idx:
			var p_edge: Vector3 = parent_edge_arr[i]
			var s_flat_r := Vec3Math.safe_normalize(Vector3(-ss.tangent.z, 0.0, ss.tangent.x), Vector3.RIGHT)
			var delta_xz := Vector3(p_edge.x - ss.pos.x, 0.0, p_edge.z - ss.pos.z)
			var lx_horiz: float = delta_xz.dot(s_flat_r)
			var u_lat: float = clampf(lx_horiz / maxf(0.55, cos(s_bank)), -ss.half_width, ss.half_width)
			var y_center: float = p_edge.y - u_lat * sin(s_bank)
			var clamped_y: float = clampf(y_center, min_edge_floor, maxf(min_edge_floor, max_edge_ceil))
			if preserve_routed_profile and bp != null and i > 0:
				var weld_cand := Vector3(ss.pos.x, clamped_y, ss.pos.z)
				if not bp.is_point_clear(weld_cand, ss.half_width, CLEARANCE_HEIGHT_M):
					clamped_y = ss.pos.y
			weld_y[i] = clamped_y
		else:
			weld_y[i] = ss.pos.y

	# Phase 2: Post-separation smooth cubic Hermite transition in Y.
	# For spatial-routed spurs, blend smoothly back into the obstacle-cleared routed tail
	# without modifying endcap approach/kicker/chute elevation or pitch.
	var y_sep: float = weld_y[sep_idx]
	var prev_idx: int = maxi(0, sep_idx - 2)
	var ds_slope: float = maxf(0.25, spur.samples[sep_idx].s - spur.samples[prev_idx].s)
	var slope_sep: float = clampf((weld_y[sep_idx] - weld_y[prev_idx]) / ds_slope, -0.22, 0.22)
	var blend_end_idx: int = n_spur - 1

	if preserve_routed_profile:
		blend_end_idx = mini(limit_idx, sep_idx + 14)
		var end_s: float = spur.samples[blend_end_idx].s
		var y_end_r: float = spur.samples[blend_end_idx].pos.y
		var end_prev: int = maxi(sep_idx, blend_end_idx - 2)
		var ds_end: float = maxf(0.25, end_s - spur.samples[end_prev].s)
		var slope_end_r: float = clampf((y_end_r - spur.samples[end_prev].pos.y) / ds_end, -0.22, 0.22)
		var trans_span_r: float = maxf(1.0, end_s - sep_s)
		for i in range(sep_idx + 1, blend_end_idx):
			var u: float = clampf((spur.samples[i].s - sep_s) / trans_span_r, 0.0, 1.0)
			var u2: float = u * u
			var u3: float = u2 * u
			var h00: float = 2.0 * u3 - 3.0 * u2 + 1.0
			var h10: float = u3 - 2.0 * u2 + u
			var h01: float = -2.0 * u3 + 3.0 * u2
			var h11: float = u3 - u2
			var blended_y: float = clampf(
				h00 * y_sep + h10 * (slope_sep * trans_span_r) + h01 * y_end_r + h11 * (slope_end_r * trans_span_r),
				min_edge_floor,
				maxf(min_edge_floor, max_edge_ceil)
			)
			var cand_pos := Vector3(spur.samples[i].pos.x, blended_y, spur.samples[i].pos.z)
			if bp != null and not bp.is_point_clear(cand_pos, spur.samples[i].half_width, CLEARANCE_HEIGHT_M):
				weld_y[i] = spur.samples[i].pos.y
			else:
				weld_y[i] = blended_y
	else:
		var y_end: float = target_pad.entry_pos.y
		var trans_span: float = maxf(1.0, dock_s - sep_s)
		for i in range(sep_idx + 1, n_spur):
			var s_val: float = spur.samples[i].s
			if s_val >= dock_s:
				weld_y[i] = y_end
			else:
				var u: float = clampf((s_val - sep_s) / trans_span, 0.0, 1.0)
				var u2: float = u * u
				var u3: float = u2 * u
				var h00: float = 2.0 * u3 - 3.0 * u2 + 1.0
				var h10: float = u3 - 2.0 * u2 + u
				var h01: float = -2.0 * u3 + 3.0 * u2
				weld_y[i] = h00 * y_sep + h10 * (slope_sep * trans_span) + h01 * y_end

	# Light local smoothing right after sep_idx only (never disturbing the welded seam or docking tail).
	var smooth_lo: int = maxi(1, sep_idx)
	var smooth_hi: int = mini(blend_end_idx - 1, sep_idx + 6)
	if smooth_hi >= smooth_lo:
		for _pass in range(3):
			var tmp_y := PackedFloat32Array()
			tmp_y.resize(smooth_hi - smooth_lo + 1)
			for idx in range(smooth_lo, smooth_hi + 1):
				var sy: float = weld_y[idx - 1] * 0.25 + weld_y[idx] * 0.5 + weld_y[idx + 1] * 0.25
				if preserve_routed_profile and bp != null:
					var sp_cand := Vector3(spur.samples[idx].pos.x, sy, spur.samples[idx].pos.z)
					if not bp.is_point_clear(sp_cand, spur.samples[idx].half_width, CLEARANCE_HEIGHT_M):
						sy = weld_y[idx]
				tmp_y[idx - smooth_lo] = sy
			for idx in range(smooth_lo, smooth_hi + 1):
				weld_y[idx] = tmp_y[idx - smooth_lo]

	# Apply conformed elevation and recompute arc-length s, 3D tangent, banked normal & right.
	spur.samples[0].pos = branch_smp.pos
	var apply_y_hi: int = (blend_end_idx + 1) if preserve_routed_profile else n_spur
	for i in range(1, apply_y_hi):
		spur.samples[i].pos.y = weld_y[i]

	var running_s: float = 0.0
	spur.samples[0].s = 0.0
	for i in range(1, n_spur):
		running_s += spur.samples[i].pos.distance_to(spur.samples[i - 1].pos)
		spur.samples[i].s = running_s

	var frame_hi: int = (blend_end_idx + 1) if preserve_routed_profile else n_spur
	for i in range(frame_hi):
		var ss := spur.samples[i]
		if i == 0:
			ss.tangent = branch_smp.tangent
			ss.bank_angle = branch_smp.bank_angle
			ss.normal = branch_smp.normal
			ss.right = branch_smp.right
			continue
		var p_prev := spur.samples[i - 1].pos
		var p_next := spur.samples[mini(n_spur - 1, i + 1)].pos
		var raw_t: Vector3 = p_next - p_prev
		ss.tangent = Vec3Math.safe_normalize(raw_t, ss.tangent)
		var bank: float = spur_bank[i]
		var flat_right := Vec3Math.safe_normalize(Vector3(-ss.tangent.z, 0.0, ss.tangent.x), Vector3.RIGHT)
		var base_up := Vec3Math.safe_normalize(flat_right.cross(ss.tangent), Vector3.UP)
		if absf(bank) > 1e-4:
			ss.bank_angle = bank
			ss.normal = TrackGeometry.rotate_around_axis(base_up, ss.tangent, -bank)
			ss.right = Vec3Math.safe_normalize(ss.tangent.cross(ss.normal), Vector3.RIGHT)
		else:
			ss.bank_angle = 0.0
			ss.normal = base_up
			ss.right = flat_right


static func _build_spur_course(
	course: TrackGeometry.CourseData,
	branch_smp: SimTypes.TrackSampleData,
	target_pad: LocationBlueprint.FinalePadSlot,
	half_width: float,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinaleTypes.FinaleEndcapSpec,
	is_dynamic_pad: bool,
	endcap_plan: TrackRouter._EndcapPlan = null
) -> TrackGeometry.CourseData:
	var branch_fwd_xz := Vec3Math.safe_normalize(Vector3(branch_smp.tangent.x, 0.0, branch_smp.tangent.z), Vector3.RIGHT)
	var branch_yaw := atan2(branch_fwd_xz.z, branch_fwd_xz.x)

	var spur := TrackGeometry.CourseData.new()
	var spur_cursor := TrackGeometry.BuilderCursor.new()
	spur_cursor.pos = branch_smp.pos
	spur_cursor.yaw = branch_yaw
	spur_cursor.s = 0.0
	spur_cursor.segment_index = 0

	var p0 := TrackRouter._Pose.make(branch_smp.pos, branch_yaw)
	var use_spatial_spur: bool = not is_dynamic_pad and bp.uses_spatial_routing()
	if is_dynamic_pad:
		var p1_dyn := TrackRouter._Pose.make(target_pad.entry_pos, target_pad.entry_yaw)
		_append_smooth_spur_span(p0, p1_dyn, half_width, spur_cursor, spur.samples, branch_smp.tangent)
		TrackRouter._ensure_exact_finale_docking(p1_dyn, half_width, spur_cursor, spur.samples)
		if not spur.samples.is_empty():
			_conform_spur_to_parent_weld(course, spur, branch_smp, target_pad, bp)
	elif use_spatial_spur:
		var plan := endcap_plan if endcap_plan != null else TrackRouter._build_endcap_plan(bp, target_pad, endcap, half_width)
		var p1_app: TrackRouter._Pose = (
			plan.approach_pose
			if (plan != null and plan.approach_pose != null)
			else TrackRouter._Pose.make(target_pad.entry_pos, target_pad.entry_yaw)
		)
		var spur_rng := DeterministicRng.new(course.seed ^ 0x51F7)
		TrackRouter._route_pose_to_pose(bp, p0, p1_app, half_width, spur_rng, spur_cursor, spur.samples, 0)
		var routed_end_idx: int = maxi(0, spur.samples.size() - 1)
		if plan != null and not plan.segments.is_empty():
			spur_cursor.pos = plan.approach_pose.pos
			spur_cursor.yaw = plan.approach_pose.yaw
			TrackGeometry.append_segments_to_arrays(
				spur_cursor, plan.segments, spur.samples, spur.loops, half_width, 65.0
			)
		var dock_pose: TrackRouter._Pose = (
			plan.dock_pose
			if (plan != null and plan.dock_pose != null)
			else TrackRouter._Pose.make(target_pad.entry_pos, target_pad.entry_yaw)
		)
		var preserve_pitch: bool = plan.preserve_dock_pitch if plan != null else false
		TrackRouter._ensure_exact_finale_docking(dock_pose, half_width, spur_cursor, spur.samples, preserve_pitch)
		if not spur.samples.is_empty() and routed_end_idx >= 3:
			_conform_spur_to_parent_weld(course, spur, branch_smp, target_pad, bp, routed_end_idx, true)
	else:
		var p1 := TrackRouter._Pose.make(target_pad.entry_pos, target_pad.entry_yaw)
		TrackRouter._append_hermite_span(p0, p1, half_width, spur_cursor, spur.samples, 0.0)
		TrackRouter._ensure_exact_finale_docking(p1, half_width, spur_cursor, spur.samples)
		if not spur.samples.is_empty():
			_conform_spur_to_parent_weld(course, spur, branch_smp, target_pad, bp)

	TrackGeometry.recompute_curvatures(spur.samples, 0, false)
	var spur_len: float = spur.samples[spur.samples.size() - 1].s if not spur.samples.is_empty() else 0.0
	spur.id = "%s-spur" % course.id
	spur.name = "%s Finale Spur" % course.name
	spur.total_length = spur_len
	spur.track_type_id = course.track_type_id
	spur.track_width_meters = course.track_width_meters
	spur.track_half_width = half_width
	spur.rail_height_meters = course.rail_height_meters
	spur.ceiling_height_meters = course.ceiling_height_meters
	spur.car_width_meters = course.car_width_meters
	spur.topology = "sprint"
	spur.is_closed_loop = false
	spur.floor_y = bp.floor_y
	spur.out_of_bounds_y = bp.out_of_bounds_y
	spur.location_id = bp.location_id
	var resolved_pad := target_pad
	if endcap != null:
		TrackGeometry.apply_end_width_flare(spur, endcap.end_width_multiplier, endcap.flare_length)
		spur.finale_arch_inset = endcap.finale_arch_inset
	if is_dynamic_pad:
		resolved_pad = LocationBlueprintRegistry.create_dynamic_finale_pad(spur, bp.floor_y, true, endcap)
	spur.finale_pad = resolved_pad
	spur.chunks = TrackGeometry.build_course_chunks(spur)
	return spur


static func _compute_circuit_centroid(samples: Array[SimTypes.TrackSampleData]) -> Vector3:
	var centroid := Vector3.ZERO
	var count: int = samples.size()
	for i in range(count):
		centroid += samples[i].pos
	if count > 0:
		centroid /= float(count)
	return centroid


static func _find_sample_index_near_s(samples: Array[SimTypes.TrackSampleData], target_s: float) -> int:
	var n: int = samples.size()
	if n < 2:
		return 0
	var clamped_s: float = clampf(target_s, 0.0, samples[n - 1].s * 0.45)
	var best_idx: int = 0
	var best_err: float = INF
	for i in range(n - 1):
		var err: float = absf(samples[i].s - clamped_s)
		if err < best_err:
			best_err = err
			best_idx = i
	return best_idx


static func _sample_spur_min_clearance(
	main_samples: Array[SimTypes.TrackSampleData],
	branch_idx: int,
	branch_pos: Vector3,
	branch_yaw: float,
	spur_end: Vector3,
	spur_yaw: float,
	half_width: float,
	endcap: FinaleTypes.FinaleEndcapSpec
) -> float:
	var dist := branch_pos.distance_to(spur_end)
	if dist < 4.0:
		return -INF
	var scales := _spur_tangent_scales(dist, true)
	var m0 := Vector3(cos(branch_yaw), 0.0, sin(branch_yaw)) * scales.x
	var m1 := Vector3(cos(spur_yaw), 0.0, sin(spur_yaw)) * scales.y
	var end_hw: float = half_width * (endcap.end_width_multiplier if endcap != null else 1.0)
	var flare_len: float = endcap.flare_length if endcap != null else 0.0
	var merge_skip_dist: float = maxf(24.0, half_width * 5.0 + 10.0)
	var main_count: int = main_samples.size()
	var steps: int = maxi(16, int(ceil(dist / 1.5)))
	var min_margin: float = INF
	var prev_pt := branch_pos
	var arc_s: float = 0.0

	for step_i in range(1, steps + 1):
		var u: float = float(step_i) / float(steps)
		var pt := TrackRouter._eval_hermite(branch_pos, m0, spur_end, m1, u)
		arc_s += pt.distance_to(prev_pt)
		prev_pt = pt
		var dist_to_end: float = maxf(0.0, dist - arc_s)
		var flare_t: float = clampf(1.0 - dist_to_end / maxf(1.0, flare_len), 0.0, 1.0) if flare_len > 0.1 else 0.0
		var local_hw: float = lerpf(half_width, end_hw, flare_t * flare_t * (3.0 - 2.0 * flare_t))
		var required_clear: float = half_width + local_hw + 2.4
		# Allow the initial smooth off-ramp merge collar next to branch_idx.
		var in_merge_collar: bool = arc_s < merge_skip_dist
		for mi in range(0, main_count, 2):
			var wrap_di: int = absi(mi - branch_idx)
			wrap_di = mini(wrap_di, main_count - wrap_di)
			if in_merge_collar and wrap_di < 64:
				continue
			var mp := main_samples[mi].pos
			var dy: float = absf(pt.y - mp.y)
			if dy >= 5.2:
				continue
			var dx: float = pt.x - mp.x
			var dz: float = pt.z - mp.z
			var d_xz: float = sqrt(dx * dx + dz * dz)
			var margin: float = d_xz - required_clear
			if margin < min_margin:
				min_margin = margin

	# Also verify the finale pad footprint itself stays clear of the main circuit.
	var pad_fwd := Vector3(cos(spur_yaw), 0.0, sin(spur_yaw))
	var pad_clear: float = maxf(end_hw + half_width + 4.0, (endcap.pad_width * 0.5 if endcap != null else 10.0) + half_width + 2.5)
	var pad_center := spur_end + pad_fwd * ((endcap.pad_depth * 0.5 if endcap != null else 9.0) + (endcap.pad_entry_gap if endcap != null else 2.0))
	for mi in range(0, main_count, 2):
		var mp := main_samples[mi].pos
		if absf(pad_center.y - mp.y) >= 6.5:
			continue
		var dx: float = pad_center.x - mp.x
		var dz: float = pad_center.z - mp.z
		var margin: float = sqrt(dx * dx + dz * dz) - pad_clear
		if margin < min_margin:
			min_margin = margin
	return min_margin


static func _select_clear_outward_pad(
	samples: Array[SimTypes.TrackSampleData],
	half_width: float,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinaleTypes.FinaleEndcapSpec,
	preferred_branch_s: float = 14.8
) -> Dictionary:
	var count: int = samples.size()
	var centroid := _compute_circuit_centroid(samples)

	# Prefer branching cleanly right past the start/finish gantry so the starting grid
	# and gantry stay completely free of the exit junction, with s=0 and rim points as fallbacks.
	var preferred_idx: int = _find_sample_index_near_s(samples, preferred_branch_s)
	var candidates: Array[int] = [preferred_idx]
	if preferred_idx != 0:
		candidates.append(0)
	var rim_scored: Array[Dictionary] = []
	var step: int = maxi(1, int(floor(float(count) / 16.0)))
	for i in range(step, count - 1, step):
		if i == preferred_idx:
			continue
		var p := samples[i].pos
		var d_xz := Vector2(p.x - centroid.x, p.z - centroid.z).length()
		rim_scored.append({"idx": i, "dist": d_xz})
	rim_scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) > float(b["dist"])
	)
	for entry in rim_scored:
		candidates.append(int(entry["idx"]))

	# Smooth single-arc sweeping off-ramps (no tight S-bend snap at the fork).
	var base_fwd: float = maxf(46.0, 34.0 + half_width * 4.2)
	var base_out: float = maxf(21.0, half_width * 3.0 + 10.0)
	var shapes: Array[Array] = [
		[base_fwd, base_out, 0.56],
		[base_fwd * 1.05, base_out * 1.28, 0.68],
		[base_fwd * 0.96, base_out * 1.55, 0.78],
		[base_fwd * 1.15, base_out * 1.85, 0.85],
		[base_fwd * 0.90, base_out * 2.15, 0.95],
		[base_fwd * 1.25, base_out * 2.45, 0.90],
	]

	var best_idx: int = preferred_idx
	var best_end := Vector3.ZERO
	var best_yaw: float = 0.0
	var best_margin: float = -INF

	for bi in candidates:
		var br := samples[bi]
		var fwd_xz := Vec3Math.safe_normalize(Vector3(br.tangent.x, 0.0, br.tangent.z), Vector3.RIGHT)
		var branch_yaw := atan2(fwd_xz.z, fwd_xz.x)
		var out_dir := Vec3Math.safe_normalize(Vector3(-fwd_xz.z, 0.0, fwd_xz.x), Vector3.RIGHT)
		var from_center := Vector3(br.pos.x - centroid.x, 0.0, br.pos.z - centroid.z)
		var out_sign: float = 1.0
		if from_center.length_squared() > 1e-4 and out_dir.dot(from_center) < 0.0:
			out_dir = -out_dir
			out_sign = -1.0

		var target_y: float = maxf(bp.min_track_y, br.pos.y - 1.5)
		if endcap != null and endcap.endcap_kind == FinaleTypes.ENDCAP_RUNWAY:
			target_y = maxf(bp.floor_y + endcap.finale_lip_y, bp.min_track_y)
		elif endcap != null and endcap.endcap_kind == FinaleTypes.ENDCAP_KICKER:
			target_y = maxf(bp.floor_y + endcap.finale_lip_y, bp.min_track_y + 1.5)

		for shape in shapes:
			var f_dist: float = float(shape[0])
			var o_dist: float = float(shape[1])
			var yaw_turn: float = float(shape[2]) * out_sign
			var end_pt := br.pos + fwd_xz * f_dist + out_dir * o_dist
			end_pt.y = target_y
			var end_yaw := branch_yaw + yaw_turn
			var margin := _sample_spur_min_clearance(samples, bi, br.pos, branch_yaw, end_pt, end_yaw, half_width, endcap)
			if margin > best_margin:
				best_margin = margin
				best_idx = bi
				best_end = end_pt
				best_yaw = end_yaw
			if margin >= 0.0:
				var ok_aabb := AABB(end_pt - Vector3(8.0, 0.0, 8.0), Vector3(16.0, 12.0, 16.0))
				return {
					"branch_idx": bi,
					"pad": LocationBlueprint.FinalePadSlot.make("circuit-spur-pad", end_pt, end_yaw, ok_aabb, bp.floor_y, true),
				}

	var fallback_aabb := AABB(best_end - Vector3(8.0, 0.0, 8.0), Vector3(16.0, 12.0, 16.0))
	return {
		"branch_idx": best_idx,
		"pad": LocationBlueprint.FinalePadSlot.make("circuit-spur-pad", best_end, best_yaw, fallback_aabb, bp.floor_y, true),
	}
