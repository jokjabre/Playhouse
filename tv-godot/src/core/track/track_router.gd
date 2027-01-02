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


class _EndcapPlan extends RefCounted:
	var approach_pose: _Pose = null
	var dock_pose: _Pose = null
	var segments: Array[TrackGeometry.SegmentDef] = []
	var use_straight_approach: bool = false
	var preserve_dock_pitch: bool = false
	var total_len: float = 0.0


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
	hazards_intensity: int = 4,
	disabled_hazards: PackedStringArray = PackedStringArray(),
	track_type_id: String = "toy-plastic",
	rail_height_meters: float = 0.36,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M,
	min_length: float = 0.0,
	max_length: float = 0.0,
	elevation_profile: String = "",
	finale_id: String = ""
) -> SimTypes.TrackCourseData:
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
	var rng := DeterministicRng.new(p_seed)

	var course := TrackGeometry.CourseData.new()
	var start_pose := _pick_start_pose(blueprint, half_width, rng, elevation_profile)
	var finale_pad := _pick_finale_pad(blueprint, start_pose, half_width, rng, finale_id)
	var endcap_plan := _build_endcap_plan(blueprint, finale_pad, endcap, half_width)
	var landmarks := _select_landmarks(
		blueprint, start_pose, finale_pad, rng,
		endcap_plan.approach_pose if endcap_plan.use_straight_approach else null
	)

	var cursor := TrackGeometry.BuilderCursor.new()
	cursor.pos = start_pose.pos
	cursor.yaw = start_pose.yaw
	cursor.s = 0.0
	cursor.segment_index = 0

	var start_gate_s: float = 11.2
	if KidsBedroomRoutes.handles_blueprint(blueprint):
		start_gate_s = KidsBedroomRoutes.build_sprint_samples(
			blueprint,
			finale_pad,
			endcap_plan.approach_pose.pos,
			endcap_plan.approach_pose.yaw,
			half_width,
			elevation_profile,
			min_length,
			max_length,
			rng,
			cursor,
			course.samples,
			style_id
		)
	else:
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
		start_gate_s = clampf(launch_len - 0.8, 5.0, maxf(5.5, launch_len))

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
		var scenic_points := _generate_scenic_waypoints(
			blueprint, current_pose, endcap_plan.approach_pose, half_width, rng, style_id
		)
		for sp in scenic_points:
			_route_pose_to_pose(
				blueprint, current_pose, sp, half_width, rng, cursor, course.samples, 0
			)
			current_pose = sp

		# Multi-pass vertical indoor routing when a length budget requires longer runs (e.g. Pursuit 440m+).
		# Keep short downhill slide-run chutes direct and monotonically descending instead of adding high loops.
		var target_length: float = _compute_target_length(min_length, max_length, rng)
		var skip_multipass_for_short_slide: bool = (
			style_id == "slide-run"
			and elevation_profile == "downhill"
			and max_length <= 260.0
		)
		if target_length > 0.0 and not skip_multipass_for_short_slide:
			current_pose = _append_multipass_length_loops(
				blueprint,
				current_pose,
				endcap_plan.approach_pose,
				endcap_plan.total_len,
				target_length,
				half_width,
				elevation_profile,
				rng,
				cursor,
				course.samples
			)

		# 3. Smooth pre-approach alignment + endcap shaping docking cleanly onto finale_pad.
		if endcap_plan.use_straight_approach:
			current_pose = _route_pre_approach_lead_in(
				blueprint, current_pose, endcap_plan.approach_pose, half_width, rng, cursor, course.samples
			)

		_route_pose_to_pose(
			blueprint, current_pose, endcap_plan.approach_pose, half_width, rng, cursor, course.samples, 0
		)

	if not endcap_plan.segments.is_empty():
		cursor.pos = endcap_plan.approach_pose.pos
		cursor.yaw = endcap_plan.approach_pose.yaw
		TrackGeometry.append_segments_to_arrays(
			cursor, endcap_plan.segments, course.samples, course.loops, half_width, max_bank_deg
		)

	# Guarantee exact docking sample at endcap_plan.dock_pose (preserving kicker launch pitch when applicable).
	_ensure_exact_finale_docking(
		endcap_plan.dock_pose, half_width, cursor, course.samples, endcap_plan.preserve_dock_pitch
	)

	# 4. Curvatures, banking, and danger-zone force-wall scoring (preserve authored docking yaw & marathon tiers).
	TrackGeometry.recompute_curvatures(course.samples, 0, false)
	_apply_smooth_banking(course.samples, half_width, max_bank_deg)
	TrackRelaxer.compute_guard_intensities(course.samples, false)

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
	if supports_hazards:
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
				false,
				start_gate_s + 65.0,
				total_len - 22.0,
				-1.0,
				0.0,
				allowed_hazards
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
	rng: DeterministicRng,
	elevation_profile: String = ""
) -> _Pose:
	var matching := bp.pick_matching_start_anchors(elevation_profile)
	if not matching.is_empty():
		var idx: int = int(floor(rng.next_float() * float(matching.size()))) % matching.size()
		var anchor := matching[idx]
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
	rng: DeterministicRng,
	finale_id: String = ""
) -> LocationBlueprint.FinalePadSlot:
	var matching := bp.pick_matching_finale_pads(finale_id)
	if not matching.is_empty():
		var idx: int = int(floor(rng.next_float() * float(matching.size()))) % matching.size()
		return matching[idx]
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset := half_width + 4.0
	var entry_y := clampf(bp.min_track_y + 1.0, bp.min_track_y + 0.2, bp.max_track_y - 2.0)
	var entry := Vector3(max_p.x - inset, entry_y, lerpf(min_p.z + inset, max_p.z - inset, 0.75))
	entry = _nudge_clear_of_obstacles(bp, entry, half_width)
	var yaw := atan2(entry.z - start_pose.pos.z, entry.x - start_pose.pos.x)
	var pad_aabb := AABB(entry - Vector3(6.0, 0.0, 6.0), Vector3(12.0, 10.0, 12.0))
	return LocationBlueprint.FinalePadSlot.make("auto-finale-pad", entry, yaw, pad_aabb, bp.floor_y, true)


static func _compute_target_length(min_length: float, max_length: float, rng: DeterministicRng) -> float:
	if max_length <= 0.0:
		return 0.0
	var lo: float = clampf(min_length if min_length > 0.0 else 120.0, 100.0, 1000.0)
	var hi: float = clampf(max_length, lo, 1000.0)
	return clampf(lo + rng.next_float() * (hi - lo), lo, hi)


static func _compute_safe_reverse_len(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	origin: Vector3,
	back_dir_xz: Vector3,
	desired_len: float,
	half_width: float,
	slope_up_per_m: float = 0.0
) -> float:
	var max_y: float = minf(bp.world_bounds.position.y + bp.world_bounds.size.y - CLEARANCE_HEIGHT_M - 0.5, bp.max_track_y - 2.0)
	var safe_len: float = 0.0
	var d: float = 1.0
	while d <= desired_len + 0.01:
		var cand_y: float = clampf(origin.y + d * slope_up_per_m, bp.min_track_y + 0.1, max_y)
		var pt := Vector3(origin.x + back_dir_xz.x * d, cand_y, origin.z + back_dir_xz.z * d)
		if not bp.is_point_clear(pt, half_width, CLEARANCE_HEIGHT_M):
			break
		safe_len = d
		d += 1.0
	return safe_len


static func _build_endcap_plan(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	finale_pad: LocationBlueprint.FinalePadSlot,
	endcap: FinaleTypes.FinaleEndcapSpec,
	half_width: float
) -> _EndcapPlan:
	var plan := _EndcapPlan.new()
	var finale_fwd := Vec3Math.safe_normalize(
		Vector3(cos(finale_pad.entry_yaw), 0.0, sin(finale_pad.entry_yaw)),
		Vector3.RIGHT
	)
	var back_dir := -finale_fwd
	plan.dock_pose = _Pose.make(finale_pad.entry_pos, finale_pad.entry_yaw)
	plan.approach_pose = plan.dock_pose

	if endcap == null or endcap.endcap_kind == FinaleTypes.ENDCAP_NONE:
		return plan

	if endcap.endcap_kind == FinaleTypes.ENDCAP_KICKER:
		var kicker_len: float = maxf(3.5, endcap.kicker_length)
		var kicker_rise: float = maxf(0.2, endcap.kicker_rise)
		var kicker_start_y: float = clampf(
			finale_pad.entry_pos.y - kicker_rise,
			bp.min_track_y + 0.2,
			finale_pad.entry_pos.y - 0.2
		)
		var actual_rise: float = maxf(0.2, finale_pad.entry_pos.y - kicker_start_y)
		var kicker_start := Vector3(
			finale_pad.entry_pos.x + back_dir.x * kicker_len,
			kicker_start_y,
			finale_pad.entry_pos.z + back_dir.z * kicker_len
		)
		var kicker_clear := bp.is_point_clear(kicker_start, half_width, CLEARANCE_HEIGHT_M)
		if kicker_clear:
			var desired_app: float = clampf(endcap.approach_length, 12.0, 16.0)
			var app_len: float = _compute_safe_reverse_len(bp, kicker_start, back_dir, desired_app, half_width)
			if app_len >= 4.0:
				var app_start := kicker_start + back_dir * app_len
				plan.approach_pose = _Pose.make(app_start, finale_pad.entry_yaw)
				plan.segments.append(TrackGeometry.SegmentDef.make_straight(app_len, 0.0, endcap.approach_boost_speed))
				plan.total_len += app_len
			else:
				plan.approach_pose = _Pose.make(kicker_start, finale_pad.entry_yaw)
			plan.segments.append(TrackGeometry.SegmentDef.make_kicker(kicker_len, actual_rise))
			plan.total_len += sqrt(kicker_len * kicker_len + actual_rise * actual_rise)
			plan.use_straight_approach = true
			plan.preserve_dock_pitch = true
		return plan

	if endcap.endcap_kind == FinaleTypes.ENDCAP_RUNWAY:
		var desired_runway: float = 6.0 if bp.is_enclosed else clampf(endcap.approach_length, 10.0, 16.0)
		var runway_len: float = _compute_safe_reverse_len(bp, finale_pad.entry_pos, back_dir, desired_runway, half_width)
		if runway_len >= 4.0:
			var runway_start := finale_pad.entry_pos + back_dir * runway_len
			plan.approach_pose = _Pose.make(runway_start, finale_pad.entry_yaw)
			plan.segments.append(TrackGeometry.SegmentDef.make_straight(runway_len, 0.0, endcap.approach_boost_speed))
			plan.total_len = runway_len
			plan.use_straight_approach = true
		return plan

	if endcap.endcap_kind == FinaleTypes.ENDCAP_CHUTE:
		var lip_y: float = finale_pad.entry_pos.y
		if finale_pad.pad_bounds.has_volume():
			var b: AABB = finale_pad.pad_bounds
			var water_y: float = b.position.y + clampf(b.size.y * 0.45, 1.4, 4.2)
			var rim_y: float = water_y + 1.6
			lip_y = clampf(maxf(finale_pad.entry_pos.y, rim_y + 0.6), bp.min_track_y + 0.4, bp.max_track_y - 2.0)
		var dock_pos := Vector3(finale_pad.entry_pos.x, lip_y, finale_pad.entry_pos.z)
		plan.dock_pose = _Pose.make(dock_pos, finale_pad.entry_yaw)
		plan.approach_pose = plan.dock_pose

		const CHUTE_DESIRED_LEN: float = 12.0
		const CHUTE_SLOPE: float = 0.22
		var desired_chute: float = 6.0 if bp.is_enclosed else CHUTE_DESIRED_LEN
		var chute_len: float = _compute_safe_reverse_len(bp, dock_pos, back_dir, desired_chute, half_width, CHUTE_SLOPE)
		if chute_len >= 4.0:
			var max_start_y: float = minf(bp.world_bounds.position.y + bp.world_bounds.size.y - CLEARANCE_HEIGHT_M - 0.5, bp.max_track_y - 2.0)
			var start_y: float = clampf(dock_pos.y + chute_len * CHUTE_SLOPE, dock_pos.y, max_start_y)
			var chute_start := Vector3(
				dock_pos.x + back_dir.x * chute_len,
				start_y,
				dock_pos.z + back_dir.z * chute_len
			)
			var dy: float = dock_pos.y - start_y
			plan.approach_pose = _Pose.make(chute_start, finale_pad.entry_yaw)
			plan.segments.append(TrackGeometry.SegmentDef.make_straight(chute_len, dy, endcap.approach_boost_speed))
			plan.total_len = sqrt(chute_len * chute_len + dy * dy)
			plan.use_straight_approach = true
		return plan

	return plan


static func _build_vertical_tiers(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	elevation_profile: String
) -> Array[float]:
	var lo_y: float = clampf(bp.min_track_y + 0.9, bp.world_bounds.position.y + 0.6, bp.max_track_y - CLEARANCE_HEIGHT_M - 0.4)
	var scenic_cap: float = TrackQualitySpec.effective_max_scenic_y(bp)
	var hi_y: float = minf(scenic_cap, minf(bp.world_bounds.position.y + bp.world_bounds.size.y - CLEARANCE_HEIGHT_M - 0.6, bp.max_track_y - CLEARANCE_HEIGHT_M - 0.4))
	var tiers: Array[float] = []
	if hi_y <= lo_y + 0.5:
		tiers.append(lo_y)
		return tiers

	var step: float = maxf(SELF_CROSS_MIN_DZ_M + 1.8, 4.6)
	var raw: Array[float] = []
	var y: float = lo_y
	while y <= hi_y + 0.05:
		raw.append(minf(y, hi_y))
		y += step
	if raw.is_empty():
		raw.append(lo_y)
	elif raw[raw.size() - 1] < hi_y - 2.2:
		raw.append(hi_y)

	# Prefer grounded-to-mid scenic tiers instead of shooting straight to the ceiling box.
	var take_mid_first: bool = (elevation_profile != "flat" and raw.size() >= 2)
	if take_mid_first:
		var mid_idx: int = int(raw.size() / 2)
		tiers.append(raw[mid_idx])
		for idx in range(raw.size()):
			if idx != mid_idx:
				tiers.append(raw[idx])
	else:
		for v in raw:
			tiers.append(v)
	return tiers


static func _pick_best_ring_tier(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	tiers: Array[float],
	ring_corners_xz: Array[Vector2],
	half_width: float,
	prev_tier_y: float,
	ref_y: float = NAN,
	approach_y: float = NAN
) -> float:
	const MAX_DRIVABLE_RISE_M: float = 10.0
	var best_y: float = tiers[0]
	var best_score: float = -1000.0
	for tier_idx in range(tiers.size()):
		var ty: float = tiers[tier_idx]
		var clear_count: int = 0
		for c in ring_corners_xz:
			if bp.is_point_clear(Vector3(c.x, ty, c.y), half_width, CLEARANCE_HEIGHT_M):
				clear_count += 1
		var dz_sep: float = absf(ty - prev_tier_y)
		var sep_bonus: float = 2.0 if (prev_tier_y < -1e4 or dz_sep >= SELF_CROSS_MIN_DZ_M) else -4.0
		var slope_penalty: float = 0.0
		if not is_nan(ref_y):
			var rise_from_ref: float = absf(ty - ref_y)
			if rise_from_ref > MAX_DRIVABLE_RISE_M:
				slope_penalty += (rise_from_ref - MAX_DRIVABLE_RISE_M) * 0.85
		if not is_nan(approach_y):
			var rise_to_end: float = absf(ty - approach_y)
			if rise_to_end > MAX_DRIVABLE_RISE_M * 1.4:
				slope_penalty += (rise_to_end - MAX_DRIVABLE_RISE_M * 1.4) * 0.45
		var score: float = float(clear_count) * 3.0 + sep_bonus - slope_penalty - float(tier_idx) * 0.15
		if score > best_score:
			best_score = score
			best_y = ty
	return best_y


static func _append_multipass_length_loops(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	start_pose: _Pose,
	approach_pose: _Pose,
	endcap_len: float,
	target_length: float,
	half_width: float,
	elevation_profile: String,
	rng: DeterministicRng,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData]
) -> _Pose:
	const MAX_EXTRA_PASSES: int = 6
	var current_pose := start_pose
	if cursor.s + current_pose.pos.distance_to(approach_pose.pos) + endcap_len >= target_length:
		return current_pose

	var pad_xz: float = half_width + 3.5
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var rx_min: float = min_p.x + pad_xz
	var rx_max: float = max_p.x - pad_xz
	var rz_min: float = min_p.z + pad_xz
	var rz_max: float = max_p.z - pad_xz
	var room_w: float = rx_max - rx_min
	var room_d: float = rz_max - rz_min
	if room_w < 16.0 or room_d < 16.0:
		return current_pose

	var room_center := Vector2((rx_min + rx_max) * 0.5, (rz_min + rz_max) * 0.5)
	var tiers := _build_vertical_tiers(bp, elevation_profile)
	var prev_tier_y: float = -1e5

	# Pick consistent winding direction matching current heading to avoid U-turn kinks.
	var rel := Vector2(current_pose.pos.x - room_center.x, current_pose.pos.z - room_center.y)
	var fwd := Vector2(cos(current_pose.yaw), sin(current_pose.yaw))
	var cross_y: float = rel.x * fwd.y - rel.y * fwd.x
	var winding: float = 1.0 if cross_y >= 0.0 else -1.0

	var radius_scales: Array[float] = [0.68, 0.58, 0.74, 0.52, 0.64, 0.78]
	for pass_idx in range(MAX_EXTRA_PASSES):
		if cursor.s + current_pose.pos.distance_to(approach_pose.pos) + endcap_len >= target_length:
			break

		var scale_f: float = radius_scales[pass_idx % radius_scales.size()]
		var hx: float = clampf(room_w * 0.5 * scale_f, 8.0, room_w * 0.5 - 1.5)
		var hz: float = clampf(room_d * 0.5 * scale_f, 8.0, room_d * 0.5 - 1.5)
		var shift_x: float = (rng.next_float() - 0.5) * minf(6.0, room_w * 0.5 - hx)
		var shift_z: float = (rng.next_float() - 0.5) * minf(6.0, room_d * 0.5 - hz)
		var cx: float = clampf(room_center.x + shift_x, rx_min + hx, rx_max - hx)
		var cz: float = clampf(room_center.y + shift_z, rz_min + hz, rz_max - hz)

		var base_corners: Array[Vector2] = [
			Vector2(cx + hx, cz - hz),
			Vector2(cx + hx, cz + hz),
			Vector2(cx - hx, cz + hz),
			Vector2(cx - hx, cz - hz),
		]
		if winding < 0.0:
			base_corners.reverse()

		var tier_y: float = _pick_best_ring_tier(
			bp,
			tiers,
			base_corners,
			half_width,
			prev_tier_y,
			current_pose.pos.y,
			approach_pose.pos.y
		)
		# Pick the starting corner closest to current_pose so entering the loop flows forward.
		var start_corner_idx: int = 0
		var best_dist_sq: float = INF
		for ci in range(4):
			var c := base_corners[ci]
			var d_sq: float = Vector2(current_pose.pos.x - c.x, current_pose.pos.z - c.y).length_squared()
			if d_sq < best_dist_sq:
				best_dist_sq = d_sq
				start_corner_idx = ci

		var ring_poses: Array[_Pose] = []
		for step_i in range(4):
			var cur_c := base_corners[(start_corner_idx + step_i) % 4]
			var nxt_c := base_corners[(start_corner_idx + step_i + 1) % 4]
			var pt := _clamp_to_safe_point(bp, Vector3(cur_c.x, tier_y, cur_c.y), half_width)
			if not bp.is_point_clear(pt, half_width, CLEARANCE_HEIGHT_M):
				pt = _nudge_clear_of_obstacles(bp, pt, half_width)
				pt = _clamp_to_safe_point(bp, pt, half_width)
			if not bp.is_point_clear(pt, half_width, CLEARANCE_HEIGHT_M):
				continue
			var tan_yaw := atan2(nxt_c.y - cur_c.y, nxt_c.x - cur_c.x)
			ring_poses.append(_Pose.make(pt, tan_yaw))

		if ring_poses.size() < 3:
			prev_tier_y = tier_y
			continue

		for rp in ring_poses:
			if cursor.s + current_pose.pos.distance_to(approach_pose.pos) + endcap_len >= target_length:
				break
			_route_pose_to_pose(bp, current_pose, rp, half_width, rng, cursor, samples, 0)
			current_pose = rp
		prev_tier_y = tier_y

	return current_pose


static func _route_pre_approach_lead_in(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	current_pose: _Pose,
	approach_pose: _Pose,
	half_width: float,
	rng: DeterministicRng,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData]
) -> _Pose:
	var to_app := Vector3(approach_pose.pos.x - current_pose.pos.x, 0.0, approach_pose.pos.z - current_pose.pos.z)
	var dist_xz := to_app.length()
	var app_fwd := Vector3(cos(approach_pose.yaw), 0.0, sin(approach_pose.yaw))
	var cur_fwd := Vector3(cos(current_pose.yaw), 0.0, sin(current_pose.yaw))
	var needs_align: bool = dist_xz >= 4.0 and to_app.normalized().dot(app_fwd) < -0.15
	var needs_clearance: bool = dist_xz < 8.0 and cur_fwd.dot(app_fwd) < 0.6
	if not needs_align and not needs_clearance:
		return current_pose

	var perp := Vector3(-app_fwd.z, 0.0, app_fwd.x)
	var lead_y: float = lerpf(current_pose.pos.y, approach_pose.pos.y, 0.65)
	var best_pose: _Pose = null
	var best_dist: float = INF
	var back_offsets: Array[float] = [6.0, 2.0, -4.0]
	for back_off in back_offsets:
		for side_val in [1.0, -1.0]:
			var raw_pt := Vector3(
				approach_pose.pos.x - app_fwd.x * back_off + perp.x * float(side_val) * 14.0,
				lead_y,
				approach_pose.pos.z - app_fwd.z * back_off + perp.z * float(side_val) * 14.0
			)
			var pt := _clamp_to_safe_point(bp, raw_pt, half_width)
			if not bp.is_point_clear(pt, half_width, CLEARANCE_HEIGHT_M):
				continue
			var d := pt.distance_to(current_pose.pos)
			if d < best_dist:
				best_dist = d
				var lead_yaw := atan2(approach_pose.pos.z - pt.z, approach_pose.pos.x - pt.x)
				best_pose = _Pose.make(pt, lead_yaw)
		if best_pose != null:
			break

	if best_pose != null:
		_route_pose_to_pose(bp, current_pose, best_pose, half_width, rng, cursor, samples, 0)
		return best_pose
	return current_pose


static func _select_landmarks(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	start_pose: _Pose,
	finale_pad: LocationBlueprint.FinalePadSlot,
	rng: DeterministicRng,
	approach_pose: _Pose = null
) -> Array[LocationBlueprint.LandmarkAnchor]:
	var pool: Array[LocationBlueprint.LandmarkAnchor] = []
	for a in bp.anchors:
		if a == null:
			continue
		if approach_pose != null and a.exit_pos.distance_to(approach_pose.pos) < 6.5:
			continue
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
	target_pose: _Pose,
	half_width: float,
	rng: DeterministicRng,
	style_id: String
) -> Array[_Pose]:
	var out: Array[_Pose] = []
	var dist := from_pose.pos.distance_to(target_pose.pos)
	if dist < 24.0:
		return out

	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var inset := half_width + 3.0
	if (max_p.x - min_p.x) < inset * 2.5 or (max_p.z - min_p.z) < inset * 2.5:
		return out

	var mid := from_pose.pos.lerp(target_pose.pos, 0.5)
	var chord := target_pose.pos - from_pose.pos
	var perp := Vector3(-chord.z, 0.0, chord.x)
	if perp.length_squared() < 1e-4:
		perp = Vector3(0.0, 0.0, 1.0)
	else:
		perp = perp.normalized()

	var side_sign: float = 1.0 if rng.next_float() < 0.5 else -1.0
	var lat_shift: float
	var cand_y: float
	if style_id == "slide-run":
		# Gentle sweeping downhill arc that stays monotonically descending between deck & tank approach.
		lat_shift = side_sign * clampf(dist * (0.08 + rng.next_float() * 0.10), 3.0, 9.5)
		cand_y = clampf(
			lerpf(from_pose.pos.y, target_pose.pos.y, 0.52),
			bp.min_track_y + 0.8,
			bp.max_track_y - 2.2
		)
	else:
		lat_shift = side_sign * clampf(dist * (0.14 + rng.next_float() * 0.14), 4.0, 14.0)
		var elev_span: float = maxf(0.5, minf(8.0, (bp.max_track_y - bp.min_track_y) * 0.35))
		cand_y = clampf(mid.y + (rng.next_float() - 0.35) * elev_span, bp.min_track_y + 0.8, bp.max_track_y - 2.2)

	var candidate_pos := Vector3(
		mid.x + perp.x * lat_shift,
		cand_y,
		mid.z + perp.z * lat_shift
	)
	candidate_pos = _clamp_to_safe_point(bp, candidate_pos, half_width)
	candidate_pos = _nudge_clear_of_obstacles(bp, candidate_pos, half_width)

	if bp.is_point_clear(candidate_pos, half_width, CLEARANCE_HEIGHT_M):
		var yaw := atan2(target_pose.pos.z - candidate_pos.z, target_pose.pos.x - candidate_pos.x)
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
		var best_half_clear: _Pose = null
		var best_half_score: float = INF
		var best_any: _Pose = null
		var best_any_score: float = INF
		for mid_pose in candidates:
			var b1 := _find_span_blocker(bp, p0, mid_pose, half_width)
			var b2 := _find_span_blocker(bp, mid_pose, p1, half_width)
			if b1.is_empty() and b2.is_empty():
				_append_hermite_span(p0, mid_pose, half_width, cursor, samples, 0.0)
				_append_hermite_span(mid_pose, p1, half_width, cursor, samples, 0.0)
				return
			var d1 := p0.pos.distance_to(mid_pose.pos)
			var d2 := mid_pose.pos.distance_to(p1.pos)
			if d1 < 1.5 or d2 < 1.5:
				continue
			var total_d := d1 + d2
			if (b1.is_empty() or b2.is_empty()) and total_d < best_half_score:
				best_half_score = total_d
				best_half_clear = mid_pose
			if total_d < best_any_score:
				best_any_score = total_d
				best_any = mid_pose
		# Prefer a candidate where at least one half is already completely clear, keeping shortest detour.
		var chosen_mid: _Pose = best_half_clear if best_half_clear != null else best_any
		if chosen_mid != null and depth < 2:
			_route_pose_to_pose(bp, p0, chosen_mid, half_width, rng, cursor, samples, depth + 1)
			_route_pose_to_pose(bp, chosen_mid, p1, half_width, rng, cursor, samples, depth + 1)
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
	var slope_dy: float = clampf(p1.pos.y - p0.pos.y, -dist * 0.35, dist * 0.35) * 0.45
	var m0 := Vector3(cos(p0.yaw) * t_scale, slope_dy, sin(p0.yaw) * t_scale)
	var m1 := Vector3(cos(p1.yaw) * t_scale, slope_dy, sin(p1.yaw) * t_scale)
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
				var yaw_in := atan2(bypass_pos.z - p0.pos.z, bypass_pos.x - p0.pos.x)
				var yaw_to_end := atan2(p1.pos.z - bypass_pos.z, p1.pos.x - bypass_pos.x)
				candidates.append(_Pose.make(bypass_pos, lerpf_angle(yaw_in, yaw_to_end, 0.5)))

		# Under-obstacle pass whenever obstacle leaves enough vertical clearance underneath
		if obs.get_bottom_y() >= bp.min_track_y + CLEARANCE_HEIGHT_M + 0.6:
			var under_y: float = clampf(
				bp.min_track_y + 0.6,
				bp.min_track_y + 0.2,
				obs.get_bottom_y() - CLEARANCE_HEIGHT_M - 0.35
			)
			var under_pos := _clamp_to_safe_point(bp, Vector3(obs.center.x, under_y, obs.center.z), half_width)
			if bp.is_point_clear(under_pos, half_width, CLEARANCE_HEIGHT_M):
				var u_yaw_in := atan2(under_pos.z - p0.pos.z, under_pos.x - p0.pos.x)
				var u_yaw_out := atan2(p1.pos.z - under_pos.z, p1.pos.x - under_pos.x)
				candidates.append(_Pose.make(under_pos, lerpf_angle(u_yaw_in, u_yaw_out, 0.5)))

		# Elevated bridge over the obstacle if ceiling permits
		var over_y: float = obs.get_top_y() + 2.4
		if over_y <= bp.max_track_y - CLEARANCE_HEIGHT_M - 0.2:
			var over_pos := _clamp_to_safe_point(bp, Vector3(obs.center.x, over_y, obs.center.z), half_width)
			if bp.is_point_clear(over_pos, half_width, CLEARANCE_HEIGHT_M):
				var o_yaw_in := atan2(over_pos.z - p0.pos.z, over_pos.x - p0.pos.x)
				var o_yaw_out := atan2(p1.pos.z - over_pos.z, p1.pos.x - over_pos.x)
				candidates.append(_Pose.make(over_pos, lerpf_angle(o_yaw_in, o_yaw_out, 0.5)))
	else:
		# Bounds hit: pull midpoint cleanly toward room center
		var center := bp.world_bounds.get_center()
		var pulled := hit_pt.lerp(Vector3(center.x, lerpf(p0.pos.y, p1.pos.y, 0.5), center.z), 0.55)
		pulled = _clamp_to_safe_point(bp, pulled, half_width)
		pulled = _nudge_clear_of_obstacles(bp, pulled, half_width)
		if bp.is_point_clear(pulled, half_width, CLEARANCE_HEIGHT_M):
			var p_yaw_in := atan2(pulled.z - p0.pos.z, pulled.x - p0.pos.x)
			var yaw_pull := atan2(p1.pos.z - pulled.z, p1.pos.x - pulled.x)
			candidates.append(_Pose.make(pulled, lerpf_angle(p_yaw_in, yaw_pull, 0.5)))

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
	var slope_dy: float = clampf(p1.pos.y - p0.pos.y, -dist * 0.35, dist * 0.35) * 0.45
	var m0 := Vector3(cos(p0.yaw) * t_scale, slope_dy, sin(p0.yaw) * t_scale)
	var m1 := Vector3(cos(p1.yaw) * t_scale, slope_dy, sin(p1.yaw) * t_scale)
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
	var slope_dy: float = clampf(p1.pos.y - p0.pos.y, -dist * 0.35, dist * 0.35) * 0.45
	var m0 := Vector3(cos(p0.yaw) * t_scale, slope_dy, sin(p0.yaw) * t_scale)
	var m1 := Vector3(cos(p1.yaw) * t_scale, slope_dy, sin(p1.yaw) * t_scale)
	var steps: int = maxi(10, int(ceil(dist / SAMPLE_SPACING_M)))

	var raw_pts: Array[Vector3] = []
	raw_pts.resize(steps + 1)
	for i in range(steps + 1):
		var u: float = float(i) / float(steps)
		var pt := _eval_hermite(p0.pos, m0, p1.pos, m1, u)
		if i > 0 and i < steps:
			var orig_pt := pt
			pt = _clamp_to_safe_point(bp, pt, half_width)
			pt = _nudge_clear_of_obstacles(bp, pt, half_width)
			pt = _clamp_to_safe_point(bp, pt, half_width)
			# Prevent adjacent samples from snapping to opposite sides of wide furniture.
			var prev_pt := raw_pts[i - 1]
			var step_vec := pt - prev_pt
			var max_step: float = maxf(1.8, SAMPLE_SPACING_M * 2.8)
			if step_vec.length() > max_step:
				var kept := prev_pt + step_vec.normalized() * max_step
				if bp.is_point_clear(kept, half_width, CLEARANCE_HEIGHT_M):
					pt = kept
				else:
					pt = _clamp_to_safe_point(bp, prev_pt.lerp(orig_pt, 0.25), half_width)
		raw_pts[i] = pt

	# Smooth interior points to suppress zigzags while staying clear of obstacles.
	for _pass in range(4):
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
		var delta := next_p - prev_p
		var fallback_tan := Vector3(cos(p1.yaw), 0.0, sin(p1.yaw))
		if i > 0 and not samples.is_empty():
			fallback_tan = samples[samples.size() - 1].tangent
		var tangent := Vec3Math.safe_normalize(delta, fallback_tan)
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
	samples: Array[SimTypes.TrackSampleData],
	preserve_pitch: bool = false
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
		var push_tan := last.tangent if preserve_pitch else target_tangent
		var push_norm := last.normal if preserve_pitch else Vector3.UP
		TrackGeometry._push_sample(
			cursor, samples, half_width, finale_pose.pos, push_tan, push_norm,
			0.0, false, false, 0.0
		)
		last = samples[samples.size() - 1]
	last.pos = finale_pose.pos
	if not preserve_pitch:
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
	var max_safe_y: float = minf(bp.world_bounds.position.y + bp.world_bounds.size.y - CLEARANCE_HEIGHT_M - 0.1, bp.max_track_y - 0.1)
	for _iter in range(6):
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

		# Prefer a fully clear candidate before falling back to bounds-only nudges.
		var alt_candidates: Array[Vector3] = [
			Vector3(obs.center.x + push_dir.x * target_r, out.y, obs.center.z + push_dir.y * target_r),
			Vector3(obs.center.x - push_dir.x * target_r, out.y, obs.center.z - push_dir.y * target_r),
			Vector3(obs.center.x - push_dir.y * target_r, out.y, obs.center.z + push_dir.x * target_r),
			Vector3(obs.center.x + push_dir.y * target_r, out.y, obs.center.z - push_dir.x * target_r),
		]
		if obs.get_bottom_y() >= bp.min_track_y + CLEARANCE_HEIGHT_M + 0.6:
			var under_y: float = clampf(
				bp.min_track_y + 0.6,
				bp.min_track_y + 0.2,
				obs.get_bottom_y() - CLEARANCE_HEIGHT_M - 0.35
			)
			alt_candidates.append(Vector3(out.x, under_y, out.z))
		var over_y: float = obs.get_top_y() + CLEARANCE_HEIGHT_M + 0.5
		if over_y <= max_safe_y:
			alt_candidates.append(Vector3(out.x, over_y, out.z))

		var found_clear := false
		for cand in alt_candidates:
			var clamped := _clamp_to_safe_point(bp, cand, half_width)
			if bp.is_point_clear(clamped, half_width, CLEARANCE_HEIGHT_M):
				out = clamped
				found_clear = true
				break
		if found_clear:
			break

		var pushed := alt_candidates[0]
		var opp := alt_candidates[1]
		if bp.is_point_inside_bounds(pushed, half_width + 1.0, CLEARANCE_HEIGHT_M):
			out = pushed
		elif bp.is_point_inside_bounds(opp, half_width + 1.0, CLEARANCE_HEIGHT_M):
			out = opp
		elif obs.get_bottom_y() >= bp.min_track_y + CLEARANCE_HEIGHT_M + 0.6:
			var under_fb: float = clampf(
				bp.min_track_y + 0.6,
				bp.min_track_y + 0.2,
				obs.get_bottom_y() - CLEARANCE_HEIGHT_M - 0.35
			)
			out = _clamp_to_safe_point(bp, Vector3(out.x, under_fb, out.z), half_width)
		else:
			out.y = minf(max_safe_y, over_y)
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
	return clampf(dist * 0.42, 0.25, 26.0)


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
