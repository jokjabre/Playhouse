class_name Wheel3DDriver extends RefCounted
## Physics-coupled AI driver for Wheel3DPhysics.
## Outputs ONLY real driver controls: steer (-1..1), throttle (0..1), brake (0..1), reverse (0..1).
## Features:
## - Curvature & bank-angle aware lookahead speed planning (brakes BEFORE tight turns).
## - Speed-proportional pure-pursuit steering with slip-angle and yaw-rate counter-steer damping.
## - Traction-aware throttle modulation when tire slip exceeds grip peak.
## - Real pursuit/evader tactics (closing-time intercept, side-shunt angles, backoff on overshoot).
## - Authentic reverse-and-turn-out recovery when stalled or pointing backward against a rail.

const MANEUVER_CRUISE: int = 0
const MANEUVER_INTERCEPT: int = 1
const MANEUVER_SIDE_SHUNT: int = 2
const MANEUVER_BACKOFF: int = 3
const MANEUVER_EVADE: int = 4
const MANEUVER_RECOVER: int = 5

var evader_aggression: float = 1.0
var cop_aggression: float = 1.0

var _smp_near: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _smp_look: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _smp_scan: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _rail_geo: TrackGeometry.TrackRailGeometry = TrackGeometry.TrackRailGeometry.new()


func drive_all(
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	cfg: Wheel3DConfig,
	race_time: float,
	dt: float
) -> void:
	var n: int = mini(bodies.size(), racers.size())
	for i in range(n):
		var body: Wheel3DBody = bodies[i]
		var r := racers[i] as StartingGrid.GridRacerState
		if body == null or r == null or body.eliminated or body.respawning:
			continue
		_drive_one(i, body, r, bodies, racers, course, cfg, race_time, dt)


func _drive_one(
	idx: int,
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	cfg: Wheel3DConfig,
	race_time: float,
	dt: float
) -> void:
	var b := body.get_basis()
	var fwd_spd: float = body.vel.dot(b.z)
	var spd: float = body.vel.length()

	RigidBody.sample_track_fast_into(course, body.track_s, _smp_near, body.track_hint_lo)
	TrackGeometry.compute_track_rail_geometry_into(_smp_near, course.rail_height_meters, _rail_geo)
	var heading_dot: float = b.z.dot(_smp_near.tangent)

	var half_w: float = maxf(1.2, _rail_geo.floor_half_width - 0.85)
	var center_off: float = _smp_near.width_offset / maxf(0.55, cos(_rail_geo.bank_angle))
	var lat_from_center: float = body.track_lateral - center_off
	var nose_into_wall_side: float = b.z.dot(_smp_near.right) * signf(lat_from_center)
	var near_wall: bool = absf(lat_from_center) > half_w * 0.62

	# 1. Stall / facing-wrong-way detection & wall-aware 3-point-turn recovery
	if body.reverse_recovery_timer > 0.0:
		body.reverse_recovery_timer -= dt
		body.ai_maneuver = MANEUVER_RECOVER
		var rear_near_wall: bool = near_wall and nose_into_wall_side < -0.22
		if heading_dot > 0.35 or rear_near_wall:
			body.reverse_recovery_timer = 0.0
		else:
			body.input_throttle = 0.0
			body.input_brake = 0.0
			body.input_reverse = 0.90
			body.input_steer = body.reverse_recovery_steer
			return

	var facing_into_wall: bool = near_wall and nose_into_wall_side > 0.18 and spd < 4.2
	var stuck_slow: bool = body.grounded_wheels > 0 and spd < 1.8 and (heading_dot < 0.30 or body.stall_timer > 0.7)
	var facing_wrong_way: bool = body.grounded_wheels > 0 and heading_dot < -0.15 and fwd_spd < 5.0
	if stuck_slow or facing_into_wall:
		body.stall_timer += dt * (2.0 if facing_into_wall else 1.0)
		body.is_stalled = true
		if body.stall_timer > 0.55:
			body.reverse_recovery_timer = 0.85
			body.reverse_recovery_steer = _compute_reverse_recovery_steer(b, _smp_near, lat_from_center, half_w)
			body.stall_timer = 0.0
			return
	elif facing_wrong_way:
		body.stall_timer += dt * 1.8
		if body.stall_timer > 0.38:
			body.reverse_recovery_timer = 0.90
			body.reverse_recovery_steer = _compute_reverse_recovery_steer(b, _smp_near, lat_from_center, half_w)
			body.stall_timer = 0.0
			return
	else:
		body.stall_timer = maxf(0.0, body.stall_timer - dt * 1.5)
		body.is_stalled = false

	# 2. Tactical target lane & speed multiplier (no artificial physics forces!)
	var lane_goal: float = center_off
	var pace_mult: float = 1.0
	var maneuver: int = MANEUVER_CRUISE

	if body.prev_on_loop:
		lane_goal = center_off
		pace_mult = 1.12
		maneuver = MANEUVER_CRUISE
	elif r.role_id == "pursuer":
		var p_res := _plan_pursuer(idx, body, r, bodies, racers, course, half_w, center_off)
		lane_goal = p_res[0]
		pace_mult = p_res[1]
		maneuver = int(p_res[2])
	elif r.role_id == "evader":
		var e_res := _plan_evader(idx, body, r, bodies, racers, course, half_w, center_off, race_time)
		lane_goal = e_res[0]
		pace_mult = e_res[1]
		maneuver = int(e_res[2])
	else:
		var r_res := _plan_racer(idx, body, bodies, course, half_w, center_off, race_time, dt)
		lane_goal = r_res[0]
		pace_mult = r_res[1]
		maneuver = int(r_res[2])

	body.ai_maneuver = maneuver
	body.ai_target_lat = lerpf(body.ai_target_lat, clampf(lane_goal, center_off - half_w, center_off + half_w), clampf(dt * 3.0, 0.0, 1.0))

	# 3. Lookahead curvature & vertical-loop speed planner
	var target_speed: float = _compute_safe_target_speed(body, course, cfg, pace_mult)
	body.ai_desired_speed = target_speed

	# 4. Pure-pursuit steering with curvature feedforward, slip deadzone, and yaw damping
	var lookahead_dist: float = clampf(5.5 + maxf(0.0, fwd_spd) * 0.42, 5.5, 16.0)
	var look_s: float = body.track_s + lookahead_dist
	if course.is_closed_loop and course.total_length > 1e-4:
		look_s = fposmod(look_s, course.total_length)
	else:
		look_s = minf(look_s, maxf(1.0, course.total_length - 1.0))
	RigidBody.sample_track_fast_into(course, look_s, _smp_look, body.track_hint_lo)
	TrackGeometry.compute_track_rail_geometry_into(_smp_look, course.rail_height_meters, _rail_geo)
	var target_world: Vector3 = _smp_look.pos + _smp_look.right * body.ai_target_lat + _smp_look.normal * 0.15

	var to_target_local: Vector3 = b.transposed() * (target_world - body.pos)
	# Remember: local +X is LEFT, local -X is RIGHT, local +Z is FORWARD.
	# So positive steer (turn RIGHT) corresponds to negative x.
	var bearing_right: float = atan2(-to_target_local.x, maxf(0.5, to_target_local.z))

	# Deadzone small exit sway so cars stay planted straightening out of corners,
	# while still counter-steering decisively on genuine slides or bumps.
	var v_local: Vector3 = b.transposed() * body.vel
	var slip_right: float = atan2(-v_local.x, maxf(3.0, absf(v_local.z)))
	var abs_slip: float = absf(slip_right)
	var slip_eff: float = signf(slip_right) * maxf(0.0, abs_slip - 0.045)
	var yaw_rate_right: float = -body.ang_vel.dot(b.y)
	var steer_gain: float = clampf(1.55 / (1.0 + maxf(0.0, fwd_spd) * 0.028), 0.78, 1.55)
	var ff_steer: float = clampf(atan(_smp_look.curvature_lateral * 0.85), -0.35, 0.35)
	var steer_raw: float = (
		bearing_right * steer_gain
		+ ff_steer
		+ slip_eff * 0.36
		- yaw_rate_right * 0.145
	)
	var desired_steer: float = clampf(steer_raw / Wheel3DBody.MAX_STEER_RAD, -1.0, 1.0)
	var max_steer_step: float = 5.2 * dt
	body.input_steer = move_toward(body.input_steer, desired_steer, max_steer_step)

	# 5. Speed controller + traction-aware throttle modulation
	var spd_err: float = target_speed - fwd_spd
	var throttle_cmd: float = 0.0
	var brake_cmd: float = 0.0
	if spd_err >= -0.6:
		throttle_cmd = clampf(0.35 + spd_err * 0.24, 0.0, 1.0)
		# Feather throttle slightly when slipping beyond grip peak (helps rear tires hook up)
		var excess_slip: float = maxf(0.0, body.peak_slip_rad - 0.19)
		if excess_slip > 0.0:
			throttle_cmd *= clampf(1.0 - excess_slip * 1.45, 0.35, 1.0)
		# Lift gently if steering hard into a sharp slide
		if absf(body.input_steer) > 0.78 and body.peak_slip_rad > 0.24:
			throttle_cmd *= 0.65
	else:
		brake_cmd = clampf((-spd_err - 0.6) * 0.22, 0.0, 1.0)
		throttle_cmd = 0.0

	body.input_throttle = lerpf(body.input_throttle, throttle_cmd, clampf(dt * 10.0, 0.0, 1.0))
	body.input_brake = lerpf(body.input_brake, brake_cmd, clampf(dt * 12.0, 0.0, 1.0))
	body.input_reverse = 0.0


func _compute_safe_target_speed(
	body: Wheel3DBody,
	course: SimTypes.TrackCourseData,
	cfg: Wheel3DConfig,
	pace_mult: float
) -> float:
	var base_max: float = body.max_engine_speed * clampf(pace_mult, 0.55, 1.15)
	var mu_eff: float = maxf(0.35, cfg.tire_grip * body.chassis_grip_mult * 0.88)
	var grav: float = maxf(4.0, cfg.gravity)
	var decel_plan: float = maxf(4.5, body.base_brake_decel * cfg.brake_power * 0.52)
	var best_cap: float = base_max
	var loop_upcoming: bool = false

	# Scan 4m..42m ahead for curvature limits AND vertical loops (need speed for loops!)
	var scan_dists: Array[float] = [4.0, 9.0, 15.0, 22.0, 30.0, 40.0]
	for d in scan_dists:
		var s_q: float = body.track_s + d
		if course.is_closed_loop and course.total_length > 1e-4:
			s_q = fposmod(s_q, course.total_length)
		else:
			s_q = minf(s_q, maxf(1.0, course.total_length - 1.0))
		RigidBody.sample_track_fast_into(course, s_q, _smp_scan, body.track_hint_lo)

		if _smp_scan.is_loop:
			loop_upcoming = true
			continue

		var kappa: float = absf(_smp_scan.curvature_lateral)
		if kappa > 0.012:
			# Signed banking assistance from actual deck slant (+ banked inward, - off-camber outward)
			var turn_sign: float = signf(_smp_scan.curvature_lateral)
			var grav_assist: float = -grav * _smp_scan.right.y * turn_sign
			var a_lat_cap: float = maxf(grav * 0.28, grav * mu_eff + grav_assist)
			var v_turn: float = sqrt(a_lat_cap / kappa)
			# Kinematics: v_now <= sqrt(v_turn^2 + 2 * a_brake * d)
			var v_entry: float = sqrt(v_turn * v_turn + 2.0 * decel_plan * maxf(0.0, d - 2.0))
			if v_entry < best_cap:
				best_cap = v_entry

	if loop_upcoming or body.prev_on_loop:
		# Pure physics energy requirement: clear a ~10m radius vertical loop with headroom
		var min_loop_entry: float = sqrt(maxf(4.0, cfg.gravity) * 66.0)
		best_cap = maxf(best_cap, minf(body.max_engine_speed * 1.15, min_loop_entry))

	return clampf(best_cap, 7.5, body.max_engine_speed * 1.12)


func _plan_pursuer(
	idx: int,
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	half_w: float,
	center_off: float
) -> Array[float]:
	var target_idx: int = -1
	var best_abs_ds: float = INF
	var loop_len: float = course.total_length if course.is_closed_loop else 0.0
	for j in range(mini(bodies.size(), racers.size())):
		if j == idx:
			continue
		var other_r := racers[j] as StartingGrid.GridRacerState
		var other_b: Wheel3DBody = bodies[j]
		if other_r == null or other_b == null or other_b.eliminated or other_b.respawning:
			continue
		if other_r.team_id == r.team_id:
			continue
		var ds_j: float = absf(SpatialIndex.signed_s_delta(body.track_s, other_b.track_s, loop_len))
		if ds_j < best_abs_ds:
			best_abs_ds = ds_j
			target_idx = j

	if target_idx < 0:
		return [center_off, 0.96, float(MANEUVER_CRUISE)]

	var ev: Wheel3DBody = bodies[target_idx]
	var ds: float = SpatialIndex.signed_s_delta(body.track_s, ev.track_s, loop_len)
	var dlat: float = ev.track_lateral - body.track_lateral
	var agg: float = clampf(cop_aggression, 0.2, 1.8)

	# Far behind: fast clean racing line to close naturally using car speed
	if ds > 10.0:
		return [center_off + clampf(ev.track_lateral * 0.35, -half_w * 0.6, half_w * 0.6), 1.0 + 0.06 * agg, float(MANEUVER_INTERCEPT)]
	# Overshot ahead: back off cleanly instead of disappearing into the distance
	if ds < -1.8:
		var block_lat: float = clampf(ev.track_lateral, center_off - half_w * 0.75, center_off + half_w * 0.75)
		return [block_lat, 0.74, float(MANEUVER_BACKOFF)]
	# Close quarters: side-shunt / PIT angle using real steering & body contact
	if ds >= -1.8 and ds <= 4.2 and absf(dlat) < 3.6 and agg > 0.45:
		var shunt_bias: float = clampf(ev.track_lateral + (-0.25 * signf(dlat) if absf(dlat) > 0.4 else 0.0), center_off - half_w * 0.85, center_off + half_w * 0.85)
		return [shunt_bias, 1.02 + 0.05 * agg, float(MANEUVER_SIDE_SHUNT)]
	# Mid-gap intercept: lead target's lateral drift
	var lead_lat: float = clampf(ev.track_lateral + ev.track_lat_vel * 0.35, center_off - half_w * 0.8, center_off + half_w * 0.8)
	return [lead_lat, 1.0 + 0.04 * agg, float(MANEUVER_INTERCEPT)]


func _plan_evader(
	idx: int,
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	half_w: float,
	center_off: float,
	race_time: float
) -> Array[float]:
	var agg: float = clampf(evader_aggression, 0.2, 1.8)
	var loop_len: float = course.total_length if course.is_closed_loop else 0.0
	var nearest_threat: Wheel3DBody = null
	var nearest_ds: float = INF
	for j in range(mini(bodies.size(), racers.size())):
		if j == idx:
			continue
		var other_r := racers[j] as StartingGrid.GridRacerState
		var other_b: Wheel3DBody = bodies[j]
		if other_r == null or other_b == null or other_b.eliminated or other_b.respawning:
			continue
		if other_r.team_id == r.team_id:
			continue
		var ds_back: float = SpatialIndex.signed_s_delta(other_b.track_s, body.track_s, loop_len)
		if ds_back >= -3.0 and ds_back <= 14.0 and absf(ds_back) < nearest_ds:
			nearest_ds = absf(ds_back)
			nearest_threat = other_b

	if nearest_threat == null:
		return [center_off + sin(race_time * 0.4 + float(idx)) * half_w * 0.25, 0.96, float(MANEUVER_CRUISE)]

	var away_sign: float = 1.0 if body.track_lateral >= nearest_threat.track_lateral else -1.0
	# If boxed near the wall, juke hard to the opposite open side
	if absf(body.track_lateral - center_off) > half_w * 0.7:
		away_sign = -signf(body.track_lateral - center_off)
	var dodge_lat: float = clampf(center_off + away_sign * half_w * (0.45 + 0.22 * agg), center_off - half_w * 0.85, center_off + half_w * 0.85)
	return [dodge_lat, 1.0 + 0.03 * agg, float(MANEUVER_EVADE)]


func _plan_racer(
	idx: int,
	body: Wheel3DBody,
	bodies: Array[Wheel3DBody],
	course: SimTypes.TrackCourseData,
	half_w: float,
	center_off: float,
	race_time: float,
	dt: float
) -> Array[float]:
	var loop_len: float = course.total_length if course.is_closed_loop else 0.0
	var base_lat: float = center_off + sin(race_time * 0.35 + float(idx) * 2.1) * half_w * 0.32
	if body.ai_overtake_timer > 0.0:
		body.ai_overtake_timer -= dt
		return [clampf(center_off + body.ai_overtake_side * half_w * 0.6, center_off - half_w, center_off + half_w), 1.0, float(MANEUVER_CRUISE)]

	for j in range(bodies.size()):
		if j == idx:
			continue
		var other: Wheel3DBody = bodies[j]
		if other == null or other.eliminated or other.respawning:
			continue
		var ds_ahead: float = SpatialIndex.signed_s_delta(body.track_s, other.track_s, loop_len)
		if ds_ahead > 0.5 and ds_ahead < 7.5 and absf(other.track_lateral - body.track_lateral) < 1.35:
			body.ai_overtake_side = -1.0 if other.track_lateral > center_off else 1.0
			body.ai_overtake_timer = 1.2
			return [clampf(center_off + body.ai_overtake_side * half_w * 0.6, center_off - half_w, center_off + half_w), 1.0, float(MANEUVER_CRUISE)]

	return [base_lat, 0.98, float(MANEUVER_CRUISE)]


## Computes the steering input (-1 left, +1 right) while REVERSING so the car's nose
## always swings away from the nearest wall and toward the forward track direction.
## Remember local frame: +X = left, -X = right, +Z = forward.
## While reversing, +steer (wheels right) swings the nose LEFT (+X),
## and -steer (wheels left) swings the nose RIGHT (-X).
static func _compute_reverse_recovery_steer(
	b: Basis,
	smp: SimTypes.TrackSampleData,
	lat_from_center: float,
	half_w: float
) -> float:
	var wall_bias: float = clampf(absf(lat_from_center) / maxf(1.0, half_w), 0.0, 1.0)
	var center_sign: float = -signf(lat_from_center) if absf(lat_from_center) > 0.15 else 1.0
	var to_center_world: Vector3 = smp.right * center_sign
	var goal_world: Vector3 = (
		smp.tangent * (1.0 - 0.55 * wall_bias)
		+ to_center_world * (0.35 + 0.65 * wall_bias)
	).normalized()
	var goal_local: Vector3 = b.transposed() * goal_world
	if absf(goal_local.x) < 0.05:
		return 1.0 if (b.transposed() * to_center_world).x >= 0.0 else -1.0
	return 1.0 if goal_local.x > 0.0 else -1.0
