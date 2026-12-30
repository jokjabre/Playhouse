class_name HazardPhysics extends RefCounted
## Pure RefCounted plug-and-play physics evaluator for track hazards.
## Handles wheel/center cutout checks, overhang drop-lean, and extensible
## per-hazard-kind physics effects registered via register_effect().
## Zero per-tick heap allocations.

const WHEEL_HALF_TRACK: float = 0.34

## Optional non-cutout hazard physics handlers:
##   kind -> Callable(racer, hazard, flat_lat, dt, wheel_bias) -> void
static var _effect_handlers: Dictionary[String, Callable] = {}
static var _defaults_registered: bool = false


static func _ensure_defaults() -> void:
	if _defaults_registered:
		return
	_defaults_registered = true
	register_effect(BoosterGateHazard.KIND, Callable(HazardPhysics, &"_apply_booster_gate_effect"))
	register_effect(OilSlickHazard.KIND, Callable(HazardPhysics, &"_apply_oil_slick_effect"))
	register_effect(SweeperGateHazard.KIND, Callable(HazardPhysics, &"_apply_sweeper_gate_effect"))


static func register_effect(kind: String, handler: Callable) -> void:
	if kind.is_empty() or not handler.is_valid():
		return
	_effect_handlers[kind] = handler


static func has_effect(kind: String) -> bool:
	_ensure_defaults()
	return _effect_handlers.has(kind)


## Evaluates hazards under `racer` for this physics sub-step.
## Returns overhang tip side (-1 = left, +1 = right, 0 = center/full drop)
## via out-param? No — returns int bitmask-free code:
##   -2 = no cutout hit
##   -1 = cutout drop (tipped off left edge)
##    0 = cutout drop (center / both wheels)
##   +1 = cutout drop (tipped off right edge)
static func evaluate_racer_hazards(
	racer: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	sample: SimTypes.TrackSampleData,
	input: SimTypes.ControlInputData,
	dt: float,
	sim_time: float = 0.0
) -> int:
	_ensure_defaults()
	if sample.is_gap or sample.is_loop or course.hazards.is_empty():
		racer.overhang_side = 0
		racer.overhang_timer = 0.0
		return -2

	if not TrackHazards.has_hazard_in_range(course.hazards, racer.s, racer.s):
		racer.overhang_side = 0
		racer.overhang_timer = maxf(0.0, racer.overhang_timer - dt * 3.5)
		return -2

	var h_bank_eff: float = sample.bank_angle
	var h_cos_b: float = maxf(0.55, cos(h_bank_eff))
	var h_flat_lat: float = racer.lateral * h_cos_b
	var wheel_half_track: float = WHEEL_HALF_TRACK * TrackGeometry.car_scale_for_width(course.car_width_meters)
	var h_left_lat: float = h_flat_lat - wheel_half_track
	var h_right_lat: float = h_flat_lat + wheel_half_track

	var cut_center: bool = TrackHazards.is_cutout_at(course.hazards, racer.s, h_flat_lat)
	var cut_left: bool = TrackHazards.is_cutout_at(course.hazards, racer.s, h_left_lat)
	var cut_right: bool = TrackHazards.is_cutout_at(course.hazards, racer.s, h_right_lat)

	if cut_center or (cut_left and cut_right):
		return 0
	if cut_left or cut_right:
		var oh_side: int = -1 if cut_left else 1
		if _apply_overhang_drop_lean(racer, oh_side, dt, input):
			return oh_side
		return -2

	racer.overhang_side = 0
	racer.overhang_timer = maxf(0.0, racer.overhang_timer - dt * 3.5)

	# Dispatch any custom registered non-cutout hazard effects (e.g. future oil slick, boost pad, rumble strip).
	if not _effect_handlers.is_empty():
		_dispatch_custom_effects(racer, course.hazards, h_flat_lat, h_left_lat, h_right_lat, dt, sim_time)

	return -2


static func _dispatch_custom_effects(
	racer: StartingGrid.GridRacerState,
	hazards: Array[SimTypes.TrackHazardData],
	flat_lat: float,
	left_lat: float,
	right_lat: float,
	dt: float,
	sim_time: float = 0.0
) -> void:
	for h in hazards:
		if h.s_end < racer.s:
			continue
		if h.s_start > racer.s:
			break
		if h.is_cutout():
			continue
		var fn: Callable = _effect_handlers.get(h.kind, Callable())
		if not fn.is_valid():
			continue
		var bias: float = 0.0
		var hit: bool = false
		if flat_lat >= h.lat_left and flat_lat <= h.lat_right:
			hit = true
		elif left_lat >= h.lat_left and left_lat <= h.lat_right:
			hit = true
			bias = -1.0
		elif right_lat >= h.lat_left and right_lat <= h.lat_right:
			hit = true
			bias = 1.0
		if hit:
			fn.call(racer, h, flat_lat, dt, bias, sim_time)


static func _apply_booster_gate_effect(
	racer: StartingGrid.GridRacerState,
	hazard: SimTypes.TrackHazardData,
	flat_lat: float,
	_dt: float,
	_wheel_bias: float,
	_sim_time: float = 0.0
) -> void:
	if racer.booster_cooldown > 0.0 or racer.finished or racer.eliminated or racer.airborne:
		return
	var mid_lat: float = (hazard.lat_left + hazard.lat_right) * 0.5
	var half_span: float = maxf(0.25, (hazard.lat_right - hazard.lat_left) * 0.5)
	var center_t: float = 1.0 - clampf(absf(flat_lat - mid_lat) / half_span, 0.0, 1.0)
	var kick: float = lerpf(8.5, 11.5, clampf(hazard.severity, 0.0, 1.0)) * lerpf(0.84, 1.0, center_t)
	var boost_cap: float = minf(44.0, maxf(racer.speed + 5.0, 38.5))
	racer.speed = minf(boost_cap, racer.speed + kick)
	racer.booster_cooldown = 0.85
	racer.booster_fx_timer = 0.70
	racer.draft_slingshot_timer = maxf(racer.draft_slingshot_timer, 0.85)
	racer.pitch_vel -= 1.35
	racer.just_boosted = clampf(kick / 9.5, 0.75, 1.35)


static func _apply_oil_slick_effect(
	racer: StartingGrid.GridRacerState,
	hazard: SimTypes.TrackHazardData,
	_flat_lat: float,
	_dt: float,
	wheel_bias: float,
	_sim_time: float = 0.0
) -> void:
	if racer.finished or racer.eliminated or racer.airborne:
		return
	racer.slick_timer = maxf(racer.slick_timer, 0.55)
	if racer.slick_cooldown > 0.0 or racer.speed <= 7.5:
		return
	var kick_dir: float = 0.0
	if absf(wheel_bias) > 0.5:
		kick_dir = wheel_bias
	elif absf(racer.lateral_vel) > 0.35:
		kick_dir = signf(racer.lateral_vel)
	else:
		kick_dir = -1.0 if ((hazard.edge_seed ^ int(absi(racer.id.hash()))) & 1) == 0 else 1.0
	var sev: float = clampf(hazard.severity, 0.5, 1.0)
	racer.slick_timer = lerpf(1.05, 1.50, sev)
	racer.slick_cooldown = 1.65
	racer.yaw_vel += kick_dir * lerpf(2.8, 4.4, sev)
	racer.lateral_vel += kick_dir * lerpf(1.8, 3.0, sev)
	racer.speed *= lerpf(0.95, 0.91, sev)
	racer.slip_intensity = maxf(racer.slip_intensity, 0.92)
	racer.just_oil_slipped = clampf(sev * 1.1, 0.65, 1.30)
	racer.hazard_recovery_timer = maxf(racer.hazard_recovery_timer, 1.35)


static func _apply_sweeper_gate_effect(
	racer: StartingGrid.GridRacerState,
	hazard: SimTypes.TrackHazardData,
	flat_lat: float,
	_dt: float,
	_wheel_bias: float,
	sim_time: float = 0.0
) -> void:
	if racer.sweeper_cooldown > 0.0 or racer.finished or racer.eliminated or racer.airborne:
		return
	var arm_span := SweeperGateHazard.get_arm_span_at(hazard, sim_time)
	if flat_lat + WHEEL_HALF_TRACK < arm_span.x or flat_lat - WHEEL_HALF_TRACK > arm_span.y:
		return
	var c_lat: float = (arm_span.x + arm_span.y) * 0.5
	var arm_vel: float = SweeperGateHazard.get_velocity_lat_at(hazard, sim_time)
	var punt_dir: float = signf(arm_vel) if absf(arm_vel) > 0.6 else (1.0 if flat_lat >= c_lat else -1.0)
	var sev: float = clampf(hazard.severity, 0.25, 1.0)
	racer.lateral_vel += punt_dir * lerpf(4.8, 6.8, sev)
	racer.yaw_vel += punt_dir * lerpf(4.2, 6.2, sev)
	racer.roll_vel -= punt_dir * 2.4
	racer.spin_out_timer = maxf(racer.spin_out_timer, 0.32)
	racer.speed = maxf(12.0, racer.speed * 0.88)
	racer.hazard_recovery_timer = maxf(racer.hazard_recovery_timer, 1.85)
	racer.sweeper_cooldown = 0.75
	racer.just_sweeper_hit = clampf(0.85 + 0.45 * sev, 0.75, 1.35)
	racer.sweeper_hit_fx = maxf(racer.sweeper_hit_fx, racer.just_sweeper_hit)
	racer.sweeper_hit_dir = punt_dir


static func _apply_overhang_drop_lean(
	racer: StartingGrid.GridRacerState,
	side: int,
	dt: float,
	input: SimTypes.ControlInputData
) -> bool:
	# Tight drop-lean tug: overhanging a broken edge quickly pulls the car outward,
	# drops the unsupported side downward, and scrubs speed so cars can't cruise half-over air.
	var f_side: float = float(side)
	racer.overhang_side = side
	racer.overhang_timer += dt
	var esc: float = clampf(racer.overhang_timer / 0.14, 0.0, 1.0)
	var counter_saving: bool = (input.steer * f_side) < -0.25
	var pull_force: float = lerpf(8.5, 16.5, esc) * (0.78 if counter_saving else 1.0)

	racer.lateral_vel += f_side * pull_force * dt
	racer.roll_vel += f_side * lerpf(9.5, 18.0, esc) * dt
	racer.yaw_vel += f_side * lerpf(3.5, 8.0, esc) * dt
	racer.normal_vel -= lerpf(4.2, 8.5, esc) * dt
	racer.speed = maxf(2.0, racer.speed * (1.0 - lerpf(1.2, 2.6, esc) * dt))
	racer.wall_scrub = maxf(racer.wall_scrub, 0.65 + esc * 0.35)

	var moving_out_hard: bool = (racer.lateral_vel * f_side) > 1.65 and racer.overhang_timer >= 0.08
	var timed_out: bool = racer.overhang_timer >= (0.22 if counter_saving else 0.14)
	return moving_out_hard or timed_out


## Launches a racer cleanly downward into a hazard cutout opening (big hole or broken side).
static func launch_cutout_drop(
	racer: StartingGrid.GridRacerState,
	sample: SimTypes.TrackSampleData,
	overhang_tip_side: int
) -> void:
	var tip_f: float = float(overhang_tip_side)
	racer.overhang_side = 0
	racer.overhang_timer = 0.0
	# Broken track & holes drop cars down cleanly instead of popping them off the seam.
	# Only the very fastest cars carry enough momentum to skim a short opening.
	var fast_t: float = clampf((racer.speed - 25.0) / 9.0, 0.0, 1.0)
	var entry_speed: float = racer.speed * lerpf(0.78, 0.90, fast_t)
	var drop_kick: float = lerpf(4.6, 0.35, fast_t) + (1.4 if overhang_tip_side != 0 else 0.0)
	var entry_nvel: float = minf(0.0, racer.normal_vel) - drop_kick
	var launch_vel: Vector3 = (
		sample.tangent * entry_speed
		+ sample.right * (racer.lateral_vel + tip_f * 3.2)
		+ sample.normal * entry_nvel
	)
	var drop_pitch_kick: float = lerpf(3.1, 0.35, fast_t)
	var drop_roll_kick: float = clampf(racer.lateral_vel * 0.14 + tip_f * 4.4, -5.2, 5.2)
	racer.speed = entry_speed
	racer.hazard_airborne = true
	RigidBody.launch_into_free_flight(
		racer,
		launch_vel,
		Vector3.ZERO,
		drop_pitch_kick,
		drop_roll_kick,
		-racer.lateral_vel * 0.06,
		false
	)
