class_name Wheel3DDriver extends RefCounted
## Physics-coupled AI driver for Wheel3DPhysics.
## Outputs ONLY real driver controls: steer (-1..1), throttle (0..1), brake (0..1), reverse (0..1).
## Features:
## - Curvature & bank-angle aware lookahead speed planning (brakes BEFORE tight turns).
## - Speed-proportional pure-pursuit steering with slip-angle and yaw-rate counter-steer damping.
## - Traction-aware throttle modulation when tire slip exceeds grip peak.
## - Full 6-beat cop-racer duel loop:
##     INTERCEPT (with real physical pursuit boost force) -> WIND-UP/TELEGRAPH ->
##     PIT SHUNT / REAR RAM (short combat lookahead + rear-quarter aiming) ->
##     RECOVER (post-hit separation) -> WAIT PASS (clear lane & yield when ahead),
##     paired with evader anticipatory jukes and wall-escape peels.
## - Authentic reverse-and-turn-out recovery when stalled or pointing backward against a rail.

const MANEUVER_CRUISE: int = 0
const MANEUVER_INTERCEPT: int = 1
const MANEUVER_TELEGRAPH: int = 2
const MANEUVER_SIDE_SHUNT: int = 3
const MANEUVER_REAR_RAM: int = 4
const MANEUVER_WAIT_PASS: int = 5
const MANEUVER_EVADE: int = 6
const MANEUVER_RECOVER: int = 7

var evader_aggression: float = 1.0
var cop_aggression: float = 1.0

var total_telegraphs: int = 0
var total_boosts: int = 0

var _smp_near: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _smp_look: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _smp_scan: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _rail_geo: TrackGeometry.TrackRailGeometry = TrackGeometry.TrackRailGeometry.new()


func reset_telemetry() -> void:
	total_telegraphs = 0
	total_boosts = 0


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
	body.ai_maneuver_cooldown = maxf(0.0, body.ai_maneuver_cooldown - dt)
	body.ai_recovery_timer = maxf(0.0, body.ai_recovery_timer - dt)
	body.ai_boost_cooldown = maxf(0.0, body.ai_boost_cooldown - dt)
	body.ai_juke_timer = maxf(0.0, body.ai_juke_timer - dt)
	body.ai_use_combat_target = false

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

	# Trigger post-contact recovery cleanly after real car-to-car impacts
	if body.ai_last_hit_impact > 1.05:
		if r.role_id == "pursuer" and (body.ai_strike_timer > 0.0 or body.ai_telegraph_timer > 0.0):
			body.ai_strike_timer = 0.0
			body.ai_telegraph_timer = 0.0
			body.ai_recovery_timer = cfg.cop_recovery_sec
			body.ai_maneuver_cooldown = maxf(0.35, cfg.cop_recovery_sec * 1.15)
		elif r.role_id == "evader":
			body.ai_recovery_timer = clampf(cfg.cop_recovery_sec * 0.72, 0.22, 0.85)
			body.ai_juke_timer = 0.0

	# 1. Stall / facing-wrong-way detection & wall-aware 3-point-turn recovery
	if body.ai_fwd_escape_timer > 0.0:
		body.ai_fwd_escape_timer = maxf(0.0, body.ai_fwd_escape_timer - dt)
		body.ai_maneuver = MANEUVER_RECOVER
		if heading_dot > 0.55 and fwd_spd >= 0.5:
			body.ai_fwd_escape_timer = 0.0
		else:
			var esc_throttle: float = 0.85
			if heading_dot <= 0.55 and spd > 5.5 and body.peak_slip_rad > 0.50:
				esc_throttle = 0.35
			body.input_throttle = esc_throttle
			body.input_brake = 0.0
			body.input_reverse = 0.0
			# Straighten wheels once facing forward so backward slide cancels without re-spinning.
			body.input_steer = 0.0 if heading_dot > 0.55 else body.ai_fwd_escape_steer
			if heading_dot > 0.55 and fwd_spd < 0.5:
				body.ai_fwd_escape_timer = maxf(body.ai_fwd_escape_timer, 0.20)
			return

	if body.reverse_recovery_timer > 0.0:
		body.reverse_recovery_timer -= dt
		body.ai_maneuver = MANEUVER_RECOVER
		var rear_near_wall: bool = near_wall and nose_into_wall_side < -0.22
		if heading_dot > 0.35:
			body.reverse_recovery_timer = 0.0
			if fwd_spd < 0.5:
				body.ai_fwd_escape_timer = 0.55
				body.ai_fwd_escape_steer = _compute_forward_escape_steer(b, _smp_near, lat_from_center)
				return
		elif rear_near_wall:
			body.reverse_recovery_timer = 0.0
			body.ai_fwd_escape_timer = 0.58
			body.ai_fwd_escape_steer = _compute_forward_escape_steer(b, _smp_near, lat_from_center)
			return
		else:
			body.input_throttle = 0.0
			# Keep J-turn tight: coast/brake if already rolling backward briskly instead of accelerating into the rail.
			if fwd_spd < -5.5:
				body.input_brake = 0.55
				body.input_reverse = 0.0
			else:
				body.input_brake = 0.0
				body.input_reverse = 0.90
			body.input_steer = body.reverse_recovery_steer
			return

	# Guard against inverted steering when facing mostly forward while still sliding backward.
	if body.grounded_wheels > 0 and heading_dot > 0.25 and fwd_spd < -0.75:
		body.ai_maneuver = MANEUVER_RECOVER
		body.input_throttle = 0.85
		body.input_brake = 0.0
		body.input_reverse = 0.0
		body.input_steer = 0.0
		return

	var facing_into_wall: bool = near_wall and nose_into_wall_side > 0.18 and spd < 4.2
	var stuck_slow: bool = body.grounded_wheels > 0 and spd < 1.8 and (heading_dot < 0.30 or body.stall_timer > 0.7)
	var facing_wrong_way: bool = body.grounded_wheels > 0 and heading_dot < -0.15 and fwd_spd < 5.0
	if stuck_slow or facing_into_wall:
		body.stall_timer += dt * (2.0 if facing_into_wall else 1.0)
		body.is_stalled = true
		if body.stall_timer > 0.55:
			body.ai_telegraph_timer = 0.0
			body.ai_strike_timer = 0.0
			body.ai_boost_timer = 0.0
			body.ai_juke_timer = 0.0
			body.reverse_recovery_timer = 0.85
			body.reverse_recovery_steer = _compute_reverse_recovery_steer(b, _smp_near, lat_from_center, half_w)
			body.stall_timer = 0.0
			return
	elif facing_wrong_way:
		body.stall_timer += dt * 1.8
		if body.stall_timer > 0.38:
			body.ai_telegraph_timer = 0.0
			body.ai_strike_timer = 0.0
			body.ai_boost_timer = 0.0
			body.ai_juke_timer = 0.0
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
		var p_res := _plan_pursuer(idx, body, r, b, heading_dot, bodies, racers, course, cfg, half_w, center_off, dt)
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
	var is_strike: bool = (maneuver == MANEUVER_SIDE_SHUNT or maneuver == MANEUVER_REAR_RAM)
	var is_combat_snap: bool = (
		maneuver == MANEUVER_TELEGRAPH
		or is_strike
		or (maneuver == MANEUVER_EVADE and body.ai_juke_timer > 0.0)
	)
	var lat_smooth_rate: float = 9.5 if is_combat_snap else 3.2
	body.ai_target_lat = lerpf(
		body.ai_target_lat,
		clampf(lane_goal, center_off - half_w, center_off + half_w),
		clampf(dt * lat_smooth_rate, 0.0, 1.0)
	)

	# 3. Lookahead curvature & vertical-loop speed planner
	var target_speed: float = _compute_safe_target_speed(body, course, cfg, pace_mult)
	body.ai_desired_speed = target_speed

	# 4. Pure-pursuit steering (short crisp lookahead during duel beats, calm on normal exits)
	var lookahead_dist: float
	if is_combat_snap:
		lookahead_dist = clampf(4.2 + maxf(0.0, fwd_spd) * 0.08, 4.2, 6.4)
	else:
		lookahead_dist = clampf(5.5 + maxf(0.0, fwd_spd) * 0.42, 5.5, 16.0)

	var look_s: float = body.track_s + lookahead_dist
	if course.is_closed_loop and course.total_length > 1e-4:
		look_s = fposmod(look_s, course.total_length)
	else:
		look_s = minf(look_s, maxf(1.0, course.total_length - 1.0))
	RigidBody.sample_track_fast_into(course, look_s, _smp_look, body.track_hint_lo)
	TrackGeometry.compute_track_rail_geometry_into(_smp_look, course.rail_height_meters, _rail_geo)

	var target_world: Vector3
	if body.ai_use_combat_target:
		target_world = body.ai_combat_target_world
	else:
		target_world = _smp_look.pos + _smp_look.right * body.ai_target_lat + _smp_look.normal * 0.15

	var to_target_local: Vector3 = b.transposed() * (target_world - body.pos)
	# Remember: local +X is LEFT, local -X is RIGHT, local +Z is FORWARD.
	# So positive steer (turn RIGHT) corresponds to negative x.
	var z_clamp: float = 0.85 if body.ai_use_combat_target else 0.5
	var bearing_right: float = atan2(-to_target_local.x, maxf(z_clamp, to_target_local.z))

	# Deadzone small exit sway so cars stay planted straightening out of corners,
	# while still counter-steering decisively on genuine slides or bumps.
	var v_local: Vector3 = b.transposed() * body.vel
	var slip_right: float = atan2(-v_local.x, maxf(3.0, absf(v_local.z)))
	var abs_slip: float = absf(slip_right)
	var slip_eff: float = signf(slip_right) * maxf(0.0, abs_slip - 0.045)
	var yaw_rate_right: float = -body.ang_vel.dot(b.y)
	var steer_gain: float
	if is_combat_snap:
		steer_gain = clampf(1.95 / (1.0 + maxf(0.0, fwd_spd) * 0.018), 1.15, 1.95)
	else:
		steer_gain = clampf(1.55 / (1.0 + maxf(0.0, fwd_spd) * 0.028), 0.78, 1.55)
	var ff_steer: float = clampf(atan(_smp_look.curvature_lateral * 0.85), -0.35, 0.35)
	var slip_damp: float = 0.20 if is_strike else 0.36
	var yaw_damp: float = 0.11 if is_strike else 0.145
	var steer_raw: float = (
		bearing_right * steer_gain
		+ ff_steer
		+ slip_eff * slip_damp
		- yaw_rate_right * yaw_damp
	)
	var desired_steer: float = clampf(steer_raw / Wheel3DBody.MAX_STEER_RAD, -1.0, 1.0)
	var max_steer_rate: float = 8.6 if is_combat_snap else 5.2
	body.input_steer = move_toward(body.input_steer, desired_steer, max_steer_rate * dt)

	# 5. Speed controller + spin-aware throttle lift & light stabilizing brake.
	# Use actual speed when sliding sideways so spd_err doesn't spike to 100% throttle mid-spin.
	var eff_spd: float = maxf(fwd_spd, spd * 0.72) if (spd > 4.5 and heading_dot < 0.85) else fwd_spd
	var spd_err: float = target_speed - eff_spd
	var throttle_cmd: float = 0.0
	var brake_cmd: float = 0.0

	var spin_sev: float = 0.0
	if spd > 5.0 and body.grounded_wheels > 0:
		var slip_hi: float = maxf(body.peak_slip_rad, abs_slip)
		var slip_sev: float = clampf((slip_hi - 0.40) / 0.45, 0.0, 1.0)
		var hd_sev: float = clampf((0.72 - heading_dot) / 0.55, 0.0, 1.0)
		var yaw_sev: float = clampf((absf(yaw_rate_right) - 2.4) / 2.8, 0.0, 1.0)
		spin_sev = maxf(slip_sev, maxf(hd_sev, yaw_sev))

	var hold_strike_power: bool = (
		is_strike
		and spin_sev < 0.25
		and spd_err >= -2.4
		and absf(_smp_look.curvature_lateral) < 0.055
	)
	if spd_err >= -0.6 or hold_strike_power:
		throttle_cmd = 1.0 if hold_strike_power else clampf(0.35 + spd_err * 0.24, 0.0, 1.0)
		var slip_thresh: float = 0.34 if is_strike else 0.19
		var slip_span: float = 0.28 if is_strike else 0.27
		var excess_slip: float = maxf(0.0, body.peak_slip_rad - slip_thresh)
		if excess_slip > 0.0:
			# Smoothly lift all the way to 0% so the friction circle saves full lateral grip.
			throttle_cmd *= clampf(1.0 - (excess_slip / slip_span), 0.0, 1.0)
		if spin_sev > 0.0:
			throttle_cmd *= clampf(1.0 - spin_sev * 1.45, 0.0, 1.0)
		if not is_strike and absf(body.input_steer) > 0.78 and body.peak_slip_rad > 0.24:
			throttle_cmd *= 0.65
	else:
		brake_cmd = clampf((-spd_err - 0.6) * 0.24, 0.0, 1.0)
		throttle_cmd = 0.0

	if spin_sev > 0.20 and fwd_spd > 2.5:
		brake_cmd = maxf(brake_cmd, clampf((spin_sev - 0.15) * 0.60, 0.0, 0.52))

	body.input_throttle = lerpf(body.input_throttle, throttle_cmd, clampf(dt * (16.0 if throttle_cmd < body.input_throttle else 10.0), 0.0, 1.0))
	body.input_brake = lerpf(body.input_brake, brake_cmd, clampf(dt * 14.0, 0.0, 1.0))
	body.input_reverse = 0.0


func _compute_safe_target_speed(
	body: Wheel3DBody,
	course: SimTypes.TrackCourseData,
	cfg: Wheel3DConfig,
	pace_mult: float
) -> float:
	var base_max: float = body.max_engine_speed * clampf(pace_mult, 0.08, 1.25)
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
			var v_entry: float = sqrt(v_turn * v_turn + 2.0 * decel_plan * maxf(0.0, d - 2.0))
			if v_entry < best_cap:
				best_cap = v_entry

	if loop_upcoming or body.prev_on_loop:
		var min_loop_entry: float = sqrt(maxf(4.0, cfg.gravity) * 66.0)
		best_cap = maxf(best_cap, minf(body.max_engine_speed * 1.15, min_loop_entry))

	var min_spd_floor: float = minf(6.5, base_max)
	return clampf(best_cap, min_spd_floor, body.max_engine_speed * 1.22)


func _plan_pursuer(
	idx: int,
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	_b: Basis,
	heading_dot: float,
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	cfg: Wheel3DConfig,
	half_w: float,
	center_off: float,
	dt: float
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
	var ev_lat_c: float = ev.track_lateral - center_off
	var open_side: float = -signf(ev_lat_c) if absf(ev_lat_c) > 0.35 else 1.0
	var agg: float = clampf(cop_aggression, 0.2, 1.8)
	var curve_abs: float = absf(_smp_near.curvature_lateral)
	var safe_margin: float = 0.78 if curve_abs > 0.032 else 0.86
	var min_lat: float = center_off - half_w * safe_margin
	var max_lat: float = center_off + half_w * safe_margin
	var wind_amp: float = clampf(1.85 * (1.0 - curve_abs * 11.0), 0.75, 1.85)
	var cop_spd: float = body.vel.length()

	# Beat A: Post-hit recovery — pull cleanly away so cars separate naturally
	if body.ai_recovery_timer > 0.0:
		var away_sign: float = -signf(dlat) if absf(dlat) > 0.2 else open_side
		var rec_lat: float = clampf(ev.track_lateral + away_sign * 1.85, min_lat, max_lat)
		return [rec_lat, 0.84, float(MANEUVER_RECOVER)]

	# Beat B: Overshot ahead — pull onto open shoulder & progressively slow/wait so racer catches back up
	if ds < -1.8:
		body.ai_telegraph_timer = 0.0
		body.ai_strike_timer = 0.0
		body.ai_boost_timer = 0.0
		body.ai_maneuver_cooldown = maxf(body.ai_maneuver_cooldown, 0.35)
		var clear_lat: float = clampf(center_off + open_side * half_w * 0.65, min_lat, max_lat)
		var ahead_m: float = -ds
		var ev_spd: float = ev.vel.length()
		var wait_pace: float
		if ahead_m > 22.0:
			wait_pace = 0.08 if ev_spd < 4.5 else 0.14
		elif ahead_m > 10.0:
			wait_pace = lerpf(0.32, 0.14, (ahead_m - 10.0) / 12.0)
		else:
			wait_pace = lerpf(0.56, 0.32, clampf((ahead_m - 1.8) / 8.2, 0.0, 1.0))
		return [clear_lat, wait_pace, float(MANEUVER_WAIT_PASS)]

	# Beat C: Wind-up / Telegraph — pull wide briefly with exhaust flare before striking
	if body.ai_telegraph_timer > 0.0:
		body.ai_telegraph_timer = maxf(0.0, body.ai_telegraph_timer - dt)
		body.ai_booster_fx_timer = maxf(body.ai_booster_fx_timer, 0.14)
		var wind_lat: float = clampf(ev.track_lateral + body.ai_telegraph_side * wind_amp, min_lat, max_lat)
		if body.ai_telegraph_timer <= 0.0:
			body.ai_strike_timer = 0.90
		return [wind_lat, 1.04 + 0.04 * agg, float(MANEUVER_TELEGRAPH)]

	# Beat D: Active strike — real 3D rear-quarter PIT aim or tail ram with follow-through
	if body.ai_strike_timer > 0.0:
		body.ai_strike_timer = maxf(0.0, body.ai_strike_timer - dt)
		if ds > 8.5 or ds < -2.2 or heading_dot < 0.55:
			body.ai_strike_timer = 0.0
		else:
			var is_rear_ram: bool = (ds > 1.75 and absf(dlat) < 1.15)
			var ev_b := ev.get_basis()
			var ev_dist: float = body.pos.distance_to(ev.pos)
			if is_rear_ram:
				body.ai_use_combat_target = (curve_abs < 0.05)
				body.ai_combat_target_world = ev.pos + ev_b.z * 0.35
				return [clampf(ev.track_lateral, min_lat, max_lat), 1.14 + 0.06 * agg, float(MANEUVER_REAR_RAM)]
			# Rear-quarter PIT aim: drive cop's nose toward the evader's rear corner
			# (long yaw lever on target, short lateral lever on cop) and push through contact.
			var push_through: float = 0.48 if ev_dist > 1.35 else 0.18
			if curve_abs < 0.055:
				body.ai_use_combat_target = true
				body.ai_combat_target_world = (
					ev.pos
					- ev_b.z * 0.46
					+ _smp_near.right * (body.ai_strike_side * push_through)
				)
			var shunt_lat: float = clampf(ev.track_lateral + body.ai_strike_side * 0.55, min_lat, max_lat)
			return [shunt_lat, 1.12 + 0.06 * agg, float(MANEUVER_SIDE_SHUNT)]

	# Beat E: Trigger wind-up/strike when in close striking range (skip during tight hairpins or slow recovery)
	var ready_to_strike: bool = (
		body.ai_maneuver_cooldown <= 0.0
		and ds >= -1.5 and ds <= 4.6
		and absf(dlat) < 4.2
		and agg > 0.35
		and cop_spd > 8.0
		and heading_dot > 0.72
		and curve_abs < 0.055
	)
	if ready_to_strike:
		var pull_side: float
		if absf(ev_lat_c) > half_w * 0.35:
			# Pull toward the open side first, then strike across toward the wall!
			pull_side = open_side
		else:
			pull_side = -signf(dlat) if absf(dlat) > 0.35 else open_side
		var strike_dir: float = -pull_side
		body.ai_strike_side = strike_dir
		if cfg.cop_telegraph_sec > 0.02:
			body.ai_telegraph_timer = cfg.cop_telegraph_sec
			body.ai_telegraph_side = pull_side
			body.ai_booster_fx_timer = maxf(body.ai_booster_fx_timer, 0.32)
			total_telegraphs += 1
			var start_wind: float = clampf(ev.track_lateral + pull_side * wind_amp, min_lat, max_lat)
			return [start_wind, 1.04 + 0.04 * agg, float(MANEUVER_TELEGRAPH)]
		body.ai_strike_timer = 0.90
		var direct_lat: float = clampf(ev.track_lateral + strike_dir * 0.55, min_lat, max_lat)
		return [direct_lat, 1.12 + 0.06 * agg, float(MANEUVER_SIDE_SHUNT)]

	# Beat F: Intercept & close gap — fire real physical pursuit boost on straighter sections
	var can_boost: bool = (
		ds > 6.5
		and ds < 36.0
		and body.ai_boost_cooldown <= 0.0
		and body.ai_boost_timer <= 0.0
		and cfg.cop_boost_strength > 0.05
		and body.grounded_wheels >= 3
		and heading_dot > 0.78
		and body.peak_slip_rad < 0.20
		and curve_abs < 0.042
		and absf(_smp_look.curvature_lateral) < 0.042
	)
	if can_boost:
		body.ai_boost_timer = 0.58
		body.ai_boost_cooldown = clampf(3.0 / maxf(0.4, agg), 1.7, 5.2)
		body.ai_just_boosted = 1.0
		body.ai_booster_fx_timer = 0.68
		total_boosts += 1

	var lead_lat: float = clampf(ev.track_lateral + ev.track_lat_vel * 0.28, min_lat, max_lat)
	var chase_pace: float = 1.08 + 0.07 * agg if ds > 8.0 else (1.05 + 0.05 * agg)
	return [lead_lat, chase_pace, float(MANEUVER_INTERCEPT)]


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
	var min_lat: float = center_off - half_w * 0.85
	var max_lat: float = center_off + half_w * 0.85
	var lat_from_c: float = body.track_lateral - center_off
	var open_side: float = -signf(lat_from_c) if absf(lat_from_c) > 0.35 else 1.0

	# Stabilize briefly toward open side after taking a heavy hit
	if body.ai_recovery_timer > 0.0:
		var stab_lat: float = clampf(center_off + open_side * half_w * 0.35, min_lat, max_lat)
		return [stab_lat, 0.96, float(MANEUVER_EVADE)]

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
		if ds_back >= -3.5 and ds_back <= 16.0 and absf(ds_back) < nearest_ds:
			nearest_ds = absf(ds_back)
			nearest_threat = other_b

	if nearest_threat == null:
		return [center_off + sin(race_time * 0.4 + float(idx)) * half_w * 0.25, 0.96, float(MANEUVER_CRUISE)]

	# Anticipatory juke when cop winds up (telegraph) or launches a strike!
	var threat_attacking: bool = nearest_threat.ai_telegraph_timer > 0.0 or nearest_threat.ai_strike_timer > 0.0
	if threat_attacking and body.ai_juke_timer <= 0.0:
		var juke_dir: float
		if absf(lat_from_c) > half_w * 0.52:
			# Wall-escape peel back across open track so evader doesn't get pinned
			juke_dir = open_side
		elif nearest_threat.ai_telegraph_timer > 0.0:
			juke_dir = -signf(nearest_threat.ai_telegraph_side) if absf(nearest_threat.ai_telegraph_side) > 0.1 else open_side
		else:
			juke_dir = -signf(nearest_threat.ai_strike_side) if absf(nearest_threat.ai_strike_side) > 0.1 else open_side
		body.ai_juke_side = juke_dir
		body.ai_juke_timer = 0.62

	if body.ai_juke_timer > 0.0:
		var juke_lat: float = clampf(center_off + body.ai_juke_side * half_w * 0.78, min_lat, max_lat)
		return [juke_lat, 1.04 + 0.05 * agg, float(MANEUVER_EVADE)]

	var away_sign: float = 1.0 if body.track_lateral >= nearest_threat.track_lateral else -1.0
	if absf(lat_from_c) > half_w * 0.62:
		away_sign = open_side
	var dodge_lat: float = clampf(center_off + away_sign * half_w * (0.45 + 0.20 * agg), min_lat, max_lat)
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


## Computes steering input (-1 left, +1 right) while driving FORWARD to finish a 3-point turn
## away from a rear wall and toward the track forward tangent / open center.
static func _compute_forward_escape_steer(
	b: Basis,
	smp: SimTypes.TrackSampleData,
	lat_from_center: float
) -> float:
	var center_sign: float = -signf(lat_from_center) if absf(lat_from_center) > 0.15 else 1.0
	var to_center_world: Vector3 = smp.right * center_sign
	var goal_world: Vector3 = (smp.tangent * 0.7 + to_center_world * 0.3).normalized()
	var goal_local: Vector3 = b.transposed() * goal_world
	# +X = LEFT (-steer), -X = RIGHT (+steer)
	return -1.0 if goal_local.x >= 0.0 else 1.0
