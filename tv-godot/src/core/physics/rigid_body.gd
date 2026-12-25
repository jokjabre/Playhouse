class_name RigidBody extends RefCounted
## Pure RefCounted 3D rigid-body math, impulse solver, fast hint-accelerated track sampling, and reusable scratch buffers.

const CAR_COM_UP: float = 0.18

const CAR_BODY_POINTS: Array[Vector3] = [
	# Front bumper bottom left/right
	Vector3(-0.34, 0.0, 0.67),
	Vector3(0.34, 0.0, 0.67),
	# Rear bumper bottom left/right
	Vector3(-0.34, 0.0, -0.66),
	Vector3(0.34, 0.0, -0.66),
	# Mid underside / wheel outer left/right
	Vector3(-0.36, 0.0, 0.0),
	Vector3(0.36, 0.0, 0.0),
	# Front hood / nose upper left/right
	Vector3(-0.31, 0.3, 0.63),
	Vector3(0.31, 0.3, 0.63),
	# Roof / rear spoiler upper left/right
	Vector3(-0.33, 0.44, -0.58),
	Vector3(0.33, 0.44, -0.58),
]


class PhysicsScratch extends RefCounted:
	var track_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var updated_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var lip_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var nearest_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var track_below: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var probe_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var pt_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var deepest_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var respawn_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var rail_geo: TrackGeometry.TrackRailGeometry = TrackGeometry.TrackRailGeometry.new()
	var below_rail_geo: TrackGeometry.TrackRailGeometry = TrackGeometry.TrackRailGeometry.new()

	var pack_mean_s: float = 0.0
	var pack_count: int = 0
	var gap_behind_leader: float = 0.0
	var rubber_band_push: float = 0.0
	var leader_trim_drag: float = 0.0
	var edge_avoid_force: float = 0.0
	var edge_steering_active: bool = false
	var hazard_avoid_force: float = 0.0
	var hazard_urgency: float = 0.0
	var is_straight_factor: float = 1.0
	var vaulted: bool = false
	var centrifugal_lat: float = 0.0
	var bank_grav_lat: float = 0.0

	var water_indices: Array[int] = []
	var grid_racers: Array[StartingGrid.GridRacerState] = []
	var grid_ready: bool = false
	var sample_hints: PackedInt32Array = PackedInt32Array()
	var nearest_sample_lo: int = -1
	var near_lat: PackedFloat32Array = PackedFloat32Array()
	var near_ds: PackedFloat32Array = PackedFloat32Array()
	var lane_occ: PackedFloat32Array = PackedFloat32Array()
	var lane_centers: PackedFloat32Array = PackedFloat32Array()
	var collision_adjusted: PackedByteArray = PackedByteArray()
	var collision_spatial_index: SpatialIndex.TrackSpatialIndex = null

	## Cached config-derived constants (recomputed only when physics config values change).
	var cached_cfg_fp: float = -1.0
	var cached_cfg_ang_damp: float = -1.0
	var cached_cfg_gravity: float = -1.0
	var cached_rot_damp_scale: float = 1.0
	var cached_level_k: float = 44.0
	var cached_pitch_damp: float = 12.735
	var cached_roll_damp: float = 12.143
	var cached_loop_min_grav_speed: float = 10.07

	func _init() -> void:
		water_indices.resize(16)
		sample_hints.resize(16)
		sample_hints.fill(0)
		near_lat.resize(16)
		near_ds.resize(16)
		lane_occ.resize(10)
		lane_centers.resize(10)
		collision_adjusted.resize(16)
		collision_adjusted.fill(0)
		collision_spatial_index = SpatialIndex.create_track_spatial_index(16)

	func sync_physics_config_cache(cfg: SceneTypes.PhysicsConfigData) -> void:
		var fp: float = clampf(cfg.flip_prevention, 0.0, 1.0)
		var ang_d: float = cfg.angular_damping
		var grav: float = cfg.gravity
		if fp != cached_cfg_fp or ang_d != cached_cfg_ang_damp:
			cached_cfg_fp = fp
			cached_cfg_ang_damp = ang_d
			cached_rot_damp_scale = clampf(ang_d / 0.55, 0.25, 3.0)
			cached_level_k = 44.0 + fp * 18.0
			cached_pitch_damp = maxf(2.0 * sqrt(cached_level_k) * 0.96, 6.2 * cached_rot_damp_scale + fp * 7.5)
			cached_roll_damp = maxf(2.0 * sqrt(cached_level_k - 4.0) * 0.96, 5.6 * cached_rot_damp_scale + fp * 7.0)
		if grav != cached_cfg_gravity:
			cached_cfg_gravity = grav
			cached_loop_min_grav_speed = sqrt(maxf(0.0, grav) * 7.5) + 1.5

	func ensure_racers(racer_count: int) -> void:
		if water_indices.size() < racer_count:
			water_indices.resize(racer_count)
		if sample_hints.size() < racer_count:
			var old_size: int = sample_hints.size()
			sample_hints.resize(racer_count)
			for i in range(old_size, racer_count):
				sample_hints[i] = 0
		if near_lat.size() < racer_count:
			near_lat.resize(racer_count)
			near_ds.resize(racer_count)
		if collision_adjusted.size() < racer_count:
			var old_adj: int = collision_adjusted.size()
			collision_adjusted.resize(racer_count)
			for i in range(old_adj, racer_count):
				collision_adjusted[i] = 0

	func sync_grid_racers(racers: Array) -> Array[StartingGrid.GridRacerState]:
		var n: int = racers.size()
		ensure_racers(n)
		if n == 0:
			grid_racers.clear()
			return grid_racers
		if grid_racers.size() != n:
			grid_racers.resize(n)
			for i in range(n):
				grid_racers[i] = racers[i] as StartingGrid.GridRacerState
			return grid_racers
		for i in range(n):
			if grid_racers[i] != racers[i]:
				grid_racers[i] = racers[i] as StartingGrid.GridRacerState
		return grid_racers


static var _default_scratch: PhysicsScratch = null


static func get_default_scratch() -> PhysicsScratch:
	if _default_scratch == null:
		_default_scratch = PhysicsScratch.new()
	return _default_scratch


static func _find_segment_lo(
	samples: Array[SimTypes.TrackSampleData],
	s: float,
	hint_lo: int
) -> int:
	var n: int = samples.size()
	if hint_lo >= 0 and hint_lo < n - 1:
		if samples[hint_lo].s <= s:
			if s <= samples[hint_lo + 1].s:
				return hint_lo
			if hint_lo + 2 < n and s <= samples[hint_lo + 2].s:
				return hint_lo + 1
		elif hint_lo > 0 and samples[hint_lo - 1].s <= s:
			return hint_lo - 1

	var lo: int = 0
	var hi: int = n - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if samples[mid].s <= s:
			lo = mid
		else:
			hi = mid
	return lo


## Hint-accelerated O(1)-amortized track sampling matching TrackGeometry.sample_track_at_s_into.
static func sample_track_fast_into(
	course: SimTypes.TrackCourseData,
	s_input: float,
	out_sample: SimTypes.TrackSampleData,
	hint_lo: int = -1
) -> int:
	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var n: int = samples.size()
	if n == 0:
		return 0

	var s_eff: float = fposmod(s_input, course.total_length) if (course.is_closed_loop and course.total_length > 1e-4) else s_input
	if s_eff <= samples[0].s:
		TrackGeometry.copy_sample_into(samples[0], out_sample)
		return 0
	var last_idx: int = n - 1
	var s: float = minf(s_eff, course.total_length)
	if s >= samples[last_idx].s:
		TrackGeometry.copy_sample_into(samples[last_idx], out_sample)
		return maxi(0, last_idx - 1)

	var lo: int = -1
	if hint_lo >= 0 and hint_lo < n - 1:
		if samples[hint_lo].s <= s:
			if s <= samples[hint_lo + 1].s:
				lo = hint_lo
			elif hint_lo + 2 < n and s <= samples[hint_lo + 2].s:
				lo = hint_lo + 1
		elif hint_lo > 0 and samples[hint_lo - 1].s <= s:
			lo = hint_lo - 1
	if lo < 0:
		lo = _find_segment_lo(samples, s, -1)
	var a: SimTypes.TrackSampleData = samples[lo]
	var b: SimTypes.TrackSampleData = samples[lo + 1]
	var span: float = maxf(1e-6, b.s - a.s)
	var t: float = (s - a.s) / span

	if a.tangent.distance_squared_to(b.tangent) < 1e-10 and a.normal.distance_squared_to(b.normal) < 1e-10:
		out_sample.tangent = a.tangent
		out_sample.normal = a.normal
		out_sample.right = a.right
	else:
		var tangent: Vector3 = a.tangent.lerp(b.tangent, t).normalized()
		if tangent.is_zero_approx():
			tangent = Vector3.FORWARD

		var normal_raw: Vector3 = a.normal.lerp(b.normal, t)
		var normal: Vector3 = (normal_raw - tangent * normal_raw.dot(tangent)).normalized()
		if normal.is_zero_approx():
			normal = Vector3.UP

		var right: Vector3 = tangent.cross(normal)
		if right.is_zero_approx():
			right = Vector3.RIGHT

		out_sample.tangent = tangent
		out_sample.normal = normal
		out_sample.right = right

	out_sample.s = s
	out_sample.pos = a.pos.lerp(b.pos, t)
	out_sample.curvature_normal = lerpf(a.curvature_normal, b.curvature_normal, t)
	out_sample.curvature_lateral = lerpf(a.curvature_lateral, b.curvature_lateral, t)
	out_sample.bank_angle = lerpf(a.bank_angle, b.bank_angle, t)
	out_sample.half_width = lerpf(a.half_width, b.half_width, t)
	out_sample.width_offset = lerpf(a.width_offset, b.width_offset, t)
	out_sample.is_gap = a.is_gap if t < 0.5 else b.is_gap
	out_sample.is_loop = a.is_loop or b.is_loop
	out_sample.stunt_floor_speed = maxf(a.stunt_floor_speed, b.stunt_floor_speed)
	out_sample.segment_index = a.segment_index
	return lo


## Fast frame-only track interpolation (pos, tangent, normal, right) for end-of-step pose updates.
static func sample_track_frame_into(
	course: SimTypes.TrackCourseData,
	s_input: float,
	out_sample: SimTypes.TrackSampleData,
	hint_lo: int = -1
) -> int:
	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var n: int = samples.size()
	if n == 0:
		return 0

	var s_eff: float = fposmod(s_input, course.total_length) if (course.is_closed_loop and course.total_length > 1e-4) else s_input
	if s_eff <= samples[0].s:
		var first: SimTypes.TrackSampleData = samples[0]
		out_sample.pos = first.pos
		out_sample.tangent = first.tangent
		out_sample.normal = first.normal
		out_sample.right = first.right
		return 0
	var last_idx: int = n - 1
	var s: float = minf(s_eff, course.total_length)
	if s >= samples[last_idx].s:
		var last: SimTypes.TrackSampleData = samples[last_idx]
		out_sample.pos = last.pos
		out_sample.tangent = last.tangent
		out_sample.normal = last.normal
		out_sample.right = last.right
		return maxi(0, last_idx - 1)

	var lo: int = -1
	if hint_lo >= 0 and hint_lo < n - 1:
		if samples[hint_lo].s <= s:
			if s <= samples[hint_lo + 1].s:
				lo = hint_lo
			elif hint_lo + 2 < n and s <= samples[hint_lo + 2].s:
				lo = hint_lo + 1
		elif hint_lo > 0 and samples[hint_lo - 1].s <= s:
			lo = hint_lo - 1
	if lo < 0:
		lo = _find_segment_lo(samples, s, -1)
	var a: SimTypes.TrackSampleData = samples[lo]
	var b: SimTypes.TrackSampleData = samples[lo + 1]
	var span: float = maxf(1e-6, b.s - a.s)
	var t: float = (s - a.s) / span

	if a.tangent.distance_squared_to(b.tangent) < 1e-10 and a.normal.distance_squared_to(b.normal) < 1e-10:
		out_sample.tangent = a.tangent
		out_sample.normal = a.normal
		out_sample.right = a.right
	else:
		var tangent: Vector3 = a.tangent.lerp(b.tangent, t).normalized()
		if tangent.is_zero_approx():
			tangent = Vector3.FORWARD

		var normal_raw: Vector3 = a.normal.lerp(b.normal, t)
		var normal: Vector3 = (normal_raw - tangent * normal_raw.dot(tangent)).normalized()
		if normal.is_zero_approx():
			normal = Vector3.UP

		var right: Vector3 = tangent.cross(normal)
		if right.is_zero_approx():
			right = Vector3.RIGHT

		out_sample.tangent = tangent
		out_sample.normal = normal
		out_sample.right = right

	out_sample.pos = a.pos.lerp(b.pos, t)
	return lo


static func bake_offsets_into_world_basis(racer: StartingGrid.GridRacerState) -> void:
	var fwd: Vector3 = racer.forward
	var up: Vector3 = racer.up
	var right: Vector3 = racer.right

	if absf(racer.yaw_offset) > 1e-5:
		fwd = TrackGeometry.rotate_around_axis(fwd, up, racer.yaw_offset)
		right = Vec3Math.safe_normalize(fwd.cross(up), Vector3.UP)
	if absf(racer.pitch_offset) > 1e-5:
		var left: Vector3 = -right
		fwd = TrackGeometry.rotate_around_axis(fwd, left, racer.pitch_offset)
		up = TrackGeometry.rotate_around_axis(up, left, racer.pitch_offset)
	if absf(racer.roll_offset) > 1e-5:
		up = TrackGeometry.rotate_around_axis(up, fwd, racer.roll_offset)
		right = Vec3Math.safe_normalize(fwd.cross(up), Vector3.UP)

	racer.forward = Vec3Math.safe_normalize(fwd, Vector3.UP)
	racer.up = Vec3Math.safe_normalize(up - racer.forward * up.dot(racer.forward), Vector3.UP)
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.UP)
	racer.pitch_offset = 0.0
	racer.roll_offset = 0.0
	racer.yaw_offset = 0.0


## Find the geometrically closest track arc-length `s` to a 3D airborne position within a local window.
static func find_nearest_track_s(
	course: SimTypes.TrackCourseData,
	pos: Vector3,
	approx_s: float,
	ignore_loop: bool,
	scratch_sample: SimTypes.TrackSampleData = null,
	scratch_state: PhysicsScratch = null
) -> float:
	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var n: int = samples.size()
	if n == 0:
		return approx_s

	var closed: bool = course.is_closed_loop and course.total_length > 1e-4
	var s_min: float = (approx_s - 3.5) if closed else maxf(0.0, approx_s - 3.5)
	var s_max: float = (approx_s + 14.0) if closed else minf(course.total_length, approx_s + 14.0)
	var best_s: float = clampf(approx_s, s_min, s_max)
	var best_dist_sq: float = INF
	var s_first: float = samples[0].s
	var s_last: float = samples[n - 1].s
	var pos_x: float = pos.x
	var pos_y: float = pos.y
	var pos_z: float = pos.z

	var lo_hint: int = scratch_state.nearest_sample_lo if scratch_state != null else -1
	var lo: int = _find_segment_lo(samples, clampf(fposmod(s_min, course.total_length) if closed else s_min, s_first, s_last), lo_hint)
	var best_lo: int = lo
	var coarse_step: float = 0.75
	var s: float = s_min
	while s <= s_max + 1e-6:
		var s_clamped: float = fposmod(s, course.total_length) if closed else clampf(s, s_first, s_last)
		if closed and lo > 0 and samples[lo].s > s_clamped:
			lo = 0
		while lo + 1 < n - 1 and samples[lo + 1].s < s_clamped:
			lo += 1
		var a: SimTypes.TrackSampleData = samples[lo]
		var b: SimTypes.TrackSampleData = samples[mini(lo + 1, n - 1)]
		if not (ignore_loop and (a.is_loop or b.is_loop)):
			var px: float
			var py: float
			var pz: float
			if s_clamped <= s_first:
				var p0 := samples[0].pos
				px = p0.x; py = p0.y; pz = p0.z
			elif s_clamped >= s_last:
				var p1 := samples[n - 1].pos
				px = p1.x; py = p1.y; pz = p1.z
			else:
				var span: float = maxf(1e-6, b.s - a.s)
				var u: float = (s_clamped - a.s) / span
				px = a.pos.x + (b.pos.x - a.pos.x) * u
				py = a.pos.y + (b.pos.y - a.pos.y) * u
				pz = a.pos.z + (b.pos.z - a.pos.z) * u
			var dx: float = pos_x - px
			var dy: float = pos_y - py
			var dz: float = pos_z - pz
			var d2: float = dx * dx + dy * dy + dz * dz
			if d2 < best_dist_sq:
				best_dist_sq = d2
				best_s = s
				best_lo = lo
		s += coarse_step

	var fine_min: float = maxf(s_min, best_s - coarse_step)
	var fine_max: float = minf(s_max, best_s + coarse_step)
	var fine_step: float = 0.15
	lo = _find_segment_lo(samples, clampf(fposmod(fine_min, course.total_length) if closed else fine_min, s_first, s_last), best_lo)
	s = fine_min
	while s <= fine_max + 1e-6:
		var s_clamped: float = fposmod(s, course.total_length) if closed else clampf(s, s_first, s_last)
		if closed and lo > 0 and samples[lo].s > s_clamped:
			lo = 0
		while lo + 1 < n - 1 and samples[lo + 1].s < s_clamped:
			lo += 1
		var a: SimTypes.TrackSampleData = samples[lo]
		var b: SimTypes.TrackSampleData = samples[mini(lo + 1, n - 1)]
		if not (ignore_loop and (a.is_loop or b.is_loop)):
			var px: float
			var py: float
			var pz: float
			if s_clamped <= s_first:
				var p0 := samples[0].pos
				px = p0.x; py = p0.y; pz = p0.z
			elif s_clamped >= s_last:
				var p1 := samples[n - 1].pos
				px = p1.x; py = p1.y; pz = p1.z
			else:
				var span: float = maxf(1e-6, b.s - a.s)
				var u: float = (s_clamped - a.s) / span
				px = a.pos.x + (b.pos.x - a.pos.x) * u
				py = a.pos.y + (b.pos.y - a.pos.y) * u
				pz = a.pos.z + (b.pos.z - a.pos.z) * u
			var dx: float = pos_x - px
			var dy: float = pos_y - py
			var dz: float = pos_z - pz
			var d2: float = dx * dx + dy * dy + dz * dz
			if d2 < best_dist_sq:
				best_dist_sq = d2
				best_s = s
				best_lo = lo
		s += fine_step

	var smp: SimTypes.TrackSampleData = scratch_sample if scratch_sample != null else get_default_scratch().nearest_sample
	var final_lo: int = sample_track_fast_into(course, best_s, smp, best_lo)
	if scratch_state != null:
		scratch_state.nearest_sample_lo = final_lo
	var proj: float = (pos - smp.pos).dot(smp.tangent)
	var raw_res: float = best_s + clampf(proj, -fine_step, fine_step)
	return fposmod(raw_res, course.total_length) if closed else clampf(raw_res, 0.0, course.total_length)


static func launch_into_free_flight(
	racer: StartingGrid.GridRacerState,
	vel: Vector3,
	lift_offset: Vector3,
	pitch_kick: float,
	roll_kick: float,
	yaw_kick: float,
	loop_detached: bool = false
) -> void:
	bake_offsets_into_world_basis(racer)
	racer.airborne = true
	racer.air_time = 0.0
	racer.bounce_count = 0
	racer.loop_detached = loop_detached
	racer.normal_offset = 0.0
	racer.normal_vel = 0.0
	racer.pos = racer.pos + lift_offset
	racer.vel = vel
	racer.pitch_vel += pitch_kick
	racer.roll_vel += roll_kick
	racer.yaw_vel += yaw_kick
	racer.g_force = 0.0


static func apply_airborne_rotation(racer: StartingGrid.GridRacerState, dt: float) -> void:
	var fwd: Vector3 = racer.forward
	var up: Vector3 = racer.up
	var right: Vector3 = racer.right

	if absf(racer.pitch_vel) > 1e-5:
		var left: Vector3 = -right
		var a: float = racer.pitch_vel * dt
		fwd = TrackGeometry.rotate_around_axis(fwd, left, a)
		up = TrackGeometry.rotate_around_axis(up, left, a)
	if absf(racer.roll_vel) > 1e-5:
		var a: float = racer.roll_vel * dt
		up = TrackGeometry.rotate_around_axis(up, fwd, a)
		right = Vec3Math.safe_normalize(fwd.cross(up), Vector3.UP)
	if absf(racer.yaw_vel) > 1e-5:
		var a: float = racer.yaw_vel * dt
		fwd = TrackGeometry.rotate_around_axis(fwd, up, a)
		right = Vec3Math.safe_normalize(fwd.cross(up), Vector3.UP)

	racer.forward = Vec3Math.safe_normalize(fwd, Vector3.UP)
	racer.up = Vec3Math.safe_normalize(up - racer.forward * up.dot(racer.forward), Vector3.UP)
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(racer.up), Vector3.UP)


static func get_car_world_point(
	racer: StartingGrid.GridRacerState,
	lr: float,
	lu: float,
	lf: float
) -> Vector3:
	return racer.pos + racer.right * lr + racer.up * lu + racer.forward * lf


static func get_car_world_omega(racer: StartingGrid.GridRacerState) -> Vector3:
	return -racer.right * racer.pitch_vel + racer.forward * racer.roll_vel + racer.up * racer.yaw_vel


## Apply a Newtonian rigid-body collision impulse at a 3D world contact point on the car body.
static func apply_rigid_body_impulse(
	racer: StartingGrid.GridRacerState,
	contact_world: Vector3,
	normal: Vector3,
	restitution: float,
	friction_mu: float,
	weight_scale: float = 1.0,
	flip_prevention: float = 0.0
) -> float:
	var com: Vector3 = racer.pos + racer.up * CAR_COM_UP
	var lever: Vector3 = contact_world - com
	var omega: Vector3 = get_car_world_omega(racer)
	var v_point: Vector3 = racer.vel + omega.cross(lever)
	var v_n: float = v_point.dot(normal)
	if v_n >= -0.02:
		return 0.0

	var spec_mass: float = racer.spec.mass if racer.spec != null else 1.0
	var m: float = spec_mass * maxf(0.35, weight_scale)
	var inv_m: float = 1.0 / m
	var i_pitch: float = 0.2 * m
	var i_roll: float = 0.095 * m
	var i_yaw: float = 0.22 * m

	var r_cross_n: Vector3 = lever.cross(normal)
	var left_axis: Vector3 = -racer.right
	var c_pitch: float = r_cross_n.dot(left_axis)
	var c_roll: float = r_cross_n.dot(racer.forward)
	var c_yaw: float = r_cross_n.dot(racer.up)

	var ang_term: float = (c_pitch * c_pitch) / i_pitch + (c_roll * c_roll) / i_roll + (c_yaw * c_yaw) / i_yaw
	var j_n: float = (-(1.0 + restitution) * v_n) / (inv_m + ang_term)
	var torque_scale: float = 1.0 - clampf(flip_prevention, 0.0, 1.0) * 0.92

	racer.vel = racer.vel + normal * (j_n * inv_m)
	racer.pitch_vel = clampf(racer.pitch_vel + ((j_n * c_pitch) / i_pitch) * torque_scale, -14.0, 14.0)
	racer.roll_vel = clampf(racer.roll_vel + ((j_n * c_roll) / i_roll) * torque_scale, -14.0, 14.0)
	racer.yaw_vel = clampf(racer.yaw_vel + ((j_n * c_yaw) / i_yaw) * torque_scale, -12.0, 12.0)

	if friction_mu > 0.0:
		var v_tan_vec: Vector3 = v_point - normal * v_n
		var v_tan_len: float = v_tan_vec.length()
		if v_tan_len > 0.08:
			var tan_dir: Vector3 = v_tan_vec / v_tan_len
			var r_cross_t: Vector3 = lever.cross(tan_dir)
			var t_pitch: float = r_cross_t.dot(left_axis)
			var t_roll: float = r_cross_t.dot(racer.forward)
			var t_yaw: float = r_cross_t.dot(racer.up)
			var tan_ang: float = (t_pitch * t_pitch) / i_pitch + (t_roll * t_roll) / i_roll + (t_yaw * t_yaw) / i_yaw
			var j_t_max: float = j_n * friction_mu
			var j_t: float = -minf(j_t_max, v_tan_len / (inv_m + tan_ang))
			racer.vel = racer.vel + tan_dir * (j_t * inv_m)
			racer.pitch_vel = clampf(racer.pitch_vel + ((j_t * t_pitch) / i_pitch) * torque_scale, -14.0, 14.0)
			racer.roll_vel = clampf(racer.roll_vel + ((j_t * t_roll) / i_roll) * torque_scale, -14.0, 14.0)
			racer.yaw_vel = clampf(racer.yaw_vel + ((j_t * t_yaw) / i_yaw) * torque_scale, -12.0, 12.0)

	return -v_n
