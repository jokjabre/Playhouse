class_name TrackRouter extends RefCounted
## Pure RefCounted obstacle-avoiding 3D procedural track router.
## Routes sprint tracks inside a LocationSpatialBlueprint from start_anchor,
## through prioritized LandmarkAnchors, and smoothly onto a FinalePadSlot.

const SAMPLE_SPACING_M: float = 0.65
const CLEARANCE_HEIGHT_M: float = 1.6
const SELF_CROSS_MIN_DZ_M: float = 2.8
const MAX_DETOUR_DEPTH: int = 3


class _Pose extends RefCounted:
	var pos: Vector3 = Vector3.ZERO
	var yaw: float = 0.0

	static func make(p_pos: Vector3, p_yaw: float) -> _Pose:
		var p := _Pose.new()
		p.pos = p_pos
		p.yaw = p_yaw
		return p


static func build_routed_course(
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	style_id: String = "mixed",
	width_meters: float = 9.8,
	p_seed: int = 12345,
	course_id: String = "",
	course_name: String = "",
	subtitle: String = "",
	difficulty: String = "",
	endcap: FinaleTypes.FinaleEndcapSpec = null,
	narrowings_intensity: int = 4,
	holes_intensity: int = 4,
	broken_intensity: int = 4,
	track_type_id: String = "toy-plastic",
	rail_height_meters: float = 0.87,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M
) -> SimTypes.TrackCourseData:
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
	var rng := DeterministicRng.new(p_seed)

	var course := TrackGeometry.CourseData.new()
	var start_pose := _pick_start_pose(blueprint, half_width, rng)
	var finale_pad := _pick_finale_pad(blueprint, start_pose, half_width, rng)
	var landmarks := _select_landmarks(blueprint, start_pose, finale_pad, rng)

	var cursor := TrackGeometry.BuilderCursor.new()
	cursor.pos = start_pose.pos
	cursor.yaw = start_pose.yaw
	cursor.s = 0.0
	cursor.segment_index = 0

	# 1. Straight launch pad (clamped so it stays clear inside the room).
	var desired_launch: float = 18.0 if width_m <= 1.8 else (14.5 if width_m <= 3.5 else 12.0)
	var launch_len: float = _compute_safe_launch_length(blueprint, start_pose, desired_launch, half_width)
	var launch_seg := TrackGeometry.SegmentDef.make_straight(launch_len, -minf(0.8, maxf(0.0, start_pose.pos.y - blueprint.min_track_y - 0.5)))
	TrackGeometry.append_segments_to_arrays(
		cursor,
		[launch_seg],
		course.samples,
		course.loops,
		half_width,
		max_bank_deg
	)
	var start_gate_s: float = clampf(launch_len - 0.8, 5.0, maxf(5.5, launch_len))

	# 2. Build ordered waypoint sequence: launch end -> landmarks -> optional scenic mid-waypoint -> finish pad.
	var current_pose := _Pose.make(cursor.pos, cursor.yaw)

	for lm in landmarks:
		var lm_entry := _Pose.make(lm.entry_pos, lm.entry_yaw)
		_route_pose_to_pose(
			blueprint, current_pose, lm_entry, half_width, rng, cursor, course.samples, 0
		)
		if not lm.required_segments.is_empty():
			cursor.pos = lm.entry_pos
			cursor.yaw = lm.entry_yaw
			TrackGeometry.append_segments_to_arrays(
				cursor, lm.required_segments, course.samples, course.loops, half_width, max_bank_deg
			)
			current_pose = _Pose.make(cursor.pos, cursor.yaw)
		else:
			var lm_exit := _Pose.make(lm.exit_pos, lm.exit_yaw)
			if lm.entry_pos.distance_squared_to(lm.exit_pos) > 0.25:
				_append_hermite_span(
					lm_entry, lm_exit, half_width, cursor, course.samples, 0.0
				)
			current_pose = lm_exit

	# Add 1-2 deterministic procedural scenic waypoints when room permits to keep seeds varied.
	var scenic_points := _generate_scenic_waypoints(blueprint, current_pose, finale_pad, half_width, rng, style_id)
	for sp in scenic_points:
		_route_pose_to_pose(
			blueprint, current_pose, sp, half_width, rng, cursor, course.samples, 0
		)
		current_pose = sp

	# 3. Dock cleanly onto the FinalePadSlot with exact entry_pos & entry_yaw.
	var finale_pose := _Pose.make(finale_pad.entry_pos, finale_pad.entry_yaw)
	_route_pose_to_pose(
		blueprint, current_pose, finale_pose, half_width, rng, cursor, course.samples, 0
	)

	# Guarantee exact docking sample at finale_pad.entry_pos & finale_pad.entry_yaw.
	_ensure_exact_finale_docking(finale_pose, half_width, cursor, course.samples)

	# 4. Curvatures and banking.
	TrackGeometry.recompute_curvatures(course.samples, 0, false)
	_apply_smooth_banking(course.samples, half_width, max_bank_deg)

	var total_len: float = course.samples[course.samples.size() - 1].s if not course.samples.is_empty() else 0.0
	course.checkpoints.clear()
	course.checkpoints.append(total_len * 0.25)
	course.checkpoints.append(total_len * 0.5)
	course.checkpoints.append(total_len * 0.75)
	course.checkpoints.append(total_len)

	var final_smp := course.samples[course.samples.size() - 1]
	var entry_fwd := Vec3Math.safe_normalize(Vector3(final_smp.tangent.x, 0.0, final_smp.tangent.z), Vector3.RIGHT)
	var splash := SimTypes.OceanSplashZoneData.new()
	var pad_center := finale_pad.pad_bounds.get_center()
	splash.center = Vector3(pad_center.x, finale_pad.floor_y, pad_center.z)
	splash.radius = maxf(8.0, minf(finale_pad.pad_bounds.size.x, finale_pad.pad_bounds.size.z) * 0.5)
	splash.water_level = finale_pad.floor_y
	splash.entry_forward = entry_fwd

	var adj: String = TrackPresets.NAME_ADJECTIVES[absi(p_seed) % TrackPresets.NAME_ADJECTIVES.size()]
	var noun: String = TrackPresets.NAME_NOUNS[absi(int(floor(float(p_seed) / 7.0))) % TrackPresets.NAME_NOUNS.size()]
	course.id = course_id if not course_id.is_empty() else ("routed-%s-%d-%.1fm" % [blueprint.location_id, p_seed, width_m])
	course.name = course_name if not course_name.is_empty() else ("%s %s" % [adj, noun])
	course.subtitle = subtitle if not subtitle.is_empty() else ("Routed %s course" % blueprint.location_id)
	course.difficulty = difficulty if not difficulty.is_empty() else "Intermediate"
	course.par_time_sec = maxf(6.0, roundf((total_len / 16.0) * 10.0) / 10.0)
	course.total_length = total_len
	course.track_type_id = eff_track_type_id
	course.track_width_meters = width_m
	course.track_half_width = half_width
	course.rail_height_meters = eff_rail_h
	course.ceiling_height_meters = eff_ceiling_h
	course.car_width_meters = car_w_m
	course.start_gate_s = start_gate_s
	course.start_elevation = course.samples[0].pos.y if not course.samples.is_empty() else blueprint.min_track_y
	course.loop_count = course.loops.size()
	course.jump_count = 0
	course.splash_zone = splash
	course.seed = p_seed
	course.is_procedural = true
	TrackNarrowing.apply_narrowings(
		course.samples,
		0,
		half_width,
		narrowings_intensity,
		p_seed,
		false,
		start_gate_s + 12.0,
		total_len - 20.0,
		-1.0,
		0.0,
		car_w_m
	)
	if supports_hazards:
		TrackHazards.apply_hazards(
			course,
			0,
			holes_intensity,
			broken_intensity,
			p_seed,
			false,
			start_gate_s + 65.0,
			total_len - 22.0
		)
	if endcap != null:
		TrackGeometry.apply_end_width_flare(course, endcap.end_width_multiplier, endcap.flare_length)
		course.finale_arch_inset = endcap.finale_arch_inset
	course.topology = "sprint"
	course.is_closed_loop = false
	course.lap_length = 0.0
	course.finale_pad = finale_pad
	course.floor_y = blueprint.floor_y
	course.out_of_bounds_y = blueprint.out_of_bounds_y
	course.location_id = blueprint.location_id
	course.chunks = TrackGeometry.build_course_chunks(course)
	return course


static func _pick_start_pose(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	half_width: float,
	rng: DeterministicRng
) -> _Pose:
	if not bp.start_anchors.is_empty():
		var idx: int = int(floor(rng.next_float() * float(bp.start_anchors.size()))) % bp.start_anchors.size()
		var anchor := bp.start_anchors[idx]
		return _Pose.make(_clamp_to_safe_point(bp, anchor.pos, half_width), anchor.yaw)
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset := half_width + 3.0
	var start_y := clampf(bp.min_track_y + 4.0, bp.min_track_y + 0.4, bp.max_track_y - 2.4)
	var pos := Vector3(min_p.x + inset, start_y, lerpf(min_p.z + inset, max_p.z - inset, 0.25))
	return _Pose.make(_nudge_clear_of_obstacles(bp, pos, half_width), 0.0)


static func _pick_finale_pad(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	start_pose: _Pose,
	half_width: float,
	rng: DeterministicRng
) -> LocationBlueprint.FinalePadSlot:
	if not bp.finale_pads.is_empty():
		var idx: int = int(floor(rng.next_float() * float(bp.finale_pads.size()))) % bp.finale_pads.size()
		return bp.finale_pads[idx]
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset := half_width + 4.0
	var entry_y := clampf(bp.min_track_y + 1.0, bp.min_track_y + 0.2, bp.max_track_y - 2.0)
	var entry := Vector3(max_p.x - inset, entry_y, lerpf(min_p.z + inset, max_p.z - inset, 0.75))
	entry = _nudge_clear_of_obstacles(bp, entry, half_width)
	var yaw := atan2(entry.z - start_pose.pos.z, entry.x - start_pose.pos.x)
	var pad_aabb := AABB(entry - Vector3(6.0, 0.0, 6.0), Vector3(12.0, 10.0, 12.0))
	return LocationBlueprint.FinalePadSlot.make("auto-finale-pad", entry, yaw, pad_aabb, bp.floor_y, true)


static func _select_landmarks(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	start_pose: _Pose,
	finale_pad: LocationBlueprint.FinalePadSlot,
	rng: DeterministicRng
) -> Array[LocationBlueprint.LandmarkAnchor]:
	var pool: Array[LocationBlueprint.LandmarkAnchor] = []
	for a in bp.anchors:
		if a != null:
			pool.append(a)
	if pool.size() <= 1:
		return pool

	# Sort by priority descending, then proximity along start->finale axis with deterministic tie-break.
	var axis := finale_pad.entry_pos - start_pose.pos
	var axis_len_sq := maxf(1.0, axis.length_squared())
	var scored: Array[Dictionary] = []
	for a in pool:
		var proj := (a.entry_pos - start_pose.pos).dot(axis) / axis_len_sq
		var jitter := (rng.next_float() - 0.5) * 0.15
		scored.append({
			"anchor": a,
			"order": proj + jitter - a.priority * 0.05,
		})
	scored.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["order"]) < float(y["order"])
	)

	var out: Array[LocationBlueprint.LandmarkAnchor] = []
	for item in scored:
		out.append(item["anchor"] as LocationBlueprint.LandmarkAnchor)
		if out.size() >= 4:
			break
	return out


static func _compute_safe_launch_length(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	start_pose: _Pose,
	desired_len: float,
	half_width: float
) -> float:
	var fwd := Vector3(cos(start_pose.yaw), 0.0, sin(start_pose.yaw))
	var safe_len: float = 6.0
	var step: float = 1.0
	var d: float = step
	while d <= desired_len + 0.01:
		var p := start_pose.pos + fwd * d
		if not bp.is_point_clear(p, half_width, CLEARANCE_HEIGHT_M):
			break
		safe_len = d
		d += step
	return maxf(4.0, safe_len)


static func _generate_scenic_waypoints(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	from_pose: _Pose,
	finale_pad: LocationBlueprint.FinalePadSlot,
	half_width: float,
	rng: DeterministicRng,
	_style_id: String
) -> Array[_Pose]:
	var out: Array[_Pose] = []
	var dist := from_pose.pos.distance_to(finale_pad.entry_pos)
	if dist < 24.0:
		return out

	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset := half_width + 3.0
	if (max_p.x - min_p.x) < inset * 2.5 or (max_p.z - min_p.z) < inset * 2.5:
		return out

	var mid := from_pose.pos.lerp(finale_pad.entry_pos, 0.5)
	var chord := finale_pad.entry_pos - from_pose.pos
	var perp := Vector3(-chord.z, 0.0, chord.x)
	if perp.length_squared() < 1e-4:
		perp = Vector3(0.0, 0.0, 1.0)
	else:
		perp = perp.normalized()

	var side_sign: float = 1.0 if rng.next_float() < 0.5 else -1.0
	var lat_shift: float = side_sign * clampf(dist * (0.14 + rng.next_float() * 0.14), 4.0, 14.0)
	var elev_span: float = maxf(0.5, minf(8.0, (bp.max_track_y - bp.min_track_y) * 0.35))
	var candidate_pos := Vector3(
		mid.x + perp.x * lat_shift,
		clampf(mid.y + (rng.next_float() - 0.35) * elev_span, bp.min_track_y + 0.8, bp.max_track_y - 2.2),
		mid.z + perp.z * lat_shift
	)
	candidate_pos = _clamp_to_safe_point(bp, candidate_pos, half_width)
	candidate_pos = _nudge_clear_of_obstacles(bp, candidate_pos, half_width)

	if bp.is_point_clear(candidate_pos, half_width, CLEARANCE_HEIGHT_M):
		var yaw := atan2(finale_pad.entry_pos.z - candidate_pos.z, finale_pad.entry_pos.x - candidate_pos.x)
		out.append(_Pose.make(candidate_pos, yaw))
	return out


static func _route_pose_to_pose(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	p0: _Pose,
	p1: _Pose,
	half_width: float,
	rng: DeterministicRng,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData],
	depth: int
) -> void:
	var dist := p0.pos.distance_to(p1.pos)
	if dist < 0.25:
		return

	var blocker := _find_span_blocker(bp, p0, p1, half_width)
	if blocker.is_empty():
		_append_hermite_span(p0, p1, half_width, cursor, samples, 0.0)
		return

	if depth < MAX_DETOUR_DEPTH:
		var candidates := _build_detour_candidates(bp, p0, p1, blocker, half_width, rng)
		for mid_pose in candidates:
			var b1 := _find_span_blocker(bp, p0, mid_pose, half_width)
			var b2 := _find_span_blocker(bp, mid_pose, p1, half_width)
			if b1.is_empty() and b2.is_empty():
				_append_hermite_span(p0, mid_pose, half_width, cursor, samples, 0.0)
				_append_hermite_span(mid_pose, p1, half_width, cursor, samples, 0.0)
				return
		# Try recursive split through the cleanest candidate
		if not candidates.is_empty():
			var best_mid := candidates[0]
			_route_pose_to_pose(bp, p0, best_mid, half_width, rng, cursor, samples, depth + 1)
			_route_pose_to_pose(bp, best_mid, p1, half_width, rng, cursor, samples, depth + 1)
			return

	# Final guaranteed-clear fallback: sample Hermite and project every sample clear of walls & obstacles.
	_append_clamped_clear_span(bp, p0, p1, half_width, cursor, samples)


static func _find_span_blocker(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	p0: _Pose,
	p1: _Pose,
	half_width: float
) -> Dictionary:
	var chord := p1.pos - p0.pos
	var dist := chord.length()
	var t_scale := _hermite_tangent_scale(dist)
	var m0 := Vector3(cos(p0.yaw), 0.0, sin(p0.yaw)) * t_scale
	var m1 := Vector3(cos(p1.yaw), 0.0, sin(p1.yaw)) * t_scale
	var steps: int = maxi(10, int(ceil(dist / 1.1)))
	for i in range(1, steps):
		var u: float = float(i) / float(steps)
		var pt := _eval_hermite(p0.pos, m0, p1.pos, m1, u)
		if not bp.is_point_inside_bounds(pt, half_width + 1.0, CLEARANCE_HEIGHT_M):
			return {"kind": "bounds", "point": pt, "u": u, "obstacle": null}
		var obs := bp.find_blocking_obstacle(pt, half_width, CLEARANCE_HEIGHT_M)
		if obs != null:
			return {"kind": "obstacle", "point": pt, "u": u, "obstacle": obs}
	return {}


static func _build_detour_candidates(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	p0: _Pose,
	p1: _Pose,
	blocker: Dictionary,
	half_width: float,
	rng: DeterministicRng
) -> Array[_Pose]:
	var candidates: Array[_Pose] = []
	var hit_pt: Vector3 = blocker["point"]
	var chord := p1.pos - p0.pos
	var dir_xz := Vector3(chord.x, 0.0, chord.z)
	if dir_xz.length_squared() < 1e-4:
		dir_xz = Vector3(cos(p0.yaw), 0.0, sin(p0.yaw))
	else:
		dir_xz = dir_xz.normalized()
	var perp := Vector3(-dir_xz.z, 0.0, dir_xz.x)
	var base_yaw := atan2(dir_xz.z, dir_xz.x)

	var obs: LocationBlueprint.ObstacleVolume = blocker.get("obstacle", null)
	if obs != null:
		var clear_r: float = obs.get_bounding_radius_xz() + half_width + 2.4
		var side_first: float = 1.0 if rng.next_float() < 0.5 else -1.0
		var y_mid: float = clampf(lerpf(p0.pos.y, p1.pos.y, 0.5), bp.min_track_y + 0.6, bp.max_track_y - 2.2)

		# Lateral bypass candidates (both sides of obstacle)
		for sign_idx in range(2):
			var s_dir: float = side_first if sign_idx == 0 else -side_first
			var bypass_pos := Vector3(
				obs.center.x + perp.x * s_dir * clear_r,
				y_mid,
				obs.center.z + perp.z * s_dir * clear_r
			)
			bypass_pos = _clamp_to_safe_point(bp, bypass_pos, half_width)
			if bp.is_point_clear(bypass_pos, half_width, CLEARANCE_HEIGHT_M):
				var yaw_to_end := atan2(p1.pos.z - bypass_pos.z, p1.pos.x - bypass_pos.x)
				candidates.append(_Pose.make(bypass_pos, lerpf_angle(base_yaw, yaw_to_end, 0.5)))

		# Elevated bridge over the obstacle if ceiling permits
		var over_y: float = obs.get_top_y() + 2.4
		if over_y <= bp.max_track_y - CLEARANCE_HEIGHT_M - 0.2:
			var over_pos := _clamp_to_safe_point(bp, Vector3(obs.center.x, over_y, obs.center.z), half_width)
			if bp.is_point_clear(over_pos, half_width, CLEARANCE_HEIGHT_M):
				candidates.append(_Pose.make(over_pos, base_yaw))
	else:
		# Bounds hit: pull midpoint cleanly toward room center
		var center := bp.world_bounds.get_center()
		var pulled := hit_pt.lerp(Vector3(center.x, lerpf(p0.pos.y, p1.pos.y, 0.5), center.z), 0.55)
		pulled = _clamp_to_safe_point(bp, pulled, half_width)
		pulled = _nudge_clear_of_obstacles(bp, pulled, half_width)
		if bp.is_point_clear(pulled, half_width, CLEARANCE_HEIGHT_M):
			var yaw_pull := atan2(p1.pos.z - pulled.z, p1.pos.x - pulled.x)
			candidates.append(_Pose.make(pulled, yaw_pull))

	return candidates


static func _append_hermite_span(
	p0: _Pose,
	p1: _Pose,
	half_width: float,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData],
	_bank_hint: float
) -> void:
	var dist := p0.pos.distance_to(p1.pos)
	if dist < 0.05:
		return
	var t_scale := _hermite_tangent_scale(dist)
	var m0 := Vector3(cos(p0.yaw), 0.0, sin(p0.yaw)) * t_scale
	var m1 := Vector3(cos(p1.yaw), 0.0, sin(p1.yaw)) * t_scale
	var steps: int = maxi(8, int(ceil(dist / SAMPLE_SPACING_M)))

	for i in range(steps + 1):
		if i == 0 and not samples.is_empty():
			continue
		var u: float = float(i) / float(steps)
		var pos := _eval_hermite(p0.pos, m0, p1.pos, m1, u)
		var deriv := _eval_hermite_deriv(p0.pos, m0, p1.pos, m1, u)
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


static func _append_clamped_clear_span(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	p0: _Pose,
	p1: _Pose,
	half_width: float,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData]
) -> void:
	var dist := p0.pos.distance_to(p1.pos)
	var t_scale := _hermite_tangent_scale(dist)
	var m0 := Vector3(cos(p0.yaw), 0.0, sin(p0.yaw)) * t_scale
	var m1 := Vector3(cos(p1.yaw), 0.0, sin(p1.yaw)) * t_scale
	var steps: int = maxi(10, int(ceil(dist / SAMPLE_SPACING_M)))

	var raw_pts: Array[Vector3] = []
	raw_pts.resize(steps + 1)
	for i in range(steps + 1):
		var u: float = float(i) / float(steps)
		var pt := _eval_hermite(p0.pos, m0, p1.pos, m1, u)
		if i > 0 and i < steps:
			pt = _clamp_to_safe_point(bp, pt, half_width)
			pt = _nudge_clear_of_obstacles(bp, pt, half_width)
			pt = _clamp_to_safe_point(bp, pt, half_width)
		raw_pts[i] = pt

	# One light Laplacian smoothing pass on interior points (accepting only if still clear)
	for _pass in range(2):
		for i in range(1, steps):
			var smoothed := (raw_pts[i - 1] + raw_pts[i] * 2.0 + raw_pts[i + 1]) * 0.25
			if bp.is_point_clear(smoothed, half_width, CLEARANCE_HEIGHT_M):
				raw_pts[i] = smoothed

	for i in range(steps + 1):
		if i == 0 and not samples.is_empty():
			continue
		var pos := raw_pts[i]
		var prev_p := raw_pts[maxi(0, i - 1)]
		var next_p := raw_pts[mini(steps, i + 1)]
		var tangent := Vec3Math.safe_normalize(next_p - prev_p, Vector3(cos(p1.yaw), 0.0, sin(p1.yaw)))
		if i == steps:
			tangent = Vector3(cos(p1.yaw), 0.0, sin(p1.yaw))
		var flat_right := Vec3Math.safe_normalize(Vector3(-tangent.z, 0.0, tangent.x), Vector3.RIGHT)
		var normal := Vec3Math.safe_normalize(flat_right.cross(tangent), Vector3.UP)
		TrackGeometry._push_sample(
			cursor, samples, half_width, pos, tangent, normal,
			0.0, false, false, 0.0
		)

	cursor.pos = p1.pos
	cursor.yaw = p1.yaw
	cursor.segment_index += 1


static func _ensure_exact_finale_docking(
	finale_pose: _Pose,
	half_width: float,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData]
) -> void:
	var target_tangent := Vector3(cos(finale_pose.yaw), 0.0, sin(finale_pose.yaw)).normalized()
	if samples.is_empty():
		TrackGeometry._push_sample(
			cursor, samples, half_width, finale_pose.pos, target_tangent, Vector3.UP,
			0.0, false, false, 0.0
		)
		return
	var last := samples[samples.size() - 1]
	if last.pos.distance_to(finale_pose.pos) > 0.05:
		TrackGeometry._push_sample(
			cursor, samples, half_width, finale_pose.pos, target_tangent, Vector3.UP,
			0.0, false, false, 0.0
		)
		last = samples[samples.size() - 1]
	last.pos = finale_pose.pos
	last.tangent = target_tangent
	last.normal = Vector3.UP
	last.right = Vec3Math.safe_normalize(target_tangent.cross(Vector3.UP), Vector3.RIGHT)


static func _clamp_to_safe_point(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	p: Vector3,
	half_width: float
) -> Vector3:
	var pad_xz: float = half_width + 1.25
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var lo_x := min_p.x + pad_xz
	var hi_x := max_p.x - pad_xz
	var lo_z := min_p.z + pad_xz
	var hi_z := max_p.z - pad_xz
	var lo_y := maxf(min_p.y, bp.min_track_y + 0.1)
	var hi_y := minf(max_p.y - CLEARANCE_HEIGHT_M - 0.1, bp.max_track_y - 0.1)
	return Vector3(
		clampf(p.x, minf(lo_x, hi_x), maxf(lo_x, hi_x)),
		clampf(p.y, minf(lo_y, hi_y), maxf(lo_y, hi_y)),
		clampf(p.z, minf(lo_z, hi_z), maxf(lo_z, hi_z))
	)


static func _nudge_clear_of_obstacles(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	p: Vector3,
	half_width: float
) -> Vector3:
	var out := p
	var pad_xz: float = half_width + 0.85
	for _iter in range(4):
		var obs := bp.find_blocking_obstacle(out, half_width, CLEARANCE_HEIGHT_M)
		if obs == null:
			break
		var dx: float = out.x - obs.center.x
		var dz: float = out.z - obs.center.z
		var push_dir := Vector2(dx, dz)
		if push_dir.length_squared() < 1e-4:
			var room_c := bp.world_bounds.get_center()
			push_dir = Vector2(room_c.x - obs.center.x, room_c.z - obs.center.z)
			if push_dir.length_squared() < 1e-4:
				push_dir = Vector2(1.0, 0.0)
		push_dir = push_dir.normalized()
		var target_r: float = obs.get_bounding_radius_xz() + pad_xz + 0.6
		var pushed := Vector3(obs.center.x + push_dir.x * target_r, out.y, obs.center.z + push_dir.y * target_r)
		if bp.is_point_inside_bounds(pushed, half_width + 1.0, CLEARANCE_HEIGHT_M):
			out = pushed
		else:
			# Try pushing opposite or elevating over obstacle
			var opp := Vector3(obs.center.x - push_dir.x * target_r, out.y, obs.center.z - push_dir.y * target_r)
			if bp.is_point_inside_bounds(opp, half_width + 1.0, CLEARANCE_HEIGHT_M):
				out = opp
			else:
				var over_y := obs.get_top_y() + CLEARANCE_HEIGHT_M + 0.5
				out.y = minf(bp.max_track_y - CLEARANCE_HEIGHT_M - 0.1, over_y)
	return out


static func _apply_smooth_banking(
	samples: Array[SimTypes.TrackSampleData],
	half_width: float,
	max_bank_deg_limit: float = 65.0
) -> void:
	var max_deg: float = minf(28.0, maxf(0.0, max_bank_deg_limit))
	var max_bank: float = minf(deg_to_rad(max_deg), atan(1.65 / maxf(1.4, half_width)))
	var n: int = samples.size()
	if n < 2:
		return
	var banks := PackedFloat32Array()
	var scratch := PackedFloat32Array()
	banks.resize(n)
	scratch.resize(n)
	for i in range(n):
		var edge_fade: float = 1.0
		if i < 12:
			edge_fade = TrackGeometry.smoothstep01(float(i) / 12.0)
		elif i > n - 12:
			edge_fade = TrackGeometry.smoothstep01(float(n - 1 - i) / 12.0)
		banks[i] = clampf(-samples[i].curvature_lateral * 5.2, -max_bank, max_bank) * edge_fade

	for _pass in range(8):
		scratch[0] = banks[0]
		scratch[n - 1] = banks[n - 1]
		for i in range(1, n - 1):
			scratch[i] = banks[i - 1] * 0.25 + banks[i] * 0.5 + banks[i + 1] * 0.25
		for i in range(n):
			banks[i] = scratch[i]

	for i in range(n):
		var smp := samples[i]
		var bank: float = banks[i]
		var flat_right := Vec3Math.safe_normalize(Vector3(-smp.tangent.z, 0.0, smp.tangent.x), Vector3.RIGHT)
		var base_up := Vec3Math.safe_normalize(flat_right.cross(smp.tangent), Vector3.UP)
		if absf(bank) > 1e-4:
			smp.bank_angle = bank
			smp.normal = TrackGeometry.rotate_around_axis(base_up, smp.tangent, -bank)
			smp.right = Vec3Math.safe_normalize(smp.tangent.cross(smp.normal), Vector3.RIGHT)
		else:
			smp.bank_angle = 0.0
			smp.normal = base_up
			smp.right = flat_right


static func _hermite_tangent_scale(dist: float) -> float:
	return clampf(dist * 0.44, 3.0, 26.0)


static func _eval_hermite(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, u: float) -> Vector3:
	var u2: float = u * u
	var u3: float = u2 * u
	var h00: float = 2.0 * u3 - 3.0 * u2 + 1.0
	var h10: float = u3 - 2.0 * u2 + u
	var h01: float = -2.0 * u3 + 3.0 * u2
	var h11: float = u3 - u2
	return p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11


static func _eval_hermite_deriv(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, u: float) -> Vector3:
	var u2: float = u * u
	var dh00: float = 6.0 * u2 - 6.0 * u
	var dh10: float = 3.0 * u2 - 4.0 * u + 1.0
	var dh01: float = -6.0 * u2 + 6.0 * u
	var dh11: float = 3.0 * u2 - 2.0 * u
	return p0 * dh00 + m0 * dh10 + p1 * dh01 + m1 * dh11


static func lerpf_angle(a: float, b: float, t: float) -> float:
	var diff := atan2(sin(b - a), cos(b - a))
	return a + diff * t
