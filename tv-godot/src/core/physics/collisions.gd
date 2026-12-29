class_name Collisions extends RefCounted
## Pure RefCounted O(N) sweep-and-prune car-to-car collisions, airborne bumps, and ocean-pool separation.

const COLLISION_S_WINDOW: float = 4.0

static var _nudge_handlers: Dictionary = {}


static func _get_nudge_handlers() -> Dictionary:
	if _nudge_handlers.is_empty():
		_nudge_handlers = {
			"drop": Callable(Collisions, "_nudge_drop"),
			"rail-kick": Callable(Collisions, "_nudge_rail_kick"),
			"speed-pulse": Callable(Collisions, "_nudge_speed_pulse"),
		}
	return _nudge_handlers


static func _nudge_drop(r: StartingGrid.GridRacerState, idx: int) -> void:
	var vel: Vector3 = (
		Vector3(r.vel.x, r.vel.y + 3.5, r.vel.z)
		if r.airborne
		else r.forward * maxf(12.0, r.speed) + r.up * 4.2
	)
	var pitch_kick: float = (1.0 if idx % 2 == 0 else -1.0) * 1.4
	var roll_kick: float = float((idx % 3) - 1) * 1.2
	RigidBody.launch_into_free_flight(r, vel, r.up * 1.3, pitch_kick, roll_kick, 0.0, false)


static func _nudge_rail_kick(r: StartingGrid.GridRacerState, idx: int) -> void:
	var sign_v: float = 1.0 if idx % 2 == 0 else -1.0
	if not r.airborne:
		r.lateral_vel += sign_v * 7.8
		r.roll_vel -= sign_v * 2.5
	else:
		r.vel = r.vel + r.right * (sign_v * 5.0)


static func _nudge_speed_pulse(r: StartingGrid.GridRacerState, _idx: int) -> void:
	if not r.airborne:
		r.speed = minf(34.0, r.speed + 9.5)
	else:
		r.vel = r.vel + r.forward * 8.0


static func nudge_pack_for_test(racers: Array, kind: String) -> void:
	var handlers: Dictionary = _get_nudge_handlers()
	if not handlers.has(kind):
		return
	var fn: Callable = handlers[kind]
	for idx in range(racers.size()):
		var r := racers[idx] as StartingGrid.GridRacerState
		if r == null or r.in_water or r.in_ocean or r.respawning:
			continue
		fn.call(r, idx)


static func _deterministic_jitter(a: StartingGrid.GridRacerState, b: StartingGrid.GridRacerState, salt: float) -> float:
	var v: float = sin((a.s + salt) * 12.9898 + (b.lateral + 2.13) * 78.233) * 43758.5453
	return (v - floorf(v)) - 0.5


static func _resolve_airborne_pair(
	a: StartingGrid.GridRacerState,
	b: StartingGrid.GridRacerState,
	flip_rot_scale: float,
	car_scale: float = 1.0
) -> void:
	var diff: Vector3 = b.pos - a.pos
	var dist: float = diff.length()
	if dist <= 1e-4 or dist >= 1.6 * car_scale:
		return

	var ref_r: StartingGrid.GridRacerState = b if a.airborne else a
	var rx: float = diff.dot(ref_r.right) / maxf(0.2, 0.72 * car_scale)
	var ry: float = diff.dot(ref_r.up) / maxf(0.2, 0.46 * car_scale)
	var rz: float = diff.dot(ref_r.forward) / maxf(0.3, 1.38 * car_scale)
	var ellip_sq: float = rx * rx + ry * ry + rz * rz
	if ellip_sq >= 1.0 or ellip_sq <= 1e-6:
		return

	var dir: Vector3 = diff / dist
	var pen: float = minf(0.22 * car_scale, dist * (1.0 / sqrt(ellip_sq) - 1.0))

	if a.airborne and b.airborne:
		var push: float = pen * 0.5
		a.pos = a.pos - dir * push
		b.pos = b.pos + dir * push
		var rel_vel: float = (b.vel - a.vel).dot(dir)
		if rel_vel < 0.0:
			var j_imp: float = -0.8 * rel_vel
			a.vel = a.vel - dir * j_imp
			b.vel = b.vel + dir * j_imp
			a.roll_vel += _deterministic_jitter(a, b, 1.0) * 2.5 * flip_rot_scale
			b.roll_vel += _deterministic_jitter(b, a, 2.0) * 2.5 * flip_rot_scale
		return

	var air_car: StartingGrid.GridRacerState = a if a.airborne else b
	var ground_car: StartingGrid.GridRacerState = b if a.airborne else a
	var away_dir: Vector3 = -dir if a.airborne else dir
	air_car.pos = air_car.pos + away_dir * (pen * 0.6)
	var rel_v: float = (air_car.vel - ground_car.vel).dot(away_dir)
	if rel_v < 0.0:
		var j_imp: float = -0.75 * rel_v
		air_car.vel = air_car.vel + away_dir * j_imp
		air_car.roll_vel += _deterministic_jitter(air_car, ground_car, 3.0) * 2.2 * flip_rot_scale

		var ground_imp: float = j_imp * 0.35
		var to_ground_dir: Vector3 = -away_dir
		ground_car.speed += to_ground_dir.dot(ground_car.forward) * ground_imp
		ground_car.lateral_vel += to_ground_dir.dot(ground_car.right) * ground_imp
		ground_car.normal_vel += maxf(0.0, to_ground_dir.dot(ground_car.up)) * ground_imp


static func resolve_pair_collision(
	a: StartingGrid.GridRacerState,
	b: StartingGrid.GridRacerState,
	flip_rot_scale: float,
	impulse_scale: float = 1.0,
	loop_length: float = 0.0,
	pit_scale: float = 1.0,
	car_scale: float = 1.0
) -> float:
	if (
		a.waiting_to_start
		or b.waiting_to_start
		or a.in_ocean
		or b.in_ocean
		or a.respawning
		or b.respawning
		or a.in_water
		or b.in_water
		or a.diving_to_ocean
		or b.diving_to_ocean
		# Scripted finishers fly/rest in world space with frozen track s/lateral; track-space
		# collisions between them would inject phantom pitch/roll kicks every tick.
		or a.post_finale_mode == FinaleTypes.POST_SCRIPTED
		or b.post_finale_mode == FinaleTypes.POST_SCRIPTED
		or a.on_finale_spur != b.on_finale_spur
	):
		return 0.0

	if a.airborne or b.airborne:
		_resolve_airborne_pair(a, b, flip_rot_scale, car_scale)
		return (b.vel - a.vel).length()

	var min_longitudinal: float = 1.45 * car_scale
	var min_lateral: float = 0.72 * car_scale

	var both_spur: bool = a.on_finale_spur and b.on_finale_spur
	var ds: float = (b.spur_s - a.spur_s) if both_spur else SpatialIndex.signed_s_delta(a.s, b.s, loop_length)
	var dl: float = b.lateral - a.lateral
	if absf(ds) >= min_longitudinal or absf(dl) >= min_lateral:
		return 0.0

	var imp_s: float = clampf(impulse_scale, 0.2, 4.0)
	var ally_cops: bool = RuleTypes.are_pursuer_teammates(a, b)
	if absf(dl) > absf(ds) * 0.45:
		var push: float = (min_lateral - absf(dl)) * 0.52
		var sign_v: float = 1.0 if dl >= 0.0 else -1.0
		a.lateral -= sign_v * push
		b.lateral += sign_v * push
		var avg_lat_vel: float = (a.lateral_vel + b.lateral_vel) * 0.5
		var rel_lat: float = absf(a.lateral_vel - b.lateral_vel)
		var a_is_cop: bool = RuleTypes.is_pursuer_role(a.role_id)
		var b_is_cop: bool = RuleTypes.is_pursuer_role(b.role_id)
		var eff_imp: float = imp_s * (0.28 if ally_cops else 1.0)
		var side_kick: float = 1.38 * eff_imp
		if a_is_cop != b_is_cop:
			# Wall-pin clamp: cop barely bounces back while evader is shoved firmly outward and scrubbed.
			var cop_kick: float = side_kick * 0.28
			var ev_kick: float = side_kick * 1.25
			if a_is_cop:
				a.lateral_vel = avg_lat_vel - sign_v * cop_kick
				b.lateral_vel = avg_lat_vel + sign_v * ev_kick
				b.speed *= 0.94
			else:
				a.lateral_vel = avg_lat_vel - sign_v * ev_kick
				b.lateral_vel = avg_lat_vel + sign_v * cop_kick
				a.speed *= 0.94
		else:
			a.lateral_vel = avg_lat_vel - sign_v * side_kick
			b.lateral_vel = avg_lat_vel + sign_v * side_kick
		var rot_mult: float = 0.15 if ally_cops else 1.0
		a.roll_vel += sign_v * 2.25 * eff_imp * rot_mult * flip_rot_scale
		b.roll_vel -= sign_v * 2.25 * eff_imp * rot_mult * flip_rot_scale
		a.yaw_vel -= sign_v * 1.45 * eff_imp * rot_mult * flip_rot_scale
		b.yaw_vel += sign_v * 1.45 * eff_imp * rot_mult * flip_rot_scale

		# Rear-quarter PIT maneuver: hitting a target's trailing flank imparts strong yaw torque
		# and triggers a brief recoverable spin-out. Never PIT fellow cops!
		if not ally_cops and absf(ds) >= 0.28 * car_scale and absf(ds) <= 1.40 * car_scale:
			var striker_is_a: bool = ds > 0.0
			var striker: StartingGrid.GridRacerState = a if striker_is_a else b
			var victim: StartingGrid.GridRacerState = b if striker_is_a else a
			var pit_attacker: bool = RuleTypes.is_pursuer_role(striker.role_id) or striker.role_id == "aggressive"
			if pit_attacker and not RuleTypes.is_pursuer_role(victim.role_id) and victim.speed > 9.0:
				var p_pow: float = clampf(pit_scale, 0.8, 3.0)
				var pit_dir: float = sign_v if striker_is_a else -sign_v
				victim.yaw_vel += pit_dir * (4.2 * p_pow) * maxf(0.55, flip_rot_scale)
				victim.lateral_vel += pit_dir * (2.1 * p_pow)
				victim.spin_out_timer = maxf(victim.spin_out_timer, clampf(0.55 * p_pow, 0.55, 1.15))
				victim.speed *= 0.86
				victim.just_takedown_impact = maxf(victim.just_takedown_impact, 2.6 * p_pow)
				striker.just_takedown_impact = maxf(striker.just_takedown_impact, 1.3 * p_pow)
		return maxf(side_kick, rel_lat)

	var total_push: float = min_longitudinal - absf(ds)
	var sign_v: float = 1.0 if ds >= 0.0 else -1.0
	if a.speed > 2.0 and b.speed > 2.0:
		if sign_v > 0.0:
			if both_spur:
				b.spur_s += total_push
			b.s += total_push
		else:
			if both_spur:
				a.spur_s += total_push
			a.s += total_push
	else:
		var push: float = total_push * 0.5
		if both_spur:
			a.spur_s -= sign_v * push
			b.spur_s += sign_v * push
		a.s -= sign_v * push
		b.s += sign_v * push

	var mass_a: float = a.spec.mass if a.spec != null else 1.0
	var mass_b: float = b.spec.mass if b.spec != null else 1.0
	var total_m: float = mass_a + mass_b
	var va: float = a.speed
	var vb: float = b.speed
	var restitution: float = clampf(0.76 * imp_s, 0.25, 1.35)
	var impact: float = absf(va - vb) * imp_s
	var rear_striker: StartingGrid.GridRacerState = a if ds > 0.0 else b
	var rear_victim: StartingGrid.GridRacerState = b if ds > 0.0 else a
	if (
		not ally_cops
		and RuleTypes.is_pursuer_role(rear_striker.role_id)
		and not RuleTypes.is_pursuer_role(rear_victim.role_id)
	):
		# Rear ramming unsettles the evader instead of catapulting them ahead.
		var p_pow: float = clampf(pit_scale, 0.8, 3.0)
		var push_dir: float = 1.0 if rear_victim.lateral >= 0.0 else -1.0
		rear_victim.speed = minf(rear_victim.speed, maxf(8.0, rear_striker.speed * 0.92))
		rear_victim.yaw_vel += push_dir * 2.2 * p_pow
		rear_victim.lateral_vel += push_dir * 1.35
		rear_striker.speed = maxf(rear_striker.speed * 0.96, rear_victim.speed + 0.8)
	else:
		a.speed = (mass_a * va + mass_b * vb + mass_b * restitution * (vb - va)) / total_m
		b.speed = (mass_b * vb + mass_a * va + mass_a * restitution * (va - vb)) / total_m
	a.pitch_vel -= sign_v * minf(2.8 * imp_s, impact * 0.35) * flip_rot_scale
	b.pitch_vel += sign_v * minf(2.8 * imp_s, impact * 0.35) * flip_rot_scale
	a.normal_vel += minf(0.8 * imp_s, impact * 0.08) * flip_rot_scale
	b.normal_vel += minf(0.8 * imp_s, impact * 0.08) * flip_rot_scale
	return impact


static func _sync_adjusted_grounded_racer(
	racer: StartingGrid.GridRacerState,
	racer_idx: int,
	course: SimTypes.TrackCourseData,
	sc: RigidBody.PhysicsScratch,
	rail_height: float = 0.36,
	car_scale: float = 1.0
) -> void:
	if racer == null or racer.airborne or course == null or course.samples.is_empty():
		return
	var smp := sc.updated_sample
	if racer.on_finale_spur and course.finale_spur != null and not course.finale_spur.samples.is_empty():
		var spur: SimTypes.TrackCourseData = course.finale_spur
		racer.spur_s = clampf(racer.spur_s, 0.05, maxf(0.1, spur.total_length - 0.16))
		racer.s = maxf(0.0, course.spur_branch_s) + racer.spur_s
		racer.total_s = float(racer.lap) * course.total_length + racer.spur_s
		TrackGeometry.sample_track_at_s_into(spur, racer.spur_s, smp)
	else:
		if course.is_closed_loop and course.total_length > 1e-4:
			# Clamp inside [0.02, total_length - 0.02] instead of wrapping with fposmod so
			# a collision near the start/finish seam can never silently skip or double-count a lap.
			var max_loop_s: float = maxf(0.04, course.total_length - 0.02)
			racer.s = clampf(racer.s, 0.02, max_loop_s)
			racer.total_s = float(racer.lap) * course.total_length + racer.s
		else:
			var max_s: float = maxf(0.2, course.total_length - 0.16)
			racer.s = clampf(racer.s, 0.2, max_s)
			racer.total_s = racer.s

		var has_hint: bool = racer_idx >= 0 and racer_idx < sc.sample_hints.size()
		var hint_lo: int = sc.sample_hints[racer_idx] if has_hint else -1
		var next_hint: int = RigidBody.sample_track_fast_into(course, racer.s, smp, hint_lo)
		if has_hint:
			sc.sample_hints[racer_idx] = next_hint

	var body_hw: float = 0.36 * car_scale + (absf(sin(racer.yaw_offset)) * 0.32 * car_scale if absf(racer.yaw_offset) > 1e-5 else 0.0)
	sc.rail_geo.car_roof_h = TrackGeometry.BASE_CAR_HEIGHT_M * car_scale
	var lat_bounds: Vector2 = TrackGeometry.compute_lateral_bounds_into(
		smp, rail_height, body_hw, sc.rail_geo
	)
	var broken_mask: int = (
		TrackHazards.get_broken_side_mask(course.hazards, racer.s)
		if (not smp.is_loop and not course.hazards.is_empty() and not racer.on_finale_spur)
		else 0
	)
	if (broken_mask & 2) == 0 and racer.lateral > lat_bounds.y:
		racer.lateral = lat_bounds.y
		if racer.lateral_vel > 0.0:
			racer.lateral_vel = 0.0
	elif (broken_mask & 1) == 0 and racer.lateral < lat_bounds.x:
		racer.lateral = lat_bounds.x
		if racer.lateral_vel < 0.0:
			racer.lateral_vel = 0.0

	var pitch_sin: float = absf(sin(racer.pitch_offset)) if absf(racer.pitch_offset) > 1e-5 else 0.0
	var roll_sin: float = absf(sin(racer.roll_offset)) if absf(racer.roll_offset) > 1e-5 else 0.0
	var body_tilt_clearance: float = minf(0.18 * car_scale, (pitch_sin * 0.42 + roll_sin * 0.24) * car_scale)
	racer.pos = (
		smp.pos
		+ smp.right * racer.lateral
		+ smp.normal * (0.02 + racer.normal_offset + body_tilt_clearance)
	)
	racer.forward = smp.tangent
	racer.up = smp.normal
	racer.right = smp.right
	racer.vel = (
		smp.tangent * racer.speed
		+ smp.right * racer.lateral_vel
		+ smp.normal * racer.normal_vel
	)


static func resolve_pack_collisions(
	racers: Array,
	cfg: SceneTypes.PhysicsConfigData = null,
	spatial_index: SpatialIndex.TrackSpatialIndex = null,
	scratch: RigidBody.PhysicsScratch = null,
	rule_set: EventRuleSet = null,
	rule_ctx: RuleTypes.RuleTickContext = null,
	mod_a: RuleTypes.PhysicsModifierData = null,
	mod_b: RuleTypes.PhysicsModifierData = null,
	course: SimTypes.TrackCourseData = null
) -> void:
	var n: int = racers.size()
	if n < 2:
		return

	var active_cfg: SceneTypes.PhysicsConfigData = cfg if cfg != null else PhysicsConfig.get_default_config()
	var sc: RigidBody.PhysicsScratch = scratch if scratch != null else RigidBody.get_default_scratch()
	var flip_rot_scale: float = 1.0 - clampf(active_cfg.flip_prevention, 0.0, 1.0) * 0.88
	var car_scale: float = TrackGeometry.car_scale_for_width(course.car_width_meters) if course != null else 1.0
	var eff_window: float = COLLISION_S_WINDOW * car_scale
	var min_long: float = 1.45 * car_scale
	var min_lat: float = 0.72 * car_scale
	var rail_h: float = course.rail_height_meters if course != null else 0.36

	var grid: Array[StartingGrid.GridRacerState] = sc.grid_racers if sc.grid_ready else sc.sync_grid_racers(racers)
	sc.ensure_racers(n)
	var adjusted: PackedByteArray = sc.collision_adjusted
	var any_adjusted: bool = false
	var sync_poses: bool = course != null and not course.samples.is_empty()
	if sync_poses:
		for i in range(n):
			adjusted[i] = 0

	var idx: SpatialIndex.TrackSpatialIndex
	if spatial_index != null and spatial_index.count == n:
		idx = spatial_index
	else:
		idx = SpatialIndex.build_track_spatial_index(racers, sc.collision_spatial_index, grid)
		sc.collision_spatial_index = idx

	var loop_len: float = idx.loop_length
	var has_rule_mods: bool = rule_set != null and mod_a != null and mod_b != null
	var skip_car_pairs: bool = rule_ctx != null and rule_ctx.ghost_collisions

	var order: Array[int] = idx.order
	if sc.water_indices.size() < n:
		sc.water_indices.resize(n)
	var water_count: int = 0

	for k in range(n):
		var idx_a: int = order[k]
		var a: StartingGrid.GridRacerState = grid[idx_a]
		if a == null or a.waiting_to_start:
			continue
		if a.in_water:
			sc.water_indices[water_count] = idx_a
			water_count += 1
			continue
		if skip_car_pairs or a.in_ocean or a.respawning or a.diving_to_ocean:
			continue

		for m in range(k + 1, n):
			var idx_b: int = order[m]
			var b: StartingGrid.GridRacerState = grid[idx_b]
			if b == null:
				continue
			var ds_ab: float = b.s - a.s
			if ds_ab > eff_window:
				break
			if a.on_finale_spur != b.on_finale_spur:
				continue
			if not a.airborne and not b.airborne and (ds_ab >= min_long or absf(b.lateral - a.lateral) >= min_lat):
				continue
			var pair_scale: float = 1.0
			var pair_pit_scale: float = 1.0
			if has_rule_mods:
				mod_a.reset()
				mod_b.reset()
				rule_set.resolve_racer_modifiers(a, rule_ctx, mod_a)
				rule_set.resolve_racer_modifiers(b, rule_ctx, mod_b)
				pair_scale = maxf(mod_a.collision_impulse_scale, mod_b.collision_impulse_scale)
				pair_pit_scale = maxf(mod_a.pit_power_scale, mod_b.pit_power_scale)
			var was_grounded_pair: bool = not a.airborne and not b.airborne
			var prev_as: float = a.s
			var prev_al: float = a.lateral
			var prev_bs: float = b.s
			var prev_bl: float = b.lateral
			var impact: float = resolve_pair_collision(a, b, flip_rot_scale, pair_scale, loop_len, pair_pit_scale, car_scale)
			if sync_poses and was_grounded_pair and (
				a.s != prev_as or a.lateral != prev_al or b.s != prev_bs or b.lateral != prev_bl
			):
				adjusted[idx_a] = 1
				adjusted[idx_b] = 1
				any_adjusted = true
			if rule_set != null and impact > 0.05:
				rule_set.on_racer_collision(a, b, impact, rule_ctx)

		# Wrap-around collision check across closed-loop seam (s near loop_len vs s near 0).
		if not a.on_finale_spur and loop_len > eff_window * 2.0 and (a.s + eff_window) >= loop_len:
			for m_wrap in range(0, k):
				var idx_b: int = order[m_wrap]
				var b: StartingGrid.GridRacerState = grid[idx_b]
				if b == null or b.on_finale_spur:
					continue
				var ds_wrap: float = (b.s + loop_len) - a.s
				if ds_wrap > eff_window:
					break
				if not a.airborne and not b.airborne and (ds_wrap >= min_long or absf(b.lateral - a.lateral) >= min_lat):
					continue
				var pair_scale: float = 1.0
				var pair_pit_scale: float = 1.0
				if has_rule_mods:
					mod_a.reset()
					mod_b.reset()
					rule_set.resolve_racer_modifiers(a, rule_ctx, mod_a)
					rule_set.resolve_racer_modifiers(b, rule_ctx, mod_b)
					pair_scale = maxf(mod_a.collision_impulse_scale, mod_b.collision_impulse_scale)
					pair_pit_scale = maxf(mod_a.pit_power_scale, mod_b.pit_power_scale)
				var was_grounded_pair: bool = not a.airborne and not b.airborne
				var prev_as: float = a.s
				var prev_al: float = a.lateral
				var prev_bs: float = b.s
				var prev_bl: float = b.lateral
				var impact: float = resolve_pair_collision(a, b, flip_rot_scale, pair_scale, loop_len, pair_pit_scale, car_scale)
				if sync_poses and was_grounded_pair and (
					a.s != prev_as or a.lateral != prev_al or b.s != prev_bs or b.lateral != prev_bl
				):
					adjusted[idx_a] = 1
					adjusted[idx_b] = 1
					any_adjusted = true
				if rule_set != null and impact > 0.05:
					rule_set.on_racer_collision(a, b, impact, rule_ctx)

	if any_adjusted:
		for i in range(n):
			if adjusted[i] == 1:
				_sync_adjusted_grounded_racer(grid[i], i, course, sc, rail_h, car_scale)

	var water_min_dist: float = 1.25 * car_scale
	for i in range(water_count):
		var a: StartingGrid.GridRacerState = grid[sc.water_indices[i]]
		if a == null:
			continue
		for j in range(i + 1, water_count):
			var b: StartingGrid.GridRacerState = grid[sc.water_indices[j]]
			if b == null:
				continue
			var diff: Vector3 = b.pos - a.pos
			var dist: float = diff.length()
			if dist < water_min_dist and dist > 1e-4:
				var push: float = (water_min_dist - dist) * 0.45
				var dir: Vector3 = diff / dist
				a.pos = a.pos - dir * push
				b.pos = b.pos + dir * push
				a.pos.y = maxf(-4.4, a.pos.y)
				b.pos.y = maxf(-4.4, b.pos.y)
