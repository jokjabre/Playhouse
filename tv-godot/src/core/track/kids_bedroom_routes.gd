class_name KidsBedroomRoutes extends RefCounted
## Clean, deterministic Catmull-Rom spline route library for the enclosed "kids-bedroom" stage.
## Respects elevation_profile ("flat", "rolling", "downhill"), style_id ("mixed", "flow",
## "twisty", "hill-jumps", "stunts", "highway"), finale pad, length budget, and seed across
## distinct room archetypes — always uniform arc-length resampled (0.65m) with zero kinks.

const SAMPLE_SPACING_M: float = 0.65


## Returns true when the given blueprint should use KidsBedroomRoutes instead of generic detours.
static func handles_blueprint(bp: LocationBlueprint.LocationSpatialBlueprint) -> bool:
	return bp != null and bp.location_id == KidsBedroomBlueprint.LOCATION_ID


## Populates course.samples (and returns start_gate_s) for a smooth enclosed kids-bedroom sprint.
## Uses exact endcap approach/dock segments supplied by TrackRouter so finale docking stays 1:1.
static func build_sprint_samples(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	finale_pad: LocationBlueprint.FinalePadSlot,
	approach_pos: Vector3,
	approach_yaw: float,
	half_width: float,
	elevation_profile: String,
	min_length: float,
	max_length: float,
	rng: DeterministicRng,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData],
	style_id: String = "mixed"
) -> float:
	var elev: String = elevation_profile.strip_edges().to_lower()
	if elev.is_empty() or elev == "any":
		elev = "downhill"
	var style: String = style_id.strip_edges().to_lower()
	if style.is_empty():
		style = "mixed"

	var target_len: float = _pick_target_length(min_length, max_length, rng)
	var is_marathon: bool = (min_length >= 600.0)
	var is_long: bool = (not is_marathon and min_length >= 420.0)
	var is_short: bool = (max_length > 0.0 and max_length <= 250.0)
	var is_shelf: bool = (finale_pad != null and finale_pad.id == KidsBedroomBlueprint.PAD_NATIVE_SHELF_ID)

	# Deterministic archetype index so shuffling seeds yields unmistakably different layouts.
	var archetype: int = int(floor(rng.next_float() * 3.0)) % 3
	var jz: float = (rng.next_float() - 0.5) * 0.8

	var app_fwd := Vector3(cos(approach_yaw), 0.0, sin(approach_yaw))
	var raw_pts: Array[Vector3]
	if is_marathon and elev != "flat":
		raw_pts = _build_marathon_waypoints(approach_pos, app_fwd, is_shelf, elev, style)
	elif is_long and elev != "flat":
		raw_pts = _build_long_pursuit_waypoints(approach_pos, app_fwd, is_shelf, elev, style, archetype)
	elif elev == "flat":
		if is_long or is_marathon:
			raw_pts = _build_flat_long_waypoints(approach_pos, app_fwd, is_shelf, style)
		else:
			raw_pts = _build_flat_waypoints(approach_pos, app_fwd, is_shelf, archetype, style, is_short, jz)
	elif elev == "rolling":
		raw_pts = _build_rolling_waypoints(approach_pos, app_fwd, is_shelf, archetype, style, is_short, jz)
	else:
		raw_pts = _build_downhill_waypoints(approach_pos, app_fwd, is_shelf, archetype, style, is_short, jz)

	# Clamp interior heights safely inside room track band (endpoints exact for launch / endcap dock).
	var lo_y: float = bp.min_track_y + 0.6
	var hi_y: float = bp.max_track_y - 2.0
	for i in range(1, raw_pts.size() - 1):
		raw_pts[i].y = clampf(raw_pts[i].y, lo_y, hi_y)

	# Resample using centripetal Catmull-Rom spline with uniform arc-length spacing.
	var dense := _sample_centripetal_catmull_rom(raw_pts, 18)
	var uniform := _resample_uniform_arc_length(dense, SAMPLE_SPACING_M)
	_push_uniform_samples(uniform, half_width, approach_yaw, cursor, samples)

	return 11.2


## True grounded routes (Y = 1.6..1.8m) honoring flat elevation even when shelf-slot is selected
## (only rising smoothly on the final ~22m apron onto the collector shelf).
static func _build_flat_waypoints(
	approach_pos: Vector3,
	app_fwd: Vector3,
	is_shelf: bool,
	archetype: int,
	style: String,
	is_short: bool,
	jz: float
) -> Array[Vector3]:
	var pre_app: Vector3 = approach_pos - app_fwd * 4.5
	var app_y: float = approach_pos.y
	var chicane: float = _style_chicane_offset(style)

	if is_shelf:
		if is_short:
			# Compact grounded dash (~82m) from desk edge across the open rug onto the shelf.
			return [
				Vector3(24.5, 1.6, -24.0),
				Vector3(22.5, 1.6, -15.0),
				Vector3(14.5, 1.6, -10.0),
				Vector3(2.5, 1.6, -8.5 + chicane * 0.3),
				Vector3(-9.5, 1.6, -3.5 - chicane * 0.3),
				Vector3(-13.5, 2.0, 5.5),
				Vector3(-9.5, 2.9, 13.0),
				pre_app,
				approach_pos,
			]
		if archetype == 1:
			# Start under the study desk -> open rug -> north of bed leg -> under-bed -> shelf ramp (~142m).
			return [
				Vector3(24.5, 1.6, -32.0),
				Vector3(24.5, 1.6, -21.0),
				Vector3(21.5, 1.6, -11.5),
				Vector3(11.0, 1.6, -8.5 + chicane * 0.35),
				Vector3(-2.0, 1.6, -12.0 - chicane * 0.35),
				Vector3(-12.5, 1.6, -19.5),
				Vector3(-23.0, 1.6, -20.5),
				Vector3(-29.5, 1.6, -12.0),
				Vector3(-29.5, 1.6, 2.0),
				Vector3(-25.5, 1.6, 12.5),
				Vector3(-16.0, 2.1, 15.0),
				Vector3(-9.0, 2.9, 14.5),
				pre_app,
				approach_pos,
			]
		if archetype == 2:
			# Reverse under-bed tunnel (South -> North) -> window arc -> rug -> shelf ramp.
			return [
				Vector3(-29.5, 1.6, 25.0),
				Vector3(-29.5, 1.6, 10.0),
				Vector3(-29.5, 1.6, -6.0),
				Vector3(-25.5, 1.6, -19.5),
				Vector3(-14.0, 1.6, -24.0),
				Vector3(0.0, 1.6, -20.5 + chicane * 0.4),
				Vector3(8.5, 1.6, -11.5),
				Vector3(5.0, 1.6, -2.5 - chicane * 0.5),
				Vector3(-7.0, 1.6, -1.5 + chicane * 0.4),
				Vector3(-14.0, 2.1, 6.0),
				Vector3(-11.8, 3.6, 13.0),
				pre_app,
				approach_pos,
			]
		# Archetype 0 (and short): N->S under-bed tunnel -> south floor -> gentle shelf ramp.
		return [
			Vector3(4.0, 1.6, -24.0),
			Vector3(-4.0, 1.6, -24.0),
			Vector3(-12.0, 1.6, -24.0),
			Vector3(-20.0, 1.6, -24.0),
			Vector3(-27.5, 1.6, -19.5),
			Vector3(-29.5, 1.6, -9.5),
			Vector3(-27.5, 1.6, 5.5),
			Vector3(-21.5, 2.1, 13.8),
			Vector3(-12.5, 2.8, 15.0),
			Vector3(-6.5, 3.2, 14.2),
			pre_app,
			approach_pos,
		]

	# Floor-pad flat routes (approach heading -X at Z = 27.0).
	if archetype == 1:
		# Start south-west floor heading north -> open center rug -> north-east curve -> floor pad.
		return [
			Vector3(-6.0, 1.6, 26.0),
			Vector3(-10.5, 1.6, 15.0),
			Vector3(-9.5, 1.6, 2.0 + chicane * 0.4),
			Vector3(-5.0, 1.6, -12.0),
			Vector3(6.0, 1.6, -17.0 - chicane * 0.4),
			Vector3(20.0, 1.6, -13.0),
			Vector3(28.0, 1.6, -4.0),
			Vector3(34.0, lerpf(1.6, app_y, 0.35), 8.0),
			Vector3(36.0, lerpf(1.6, app_y, 0.65), 19.5),
			Vector3(33.5, lerpf(1.3, app_y, 0.88), 26.0),
			pre_app,
			approach_pos,
		]
	if archetype == 2 and not is_short:
		# Reverse under-bed tunnel (South -> North) -> sunny window -> under-desk edge -> floor pad.
		return [
			Vector3(-29.5, 1.6, 25.0),
			Vector3(-29.5, 1.6, 9.0),
			Vector3(-29.0, 1.6, -7.0),
			Vector3(-25.0, 1.6, -20.0),
			Vector3(-13.5, 1.6, -24.0),
			Vector3(0.0, 1.6, -21.0),
			Vector3(10.0, 1.6, -12.5 + chicane * 0.5),
			Vector3(22.0, 1.6, -9.0),
			Vector3(30.0, 1.6, -1.0),
			Vector3(35.0, lerpf(1.6, app_y, 0.35), 10.0),
			Vector3(36.0, lerpf(1.6, app_y, 0.65), 20.5),
			Vector3(33.5, lerpf(1.3, app_y, 0.88), 26.0),
			pre_app,
			approach_pos,
		]
	# Archetype 0: N->S under-bed tunnel -> rug sweep -> outer east curve -> floor pad.
	return [
		Vector3(4.0, 1.6, -24.0),
		Vector3(-4.0, 1.6, -24.0),
		Vector3(-12.0, 1.6, -24.0),
		Vector3(-20.0, 1.6, -24.0),
		Vector3(-27.5, 1.6, -19.5),
		Vector3(-29.0, 1.6, -8.5),
		Vector3(-23.5, 1.6, 4.0),
		Vector3(-9.5, 1.6, 4.5 + jz * 0.4 + chicane * 0.6),
		Vector3(4.5, 1.6, -4.0 - chicane * 0.5),
		Vector3(18.5, 1.6, -7.5),
		Vector3(29.5, 1.6, -0.5),
		Vector3(34.5, lerpf(1.6, app_y, 0.35), 10.5),
		Vector3(36.0, lerpf(1.6, app_y, 0.65), 20.5),
		Vector3(33.5, lerpf(1.3, app_y, 0.88), 26.0),
		pre_app,
		approach_pos,
	]


## Undulating mid-room roller courses (distinct from flat and downhill) with smooth hills and dips
## over the open rug/east zones while keeping under-bed segments cleanly below the mattress.
static func _build_rolling_waypoints(
	approach_pos: Vector3,
	app_fwd: Vector3,
	is_shelf: bool,
	archetype: int,
	style: String,
	is_short: bool,
	jz: float
) -> Array[Vector3]:
	var pre_app: Vector3 = approach_pos - app_fwd * 4.5
	var app_y: float = approach_pos.y
	var chicane: float = _style_chicane_offset(style)
	var boost: float = _style_hill_boost(style)

	if is_shelf:
		if is_short:
			# Compact undulating rug hop (~83m) strictly shorter than medium rolling routes.
			return [
				Vector3(24.5, 1.8, -24.0),
				Vector3(22.5, 3.0 + boost * 0.25, -15.0),
				Vector3(14.5, 4.8 + boost * 0.45, -10.0),
				Vector3(2.5, 2.2, -8.5 + chicane * 0.3),
				Vector3(-9.5, 4.5 + boost * 0.4, -3.5 - chicane * 0.3),
				Vector3(-13.5, 2.8, 5.5),
				Vector3(-9.5, 3.2, 13.0),
				pre_app,
				approach_pos,
			]
		if archetype == 1:
			# Under-desk grounded start -> rolling rug loop north of bed leg -> under-bed -> shelf (~148m).
			return [
				Vector3(24.5, 1.8, -32.0),
				Vector3(24.5, 1.8, -21.0),
				Vector3(21.5, 4.2 + boost * 0.45, -11.5),
				Vector3(11.0, 2.2, -8.5 + chicane * 0.35),
				Vector3(-2.0, 6.2 + boost * 0.85, -12.0 - chicane * 0.35),
				Vector3(-12.5, 3.2, -19.5),
				Vector3(-23.0, 2.0, -20.5),
				Vector3(-29.5, 1.8, -12.0),
				Vector3(-29.5, 1.8, 2.0),
				Vector3(-25.5, 2.6, 12.5),
				Vector3(-16.0, 4.2 + boost * 0.3, 15.0),
				Vector3(-9.0, 3.6, 14.5),
				pre_app,
				approach_pos,
			]
		# Archetype 0 / 2: grounded rug start -> under-bed dip -> sweeping roller hills -> shelf.
		var pts_r: Array[Vector3] = [
			Vector3(4.0, 1.8, -24.0),
			Vector3(-4.0, 1.8, -24.0),
			Vector3(-12.0, 1.8, -24.0),
			Vector3(-20.0, 1.8, -24.0),
			Vector3(-27.5, 1.8, -19.5),
			Vector3(-29.0, 1.8, -8.5),
			Vector3(-23.0, 2.0, 4.0),
			Vector3(-8.0, 5.2 + boost, 1.5 + jz * 0.4 + chicane * 0.5),
			Vector3(6.0, 2.2, -6.5 - chicane * 0.4),
			Vector3(20.0, 6.2 + boost, -10.0),
			Vector3(28.0, 8.8 + boost * 0.6, -2.5),
			Vector3(27.0, 10.6 + boost * 0.4, 11.0),
			Vector3(19.0, 10.8, 23.5),
			Vector3(4.5, 9.4, 29.0),
			Vector3(-8.5, 7.4, 27.5),
			Vector3(-14.0, 5.0, 21.5),
			Vector3(-11.2, 3.8, 15.6),
			pre_app,
			approach_pos,
		]
		if is_short:
			return [
				Vector3(4.0, 1.8, -24.0),
				Vector3(-4.0, 1.8, -24.0),
				Vector3(-12.0, 1.8, -24.0),
				Vector3(-20.0, 1.8, -24.0),
				Vector3(-27.5, 1.8, -19.5),
				Vector3(-29.5, 1.8, -9.5),
				Vector3(-27.5, 1.8, 5.5),
				Vector3(-21.5, 3.2 + boost * 0.4, 13.8),
				Vector3(-12.5, 4.2 + boost * 0.3, 15.0),
				Vector3(-6.5, 3.5, 14.2),
				pre_app,
				approach_pos,
			]
		return pts_r

	# Floor-pad rolling routes with unmistakable hills/valleys.
	if archetype == 1:
		return [
			Vector3(-6.0, 2.0, 26.0),
			Vector3(-10.5, 5.6 + boost * 0.8, 15.0),
			Vector3(-9.5, 2.2, 2.0 + chicane * 0.4),
			Vector3(-5.0, 6.4 + boost, -12.0),
			Vector3(6.0, 2.6, -17.0 - chicane * 0.4),
			Vector3(20.0, 6.0 + boost * 0.8, -13.0),
			Vector3(28.0, 3.2, -4.0),
			Vector3(34.0, 5.2 + boost * 0.4, 8.0),
			Vector3(36.0, lerpf(2.8, app_y, 0.55), 19.5),
			Vector3(33.5, lerpf(1.5, app_y, 0.85), 26.0),
			pre_app,
			approach_pos,
		]
	return [
		Vector3(4.0, 1.8, -24.0),
		Vector3(-4.0, 1.8, -24.0),
		Vector3(-12.0, 1.8, -24.0),
		Vector3(-20.0, 1.8, -24.0),
		Vector3(-27.5, 1.8, -19.5),
		Vector3(-29.0, 1.8, -8.5),
		Vector3(-23.5, 2.0, 4.0),
		Vector3(-9.5, 5.6 + boost, 4.5 + jz * 0.4 + chicane * 0.6),
		Vector3(4.5, 2.0, -4.0 - chicane * 0.5),
		Vector3(18.5, 6.2 + boost, -7.5),
		Vector3(29.5, 3.0, -0.5),
		Vector3(34.5, 5.0 + boost * 0.4, 10.5),
		Vector3(36.0, lerpf(2.6, app_y, 0.6), 20.5),
		Vector3(33.5, lerpf(1.4, app_y, 0.88), 26.0),
		pre_app,
		approach_pos,
	]


## Elevated downhill courses starting either on the Study Desk (Y = 14.2) or Bookshelf Ledge (Y = 17.5).
static func _build_downhill_waypoints(
	approach_pos: Vector3,
	app_fwd: Vector3,
	is_shelf: bool,
	archetype: int,
	style: String,
	is_short: bool,
	jz: float
) -> Array[Vector3]:
	var pre_app: Vector3 = approach_pos - app_fwd * 4.5
	var app_y: float = approach_pos.y
	var chicane: float = _style_chicane_offset(style)
	var boost: float = _style_hill_boost(style)

	if is_shelf:
		if archetype == 2:
			# Bookshelf Ledge high drop (Y = 17.5, clear above study chair Y <= 13.5) -> rug -> shelf.
			return [
				Vector3(34.0, 17.5, -10.0),
				Vector3(21.0, 16.5, -10.0),
				Vector3(6.0, 12.8, -10.0 + chicane * 0.5),
				Vector3(-9.0, 7.6, -9.5 - chicane * 0.4),
				Vector3(-22.5, 3.4, -5.0),
				Vector3(-27.0, 1.8, 3.5),
				Vector3(-26.5, 1.8, 9.0),
				Vector3(-20.5, 2.4, 14.4),
				Vector3(-12.5, 3.0, 15.0),
				Vector3(-6.5, 3.2, 14.2),
				pre_app,
				approach_pos,
			]
		if is_short:
			# Short direct desk-top plunge straight onto the collector shelf.
			return [
				Vector3(32.0, 14.2, -28.0),
				Vector3(17.0, 14.0, -28.0),
				Vector3(1.0, 12.0, -25.5),
				Vector3(-11.0, 8.2, -18.5),
				Vector3(-15.0, 4.8, -7.0),
				Vector3(-14.2, 3.2, 5.5),
				Vector3(-11.6, 3.8, 13.0),
				pre_app,
				approach_pos,
			]
		# Classic desk-top start -> sunlit window downhill sweep -> under-bed -> rug -> upper south oval -> shelf.
		var offset_s: float = -1.5 if archetype == 1 else 0.0
		return [
			Vector3(32.0, 14.2, -28.0),
			Vector3(18.0, 14.2, -28.0),
			Vector3(3.0, 13.4, -27.5),
			Vector3(-11.0, 11.0, -25.5 + jz * 0.4),
			Vector3(-22.5, 6.8, -21.5),
			Vector3(-27.0, 2.5, -14.5),
			Vector3(-27.0, 1.8, -3.0),
			Vector3(-21.0, 1.8, 4.0),
			Vector3(-8.0, 1.8 + boost * 0.6, 1.5 + jz * 0.4 + chicane * 0.6 + offset_s),
			Vector3(6.0, 2.4, -7.0 - chicane * 0.5),
			Vector3(20.0, 4.0 + boost * 0.5, -11.0),
			Vector3(28.0, 7.2, -4.5 + jz * 0.4),
			Vector3(27.5, 10.2, 10.0),
			Vector3(19.5, 11.2 + boost * 0.4, 23.5),
			Vector3(4.5, 10.4, 29.5),
			Vector3(-8.5, 8.2, 28.0),
			Vector3(-14.2, 5.4, 21.8),
			Vector3(-11.2, 3.7, 15.6),
			pre_app,
			approach_pos,
		]

	# Downhill ending on bedroom-floor-pad.
	if archetype == 2:
		return [
			Vector3(34.0, 17.5, -10.0),
			Vector3(20.0, 16.4, -10.0),
			Vector3(4.0, 12.6, -10.0 + chicane * 0.5),
			Vector3(-12.0, 7.2, -9.0),
			Vector3(-24.0, 3.2, -4.0),
			Vector3(-24.0, 1.8, 6.5),
			Vector3(-11.5, 1.8 + boost * 0.6, 7.5 - chicane * 0.5),
			Vector3(4.0, 2.0, -3.0),
			Vector3(19.0, 2.4 + boost * 0.4, -6.5),
			Vector3(29.5, 2.2, 0.5),
			Vector3(34.5, lerpf(1.8, app_y, 0.3), 11.0),
			Vector3(36.0, lerpf(1.6, app_y, 0.65), 21.0),
			Vector3(33.5, lerpf(1.3, app_y, 0.9), 26.0),
			pre_app,
			approach_pos,
		]
	return [
		Vector3(32.0, 14.2, -28.0),
		Vector3(18.0, 14.2, -28.0),
		Vector3(2.0, 13.0, -27.5),
		Vector3(-12.0, 10.6, -25.5),
		Vector3(-23.0, 6.2, -21.0),
		Vector3(-27.0, 2.2, -13.0),
		Vector3(-27.0, 1.8, -2.0),
		Vector3(-21.0, 1.8, 5.5),
		Vector3(-9.0, 1.8 + boost * 0.6, 4.5 + jz * 0.4 + chicane * 0.6),
		Vector3(5.0, 1.8, -4.5 - chicane * 0.5),
		Vector3(19.0, 2.0 + boost * 0.4, -7.0),
		Vector3(29.5, 2.0, 0.5),
		Vector3(34.5, lerpf(1.8, app_y, 0.3), 11.0),
		Vector3(36.0, lerpf(1.6, app_y, 0.65), 21.0),
		Vector3(33.5, lerpf(1.3, app_y, 0.9), 26.0),
		pre_app,
		approach_pos,
	]


static func _build_flat_long_waypoints(
	approach_pos: Vector3,
	app_fwd: Vector3,
	is_shelf: bool,
	style: String
) -> Array[Vector3]:
	var pre_app: Vector3 = approach_pos - app_fwd * 4.5
	var app_y: float = approach_pos.y
	var chicane: float = _style_chicane_offset(style)
	if is_shelf:
		# N->S under-bed tunnel -> sweeping floor loop clear of collector shelf apron (Z=14, X=0..23) -> shelf.
		return [
			Vector3(4.0, 1.6, -24.0),
			Vector3(-4.0, 1.6, -24.0),
			Vector3(-12.0, 1.6, -24.0),
			Vector3(-20.0, 1.6, -24.0),
			Vector3(-28.0, 1.6, -18.0),
			Vector3(-30.0, 1.6, -5.0),
			Vector3(-29.5, 1.6, 10.0),
			Vector3(-23.0, 1.6, 22.0),
			Vector3(-10.0, 1.6, 29.0),
			Vector3(8.0, 1.6, 31.0),
			Vector3(25.0, 1.6, 29.0),
			Vector3(34.0, 1.6, 21.0),
			Vector3(34.0, 1.6, 8.0),
			Vector3(28.0, 1.6, -3.0 + chicane * 0.3),
			Vector3(16.0, 1.6, -9.0),
			Vector3(2.0, 1.6, -9.0 - chicane * 0.3),
			Vector3(-10.0, 1.6, -3.0),
			Vector3(-14.0, 2.0, 6.5),
			Vector3(-10.0, 2.9, 13.5),
			pre_app,
			approach_pos,
		]
	return [
		Vector3(4.0, 1.6, -24.0),
		Vector3(-4.0, 1.6, -24.0),
		Vector3(-12.0, 1.6, -24.0),
		Vector3(-20.0, 1.6, -24.0),
		Vector3(-28.0, 1.6, -18.0),
		Vector3(-30.0, 1.6, -5.0),
		Vector3(-29.5, 1.6, 10.0),
		Vector3(-23.0, 1.6, 22.0),
		Vector3(-10.0, 1.6, 28.0),
		Vector3(6.0, 1.6, 28.0),
		Vector3(14.0, 1.6, 21.0),
		Vector3(12.0, 1.6, 11.0 + chicane * 0.3),
		Vector3(2.0, 1.6, 8.0),
		Vector3(-8.0, 1.6, 4.0 - chicane * 0.3),
		Vector3(-9.0, 1.6, -6.0),
		Vector3(0.0, 1.6, -11.0),
		Vector3(13.0, 1.6, -10.0),
		Vector3(24.0, 1.6, -3.0),
		Vector3(32.0, 1.6, 8.0),
		Vector3(36.0, lerpf(1.6, app_y, 0.55), 20.0),
		Vector3(33.5, lerpf(1.3, app_y, 0.85), 26.0),
		pre_app,
		approach_pos,
	]


## Extended two-tier indoor grand prix / pursuit course (~403..445m) with generous vertical
## separation between the lower floor lap, outer climb, and upper sky-deck lap.
static func _build_long_pursuit_waypoints(
	approach_pos: Vector3,
	app_fwd: Vector3,
	is_shelf: bool,
	elev: String,
	style: String,
	archetype: int
) -> Array[Vector3]:
	var pre_app: Vector3 = approach_pos - app_fwd * 4.5
	var app_y: float = approach_pos.y
	var is_grounded: bool = (elev == "rolling")
	var boost: float = _style_hill_boost(style) * 0.45
	var chicane: float = _style_chicane_offset(style)
	var pts: Array[Vector3] = []
	if is_grounded:
		pts = [
			Vector3(4.0, 1.6, -24.0),
			Vector3(-4.0, 1.6, -24.0),
			Vector3(-12.0, 1.6, -24.0),
			Vector3(-20.0, 1.6, -24.0),
			Vector3(-27.0, 1.6, -15.0),
			Vector3(-27.0, 1.6, -2.0),
			Vector3(-21.5, 1.6, 4.5),
			Vector3(-10.5, 1.6, -2.0),
			Vector3(3.5, 1.6, -7.0),
			Vector3(18.0, 2.2, -7.0),
			Vector3(28.5, 4.6, 0.0),
			Vector3(34.5, 7.2, 10.0),
			Vector3(32.0, 9.0, 20.0),
			Vector3(19.0, 10.4, 24.5),
			Vector3(2.0, 12.0, 22.8),
		]
	else:
		pts = [
			Vector3(32.0, 14.2, -28.0),
			Vector3(18.0, 14.2, -28.0),
			Vector3(3.0, 13.2, -27.5),
			Vector3(-11.0, 10.8, -25.5),
			Vector3(-23.0, 6.4, -21.0),
			Vector3(-27.0, 2.2, -13.0),
			Vector3(-27.0, 1.8, -2.0),
			Vector3(-21.5, 1.8, 4.5),
			Vector3(-10.5, 1.8, -2.0),
			Vector3(3.5, 1.8, -7.0),
			Vector3(18.0, 2.4, -7.0),
			Vector3(28.5, 4.8, 0.0),
			Vector3(34.5, 7.4, 10.0),
			Vector3(32.0, 9.2, 20.0),
			Vector3(19.0, 10.6, 24.5),
			Vector3(2.0, 12.2, 22.8),
		]

	# Upper sky-deck oval stays high (Y = 20.2..23.6) over East and South, clearing the climb below,
	# then drops cleanly along the West side (X = -14..-11) clear of the bed mattress (X <= -16).
	pts.append_array([
		Vector3(-12.5, 15.6, 13.5),
		Vector3(-13.5, 18.8, -1.0),
		Vector3(-3.0, 21.8 + boost, -14.5 + chicane * 0.4),
		Vector3(14.0, 22.4 + boost, -15.0 - chicane * 0.4),
		Vector3(28.5, 22.0, -5.5),
		Vector3(31.5, 21.4, 9.5),
		Vector3(23.0, 20.4, 23.0),
		Vector3(7.0, 19.2, 29.0),
		Vector3(-7.0, 15.2, 30.2),
		Vector3(-13.8, 9.6, 25.8),
	])

	if is_shelf:
		pts.append_array([
			Vector3(-11.8, 4.8, 17.5),
			pre_app,
			approach_pos,
		])
	else:
		pts.append_array([
			Vector3(-12.0, 4.6, 15.5),
			Vector3(-6.5, 2.8, 10.5),
			Vector3(4.0, 2.0, 9.5),
			Vector3(18.0, 2.0, 9.5),
			Vector3(32.0, 2.0, 13.5),
			Vector3(36.0, lerpf(1.8, app_y, 0.55), 21.0),
			Vector3(33.5, lerpf(1.3, app_y, 0.85), 26.0),
			pre_app,
			approach_pos,
		])
	return pts


## Three-tier indoor marathon grand prix (~560..625m) honoring downhill vs rolling starts.
static func _build_marathon_waypoints(
	approach_pos: Vector3,
	app_fwd: Vector3,
	is_shelf: bool,
	elev: String,
	style: String
) -> Array[Vector3]:
	var pre_app: Vector3 = approach_pos - app_fwd * 4.5
	var app_y: float = approach_pos.y
	var is_grounded: bool = (elev == "rolling")
	var boost: float = _style_hill_boost(style) * 0.4
	var chicane: float = _style_chicane_offset(style)
	var pts: Array[Vector3] = []
	if is_grounded:
		pts = [
			Vector3(4.0, 1.8, -24.0),
			Vector3(-4.0, 1.8, -24.0),
			Vector3(-12.0, 1.8, -24.0),
			Vector3(-20.0, 1.8, -24.0),
			Vector3(-27.0, 1.8, -15.0),
			Vector3(-27.0, 1.8, -2.0),
		]
	else:
		pts = [
			Vector3(32.0, 14.2, -28.0),
			Vector3(18.0, 14.2, -28.0),
			Vector3(3.0, 13.2, -27.5),
			Vector3(-11.0, 10.8, -25.5),
			Vector3(-23.0, 6.4, -21.0),
			Vector3(-27.0, 2.2, -13.0),
			Vector3(-27.0, 1.8, -2.0),
		]
	pts.append_array([
		Vector3(-21.5, 1.8, 5.2),
		Vector3(-15.0, 1.8, 2.5),
		Vector3(-8.0, 1.8 + boost * 0.35, -3.5 + chicane * 0.35),
		Vector3(3.5, 1.8, -7.0 - chicane * 0.3),
		Vector3(18.0, 2.4, -7.0),
		Vector3(28.5, 4.8, 0.0),
		Vector3(34.5, 7.4, 10.0),
		Vector3(32.0, 9.2, 20.0),
		Vector3(19.0, 10.6, 24.5),
		Vector3(2.0, 12.2, 22.8),
		# Mid sky-deck lap (Y=15.6..22.4)
		Vector3(-12.5, 15.6, 13.5),
		Vector3(-13.5, 18.8, -1.0),
		Vector3(-3.0, 21.8 + boost * 0.25, -14.5),
		Vector3(14.0, 22.4 + boost * 0.25, -15.0),
		Vector3(28.5, 22.0, -5.5),
		Vector3(31.5, 21.4, 9.5),
		Vector3(23.0, 20.4, 21.5),
		Vector3(8.0, 19.6, 21.0),
		# Crown sky lap (Y=25.6..30.0) cleanly separated above mid lap with wide SW descent
		Vector3(-8.0, 21.6, 20.0),
		Vector3(-23.0, 25.6, 18.0),
		Vector3(-28.5, 28.8, 4.0),
		Vector3(-23.5, 29.8, -13.0),
		Vector3(-7.0, 30.0, -24.0),
		Vector3(14.0, 30.0, -21.0),
		Vector3(29.0, 29.8, -7.0),
		Vector3(28.5, 29.2, 13.0),
		Vector3(16.0, 28.2, 27.5),
		Vector3(0.0, 25.8, 32.5),
		Vector3(-10.5, 21.2, 32.5),
		Vector3(-13.5, 14.0, 28.5),
		Vector3(-12.5, 6.8, 21.5),
	])
	if is_shelf:
		pts.append_array([
			Vector3(-10.5, 3.8, 15.5),
			Vector3(-6.5, 3.4, 14.2),
			pre_app,
			approach_pos,
		])
	else:
		pts.append_array([
			Vector3(-6.5, 2.8, 10.5),
			Vector3(4.0, 2.0, 9.5),
			Vector3(18.0, 2.0, 9.5),
			Vector3(32.0, 2.0, 13.5),
			Vector3(36.0, lerpf(1.8, app_y, 0.55), 21.0),
			Vector3(33.5, lerpf(1.3, app_y, 0.85), 26.0),
			pre_app,
			approach_pos,
		])
	return pts


## Clean, smooth periodic B-spline closed-loop circuit control stations for kids-bedroom.
## Keeps the north start straight razor-sharp so the start gantry sits square and level.
static func build_circuit_stations(
	bp: LocationBlueprint.LocationSpatialBlueprint,
	_half_width: float,
	rng: DeterministicRng,
	style: String,
	elev: String,
	min_length: float,
	max_length: float
) -> Array[Vector3]:
	var is_flat: bool = (elev == "flat")
	var is_short: bool = (max_length > 0.0 and max_length <= 250.0)
	var is_long: bool = (min_length >= 420.0)
	var boost: float = _style_hill_boost(style) * 0.45
	var chicane: float = _style_chicane_offset(style) * 0.4
	var _unused_roll: float = rng.next_float()

	var pts: Array[Vector3] = []
	if is_long and not is_flat:
		# Two-tier rolling circuit (~315m) with generous vertical clearance and straight north start.
		pts = [
			Vector3(6.0, 1.8, -24.0),
			Vector3(-6.0, 1.8, -24.0),
			Vector3(-18.0, 1.8, -24.0),
			Vector3(-28.0, 1.8, -16.0),
			Vector3(-30.0, 1.8, -4.0),
			Vector3(-30.0, 1.8, 10.0),
			Vector3(-27.0, 2.0, 22.0),
			Vector3(-16.0, 2.4, 27.0),
			Vector3(2.0, 4.5, 28.0),
			Vector3(20.0, 8.2, 26.0),
			Vector3(32.0, 12.2, 18.0),
			Vector3(33.0, 16.0, 4.0),
			Vector3(26.0, 19.2, -9.0),
			Vector3(12.0, 21.0 + boost, -14.0),
			Vector3(-6.0, 21.4 + boost, -13.0 + chicane),
			Vector3(-22.0, 20.6, -4.0),
			Vector3(-22.0, 19.6, 10.0),
			Vector3(-12.0, 18.2, 20.0),
			Vector3(4.0, 15.6, 21.0),
			Vector3(20.0, 12.2, 16.0),
			Vector3(24.0, 8.2, 4.0),
			Vector3(20.0, 4.6, -8.0),
			Vector3(12.0, 2.4, -18.0),
		]
	elif is_short:
		# Compact open-rug oval (~126m) clearing all bed/desk/shelf obstacles.
		var y_hill: float = 0.0 if is_flat else (3.6 + boost)
		pts = [
			Vector3(12.0, 1.8, -12.0),
			Vector3(4.0, 1.8, -12.0),
			Vector3(-4.0, 1.8, -12.0),
			Vector3(-10.0, 1.8, -4.0),
			Vector3(-10.0, 1.8 + y_hill * 0.65, 12.0),
			Vector3(-4.0, 1.8 + y_hill, 24.0),
			Vector3(10.0, 1.8 + y_hill * 0.75, 26.0),
			Vector3(24.0, 1.8 + y_hill * 0.25, 24.0),
			Vector3(31.0, 1.8, 12.0),
			Vector3(29.0, 1.8 + y_hill * 0.5, -2.0),
			Vector3(22.0, 1.8, -10.0),
		]
	else:
		# Medium/flat-long sweeping floor circuit under the bed (~188m) with straight north start.
		var y_hill: float = 0.0 if is_flat else (5.2 + boost)
		pts = [
			Vector3(4.0, 1.8, -24.0),
			Vector3(-8.0, 1.8, -24.0),
			Vector3(-20.0, 1.8, -24.0),
			Vector3(-29.0, 1.8, -16.0),
			Vector3(-30.0, 1.8, -4.0),
			Vector3(-30.0, 1.8, 10.0),
			Vector3(-28.0, 1.8 + y_hill * 0.2, 22.0),
			Vector3(-19.0, 1.8 + y_hill * 0.6, 28.0),
			Vector3(-4.0, 1.8 + y_hill, 28.0),
			Vector3(12.0, 1.8 + y_hill * 0.85, 26.0),
			Vector3(27.0, 1.8 + y_hill * 0.4, 23.0),
			Vector3(33.0, 1.8, 10.0),
			Vector3(31.0, 1.8 + y_hill * 0.35, -4.0 + chicane),
			Vector3(22.0, 1.8 + y_hill * 0.5, -10.0),
			Vector3(10.0, 1.8 + y_hill * 0.2, -12.0 - chicane),
			Vector3(6.0, 1.8, -19.0),
		]

	var lo_y: float = bp.min_track_y + 0.6
	var hi_y: float = bp.max_track_y - 2.0
	for i in range(pts.size()):
		pts[i].y = clampf(pts[i].y, lo_y, hi_y)
	return pts


static func _style_chicane_offset(style: String) -> float:
	match style:
		"twisty":
			return 2.8
		"stunts":
			return 1.6
		"mixed":
			return 0.4
		"hill-jumps":
			return -0.3
		"flow":
			return -0.8
		"highway":
			return -1.6
		_:
			return 0.0


static func _style_hill_boost(style: String) -> float:
	match style:
		"stunts":
			return 4.2
		"hill-jumps":
			return 3.2
		"mixed":
			return 0.8
		"twisty":
			return 0.6
		"flow":
			return 0.0
		"highway":
			return -1.2
		_:
			return 0.0


static func _pick_target_length(min_length: float, max_length: float, rng: DeterministicRng) -> float:
	if max_length <= 0.0:
		return 300.0
	var lo: float = clampf(min_length if min_length > 0.0 else 180.0, 120.0, 1000.0)
	var hi: float = clampf(max_length, lo, 1000.0)
	return lerpf(lo, hi, rng.next_float())


static func _sample_centripetal_catmull_rom(
	pts: Array[Vector3],
	substeps: int
) -> Array[Vector3]:
	var n: int = pts.size()
	var out: Array[Vector3] = []
	if n < 2:
		return pts
	out.append(pts[0])
	for i in range(n - 1):
		var p1: Vector3 = pts[i]
		var p2: Vector3 = pts[i + 1]
		var p0: Vector3 = pts[i - 1] if i > 0 else (p1 + (p1 - p2))
		var p3: Vector3 = pts[i + 2] if i + 2 < n else (p2 + (p2 - p1))
		var t0: float = 0.0
		var t1: float = t0 + pow(maxf(0.05, p0.distance_to(p1)), 0.5)
		var t2: float = t1 + pow(maxf(0.05, p1.distance_to(p2)), 0.5)
		var t3: float = t2 + pow(maxf(0.05, p2.distance_to(p3)), 0.5)
		for s in range(1, substeps + 1):
			var u: float = float(s) / float(substeps)
			var t: float = lerpf(t1, t2, u)
			out.append(_eval_centripetal_cr(p0, p1, p2, p3, t0, t1, t2, t3, t))
	return out


static func _eval_centripetal_cr(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	t0: float,
	t1: float,
	t2: float,
	t3: float,
	t: float
) -> Vector3:
	var a1: Vector3 = p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
	var a2: Vector3 = p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
	var a3: Vector3 = p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
	var b1: Vector3 = a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
	var b2: Vector3 = a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
	return b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1))


static func _resample_uniform_arc_length(
	dense: Array[Vector3],
	spacing: float
) -> Array[Vector3]:
	var n: int = dense.size()
	if n < 2:
		return dense
	var cum := PackedFloat32Array()
	cum.resize(n)
	cum[0] = 0.0
	for i in range(1, n):
		cum[i] = cum[i - 1] + dense[i - 1].distance_to(dense[i])
	var total: float = cum[n - 1]
	if total < spacing:
		return dense
	var seg_count: int = maxi(8, int(round(total / spacing)))
	var step: float = total / float(seg_count)
	var out: Array[Vector3] = []
	out.resize(seg_count + 1)
	out[0] = dense[0]
	var cur_i: int = 0
	for k in range(1, seg_count):
		var target_s: float = float(k) * step
		while cur_i + 1 < n - 1 and cum[cur_i + 1] < target_s:
			cur_i += 1
		var seg_len: float = maxf(1e-5, cum[cur_i + 1] - cum[cur_i])
		var alpha: float = clampf((target_s - cum[cur_i]) / seg_len, 0.0, 1.0)
		out[k] = dense[cur_i].lerp(dense[cur_i + 1], alpha)
	out[seg_count] = dense[n - 1]
	return out


static func _push_uniform_samples(
	pts: Array[Vector3],
	half_width: float,
	end_yaw: float,
	cursor: TrackGeometry.BuilderCursor,
	samples: Array[SimTypes.TrackSampleData]
) -> void:
	var n: int = pts.size()
	var end_tan := Vector3(cos(end_yaw), 0.0, sin(end_yaw))
	for i in range(n):
		var pos: Vector3 = pts[i]
		var tangent: Vector3
		if i == n - 1:
			tangent = end_tan
		else:
			var p_prev: Vector3 = pts[maxi(0, i - 1)]
			var p_next: Vector3 = pts[mini(n - 1, i + 1)]
			tangent = Vec3Math.safe_normalize(p_next - p_prev, end_tan)
		var flat_right := Vec3Math.safe_normalize(Vector3(-tangent.z, 0.0, tangent.x), Vector3.RIGHT)
		var normal := Vec3Math.safe_normalize(flat_right.cross(tangent), Vector3.UP)
		TrackGeometry._push_sample(
			cursor, samples, half_width, pos, tangent, normal,
			0.0, false, false, 0.0
		)
	cursor.pos = pts[n - 1]
	cursor.yaw = end_yaw
	cursor.segment_index += 1
