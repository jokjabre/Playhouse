class_name Wheel3DSimRunner extends RefCounted
## Production fixed-step coordinator promoting Wheel3DPhysics + Wheel3DDriver
## across all event modes (race, circuit, pursuit, show, endless, stunt),
## water chutes, ocean splashdowns, and all finale controllers.

const FINALE_OPEN_TRIGGER_MARGIN_M: float = 1.6
const DEFAULT_OOB_OFFSET_M: float = 0.05
const MIN_LAP_WRAP_PROGRESS_RATIO: float = 0.45
const RESPAWN_TRANSIT_SEC: float = 1.05
const RESPAWN_GHOST_SEC: float = 0.85

var physics: Wheel3DPhysics = Wheel3DPhysics.new()
var driver: Wheel3DDriver = Wheel3DDriver.new()
var config: Wheel3DConfig = Wheel3DConfig.new()
var blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var wrap_open_end: bool = false
var pack_mode_override: String = ""
var active_overrides: Dictionary = {}

var _driver_cb: Callable = Callable()
var _prev_waiting: PackedByteArray = PackedByteArray()
var _prev_respawning: PackedByteArray = PackedByteArray()
var _prev_lap: PackedInt32Array = PackedInt32Array()
var _prev_on_spur: PackedByteArray = PackedByteArray()
var _prev_course_id: int = 0
var _active_count_cache: int = 0
var _last_show_mode: bool = false
var _last_show_idx: int = 0
var _scratch_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _scratch_rigid: RigidBody.PhysicsScratch = RigidBody.PhysicsScratch.new()
var _spur_entered_time: PackedFloat32Array = PackedFloat32Array()
var _last_respawn_target_s: PackedFloat32Array = PackedFloat32Array()
var _last_respawn_time: PackedFloat32Array = PackedFloat32Array()


func _init() -> void:
	physics.external_lifecycle = true
	_driver_cb = Callable(self, &"_on_driver_step")


func _on_driver_step(
	bodies: Array[Wheel3DBody],
	racers: Array,
	course: SimTypes.TrackCourseData,
	race_time: float,
	dt: float
) -> void:
	driver.drive_all(bodies, racers, course, config, race_time, dt)


static func build_config_for_scene(
	scene: SceneTypes.SceneData,
	pack_catch_up: bool = true
) -> Wheel3DConfig:
	var cfg := Wheel3DConfig.new()
	if scene != null and scene.rule_config != null:
		var rc: Dictionary = scene.rule_config
		if rc.has("packMode"):
			var pm: String = str(rc.get("packMode", "multi")).strip_edges().to_lower()
			if pm == "off" or pm == "multi" or pm == "tight":
				cfg.pack_mode = pm
		elif not pack_catch_up:
			cfg.pack_mode = "off"
		else:
			cfg.pack_mode = "multi"
	elif not pack_catch_up:
		cfg.pack_mode = "off"
	if scene != null and scene.physics != null:
		var sp := scene.physics
		if sp.gravity > 1.0:
			cfg.gravity = clampf(sp.gravity, 9.0, 22.0)
		cfg.rail_contain = sp.prevent_fall_off_track
	return cfg


func apply_config_overrides(overrides: Dictionary) -> void:
	active_overrides = overrides.duplicate(true)
	if active_overrides.has("pack_mode"):
		var pm: String = str(active_overrides["pack_mode"]).strip_edges().to_lower()
		pack_mode_override = pm if (pm == "off" or pm == "multi" or pm == "tight") else ""
	else:
		pack_mode_override = ""
	if active_overrides.is_empty():
		return
	var saved_ocean_y: float = config.ocean_y
	config.apply_dict(active_overrides)
	physics.config.apply_dict(active_overrides)
	config.ocean_y = saved_ocean_y
	physics.config.ocean_y = saved_ocean_y
	driver.evader_aggression = config.evader_aggression
	driver.cop_aggression = config.cop_aggression


func reset_round(
	racers: Array,
	course: SimTypes.TrackCourseData,
	scene: SceneTypes.SceneData,
	seed_val: int = 42,
	pack_catch_up: bool = true
) -> void:
	config = build_config_for_scene(scene, pack_catch_up)
	if course != null and course.floor_y > -200.0:
		config.ocean_y = course.floor_y - DEFAULT_OOB_OFFSET_M
	physics.external_lifecycle = true
	physics.blueprint = blueprint
	physics.init_bodies(racers, config)
	driver.reset_telemetry()

	var n: int = racers.size()
	_prev_waiting.resize(n)
	_prev_respawning.resize(n)
	_prev_lap.resize(n)
	_prev_on_spur.resize(n)
	_spur_entered_time.resize(n)
	_last_respawn_target_s.resize(n)
	_last_respawn_time.resize(n)
	_last_respawn_target_s.fill(-100.0)
	_last_respawn_time.fill(-100.0)
	_prev_course_id = course.get_instance_id() if course != null else 0
	_active_count_cache = n

	var rng := DeterministicRng.new(maxi(1, abs(seed_val) + 7919))
	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		var b: Wheel3DBody = physics.bodies[i]
		if r == null or b == null:
			continue
		var canon_role: String = Wheel3DRoles.canonicalize_role(r.role_id)
		var raw_role_clean: String = r.role_id.strip_edges().to_lower()
		if raw_role_clean.is_empty() or raw_role_clean == "racer" or raw_role_clean == "neutral":
			var cid_name: String = r.customization.chassis if r.customization != null else ""
			canon_role = Wheel3DRoles.pick_personality_for_chassis(cid_name, i, rng)
		r.role_id = canon_role
		b.role_id = canon_role
		# Seeded rookie -> pro variation separated from driving role (0.38..1.00).
		var skill: float = rng.next_range(0.38, 1.00)
		b.ai_skill = skill
		b.ai_effective_skill = skill
		b.ai_apex_noise_phase = rng.next_range(0.0, TAU)
		b.prev_lap_tracked = r.lap
		b.course_override = null
		b.external_active = _is_racer_on_track_active(r)

		_prev_waiting[i] = 1 if r.waiting_to_start else 0
		_prev_respawning[i] = 1 if (r.respawning or r.in_ocean) else 0
		_prev_lap[i] = r.lap
		_prev_on_spur[i] = 1 if r.on_finale_spur else 0
		_spur_entered_time[i] = -1.0

		# Preserve ShowRuleSet staged poses untouched; only sync active starting-grid cars.
		if not b.external_active:
			_restore_racer_pose_on_inactive_init(r)
	if not active_overrides.is_empty():
		apply_config_overrides(active_overrides)


func _restore_racer_pose_on_inactive_init(_r: StartingGrid.GridRacerState) -> void:
	# Intentionally keeps StartingGrid / ShowRuleSet staged pose intact.
	pass


static func _is_racer_on_track_active(r: StartingGrid.GridRacerState) -> bool:
	if r == null:
		return false
	return (
		not r.waiting_to_start
		and not r.eliminated
		and not r.respawning
		and not r.in_ocean
		and not r.in_water
		and not r.diving_to_ocean
		and r.post_finale_mode == FinaleTypes.POST_NONE
	)


func _sync_body_from_racer(
	b: Wheel3DBody,
	r: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData
) -> void:
	var b_course: SimTypes.TrackCourseData = b.course_override if b.course_override != null else course
	var target_s: float = r.spur_s if (b.course_override != null and r.on_finale_spur) else r.s
	var saved_total_s: float = b.total_s
	var saved_lap: int = r.lap
	b.reset_to_pose(r.pos, r.forward, r.up, r.vel, target_s, r.lateral)
	b.total_s = maxf(saved_total_s, r.total_s) if saved_total_s > 0.0 else r.total_s
	b.lap = saved_lap
	b.prev_lap_tracked = saved_lap
	b.eliminated = r.eliminated
	b.respawning = r.respawning
	b.out_of_bounds = r.in_ocean
	b.just_respawned = false
	if b_course != null and not b_course.samples.is_empty():
		TrackGeometry.sample_track_at_s_into(b_course, clampf(target_s, 0.0, b_course.total_length), _scratch_sample)
		b.last_track_up = _scratch_sample.normal
		b.last_track_right = _scratch_sample.right
		b.last_safe_s = clampf(target_s, 0.0, maxf(0.0, b_course.total_length - 4.0))


func sync_from_racers(racers: Array, course: SimTypes.TrackCourseData) -> void:
	var n: int = mini(racers.size(), physics.bodies.size())
	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		var b: Wheel3DBody = physics.bodies[i]
		if r == null or b == null:
			continue
		_sync_body_from_racer(b, r, course)
		b.external_active = _is_racer_on_track_active(r)
		_prev_waiting[i] = 1 if r.waiting_to_start else 0
		_prev_respawning[i] = 1 if (r.respawning or r.in_ocean) else 0
		_prev_lap[i] = r.lap
		_prev_on_spur[i] = 1 if r.on_finale_spur else 0


func _sync_pack_mode(params: SimulationStep.SubStepParams) -> void:
	if not pack_mode_override.is_empty():
		config.pack_mode = pack_mode_override
		physics.config.pack_mode = pack_mode_override
		return
	var pm: String = config.pack_mode
	if params.rule_config != null and params.rule_config.has("packMode"):
		var raw_pm: String = str(params.rule_config.get("packMode", pm)).strip_edges().to_lower()
		if raw_pm == "off" or raw_pm == "multi" or raw_pm == "tight":
			pm = raw_pm
	elif not params.pack_catch_up:
		pm = "off"
	elif pm == "off":
		pm = "multi"
	config.pack_mode = pm
	physics.config.pack_mode = pm


func step_fixed(
	fixed: FixedStep,
	sim_dt: float,
	params: SimulationStep.SubStepParams,
	state_buffer: SimulationStep.StateBuffer,
	pose_buf: FixedStep.PoseBuffer = null
) -> int:
	if fixed == null or params == null or params.course == null or params.course.samples.is_empty():
		return 0
	var racers: Array = params.racers
	var n: int = racers.size()
	if n == 0:
		return 0
	if physics.bodies.size() != n or params.course.get_instance_id() != _prev_course_id:
		reset_round(racers, params.course, null, 42, params.pack_catch_up)

	_sync_pack_mode(params)
	if state_buffer != null:
		state_buffer.ensure_racers(n)
		state_buffer.clear_events(n)

	var max_frame_dt: float = fixed.fixed_dt * float(fixed.max_steps_per_frame)
	var clamped_dt: float = minf(maxf(0.0, sim_dt), max_frame_dt)
	fixed._accumulator = minf(fixed._accumulator + clamped_dt, max_frame_dt)
	var steps: int = int(floorf(fixed._accumulator / fixed.fixed_dt + 1e-9))

	var base_race_time: float = params.race_time
	var base_show_elapsed: float = params.show_car_elapsed
	var local_race_time: float = base_race_time
	var local_show_elapsed: float = base_show_elapsed

	for s_i in range(steps):
		if s_i == steps - 1 and pose_buf != null and not fixed.skip_pose_capture:
			FixedStep.capture_racer_poses_into(racers, pose_buf)
		local_race_time += fixed.fixed_dt
		if params.is_show_mode:
			local_show_elapsed += fixed.fixed_dt
		_step_sub_step(params, state_buffer, fixed.fixed_dt, local_race_time, local_show_elapsed)
		fixed._accumulator = maxf(0.0, fixed._accumulator - fixed.fixed_dt)

	if steps > 0 and pose_buf != null and not fixed.skip_pose_capture:
		FixedStep.snap_discontinuous_poses_into(pose_buf, racers)

	fixed.last_steps_run = steps
	fixed.last_alpha = 1.0 if fixed.skip_pose_capture else fixed.get_alpha()
	return steps


func step_single_sub_step(
	params: SimulationStep.SubStepParams,
	state_buffer: SimulationStep.StateBuffer,
	sub_dt: float,
	race_time: float,
	show_car_elapsed: float = 0.0
) -> void:
	if params == null or params.course == null or params.course.samples.is_empty():
		return
	var n: int = params.racers.size()
	if n == 0:
		return
	if physics.bodies.size() != n or params.course.get_instance_id() != _prev_course_id:
		reset_round(params.racers, params.course, null, 42, params.pack_catch_up)
	_sync_pack_mode(params)
	_step_sub_step(params, state_buffer, sub_dt, race_time, show_car_elapsed)


func _step_sub_step(
	params: SimulationStep.SubStepParams,
	state_buffer: SimulationStep.StateBuffer,
	sub_dt: float,
	race_time: float,
	show_car_elapsed: float
) -> void:
	var racers: Array = params.racers
	var course: SimTypes.TrackCourseData = params.course
	var n: int = racers.size()
	var rule_set: EventRuleSet = params.rule_set
	var rule_ctx: RuleTypes.RuleTickContext = params.rule_ctx
	var finale_ctrl: FinaleController = params.finale_controller
	var finale_ctx: FinaleTypes.FinaleRuntimeContext = params.finale_ctx
	var is_show_mode: bool = params.is_show_mode
	var show_idx: int = params.show_active_index if (params.show_active_index >= 0 and params.show_active_index < n) else 0
	var oob_y: float = course.floor_y - DEFAULT_OOB_OFFSET_M if course.floor_y > -200.0 else config.ocean_y
	physics.config.ocean_y = oob_y
	config.ocean_y = oob_y

	if finale_ctx != null:
		finale_ctx.course = course
		finale_ctx.physics_config = params.physics_config if params.physics_config != null else PhysicsConfig.get_default_config()
		finale_ctx.race_time = race_time
		finale_ctx.scratch = _scratch_rigid
		finale_ctx.dt = sub_dt

	if rule_ctx != null:
		rule_ctx.racers = racers
		rule_ctx.course = course
		rule_ctx.rule_config = params.rule_config
		rule_ctx.dt = sub_dt
		rule_ctx.race_time = race_time
		rule_ctx.show_active_index = show_idx
		rule_ctx.show_car_elapsed = show_car_elapsed

	# 1. Pre-step sync: detect external releases (ShowRuleSet), respawns, and active mask.
	var any_active: bool = false
	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		var b: Wheel3DBody = physics.bodies[i]
		if r == null or b == null:
			continue
		r.just_completed_lap = false
		r.just_splashed = false
		r.just_splashed_ocean = false
		r.just_respawned = false
		r.just_oil_slipped = 0.0
		r.just_boosted = 0.0
		r.just_takedown_impact = 0.0

		var is_waiting_now: bool = r.waiting_to_start
		var was_waiting: bool = _prev_waiting[i] != 0
		var was_respawning: bool = _prev_respawning[i] != 0
		if (was_waiting and not is_waiting_now) or (was_respawning and not r.respawning and not r.in_ocean and not r.eliminated):
			_sync_body_from_racer(b, r, course)

		var allow_show_car: bool = (not is_show_mode) or (i == show_idx)
		var is_active: bool = allow_show_car and _is_racer_on_track_active(r) and r.respawn_phase != 2
		b.external_active = is_active
		b.eliminated = r.eliminated
		b.off_track = r.off_track
		b.ghost_timer = maxf(0.0, r.respawn_ghost_timer)
		b.role_id = Wheel3DRoles.canonicalize_role(r.role_id)
		if r.respawn_ghost_timer > 0.0:
			r.respawn_ghost_timer = maxf(0.0, r.respawn_ghost_timer - sub_dt)
			if r.respawn_ghost_timer <= 0.0 and r.respawn_phase == 3:
				r.respawn_phase = 0
		if r.just_bounced_world > 0.0:
			r.just_bounced_world = maxf(0.0, r.just_bounced_world - sub_dt * 4.0)
		if is_active:
			any_active = true
		_prev_waiting[i] = 1 if is_waiting_now else 0

	# 2. Step unified v2 4-wheel raycast physics & coupled AI driver on active on-track cars.
	if any_active:
		physics.step(racers, course, sub_dt, _driver_cb, race_time)

	# 3. Rule collision callbacks (pursuit takedowns / spinouts / scoring).
	if rule_set != null and rule_ctx != null and any_active:
		for i in range(n):
			var r_a := racers[i] as StartingGrid.GridRacerState
			var b_a: Wheel3DBody = physics.bodies[i]
			if r_a == null or b_a == null or not b_a.external_active:
				continue
			var other_idx: int = b_a.ai_last_hit_other_idx
			if other_idx > i and other_idx < n:
				var r_b := racers[other_idx] as StartingGrid.GridRacerState
				if r_b != null and b_a.ai_last_hit_impact > 0.2:
					rule_set.on_racer_collision(r_a, r_b, b_a.ai_last_hit_impact, rule_ctx)

	# 4. Post-step lifecycle: laps, finale spur, open-end finale handoff, ocean plunge & respawn.
	var geom_closed: bool = course.is_closed_loop and Wheel3DPhysics._is_geometrically_closed(course)
	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		var b: Wheel3DBody = physics.bodies[i]
		if r == null or b == null:
			continue

		if r.post_finale_mode != FinaleTypes.POST_NONE or r.in_water or r.diving_to_ocean:
			if finale_ctrl != null and finale_ctx != null:
				finale_ctx.race_time = show_car_elapsed if (is_show_mode and i == show_idx) else race_time
				finale_ctrl.step_post_finale_racer(r, finale_ctx, sub_dt)
			b.external_active = false
		elif r.respawn_phase == 2:
			_step_respawn_transit(r, b, course, sub_dt)
		elif r.respawning or r.in_ocean:
			WaterPhysics.step_ocean_respawn_physics(r, course, sub_dt, _scratch_sample)
			b.external_active = false
			if not WaterPhysics.should_eliminate_on_oob(r) and r.ocean_timer >= 0.55 and not r.just_respawned:
				r.pos.y = maxf(r.pos.y, course.floor_y + 0.3)
				b.pos = r.pos
				var target_s: float = _resolve_anti_death_loop_s(i, course, r.respawn_target_s, race_time)
				_begin_respawn_transit(r, b, course, target_s)
			elif r.just_respawned:
				b.course_override = null
				r.on_finale_spur = false
				r.spur_s = 0.0
				r.off_track = false
				r.off_track_timer = 0.0
				r.off_track_settle_timer = 0.0
				r.off_track_settled = false
				r.respawn_phase = 3
				r.respawn_ghost_timer = RESPAWN_GHOST_SEC
				_sync_body_from_racer(b, r, course)
				b.ghost_timer = RESPAWN_GHOST_SEC
				b.off_track = false
				b.external_active = _is_racer_on_track_active(r)
		elif b.external_active:
			_step_active_racer_lifecycle(i, r, b, course, geom_closed, rule_set, rule_ctx, finale_ctrl, finale_ctx, race_time, is_show_mode, show_idx, show_car_elapsed, oob_y)

		_prev_respawning[i] = 1 if (r.respawning or r.in_ocean) else 0
		_prev_on_spur[i] = 1 if r.on_finale_spur else 0
		_prev_lap[i] = b.lap if b.external_active else r.lap

		if state_buffer != null:
			SimulationStep._record_racer_events(r, i, state_buffer)

	if rule_set != null and rule_ctx != null:
		rule_set.step_fixed_rules(rule_ctx)


func _step_active_racer_lifecycle(
	idx: int,
	r: StartingGrid.GridRacerState,
	b: Wheel3DBody,
	course: SimTypes.TrackCourseData,
	geom_closed: bool,
	rule_set: EventRuleSet,
	rule_ctx: RuleTypes.RuleTickContext,
	finale_ctrl: FinaleController,
	finale_ctx: FinaleTypes.FinaleRuntimeContext,
	race_time: float,
	is_show_mode: bool,
	show_idx: int,
	show_car_elapsed: float,
	oob_y: float
) -> void:
	var eff_time: float = show_car_elapsed if (is_show_mode and idx == show_idx) else race_time
	if finale_ctx != null:
		finale_ctx.race_time = eff_time

	# Closed-loop lap completion & finale spur transition.
	if geom_closed and not r.on_finale_spur:
		var min_progress: float = course.total_length * MIN_LAP_WRAP_PROGRESS_RATIO
		if b.lap > _prev_lap[idx] and b.total_s >= min_progress:
			r.lap = b.lap
			r.just_completed_lap = true
			if rule_set != null and rule_ctx != null:
				rule_set.on_lap_completed(r, r.lap, rule_ctx)
		elif b.lap > _prev_lap[idx]:
			# Guard against any start-line wrap before completing a real lap.
			b.lap = _prev_lap[idx]
			r.lap = b.lap

		if r.finished and course.finale_spur != null and not course.finale_spur.samples.is_empty():
			var br_s: float = maxf(0.0, course.spur_branch_s)
			if r.s >= br_s or br_s <= 1.0:
				r.on_finale_spur = true
				r.spur_s = clampf(r.s - br_s, 0.0, maxf(0.0, course.finale_spur.total_length - 1.0))
				b.course_override = course.finale_spur
				b.track_s = r.spur_s
				b.track_hint_lo = 0
				_spur_entered_time[idx] = eff_time
		elif r.finished and (course.finale_spur == null or course.finale_spur.samples.is_empty()):
			if finale_ctrl != null and r.post_finale_mode == FinaleTypes.POST_NONE:
				finale_ctrl.on_racer_cross_finale(r, finale_ctx)
				b.external_active = false
				return

	# Open-end or finale-spur finish line crossing.
	var active_course: SimTypes.TrackCourseData = b.course_override if b.course_override != null else course
	var is_endless: bool = course.is_endless()
	if not is_endless and (not geom_closed or r.on_finale_spur):
		var cur_s: float = b.track_s
		if r.on_finale_spur:
			r.spur_s = cur_s
		var trigger_s: float = maxf(4.0, active_course.total_length - FINALE_OPEN_TRIGGER_MARGIN_M)
		if cur_s >= trigger_s and not r.crossed_finale:
			if wrap_open_end:
				physics._wrap_to_track_start(b, r, course)
				b.sync_to_racer(r, course)
				return
			if not r.finished:
				r.finished = true
				r.finish_time = eff_time
			if finale_ctrl != null and finale_ctx != null:
				finale_ctrl.on_racer_cross_finale(r, finale_ctx)
			else:
				WaterSplashFinale.launch_default_splash(r, course, _scratch_rigid)
			b.external_active = false
			return

	# Off-track hard-floor bounce & settle lifecycle (room / backyard) vs ocean splash (over-sea).
	var is_hard_floor: bool = (blueprint != null and blueprint.oob_surface_kind == "hard-floor")
	if is_hard_floor:
		if not r.off_track and b.grounded_wheels == 0 and not active_course.samples.is_empty():
			var lat_excess: bool = absf(b.track_lateral) > (active_course.track_half_width + 2.4)
			TrackGeometry.sample_track_at_s_into(active_course, clampf(b.track_s, 0.0, active_course.total_length), _scratch_sample)
			var below_track: bool = (b.pos.y < _scratch_sample.pos.y - 2.6)
			if not _scratch_sample.is_loop and not _scratch_sample.is_gap and (lat_excess or below_track):
				physics.total_falls += 1
				r.off_track = true
				r.off_track_timer = 0.0
				r.off_track_settle_timer = 0.0
				r.off_track_settled = false
				r.respawn_phase = 1
				b.off_track = true
		if r.off_track:
			r.off_track_timer += (0.016 if finale_ctx == null else finale_ctx.dt)
			if b.vel.length() < 1.5:
				r.off_track_settle_timer += (0.016 if finale_ctx == null else finale_ctx.dt)
			else:
				r.off_track_settle_timer = 0.0
			var should_finish_offtrack: bool = (r.off_track_settle_timer >= 0.45 or r.off_track_timer >= 2.6)
			if should_finish_offtrack:
				r.off_track_settled = true
				r.pos = b.pos
				r.vel = Vector3.ZERO
				if WaterPhysics.should_eliminate_on_oob(r):
					r.eliminated = true
					r.elimination_reason = "oob"
					r.hidden_for_respawn = false # Leave toy wreck visibly resting on floor/patio!
					r.respawn_phase = 0
					b.eliminated = true
					b.external_active = false
					if rule_set != null and rule_ctx != null:
						rule_set.on_racer_out_of_bounds(r, rule_ctx)
				else:
					var safe_target_s: float = _resolve_anti_death_loop_s(idx, active_course, b.last_safe_s, race_time)
					_begin_respawn_transit(r, b, active_course, safe_target_s)
			return

	# Ocean / floor out-of-bounds plunge via WaterPhysics.
	if b.pos.y < oob_y:
		physics.total_falls += 1
		r.pos = b.pos
		r.vel = b.vel
		var waterless: bool = (blueprint != null and blueprint.oob_surface_kind == "hard-floor") or course.floor_y <= -200.0
		var respawn_s: float = _resolve_anti_death_loop_s(idx, active_course, maxf(2.0, b.last_safe_s), race_time)
		if waterless:
			if WaterPhysics.should_eliminate_on_oob(r):
				r.eliminated = true
				r.elimination_reason = "oob"
				r.hidden_for_respawn = false
				b.eliminated = true
				b.external_active = false
			else:
				_begin_respawn_transit(r, b, active_course, respawn_s)
			if rule_set != null and rule_ctx != null:
				rule_set.on_racer_out_of_bounds(r, rule_ctx)
			return
		WaterPhysics.enter_ocean_for_respawn(r, active_course, respawn_s, false, _scratch_sample)
		if rule_set != null and rule_ctx != null:
			rule_set.on_racer_out_of_bounds(r, rule_ctx)
		b.out_of_bounds = r.in_ocean
		b.respawning = r.respawning
		b.eliminated = r.eliminated
		b.external_active = false


func _resolve_anti_death_loop_s(
	idx: int,
	course: SimTypes.TrackCourseData,
	safe_s: float,
	race_time: float
) -> float:
	var cand: float = WaterPhysics.find_safe_respawn_s(course, safe_s, _scratch_sample)
	if (
		idx >= 0
		and idx < _last_respawn_target_s.size()
		and _last_respawn_time[idx] >= 0.0
		and (race_time - _last_respawn_time[idx]) < 8.0
		and absf(cand - _last_respawn_target_s[idx]) < 16.0
	):
		if course.is_closed_loop and course.total_length > 1e-4:
			cand = fposmod(cand + 28.0, course.total_length)
		else:
			cand = minf(maxf(4.0, course.total_length - 12.0), cand + 28.0)
		cand = WaterPhysics.find_safe_respawn_s(course, cand, _scratch_sample)
	if idx >= 0 and idx < _last_respawn_target_s.size():
		_last_respawn_target_s[idx] = cand
		_last_respawn_time[idx] = race_time
	return cand


func _begin_respawn_transit(
	r: StartingGrid.GridRacerState,
	b: Wheel3DBody,
	course: SimTypes.TrackCourseData,
	safe_s: float
) -> void:
	var target_s: float = WaterPhysics.find_safe_respawn_s(course, safe_s, _scratch_sample)
	var smp := TrackGeometry.sample_track_at_s_into(course, target_s, _scratch_sample)
	var safe_lat: float = 0.0
	if not course.hazards.is_empty():
		safe_lat = TrackHazards.find_safe_corridor_ahead(course, target_s, 22.0, 0.0, 0.50).x
	r.respawn_start_pos = b.pos
	r.respawn_target_s = target_s
	r.respawn_target_pos = smp.pos + smp.right * safe_lat + smp.normal * 0.32
	r.respawn_target_fwd = smp.tangent
	r.respawn_target_up = smp.normal
	r.respawn_phase = 2
	r.respawn_transit_t = 0.0
	r.respawn_transit_duration = RESPAWN_TRANSIT_SEC
	r.respawning = true
	r.hidden_for_respawn = false
	r.off_track = false
	r.in_ocean = false
	b.off_track = false
	b.respawning = true
	b.external_active = false


func _step_respawn_transit(
	r: StartingGrid.GridRacerState,
	b: Wheel3DBody,
	course: SimTypes.TrackCourseData,
	dt: float
) -> void:
	var dur: float = maxf(0.25, r.respawn_transit_duration)
	r.respawn_transit_t = minf(1.0, r.respawn_transit_t + dt / dur)
	var u: float = r.respawn_transit_t
	var ease_u: float = u * u * (3.0 - 2.0 * u)
	var arc_h: float = sin(u * PI) * 4.2
	r.pos = r.respawn_start_pos.lerp(r.respawn_target_pos, ease_u) + Vector3(0.0, arc_h, 0.0)
	r.forward = Vec3Math.safe_normalize(r.forward.lerp(r.respawn_target_fwd, minf(1.0, dt * 6.0)), r.respawn_target_fwd)
	r.up = Vec3Math.safe_normalize(r.up.lerp(r.respawn_target_up, minf(1.0, dt * 6.0)), Vector3.UP)
	r.right = Vec3Math.safe_normalize(r.forward.cross(r.up), Vector3.RIGHT)
	r.vel = Vector3.ZERO
	r.speed = 0.0
	b.external_active = false

	if r.respawn_transit_t >= 1.0:
		r.respawn_phase = 3
		r.respawn_ghost_timer = RESPAWN_GHOST_SEC
		r.respawning = false
		r.hidden_for_respawn = false
		r.off_track = false
		r.off_track_timer = 0.0
		r.off_track_settle_timer = 0.0
		r.off_track_settled = false
		r.just_respawned = true
		r.s = r.respawn_target_s
		r.pos = r.respawn_target_pos
		r.forward = r.respawn_target_fwd
		r.up = r.respawn_target_up
		r.right = Vec3Math.safe_normalize(r.forward.cross(r.up), Vector3.RIGHT)
		var merge_speed: float = 18.0
		if course != null and not course.samples.is_empty():
			var smp := TrackGeometry.sample_track_at_s_into(course, r.s, _scratch_sample)
			var c_abs: float = absf(smp.curvature_lateral)
			if c_abs > 0.015:
				merge_speed = minf(merge_speed, sqrt(14.0 / (c_abs * 0.6)))
		r.vel = r.forward * merge_speed
		r.speed = merge_speed
		b.course_override = null
		b.respawning = false
		b.off_track = false
		b.ghost_timer = RESPAWN_GHOST_SEC
		_sync_body_from_racer(b, r, course)
		b.last_safe_s = r.s
		b.external_active = _is_racer_on_track_active(r)
