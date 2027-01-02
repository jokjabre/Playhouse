class_name LabTrackBuilder extends RefCounted
## Pure RefCounted builder for premade and seeded Scenario Lab tracks.
## Wraps TrackGeometry.SegmentDef and TrackGenerator so each fixture can
## declare straight, hills, loops, twisty/chicane, or seeded courses cleanly.

const TRACK_OPTIONS: Array[String] = ["straight", "hills", "loops", "twisty", "seeded"]


static func build(
	kind: String,
	length_m: float = 560.0,
	width_m: float = 7.8,
	seed_val: int = 42,
	closed_loop: bool = false,
	car_width_m: float = TrackGeometry.BASE_CAR_WIDTH_M,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null
) -> SimTypes.TrackCourseData:
	var clean_kind := kind.strip_edges().to_lower()
	var target_len: float = clampf(length_m, 180.0, 1400.0)
	var clean_width: float = TrackGeometry.clamp_track_width(width_m)

	if clean_kind == "seeded":
		return _build_seeded(target_len, clean_width, seed_val, closed_loop, car_width_m, blueprint)

	var cfg := TrackGeometry.CourseBuildConfig.new()
	cfg.id = "lab-%s" % clean_kind
	cfg.name = "Lab %s" % clean_kind.capitalize()
	cfg.subtitle = "Scenario Lab fixture track"
	cfg.width_meters = clean_width
	cfg.car_width_meters = car_width_m
	cfg.rail_height_meters = 0.42
	cfg.seed = seed_val
	cfg.is_procedural = false
	cfg.start_gate_s = 12.0
	cfg.finale_lip_y = 6.0

	match clean_kind:
		"straight":
			_append_straight_track(cfg, target_len)
		"hills":
			_append_hills_track(cfg, target_len)
		"loops":
			_append_loops_track(cfg, target_len)
		"twisty":
			_append_twisty_track(cfg, target_len)
		_:
			_append_straight_track(cfg, target_len)

	var course := TrackGeometry.build_course_from_segments(cfg)
	course.is_closed_loop = closed_loop
	return course


static func _build_seeded(
	target_len: float,
	clean_width: float,
	seed_val: int,
	closed_loop: bool,
	car_width_m: float,
	blueprint: LocationBlueprint.LocationSpatialBlueprint = null
) -> SimTypes.TrackCourseData:
	var custom := TrackPresets.get_fallback_custom_track()
	custom.length_meters = int(target_len)
	custom.width_meters = clean_width
	custom.narrowings = 2
	custom.hazards = 0
	var eff_bp := blueprint if blueprint != null else OverSeaBlueprint.create()
	var course := TrackGenerator.generate_course("mixed", custom, clean_width, seed_val, 1, "", "", "", "", eff_bp, "sprint")
	if course != null:
		course.car_width_meters = TrackGeometry.clamp_car_width(car_width_m)
		course.is_closed_loop = closed_loop
	return course


static func _append_straight_track(cfg: TrackGeometry.CourseBuildConfig, target_len: float) -> void:
	cfg.max_bank_deg = 25.0
	var remaining: float = target_len
	while remaining > 0.0:
		var chunk: float = minf(remaining, 80.0)
		cfg.segments.append(TrackGeometry.SegmentDef.make_straight(chunk, 0.0))
		remaining -= chunk


static func _append_hills_track(cfg: TrackGeometry.CourseBuildConfig, target_len: float) -> void:
	cfg.max_bank_deg = 35.0
	cfg.segments.append(TrackGeometry.SegmentDef.make_straight(48.0, 0.0))
	var placed: float = 48.0
	var idx: int = 0
	while placed < target_len - 40.0:
		if idx % 2 == 0:
			# Rolling camelback wave
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(28.0, 5.8))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(18.0, 0.0))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(32.0, -7.2))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(24.0, 0.0))
			placed += 102.0
		else:
			# Fast downhill chute into crest & shallow climb
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(24.0, -5.0))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(22.0, 3.6))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(22.0, -3.2))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(26.0, 4.4))
			placed += 94.0
		idx += 1
	var tail: float = maxf(36.0, target_len - placed)
	cfg.segments.append(TrackGeometry.SegmentDef.make_straight(tail, 0.0))


static func _append_loops_track(cfg: TrackGeometry.CourseBuildConfig, target_len: float) -> void:
	cfg.max_bank_deg = 45.0
	cfg.segments.append(TrackGeometry.SegmentDef.make_straight(52.0, 0.0))
	cfg.segments.append(TrackGeometry.SegmentDef.make_straight(20.0, -1.6, 28.0))
	cfg.segments.append(TrackGeometry.SegmentDef.make_loop(9.2, 3.8))
	cfg.segments.append(TrackGeometry.SegmentDef.make_straight(70.0, -1.0))
	var placed: float = 200.0
	if target_len >= 380.0:
		cfg.segments.append(TrackGeometry.SegmentDef.make_straight(18.0, -1.2, 28.0))
		cfg.segments.append(TrackGeometry.SegmentDef.make_loop(10.0, -3.8))
		cfg.segments.append(TrackGeometry.SegmentDef.make_straight(68.0, 0.0))
		placed += 148.0
	if placed < target_len:
		cfg.segments.append(TrackGeometry.SegmentDef.make_straight(maxf(40.0, target_len - placed), 0.0))


static func _append_twisty_track(cfg: TrackGeometry.CourseBuildConfig, target_len: float) -> void:
	cfg.max_bank_deg = 52.0
	cfg.segments.append(TrackGeometry.SegmentDef.make_straight(44.0, 0.0))
	var placed: float = 44.0
	var dir_sign: float = 1.0
	var idx: int = 0
	while placed < target_len - 48.0:
		if idx % 3 == 0:
			# Fast S-chicane
			cfg.segments.append(TrackGeometry.SegmentDef.make_turn(18.0, 42.0 * dir_sign, -0.4, 24.0))
			cfg.segments.append(TrackGeometry.SegmentDef.make_turn(18.0, -42.0 * dir_sign, -0.4, 24.0))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(26.0, 0.0))
			placed += 52.0
		elif idx % 3 == 1:
			# Long sweeping banked corner
			cfg.segments.append(TrackGeometry.SegmentDef.make_turn(28.0, 75.0 * dir_sign, -1.2, 32.0))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(36.0, 0.0))
			placed += 72.0
			dir_sign = -dir_sign
		else:
			# Tighter hairpin-style bend + recovery straight
			cfg.segments.append(TrackGeometry.SegmentDef.make_turn(15.5, 62.0 * dir_sign, -0.8, 34.0))
			cfg.segments.append(TrackGeometry.SegmentDef.make_straight(30.0, 0.0))
			placed += 47.0
			dir_sign = -dir_sign
		idx += 1
	cfg.segments.append(TrackGeometry.SegmentDef.make_straight(maxf(38.0, target_len - placed), 0.0))
