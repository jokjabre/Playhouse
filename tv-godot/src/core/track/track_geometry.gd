class_name TrackGeometry extends RefCounted

const BASE_CAR_WIDTH_M: float = 0.72
const BASE_CAR_LENGTH_M: float = 1.45
const BASE_CAR_HEIGHT_M: float = 0.44
const TRACK_MIN_ELEVATION: float = 2.4
const OCEAN_CHUTE_LIP_Y: float = 3.2
const STATIC_CHUNK_LENGTH_M: float = 100.0
const MAX_OPEN_YAW_DEG: float = 76.0


class SegmentDef extends RefCounted:
	var kind: String = "straight"
	var length: float = 0.0
	var delta_y: float = 0.0
	## Physics-only invisible momentum floor speed (m/s) applied on stunt/finale approaches (0 = off).
	var stunt_floor_speed: float = 0.0
	var radius: float = 0.0
	var angle_deg: float = 0.0
	var bank_deg: float = 0.0
	var lateral_shift: float = 0.0
	var ramp_length: float = 0.0
	var ramp_rise: float = 0.0
	var gap_length: float = 0.0
	var landing_length: float = 0.0
	var landing_drop: float = 0.0
	var rise: float = 0.0

	static func make_straight(len_m: float, dy: float = 0.0, p_stunt_floor: float = -1.0) -> SegmentDef:
		var seg := SegmentDef.new()
		seg.kind = "straight"
		seg.length = len_m
		seg.delta_y = dy
		if p_stunt_floor > 0.0:
			seg.stunt_floor_speed = p_stunt_floor
		return seg

	static func make_turn(rad: float, ang_deg: float, dy: float = 0.0, bank_d: float = 0.0) -> SegmentDef:
		var seg := SegmentDef.new()
		seg.kind = "turn"
		seg.radius = rad
		seg.angle_deg = ang_deg
		seg.delta_y = dy
		seg.bank_deg = bank_d
		return seg

	static func make_loop(rad: float, lat_shift: float = 3.6) -> SegmentDef:
		var seg := SegmentDef.new()
		seg.kind = "loop"
		seg.radius = rad
		seg.lateral_shift = lat_shift
		return seg

	static func make_jump(r_len: float, r_rise: float, g_len: float, l_len: float, l_drop: float) -> SegmentDef:
		var seg := SegmentDef.new()
		seg.kind = "jump"
		seg.ramp_length = r_len
		seg.ramp_rise = r_rise
		seg.gap_length = g_len
		seg.landing_length = l_len
		seg.landing_drop = l_drop
		return seg

	static func make_kicker(len_m: float, k_rise: float, p_stunt_floor: float = -1.0) -> SegmentDef:
		var seg := SegmentDef.new()
		seg.kind = "kicker"
		seg.length = len_m
		seg.rise = k_rise
		if p_stunt_floor > 0.0:
			seg.stunt_floor_speed = p_stunt_floor
		return seg


class BuilderCursor extends RefCounted:
	var pos: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var s: float = 0.0
	var segment_index: int = 0


class StreamCursorData extends RefCounted:
	var pos: Vector3 = Vector3.ZERO
	var yaw: float = 0.0
	var s: float = 0.0
	var segment_index: int = 0
	var rng_state: int = 0
	var chunk_id: int = 1
	var style: String = "mixed"
	var elevation_profile: String = "rolling"
	var last_feature: String = ""
	var custom_track: SceneTypes.CustomTrackData = null
	var track_type_id: String = "toy-plastic"
	var rail_height_meters: float = 0.36
	var ceiling_height_meters: float = 0.0
	var car_width_meters: float = BASE_CAR_WIDTH_M
	var supports_loops: bool = true
	var supports_gaps: bool = true
	var supports_hazards: bool = true
	var supported_hazards: PackedStringArray = PackedStringArray()
	var max_bank_deg: float = 65.0
	var last_pruned_chunk_ids: PackedInt32Array = PackedInt32Array()


class CourseData extends SimTypes.TrackCourseData:
	var chunks: Array[SimTypes.TrackChunkSliceData] = []
	var stream_cursor: StreamCursorData = null


class CourseBuildConfig extends RefCounted:
	var id: String = ""
	var name: String = ""
	var subtitle: String = ""
	var difficulty: String = "Beginner"
	var par_time_sec: float = 60.0
	var start_pos: Vector3 = Vector3.ZERO
	var start_yaw_deg: float = 0.0
	var segments: Array[SegmentDef] = []
	var width_meters: float = 9.8
	var track_type_id: String = "toy-plastic"
	var rail_height_meters: float = 0.36
	var ceiling_height_meters: float = 0.0
	var car_width_meters: float = BASE_CAR_WIDTH_M
	var max_bank_deg: float = 65.0
	var start_gate_s: float = -1.0
	var finale_lip_y: float = OCEAN_CHUTE_LIP_Y
	var seed: int = 12345
	var is_procedural: bool = true


class TrackRailGeometry extends RefCounted:
	var car_roof_h: float = BASE_CAR_HEIGHT_M
	var bank_angle: float = 0.0
	var flat_right: Vector3 = Vector3.RIGHT
	var flat_up: Vector3 = Vector3.UP
	var floor_half_width: float = 1.4
	var left_wall_x: float = -1.4
	var right_wall_x: float = 1.4
	var left_floor_y: float = 0.0
	var right_floor_y: float = 0.0
	var left_top_y: float = 0.36
	var right_top_y: float = 0.36
	var left_wall_height: float = 0.36
	var right_wall_height: float = 0.36
	var _half_width: float = 1.4
	var _width_offset: float = 0.0
	var _cos_b: float = 1.0
	var _sin_b: float = 0.0

	func min_lat_for_body(body_half_width: float) -> float:
		var num := _half_width - car_roof_h * maxf(0.0, _sin_b)
		var left_bound: float = (_width_offset - num) / maxf(0.55, _cos_b) + body_half_width
		var center_lat: float = _width_offset / maxf(0.55, _cos_b)
		return minf(center_lat - 0.06, left_bound)

	func max_lat_for_body(body_half_width: float) -> float:
		var num := _half_width - car_roof_h * maxf(0.0, -_sin_b)
		var right_bound: float = (_width_offset + num) / maxf(0.55, _cos_b) - body_half_width
		var center_lat: float = _width_offset / maxf(0.55, _cos_b)
		return maxf(center_lat + 0.06, right_bound)


class _SegmentDispatcher extends RefCounted:
	var handlers: Dictionary = {}

	func _init() -> void:
		handlers = {
			"straight": Callable(self, "_append_straight"),
			"turn": Callable(self, "_append_turn"),
			"loop": Callable(self, "_append_loop"),
			"jump": Callable(self, "_append_jump"),
			"kicker": Callable(self, "_append_kicker"),
		}

	func dispatch(
		seg: SegmentDef,
		cursor: BuilderCursor,
		samples: Array[SimTypes.TrackSampleData],
		loops: Array[SimTypes.LoopPlacementData],
		half_width: float,
		max_bank_deg: float = 65.0
	) -> int:
		if not handlers.has(seg.kind):
			return 0
		var fn: Callable = handlers[seg.kind]
		return int(fn.call(seg, cursor, samples, loops, half_width, max_bank_deg))

	func _append_straight(
		seg: SegmentDef,
		cursor: BuilderCursor,
		samples: Array[SimTypes.TrackSampleData],
		_loops: Array[SimTypes.LoopPlacementData],
		half_width: float,
		_max_bank_deg: float = 65.0
	) -> int:
		var fwd_x: float = cos(cursor.yaw)
		var fwd_z: float = sin(cursor.yaw)
		var right_x: float = -sin(cursor.yaw)
		var right_z: float = cos(cursor.yaw)
		var start_pos: Vector3 = cursor.pos

		var len_m: float = maxf(2.0, seg.length)
		var steps: int = maxi(8, int(ceil(len_m / 0.6)))
		var dy: float = seg.delta_y
		var floor_spd: float = maxf(0.0, seg.stunt_floor_speed)
		var right_v := Vector3(right_x, 0.0, right_z)

		for i in range(steps + 1):
			if i == 0 and not samples.is_empty():
				continue
			var u: float = float(i) / float(steps)
			var horiz: float = u * len_m
			var y: float = start_pos.y + dy * TrackGeometry.smoothstep01(u)
			var dydh: float = (dy * TrackGeometry.smoothstep_deriv(u)) / len_m
			var pos := Vector3(start_pos.x + fwd_x * horiz, y, start_pos.z + fwd_z * horiz)
			var tangent := Vec3Math.safe_normalize(Vector3(fwd_x, dydh, fwd_z), Vector3.UP)
			var normal := Vec3Math.safe_normalize(right_v.cross(tangent), Vector3.UP)
			TrackGeometry._push_sample(
				cursor, samples, half_width, pos, tangent, normal,
				0.0, false, false, floor_spd if (floor_spd > 0.0 and u >= 0.1) else 0.0
			)

		cursor.pos = Vector3(start_pos.x + fwd_x * len_m, start_pos.y + dy, start_pos.z + fwd_z * len_m)
		return 0

	func _append_turn(
		seg: SegmentDef,
		cursor: BuilderCursor,
		samples: Array[SimTypes.TrackSampleData],
		_loops: Array[SimTypes.LoopPlacementData],
		half_width: float,
		max_bank_deg: float = 65.0
	) -> int:
		var right_x: float = -sin(cursor.yaw)
		var right_z: float = cos(cursor.yaw)
		var start_pos: Vector3 = cursor.pos

		var angle_rad: float = deg_to_rad(seg.angle_deg)
		var turn_sign: float = 1.0 if angle_rad >= 0.0 else -1.0
		var abs_angle: float = absf(angle_rad)
		var effective_radius: float = maxf(seg.radius, half_width + 9.0)
		var arc_len: float = maxf(1e-6, effective_radius * abs_angle)
		var steps: int = maxi(18, int(ceil(arc_len / 0.6)))
		var dy: float = seg.delta_y
		var max_safe_bank_rad: float = atan(1.65 / maxf(1.4, half_width))
		# Scale bank ramp distance with deck half-width so inner-edge vertical drop
		# acceleration stays well below gravity at racing speed (prevents launches).
		var min_bank_ramp_m: float = maxf(12.0, half_width * 4.2)
		var ramp_frac: float = clampf(min_bank_ramp_m / arc_len, 0.25, 0.50)
		var bank_len_scale: float = clampf((arc_len * 0.5) / min_bank_ramp_m, 0.0, 1.0)
		var clamped_bank_deg: float = minf(absf(seg.bank_deg), maxf(0.0, max_bank_deg))
		var max_bank: float = minf(deg_to_rad(clamped_bank_deg), max_safe_bank_rad) * bank_len_scale

		var center_x: float = start_pos.x + turn_sign * right_x * effective_radius
		var center_z: float = start_pos.z + turn_sign * right_z * effective_radius
		var start_radial_angle: float = atan2(start_pos.z - center_z, start_pos.x - center_x)

		for i in range(steps + 1):
			if i == 0 and not samples.is_empty():
				continue
			var u: float = float(i) / float(steps)
			var theta: float = start_radial_angle + turn_sign * abs_angle * u
			var x: float = center_x + cos(theta) * effective_radius
			var z: float = center_z + sin(theta) * effective_radius
			var y: float = start_pos.y + dy * TrackGeometry.smoothstep01(u)

			var cur_yaw: float = cursor.yaw + turn_sign * abs_angle * u
			var tx: float = cos(cur_yaw)
			var tz: float = sin(cur_yaw)
			var dyds: float = (dy * TrackGeometry.smoothstep_deriv(u)) / arc_len
			var tangent := Vec3Math.safe_normalize(Vector3(tx, dyds, tz), Vector3.UP)

			var bank_factor: float = 1.0
			if u < ramp_frac:
				bank_factor = TrackGeometry.smootherstep01(u / ramp_frac)
			elif u > 1.0 - ramp_frac:
				bank_factor = TrackGeometry.smootherstep01((1.0 - u) / ramp_frac)

			var bank: float = max_bank * bank_factor
			# Match TrackCircuitBuilder & TrackRouter convention:
			# right turn (turn_sign > 0) -> bank_angle < 0 (inner right edge lower),
			# left turn (turn_sign < 0)  -> bank_angle > 0 (inner left edge lower).
			var signed_bank: float = -turn_sign * bank
			var base_right := Vector3(-sin(cur_yaw), 0.0, cos(cur_yaw))
			var base_up := Vec3Math.safe_normalize(base_right.cross(tangent), Vector3.UP)
			var banked_normal := TrackGeometry.rotate_around_axis(base_up, tangent, -signed_bank)

			TrackGeometry._push_sample(
				cursor, samples, half_width, Vector3(x, y, z), tangent, banked_normal,
				signed_bank, false, false, 0.0
			)

		var end_theta: float = start_radial_angle + turn_sign * abs_angle
		cursor.pos = Vector3(
			center_x + cos(end_theta) * effective_radius,
			start_pos.y + dy,
			center_z + sin(end_theta) * effective_radius
		)
		cursor.yaw += angle_rad
		return 0

	func _append_loop(
		seg: SegmentDef,
		cursor: BuilderCursor,
		samples: Array[SimTypes.TrackSampleData],
		loops: Array[SimTypes.LoopPlacementData],
		half_width: float,
		_max_bank_deg: float = 65.0
	) -> int:
		var fwd_x: float = cos(cursor.yaw)
		var fwd_z: float = sin(cursor.yaw)
		var right_x: float = -sin(cursor.yaw)
		var right_z: float = cos(cursor.yaw)
		var start_pos: Vector3 = cursor.pos

		var rad: float = seg.radius
		var effective_shift: float = maxf(seg.lateral_shift, half_width * 2.0 + 1.2)
		var steps: int = 64
		var s_start: float = cursor.s
		var fwd := Vector3(fwd_x, 0.0, fwd_z)
		var right_v := Vector3(right_x, 0.0, right_z)
		var loop_center := Vector3(
			start_pos.x + right_v.x * (effective_shift * 0.5),
			start_pos.y + rad,
			start_pos.z + right_v.z * (effective_shift * 0.5)
		)

		for i in range(steps + 1):
			if i == 0 and not samples.is_empty():
				continue
			var u: float = float(i) / float(steps)
			var phi: float = u * TAU
			var horiz_disp: float = rad * sin(phi)
			var vert_disp: float = rad * (1.0 - cos(phi))
			var lat_disp: float = effective_shift * TrackGeometry.smoothstep01(u)

			var pos := Vector3(
				start_pos.x + fwd.x * horiz_disp + right_v.x * lat_disp,
				start_pos.y + vert_disp,
				start_pos.z + fwd.z * horiz_disp + right_v.z * lat_disp
			)

			var d_horiz: float = rad * cos(phi) * TAU
			var d_vert: float = rad * sin(phi) * TAU
			var d_lat: float = effective_shift * TrackGeometry.smoothstep_deriv(u)

			var tangent := Vec3Math.safe_normalize(
				Vector3(fwd.x * d_horiz + right_v.x * d_lat, d_vert, fwd.z * d_horiz + right_v.z * d_lat),
				Vector3.UP
			)
			var inward := Vector3(-fwd.x * sin(phi), cos(phi), -fwd.z * sin(phi))
			TrackGeometry._push_sample(
				cursor, samples, half_width, pos, tangent, inward,
				0.0, false, true, 0.0
			)

		var lp := SimTypes.LoopPlacementData.new()
		lp.s_start = s_start
		lp.s_end = cursor.s
		lp.center = loop_center
		lp.radius = rad
		lp.normal_axis = right_v
		lp.tangent_entry = fwd
		lp.lateral_shift = effective_shift
		loops.append(lp)

		cursor.pos = Vector3(
			start_pos.x + right_v.x * effective_shift,
			start_pos.y,
			start_pos.z + right_v.z * effective_shift
		)
		return 0

	func _append_jump(
		seg: SegmentDef,
		cursor: BuilderCursor,
		samples: Array[SimTypes.TrackSampleData],
		_loops: Array[SimTypes.LoopPlacementData],
		half_width: float,
		_max_bank_deg: float = 65.0
	) -> int:
		var fwd_x: float = cos(cursor.yaw)
		var fwd_z: float = sin(cursor.yaw)
		var right_v := Vector3(-sin(cursor.yaw), 0.0, cos(cursor.yaw))
		var start_pos: Vector3 = cursor.pos

		var ramp_steps: int = maxi(8, int(ceil(seg.ramp_length / 0.5)))
		for i in range(ramp_steps + 1):
			if i == 0 and not samples.is_empty():
				continue
			var u: float = float(i) / float(ramp_steps)
			var h: float = u * seg.ramp_length
			var y: float = start_pos.y + seg.ramp_rise * u * u
			var dydh: float = (2.0 * seg.ramp_rise * u) / seg.ramp_length
			var pos := Vector3(start_pos.x + fwd_x * h, y, start_pos.z + fwd_z * h)
			var tangent := Vec3Math.safe_normalize(Vector3(fwd_x, dydh, fwd_z), Vector3.UP)
			var normal := Vec3Math.safe_normalize(right_v.cross(tangent), Vector3.UP)
			TrackGeometry._push_sample(cursor, samples, half_width, pos, tangent, normal, 0.0, false, false, 0.0)

		var lip_pos := Vector3(
			start_pos.x + fwd_x * seg.ramp_length,
			start_pos.y + seg.ramp_rise,
			start_pos.z + fwd_z * seg.ramp_length
		)

		var gap_steps: int = maxi(10, int(ceil(seg.gap_length / 0.55)))
		var land_start_y: float = lip_pos.y - seg.landing_drop * 0.25
		var launch_slope: float = (2.0 * seg.ramp_rise) / seg.ramp_length
		var land_entry_slope: float = (-2.0 * (seg.landing_drop * 0.75)) / seg.landing_length
		var m0: float = launch_slope * seg.gap_length
		var m1: float = land_entry_slope * seg.gap_length

		for i in range(1, gap_steps + 1):
			var u: float = float(i) / float(gap_steps)
			var h: float = u * seg.gap_length
			var u2: float = u * u
			var u3: float = u2 * u
			var h00: float = 2.0 * u3 - 3.0 * u2 + 1.0
			var h10: float = u3 - 2.0 * u2 + u
			var h01: float = -2.0 * u3 + 3.0 * u2
			var h11: float = u3 - u2
			var arc_y: float = h00 * lip_pos.y + h10 * m0 + h01 * land_start_y + h11 * m1

			var dh00: float = 6.0 * u2 - 6.0 * u
			var dh10: float = 3.0 * u2 - 4.0 * u + 1.0
			var dh01: float = -6.0 * u2 + 6.0 * u
			var dh11: float = 3.0 * u2 - 2.0 * u
			var dydh: float = (dh00 * lip_pos.y + dh10 * m0 + dh01 * land_start_y + dh11 * m1) / seg.gap_length

			var pos := Vector3(lip_pos.x + fwd_x * h, arc_y, lip_pos.z + fwd_z * h)
			var tangent := Vec3Math.safe_normalize(Vector3(fwd_x, dydh, fwd_z), Vector3.UP)
			var normal := Vec3Math.safe_normalize(right_v.cross(tangent), Vector3.UP)
			TrackGeometry._push_sample(cursor, samples, half_width, pos, tangent, normal, 0.0, true, false, 0.0)

		var land_start_pos := Vector3(
			lip_pos.x + fwd_x * seg.gap_length,
			land_start_y,
			lip_pos.z + fwd_z * seg.gap_length
		)
		var end_y: float = start_pos.y + seg.ramp_rise - seg.landing_drop
		var land_steps: int = maxi(12, int(ceil(seg.landing_length / 0.5)))

		for i in range(1, land_steps + 1):
			var u: float = float(i) / float(land_steps)
			var h: float = u * seg.landing_length
			var dy_rem: float = end_y - land_start_y
			var one_minus_u: float = 1.0 - u
			var curve: float = 1.0 - one_minus_u * one_minus_u
			var y: float = land_start_y + dy_rem * curve
			var dydh: float = (2.0 * dy_rem * one_minus_u) / seg.landing_length
			var pos := Vector3(land_start_pos.x + fwd_x * h, y, land_start_pos.z + fwd_z * h)
			var tangent := Vec3Math.safe_normalize(Vector3(fwd_x, dydh, fwd_z), Vector3.UP)
			var normal := Vec3Math.safe_normalize(right_v.cross(tangent), Vector3.UP)
			TrackGeometry._push_sample(cursor, samples, half_width, pos, tangent, normal, 0.0, false, false, 0.0)

		cursor.pos = Vector3(
			land_start_pos.x + fwd_x * seg.landing_length,
			end_y,
			land_start_pos.z + fwd_z * seg.landing_length
		)
		return 1

	func _append_kicker(
		seg: SegmentDef,
		cursor: BuilderCursor,
		samples: Array[SimTypes.TrackSampleData],
		_loops: Array[SimTypes.LoopPlacementData],
		half_width: float,
		_max_bank_deg: float = 65.0
	) -> int:
		var fwd_x: float = cos(cursor.yaw)
		var fwd_z: float = sin(cursor.yaw)
		var right_v := Vector3(-sin(cursor.yaw), 0.0, cos(cursor.yaw))
		var start_pos: Vector3 = cursor.pos

		var len_m: float = maxf(3.5, seg.length)
		var rise: float = maxf(0.2, seg.rise)
		var steps: int = maxi(10, int(ceil(len_m / 0.45)))
		var floor_spd: float = maxf(0.0, seg.stunt_floor_speed)

		for i in range(steps + 1):
			if i == 0 and not samples.is_empty():
				continue
			var u: float = float(i) / float(steps)
			var h: float = u * len_m
			var y: float = start_pos.y + rise * u * u
			var dydh: float = (2.0 * rise * u) / len_m
			var pos := Vector3(start_pos.x + fwd_x * h, y, start_pos.z + fwd_z * h)
			var tangent := Vec3Math.safe_normalize(Vector3(fwd_x, dydh, fwd_z), Vector3.UP)
			var normal := Vec3Math.safe_normalize(right_v.cross(tangent), Vector3.UP)
			TrackGeometry._push_sample(
				cursor, samples, half_width, pos, tangent, normal,
				0.0, false, false, floor_spd if (floor_spd > 0.0 and u <= 0.65) else 0.0
			)

		cursor.pos = Vector3(start_pos.x + fwd_x * len_m, start_pos.y + rise, start_pos.z + fwd_z * len_m)
		return 1


static var _seg_dispatcher: _SegmentDispatcher = null


static func _get_dispatcher() -> _SegmentDispatcher:
	if _seg_dispatcher == null:
		_seg_dispatcher = _SegmentDispatcher.new()
	return _seg_dispatcher


const HALF_PIPE_MIN_WIDTH_FACTOR: float = 2.1


static func clamp_track_width(width_meters: float = 9.8) -> float:
	return clampf(width_meters, SceneCatalogLoader.MIN_TRACK_WIDTH_M, SceneCatalogLoader.MAX_TRACK_WIDTH_M)


static func clamp_car_width(car_width_meters: float = BASE_CAR_WIDTH_M) -> float:
	return clampf(car_width_meters, SceneCatalogLoader.MIN_CAR_WIDTH_M, SceneCatalogLoader.MAX_CAR_WIDTH_M)


## Enforces runtime inner-trough width >= car_width_meters * 2.1 for half-pipe / water-chute
## tracks so micro..giant cars never clip curved side rims.
static func effective_track_width(
	width_meters: float,
	car_width_meters: float = BASE_CAR_WIDTH_M,
	track_meta: SceneCatalogLoader.TrackTypeMeta = null
) -> float:
	var w: float = clamp_track_width(width_meters)
	if track_meta != null and (track_meta.cross_section == "half-pipe" or track_meta.id == "water-chute"):
		var car_w: float = clamp_car_width(car_width_meters)
		w = clamp_track_width(maxf(w, car_w * HALF_PIPE_MIN_WIDTH_FACTOR))
	return w


static func car_scale_for_width(car_width_meters: float = BASE_CAR_WIDTH_M) -> float:
	return clampf(car_width_meters / BASE_CAR_WIDTH_M, 0.5, 2.6)


static func default_start_gate_s_for_width(width_meters: float) -> float:
	if width_meters <= 1.8:
		return 27.6
	if width_meters <= 3.5:
		return 15.4
	return 12.6


static func smoothstep01(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func smoothstep_deriv(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return 6.0 * x * (1.0 - x)


## Quintic C2 smoothstep (zero first and second derivatives at endpoints) to avoid
## vertical acceleration kinks on wide banked-deck transitions.
static func smootherstep01(t: float) -> float:
	var x: float = clampf(t, 0.0, 1.0)
	return x * x * x * (x * (x * 6.0 - 15.0) + 10.0)


## Applies C2 binomial smoothing to sample bank angles across segment seams
## (skipping loops and gaps) and rebuilds sample normals/rights from the smoothed bank.
static func smooth_bank_angles(
	samples: Array[SimTypes.TrackSampleData],
	is_closed_loop: bool = false,
	passes: int = 32
) -> void:
	var n: int = samples.size()
	if n < 3 or passes <= 0:
		return
	var has_dup_seam: bool = is_closed_loop and samples[0].pos.distance_squared_to(samples[n - 1].pos) < 0.09
	var ring_n: int = (n - 1) if has_dup_seam else n
	if ring_n < 3:
		return
	var has_bank: bool = false
	var banks := PackedFloat32Array()
	var scratch := PackedFloat32Array()
	banks.resize(ring_n)
	scratch.resize(ring_n)
	for i in range(ring_n):
		var b: float = samples[i].bank_angle
		banks[i] = b
		if absf(b) > 1e-4:
			has_bank = true
	if not has_bank:
		return

	for _p in range(passes):
		for i in range(ring_n):
			var cur := samples[i]
			if cur.is_gap or cur.is_loop:
				scratch[i] = 0.0
				continue
			var prev_i: int = (i - 1 + ring_n) % ring_n if is_closed_loop else maxi(0, i - 1)
			var next_i: int = (i + 1) % ring_n if is_closed_loop else mini(ring_n - 1, i + 1)
			var prev_b: float = banks[i] if (samples[prev_i].is_gap or samples[prev_i].is_loop) else banks[prev_i]
			var next_b: float = banks[i] if (samples[next_i].is_gap or samples[next_i].is_loop) else banks[next_i]
			scratch[i] = prev_b * 0.25 + banks[i] * 0.5 + next_b * 0.25
		for i in range(ring_n):
			banks[i] = scratch[i]

	for i in range(n):
		var smp := samples[i]
		if smp.is_gap or smp.is_loop:
			continue
		var bank: float = banks[0] if (has_dup_seam and i == n - 1) else banks[i % ring_n]
		if absf(bank) <= 1e-4:
			bank = 0.0
		smp.bank_angle = bank
		var flat_right := Vec3Math.safe_normalize(Vector3(-smp.tangent.z, 0.0, smp.tangent.x), Vector3.RIGHT)
		var base_up := Vec3Math.safe_normalize(flat_right.cross(smp.tangent), Vector3.UP)
		if bank != 0.0:
			smp.normal = rotate_around_axis(base_up, smp.tangent, -bank)
			smp.right = Vec3Math.safe_normalize(smp.tangent.cross(smp.normal), Vector3.RIGHT)
		else:
			smp.normal = base_up
			smp.right = flat_right


static func rotate_around_axis(v: Vector3, axis: Vector3, angle: float) -> Vector3:
	var c: float = cos(angle)
	var s: float = sin(angle)
	var k_dot_v: float = axis.dot(v)
	var k_cross_v: Vector3 = axis.cross(v)
	return v * c + k_cross_v * s + axis * k_dot_v * (1.0 - c)


## Clamps a requested turn angle so open sprint/endless tracks keep forward heading
## within [-max_abs_yaw_deg, +max_abs_yaw_deg] and never twist back onto themselves.
static func clamp_turn_angle_for_heading(
	current_yaw_deg: float,
	turn_dir: float,
	desired_abs_deg: float,
	max_abs_yaw_deg: float = MAX_OPEN_YAW_DEG,
	min_abs_deg: float = 18.0
) -> float:
	var dir: float = 1.0 if turn_dir >= 0.0 else -1.0
	var headroom: float = (max_abs_yaw_deg - current_yaw_deg) if dir > 0.0 else (current_yaw_deg + max_abs_yaw_deg)
	if headroom < min_abs_deg:
		dir = -dir
		headroom = (max_abs_yaw_deg - current_yaw_deg) if dir > 0.0 else (current_yaw_deg + max_abs_yaw_deg)
	if headroom < 1.0:
		return 0.0
	return dir * minf(absf(desired_abs_deg), headroom)


static func _segment_length(seg: SegmentDef) -> float:
	if seg.kind == "straight":
		return sqrt(seg.length * seg.length + seg.delta_y * seg.delta_y)
	if seg.kind == "turn":
		var arc: float = (seg.radius * absf(seg.angle_deg) * PI) / 180.0
		return sqrt(arc * arc + seg.delta_y * seg.delta_y)
	if seg.kind == "loop":
		return TAU * seg.radius
	if seg.kind == "kicker":
		return sqrt(seg.length * seg.length + seg.rise * seg.rise)
	return seg.ramp_length + seg.gap_length + seg.landing_length


static func _push_sample(
	cursor: BuilderCursor,
	samples: Array[SimTypes.TrackSampleData],
	half_width: float,
	pos: Vector3,
	tangent_raw: Vector3,
	normal_raw: Vector3,
	bank_angle: float,
	is_gap: bool,
	is_loop: bool,
	stunt_floor_speed: float
) -> void:
	var tangent := Vec3Math.safe_normalize(tangent_raw, Vector3.UP)
	var n_proj: Vector3 = normal_raw - tangent * normal_raw.dot(tangent)
	var normal := Vec3Math.safe_normalize(n_proj, Vector3.UP)
	var right := Vec3Math.safe_normalize(tangent.cross(normal), Vector3.RIGHT)

	if not samples.is_empty():
		var prev := samples[samples.size() - 1]
		var ds: float = (pos - prev.pos).length()
		if ds < 1e-4:
			return
		cursor.s += ds

	var smp := SimTypes.TrackSampleData.new()
	smp.s = cursor.s
	smp.pos = pos
	smp.tangent = tangent
	smp.normal = normal
	smp.right = right
	smp.curvature_normal = 0.0
	smp.curvature_lateral = 0.0
	smp.bank_angle = bank_angle
	smp.half_width = half_width
	smp.is_gap = is_gap
	smp.is_loop = is_loop
	smp.stunt_floor_speed = stunt_floor_speed
	smp.segment_index = cursor.segment_index
	samples.append(smp)


static func append_segments_to_arrays(
	cursor: BuilderCursor,
	segments: Array[SegmentDef],
	samples: Array[SimTypes.TrackSampleData],
	loops: Array[SimTypes.LoopPlacementData],
	half_width: float = 1.4,
	max_bank_deg: float = 65.0
) -> int:
	var jumps_added: int = 0
	var dispatcher := _get_dispatcher()
	for seg in segments:
		jumps_added += dispatcher.dispatch(seg, cursor, samples, loops, half_width, max_bank_deg)
		cursor.segment_index += 1
	return jumps_added


static func recompute_curvatures(
	samples: Array[SimTypes.TrackSampleData],
	from_index: int = 0,
	is_closed_loop: bool = false
) -> void:
	var start: int = maxi(0, from_index)
	var count: int = samples.size()
	if count < 2:
		return
	var total_len: float = samples[count - 1].s
	var has_dup_seam: bool = (
		is_closed_loop
		and count >= 3
		and samples[0].pos.distance_squared_to(samples[count - 1].pos) < 0.09
	)
	for i in range(start, count):
		var cur := samples[i]
		var prev_idx: int = maxi(0, i - 1)
		var next_idx: int = mini(count - 1, i + 1)
		var wrapped_ds: float = -1.0

		if is_closed_loop and count >= 3:
			if i == 0:
				prev_idx = (count - 2) if has_dup_seam else (count - 1)
				next_idx = 1
				wrapped_ds = (total_len - samples[prev_idx].s) + (samples[next_idx].s - samples[0].s)
			elif i == count - 1:
				prev_idx = count - 2
				next_idx = 1 if has_dup_seam else 0
				wrapped_ds = (samples[count - 1].s - samples[prev_idx].s) + (samples[next_idx].s - samples[0].s)

		if not cur.is_gap:
			if i > 0 and samples[i - 1].is_gap:
				prev_idx = i
				wrapped_ds = -1.0
			if i < count - 1 and samples[i + 1].is_gap:
				next_idx = i
				wrapped_ds = -1.0
		if prev_idx == next_idx:
			cur.curvature_normal = 0.0
			cur.curvature_lateral = 0.0
			continue
		var prev := samples[prev_idx]
		var next := samples[next_idx]
		var ds: float = maxf(1e-4, wrapped_ds if wrapped_ds > 0.0 else (next.s - prev.s))
		var d_t: Vector3 = (next.tangent - prev.tangent) / ds
		cur.curvature_normal = d_t.dot(cur.normal)
		cur.curvature_lateral = d_t.dot(cur.right)


static func build_course_chunks(course: SimTypes.TrackCourseData) -> Array[SimTypes.TrackChunkSliceData]:
	var result: Array[SimTypes.TrackChunkSliceData] = []
	var total_samples: int = course.samples.size()
	if total_samples < 2:
		return result

	var start_idx: int = 0
	var chunk_id: int = 0
	var l_cursor: int = 0
	var loop_count: int = course.loops.size()

	while start_idx < total_samples - 1:
		var s_start: float = course.samples[start_idx].s
		var target_s_end: float = s_start + STATIC_CHUNK_LENGTH_M
		var end_idx: int = start_idx + 1
		while end_idx < total_samples - 1 and course.samples[end_idx].s < target_s_end:
			end_idx += 1
		var is_last_chunk: bool = end_idx >= total_samples - 1
		var s_end: float = course.total_length if is_last_chunk else course.samples[end_idx].s

		var l_start: int = l_cursor
		while l_cursor < loop_count:
			var l_s: float = course.loops[l_cursor].s_start
			if is_last_chunk:
				if l_s > s_end:
					break
			elif l_s >= s_end:
				break
			l_cursor += 1
		var l_end: int = l_cursor

		var slice := SimTypes.TrackChunkSliceData.new()
		slice.id = chunk_id
		slice.s_start = s_start
		slice.s_end = s_end
		slice.sample_start_index = start_idx
		slice.sample_end_index = end_idx
		slice.loop_start_index = l_start
		slice.loop_end_index = l_end
		result.append(slice)
		chunk_id += 1

		if is_last_chunk:
			break
		start_idx = end_idx

	return result


static func get_chunks(course: SimTypes.TrackCourseData) -> Array[SimTypes.TrackChunkSliceData]:
	if course == null:
		return []
	if course is CourseData:
		return (course as CourseData).chunks
	if course.has_meta("chunks"):
		var meta_val = course.get_meta("chunks")
		if meta_val is Array:
			var typed_arr: Array[SimTypes.TrackChunkSliceData] = []
			for item in meta_val:
				if item is SimTypes.TrackChunkSliceData:
					typed_arr.append(item)
			return typed_arr
	return []


static func set_chunks(course: SimTypes.TrackCourseData, chunks: Array[SimTypes.TrackChunkSliceData]) -> void:
	if course == null:
		return
	if course is CourseData:
		(course as CourseData).chunks = chunks
		return
	course.set_meta("chunks", chunks)


static func build_course_from_segments(cfg: CourseBuildConfig) -> CourseData:
	var width_m: float = clamp_track_width(cfg.width_meters)
	var half_width: float = width_m * 0.5
	var course := CourseData.new()

	var cursor := BuilderCursor.new()
	cursor.pos = cfg.start_pos
	cursor.yaw = deg_to_rad(cfg.start_yaw_deg)
	cursor.s = 0.0
	cursor.segment_index = 0

	var jump_count: int = append_segments_to_arrays(
		cursor, cfg.segments, course.samples, course.loops, half_width, cfg.max_bank_deg
	)
	if course.samples.is_empty():
		return course

	var end_sample := course.samples[course.samples.size() - 1]
	var min_sample_y: float = INF
	for smp in course.samples:
		min_sample_y = minf(min_sample_y, smp.pos.y)
	var shift_y: float = maxf(cfg.finale_lip_y - end_sample.pos.y, TRACK_MIN_ELEVATION - min_sample_y)

	for smp in course.samples:
		smp.pos.y += shift_y
	for lp in course.loops:
		lp.center.y += shift_y

	smooth_bank_angles(course.samples, false, 48)
	recompute_curvatures(course.samples, 0)

	var total_len: float = course.samples[course.samples.size() - 1].s
	course.checkpoints.clear()
	course.checkpoints.append(total_len * 0.25)
	course.checkpoints.append(total_len * 0.5)
	course.checkpoints.append(total_len * 0.75)
	course.checkpoints.append(total_len)

	var final_sample := course.samples[course.samples.size() - 1]
	var entry_fwd := Vec3Math.safe_normalize(
		Vector3(final_sample.tangent.x, 0.0, final_sample.tangent.z),
		Vector3.RIGHT
	)
	var splash_dist: float = 7.4
	if final_sample.tangent.y > 0.06 or final_sample.pos.y > OCEAN_CHUTE_LIP_Y + 0.8:
		var v_est: float = 22.0
		var g_est: float = 19.0
		var horiz_comp: float = maxf(0.35, Vector2(final_sample.tangent.x, final_sample.tangent.z).length())
		var vy: float = v_est * final_sample.tangent.y
		var vx: float = v_est * horiz_comp
		var h: float = maxf(1.5, final_sample.pos.y)
		var t_flight: float = (vy + sqrt(vy * vy + 2.0 * g_est * h)) / g_est
		splash_dist = clampf(vx * t_flight * 0.85, 8.5, 34.0)

	var splash := SimTypes.OceanSplashZoneData.new()
	splash.center = Vector3(
		final_sample.pos.x + entry_fwd.x * splash_dist,
		0.0,
		final_sample.pos.z + entry_fwd.z * splash_dist
	)
	splash.radius = maxf(11.5, maxf(half_width + 8.5, splash_dist * 0.42))
	splash.water_level = 0.0
	splash.entry_forward = entry_fwd

	var default_gate_s: float = default_start_gate_s_for_width(width_m)

	course.id = cfg.id
	course.name = cfg.name
	course.subtitle = cfg.subtitle
	course.difficulty = cfg.difficulty
	course.par_time_sec = cfg.par_time_sec
	course.total_length = total_len
	course.track_type_id = cfg.track_type_id
	course.track_width_meters = width_m
	course.track_half_width = half_width
	course.rail_height_meters = clampf(cfg.rail_height_meters, SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
	course.ceiling_height_meters = maxf(0.0, cfg.ceiling_height_meters)
	course.car_width_meters = clamp_car_width(cfg.car_width_meters)
	course.start_gate_s = cfg.start_gate_s if cfg.start_gate_s >= 0.0 else default_gate_s
	course.start_elevation = course.samples[0].pos.y
	course.loop_count = course.loops.size()
	course.jump_count = jump_count
	course.splash_zone = splash
	course.seed = cfg.seed
	course.is_procedural = cfg.is_procedural
	course.chunks = build_course_chunks(course)
	return course


## Smoothly flares the final `flare_length` meters of a course from 1.0x up to
## `end_width_multiplier`x using a C1 smoothstep curve so finish decks/podiums blend seamlessly.
static func apply_end_width_flare(
	course: SimTypes.TrackCourseData,
	end_width_multiplier: float,
	flare_length: float
) -> void:
	if course == null or course.samples.is_empty():
		return
	if end_width_multiplier <= 1.01 or flare_length <= 0.5:
		return
	var base_hw: float = course.track_half_width
	var s_end: float = course.total_length
	var s_start: float = maxf(0.0, s_end - flare_length)
	var span: float = maxf(0.5, s_end - s_start)
	for i in range(course.samples.size() - 1, -1, -1):
		var smp: SimTypes.TrackSampleData = course.samples[i]
		if smp.s < s_start:
			break
		var u: float = clampf((smp.s - s_start) / span, 0.0, 1.0)
		var smooth: float = u * u * (3.0 - 2.0 * u)
		smp.half_width = base_hw * lerpf(1.0, end_width_multiplier, smooth)


static func copy_sample_into(src: SimTypes.TrackSampleData, dst: SimTypes.TrackSampleData) -> void:
	dst.s = src.s
	dst.pos = src.pos
	dst.tangent = src.tangent
	dst.normal = src.normal
	dst.right = src.right
	dst.curvature_normal = src.curvature_normal
	dst.curvature_lateral = src.curvature_lateral
	dst.bank_angle = src.bank_angle
	dst.half_width = src.half_width
	dst.width_offset = src.width_offset
	dst.is_gap = src.is_gap
	dst.is_loop = src.is_loop
	dst.stunt_floor_speed = src.stunt_floor_speed
	dst.left_guard_intensity = src.left_guard_intensity
	dst.right_guard_intensity = src.right_guard_intensity
	dst.segment_index = src.segment_index


static func sample_track_scalars_at_s_into(
	course: SimTypes.TrackCourseData,
	s_input: float,
	out_sample: SimTypes.TrackSampleData
) -> SimTypes.TrackSampleData:
	var samples := course.samples
	var n: int = samples.size()
	if n == 0:
		push_error("TrackGeometry.sample_track_scalars_at_s_into: Course has no samples")
		return out_sample

	var s: float
	if course.is_closed_loop and course.total_length > 1e-4:
		s = fposmod(s_input, course.total_length)
	else:
		s = clampf(s_input, samples[0].s, course.total_length)
	if s <= samples[0].s:
		var s0 := samples[0]
		out_sample.s = s0.s
		out_sample.curvature_normal = s0.curvature_normal
		out_sample.curvature_lateral = s0.curvature_lateral
		out_sample.bank_angle = s0.bank_angle
		out_sample.half_width = s0.half_width
		out_sample.width_offset = s0.width_offset
		out_sample.is_gap = s0.is_gap
		out_sample.is_loop = s0.is_loop
		out_sample.stunt_floor_speed = s0.stunt_floor_speed
		out_sample.segment_index = s0.segment_index
		return out_sample
	if s >= samples[n - 1].s:
		var sn := samples[n - 1]
		out_sample.s = sn.s
		out_sample.curvature_normal = sn.curvature_normal
		out_sample.curvature_lateral = sn.curvature_lateral
		out_sample.bank_angle = sn.bank_angle
		out_sample.half_width = sn.half_width
		out_sample.width_offset = sn.width_offset
		out_sample.is_gap = sn.is_gap
		out_sample.is_loop = sn.is_loop
		out_sample.stunt_floor_speed = sn.stunt_floor_speed
		out_sample.segment_index = sn.segment_index
		return out_sample

	var lo: int = 0
	var hi: int = n - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if samples[mid].s <= s:
			lo = mid
		else:
			hi = mid

	var a := samples[lo]
	var b := samples[hi]
	var span: float = maxf(1e-6, b.s - a.s)
	var t: float = (s - a.s) / span

	out_sample.s = s
	out_sample.curvature_normal = lerpf(a.curvature_normal, b.curvature_normal, t)
	out_sample.curvature_lateral = lerpf(a.curvature_lateral, b.curvature_lateral, t)
	out_sample.bank_angle = lerpf(a.bank_angle, b.bank_angle, t)
	out_sample.half_width = lerpf(a.half_width, b.half_width, t)
	out_sample.width_offset = lerpf(a.width_offset, b.width_offset, t)
	out_sample.is_gap = a.is_gap if t < 0.5 else b.is_gap
	out_sample.is_loop = a.is_loop or b.is_loop
	out_sample.stunt_floor_speed = maxf(a.stunt_floor_speed, b.stunt_floor_speed)
	out_sample.segment_index = a.segment_index
	return out_sample


static func sample_track_at_s_into(
	course: SimTypes.TrackCourseData,
	s_input: float,
	out_sample: SimTypes.TrackSampleData
) -> SimTypes.TrackSampleData:
	var samples := course.samples
	var n: int = samples.size()
	if n == 0:
		push_error("TrackGeometry.sample_track_at_s: Course has no samples")
		return out_sample

	var s: float
	if course.is_closed_loop and course.total_length > 1e-4:
		s = fposmod(s_input, course.total_length)
	else:
		s = clampf(s_input, samples[0].s, course.total_length)
	if s <= samples[0].s:
		copy_sample_into(samples[0], out_sample)
		return out_sample
	if s >= samples[n - 1].s:
		copy_sample_into(samples[n - 1], out_sample)
		return out_sample

	var lo: int = 0
	var hi: int = n - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if samples[mid].s <= s:
			lo = mid
		else:
			hi = mid

	var a := samples[lo]
	var b := samples[hi]
	var span: float = maxf(1e-6, b.s - a.s)
	var t: float = (s - a.s) / span

	var tangent := Vec3Math.safe_normalize(a.tangent.lerp(b.tangent, t), Vector3.FORWARD)
	var normal_raw: Vector3 = a.normal.lerp(b.normal, t)
	var normal := Vec3Math.safe_normalize(normal_raw - tangent * normal_raw.dot(tangent), Vector3.UP)
	var right := Vec3Math.safe_normalize(tangent.cross(normal), Vector3.RIGHT)

	out_sample.s = s
	out_sample.pos = a.pos.lerp(b.pos, t)
	out_sample.tangent = tangent
	out_sample.normal = normal
	out_sample.right = right
	out_sample.curvature_normal = lerpf(a.curvature_normal, b.curvature_normal, t)
	out_sample.curvature_lateral = lerpf(a.curvature_lateral, b.curvature_lateral, t)
	out_sample.bank_angle = lerpf(a.bank_angle, b.bank_angle, t)
	out_sample.half_width = lerpf(a.half_width, b.half_width, t)
	out_sample.width_offset = lerpf(a.width_offset, b.width_offset, t)
	out_sample.is_gap = a.is_gap if t < 0.5 else b.is_gap
	out_sample.is_loop = a.is_loop or b.is_loop
	out_sample.stunt_floor_speed = maxf(a.stunt_floor_speed, b.stunt_floor_speed)
	out_sample.segment_index = a.segment_index
	return out_sample


static func sample_track_at_s(course: SimTypes.TrackCourseData, s_input: float) -> SimTypes.TrackSampleData:
	var samples := course.samples
	var n: int = samples.size()
	if n == 0:
		push_error("TrackGeometry.sample_track_at_s: Course has no samples")
		return SimTypes.TrackSampleData.new()

	var s: float
	if course.is_closed_loop and course.total_length > 1e-4:
		s = fposmod(s_input, course.total_length)
	else:
		s = clampf(s_input, samples[0].s, course.total_length)
	if s <= samples[0].s:
		return samples[0]
	if s >= samples[n - 1].s:
		return samples[n - 1]

	return sample_track_at_s_into(course, s, SimTypes.TrackSampleData.new())


static func world_point_on_track(
	sample: SimTypes.TrackSampleData,
	lateral: float,
	normal_offset: float = 0.0
) -> Vector3:
	return sample.pos + sample.right * lateral + sample.normal * normal_offset


static func compute_track_rail_geometry_into(
	sample: SimTypes.TrackSampleData,
	rail_height: float,
	out_geo: TrackRailGeometry
) -> TrackRailGeometry:
	var hw: float = sample.half_width
	var off: float = sample.width_offset
	var wall_h: float = clampf(rail_height, SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
	var raw_bank: float = 0.0 if sample.is_loop else sample.bank_angle
	var bank_angle: float = clampf(raw_bank, -0.78, 0.78)
	var cos_b: float = cos(bank_angle)
	var sin_b: float = sin(bank_angle)
	var tan_b: float = sin_b / maxf(0.55, cos_b)

	var flat_up: Vector3 = sample.normal
	var flat_right: Vector3 = sample.right
	if absf(bank_angle) >= 1e-5:
		flat_up = sample.normal * cos_b + sample.right * sin_b
		flat_right = sample.right * cos_b - sample.normal * sin_b

	var left_x: float = off - hw
	var right_x: float = off + hw
	var left_floor_y: float = left_x * tan_b
	var right_floor_y: float = right_x * tan_b
	var left_top_y: float = left_floor_y + wall_h
	var right_top_y: float = right_floor_y + wall_h

	out_geo.bank_angle = bank_angle
	out_geo.flat_right = flat_right
	out_geo.flat_up = flat_up
	out_geo.floor_half_width = hw / maxf(0.55, cos_b)
	out_geo.left_wall_x = left_x
	out_geo.right_wall_x = right_x
	out_geo.left_floor_y = left_floor_y
	out_geo.right_floor_y = right_floor_y
	out_geo.left_top_y = left_top_y
	out_geo.right_top_y = right_top_y
	out_geo.left_wall_height = left_top_y - left_floor_y
	out_geo.right_wall_height = right_top_y - right_floor_y
	out_geo._half_width = hw
	out_geo._width_offset = off
	out_geo._cos_b = cos_b
	out_geo._sin_b = sin_b
	return out_geo


static func compute_track_rail_geometry(sample: SimTypes.TrackSampleData, rail_height: float) -> TrackRailGeometry:
	return compute_track_rail_geometry_into(sample, rail_height, TrackRailGeometry.new())


## Computes inner lateral clamp bounds Vector2(min_lat_left, max_lat_right) matching the
## rendered wall geometry on both flat and banked/narrowed sections, populating out_geo.
static func compute_lateral_bounds_into(
	sample: SimTypes.TrackSampleData,
	rail_height: float,
	body_half_width: float,
	out_geo: TrackRailGeometry
) -> Vector2:
	if not sample.is_loop and absf(sample.bank_angle) >= 1e-5:
		compute_track_rail_geometry_into(sample, rail_height, out_geo)
		return Vector2(
			out_geo.min_lat_for_body(body_half_width),
			out_geo.max_lat_for_body(body_half_width)
		)
	var hw: float = sample.half_width
	var off: float = sample.width_offset
	var wall_h: float = clampf(rail_height, SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
	out_geo.bank_angle = 0.0
	out_geo.flat_up = sample.normal
	out_geo.flat_right = sample.right
	out_geo.left_wall_x = off - hw
	out_geo.right_wall_x = off + hw
	out_geo.left_wall_height = wall_h
	out_geo.right_wall_height = wall_h
	out_geo._half_width = hw
	out_geo._width_offset = off
	return Vector2(
		minf(off - 0.06, off - hw + body_half_width),
		maxf(off + 0.06, off + hw - body_half_width)
	)
