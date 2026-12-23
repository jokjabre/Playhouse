class_name TrackCircuitBuilder extends RefCounted
## Pure RefCounted closed-loop 3D circuit generator with C1 Hermite/Catmull-Rom closure,
## style/length/width/elevation shaping, obstacle-aware control stations, and optional
## tangent-matched finale spurs.

const SAMPLE_SPACING_M: float = 0.65
const CLEARANCE_HEIGHT_M: float = 1.6


static func build_circuit(
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	style_id: String = "mixed",
	track_lanes: int = 2,
	p_seed: int = 12345,
	course_id: String = "",
	course_name: String = "",
	subtitle: String = "",
	difficulty: String = "",
	build_finale_spur: bool = true,
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	min_length: float = 0.0,
	max_length: float = 0.0,
	elevation_profile: String = "rolling"
) -> SimTypes.TrackCourseData:
	var bp := blueprint if blueprint != null else OverSeaBlueprint.create()
	var lanes: int = TrackGeometry.clamp_track_lanes(track_lanes)
	var half_width: float = TrackGeometry.track_half_width_for_lanes(lanes)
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

		var m0: Vector3 = (p1 - p_prev) * 0.5
		var m1: Vector3 = (p_next - p0) * 0.5
		var seg_dist: float = maxf(2.0, p0.distance_to(p1))
		var steps: int = maxi(10, int(ceil(seg_dist / SAMPLE_SPACING_M)))

		for step_i in range(steps):
			var u: float = float(step_i) / float(steps)
			var pos := TrackRouter._eval_hermite(p0, m0, p1, m1, u)
			var deriv := TrackRouter._eval_hermite_deriv(p0, m0, p1, m1, u)
			var tangent := Vec3Math.safe_normalize(deriv, Vector3.RIGHT)
			var flat_right := Vec3Math.safe_normalize(Vector3(-tangent.z, 0.0, tangent.x), Vector3.RIGHT)
			var normal := Vec3Math.safe_normalize(flat_right.cross(tangent), Vector3.UP)
			TrackGeometry._push_sample(
				cursor, course.samples, half_width, pos, tangent, normal,
				0.0, false, false, false, 0.0
			)
		cursor.segment_index += 1

	# Append exact closing sample matching samples[0] for C1 periodic seam continuity.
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
	_apply_periodic_banking(course.samples, half_width, style)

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
	_inject_circuit_boosters(course.samples, course.boosters, total_len, style)

	course.checkpoints.clear()
	course.checkpoints.append(total_len * 0.25)
	course.checkpoints.append(total_len * 0.5)
	course.checkpoints.append(total_len * 0.75)
	course.checkpoints.append(total_len)

	var default_gate_s: float = 22.0 if lanes == 1 else (15.4 if lanes == 2 else 12.6)
	var gate_s: float = clampf(default_gate_s, 6.0, maxf(7.0, total_len * 0.22))

	var adj: String = TrackPresets.NAME_ADJECTIVES[absi(p_seed) % TrackPresets.NAME_ADJECTIVES.size()]
	var noun: String = TrackPresets.NAME_NOUNS[absi(int(floor(float(p_seed) / 7.0))) % TrackPresets.NAME_NOUNS.size()]
	course.id = course_id if not course_id.is_empty() else ("circuit-%s-%s-%d-%dL" % [bp.location_id, style, p_seed, lanes])
	course.name = course_name if not course_name.is_empty() else ("%s Circuit" % adj if style == "mixed" else "%s %s Circuit" % [adj, noun])
	course.subtitle = subtitle if not subtitle.is_empty() else ("Closed-loop %s · %s · %s" % [bp.location_id, style, elev])
	course.difficulty = difficulty if not difficulty.is_empty() else ("Pro" if style == "twisty" else "Intermediate")
	course.par_time_sec = maxf(10.0, roundf((total_len / (22.0 if style == "highway" else 18.0)) * 10.0) / 10.0)
	course.total_length = total_len
	course.lap_length = total_len
	course.topology = "circuit"
	course.is_closed_loop = true
	course.track_half_width = half_width
	course.track_lanes = lanes
	course.start_gate_s = gate_s
	course.start_elevation = course.samples[0].pos.y if not course.samples.is_empty() else bp.min_track_y
	course.loop_count = 0
	course.jump_count = 0
	course.is_endless_demo = false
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
		course.show_ocean_buoys = endcap.show_ocean_buoys

	if build_finale_spur:
		_attach_finale_spur(course, bp, half_width, endcap)

	course.chunks = TrackGeometry.build_course_chunks(course)
	return course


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
		var bridge_clear: float = minf(5.6, (bp.max_track_y - base_y) * 0.65)
		for i in range(count):
			var theta: float = (float(i) / float(count)) * TAU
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
	if is_open and max_length > 0.0:
		var lo: float = clampf(min_length if min_length > 0.0 else 120.0, 120.0, 1000.0)
		var hi: float = clampf(max_length, lo, 1000.0)
		var target_circ: float = lo + rng.next_float() * (hi - lo)
		var min_safe_circ: float = TAU * (half_width * 3.6 + 8.0)
		var cur_perim: float = maxf(20.0, _estimate_perimeter(stations))
		var desired: float = maxf(target_circ, min_safe_circ)
		var scale: float = clampf(desired / cur_perim, 0.45, 3.8)
		for i in range(stations.size()):
			var p := stations[i]
			stations[i] = Vector3(center.x + (p.x - center.x) * scale, p.y, center.z + (p.z - center.z) * scale)
	elif is_open:
		var min_safe_open: float = TAU * (half_width * 3.6 + 8.0)
		var cur_open_perim: float = maxf(20.0, _estimate_perimeter(stations))
		if cur_open_perim < min_safe_open:
			var up_scale: float = clampf(min_safe_open / cur_open_perim, 1.0, 3.8)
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
	style: String
) -> void:
	var max_deg: float = 36.0 if style == "twisty" else (18.0 if style == "highway" else 30.0)
	var bank_gain: float = 7.4 if style == "twisty" else (4.2 if style == "highway" else 5.6)
	var max_bank: float = minf(deg_to_rad(max_deg), atan(1.65 / maxf(1.4, half_width)))
	for smp in samples:
		var bank: float = clampf(-smp.curvature_lateral * bank_gain, -max_bank, max_bank)
		smp.bank_angle = bank
		if absf(bank) > 1e-4:
			var flat_right := Vec3Math.safe_normalize(Vector3(-smp.tangent.z, 0.0, smp.tangent.x), Vector3.RIGHT)
			var base_up := Vec3Math.safe_normalize(flat_right.cross(smp.tangent), Vector3.UP)
			smp.normal = TrackGeometry.rotate_around_axis(base_up, smp.tangent, -bank)
			smp.right = Vec3Math.safe_normalize(smp.tangent.cross(smp.normal), Vector3.RIGHT)


static func _inject_circuit_boosters(
	samples: Array[SimTypes.TrackSampleData],
	boosters: Array[SimTypes.BoosterPlacementData],
	total_len: float,
	style: String
) -> void:
	if samples.size() < 20 or total_len < 40.0:
		return
	var spacing: float = 75.0 if style == "highway" else (140.0 if style == "twisty" else 95.0)
	var max_boosters: int = 8 if style == "highway" else 6
	var booster_count: int = clampi(int(round(total_len / spacing)), 2, max_boosters)
	var target_spd: float = 26.8 if style == "highway" else (21.5 if style == "twisty" else 23.5)
	var power: float = 96.0 if style == "highway" else 90.0
	var half_span: float = 3.4
	for b_idx in range(booster_count):
		var s_mid: float = total_len * ((float(b_idx) + 0.35) / float(booster_count))
		var bp := SimTypes.BoosterPlacementData.new()
		bp.id = "booster-%d" % (b_idx + 1)
		bp.s_start = maxf(0.0, s_mid - half_span)
		bp.s_end = minf(total_len, s_mid + half_span)
		bp.s_mid = s_mid
		bp.target_speed = target_spd
		bp.power = power
		boosters.append(bp)
		for smp in samples:
			if smp.s >= bp.s_start and smp.s <= bp.s_end:
				smp.is_booster = true
				smp.booster_target_speed = bp.target_speed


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
	var branch_idx: int = int(floor(float(n) * 0.78))
	if not bp.finale_pads.is_empty():
		target_pad = bp.finale_pads[0]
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
		var br := course.samples[branch_idx]
		var fwd_xz := Vec3Math.safe_normalize(Vector3(br.tangent.x, 0.0, br.tangent.z), Vector3.RIGHT)
		var spur_end := _compute_outward_spur_end(course.samples, br, fwd_xz, half_width, bp, endcap)
		var spur_yaw := atan2(fwd_xz.z, fwd_xz.x)
		var pad_aabb := AABB(spur_end - Vector3(8.0, 0.0, 8.0), Vector3(16.0, 12.0, 16.0))
		target_pad = LocationBlueprint.FinalePadSlot.make("circuit-spur-pad", spur_end, spur_yaw, pad_aabb, bp.floor_y, true)

	var branch_smp := course.samples[branch_idx]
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
	TrackRouter._append_hermite_span(p0, p1, half_width, spur_cursor, spur.samples, 0.0)
	TrackRouter._ensure_exact_finale_docking(p1, half_width, spur_cursor, spur.samples)

	if not spur.samples.is_empty():
		spur.samples[0].pos = branch_smp.pos
		var taper_len: float = maxf(8.0, half_width * 2.2)
		var s0: float = spur.samples[0].s
		for si in range(spur.samples.size()):
			var ss := spur.samples[si]
			var ds: float = ss.s - s0
			if ds >= taper_len:
				break
			var k: float = 1.0 - ds / taper_len
			var smooth_k: float = k * k * (3.0 - 2.0 * k)
			var bank: float = branch_smp.bank_angle * smooth_k
			if absf(bank) > 1e-4:
				var flat_right := Vec3Math.safe_normalize(Vector3(-ss.tangent.z, 0.0, ss.tangent.x), Vector3.RIGHT)
				var base_up := Vec3Math.safe_normalize(flat_right.cross(ss.tangent), Vector3.UP)
				ss.bank_angle = bank
				ss.normal = TrackGeometry.rotate_around_axis(base_up, ss.tangent, -bank)
				ss.right = Vec3Math.safe_normalize(ss.tangent.cross(ss.normal), Vector3.RIGHT)

	TrackGeometry.recompute_curvatures(spur.samples, 0, false)
	var spur_len: float = spur.samples[spur.samples.size() - 1].s if not spur.samples.is_empty() else 0.0
	spur.id = "%s-spur" % course.id
	spur.name = "%s Finale Spur" % course.name
	spur.total_length = spur_len
	spur.track_half_width = half_width
	spur.track_lanes = course.track_lanes
	spur.topology = "sprint"
	spur.is_closed_loop = false
	spur.floor_y = bp.floor_y
	spur.out_of_bounds_y = bp.out_of_bounds_y
	spur.location_id = bp.location_id
	if endcap != null:
		TrackGeometry.apply_end_width_flare(spur, endcap.end_width_multiplier, endcap.flare_length)
		spur.finale_arch_inset = endcap.finale_arch_inset
		spur.show_ocean_buoys = endcap.show_ocean_buoys
	if is_dynamic_pad:
		target_pad = LocationBlueprintRegistry.create_dynamic_finale_pad(spur, bp.floor_y, true, endcap)
	spur.finale_pad = target_pad
	spur.chunks = TrackGeometry.build_course_chunks(spur)

	course.finale_spur = spur
	course.spur_branch_s = branch_smp.s
	course.finale_pad = target_pad
	var pad_c := target_pad.pad_bounds.get_center()
	# Keep global ocean/water surface at location floor_y (bp.floor_y) so elevated
	# finale pads (photoshoot runway, display shelf) do not flood the circuit or pad.
	course.splash_zone.center = Vector3(pad_c.x, bp.floor_y, pad_c.z)
	course.splash_zone.water_level = bp.floor_y
	course.splash_zone.entry_forward = Vector3(cos(target_pad.entry_yaw), 0.0, sin(target_pad.entry_yaw))


static func _compute_outward_spur_end(
	samples: Array[SimTypes.TrackSampleData],
	branch_smp: SimTypes.TrackSampleData,
	fwd_xz: Vector3,
	half_width: float,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	endcap: FinaleTypes.FinaleEndcapSpec
) -> Vector3:
	var centroid := Vector3.ZERO
	var count: int = samples.size()
	for i in range(count):
		centroid += samples[i].pos
	if count > 0:
		centroid /= float(count)

	var out_right := Vec3Math.safe_normalize(Vector3(-fwd_xz.z, 0.0, fwd_xz.x), Vector3.RIGHT)
	var from_center := Vector3(branch_smp.pos.x - centroid.x, 0.0, branch_smp.pos.z - centroid.z)
	# Branch outward away from the circuit interior so the finale spur & pad stay clear of the loop.
	if from_center.length_squared() > 1e-4 and out_right.dot(from_center) < 0.0:
		out_right = -out_right

	var pad_clear: float = (endcap.pad_width * 0.5 if endcap != null else 10.0) + half_width + 6.0
	var spur_fwd: float = maxf(28.0, 22.0 + half_width * 6.5)
	var spur_out: float = maxf(16.0, half_width * 2.5 + 8.0)
	var candidate := branch_smp.pos + fwd_xz * spur_fwd + out_right * spur_out

	# Nudge outward if any main circuit sample falls too close to the finale pad center.
	for _attempt in range(4):
		var too_close: bool = false
		for i in range(0, count, 2):
			var sp := samples[i].pos
			var dx: float = candidate.x - sp.x
			var dz: float = candidate.z - sp.z
			if dx * dx + dz * dz < pad_clear * pad_clear:
				too_close = true
				break
		if not too_close:
			break
		candidate += out_right * (pad_clear * 0.65)

	var target_y: float = maxf(bp.min_track_y, branch_smp.pos.y - 1.5)
	if endcap != null and endcap.endcap_kind == FinaleTypes.ENDCAP_RUNWAY:
		target_y = maxf(bp.floor_y + endcap.finale_lip_y, bp.min_track_y)
	elif endcap != null and endcap.endcap_kind == FinaleTypes.ENDCAP_KICKER:
		target_y = maxf(bp.floor_y + endcap.finale_lip_y, bp.min_track_y + 1.5)
	candidate.y = target_y
	return candidate
