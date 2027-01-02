class_name Wheel3DBody extends RefCounted
## Persistent per-vehicle 3D rigid-body state + 4 wheel corners for Wheel3DPhysics.
## Local frame EXACTLY matches car_mesh_builder.gd:
##   +X = LEFT (-r.right)
##   +Y = UP   (r.up)
##   +Z = FORWARD (r.forward)
## Wheel index order: 0=FL, 1=FR, 2=RL, 3=RR.
## Positive steer angle = turn RIGHT (rotates +Z forward toward -X right).

const WHEEL_COUNT: int = 4
const IDX_FL: int = 0
const IDX_FR: int = 1
const IDX_RL: int = 2
const IDX_RR: int = 3

const DEFAULT_FRONT_Z: float = 0.41
const DEFAULT_REAR_Z: float = -0.40
const DEFAULT_FRONT_X: float = 0.31
const DEFAULT_REAR_X: float = 0.335
const DEFAULT_FRONT_Y: float = 0.165
const DEFAULT_REAR_Y: float = 0.180
const MAX_STEER_RAD: float = 0.52

# Rigid-body dynamic state (world space, pos is Center of Mass)
var pos: Vector3 = Vector3.ZERO
var vel: Vector3 = Vector3.ZERO
var quat: Quaternion = Quaternion.IDENTITY
var ang_vel: Vector3 = Vector3.ZERO

# Chassis-derived physical properties
var chassis_id: String = "apex-proto"
var is_police_chassis: bool = false
var _base_mass_raw: float = 1.2
var _base_mass_mult: float = 1.0
var _base_inertia_unit: Vector3 = Vector3(0.20, 0.23, 0.075)
var chassis_arb_mult: float = 1.0
var mass: float = 1.2
var inv_mass: float = 1.0 / 1.2
var box_half_extents: Vector3 = Vector3(0.35, 0.21, 0.66)
var box_center_local: Vector3 = Vector3(0.0, 0.24, 0.0)
var com_local_offset: Vector3 = Vector3(0.0, 0.19, 0.02)
var base_com_y: float = 0.19
var inertia_local: Vector3 = Vector3(0.24, 0.28, 0.09)
var inv_inertia_local: Vector3 = Vector3(1.0 / 0.24, 1.0 / 0.28, 1.0 / 0.09)
var chassis_grip_mult: float = 1.0
var chassis_drag_coeff: float = 0.014
var chassis_downforce_coeff: float = 0.024
var base_engine_accel: float = 15.5
var base_brake_decel: float = 20.0
var max_engine_speed: float = 32.0

# Derived suspension parameters (recomputed when config changes)
var spring_k: float = 100.0
var spring_c: float = 8.0
var rest_len: float = 0.20
var max_travel: float = 0.16
var min_len: float = 0.04
var eq_len: float = 0.14
var wheel_radius_f: float = 0.165
var wheel_radius_r: float = 0.180
var _cached_cfg_key_g: float = -1.0
var _cached_cfg_key_f: float = -1.0
var _cached_cfg_key_z: float = -1.0
var _cached_cfg_key_r: float = -1.0
var _cached_cfg_key_t: float = -1.0
var _cached_cfg_key_com: float = -1.0
var _cached_cfg_key_cop_m: float = -1.0

# Pre-allocated local wheel mount coordinates (relative to visual chassis origin y=0)
var wheel_mount_x: PackedFloat32Array = PackedFloat32Array([0.31, -0.31, 0.335, -0.335])
var wheel_mount_z: PackedFloat32Array = PackedFloat32Array([0.41, 0.41, -0.40, -0.40])
var wheel_static_y: PackedFloat32Array = PackedFloat32Array([0.165, 0.165, 0.180, 0.180])
var wheel_radius: PackedFloat32Array = PackedFloat32Array([0.165, 0.165, 0.180, 0.180])
var wheel_drive_bias: PackedFloat32Array = PackedFloat32Array([0.175, 0.175, 0.325, 0.325])

# Per-wheel live contact & telemetry state
var wheel_grounded: PackedByteArray = PackedByteArray([0, 0, 0, 0])
var wheel_spring_len: PackedFloat32Array = PackedFloat32Array([0.14, 0.14, 0.14, 0.14])
var wheel_compression: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_prev_comp: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_normal_force: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_slip_angle: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_offset_y: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_omega: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var wheel_contact_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var wheel_contact_normal: Array[Vector3] = [Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP]

# 8 chassis bounding-box corners relative to visual chassis origin (pre-allocated)
var box_corners_local: Array[Vector3] = [
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
]

# Driver inputs (populated by Wheel3DDriver or user input)
var input_steer: float = 0.0 # -1 left .. +1 right
var input_throttle: float = 0.0 # 0 .. 1
var input_brake: float = 0.0 # 0 .. 1
var input_reverse: float = 0.0 # 0 .. 1

# Track & lifecycle tracking
var track_hint_lo: int = -1
var track_s: float = 0.0
var prev_track_s: float = 0.0
var total_s: float = 0.0
var lap: int = 0
var track_lateral: float = 0.0
var track_lat_vel: float = 0.0
var last_safe_s: float = 12.0
var out_of_bounds: bool = false
var off_track: bool = false
var ghost_timer: float = 0.0
var respawning: bool = false
var just_respawned: bool = false
var respawn_timer: float = 0.0
var eliminated: bool = false
var grounded_wheels: int = 0
var prev_grounded_wheels: int = 0
var air_time: float = 0.0
var wall_hit_intensity: float = 0.0
var wall_hit_side: int = 0
var landing_impact: float = 0.0
var car_hit_impact: float = 0.0
var peak_slip_rad: float = 0.0
var last_accel_g: float = 1.0
var prev_vel: Vector3 = Vector3.ZERO
var wheel_spin_angle: float = 0.0
var steer_visual_rad: float = 0.0
var last_steer_angle: float = 0.0
var contact_count_frame: int = 0
var max_compression_frame: float = 0.0
var body_roll_rad: float = 0.0
var body_pitch_rad: float = 0.0
var is_stalled: bool = false
var stall_timer: float = 0.0
var reverse_recovery_timer: float = 0.0
var reverse_recovery_steer: float = 0.0
var prev_on_loop: bool = false
var last_track_up: Vector3 = Vector3.UP
var last_track_right: Vector3 = Vector3.RIGHT
var rollover_timer: float = 0.0
var self_right_cooldown: float = 0.0
var self_right_count: int = 0
var just_self_righted: float = 0.0
var self_right_active_timer: float = 0.0
var self_right_roll_sign: float = 1.0

# Scratch values for anti-roll and driver memory
var ai_desired_speed: float = 20.0
var ai_maneuver: int = 0
var ai_target_lat: float = 0.0
var ai_overtake_timer: float = 0.0
var ai_overtake_side: float = 0.0

# Cop-racer duel state (owned by Wheel3DDriver & Wheel3DPhysics)
var ai_telegraph_timer: float = 0.0
var ai_telegraph_side: float = 0.0
var ai_strike_timer: float = 0.0
var ai_strike_side: float = 0.0
var ai_maneuver_cooldown: float = 0.0
var ai_recovery_timer: float = 0.0
var ai_boost_timer: float = 0.0
var ai_boost_cooldown: float = 0.0
var ai_juke_timer: float = 0.0
var ai_juke_side: float = 0.0
var ai_last_hit_other_idx: int = -1
var ai_last_hit_impact: float = 0.0
var ai_just_boosted: float = 0.0
var ai_booster_fx_timer: float = 0.0
var ai_use_combat_target: bool = false
var ai_combat_target_world: Vector3 = Vector3.ZERO
var ai_fwd_escape_timer: float = 0.0
var ai_fwd_escape_steer: float = 0.0
var role_id: String = "racer"
var ai_skill: float = 0.85
var ai_effective_skill: float = 0.85
var ai_apex_noise_phase: float = 0.0

# Non-cutout hazard state (oil slicks & booster pads; sweepers intentionally ignored)
var pad_boost_timer: float = 0.0
var pad_boost_strength: float = 1.0
var booster_pad_cooldown: float = 0.0
var oil_fx_timer: float = 0.0
var oil_fx_cooldown: float = 0.0
var just_oil_slipped: float = 0.0

# Production lifecycle coordination (owned by Wheel3DSimRunner; untouched in Lab)
var external_active: bool = true
var water_flow_boost: float = 0.0
var prev_lap_tracked: int = 0
var course_override: SimTypes.TrackCourseData = null


func init_from_racer(r: StartingGrid.GridRacerState, cfg: Wheel3DConfig) -> void:
	chassis_id = r.customization.chassis if (r != null and r.customization != null) else "apex-proto"
	role_id = r.role_id if r != null else "racer"
	ai_skill = clampf(r.ai_skill if r != null else 0.85, 0.35, 1.0)
	ai_effective_skill = ai_skill
	ai_apex_noise_phase = float(absi((r.id if r != null else "car").hash()) % 628) * 0.01
	_configure_chassis_properties(chassis_id, r.spec if r != null else null)
	_build_box_corners()
	sync_config_cache(cfg)
	if r != null:
		reset_to_pose(r.pos, r.forward, r.up, r.vel, r.s, r.lateral)


func sync_config_cache(cfg: Wheel3DConfig) -> void:
	var eff_cop_m: float = cfg.cop_mass_mult if is_police_chassis else _base_mass_mult
	if (
		cfg.gravity == _cached_cfg_key_g
		and cfg.suspension_freq_hz == _cached_cfg_key_f
		and cfg.damping_ratio == _cached_cfg_key_z
		and cfg.rest_length == _cached_cfg_key_r
		and cfg.suspension_travel == _cached_cfg_key_t
		and cfg.com_height_scale == _cached_cfg_key_com
		and eff_cop_m == _cached_cfg_key_cop_m
	):
		return
	_cached_cfg_key_g = cfg.gravity
	_cached_cfg_key_f = cfg.suspension_freq_hz
	_cached_cfg_key_z = cfg.damping_ratio
	_cached_cfg_key_r = cfg.rest_length
	_cached_cfg_key_t = cfg.suspension_travel
	_cached_cfg_key_com = cfg.com_height_scale
	_cached_cfg_key_cop_m = eff_cop_m

	mass = clampf(_base_mass_raw * eff_cop_m, 0.75, 4.8)
	inv_mass = 1.0 / mass
	var ix: float = maxf(0.06, mass * _base_inertia_unit.x)
	var iy: float = maxf(0.08, mass * _base_inertia_unit.y)
	var iz: float = maxf(0.04, mass * _base_inertia_unit.z)
	inertia_local = Vector3(ix, iy, iz)
	inv_inertia_local = Vector3(1.0 / ix, 1.0 / iy, 1.0 / iz)

	com_local_offset.y = clampf(base_com_y * cfg.com_height_scale, 0.09, 0.62)
	var m_corner: float = mass * 0.25
	var omega_n: float = TAU * cfg.suspension_freq_hz
	spring_k = m_corner * omega_n * omega_n
	spring_c = 2.0 * cfg.damping_ratio * sqrt(maxf(1e-4, spring_k * m_corner))
	rest_len = cfg.rest_length
	max_travel = minf(cfg.suspension_travel, rest_len - 0.02)
	min_len = maxf(0.02, rest_len - max_travel)
	var static_sag: float = (m_corner * maxf(0.5, cfg.gravity)) / maxf(1.0, spring_k)
	eq_len = clampf(rest_len - static_sag, min_len + 0.015, rest_len - 0.01)


func reset_to_pose(
	deck_pos: Vector3,
	fwd: Vector3,
	up_dir: Vector3,
	init_vel: Vector3,
	s_pos: float,
	lat_pos: float
) -> void:
	var f := Vec3Math.safe_normalize(fwd, Vector3.FORWARD)
	var u := Vec3Math.safe_normalize(up_dir - f * up_dir.dot(f), Vector3.UP)
	var l := Vec3Math.safe_normalize(u.cross(f), Vector3.LEFT)
	# Basis columns: +X = left, +Y = up, +Z = forward
	var b := Basis(l, u, f).orthonormalized()
	quat = b.get_rotation_quaternion().normalized()
	pos = deck_pos + b * com_local_offset
	vel = init_vel
	prev_vel = init_vel
	ang_vel = Vector3.ZERO
	track_s = s_pos
	prev_track_s = s_pos
	total_s = s_pos
	last_safe_s = s_pos
	track_lateral = lat_pos
	track_lat_vel = 0.0
	track_hint_lo = -1
	out_of_bounds = false
	respawning = false
	respawn_timer = 0.0
	grounded_wheels = WHEEL_COUNT
	prev_grounded_wheels = WHEEL_COUNT
	air_time = 0.0
	wall_hit_intensity = 0.0
	wall_hit_side = 0
	landing_impact = 0.0
	car_hit_impact = 0.0
	peak_slip_rad = 0.0
	last_accel_g = 1.0
	stall_timer = 0.0
	is_stalled = false
	reverse_recovery_timer = 0.0
	reverse_recovery_steer = 0.0
	rollover_timer = 0.0
	self_right_cooldown = 0.0
	just_self_righted = 0.0
	self_right_active_timer = 0.0
	self_right_roll_sign = 1.0
	ai_telegraph_timer = 0.0
	ai_telegraph_side = 0.0
	ai_strike_timer = 0.0
	ai_strike_side = 0.0
	ai_maneuver_cooldown = 0.0
	ai_recovery_timer = 0.0
	ai_boost_timer = 0.0
	ai_boost_cooldown = 0.0
	ai_juke_timer = 0.0
	ai_juke_side = 0.0
	ai_last_hit_other_idx = -1
	ai_last_hit_impact = 0.0
	ai_just_boosted = 0.0
	ai_booster_fx_timer = 0.0
	ai_use_combat_target = false
	ai_fwd_escape_timer = 0.0
	ai_fwd_escape_steer = 0.0
	pad_boost_timer = 0.0
	pad_boost_strength = 1.0
	booster_pad_cooldown = 0.0
	oil_fx_timer = 0.0
	oil_fx_cooldown = 0.0
	just_oil_slipped = 0.0
	var init_spd: float = init_vel.dot(f)
	for wi in range(WHEEL_COUNT):
		wheel_grounded[wi] = 1
		wheel_spring_len[wi] = eq_len
		wheel_compression[wi] = maxf(0.0, rest_len - eq_len)
		wheel_prev_comp[wi] = wheel_compression[wi]
		wheel_normal_force[wi] = mass * 0.25 * 13.5
		wheel_slip_angle[wi] = 0.0
		wheel_offset_y[wi] = 0.0
		wheel_omega[wi] = init_spd / maxf(0.08, wheel_radius[wi])


func get_basis() -> Basis:
	return Basis(quat)


func get_visual_origin(b: Basis) -> Vector3:
	return pos - b * com_local_offset


func get_world_inv_inertia(b: Basis, v: Vector3) -> Vector3:
	# Transforms vector v by I_world^-1 = R * diag(inv_I_local) * R^T
	var local_v := b.transposed() * v
	local_v.x *= inv_inertia_local.x
	local_v.y *= inv_inertia_local.y
	local_v.z *= inv_inertia_local.z
	return b * local_v


func get_point_velocity(lever_world: Vector3) -> Vector3:
	return vel + ang_vel.cross(lever_world)


func apply_impulse_at_point(impulse_world: Vector3, lever_world: Vector3, b: Basis) -> void:
	vel += impulse_world * inv_mass
	var ang_imp := lever_world.cross(impulse_world)
	ang_vel += get_world_inv_inertia(b, ang_imp)


func sync_to_racer(r: StartingGrid.GridRacerState, course: SimTypes.TrackCourseData) -> void:
	if r == null:
		return
	var b := Basis(quat)
	var left := b.x
	var up_v := b.y
	var fwd := b.z
	var right_v := -left
	var deck_origin := pos - b * com_local_offset

	r.pos = deck_origin
	r.vel = vel
	r.forward = fwd
	r.up = up_v
	r.right = right_v
	# Single source of physics: zero all cosmetic angle offsets.
	r.pitch_offset = 0.0
	r.roll_offset = 0.0
	r.yaw_offset = 0.0
	r.pitch_vel = -ang_vel.dot(right_v)
	r.roll_vel = ang_vel.dot(fwd)
	r.yaw_vel = ang_vel.dot(up_v)

	r.s = track_s
	r.total_s = total_s
	r.lap = lap
	r.lateral = track_lateral
	r.lateral_vel = track_lat_vel
	var spd: float = vel.length()
	r.speed = spd
	r.top_speed = maxf(r.top_speed, spd)
	r.airborne = grounded_wheels == 0
	r.air_time = air_time
	r.in_ocean = out_of_bounds
	r.respawning = respawning
	r.just_respawned = just_respawned
	r.hidden_for_respawn = respawning
	r.eliminated = eliminated
	r.waiting_to_start = false

	# Real 4-wheel suspension visual mirror
	r.has_wheel_suspension = true
	r.wheel_offset_y_fl = wheel_offset_y[IDX_FL]
	r.wheel_offset_y_fr = wheel_offset_y[IDX_FR]
	r.wheel_offset_y_rl = wheel_offset_y[IDX_RL]
	r.wheel_offset_y_rr = wheel_offset_y[IDX_RR]

	r.wheel_spin = wheel_spin_angle
	r.steer_visual_angle = steer_visual_rad
	r.throttle_intensity = clampf(input_throttle, 0.0, 1.0)
	r.brake_intensity = clampf(input_brake, 0.0, 1.0)
	var slip_norm: float = clampf((peak_slip_rad - 0.07) / 0.36, 0.0, 1.0) if grounded_wheels > 0 else 0.0
	r.prev_slip_intensity = r.slip_intensity
	r.slip_intensity = slip_norm
	r.drift_intensity = slip_norm
	r.g_force = clampf(last_accel_g, 0.0, 8.0)
	r.peak_g_force = maxf(r.peak_g_force, r.g_force)
	r.wall_scrub = wall_hit_intensity
	r.wall_scrub_side = wall_hit_side
	r.just_landed_impact = landing_impact
	r.just_takedown_impact = car_hit_impact
	if just_self_righted > 0.0:
		r.just_self_righted = maxf(r.just_self_righted, just_self_righted)
		just_self_righted = 0.0
	if ai_just_boosted > 0.0:
		r.just_boosted = maxf(r.just_boosted, ai_just_boosted)
		ai_just_boosted = 0.0
	if just_oil_slipped > 0.0:
		r.just_oil_slipped = maxf(r.just_oil_slipped, just_oil_slipped)
		just_oil_slipped = 0.0
	r.slick_timer = oil_fx_timer
	r.booster_fx_timer = ai_booster_fx_timer
	r.ai_maneuver = ai_maneuver
	r.stall_timer = stall_timer

	if course != null and course.is_closed_loop and course.total_length > 1e-4:
		r.s = fposmod(track_s, course.total_length)


func _configure_chassis_properties(cid: String, spec: SimTypes.CarPhysicsSpecData) -> void:
	var is_monster: bool = cid == "monster-truck"
	var base_mass: float = spec.mass if spec != null else 1.0

	# Differentiate real mass, CoM height, box extents, and engine power by chassis class.
	var half_w: float = 0.35
	var half_h: float = 0.21
	var half_l: float = 0.66
	var center_y: float = 0.24
	var mass_mult: float = 1.0
	var com_y: float = 0.19
	var com_z: float = 0.02
	var eng_accel: float = 15.8
	var max_spd: float = 33.0
	var grip_m: float = 1.0

	match cid:
		"monster-truck":
			mass_mult = 2.15
			com_y = 0.34
			com_z = 0.0
			half_w = 0.44
			half_h = 0.30
			half_l = 0.68
			center_y = 0.38
			eng_accel = 13.8
			max_spd = 28.5
			grip_m = 0.96
		"santa-camper":
			mass_mult = 1.95
			com_y = 0.32
			com_z = -0.04
			half_w = 0.38
			half_h = 0.30
			half_l = 0.72
			center_y = 0.34
			eng_accel = 12.6
			max_spd = 27.0
			grip_m = 0.90
		"fire-truck":
			mass_mult = 2.25
			com_y = 0.30
			com_z = -0.02
			half_w = 0.38
			half_h = 0.29
			half_l = 0.74
			center_y = 0.32
			eng_accel = 13.0
			max_spd = 28.0
			grip_m = 0.92
		"ambulance":
			mass_mult = 1.85
			com_y = 0.29
			com_z = -0.02
			half_w = 0.37
			half_h = 0.28
			half_l = 0.70
			center_y = 0.31
			eng_accel = 13.5
			max_spd = 29.0
			grip_m = 0.94
		"police-cruiser", "apollo-police", "gallo-police", "phoenix-police", "saba-police":
			is_police_chassis = true
			chassis_arb_mult = 1.50
			mass_mult = 1.75
			com_y = 0.17
			com_z = 0.045
			half_w = 0.37
			half_h = 0.22
			half_l = 0.69
			center_y = 0.24
			eng_accel = 17.2
			max_spd = 35.2
			grip_m = 1.07
		"apex-proto", "apollo-gt", "gallo-99", "saba-v12":
			mass_mult = 0.96
			com_y = 0.165
			com_z = -0.02
			half_w = 0.35
			half_h = 0.18
			half_l = 0.66
			center_y = 0.21
			eng_accel = 17.0
			max_spd = 35.5
			grip_m = 1.08
		"twin-mill", "phoenix-71", "challenger-srt":
			mass_mult = 1.06
			com_y = 0.18
			com_z = 0.02
			half_w = 0.35
			half_h = 0.19
			half_l = 0.67
			center_y = 0.22
			eng_accel = 16.6
			max_spd = 34.5
			grip_m = 1.03
		_:
			mass_mult = 1.05
			com_y = 0.19
			com_z = 0.01

	_base_mass_raw = base_mass
	_base_mass_mult = mass_mult
	mass = clampf(base_mass * mass_mult, 0.75, 4.8)
	inv_mass = 1.0 / mass
	box_half_extents = Vector3(half_w, half_h, half_l)
	box_center_local = Vector3(0.0, center_y, 0.0)
	base_com_y = com_y
	com_local_offset = Vector3(0.0, com_y, com_z)
	chassis_grip_mult = grip_m * clampf((spec.lateral_grip if spec != null else 1.0), 0.75, 1.35)
	chassis_drag_coeff = clampf((spec.drag_coeff if spec != null else 0.008) * 1.9, 0.008, 0.032)
	chassis_downforce_coeff = clampf((spec.downforce_coeff if spec != null else 0.018) * 1.25, 0.005, 0.055)
	base_engine_accel = eng_accel
	base_brake_decel = 21.5
	max_engine_speed = max_spd

	# Solid rectangular box inertia tensor around CoM: I_x = m/12*(h^2+l^2), etc.
	var w2: float = (half_w * 2.0) * (half_w * 2.0)
	var h2: float = (half_h * 2.0) * (half_h * 2.0)
	var l2: float = (half_l * 2.0) * (half_l * 2.0)
	# Slightly higher yaw stability than thin shell for natural car feel
	var ix_u: float = (h2 + l2) / 12.0 * (1.25 if is_police_chassis else 1.15)
	var iy_u: float = (w2 + l2) / 12.0 * (1.42 if is_police_chassis else 1.25)
	var iz_u: float = (w2 + h2) / 12.0 * (1.22 if is_police_chassis else 1.05)
	_base_inertia_unit = Vector3(ix_u, iy_u, iz_u)
	var ix: float = maxf(0.06, mass * ix_u)
	var iy: float = maxf(0.08, mass * iy_u)
	var iz: float = maxf(0.04, mass * iz_u)
	inertia_local = Vector3(ix, iy, iz)
	inv_inertia_local = Vector3(1.0 / ix, 1.0 / iy, 1.0 / iz)

	var w_mult: float = 1.38 if is_monster else 1.0
	var fx: float = DEFAULT_FRONT_X * w_mult
	var rx: float = DEFAULT_REAR_X * w_mult
	var fy: float = 0.225 if is_monster else DEFAULT_FRONT_Y
	var ry: float = 0.235 if is_monster else DEFAULT_REAR_Y
	wheel_radius_f = fy
	wheel_radius_r = ry
	wheel_mount_x[IDX_FL] = fx
	wheel_mount_x[IDX_FR] = -fx
	wheel_mount_x[IDX_RL] = rx
	wheel_mount_x[IDX_RR] = -rx
	wheel_mount_z[IDX_FL] = DEFAULT_FRONT_Z
	wheel_mount_z[IDX_FR] = DEFAULT_FRONT_Z
	wheel_mount_z[IDX_RL] = DEFAULT_REAR_Z
	wheel_mount_z[IDX_RR] = DEFAULT_REAR_Z
	wheel_static_y[IDX_FL] = fy
	wheel_static_y[IDX_FR] = fy
	wheel_static_y[IDX_RL] = ry
	wheel_static_y[IDX_RR] = ry
	wheel_radius[IDX_FL] = fy
	wheel_radius[IDX_FR] = fy
	wheel_radius[IDX_RL] = ry
	wheel_radius[IDX_RR] = ry


func _build_box_corners() -> void:
	var idx: int = 0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				box_corners_local[idx] = Vector3(
					box_center_local.x + sx * box_half_extents.x,
					box_center_local.y + sy * box_half_extents.y,
					box_center_local.z + sz * box_half_extents.z
				)
				idx += 1
