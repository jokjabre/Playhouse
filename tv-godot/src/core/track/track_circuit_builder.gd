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
	holes_intensity: int = 4,
	broken_intensity: int = 4,
	track_type_id: String = "toy-plastic",
	rail_height_meters: float = 0.87,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M
) -> SimTypes.TrackCourseData:
	var bp := blueprint if blueprint != null else OverSeaBlueprint.create()
	var width_m: float = TrackGeometry.clamp_track_width(width_meters)
	var half_width: float = width_m * 0.5
	var car_w_m: float = TrackGeometry.clamp_car_width(car_width_meters)
	var cat := SceneCatalogLoader.load_catalog()
	var track_meta: SceneCatalogLoader.TrackTypeMeta = cat.get_track_type(track_type_id) if cat != null else null
	var eff_track_type_id: String = track_meta.id if track_meta != null else SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID
	var eff_rail_h: float = clampf(
		rail_height_meters if rail_height_meters > 0.0 else (track_meta.default_rail_height_meters if track_meta != null else 0.87),
		SceneCatalogLoader.MIN_RAIL_HEIGHT_M,
		SceneCatalogLoader.MAX_RAIL_HEIGHT_M
	)
	var eff_ceiling_h: float = maxf(0.0, track_meta.ceiling_height_meters if track_meta != null else 0.0)
	var max_bank_deg: float = track_meta.max_bank_deg if track_meta != null else 65.0
	var supports_hazards: bool = track_meta.has_trait("supports-hazards") if track_meta != null else true
	var style: String = TrackPresets.normalize_style_id(style_id)
	var elev: String = "flat" if elevation_profile == "flat" else "rolling"
	var rng := DeterministicRng.new(p_seed)

	var stations := _build_circuit_stations(bp, half_width, rng, style, min_length, max_length, elev)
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
		_attach_finale_spur(course, bp, half_width, endcap)

	var avoid_spur_s: float = course.spur_branch_s if course.finale_spur != null else -1.0
	var avoid_spur_r: float = (half_width * 2.5 + 14.0) if course.finale_spur != null else 0.0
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
	if supports_hazards:
		TrackHazards.apply_hazards(
			course,
			0,
			holes_intensity,
			broken_intensity,
			p_seed,
			true,
			gate_s + 65.0,
			total_len - 24.0,
			avoid_spur_s,
			avoid_spur_r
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
	elev: String
) -> Array[Vector3]:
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

	if bp.uses_spatial_routing():
		for i in range(stations.size()):
			var pt := TrackRouter._clamp_to_safe_point(bp, stations[i], half_width)
			pt = TrackRouter._nudge_clear_of_obstacles(bp, pt, half_width)
			pt = TrackRouter._clamp_to_safe_point(bp, pt, half_width)
			stations[i] = pt

	return stations


static func _smooth_tight_stations(stations: Array[Vector3], half_width: float, is_bridge: bool) -> void:
	var n: int = stations.size()
	if n < 4 or is_bridge:
		return
	var min_radius: float = half_width * 2.25 + 3.2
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
				scratch[i] = Vector3(lerpf(curr.x, mid_x, 0.42), curr.y, lerpf(curr.z, mid_z, 0.42))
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
	# so outer lanes never step or jolt cars across inflection points or bank clamps.
	for _pass in range(12):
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
	endcap: FinaleTypes.FinaleEndcapSpec = null
) -> void:
	var n: int = course.samples.size()
	if n < 8:
		return

	var target_pad: LocationBlueprint.FinalePadSlot = null
	var is_dynamic_pad: bool = false
	var branch_idx: int = 0
	if not bp.finale_pads.is_empty():
		target_pad = bp.finale_pads[0]
		branch_idx = int(floor(float(n) * 0.78))
		var best_score: float = -INF
		for i in range(0, n - 1, 2):
			var smp := course.samples[i]
			var to_pad := target_pad.entry_pos - smp.pos
			var dist := to_pad.length()
			if dist < 6.0:
				continue
			var dir := to_pad / dist
			var align: float = smp.tangent.dot(dir)
			var score: float = align * 2.0 - dist * 0.02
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
	var spur := _build_spur_course(course, branch_smp, target_pad, half_width, bp, endcap, is_dynamic_pad)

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
	bp: LocationBlueprint.LocationSpatialBlueprint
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

	var spur_len: float = spur.samples[n_spur - 1].s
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
		if sep_idx < 0 and absf(lat_m) >= ov_lim:
			sep_idx = i

	if sep_idx < 0:
		sep_idx = mini(n_spur - 2, maxi(2, int(floor(float(n_spur) * 0.45))))
	# Ensure enough remaining runway to transition smoothly to target_pad.entry_pos.y.
	var max_sep_s: float = maxf(6.0, minf(dock_s - 4.0, spur_len * 0.72))
	while sep_idx > 2 and spur.samples[sep_idx].s > max_sep_s:
		sep_idx -= 1

	var sep_s: float = maxf(1.0, spur.samples[sep_idx].s)
	var min_edge_floor: float = 0.25 if bp == null else maxf(0.25, bp.floor_y + 0.25)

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
			weld_y[i] = maxf(min_edge_floor, y_center)
		else:
			weld_y[i] = ss.pos.y

	# Phase 2: Post-separation smooth cubic Hermite transition in Y from (sep_s, y_sep, slope_sep)
	# down/up to (dock_s, target_pad.entry_pos.y, 0.0).
	var y_sep: float = weld_y[sep_idx]
	var prev_idx: int = maxi(0, sep_idx - 2)
	var ds_slope: float = maxf(0.25, spur.samples[sep_idx].s - spur.samples[prev_idx].s)
	var slope_sep: float = clampf((weld_y[sep_idx] - weld_y[prev_idx]) / ds_slope, -0.22, 0.22)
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
	var smooth_hi: int = mini(n_spur - 2, sep_idx + 6)
	for _pass in range(3):
		var tmp_y := PackedFloat32Array()
		tmp_y.resize(smooth_hi - smooth_lo + 1)
		for idx in range(smooth_lo, smooth_hi + 1):
			tmp_y[idx - smooth_lo] = weld_y[idx - 1] * 0.25 + weld_y[idx] * 0.5 + weld_y[idx + 1] * 0.25
		for idx in range(smooth_lo, smooth_hi + 1):
			weld_y[idx] = tmp_y[idx - smooth_lo]

	# Apply conformed elevation and recompute arc-length s, 3D tangent, banked normal & right.
	spur.samples[0].pos = branch_smp.pos
	for i in range(1, n_spur):
		spur.samples[i].pos.y = weld_y[i]

	var running_s: float = 0.0
	spur.samples[0].s = 0.0
	for i in range(1, n_spur):
		running_s += spur.samples[i].pos.distance_to(spur.samples[i - 1].pos)
		spur.samples[i].s = running_s

	for i in range(n_spur):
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
	is_dynamic_pad: bool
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
	var p1 := TrackRouter._Pose.make(target_pad.entry_pos, target_pad.entry_yaw)
	if is_dynamic_pad:
		_append_smooth_spur_span(p0, p1, half_width, spur_cursor, spur.samples, branch_smp.tangent)
	else:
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
