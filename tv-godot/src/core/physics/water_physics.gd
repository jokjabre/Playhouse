class_name WaterPhysics extends RefCounted
## Pure RefCounted ocean splashdown, underwater bobbing, and ocean-fall respawn physics.


static var _backup_slot_counter: int = 0

const TANK_FLOOR_CLEARANCE_M: float = 0.40
const TANK_SURFACE_MARGIN_M: float = 0.24
const TANK_BASE_RADIUS_XZ_M: float = 0.62
const TANK_BASE_STACK_HEIGHT_M: float = 0.52
const TANK_NUDGE_MAX_IMPULSE: float = 2.4


static func reset_backup_counter() -> void:
	_backup_slot_counter = 0


static func _has_safe_spawn_corridor(
	course: SimTypes.TrackCourseData,
	safe_s: float,
	smp: SimTypes.TrackSampleData = null
) -> bool:
	if not TrackHazards.has_cutouts_ahead(course, safe_s, 22.0):
		return true
	var res := TrackHazards.find_safe_corridor_ahead(course, safe_s, 22.0, 0.0, 0.50)
	if not TrackHazards.is_span_cutout_clear(course.hazards, safe_s, safe_s + 18.0, res.x, 0.56):
		return false
	var probe: SimTypes.TrackSampleData = (
		smp if smp != null else RigidBody.get_default_scratch().probe_sample
	)
	TrackGeometry.sample_track_at_s_into(course, safe_s, probe)
	if absf(probe.curvature_lateral) > 0.016:
		return false
	return true


static func _has_gap_or_loop_ahead(
	course: SimTypes.TrackCourseData,
	start_s: float,
	gap_look: float,
	loop_look: float,
	probe: SimTypes.TrackSampleData
) -> float:
	if course == null or course.samples.is_empty():
		return -1.0
	var max_look: float = maxf(gap_look, loop_look)
	var d: float = 2.0
	while d <= max_look:
		var q_s: float = start_s + d
		if course.is_closed_loop and course.total_length > 1e-4:
			q_s = fposmod(q_s, course.total_length)
		elif q_s >= course.total_length - 2.0:
			break
		TrackGeometry.sample_track_at_s_into(course, q_s, probe)
		if d <= gap_look and probe.is_gap:
			return q_s
		if d <= loop_look and probe.is_loop:
			return q_s
		d += 2.0
	return -1.0


static func find_safe_respawn_s(
	course: SimTypes.TrackCourseData,
	target_s: float,
	scratch_sample: SimTypes.TrackSampleData = null
) -> float:
	if course == null or course.samples.is_empty():
		return maxf(1.5, target_s)
	var smp: SimTypes.TrackSampleData = (
		scratch_sample if scratch_sample != null else RigidBody.get_default_scratch().respawn_sample
	)
	var max_s: float = maxf(4.0, course.total_length - 6.0)
	var safe_s: float = maxf(1.5, minf(course.total_length - 8.0, target_s))
	var guard: int = 0
	while guard < 80 and safe_s < max_s:
		TrackGeometry.sample_track_at_s_into(course, safe_s, smp)
		var hazard_ahead_s: float = _has_gap_or_loop_ahead(course, safe_s, 22.0, 14.0, smp)
		if not smp.is_gap and not smp.is_loop and hazard_ahead_s < 0.0 and _has_safe_spawn_corridor(course, safe_s):
			break
		if hazard_ahead_s >= 0.0:
			safe_s = minf(max_s, safe_s + 4.0)
		else:
			safe_s = minf(max_s, safe_s + 1.4)
		guard += 1
	return safe_s


static func find_backup_spawn_s(
	course: SimTypes.TrackCourseData,
	trailing_target_s: float,
	heat: RuleTypes.PursuitHeatProfile,
	wave_slot: int = 0,
	scratch_sample: SimTypes.TrackSampleData = null
) -> float:
	var gap_behind: float = heat.backup_behind_m + float(wave_slot % 4) * 6.5
	var raw_s: float = maxf(2.0, trailing_target_s - gap_behind)
	if course == null or course.samples.is_empty():
		return raw_s
	var smp: SimTypes.TrackSampleData = (
		scratch_sample if scratch_sample != null else RigidBody.get_default_scratch().respawn_sample
	)
	var safe_s: float = clampf(raw_s, 2.0, maxf(2.0, course.total_length - 12.0))
	var guard: int = 0
	# Prefer walking backward onto solid, cutout-free road so backup always arrives safely from behind.
	while guard < 50 and safe_s > 2.5:
		TrackGeometry.sample_track_at_s_into(course, safe_s, smp)
		if not smp.is_gap and not smp.is_loop and _has_safe_spawn_corridor(course, safe_s):
			return safe_s
		safe_s = maxf(2.0, safe_s - 1.8)
		guard += 1
	return find_safe_respawn_s(course, safe_s, scratch_sample)


static func should_eliminate_on_oob(racer: StartingGrid.GridRacerState) -> bool:
	return racer != null and (racer.eliminated or racer.oob_mode == "eliminate")


static func _mark_eliminated_oob(racer: StartingGrid.GridRacerState) -> void:
	if not racer.eliminated:
		racer.eliminated = true
		racer.elimination_reason = "busted" if racer.role_id == "evader" else "oob"
	racer.respawning = false
	racer.ai_backup_active = false
	racer.ai_backup_delay = 0.0
	racer.respawn_progress = 0.0
	racer.just_respawned = false


static func enter_ocean_for_respawn(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	target_s: float,
	waterless_demo: bool = false,
	scratch_sample: SimTypes.TrackSampleData = null
) -> void:
	var eliminate_permanently: bool = should_eliminate_on_oob(racer)
	racer.in_ocean = not waterless_demo
	racer.just_splashed_ocean = not waterless_demo
	racer.ocean_timer = 0.88 if (waterless_demo and not eliminate_permanently) else 0.0
	racer.hidden_for_respawn = waterless_demo
	racer.respawn_start_pos = racer.pos

	if eliminate_permanently:
		_mark_eliminated_oob(racer)
	else:
		racer.respawning = true
		racer.respawn_progress = 0.0
		if RuleTypes.is_pursuer_role(racer.role_id):
			var heat := RuleTypes.get_heat_profile(racer.ai_heat_level)
			var slot: int = _backup_slot_counter % 3
			_backup_slot_counter += 1
			racer.ai_backup_active = true
			racer.ai_backup_wave_slot = slot
			racer.ai_backup_delay = heat.backup_delay_sec + float(slot) * 0.55
			racer.respawn_target_s = find_backup_spawn_s(course, target_s, heat, slot, scratch_sample)
		else:
			racer.ai_backup_active = false
			racer.ai_backup_delay = 1.32
			racer.respawn_target_s = find_safe_respawn_s(course, target_s, scratch_sample)

	racer.airborne = false
	racer.hazard_airborne = false
	racer.air_time = 0.0
	racer.bounce_count = 0
	racer.loop_detached = false
	racer.outside_barrier = false
	racer.diving_to_ocean = false
	racer.overhang_side = 0
	racer.overhang_timer = 0.0
	racer.ai_overtake_side = 0
	racer.ai_overtake_commit_timer = 0.0
	racer.normal_offset = 0.0
	racer.normal_vel = 0.0
	racer.vel = Vector3(
		racer.vel.x * 0.26,
		maxf(-4.2, minf(-1.4, racer.vel.y * 0.3)),
		racer.vel.z * 0.26
	)
	racer.pitch_vel *= 0.4
	racer.roll_vel *= 0.4
	racer.yaw_vel *= 0.4
	racer.g_force = 0.5


static func step_ocean_respawn_physics(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	dt: float,
	scratch_sample: SimTypes.TrackSampleData = null
) -> void:
	racer.ocean_timer += dt
	var sink_duration: float = 0.88
	var eliminate_permanently: bool = should_eliminate_on_oob(racer)
	if eliminate_permanently:
		_mark_eliminated_oob(racer)
		if racer.ocean_timer < sink_duration and racer.in_ocean:
			var e_drag: float = exp(-2.8 * dt)
			racer.vel.x *= e_drag
			racer.vel.z *= e_drag
			racer.vel.y = maxf(-3.8, racer.vel.y * exp(-1.9 * dt) - 3.4 * dt)
			racer.pos = racer.pos + racer.vel * dt
			var e_ang_drag: float = exp(-2.2 * dt)
			racer.pitch_vel = racer.pitch_vel * e_ang_drag + 0.5 * dt
			racer.roll_vel *= e_ang_drag
			racer.yaw_vel *= e_ang_drag
			RigidBody.apply_airborne_rotation(racer, dt)
			racer.speed = racer.vel.length()
		else:
			racer.hidden_for_respawn = true
			racer.vel = Vector3.ZERO
			racer.speed = 0.0
		return

	var is_backup: bool = racer.ai_backup_active and RuleTypes.is_pursuer_role(racer.role_id)
	var total_respawn_delay: float = racer.ai_backup_delay if is_backup else 1.32
	racer.respawn_progress = minf(1.0, racer.ocean_timer / maxf(0.1, total_respawn_delay))

	if racer.ocean_timer < sink_duration and racer.in_ocean:
		var drag: float = exp(-2.8 * dt)
		racer.vel.x *= drag
		racer.vel.z *= drag
		racer.vel.y = maxf(-3.8, racer.vel.y * exp(-1.9 * dt) - 3.4 * dt)
		racer.pos = racer.pos + racer.vel * dt

		var ang_drag: float = exp(-2.2 * dt)
		racer.pitch_vel = racer.pitch_vel * ang_drag + 0.5 * dt
		racer.roll_vel *= ang_drag
		racer.yaw_vel *= ang_drag
		RigidBody.apply_airborne_rotation(racer, dt)
		racer.speed = racer.vel.length()
		return

	racer.hidden_for_respawn = true

	if racer.ocean_timer >= total_respawn_delay:
		if course == null or course.samples.is_empty():
			return
		if should_eliminate_on_oob(racer):
			_mark_eliminated_oob(racer)
			racer.hidden_for_respawn = true
			return
		var smp: SimTypes.TrackSampleData = (
			scratch_sample if scratch_sample != null else RigidBody.get_default_scratch().respawn_sample
		)
		var target_sample := TrackGeometry.sample_track_at_s_into(course, racer.respawn_target_s, smp)
		racer.in_ocean = false
		racer.ocean_timer = 0.0
		racer.hidden_for_respawn = false
		racer.respawning = false
		racer.outside_barrier = false
		racer.just_respawned = true
		racer.s = racer.respawn_target_s
		if course.is_closed_loop and not course.checkpoints.is_empty():
			var synced_cp: int = 0
			var max_cp: int = maxi(0, course.checkpoints.size() - 1)
			while synced_cp < max_cp and course.checkpoints[synced_cp] <= racer.s:
				synced_cp += 1
			racer.checkpoint_index = synced_cp
			racer.total_s = float(racer.lap) * course.total_length + racer.s

		if is_backup:
			var heat := RuleTypes.get_heat_profile(racer.ai_heat_level)
			var lane_spread: float = clampf(target_sample.half_width - 0.85, 0.0, 1.2)
			var slot_off: float = float((racer.ai_backup_wave_slot % 3) - 1) * lane_spread
			if not course.hazards.is_empty():
				var safe_info := TrackHazards.find_safe_corridor_ahead(course, racer.s, 26.0, slot_off, 0.50)
				slot_off = safe_info.x
			racer.ai_backup_active = false
			racer.spawn_pop_timer = 0.0 # Running-start arrival, no pop-in shimmer!
			racer.lateral = slot_off
			racer.lateral_vel = 0.0
			var entry_speed: float = heat.backup_entry_speed
			var curv_abs: float = absf(target_sample.curvature_lateral)
			if curv_abs > 0.012:
				entry_speed = minf(entry_speed, sqrt(16.0 / (curv_abs * 0.56)))
			if TrackHazards.has_cutouts_ahead(course, racer.s, 26.0):
				entry_speed = minf(entry_speed, 22.5)
			racer.speed = entry_speed
			racer.normal_offset = 0.03
			racer.normal_vel = 0.0
		else:
			var safe_lat: float = 0.0
			if not course.hazards.is_empty():
				safe_lat = TrackHazards.find_safe_corridor_ahead(course, racer.s, 22.0, 0.0, 0.50).x
			racer.spawn_pop_timer = 0.35
			racer.lateral = safe_lat
			racer.lateral_vel = 0.0
			racer.speed = 15.5
			racer.normal_offset = 0.24
			racer.normal_vel = -1.1

		racer.pitch_offset = 0.0
		racer.roll_offset = 0.0
		racer.yaw_offset = 0.0
		racer.pitch_vel = 0.0
		racer.roll_vel = 0.0
		racer.yaw_vel = 0.0
		racer.spin_out_timer = 0.0
		racer.hazard_hit_cooldown = 0.0
		racer.booster_cooldown = 0.0
		racer.booster_fx_timer = 0.0
		racer.just_boosted = 0.0
		racer.slick_timer = 0.0
		racer.slick_cooldown = 0.0
		racer.just_oil_slipped = 0.0
		racer.sweeper_cooldown = 0.0
		racer.just_sweeper_hit = 0.0
		racer.sweeper_hit_fx = 0.0
		racer.sweeper_hit_dir = 1.0
		racer.overhang_side = 0
		racer.overhang_timer = 0.0
		racer.wall_scrub_timer = 0.0
		racer.hazard_recovery_timer = 0.0
		racer.ai_overtake_side = 0
		racer.ai_overtake_commit_timer = 0.0
		racer.pos = target_sample.pos + target_sample.right * racer.lateral + target_sample.normal * (0.02 + racer.normal_offset)
		racer.forward = target_sample.tangent
		racer.up = target_sample.normal
		racer.right = target_sample.right
		racer.vel = target_sample.tangent * racer.speed
		racer.g_force = 1.0


static func step_ocean_finish_dive_physics(
	racer: StartingGrid.GridRacerState,
	_course: SimTypes.TrackCourseData,
	dt: float,
	race_time: float,
	cfg: SceneTypes.PhysicsConfigData,
	water_y: float = 0.0,
	tank_bounds: AABB = AABB()
) -> void:
	racer.air_time += dt
	racer.vel.y -= cfg.gravity * dt
	racer.pos = racer.pos + racer.vel * dt

	if tank_bounds.has_volume():
		var lo := tank_bounds.position
		var hi := tank_bounds.position + tank_bounds.size
		if racer.pos.x < lo.x:
			racer.pos.x = lo.x
			if racer.vel.x < 0.0:
				racer.vel.x *= -0.35
		elif racer.pos.x > hi.x:
			racer.pos.x = hi.x
			if racer.vel.x > 0.0:
				racer.vel.x *= -0.35
		if racer.pos.z < lo.z:
			racer.pos.z = lo.z
			if racer.vel.z < 0.0:
				racer.vel.z *= -0.35
		elif racer.pos.z > hi.z:
			racer.pos.z = hi.z
			if racer.vel.z > 0.0:
				racer.vel.z *= -0.35

	var ang_damp: float = exp(-cfg.angular_damping * dt)
	racer.pitch_vel *= ang_damp
	racer.roll_vel *= ang_damp
	racer.yaw_vel *= ang_damp
	RigidBody.apply_airborne_rotation(racer, dt)

	var v_mag: float = racer.vel.length()
	racer.wheel_spin += (v_mag / 0.22) * dt

	var min_body_y: float = INF
	for i in range(RigidBody.CAR_BODY_POINTS.size()):
		var pt: Vector3 = RigidBody.CAR_BODY_POINTS[i]
		var py: float = racer.pos.y + racer.right.y * pt.x + racer.up.y * pt.y + racer.forward.y * pt.z
		if py < min_body_y:
			min_body_y = py

	if min_body_y <= water_y + 0.04:
		racer.in_water = true
		racer.diving_to_ocean = false
		racer.airborne = false
		racer.just_splashed = true
		racer.water_age = 0.0
		if not racer.finished:
			racer.finished = true
			racer.finish_time = race_time
		racer.vel = Vector3(
			racer.vel.x * 0.34,
			maxf(-4.5, racer.vel.y * 0.36),
			racer.vel.z * 0.34
		)
		racer.speed = racer.vel.length()
		racer.g_force = 1.5


static func _clamp_racer_to_tank_xz(
	racer: StartingGrid.GridRacerState,
	lo: Vector3,
	hi: Vector3
) -> void:
	if racer.pos.x < lo.x:
		racer.pos.x = lo.x
		if racer.vel.x < 0.0:
			racer.vel.x *= -0.35
	elif racer.pos.x > hi.x:
		racer.pos.x = hi.x
		if racer.vel.x > 0.0:
			racer.vel.x *= -0.35
	if racer.pos.z < lo.z:
		racer.pos.z = lo.z
		if racer.vel.z < 0.0:
			racer.vel.z *= -0.35
	elif racer.pos.z > hi.z:
		racer.pos.z = hi.z
		if racer.vel.z > 0.0:
			racer.vel.z *= -0.35


## Zero-GC bounded water-tank car-to-car pile-up resolver.
## Keeps all submerged cars strictly inside `tank_bounds`, prevents same-layer interpenetration,
## supports vertical stacking with playful lean/slide-off, and gently nudges settled cars on impact.
static func resolve_tank_pileup_for_racer(
	racer: StartingGrid.GridRacerState,
	all_racers: Array,
	tank_bounds: AABB,
	water_y: float,
	car_width_meters: float,
	dt: float
) -> bool:
	if racer == null or all_racers.is_empty() or not tank_bounds.has_volume():
		return false

	var lo := tank_bounds.position
	var hi := tank_bounds.position + tank_bounds.size
	var floor_y: float = maxf(lo.y + TANK_FLOOR_CLEARANCE_M, water_y - 4.4)
	var ceil_y: float = maxf(floor_y + 0.1, water_y - TANK_SURFACE_MARGIN_M)
	var scale_factor: float = maxf(0.75, car_width_meters / TrackGeometry.BASE_CAR_WIDTH_M)
	var min_sep_xz: float = TANK_BASE_RADIUS_XZ_M * 2.0 * scale_factor
	var min_sep_xz_sq: float = min_sep_xz * min_sep_xz
	var stack_h: float = TANK_BASE_STACK_HEIGHT_M * scale_factor
	var supported_on_car: bool = false
	var count: int = all_racers.size()

	for i in range(count):
		var other := all_racers[i] as StartingGrid.GridRacerState
		if other == null or other == racer:
			continue
		if not other.in_water or other.waiting_to_start or other.hidden_for_respawn:
			continue

		var dx: float = racer.pos.x - other.pos.x
		var dz: float = racer.pos.z - other.pos.z
		var dist_xz_sq: float = dx * dx + dz * dz
		if dist_xz_sq >= min_sep_xz_sq:
			continue

		var dist_xz: float = sqrt(dist_xz_sq)
		var nx: float = 1.0
		var nz: float = 0.0
		if dist_xz > 0.001:
			nx = dx / dist_xz
			nz = dz / dist_xz
		else:
			var seed_idx: int = maxi(0, racer.finale_slot_index) + i + 1
			var ang: float = float(seed_idx) * 2.3999632
			nx = cos(ang)
			nz = sin(ang)

		var dy: float = racer.pos.y - other.pos.y
		var can_stack_on_other: bool = (
			dy >= stack_h * 0.22
			and dist_xz < min_sep_xz * 0.85
			and other.pos.y + stack_h <= ceil_y
		)
		if can_stack_on_other:
			var support_y: float = other.pos.y + stack_h
			if racer.pos.y < support_y:
				racer.pos.y = support_y
				if racer.vel.y < -0.15:
					var impact_nudge: float = clampf(absf(racer.vel.y) * 0.28, 0.20, TANK_NUDGE_MAX_IMPULSE)
					other.vel.x -= nx * impact_nudge * 0.42
					other.vel.z -= nz * impact_nudge * 0.42
					other.roll_offset = clampf(other.roll_offset - nx * 0.14, -0.42, 0.42)
					racer.vel.y = maxf(0.0, -racer.vel.y * 0.10)
				elif racer.vel.y < 0.0:
					racer.vel.y = 0.0
			if racer.pos.y <= support_y + 0.08:
				supported_on_car = true
				var rest_drag: float = exp(-3.4 * dt)
				racer.vel.x *= rest_drag
				racer.vel.z *= rest_drag
				if dist_xz > min_sep_xz * 0.52:
					var slide_push: float = minf(1.4, (dist_xz / min_sep_xz) * 1.45)
					racer.vel.x += nx * slide_push * dt
					racer.vel.z += nz * slide_push * dt
				var lean_t: float = minf(1.0, dt * 5.0)
				racer.roll_offset = lerpf(racer.roll_offset, clampf(nx * 0.24, -0.36, 0.36), lean_t)
				racer.pitch_offset = lerpf(racer.pitch_offset, clampf(nz * 0.20, -0.32, 0.32), lean_t)
			continue

		if absf(dy) < stack_h * 0.88:
			var overlap: float = min_sep_xz - dist_xz
			racer.pos.x += nx * (overlap * 0.56)
			racer.pos.z += nz * (overlap * 0.56)
			other.pos.x -= nx * (overlap * 0.44)
			other.pos.z -= nz * (overlap * 0.44)
			_clamp_racer_to_tank_xz(other, lo, hi)

			var rel_vn: float = (racer.vel.x - other.vel.x) * nx + (racer.vel.z - other.vel.z) * nz
			if rel_vn < 0.0:
				var impulse: float = clampf(-rel_vn * 0.55 + 0.25, 0.0, TANK_NUDGE_MAX_IMPULSE)
				racer.vel.x += nx * impulse * 0.50
				racer.vel.z += nz * impulse * 0.50
				other.vel.x -= nx * impulse * 0.50
				other.vel.z -= nz * impulse * 0.50

	_clamp_racer_to_tank_xz(racer, lo, hi)
	racer.pos.y = clampf(racer.pos.y, floor_y, ceil_y)
	return supported_on_car


static func step_open_ocean_finish_physics(
	racer: StartingGrid.GridRacerState,
	dt: float,
	water_y: float = 0.0,
	tank_bounds: AABB = AABB(),
	all_racers: Array = [],
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M
) -> void:
	racer.water_age += dt

	var drag_factor: float = exp(-2.2 * dt)
	racer.vel.x *= drag_factor
	racer.vel.z *= drag_factor
	racer.vel.y *= exp(-2.6 * dt)

	var sink_accel: float = -2.1 + sin(racer.water_age * 2.4 + racer.pos.x) * 0.45
	racer.vel.y += sink_accel * dt
	racer.pos = racer.pos + racer.vel * dt

	var min_bottom_y: float = water_y - 4.4
	if tank_bounds.has_volume():
		var lo := tank_bounds.position
		var hi := tank_bounds.position + tank_bounds.size
		min_bottom_y = maxf(lo.y + TANK_FLOOR_CLEARANCE_M, water_y - 4.4)
		_clamp_racer_to_tank_xz(racer, lo, hi)

	var top_water_y: float = (
		water_y - TANK_SURFACE_MARGIN_M
		if tank_bounds.has_volume()
		else water_y - 0.15
	)
	if racer.pos.y > top_water_y:
		racer.pos.y = top_water_y
		if racer.vel.y > 0.0:
			racer.vel.y *= -0.25
	if racer.pos.y < min_bottom_y:
		racer.pos.y = min_bottom_y
		if racer.vel.y < 0.0:
			racer.vel.y = 0.0
		var bottom_drag: float = exp(-3.5 * dt)
		racer.vel.x *= bottom_drag
		racer.vel.z *= bottom_drag

	var supported_on_car: bool = false
	if tank_bounds.has_volume() and not all_racers.is_empty():
		supported_on_car = resolve_tank_pileup_for_racer(
			racer, all_racers, tank_bounds, water_y, car_width_meters, dt
		)

	var flat_fwd: Vector3 = Vec3Math.safe_normalize(Vector3(racer.forward.x, 0.0, racer.forward.z), Vector3.UP)
	racer.forward = Vec3Math.safe_normalize(racer.forward.lerp(flat_fwd, minf(1.0, dt * 1.8)), Vector3.UP)
	racer.right = Vec3Math.safe_normalize(racer.forward.cross(Vector3.UP), Vector3.UP)
	racer.up = Vec3Math.safe_normalize(racer.right.cross(racer.forward), Vector3.UP)

	if not supported_on_car:
		var bob_amp: float = 0.2 if racer.pos.y > min_bottom_y + 0.4 else 0.04
		var t_bob: float = minf(1.0, dt * 3.0)
		racer.pitch_offset = lerpf(racer.pitch_offset, sin(racer.water_age * 2.1) * bob_amp, t_bob)
		racer.roll_offset = lerpf(racer.roll_offset, cos(racer.water_age * 1.8) * bob_amp, t_bob)
	racer.speed = racer.vel.length()
	racer.g_force = 0.4

