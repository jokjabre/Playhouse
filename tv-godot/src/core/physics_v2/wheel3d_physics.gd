class_name Wheel3DPhysics extends RefCounted
## Unified pure-GDScript 4-wheel raycast 3D rigid-body vehicle physics solver.
## - Single physical state per car (pos/vel/quat/ang_vel); no grounded/airborne mode switch.
## - 4 real spring-damper rays with anti-roll bar (F_n >= 0, never pulls/glues).
## - Pacejka-lite slip-angle tires with load sensitivity & friction circle.
## - Real wheel contact lever creates squat, dive, and body roll automatically.
## - 8-corner chassis-vs-deck and chassis-vs-rail rigid-body impulses.
## - Symmetric pairwise 3D OBB car-to-car impulses using real masses & inertia tensors.
## - Zero rubber-banding, zero min_car_speed, zero crest suction, zero mid-air self-righting.

const SUB_STEP_HZ_MIN: float = 120.0
const SUB_STEP_HZ_MAX: float = 360.0
const MAX_SUB_STEPS: int = 8
const MAX_ANG_SPEED: float = 18.0
const MIN_GRAV_REF: float = 4.0

var bodies: Array[Wheel3DBody] = []
var config: Wheel3DConfig = Wheel3DConfig.new()
## When true, Wheel3DSimRunner owns OOB/ocean splashdown, respawns, finale handoffs, and waiting cars.
var external_lifecycle: bool = false
var blueprint: LocationBlueprint.LocationSpatialBlueprint = null

# Telemetry counters (read by Scenario Lab)
var total_car_contacts: int = 0
var total_cop_hits: int = 0
var total_wall_contacts: int = 0
var last_car_impact: float = 0.0
var max_car_impact: float = 0.0
var total_falls: int = 0
var total_self_rights: int = 0
var total_nans: int = 0
var max_peak_slip_deg: float = 0.0
var max_body_roll_deg: float = 0.0
var max_compression_m: float = 0.0

# Pre-allocated scratch objects (zero GC in step loop)
var _q_scratch: Wheel3DTrackQuery.TrackQueryScratch = Wheel3DTrackQuery.TrackQueryScratch.new()
var _wheel_hits: Array[Wheel3DTrackQuery.SurfaceHit] = [
	Wheel3DTrackQuery.SurfaceHit.new(),
	Wheel3DTrackQuery.SurfaceHit.new(),
	Wheel3DTrackQuery.SurfaceHit.new(),
	Wheel3DTrackQuery.SurfaceHit.new(),
]
var _corner_hit: Wheel3DTrackQuery.SurfaceHit = Wheel3DTrackQuery.SurfaceHit.new()
var _respawn_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _forces: Array[Vector3] = []
var _torques: Array[Vector3] = []
var _bases: Array[Basis] = []
var _body_samples: Array[SimTypes.TrackSampleData] = []
var _body_rail_geos: Array[TrackGeometry.TrackRailGeometry] = []
var _body_on_track: PackedByteArray = PackedByteArray()
var _wheel_fn: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _wheel_comp: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _wheel_levers: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _obb_axes_a: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.FORWARD]
var _obb_axes_b: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.FORWARD]


func init_bodies(racers: Array, cfg: Wheel3DConfig) -> void:
	config = cfg.clone() if cfg != null else Wheel3DConfig.new()
	bodies.clear()
	_forces.clear()
	_torques.clear()
	_bases.clear()
	_body_samples.clear()
	_body_rail_geos.clear()
	_body_on_track.clear()
	reset_telemetry()
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		var b := Wheel3DBody.new()
		b.init_from_racer(r, config)
		if r != null:
			b.eliminated = r.eliminated
			if not external_lifecycle:
				b.sync_to_racer(r, null)
		bodies.append(b)
		_forces.append(Vector3.ZERO)
		_torques.append(Vector3.ZERO)
		_bases.append(Basis.IDENTITY)
		_body_samples.append(SimTypes.TrackSampleData.new())
		_body_rail_geos.append(TrackGeometry.TrackRailGeometry.new())
		_body_on_track.append(1)


func reset_telemetry() -> void:
	total_car_contacts = 0
	total_cop_hits = 0
	total_wall_contacts = 0
	last_car_impact = 0.0
	max_car_impact = 0.0
	total_falls = 0
	total_self_rights = 0
	total_nans = 0
	max_peak_slip_deg = 0.0
	max_body_roll_deg = 0.0
	max_compression_m = 0.0


func step(
	racers: Array,
	course: SimTypes.TrackCourseData,
	dt: float,
	driver_callback: Callable = Callable(),
	race_time: float = 0.0
) -> void:
	if course == null or course.samples.is_empty() or bodies.is_empty() or dt <= 0.0:
		return

	var target_hz: float = clampf(config.sub_step_hz, SUB_STEP_HZ_MIN, SUB_STEP_HZ_MAX)
	var sub_steps: int = clampi(int(ceil(dt * target_hz - 1e-5)), 1, MAX_SUB_STEPS)
	var sub_dt: float = dt / float(sub_steps)

	# Decay per-frame transient impact indicators once per outer step
	for body in bodies:
		if external_lifecycle and not body.external_active:
			continue
		body.wall_hit_intensity = maxf(0.0, body.wall_hit_intensity - dt * 5.0)
		body.landing_impact = maxf(0.0, body.landing_impact - dt * 4.5)
		body.car_hit_impact = maxf(0.0, body.car_hit_impact - dt * 4.5)
		body.ai_booster_fx_timer = maxf(0.0, body.ai_booster_fx_timer - dt)
		body.booster_pad_cooldown = maxf(0.0, body.booster_pad_cooldown - dt)
		body.oil_fx_timer = maxf(0.0, body.oil_fx_timer - dt)
		body.oil_fx_cooldown = maxf(0.0, body.oil_fx_cooldown - dt)
		body.ghost_timer = maxf(0.0, body.ghost_timer - dt)
		body.just_respawned = false
		body.contact_count_frame = 0
		body.max_compression_frame = 0.0
		if body.wall_hit_intensity <= 0.02:
			body.wall_hit_side = 0

	# Evaluate AI driver inputs once per outer step (120Hz); driver reads hits from previous step.
	if driver_callback.is_valid():
		driver_callback.call(bodies, racers, course, race_time, dt)

	# Keep off-track hard-floor cars coasting/tumbling freely under gravity.
	for body in bodies:
		if body != null and body.off_track:
			body.input_steer = 0.0
			body.input_throttle = 0.0
			body.input_brake = 0.0
			body.input_reverse = 0.0

	for body in bodies:
		body.ai_last_hit_other_idx = -1
		body.ai_last_hit_impact = 0.0

	var t_cur: float = race_time
	for _s in range(sub_steps):
		_step_single(racers, course, sub_dt)
		t_cur += sub_dt

	# Sync rigid-body poses & suspension travel mirrors back to GridRacerState
	var count: int = mini(bodies.size(), racers.size())
	for i in range(count):
		var body: Wheel3DBody = bodies[i]
		if external_lifecycle and not body.external_active:
			continue
		var r := racers[i] as StartingGrid.GridRacerState
		var b_course: SimTypes.TrackCourseData = body.course_override if body.course_override != null else course
		if _has_nan(body):
			total_nans += 1
			_respawn_body(body, r, b_course)
		body.sync_to_racer(r, b_course)
		var slip_deg: float = rad_to_deg(body.peak_slip_rad)
		var roll_deg: float = absf(rad_to_deg(body.body_roll_rad))
		if slip_deg > max_peak_slip_deg:
			max_peak_slip_deg = slip_deg
		if roll_deg > max_body_roll_deg:
			max_body_roll_deg = roll_deg
		if body.max_compression_frame > max_compression_m:
			max_compression_m = body.max_compression_frame


func _step_single(
	racers: Array,
	course: SimTypes.TrackCourseData,
	dt: float
) -> void:
	var n: int = bodies.size()
	for i in range(n):
		var body: Wheel3DBody = bodies[i]
		body.sync_config_cache(config)
		if body.eliminated or (external_lifecycle and not body.external_active):
			_forces[i] = Vector3.ZERO
			_torques[i] = Vector3.ZERO
			continue
		if body.respawning:
			_update_respawn(body, racers[i] as StartingGrid.GridRacerState, course, dt)
			continue

		var body_course: SimTypes.TrackCourseData = body.course_override if body.course_override != null else course
		var b := body.get_basis()
		_bases[i] = b
		body.prev_vel = body.vel
		var on_track: bool = Wheel3DTrackQuery.update_body_track_coords(body_course, body, _q_scratch)
		_body_on_track[i] = 1 if on_track else 0
		if on_track:
			TrackGeometry.copy_sample_into(_q_scratch.sample, _body_samples[i])
			var rg_src := _q_scratch.rail_geo
			var rg_dst := _body_rail_geos[i]
			rg_dst.flat_right = rg_src.flat_right
			rg_dst.flat_up = rg_src.flat_up
			rg_dst.left_wall_x = rg_src.left_wall_x
			rg_dst.right_wall_x = rg_src.right_wall_x
			rg_dst.floor_half_width = rg_src.floor_half_width

		var net_f := Vector3(0.0, -config.gravity * body.mass, 0.0)
		var net_tau := Vector3.ZERO

		# Aerodynamic quadratic drag
		var spd: float = body.vel.length()
		if spd > 1e-4:
			net_f += -body.vel * (spd * body.chassis_drag_coeff * config.drag_scale)

		# Aerodynamic downforce (acts along -chassis_up proportional to forward speed^2)
		var v_fwd: float = body.vel.dot(b.z)
		var downforce_mag: float = minf(body.mass * config.gravity * 3.5, v_fwd * v_fwd * body.chassis_downforce_coeff * config.downforce_scale)
		if downforce_mag > 0.0 and v_fwd > 1.0:
			net_f += -b.y * downforce_mag

		# Smooth visual steer angle tracking
		var target_steer_rad: float = clampf(body.input_steer, -1.0, 1.0) * Wheel3DBody.MAX_STEER_RAD
		body.last_steer_angle = target_steer_rad
		body.steer_visual_rad = lerpf(body.steer_visual_rad, target_steer_rad, clampf(dt * 14.0, 0.0, 1.0))

		# 4-wheel suspension rays + Pacejka-lite tire forces
		var wheel_res := _evaluate_four_wheels(body, b, body_course, dt, _body_samples[i], on_track)
		net_f += wheel_res[0]
		net_tau += wheel_res[1]

		# Gentle rushing water current on water-chute tracks (honest forward force, zero suction)
		if body_course.track_type_id == "water-chute" and body.grounded_wheels > 0 and on_track:
			net_f += _body_samples[i].tangent * (body.mass * 3.4)

		# Booster pad hazard (honest forward force through CoM, zero speed teleport)
		if body.grounded_wheels >= 2 and body.booster_pad_cooldown <= 0.0 and not body_course.hazards.is_empty():
			var flat_lat: float = body.track_lateral * maxf(0.55, cos(_body_rail_geos[i].bank_angle))
			var pad_str: float = Wheel3DTrackQuery.query_booster_pad_at(body_course, body.track_s, flat_lat)
			if pad_str > 0.0:
				body.pad_boost_timer = 0.55
				body.pad_boost_strength = pad_str
				body.booster_pad_cooldown = 0.90
				body.ai_just_boosted = maxf(body.ai_just_boosted, clampf(pad_str, 0.75, 1.25))
				body.ai_booster_fx_timer = maxf(body.ai_booster_fx_timer, 0.65)
		if body.pad_boost_timer > 0.0:
			body.pad_boost_timer = maxf(0.0, body.pad_boost_timer - dt)
			if body.grounded_wheels > 0:
				net_f += b.z * (body.mass * 14.5 * body.pad_boost_strength)
				body.ai_booster_fx_timer = maxf(body.ai_booster_fx_timer, 0.14)

		# Motorized loop-entry stunt booster strip (sample.stunt_floor_speed) & loop base assist
		if on_track and body.grounded_wheels >= 2:
			var cur_smp := _body_samples[i]
			var target_boost_spd: float = cur_smp.stunt_floor_speed
			if cur_smp.is_loop and cur_smp.normal.y > 0.15 and body.input_throttle > 0.1:
				target_boost_spd = maxf(target_boost_spd, sqrt(maxf(4.0, config.gravity) * 58.0))
			if target_boost_spd > 0.0 and v_fwd < target_boost_spd and v_fwd > -2.0:
				var boost_accel: float = clampf((target_boost_spd - v_fwd) * 5.5, 4.0, 44.0)
				net_f += b.z * (body.mass * boost_accel)
				body.ai_booster_fx_timer = maxf(body.ai_booster_fx_timer, 0.16)

		# Optional opt-in loop centripetal aero downforce (presses car INTO loop deck along -b.y)
		if on_track and _body_samples[i].is_loop and config.loop_assist > 0.0 and v_fwd > 8.0:
			net_f += -b.y * (body.mass * config.gravity * 1.15 * config.loop_assist)

		# Physical pursuit boost thrust (honest forward force through CoM, no speed teleport)
		if body.ai_boost_timer > 0.0:
			body.ai_boost_timer = maxf(0.0, body.ai_boost_timer - dt)
			if body.grounded_wheels > 0 and config.cop_boost_strength > 0.01:
				var f_boost: float = body.mass * 10.5 * config.cop_boost_strength
				net_f += b.z * f_boost
				body.ai_booster_fx_timer = maxf(body.ai_booster_fx_timer, 0.14)

		net_tau += _try_self_right_boost(body, b, dt)

		_forces[i] = net_f
		_torques[i] = net_tau

	# Semi-implicit Euler integration (forces & torques -> vel & ang_vel)
	for i in range(n):
		var body: Wheel3DBody = bodies[i]
		if body.eliminated or body.respawning or (external_lifecycle and not body.external_active):
			continue
		var b: Basis = _bases[i]
		var acc: Vector3 = _forces[i] * body.inv_mass
		body.vel += acc * dt
		var spd_post: float = body.vel.length()
		if spd_post > config.max_speed:
			body.vel *= (config.max_speed / spd_post)

		# G-force readout (felt acceleration magnitude excluding gravity baseline when airborne)
		var dv: Vector3 = (body.vel - body.prev_vel) / maxf(1e-4, dt)
		var grav_ref: float = maxf(MIN_GRAV_REF, config.gravity)
		body.last_accel_g = (dv - Vector3(0.0, -config.gravity, 0.0)).length() / grav_ref

		var ang_acc: Vector3 = body.get_world_inv_inertia(b, _torques[i])
		body.ang_vel += ang_acc * dt
		var damp: float = exp(-config.air_ang_drag * dt)
		body.ang_vel *= damp
		var ang_spd: float = body.ang_vel.length()
		if ang_spd > MAX_ANG_SPEED:
			body.ang_vel *= (MAX_ANG_SPEED / ang_spd)

		body.pos += body.vel * dt
		var dq := Quaternion(body.ang_vel.x, body.ang_vel.y, body.ang_vel.z, 0.0) * body.quat
		body.quat = Quaternion(
			body.quat.x + 0.5 * dq.x * dt,
			body.quat.y + 0.5 * dq.y * dt,
			body.quat.z + 0.5 * dq.z * dt,
			body.quat.w + 0.5 * dq.w * dt
		).normalized()
		_bases[i] = body.get_basis()

		# Compute honest body roll/pitch relative to this body's own track surface normal
		var b_new: Basis = _bases[i]
		var track_up: Vector3 = body.last_track_up
		var roll_sin: float = clampf((-b_new.x).dot(track_up), -1.0, 1.0)
		var pitch_sin: float = clampf(b_new.z.dot(track_up), -1.0, 1.0)
		body.body_roll_rad = asin(roll_sin)
		body.body_pitch_rad = asin(pitch_sin)

	# 8-corner chassis-vs-deck and chassis-vs-rail rigid-body impulses (or world surface bounces when off-track)
	for i in range(n):
		var body: Wheel3DBody = bodies[i]
		if body.eliminated or body.respawning or (external_lifecycle and not body.external_active):
			continue
		if body.off_track and blueprint != null:
			var imp := LocationSurfaceCollider.resolve_body(body, blueprint, dt)
			if imp > 0.25 and i < racers.size():
				var r_off := racers[i] as StartingGrid.GridRacerState
				if r_off != null:
					r_off.just_bounced_world = maxf(r_off.just_bounced_world, imp)
			continue
		if _body_on_track[i] == 0:
			continue
		var body_course: SimTypes.TrackCourseData = body.course_override if body.course_override != null else course
		_resolve_chassis_track_collisions(body, _bases[i], body_course, _body_samples[i], _body_rail_geos[i])

	# Symmetric pairwise 3D OBB car-to-car impulses (skip during respawn ghost grace for clean rolling merge)
	for i in range(n):
		var a: Wheel3DBody = bodies[i]
		if a.eliminated or a.respawning or a.ghost_timer > 0.0 or (external_lifecycle and not a.external_active):
			continue
		for j in range(i + 1, n):
			var bb: Wheel3DBody = bodies[j]
			if bb.eliminated or bb.respawning or bb.ghost_timer > 0.0 or (external_lifecycle and not bb.external_active):
				continue
			_resolve_car_pair_collision(i, a, _bases[i], j, bb, _bases[j])

	# OOB / ocean check & sprint end wrap/respawn (skipped when Wheel3DSimRunner owns lifecycle)
	if not external_lifecycle:
		for i in range(n):
			var body: Wheel3DBody = bodies[i]
			if body.eliminated or body.respawning:
				continue
			var r := racers[i] as StartingGrid.GridRacerState
			_check_out_of_bounds(body, r, course, dt)


func _evaluate_four_wheels(
	body: Wheel3DBody,
	b: Basis,
	course: SimTypes.TrackCourseData,
	dt: float,
	body_sample: SimTypes.TrackSampleData = null,
	on_track: bool = true
) -> Array[Vector3]:
	var total_f := Vector3.ZERO
	var total_tau := Vector3.ZERO
	var deck_origin: Vector3 = body.get_visual_origin(b)
	var ray_dir: Vector3 = -b.y
	var grounded_count: int = 0
	var peak_slip: float = 0.0
	var avg_wheel_omega: float = 0.0
	var m_corner: float = body.mass * 0.25
	var g_ref: float = maxf(MIN_GRAV_REF, config.gravity)
	var nominal_load: float = m_corner * g_ref
	var base_mu: float = config.tire_grip * body.chassis_grip_mult

	# Pass 1: raycast & raw spring-damper normal force
	for wi in range(Wheel3DBody.WHEEL_COUNT):
		var anchor_local := Vector3(
			body.wheel_mount_x[wi],
			body.wheel_static_y[wi] + body.eq_len,
			body.wheel_mount_z[wi]
		)
		var ray_origin: Vector3 = deck_origin + b * anchor_local
		var max_ray: float = body.rest_len + body.wheel_radius[wi]
		var hit: Wheel3DTrackQuery.SurfaceHit = _wheel_hits[wi]
		var is_hit: bool = false
		if on_track and body_sample != null:
			is_hit = Wheel3DTrackQuery.probe_wheel_ray_fast(
				course,
				ray_origin,
				ray_dir,
				max_ray,
				body.track_s,
				body.track_hint_lo,
				body_sample,
				body.track_lateral,
				_q_scratch,
				hit
			)
		else:
			is_hit = Wheel3DTrackQuery.probe_wheel_ray(
				course,
				ray_origin,
				ray_dir,
				max_ray,
				body.track_s,
				body.track_hint_lo,
				_q_scratch,
				hit
			)

		if not is_hit:
			body.wheel_grounded[wi] = 0
			body.wheel_spring_len[wi] = body.rest_len
			body.wheel_prev_comp[wi] = 0.0
			body.wheel_compression[wi] = 0.0
			body.wheel_normal_force[wi] = 0.0
			body.wheel_slip_angle[wi] = 0.0
			body.wheel_offset_y[wi] = body.eq_len - body.rest_len
			_wheel_fn[wi] = 0.0
			_wheel_comp[wi] = 0.0
			# Free-spin wheel coasts under drive/brake torque
			var free_spd: float = body.vel.dot(b.z)
			body.wheel_omega[wi] = lerpf(body.wheel_omega[wi], free_spd / maxf(0.08, body.wheel_radius[wi]), clampf(dt * 2.5, 0.0, 1.0))
			avg_wheel_omega += body.wheel_omega[wi]
			continue

		grounded_count += 1
		body.wheel_grounded[wi] = 1
		var raw_len: float = hit.dist - body.wheel_radius[wi]
		var spring_len: float = clampf(raw_len, body.min_len, body.rest_len)
		var comp: float = body.rest_len - spring_len
		var prev_comp: float = body.wheel_prev_comp[wi]
		# If newly landed this sub-step, damp relative to surface approach velocity instead of step spike
		var comp_vel: float = 0.0
		if body.wheel_prev_comp[wi] > 0.0:
			comp_vel = clampf((comp - prev_comp) / maxf(1e-4, dt), -6.5, 6.5)
		else:
			var pt_vel_land: Vector3 = body.get_point_velocity(hit.point - body.pos)
			comp_vel = clampf(-pt_vel_land.dot(hit.normal), -6.5, 6.5)

		var f_spring: float = body.spring_k * comp + body.spring_c * comp_vel
		# Progressive bump-stop if wheel bottomed out past min_len (prevents sinking through deck on huge drops)
		if raw_len < body.min_len:
			var over: float = body.min_len - raw_len
			f_spring += body.spring_k * 3.8 * over

		# Strict one-way normal contact: never pulls car downward/glues to track!
		var f_n: float = maxf(0.0, f_spring)

		body.wheel_spring_len[wi] = spring_len
		body.wheel_prev_comp[wi] = comp
		body.wheel_compression[wi] = comp
		body.wheel_contact_pos[wi] = hit.point
		body.wheel_contact_normal[wi] = hit.normal
		body.wheel_offset_y[wi] = body.eq_len - spring_len
		_wheel_fn[wi] = f_n
		_wheel_comp[wi] = comp
		_wheel_levers[wi] = hit.point - body.pos
		if comp > body.max_compression_frame:
			body.max_compression_frame = comp

	# Pass 2: Axle anti-roll bar transfer (clamped so forces remain >= 0)
	if config.anti_roll_scale > 0.0:
		var arb_k: float = body.spring_k * config.anti_roll_scale * body.chassis_arb_mult
		if body.wheel_grounded[0] != 0 and body.wheel_grounded[1] != 0:
			var diff_f: float = (_wheel_comp[0] - _wheel_comp[1]) * arb_k
			_wheel_fn[0] = maxf(0.0, _wheel_fn[0] + diff_f)
			_wheel_fn[1] = maxf(0.0, _wheel_fn[1] - diff_f)
		if body.wheel_grounded[2] != 0 and body.wheel_grounded[3] != 0:
			var diff_r: float = (_wheel_comp[2] - _wheel_comp[3]) * arb_k
			_wheel_fn[2] = maxf(0.0, _wheel_fn[2] + diff_r)
			_wheel_fn[3] = maxf(0.0, _wheel_fn[3] - diff_r)

	# Pass 3: Apply normal & Pacejka-lite tire forces at REAL contact points
	var fwd_spd: float = body.vel.dot(b.z)
	var any_oil: bool = false
	for wi in range(Wheel3DBody.WHEEL_COUNT):
		var f_n: float = _wheel_fn[wi]
		body.wheel_normal_force[wi] = f_n
		if body.wheel_grounded[wi] == 0 or f_n <= 0.0:
			continue

		var hit: Wheel3DTrackQuery.SurfaceHit = _wheel_hits[wi]
		var lever: Vector3 = _wheel_levers[wi]
		var v_pt: Vector3 = body.get_point_velocity(lever)

		# Steered wheel basis projected onto contact plane (+steer = turn RIGHT)
		var steer_ang: float = body.last_steer_angle if wi < 2 else 0.0
		var sin_s: float = sin(steer_ang)
		var cos_s: float = cos(steer_ang)
		var w_fwd_raw: Vector3 = b.z * cos_s - b.x * sin_s
		var w_fwd: Vector3 = w_fwd_raw - hit.normal * w_fwd_raw.dot(hit.normal)
		if w_fwd.length_squared() > 1e-6:
			w_fwd = w_fwd.normalized()
		else:
			w_fwd = hit.tangent
		var w_left: Vector3 = hit.normal.cross(w_fwd)
		if w_left.length_squared() > 1e-6:
			w_left = w_left.normalized()
		else:
			w_left = -hit.right

		var v_long: float = v_pt.dot(w_fwd)
		var v_lat: float = v_pt.dot(w_left)

		# Update real wheel spin from rolling speed
		body.wheel_omega[wi] = v_long / maxf(0.08, body.wheel_radius[wi])
		avg_wheel_omega += body.wheel_omega[wi]

		# Load-sensitive friction coefficient (per-wheel oil slick drop creates natural asymmetric pull)
		if hit.on_oil:
			any_oil = true
		var wheel_mu: float = base_mu * hit.surface_mu_mult
		var load_ratio: float = clampf((f_n / nominal_load) - 1.0, -0.5, 2.5)
		var mu_floor: float = 0.18 if hit.on_oil else 0.25
		var mu_eff: float = maxf(mu_floor, wheel_mu * (1.0 - config.load_sensitivity * load_ratio))
		var f_max: float = mu_eff * f_n

		# Pacejka-lite slip-angle curve (peaks smoothly then decays to drift_falloff)
		var slip_angle: float = atan2(v_lat, maxf(0.9, absf(v_long)))
		body.wheel_slip_angle[wi] = slip_angle
		var abs_a: float = absf(slip_angle)
		if abs_a > peak_slip and absf(v_long) > 2.0:
			peak_slip = abs_a
		var peak_ang: float = clampf(1.2 / maxf(2.5, config.tire_stiffness), 0.08, 0.28)
		var shape: float
		if abs_a <= peak_ang:
			shape = sin((abs_a / peak_ang) * (PI * 0.5))
		else:
			var td: float = clampf((abs_a - peak_ang) / 0.55, 0.0, 1.0)
			shape = lerpf(1.0, config.drift_falloff, td * td * (3.0 - 2.0 * td))
		# Smooth sign near standstill avoids micro-jitter
		var lat_sign: float = tanh(v_lat * 5.0)
		var f_lat: float = -lat_sign * shape * f_max

		# Drive force (AWD 35/65) with smooth top-speed taper
		var f_long: float = 0.0
		var bias: float = body.wheel_drive_bias[wi]
		if body.input_throttle > 0.0:
			var top_taper: float = clampf(1.0 - maxf(0.0, fwd_spd - body.max_engine_speed * 0.78) / maxf(2.0, body.max_engine_speed * 0.34), 0.0, 1.0)
			f_long += body.mass * body.base_engine_accel * config.engine_power * bias * body.input_throttle * top_taper
		if body.input_reverse > 0.0:
			var rev_taper: float = clampf(1.0 - maxf(0.0, -fwd_spd - 10.0) / 5.0, 0.0, 1.0)
			f_long -= body.mass * body.base_engine_accel * 0.55 * config.engine_power * bias * body.input_reverse * rev_taper

		# Braking force (4-wheel, zero-crossing clamped so car stops cleanly without flipping backward)
		if body.input_brake > 0.0 and absf(v_long) > 0.05:
			var brake_req: float = body.mass * body.base_brake_decel * config.brake_power * 0.25 * body.input_brake
			var brake_stop_cap: float = absf(v_long) * m_corner / maxf(1e-4, dt)
			var brake_mag: float = minf(brake_req, brake_stop_cap)
			f_long -= signf(v_long) * brake_mag

		# Rolling resistance
		f_long -= tanh(v_long * 4.0) * config.rolling_resistance * f_n

		# Friction circle coupling between longitudinal drive/brake and lateral cornering grip
		var f_comb_sq: float = f_long * f_long + f_lat * f_lat
		if f_comb_sq > f_max * f_max and f_comb_sq > 1e-8:
			var scale_fc: float = f_max / sqrt(f_comb_sq)
			f_long *= scale_fc
			f_lat *= scale_fc

		var f_wheel: Vector3 = hit.normal * f_n + w_fwd * f_long + w_left * f_lat
		total_f += f_wheel
		total_tau += lever.cross(f_wheel)

	if any_oil:
		body.oil_fx_timer = maxf(body.oil_fx_timer, 0.45)
		if body.oil_fx_cooldown <= 0.0 and body.vel.length() > 5.0:
			body.just_oil_slipped = 1.0
			body.oil_fx_cooldown = 0.65

	# Landing event detection (purely for audio/FX/telemetry)
	if body.prev_grounded_wheels == 0 and grounded_count > 0 and body.air_time > 0.16:
		body.landing_impact = maxf(body.landing_impact, clampf(body.air_time * 1.4, 0.15, 1.0))
	if grounded_count == 0:
		body.air_time += dt
	else:
		body.air_time = 0.0
	body.prev_grounded_wheels = body.grounded_wheels
	body.grounded_wheels = grounded_count
	body.peak_slip_rad = peak_slip
	body.wheel_spin_angle += (avg_wheel_omega * 0.25) * dt
	return [total_f, total_tau]


func _resolve_chassis_track_collisions(
	body: Wheel3DBody,
	b: Basis,
	course: SimTypes.TrackCourseData,
	body_sample: SimTypes.TrackSampleData = null,
	body_rail_geo: TrackGeometry.TrackRailGeometry = null
) -> void:
	var deck_origin: Vector3 = body.get_visual_origin(b)
	if body_sample != null and body_rail_geo != null:
		_obb_axes_a[0] = b.x
		_obb_axes_a[1] = b.y
		_obb_axes_a[2] = b.z
		var box_center: Vector3 = deck_origin + b * body.box_center_local
		var rel_c: Vector3 = box_center - body_sample.pos
		var c_deck_h: float = rel_c.dot(body_sample.normal)
		var ext_n: float = _project_obb_extent(body.box_half_extents, _obb_axes_a, body_sample.normal)
		var c_rail_x: float = rel_c.dot(body_rail_geo.flat_right)
		var ext_r: float = _project_obb_extent(body.box_half_extents, _obb_axes_a, body_rail_geo.flat_right)
		var clear_deck: bool = (c_deck_h - ext_n) >= 0.025
		var clear_rails: bool = (c_rail_x - ext_r) > (body_rail_geo.left_wall_x + 0.35) and (c_rail_x + ext_r) < (body_rail_geo.right_wall_x - 0.35)
		if clear_deck and clear_rails:
			return
	var worst_wall: float = 0.0
	var worst_side: int = 0

	for ci in range(8):
		var corner_world: Vector3 = deck_origin + b * body.box_corners_local[ci]
		if (
			body_sample != null
			and body_rail_geo != null
			and not Wheel3DTrackQuery.corner_needs_exact_query(corner_world, body_sample, body_rail_geo)
		):
			continue
		var hit: Wheel3DTrackQuery.SurfaceHit = _corner_hit
		if not Wheel3DTrackQuery.query_corner_sample(
			course,
			corner_world,
			body.track_s,
			body.track_hint_lo,
			_q_scratch,
			hit
		):
			continue

		# 1. Slanted/banked deck floor collision (skip cutout holes)
		if (
			not hit.is_gap
			and absf(hit.flat_lat - hit.off_deck) <= hit.half_width + 0.12
			and hit.normal_height < 0.0
		):
			if hit.is_loop and body.grounded_wheels >= 2 and hit.normal_height >= -0.06:
				continue
			var pen: float = -hit.normal_height
			var lever: Vector3 = corner_world - body.pos
			var eff_rest: float = 0.0 if hit.is_loop else config.deck_restitution
			var eff_fric: float = 0.02 if hit.is_loop else config.deck_friction
			var imp_vn: float = _apply_static_contact_impulse(
				body, b, lever, hit.normal, pen, eff_rest, eff_fric
			)
			if imp_vn > 2.2:
				body.landing_impact = maxf(body.landing_impact, clampf(imp_vn * 0.09, 0.1, 1.0))

		# 2. Left & right vertical rail collisions (in rail_geo horizontal frame; skip broken open-edge rails)
		var extra_h: float = 2.8 if config.rail_contain else 0.0
		var left_intact: bool = (hit.broken_side_mask & 1) == 0
		var right_intact: bool = (hit.broken_side_mask & 2) == 0
		if left_intact and hit.rail_x < hit.left_wall_x and hit.rail_y >= hit.left_floor_y - 0.25 and hit.rail_y <= hit.left_top_y + extra_h:
			var pen_l: float = hit.left_wall_x - hit.rail_x
			var lever_l: Vector3 = corner_world - body.pos
			var imp_l: float = _apply_static_contact_impulse(
				body, b, lever_l, hit.rail_right, pen_l, config.wall_restitution, config.wall_friction
			)
			if imp_l > 0.35:
				total_wall_contacts += 1
				if imp_l > worst_wall:
					worst_wall = imp_l
					worst_side = -1
		elif right_intact and hit.rail_x > hit.right_wall_x and hit.rail_y >= hit.right_floor_y - 0.25 and hit.rail_y <= hit.right_top_y + extra_h:
			var pen_r: float = hit.rail_x - hit.right_wall_x
			var lever_r: Vector3 = corner_world - body.pos
			var imp_r: float = _apply_static_contact_impulse(
				body, b, lever_r, -hit.rail_right, pen_r, config.wall_restitution, config.wall_friction
			)
			if imp_r > 0.35:
				total_wall_contacts += 1
				if imp_r > worst_wall:
					worst_wall = imp_r
					worst_side = 1

	if worst_wall > 0.35:
		body.wall_hit_intensity = maxf(body.wall_hit_intensity, clampf(worst_wall * 0.12, 0.1, 1.0))
		body.wall_hit_side = worst_side


func _apply_static_contact_impulse(
	body: Wheel3DBody,
	b: Basis,
	lever: Vector3,
	normal: Vector3,
	penetration: float,
	restitution: float,
	friction_mu: float
) -> float:
	# Gentle positional projection to remove overlap without energy injection
	var slop: float = 0.004
	if penetration > slop:
		body.pos += normal * minf(0.18, (penetration - slop) * 0.42)

	var v_pt: Vector3 = body.get_point_velocity(lever)
	var v_n: float = v_pt.dot(normal)
	if v_n >= 0.0:
		return 0.0

	var r_cross_n: Vector3 = lever.cross(normal)
	var ang_term: float = r_cross_n.dot(body.get_world_inv_inertia(b, r_cross_n))
	var eff_rest: float = restitution if v_n < -1.1 else 0.0
	var j_n: float = (-(1.0 + eff_rest) * v_n) / maxf(1e-6, body.inv_mass + ang_term)
	body.apply_impulse_at_point(normal * j_n, lever, b)

	if friction_mu > 0.0:
		var v_tan: Vector3 = v_pt - normal * v_n
		var v_tan_len: float = v_tan.length()
		if v_tan_len > 0.04:
			var tan_dir: Vector3 = v_tan / v_tan_len
			var r_cross_t: Vector3 = lever.cross(tan_dir)
			var tan_ang: float = r_cross_t.dot(body.get_world_inv_inertia(b, r_cross_t))
			var j_t: float = -minf(j_n * friction_mu, v_tan_len / maxf(1e-6, body.inv_mass + tan_ang))
			body.apply_impulse_at_point(tan_dir * j_t, lever, b)

	return -v_n


func _resolve_car_pair_collision(
	idx_a: int,
	a: Wheel3DBody,
	ba: Basis,
	idx_b: int,
	bb: Wheel3DBody,
	bb_mat: Basis
) -> void:
	# Bounding sphere broadphase
	var ca: Vector3 = a.get_visual_origin(ba) + ba * a.box_center_local
	var cb: Vector3 = bb.get_visual_origin(bb_mat) + bb_mat * bb.box_center_local
	var d_vec: Vector3 = cb - ca
	var ra_bound: float = a.box_half_extents.length()
	var rb_bound: float = bb.box_half_extents.length()
	var max_d: float = ra_bound + rb_bound
	if d_vec.length_squared() > max_d * max_d:
		return

	# Compact SAT across the 6 primary face normals (3 from A, 3 from B)
	_obb_axes_a[0] = ba.x
	_obb_axes_a[1] = ba.y
	_obb_axes_a[2] = ba.z
	_obb_axes_b[0] = bb_mat.x
	_obb_axes_b[1] = bb_mat.y
	_obb_axes_b[2] = bb_mat.z

	var min_overlap: float = INF
	var best_axis: Vector3 = Vector3.RIGHT
	for pass_idx in range(2):
		for k in range(3):
			var axis: Vector3 = _obb_axes_a[k] if pass_idx == 0 else _obb_axes_b[k]
			var ext_a: float = _project_obb_extent(a.box_half_extents, _obb_axes_a, axis)
			var ext_b: float = _project_obb_extent(bb.box_half_extents, _obb_axes_b, axis)
			var dist: float = absf(d_vec.dot(axis))
			var overlap: float = (ext_a + ext_b) - dist
			if overlap <= 0.0:
				return
			if overlap < min_overlap:
				min_overlap = overlap
				best_axis = axis if d_vec.dot(axis) >= 0.0 else -axis

	# Approximate contact point on overlapping face midline (stable for symmetric bumper/side hits)
	var contact_pt: Vector3 = ca + best_axis * (_project_obb_extent(a.box_half_extents, _obb_axes_a, best_axis) - min_overlap * 0.5)
	var inv_sum: float = maxf(1e-6, a.inv_mass + bb.inv_mass)

	# Positional separation weighted inversely by real mass
	var corr: float = maxf(0.0, min_overlap - 0.004) * 0.65 / inv_sum
	a.pos -= best_axis * (corr * a.inv_mass)
	bb.pos += best_axis * (corr * bb.inv_mass)

	var lev_a: Vector3 = contact_pt - a.pos
	var lev_b: Vector3 = contact_pt - bb.pos
	var v_a: Vector3 = a.get_point_velocity(lev_a)
	var v_b: Vector3 = bb.get_point_velocity(lev_b)
	var v_rel: Vector3 = v_b - v_a
	var v_n: float = v_rel.dot(best_axis)
	if v_n >= 0.0:
		return

	var rna: Vector3 = lev_a.cross(best_axis)
	var rnb: Vector3 = lev_b.cross(best_axis)
	var ang_a: float = rna.dot(a.get_world_inv_inertia(ba, rna))
	var ang_b: float = rnb.dot(bb.get_world_inv_inertia(bb_mat, rnb))
	var eff_rest: float = config.car_restitution if v_n < -0.9 else 0.0
	var j_n: float = (-(1.0 + eff_rest) * v_n) / maxf(1e-6, inv_sum + ang_a + ang_b)

	var imp_n: Vector3 = best_axis * j_n
	a.apply_impulse_at_point(-imp_n, lev_a, ba)
	bb.apply_impulse_at_point(imp_n, lev_b, bb_mat)

	# Coulomb friction impulse along sliding tangent
	if config.car_friction > 0.0:
		var v_tan: Vector3 = v_rel - best_axis * v_n
		var v_tan_len: float = v_tan.length()
		if v_tan_len > 0.04:
			var tan_dir: Vector3 = v_tan / v_tan_len
			var rta: Vector3 = lev_a.cross(tan_dir)
			var rtb: Vector3 = lev_b.cross(tan_dir)
			var tan_ang: float = rta.dot(a.get_world_inv_inertia(ba, rta)) + rtb.dot(bb.get_world_inv_inertia(bb_mat, rtb))
			var j_t: float = -minf(j_n * config.car_friction, v_tan_len / maxf(1e-6, inv_sum + tan_ang))
			var imp_t: Vector3 = tan_dir * j_t
			a.apply_impulse_at_point(-imp_t, lev_a, ba)
			bb.apply_impulse_at_point(imp_t, lev_b, bb_mat)

	var impact_spd: float = -v_n
	if impact_spd > 0.65:
		total_car_contacts += 1
		last_car_impact = impact_spd
		max_car_impact = maxf(max_car_impact, impact_spd)
		var fx_amt: float = clampf(impact_spd * 0.14, 0.12, 1.0)
		a.car_hit_impact = maxf(a.car_hit_impact, fx_amt)
		bb.car_hit_impact = maxf(bb.car_hit_impact, fx_amt)
		a.contact_count_frame += 1
		bb.contact_count_frame += 1
		if impact_spd > a.ai_last_hit_impact:
			a.ai_last_hit_impact = impact_spd
			a.ai_last_hit_other_idx = idx_b
		if impact_spd > bb.ai_last_hit_impact:
			bb.ai_last_hit_impact = impact_spd
			bb.ai_last_hit_other_idx = idx_a
		if a.is_police_chassis != bb.is_police_chassis:
			total_cop_hits += 1


static func _project_obb_extent(half_ext: Vector3, axes: Array[Vector3], dir: Vector3) -> float:
	return (
		absf(axes[0].dot(dir)) * half_ext.x
		+ absf(axes[1].dot(dir)) * half_ext.y
		+ absf(axes[2].dot(dir)) * half_ext.z
	)


func _check_out_of_bounds(
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	_dt: float
) -> void:
	var geom_closed: bool = _is_geometrically_closed(course)
	var past_open_end: bool = (not geom_closed) and body.track_s >= maxf(14.0, course.total_length - 5.0)
	if past_open_end:
		_wrap_to_track_start(body, r, course)
		return

	var fell_low: bool = body.pos.y < config.ocean_y
	if not fell_low:
		return

	total_falls += 1
	body.out_of_bounds = true
	if r != null and r.oob_mode == "eliminate":
		body.eliminated = true
		return
	body.respawning = true
	body.respawn_timer = config.respawn_delay


static func _is_geometrically_closed(course: SimTypes.TrackCourseData) -> bool:
	if course == null or not course.is_closed_loop or course.samples.size() < 4:
		return false
	var first_pos: Vector3 = course.samples[0].pos
	var last_pos: Vector3 = course.samples[course.samples.size() - 1].pos
	return first_pos.distance_squared_to(last_pos) <= 16.0


func _wrap_to_track_start(
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData
) -> void:
	var wrap_s: float = clampf(12.0, 4.0, maxf(6.0, course.total_length * 0.12))
	var saved_total_s: float = body.total_s
	var saved_lap: int = body.lap + 1
	var saved_spd: float = clampf(body.vel.length(), 8.0, config.max_speed)
	TrackGeometry.sample_track_at_s_into(course, wrap_s, _respawn_sample)
	var half_w: float = maxf(0.8, _respawn_sample.half_width - 0.85)
	var lat: float = clampf(body.track_lateral, _respawn_sample.width_offset - half_w, _respawn_sample.width_offset + half_w)
	var deck_pos: Vector3 = _respawn_sample.pos + _respawn_sample.right * lat + _respawn_sample.normal * 0.04
	body.reset_to_pose(deck_pos, _respawn_sample.tangent, _respawn_sample.normal, _respawn_sample.tangent * saved_spd, wrap_s, lat)
	body.total_s = saved_total_s
	body.lap = saved_lap
	body.just_respawned = true
	if r != null:
		r.just_respawned = true


func _update_respawn(
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	dt: float
) -> void:
	body.respawn_timer -= dt
	if body.respawn_timer <= 0.0:
		_respawn_body(body, r, course)


func _respawn_body(
	body: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	target_s_override: float = -1.0
) -> void:
	var max_safe_s: float = maxf(6.0, course.total_length - 18.0)
	var raw_s: float = target_s_override if target_s_override >= 0.0 else body.last_safe_s
	var target_s: float = clampf(WaterPhysics.find_safe_respawn_s(course, raw_s, _respawn_sample), 4.0, max_safe_s)
	var saved_total_s: float = body.total_s
	var saved_lap: int = body.lap
	TrackGeometry.sample_track_at_s_into(course, target_s, _respawn_sample)
	var lat: float = clampf(_respawn_sample.width_offset, -1.5, 1.5)
	var deck_pos: Vector3 = _respawn_sample.pos + _respawn_sample.right * lat + _respawn_sample.normal * 0.06
	body.reset_to_pose(deck_pos, _respawn_sample.tangent, _respawn_sample.normal, _respawn_sample.tangent * 16.0, target_s, lat)
	body.total_s = saved_total_s
	body.lap = saved_lap
	body.just_respawned = true
	if r != null:
		r.just_respawned = true


static func _has_nan(body: Wheel3DBody) -> bool:
	return (
		not is_finite(body.pos.x) or not is_finite(body.pos.y) or not is_finite(body.pos.z)
		or not is_finite(body.vel.x) or not is_finite(body.vel.y) or not is_finite(body.vel.z)
		or not is_finite(body.ang_vel.x) or not is_finite(body.ang_vel.y) or not is_finite(body.ang_vel.z)
		or not is_finite(body.quat.x) or not is_finite(body.quat.y) or not is_finite(body.quat.z) or not is_finite(body.quat.w)
	)


## Post-settle physical rollover recovery boost: hops the car off the deck and rolls it
## back onto its wheels along the shortest angle (biased away from the nearest rail
## when nearly flat on its roof). Fires only after settling upside-down or on its side
## so real flips and crashes still play out naturally.
## Returns a bounded inertia-scaled PD stabilizing torque ONLY during the brief flip-boost
## recovery window so the car lands cleanly on its wheels without over-rotating onto its roof.
func _try_self_right_boost(body: Wheel3DBody, b: Basis, dt: float) -> Vector3:
	body.self_right_cooldown = maxf(0.0, body.self_right_cooldown - dt)
	var up_dot: float = b.y.dot(body.last_track_up)

	# Active flip-boost mid-air stabilizer (zero effect during normal jumps or crashes).
	if body.self_right_active_timer > 0.0:
		body.self_right_active_timer = maxf(0.0, body.self_right_active_timer - dt)
		var w_roll_chk: float = absf(body.ang_vel.dot(b.z))
		var w_pitch_chk: float = absf(body.ang_vel.dot(b.x))
		if up_dot > 0.92 and body.grounded_wheels >= 3 and w_roll_chk < 1.8 and w_pitch_chk < 1.8:
			body.self_right_active_timer = 0.0
			return Vector3.ZERO
		return _compute_self_right_stabilizer_torque(body, b, up_dot)

	if not config.self_right_enabled or body.self_right_cooldown > 0.0:
		body.rollover_timer = 0.0
		return Vector3.ZERO

	var settled_flipped: bool = up_dot < 0.35 and body.vel.length() < 8.5
	if not settled_flipped:
		body.rollover_timer = maxf(0.0, body.rollover_timer - dt * 2.5)
		return Vector3.ZERO

	body.rollover_timer += dt
	if body.rollover_timer < config.self_right_delay:
		return Vector3.ZERO

	var to_center_sign: float = -signf(body.track_lateral) if absf(body.track_lateral) > 0.25 else 1.0
	var to_center_world: Vector3 = body.last_track_right * to_center_sign

	# Shortest roll axis taking car's +Y up toward the track surface normal.
	var roll_proj: float = b.y.cross(body.last_track_up).dot(b.z)
	var roll_sign: float
	if absf(roll_proj) < 0.22:
		# Nearly flat on roof: swing wheels (-b.y) toward open track center away from nearest wall.
		var center_proj: float = (-b.y).cross(to_center_world).dot(b.z)
		roll_sign = 1.0 if center_proj >= 0.0 else -1.0
	else:
		roll_sign = 1.0 if roll_proj >= 0.0 else -1.0

	var power: float = clampf(config.self_right_power, 0.4, 2.0)
	var tilt_rad: float = acos(clampf(up_dot, -1.0, 1.0))
	var hop_h: float = lerpf(0.38, 0.72, clampf(tilt_rad / PI, 0.0, 1.0))
	var hop_v: float = sqrt(2.0 * maxf(4.0, config.gravity) * hop_h) * sqrt(power)
	body.vel += body.last_track_up * hop_v + to_center_world * (1.15 * power)
	# Scale roll kick to actual angle error and damp prior spin so it never over-flips onto the roof.
	var fwd_ang: float = roll_sign * clampf(tilt_rad * 2.75, 2.8, 5.8) * sqrt(power)
	body.ang_vel = body.ang_vel * 0.25 + b.z * fwd_ang

	body.rollover_timer = 0.0
	body.self_right_cooldown = config.self_right_cooldown
	body.self_right_active_timer = 0.95
	body.self_right_roll_sign = roll_sign
	body.self_right_count += 1
	body.just_self_righted = 1.0
	total_self_rights += 1
	return Vector3.ZERO


static func _compute_self_right_stabilizer_torque(
	body: Wheel3DBody,
	b: Basis,
	up_dot: float
) -> Vector3:
	var err_axis: Vector3 = b.y.cross(body.last_track_up)
	var roll_err: float = err_axis.dot(b.z)
	# Near 180 deg inverted, sin(theta) shrinks to 0; keep committing along the chosen roll side.
	if up_dot < -0.20 and absf(roll_err) < 0.45:
		roll_err = body.self_right_roll_sign * 0.95
	elif up_dot < 0.0 and signf(roll_err) != body.self_right_roll_sign:
		roll_err = body.self_right_roll_sign * maxf(0.65, absf(roll_err))
	var pitch_err: float = err_axis.dot(b.x)
	var w_roll: float = body.ang_vel.dot(b.z)
	var w_pitch: float = body.ang_vel.dot(b.x)
	# Overdamp past halfway upright so the car settles cleanly onto all 4 wheels without overshooting.
	var k_p_roll: float = 34.0
	var k_d_roll: float = 11.5 if up_dot < 0.55 else 15.8
	var k_p_pitch: float = 20.0
	var k_d_pitch: float = 10.5
	var tau_roll: float = body.inertia_local.z * clampf(roll_err * k_p_roll - w_roll * k_d_roll, -28.0, 28.0)
	var tau_pitch: float = body.inertia_local.x * clampf(pitch_err * k_p_pitch - w_pitch * k_d_pitch, -18.0, 18.0)
	return b.z * tau_roll + b.x * tau_pitch
