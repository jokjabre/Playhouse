class_name EndlessStream extends RefCounted

const STREAM_LOOKAHEAD_M: float = 195.0
const MAX_CHUNKS_PER_STEP: int = 8
const MIN_CHUNKS_TO_KEEP: int = 3
const DEFAULT_PRUNE_TRAIL_M: float = 260.0

const STREAM_FEATURES: PackedStringArray = [
	"steep-plunge",
	"long-straight",
	"camelback-hills",
	"show-jump-series",
	"jump-combo",
	"sweeping-turn",
	"s-chicane",
	"loop-combo",
	"fast-straight",
]


class _StreamGenContext extends RefCounted:
	var segments: Array[TrackGeometry.SegmentDef] = []
	var est_len: float = 0.0
	var sim_y: float = 26.0
	var yaw_deg: float = 0.0
	var style: String = "mixed"
	var elevation_profile: String = "rolling"
	var last_feature: String = ""
	var custom_track: SceneTypes.CustomTrackData = null
	var rng: DeterministicRng = null
	var supports_loops: bool = true
	var supports_gaps: bool = true
	var max_bank_deg: float = 65.0
	var weights: PackedFloat64Array = PackedFloat64Array()

	func _init() -> void:
		weights.resize(9)

	func _shape_dy(raw_dy: float) -> float:
		if elevation_profile == "flat":
			var clamped_flat: float = clampf(raw_dy * 0.14, -1.0, 1.0)
			if sim_y < 22.0 and clamped_flat < 0.0:
				return 0.7
			if sim_y > 30.0 and clamped_flat > 0.0:
				return -0.7
			return clamped_flat
		if elevation_profile == "rolling":
			var wave: float = raw_dy * 0.52
			if sim_y < 18.0:
				return absf(wave) * 0.7 + 1.2
			if sim_y > 38.0:
				return -absf(wave) * 0.7 - 1.2
			return clampf(wave, -5.0, 5.0)
		return raw_dy

	func push_seg(seg: TrackGeometry.SegmentDef) -> void:
		if seg.kind == "straight":
			seg.delta_y = _shape_dy(seg.delta_y)
			est_len += sqrt(seg.length * seg.length + seg.delta_y * seg.delta_y)
			sim_y += seg.delta_y
		elif seg.kind == "turn":
			seg.delta_y = _shape_dy(seg.delta_y)
			var arc: float = (seg.radius * absf(seg.angle_deg) * PI) / 180.0
			est_len += sqrt(arc * arc + seg.delta_y * seg.delta_y)
			sim_y += seg.delta_y
			yaw_deg += seg.angle_deg
		elif seg.kind == "loop":
			est_len += TAU * seg.radius
		elif seg.kind == "jump":
			est_len += seg.ramp_length + seg.gap_length + seg.landing_length
			sim_y += seg.ramp_rise - seg.landing_drop
		segments.append(seg)


class _StreamDispatcher extends RefCounted:
	var style_handlers: Dictionary = {}
	var feature_handlers: Dictionary = {}

	func _init() -> void:
		style_handlers = {
			"custom": Callable(self, "_weights_custom"),
			"hill-jumps": Callable(self, "_weights_hill_jumps"),
			"stunts": Callable(self, "_weights_stunts"),
			"flow": Callable(self, "_weights_flow"),
			"twisty": Callable(self, "_weights_twisty"),
			"highway": Callable(self, "_weights_highway"),
			"slide-run": Callable(self, "_weights_slide_run"),
		}
		feature_handlers = {
			"steep-plunge": Callable(self, "_feat_steep_plunge"),
			"long-straight": Callable(self, "_feat_long_straight"),
			"camelback-hills": Callable(self, "_feat_camelback_hills"),
			"show-jump-series": Callable(self, "_feat_show_jump_series"),
			"jump-combo": Callable(self, "_feat_jump_combo"),
			"sweeping-turn": Callable(self, "_feat_sweeping_turn"),
			"s-chicane": Callable(self, "_feat_s_chicane"),
			"loop-combo": Callable(self, "_feat_loop_combo"),
			"fast-straight": Callable(self, "_feat_fast_straight"),
		}

	func compute_weights(ctx: _StreamGenContext) -> void:
		# Order matches STREAM_FEATURES:
		# 0: steep-plunge, 1: long-straight, 2: camelback-hills, 3: show-jump-series,
		# 4: jump-combo, 5: sweeping-turn, 6: s-chicane, 7: loop-combo, 8: fast-straight
		ctx.weights[0] = 1.3 if ctx.sim_y > 24.0 else 0.45
		ctx.weights[1] = 1.25
		ctx.weights[2] = 1.45
		ctx.weights[3] = 0.0
		ctx.weights[4] = 1.7
		ctx.weights[5] = 1.5
		ctx.weights[6] = 1.1
		ctx.weights[7] = 0.85
		ctx.weights[8] = 0.95

		if style_handlers.has(ctx.style):
			var fn: Callable = style_handlers[ctx.style]
			fn.call(ctx)

		if not ctx.supports_gaps:
			ctx.weights[3] = 0.0
			ctx.weights[4] = 0.0
		if not ctx.supports_loops:
			ctx.weights[7] = 0.0

		if ctx.last_feature == "loop-combo":
			ctx.weights[7] *= 0.2
		if ctx.last_feature == "fast-straight":
			ctx.weights[8] *= 0.15
		if ctx.last_feature == "sweeping-turn":
			ctx.weights[5] *= 0.55

	func _weights_custom(ctx: _StreamGenContext) -> void:
		var cfg: SceneTypes.CustomTrackData = ctx.custom_track if ctx.custom_track != null else TrackPresets.get_fallback_custom_track()
		ctx.weights[0] = float(cfg.slopes) if ctx.sim_y > 22.0 else float(cfg.slopes) * 0.45
		ctx.weights[1] = float(cfg.straights)
		ctx.weights[2] = float(cfg.hills)
		ctx.weights[3] = float(cfg.jumps) * 0.35
		ctx.weights[4] = float(cfg.jumps) * 0.65
		ctx.weights[5] = float(cfg.turns) * 0.72 + float(cfg.helixes) * 0.4
		ctx.weights[6] = float(cfg.turns) * 0.48
		ctx.weights[7] = float(cfg.loops) * 0.85
		ctx.weights[8] = float(cfg.straights) * 0.55

		var total: float = 0.0
		for i in range(9):
			total += ctx.weights[i]
		if total <= 0.0:
			ctx.weights[1] = 1.0

	func _weights_hill_jumps(ctx: _StreamGenContext) -> void:
		ctx.weights[0] = 1.0 if ctx.sim_y > 28.0 else 0.3
		ctx.weights[1] = 0.45
		ctx.weights[2] = 2.2
		ctx.weights[3] = 2.8
		ctx.weights[4] = 2.1
		ctx.weights[5] = 0.9
		ctx.weights[6] = 0.35
		ctx.weights[7] = 0.0
		ctx.weights[8] = 0.45

	func _weights_stunts(ctx: _StreamGenContext) -> void:
		ctx.weights[4] = 2.1
		ctx.weights[7] = 2.2
		ctx.weights[8] = 1.5

	func _weights_flow(ctx: _StreamGenContext) -> void:
		ctx.weights[0] = 0.7
		ctx.weights[1] = 2.2
		ctx.weights[2] = 1.2
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 2.3
		ctx.weights[6] = 1.7
		ctx.weights[7] = 0.0
		ctx.weights[8] = 0.8

	func _weights_twisty(ctx: _StreamGenContext) -> void:
		ctx.weights[0] = 0.35
		ctx.weights[1] = 0.3
		ctx.weights[2] = 0.6
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 3.2
		ctx.weights[6] = 3.0
		ctx.weights[7] = 0.0
		ctx.weights[8] = 0.35

	func _weights_highway(ctx: _StreamGenContext) -> void:
		ctx.weights[0] = 0.75
		ctx.weights[1] = 3.6
		ctx.weights[2] = 0.7
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 1.4
		ctx.weights[6] = 0.0
		ctx.weights[7] = 0.0
		ctx.weights[8] = 2.8

	func _weights_slide_run(ctx: _StreamGenContext) -> void:
		ctx.weights[0] = 3.0 if ctx.sim_y > 22.0 else 1.2
		ctx.weights[1] = 2.6
		ctx.weights[2] = 0.65
		ctx.weights[3] = 0.0
		ctx.weights[4] = 0.0
		ctx.weights[5] = 0.85
		ctx.weights[6] = 0.0
		ctx.weights[7] = 0.0
		ctx.weights[8] = 2.4

	func append_feature(feature_id: String, ctx: _StreamGenContext) -> void:
		var fn: Callable = feature_handlers.get(feature_id, feature_handlers["fast-straight"])
		fn.call(ctx)

	func _feat_steep_plunge(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(
			18.0 + r.next_float() * 12.0,
			-(6.5 + r.next_float() * 4.5)
		))

	func _feat_long_straight(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		var len_m: float = (28.0 + r.next_float() * 18.0) if ctx.style == "highway" else (18.0 + r.next_float() * 14.0)
		var dy: float = 1.5 if ctx.sim_y < 20.0 else -(2.2 + r.next_float() * 2.5)
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(len_m, dy))

	func _feat_camelback_hills(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		var hills: int = 2 + int(floor(r.next_float() * 2.0))
		for _h in range(hills):
			if ctx.style == "hill-jumps":
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.5 + r.next_float() * 2.5, 2.2 + r.next_float() * 1.1))
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(14.5 + r.next_float() * 3.5, -(4.8 + r.next_float() * 1.8)))
			else:
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0 + r.next_float() * 4.0, -(3.2 + r.next_float() * 2.0)))
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0 + r.next_float() * 4.0, 2.0 + r.next_float() * 1.6))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0, -3.2))

	func _feat_show_jump_series(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		var jump_streak: int = 2 if r.next_float() < 0.55 else 1
		for _j in range(jump_streak):
			if ctx.sim_y < 18.0:
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0, 0.4, 24.5))
				ctx.push_seg(TrackGeometry.SegmentDef.make_straight(16.0, 7.5))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.5, -0.6, 21.8 + r.next_float() * 2.2))
			ctx.push_seg(TrackGeometry.SegmentDef.make_jump(
				5.5 + r.next_float() * 1.0,
				0.95 + r.next_float() * 0.45,
				6.8 + r.next_float() * 2.0,
				14.2 + r.next_float() * 2.2,
				4.6 + r.next_float() * 1.4
			))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0 + r.next_float() * 3.5, -2.0))

	func _feat_jump_combo(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		var jump_streak: int = 1 if r.next_float() < 0.65 else 2
		for _j in range(jump_streak):
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(7.5, -0.4, 21.0 + r.next_float() * 3.8))
			ctx.push_seg(TrackGeometry.SegmentDef.make_jump(
				4.8 + r.next_float() * 1.4,
				0.72 + r.next_float() * 0.65,
				5.5 + r.next_float() * 3.8,
				9.0 + r.next_float() * 2.5,
				2.6 + r.next_float() * 2.2
			))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0 + r.next_float() * 5.0, -1.8))

	func _feat_sweeping_turn(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
		if ctx.yaw_deg > 28.0:
			turn_dir = -1.0
		elif ctx.yaw_deg < -28.0:
			turn_dir = 1.0
		if ctx.style == "twisty":
			var ang_tw: float = TrackGeometry.clamp_turn_angle_for_heading(
				ctx.yaw_deg, turn_dir, 65.0 + float(round(r.next_float() * 65.0))
			)
			if absf(ang_tw) < 1.0:
				return
			var dy_tw: float = 0.5 if ctx.sim_y < 20.0 else -2.8
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(11.5 + r.next_float() * 5.0, ang_tw, dy_tw, 32.0))
			return
		if ctx.style == "highway" or ctx.style == "slide-run":
			var ang_hw: float = TrackGeometry.clamp_turn_angle_for_heading(
				ctx.yaw_deg, turn_dir, 18.0 + float(round(r.next_float() * 20.0))
			)
			if absf(ang_hw) < 1.0:
				return
			var dy_hw: float = 0.5 if ctx.sim_y < 20.0 else -2.2
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(34.0 + r.next_float() * 20.0, ang_hw, dy_hw, 14.0))
			return
		var angle: float = TrackGeometry.clamp_turn_angle_for_heading(
			ctx.yaw_deg, turn_dir, 35.0 + float(round(r.next_float() * 55.0))
		)
		if absf(angle) < 1.0:
			return
		var radius: float = 19.0 + r.next_float() * 14.0
		var dy: float = 0.5 if ctx.sim_y < 20.0 else -(3.2 + r.next_float() * 3.0)
		var bank_deg: float = 24.0 + float(round(r.next_float() * 14.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_turn(radius, angle, dy, bank_deg))

	func _feat_s_chicane(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		var turn_dir: float = 1.0 if r.next_float() < 0.5 else -1.0
		if ctx.yaw_deg > 28.0:
			turn_dir = -1.0
		elif ctx.yaw_deg < -28.0:
			turn_dir = 1.0
		var bends: int = 3 if ctx.style == "twisty" else 2
		for _b in range(bends):
			var raw_ang: float = (42.0 + float(round(r.next_float() * 30.0))) if ctx.style == "twisty" else (34.0 + float(round(r.next_float() * 28.0)))
			var ang: float = TrackGeometry.clamp_turn_angle_for_heading(ctx.yaw_deg, turn_dir, raw_ang)
			if absf(ang) < 1.0:
				continue
			var rad: float = (12.0 + r.next_float() * 5.0) if ctx.style == "twisty" else (18.0 + r.next_float() * 8.0)
			var bank: float = 32.0 if ctx.style == "twisty" else (24.0 + float(round(r.next_float() * 10.0)))
			ctx.push_seg(TrackGeometry.SegmentDef.make_turn(rad, ang, -(2.4 + r.next_float() * 1.8), bank))
			turn_dir = -1.0 if ang > 0.0 else 1.0

	func _feat_loop_combo(ctx: _StreamGenContext) -> void:
		var r := ctx.rng
		var r_here: float = 4.4 + r.next_float() * 0.6
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(7.5, 0.0, 27.2))
		ctx.push_seg(TrackGeometry.SegmentDef.make_loop(r_here, 3.6))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(12.0, -2.2))

	func _feat_fast_straight(ctx: _StreamGenContext) -> void:
		if ctx.style == "highway":
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(11.0, -0.4))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(22.0, -1.8))
			return
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.0, -0.4))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(14.0, -2.0))


static var _dispatcher: _StreamDispatcher = null


static func _get_dispatcher() -> _StreamDispatcher:
	if _dispatcher == null:
		_dispatcher = _StreamDispatcher.new()
	return _dispatcher


static func create_initial_endless_course(
	p_seed: int = 12345,
	style: String = "mixed",
	width_meters: float = 9.8,
	custom_track: SceneTypes.CustomTrackData = null,
	elevation_profile: String = "rolling",
	track_type_id: String = "toy-plastic",
	rail_height_meters: float = 0.36,
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M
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
	var supports_loops: bool = track_meta.has_trait("supports-loops") if track_meta != null else true
	var supports_gaps: bool = track_meta.has_trait("supports-gaps") if track_meta != null else true
	var supports_hazards: bool = track_meta.has_trait("supports-hazards") if track_meta != null else true

	var launch_pad_length: float = 28.5 if width_m <= 1.8 else (15.8 if width_m <= 3.5 else 13.0)
	var start_gate_s: float = TrackGeometry.default_start_gate_s_for_width(width_m)
	var rng := DeterministicRng.new(p_seed)

	var effective_style: String = TrackPresets.normalize_style_id(style)
	var effective_elev: String = TrackPresets.normalize_elevation_profile(elevation_profile)

	var course := TrackGeometry.CourseData.new()
	var cursor := TrackGeometry.BuilderCursor.new()
	cursor.pos = Vector3(0.0, 26.0, 0.0)
	cursor.yaw = 0.0
	cursor.s = 0.0
	cursor.segment_index = 0

	var pad_dy: float = -0.6 if effective_elev == "flat" else (-2.3 if width_m <= 1.8 else (-1.25 if width_m <= 3.5 else -1.0))
	var opening_drop: float = -0.8 if effective_elev == "flat" else (-3.5 if effective_elev == "rolling" else -6.5)
	var opening_segs: Array[TrackGeometry.SegmentDef] = [
		TrackGeometry.SegmentDef.make_straight(launch_pad_length, pad_dy),
		TrackGeometry.SegmentDef.make_straight(18.0, opening_drop),
		TrackGeometry.SegmentDef.make_straight(10.0, -0.5 if effective_elev == "flat" else -1.5),
	]
	var jump_count: int = TrackGeometry.append_segments_to_arrays(
		cursor, opening_segs, course.samples, course.loops, half_width, max_bank_deg
	)
	TrackGeometry.recompute_curvatures(course.samples, 0)

	var initial_chunk := SimTypes.TrackChunkSliceData.new()
	initial_chunk.id = 0
	initial_chunk.s_start = 0.0
	initial_chunk.s_end = cursor.s
	initial_chunk.sample_start_index = 0
	initial_chunk.sample_end_index = course.samples.size() - 1
	initial_chunk.loop_start_index = 0
	initial_chunk.loop_end_index = course.loops.size()

	var splash := SimTypes.OceanSplashZoneData.new()
	splash.center = Vector3(0.0, -100.0, 0.0)
	splash.radius = 1.0
	splash.water_level = -100.0
	splash.entry_forward = Vector3(1.0, 0.0, 0.0)

	var sc := TrackGeometry.StreamCursorData.new()
	sc.pos = cursor.pos
	sc.yaw = cursor.yaw
	sc.s = cursor.s
	sc.segment_index = cursor.segment_index
	sc.rng_state = rng.get_state()
	sc.chunk_id = 1
	sc.style = effective_style
	sc.elevation_profile = effective_elev
	sc.last_feature = ""
	sc.track_type_id = eff_track_type_id
	sc.rail_height_meters = eff_rail_h
	sc.ceiling_height_meters = eff_ceiling_h
	sc.car_width_meters = car_w_m
	sc.supports_loops = supports_loops
	sc.supports_gaps = supports_gaps
	sc.supports_hazards = supports_hazards
	sc.supported_hazards = track_meta.supported_hazards.duplicate() if track_meta != null else PackedStringArray()
	sc.max_bank_deg = max_bank_deg
	if custom_track != null:
		var ct := SceneTypes.CustomTrackData.new()
		ct.from_dict(custom_track.to_dict())
		sc.custom_track = ct

	course.id = "endless-%s-%d-%.1fm" % [effective_style, p_seed, width_m]
	course.name = "Endless Sky Coaster"
	course.subtitle = "Infinite %s stream · %s elevation" % [effective_style, effective_elev]
	course.difficulty = "Intermediate"
	course.par_time_sec = 0.0
	course.total_length = cursor.s
	course.track_type_id = eff_track_type_id
	course.track_width_meters = width_m
	course.track_half_width = half_width
	course.rail_height_meters = eff_rail_h
	course.ceiling_height_meters = eff_ceiling_h
	course.car_width_meters = car_w_m
	course.start_gate_s = start_gate_s
	course.checkpoints.clear()
	course.start_elevation = 26.0
	course.loop_count = course.loops.size()
	course.jump_count = jump_count
	course.splash_zone = splash
	course.topology = "endless"
	course.stream_cursor = sc
	course.chunks.append(initial_chunk)
	course.seed = p_seed
	course.is_procedural = true

	append_endless_chunk(course)
	append_endless_chunk(course)
	append_endless_chunk(course)
	return course


static func append_endless_chunk(course: SimTypes.TrackCourseData) -> SimTypes.TrackChunkSliceData:
	if course == null or not course.is_endless() or not (course is TrackGeometry.CourseData):
		return null
	var cd := course as TrackGeometry.CourseData
	if cd.stream_cursor == null:
		return null

	var sc := cd.stream_cursor
	var rng := DeterministicRng.new()
	rng.set_state(sc.rng_state)
	var effective_style: String = TrackPresets.normalize_style_id(sc.style)
	var effective_elev: String = TrackPresets.normalize_elevation_profile(sc.elevation_profile)

	var sample_start_index: int = maxi(0, cd.samples.size() - 1)
	var s_start: float = cd.samples[sample_start_index].s if not cd.samples.is_empty() else sc.s
	var loop_start_index: int = cd.loops.size()

	var ctx := _StreamGenContext.new()
	ctx.sim_y = sc.pos.y
	ctx.yaw_deg = wrapf(rad_to_deg(sc.yaw), -180.0, 180.0)
	ctx.style = effective_style
	ctx.elevation_profile = effective_elev
	ctx.last_feature = sc.last_feature
	ctx.custom_track = sc.custom_track
	ctx.rng = rng
	ctx.supports_loops = sc.supports_loops
	ctx.supports_gaps = sc.supports_gaps
	ctx.max_bank_deg = sc.max_bank_deg

	if ctx.sim_y < 16.0:
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0, 0.4, 24.5))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(22.0, 11.5 + rng.next_float() * 5.0))
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(10.0, -1.5))
	elif ctx.sim_y > 46.0:
		ctx.push_seg(TrackGeometry.SegmentDef.make_straight(20.0, -(10.0 + rng.next_float() * 4.5)))

	var target_chunk_len: float = 145.0 + rng.next_float() * 45.0
	var dispatcher := _get_dispatcher()
	var guard: int = 0

	while ctx.est_len < target_chunk_len and guard < 8:
		guard += 1
		if ctx.sim_y < 13.0:
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(8.5, 0.4, 24.5))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(20.0, 11.0 + rng.next_float() * 4.5))
			ctx.push_seg(TrackGeometry.SegmentDef.make_straight(9.0, -1.0))
			ctx.last_feature = "fast-straight"
			continue

		dispatcher.compute_weights(ctx)
		var chosen: String = TrackPresets.pick_weighted_arrays(STREAM_FEATURES, ctx.weights, rng)
		dispatcher.append_feature(chosen, ctx)
		ctx.last_feature = chosen

	var cursor := TrackGeometry.BuilderCursor.new()
	cursor.pos = sc.pos
	cursor.yaw = sc.yaw
	cursor.s = sc.s
	cursor.segment_index = sc.segment_index

	var jumps_added: int = TrackGeometry.append_segments_to_arrays(
		cursor, ctx.segments, cd.samples, cd.loops, cd.track_half_width, sc.max_bank_deg
	)
	TrackGeometry.recompute_curvatures(cd.samples, maxi(0, sample_start_index - 2))
	if sc.supports_hazards:
		var chunk_narrowings: int = sc.custom_track.narrowings if sc.custom_track != null else 4
		var chunk_seed: int = (cd.seed + sc.chunk_id * 1973) & 0xFFFFFFFF
		var chunk_start_protect: float = maxf(s_start + 6.0, 28.0 if sc.chunk_id == 0 else s_start + 6.0)
		TrackNarrowing.apply_narrowings(
			cd.samples,
			sample_start_index,
			cd.track_half_width,
			chunk_narrowings,
			chunk_seed,
			false,
			chunk_start_protect,
			cursor.s - 6.0,
			-1.0,
			0.0,
			cd.car_width_meters
		)
		var chunk_hazards: int = sc.custom_track.hazards if sc.custom_track != null else 4
		var chunk_disabled: PackedStringArray = sc.custom_track.disabled_hazards if sc.custom_track != null else PackedStringArray()
		var allowed_hazards := TrackHazards.filter_allowed_hazards(sc.supported_hazards, chunk_disabled)
		var chunk_hazard_start_protect: float = maxf(s_start + 6.0, 68.0 if sc.chunk_id == 0 else s_start + 6.0)
		if sc.supported_hazards.is_empty() or not allowed_hazards.is_empty():
			TrackHazards.apply_hazards(
				cd,
				sample_start_index,
				chunk_hazards,
				chunk_seed,
				false,
				chunk_hazard_start_protect,
				cursor.s - 6.0,
				-1.0,
				0.0,
				allowed_hazards
			)

	sc.pos = cursor.pos
	sc.yaw = cursor.yaw
	sc.s = cursor.s
	sc.segment_index = cursor.segment_index
	sc.rng_state = rng.get_state()
	sc.last_feature = ctx.last_feature

	var chunk := SimTypes.TrackChunkSliceData.new()
	chunk.id = sc.chunk_id
	sc.chunk_id += 1
	chunk.s_start = s_start
	chunk.s_end = cursor.s
	chunk.sample_start_index = sample_start_index
	chunk.sample_end_index = cd.samples.size() - 1
	chunk.loop_start_index = loop_start_index
	chunk.loop_end_index = cd.loops.size()

	cd.chunks.append(chunk)
	cd.total_length = cursor.s
	cd.loop_count += cd.loops.size() - loop_start_index
	cd.jump_count += jumps_added
	return chunk


static func advance_endless_course(
	course: SimTypes.TrackCourseData,
	lead_s: float,
	min_keep_s: float = -1.0
) -> Array[SimTypes.TrackChunkSliceData]:
	var emitted: Array[SimTypes.TrackChunkSliceData] = []
	if course == null or not course.is_endless() or not (course is TrackGeometry.CourseData):
		return emitted

	var guard_chunk: int = 0
	while lead_s > course.total_length - STREAM_LOOKAHEAD_M and guard_chunk < MAX_CHUNKS_PER_STEP:
		guard_chunk += 1
		var next_chunk := append_endless_chunk(course)
		if next_chunk == null:
			break
		emitted.append(next_chunk)

	var prune_before_s: float = min_keep_s if min_keep_s >= 0.0 else (lead_s - DEFAULT_PRUNE_TRAIL_M)
	prune_behind(course, prune_before_s)
	return emitted


static func prune_behind(course: SimTypes.TrackCourseData, min_s: float) -> PackedInt32Array:
	var pruned_ids := PackedInt32Array()
	if course == null or not (course is TrackGeometry.CourseData):
		return pruned_ids
	var cd := course as TrackGeometry.CourseData
	if cd.stream_cursor != null:
		cd.stream_cursor.last_pruned_chunk_ids = pruned_ids

	var total_chunks: int = cd.chunks.size()
	var drop_chunks: int = 0
	while total_chunks - drop_chunks > MIN_CHUNKS_TO_KEEP and cd.chunks[drop_chunks].s_end < min_s:
		pruned_ids.append(cd.chunks[drop_chunks].id)
		drop_chunks += 1

	if drop_chunks <= 0:
		return pruned_ids

	var first_kept := cd.chunks[drop_chunks]
	var drop_samples: int = maxi(0, first_kept.sample_start_index)
	var drop_loops: int = maxi(0, first_kept.loop_start_index)

	var kept_chunks: int = total_chunks - drop_chunks
	for i in range(kept_chunks):
		cd.chunks[i] = cd.chunks[i + drop_chunks]
	cd.chunks.resize(kept_chunks)

	if drop_samples > 0 and drop_samples < cd.samples.size():
		var kept_samples: int = cd.samples.size() - drop_samples
		for i in range(kept_samples):
			cd.samples[i] = cd.samples[i + drop_samples]
		cd.samples.resize(kept_samples)

	if drop_loops > 0 and drop_loops <= cd.loops.size():
		var kept_loops: int = cd.loops.size() - drop_loops
		for i in range(kept_loops):
			cd.loops[i] = cd.loops[i + drop_loops]
		cd.loops.resize(kept_loops)

	for chunk in cd.chunks:
		chunk.sample_start_index -= drop_samples
		chunk.sample_end_index -= drop_samples
		chunk.loop_start_index -= drop_loops
		chunk.loop_end_index -= drop_loops

	TrackHazards.prune_before(cd.hazards, first_kept.s_start - 1.0)

	if cd.stream_cursor != null:
		cd.stream_cursor.last_pruned_chunk_ids = pruned_ids

	return pruned_ids


static func get_chunks(course: SimTypes.TrackCourseData) -> Array[SimTypes.TrackChunkSliceData]:
	return TrackGeometry.get_chunks(course)


static func get_last_pruned_chunk_ids(course: SimTypes.TrackCourseData) -> PackedInt32Array:
	if course is TrackGeometry.CourseData:
		var cd := course as TrackGeometry.CourseData
		if cd.stream_cursor != null:
			return cd.stream_cursor.last_pruned_chunk_ids
	return PackedInt32Array()
