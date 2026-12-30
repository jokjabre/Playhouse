class_name SimulationStep extends RefCounted
## Zero-allocation fixed physics sub-step coordinator, buffer packer, and round-completion helpers.

const EVENT_STRIDE: int = 10
const STATE_FLOAT_STRIDE: int = 42

const FLAG_AIRBORNE: int = 1 << 0
const FLAG_LOOP_DETACHED: int = 1 << 1
const FLAG_IN_OCEAN: int = 1 << 2
const FLAG_JUST_SPLASHED_OCEAN: int = 1 << 3
const FLAG_HIDDEN_FOR_RESPAWN: int = 1 << 4
const FLAG_WAITING_TO_START: int = 1 << 5
const FLAG_RESPAWNING: int = 1 << 6
const FLAG_JUST_RESPAWNED: int = 1 << 7
const FLAG_DIVING_TO_OCEAN: int = 1 << 8
const FLAG_IN_WATER: int = 1 << 9
const FLAG_JUST_SPLASHED: int = 1 << 10
const FLAG_DRAFTING: int = 1 << 12
const FLAG_RUBBER_BAND_ACTIVE: int = 1 << 13
const FLAG_FINISHED: int = 1 << 15
const FLAG_OUTSIDE_BARRIER: int = 1 << 16

const BASE_TIME_SCALE: float = 0.78
const SPLASHDOWN_ALL_HOLD_SEC: float = 2.4
const SPLASHDOWN_SAFETY_CAP_SEC: float = 11.0
const STALL_ABORT_SEC: float = 5.5


class SubStepParams extends RefCounted:
	var racers: Array = []
	var course: SimTypes.TrackCourseData = null
	var physics_config: SceneTypes.PhysicsConfigData = null
	var manual_drive: SimTypes.ControlInputData = null
	var auto_pilot: bool = true
	var drive_mode: String = "auto"
	var is_demo: bool = false
	var is_show_mode: bool = false
	var show_active_index: int = 0
	var race_time: float = 0.0
	var show_car_elapsed: float = 0.0
	var sub_dt: float = FixedStep.FIXED_STEP_DT
	var ai_tick_divider: int = 2
	var spatial_index: SpatialIndex.TrackSpatialIndex = null
	var state_buffer: StateBuffer = null
	var scratch: RigidBody.PhysicsScratch = null
	var rule_set: EventRuleSet = null
	var rule_ctx: RuleTypes.RuleTickContext = null
	var rule_config: Dictionary = {}
	var pack_catch_up: bool = true
	var finale_controller: FinaleController = null
	var finale_ctx: FinaleTypes.FinaleRuntimeContext = null


class StateBuffer extends RefCounted:
	var floats: PackedFloat32Array = PackedFloat32Array()
	var flags: PackedInt32Array = PackedInt32Array()
	var events: PackedFloat32Array = PackedFloat32Array()

	func ensure_racers(racer_count: int) -> void:
		var needed_floats: int = racer_count * STATE_FLOAT_STRIDE
		var needed_events: int = racer_count * EVENT_STRIDE
		if floats.size() < needed_floats:
			floats.resize(needed_floats)
		if flags.size() < racer_count:
			flags.resize(racer_count)
		if events.size() < needed_events:
			events.resize(needed_events)

	func clear_events(racer_count: int = -1) -> void:
		var limit: int = events.size() if racer_count < 0 else mini(events.size(), racer_count * EVENT_STRIDE)
		for i in range(limit):
			events[i] = 0.0


var spatial_index: SpatialIndex.TrackSpatialIndex = SpatialIndex.create_track_spatial_index(16)
var scratch: RigidBody.PhysicsScratch = RigidBody.PhysicsScratch.new()
var state_buffer: StateBuffer = StateBuffer.new()
var _solo_racers: Array = [null]
var _ai_input: SimTypes.ControlInputData = SimTypes.ControlInputData.new()
var _default_manual: SimTypes.ControlInputData = SimTypes.ControlInputData.new()
var _mod_scratch: RuleTypes.PhysicsModifierData = RuleTypes.PhysicsModifierData.new()
var _mod_scratch_b: RuleTypes.PhysicsModifierData = RuleTypes.PhysicsModifierData.new()
var _rule_ctx: RuleTypes.RuleTickContext = RuleTypes.RuleTickContext.new()

var _ensured_capacity: int = 0
var _ai_tick_counter: int = 0
var _ai_cache_course_id: int = 0
var _ai_cached_steer: PackedFloat32Array = PackedFloat32Array()
var _ai_cached_tuck: PackedByteArray = PackedByteArray()
var _ai_cached_brake: PackedByteArray = PackedByteArray()
var _ai_cached_valid: PackedByteArray = PackedByteArray()
var parallel_physics_enabled: bool = true
var _worker_scratches: Array[RigidBody.PhysicsScratch] = []
var _worker_inputs: Array[SimTypes.ControlInputData] = []
var _worker_mods: Array[RuleTypes.PhysicsModifierData] = []
var _worker_has_mod: PackedByteArray = PackedByteArray()
var _parallel_indices: PackedInt32Array = PackedInt32Array()
var _serial_indices: PackedInt32Array = PackedInt32Array()
var _parallel_count: int = 0
var _serial_count: int = 0
var _wt_grid: Array[StartingGrid.GridRacerState] = []
var _wt_racers: Array = []
var _wt_course: SimTypes.TrackCourseData = null
var _wt_cfg: SceneTypes.PhysicsConfigData = null
var _wt_spatial_idx: SpatialIndex.TrackSpatialIndex = null
var _wt_sub_dt: float = FixedStep.FIXED_STEP_DT
var _wt_race_time: float = 0.0
var _wt_pack_catch_up: bool = true
static var _static_solo_racers: Array = [null]
static var _static_ai_input: SimTypes.ControlInputData = null
static var _static_default_manual: SimTypes.ControlInputData = null
static var _static_mod_scratch: RuleTypes.PhysicsModifierData = null
static var _static_mod_scratch_b: RuleTypes.PhysicsModifierData = null
static var _static_rule_ctx: RuleTypes.RuleTickContext = null


func reset_ai_cache() -> void:
	_ai_tick_counter = 0
	_ai_cache_course_id = 0
	_ai_cached_valid.fill(0)


func ensure_capacity(racer_count: int) -> void:
	if racer_count <= _ensured_capacity:
		return
	if spatial_index.order.size() < racer_count:
		spatial_index = SpatialIndex.create_track_spatial_index(maxi(16, racer_count))
	if scratch.water_indices.size() < racer_count:
		scratch.water_indices.resize(racer_count)
	var prev_cache_sz: int = _ai_cached_valid.size()
	if prev_cache_sz < racer_count:
		_ai_cached_steer.resize(racer_count)
		_ai_cached_tuck.resize(racer_count)
		_ai_cached_brake.resize(racer_count)
		_ai_cached_valid.resize(racer_count)
		for idx in range(prev_cache_sz, racer_count):
			_ai_cached_valid[idx] = 0
	var prev_worker_sz: int = _worker_scratches.size()
	if prev_worker_sz < racer_count:
		_worker_scratches.resize(racer_count)
		_worker_inputs.resize(racer_count)
		_worker_mods.resize(racer_count)
		_worker_has_mod.resize(racer_count)
		_parallel_indices.resize(racer_count)
		_serial_indices.resize(racer_count)
		for idx in range(prev_worker_sz, racer_count):
			_worker_scratches[idx] = RigidBody.PhysicsScratch.new()
			_worker_inputs[idx] = SimTypes.ControlInputData.new()
			_worker_mods[idx] = RuleTypes.PhysicsModifierData.new()
			_worker_has_mod[idx] = 0
	state_buffer.ensure_racers(racer_count)
	_ensured_capacity = maxi(_ensured_capacity, racer_count)


func _should_run_parallel_physics(count: int) -> bool:
	return (
		parallel_physics_enabled
		and count >= 4
		and not OS.has_feature("web")
		and OS.get_processor_count() >= 2
	)


static func _can_step_racer_parallel(
	r: StartingGrid.GridRacerState,
	course: SimTypes.TrackCourseData,
	is_show_solo: bool
) -> bool:
	if (
		is_show_solo
		or r.post_finale_mode != FinaleTypes.POST_NONE
		or r.in_water
		or r.in_ocean
		or r.respawning
		or r.diving_to_ocean
		or r.on_finale_spur
	):
		return false
	if not course.is_closed_loop and r.s >= course.total_length - 18.0:
		return false
	if course.finale_spur != null and r.finished:
		return false
	return true


func _parallel_physics_worker(task_idx: int) -> void:
	var i: int = _parallel_indices[task_idx]
	var r: StartingGrid.GridRacerState = _wt_grid[i]
	if r == null:
		return
	var mod: RuleTypes.PhysicsModifierData = _worker_mods[i] if _worker_has_mod[i] != 0 else null
	TrackPhysics.step_grid_racer_physics(
		r,
		_wt_course,
		_worker_inputs[i],
		_wt_racers,
		_wt_sub_dt,
		_wt_race_time,
		true,
		_wt_cfg,
		_wt_spatial_idx,
		i,
		_worker_scratches[i],
		mod,
		null,
		null,
		_wt_pack_catch_up
	)


static func _record_racer_events(
	r: StartingGrid.GridRacerState,
	racer_idx: int,
	buf: StateBuffer
) -> void:
	var eo: int = racer_idx * EVENT_STRIDE
	if r.just_oil_slipped > buf.events[eo + 0]:
		buf.events[eo + 0] = r.just_oil_slipped
	if r.just_landed_impact > buf.events[eo + 1]:
		buf.events[eo + 1] = r.just_landed_impact
	if r.just_splashed:
		buf.events[eo + 2] = 1.0
	if r.just_splashed_ocean:
		buf.events[eo + 3] = 1.0
	if r.just_respawned:
		buf.events[eo + 4] = 1.0
	if r.wall_scrub > buf.events[eo + 5]:
		buf.events[eo + 5] = r.wall_scrub
	if r.just_boosted > buf.events[eo + 6]:
		buf.events[eo + 6] = r.just_boosted
	if r.drift_intensity > buf.events[eo + 7]:
		buf.events[eo + 7] = r.drift_intensity
	if r.just_takedown_impact > buf.events[eo + 8]:
		buf.events[eo + 8] = r.just_takedown_impact
	if r.just_completed_lap:
		buf.events[eo + 9] = 1.0


func clear_events(racer_count: int = -1) -> void:
	state_buffer.clear_events(racer_count)


## Executes one fixed sub-step using this instance's pre-allocated buffers (zero per-tick allocations).
func step_sub_step(params: SubStepParams) -> SpatialIndex.TrackSpatialIndex:
	var racers: Array = params.racers
	var n: int = racers.size()
	if n > _ensured_capacity:
		ensure_capacity(n)

	if params.course != null and params.course.get_instance_id() != _ai_cache_course_id:
		_ai_tick_counter = 0
		_ai_cache_course_id = params.course.get_instance_id()
		_ai_cached_valid.fill(0)

	params.spatial_index = spatial_index
	params.state_buffer = state_buffer
	params.scratch = scratch

	var active_rule_ctx: RuleTypes.RuleTickContext = params.rule_ctx if params.rule_ctx != null else _rule_ctx
	spatial_index = _step_simulation_core(
		params,
		_solo_racers,
		_ai_input,
		_default_manual,
		_mod_scratch,
		_mod_scratch_b,
		active_rule_ctx,
		self
	)
	_ai_tick_counter += 1
	return spatial_index


## Advances FixedStep accumulator across `sim_dt` using `step_sub_step` with zero heap allocations.
func step_fixed(
	fixed: FixedStep,
	sim_dt: float,
	params: SubStepParams,
	pose_buf: FixedStep.PoseBuffer = null
) -> int:
	if fixed == null or params == null:
		return 0
	var n: int = params.racers.size()
	ensure_capacity(n)
	state_buffer.clear_events(n)

	var max_frame_dt: float = fixed.fixed_dt * float(fixed.max_steps_per_frame)
	var clamped_dt: float = minf(maxf(0.0, sim_dt), max_frame_dt)
	fixed._accumulator = minf(fixed._accumulator + clamped_dt, max_frame_dt)
	var steps: int = int(floorf(fixed._accumulator / fixed.fixed_dt + 1e-9))

	var base_race_time: float = params.race_time
	var base_show_elapsed: float = params.show_car_elapsed
	var local_race_time: float = base_race_time
	var local_show_elapsed: float = base_show_elapsed
	var saved_sub_dt: float = params.sub_dt

	params.sub_dt = fixed.fixed_dt
	for i in range(steps):
		if i == steps - 1 and pose_buf != null and not fixed.skip_pose_capture:
			FixedStep.capture_racer_poses_into(params.racers, pose_buf)
		local_race_time += fixed.fixed_dt
		if params.is_show_mode:
			local_show_elapsed += fixed.fixed_dt
		params.race_time = local_race_time
		params.show_car_elapsed = local_show_elapsed
		step_sub_step(params)
		fixed._accumulator = maxf(0.0, fixed._accumulator - fixed.fixed_dt)

	params.race_time = base_race_time
	params.show_car_elapsed = base_show_elapsed
	params.sub_dt = saved_sub_dt

	if steps > 0 and pose_buf != null and not fixed.skip_pose_capture:
		FixedStep.snap_discontinuous_poses_into(pose_buf, params.racers)

	fixed.last_steps_run = steps
	fixed.last_alpha = 1.0 if fixed.skip_pose_capture else fixed.get_alpha()
	return steps


static func compute_sim_dt(frame_dt: float, sim_speed: float) -> float:
	return maxf(0.0, frame_dt) * BASE_TIME_SCALE * clampf(
		sim_speed,
		SceneCatalogLoader.SIM_SPEED_MIN,
		SceneCatalogLoader.SIM_SPEED_MAX
	)


static func are_all_racers_splashed_or_stalled(racers: Array) -> bool:
	if racers.is_empty():
		return true
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if not (r.in_water or r.in_ocean or r.hidden_for_respawn or r.stall_timer > STALL_ABORT_SEC):
			return false
	return true


static func is_round_splashdown_complete(
	_racers: Array,
	finale_hold_timer: float,
	all_splashed_hold_timer: float
) -> bool:
	return (
		all_splashed_hold_timer >= SPLASHDOWN_ALL_HOLD_SEC
		or finale_hold_timer >= SPLASHDOWN_SAFETY_CAP_SEC
	)


static func clear_step_event_buffer(buf: StateBuffer) -> void:
	if buf != null:
		buf.clear_events()


static func step_simulation_sub_step(params: SubStepParams) -> SpatialIndex.TrackSpatialIndex:
	if _static_ai_input == null:
		_static_ai_input = SimTypes.ControlInputData.new()
	if _static_default_manual == null:
		_static_default_manual = SimTypes.ControlInputData.new()
	if _static_mod_scratch == null:
		_static_mod_scratch = RuleTypes.PhysicsModifierData.new()
	if _static_mod_scratch_b == null:
		_static_mod_scratch_b = RuleTypes.PhysicsModifierData.new()
	if _static_rule_ctx == null:
		_static_rule_ctx = RuleTypes.RuleTickContext.new()
	var active_rule_ctx: RuleTypes.RuleTickContext = params.rule_ctx if params.rule_ctx != null else _static_rule_ctx
	return _step_simulation_core(
		params,
		_static_solo_racers,
		_static_ai_input,
		_static_default_manual,
		_static_mod_scratch,
		_static_mod_scratch_b,
		active_rule_ctx
	)


static func _apply_pre_exit_staging_steer(
	r: StartingGrid.GridRacerState,
	racer_idx: int,
	course: SimTypes.TrackCourseData,
	rule_ctx: RuleTypes.RuleTickContext,
	input: SimTypes.ControlInputData
) -> void:
	if (
		r == null
		or input == null
		or course == null
		or not course.is_closed_loop
		or course.finale_spur == null
		or course.finale_spur.samples.is_empty()
		or absf(course.spur_exit_side) < 0.5
		or r.on_finale_spur
		or r.airborne
		or r.in_ocean
		or r.respawning
		or r.in_water
	):
		return
	var target_laps: int = rule_ctx.target_laps if rule_ctx != null else 0
	var on_final_lap: bool = target_laps > 0 and r.lap >= target_laps - 1
	if not r.finished and not on_final_lap:
		return
	var br_s: float = maxf(0.0, course.spur_branch_s)
	var remaining: float = 0.0
	if r.finished:
		if r.s > br_s + 2.0:
			return
		remaining = maxf(0.0, br_s - r.s)
	else:
		remaining = maxf(0.0, course.total_length - r.s) + br_s
	const STAGE_WINDOW_M: float = 65.0
	if remaining > STAGE_WINDOW_M:
		return
	var hw: float = maxf(1.5, course.track_half_width)
	var exit_side: float = 1.0 if course.spur_exit_side > 0.0 else -1.0
	var slot_frac: float = (float(racer_idx % 3) - 1.0) * 0.24
	var target_lat: float = clampf(
		exit_side * hw * 0.45 + slot_frac * hw * 0.45,
		-hw + 0.65,
		hw - 0.65
	)
	var stage_w: float = clampf(1.0 - remaining / STAGE_WINDOW_M, 0.18, 1.0)
	var stage_steer: float = clampf((target_lat - r.lateral) * (0.45 + 0.35 * stage_w), -0.68, 0.68)
	if absf(input.steer) < 0.15:
		input.steer = stage_steer
	else:
		input.steer = lerpf(input.steer, stage_steer, 0.45 * stage_w)


static func _step_simulation_core(
	params: SubStepParams,
	solo_racers: Array,
	ai_input_scratch: SimTypes.ControlInputData,
	default_manual: SimTypes.ControlInputData,
	mod_scratch: RuleTypes.PhysicsModifierData,
	mod_scratch_b: RuleTypes.PhysicsModifierData,
	rule_ctx: RuleTypes.RuleTickContext,
	ai_cache: SimulationStep = null
) -> SpatialIndex.TrackSpatialIndex:
	var racers: Array = params.racers
	var course: SimTypes.TrackCourseData = params.course
	if course == null or course.samples.is_empty():
		return params.spatial_index
	var cfg: SceneTypes.PhysicsConfigData = (
		params.physics_config if params.physics_config != null else PhysicsConfig.get_default_config()
	)
	var manual_drive: SimTypes.ControlInputData = (
		params.manual_drive if params.manual_drive != null else default_manual
	)
	var sc: RigidBody.PhysicsScratch = params.scratch if params.scratch != null else RigidBody.get_default_scratch()
	var buf: StateBuffer = params.state_buffer
	var has_events: bool = buf != null
	var rule_set: EventRuleSet = params.rule_set

	var n: int = racers.size()
	if has_events:
		buf.ensure_racers(n)

	var grid: Array[StartingGrid.GridRacerState] = sc.sync_grid_racers(racers)
	sc.grid_ready = true
	sc.sync_physics_config_cache(cfg)
	var loop_len: float = course.total_length if course.is_closed_loop else 0.0
	var spatial_idx: SpatialIndex.TrackSpatialIndex = params.spatial_index
	if n > 1:
		spatial_idx = SpatialIndex.build_track_spatial_index(racers, spatial_idx, grid, loop_len)
	var active_show_car: StartingGrid.GridRacerState = null
	if params.is_show_mode and not racers.is_empty():
		var show_idx: int = params.show_active_index if (params.show_active_index >= 0 and params.show_active_index < n) else 0
		active_show_car = grid[show_idx]

	var finale_ctrl: FinaleController = params.finale_controller
	var finale_ctx: FinaleTypes.FinaleRuntimeContext = params.finale_ctx
	if finale_ctx != null:
		finale_ctx.course = course
		finale_ctx.physics_config = cfg
		finale_ctx.race_time = params.race_time
		finale_ctx.scratch = sc

	var eff_pack_catch_up: bool = params.pack_catch_up
	if params.rule_config != null and params.rule_config.has("packCatchUp") and params.rule_config["packCatchUp"] is bool:
		eff_pack_catch_up = bool(params.rule_config["packCatchUp"])
	if rule_ctx != null:
		rule_ctx.pack_catch_up = eff_pack_catch_up

	if rule_set != null and rule_ctx != null:
		rule_ctx.racers = racers
		rule_ctx.grid_racers = grid
		rule_ctx.course = course
		rule_ctx.spatial_index = spatial_idx
		rule_ctx.rule_config = params.rule_config
		rule_ctx.dt = params.sub_dt
		rule_ctx.race_time = params.race_time
		rule_ctx.show_active_index = params.show_active_index
		rule_ctx.show_car_elapsed = params.show_car_elapsed
		rule_ctx.active_show_car = active_show_car

	var active_count: int = 0
	var any_respawned: bool = false
	var use_parallel: bool = ai_cache != null and ai_cache._should_run_parallel_physics(n)
	if use_parallel:
		ai_cache._parallel_count = 0
		ai_cache._serial_count = 0
		for i in range(n):
			var r: StartingGrid.GridRacerState = grid[i]
			if r == null or r.waiting_to_start:
				continue
			active_count += 1
			var is_show_solo: bool = params.is_show_mode and r == active_show_car
			var is_manually_driven: bool = (
				not params.auto_pilot
				and not params.is_demo
				and (is_show_solo if params.is_show_mode else r.is_player)
			)
			var w_in: SimTypes.ControlInputData = ai_cache._worker_inputs[i]
			if is_manually_driven:
				w_in.steer = manual_drive.steer
				w_in.throttle = manual_drive.throttle
				w_in.air_pitch = manual_drive.air_pitch
				w_in.tuck = manual_drive.tuck
				w_in.brake = manual_drive.brake
				if params.drive_mode == "simple" or params.drive_mode == "expert":
					w_in.drive_mode = params.drive_mode
				elif manual_drive.drive_mode == "auto":
					w_in.drive_mode = "simple"
				else:
					w_in.drive_mode = manual_drive.drive_mode
			else:
				var divider: int = maxi(1, params.ai_tick_divider)
				var refresh_ai: bool = (divider <= 1) or (((ai_cache._ai_tick_counter + i) % divider) == 0)
				if refresh_ai or ai_cache._ai_cached_valid[i] == 0 or r.just_respawned:
					Driver.compute_auto_pilot_input_into(
						r, course, racers, params.sub_dt, spatial_idx, w_in, params.race_time
					)
					_apply_pre_exit_staging_steer(r, i, course, rule_ctx, w_in)
					ai_cache._ai_cached_steer[i] = w_in.steer
					ai_cache._ai_cached_tuck[i] = 1 if w_in.tuck else 0
					ai_cache._ai_cached_brake[i] = 1 if w_in.brake else 0
					ai_cache._ai_cached_valid[i] = 1
				else:
					w_in.steer = ai_cache._ai_cached_steer[i]
					w_in.tuck = ai_cache._ai_cached_tuck[i] != 0
					w_in.brake = ai_cache._ai_cached_brake[i] != 0
					w_in.throttle = 0.0
					w_in.air_pitch = 0.0
					w_in.drive_mode = "auto"

			if rule_set != null:
				var w_mod: RuleTypes.PhysicsModifierData = ai_cache._worker_mods[i]
				w_mod.reset()
				rule_set.resolve_racer_modifiers(r, rule_ctx, w_mod)
				ai_cache._worker_has_mod[i] = 1
			else:
				ai_cache._worker_has_mod[i] = 0

			if _can_step_racer_parallel(r, course, is_show_solo):
				var wsc: RigidBody.PhysicsScratch = ai_cache._worker_scratches[i]
				wsc.sync_physics_config_cache(cfg)
				wsc.ensure_racers(n)
				wsc.grid_racers = grid
				wsc.grid_ready = true
				ai_cache._parallel_indices[ai_cache._parallel_count] = i
				ai_cache._parallel_count += 1
			else:
				ai_cache._serial_indices[ai_cache._serial_count] = i
				ai_cache._serial_count += 1

		ai_cache._wt_grid = grid
		ai_cache._wt_racers = racers
		ai_cache._wt_course = course
		ai_cache._wt_cfg = cfg
		ai_cache._wt_spatial_idx = spatial_idx
		ai_cache._wt_sub_dt = params.sub_dt
		ai_cache._wt_race_time = params.race_time
		ai_cache._wt_pack_catch_up = eff_pack_catch_up
		if ai_cache._parallel_count >= 4:
			var group_id: int = WorkerThreadPool.add_group_task(
				Callable(ai_cache, &"_parallel_physics_worker"),
				ai_cache._parallel_count,
				-1,
				true
			)
			WorkerThreadPool.wait_for_group_task_completion(group_id)
		else:
			for p_idx in range(ai_cache._parallel_count):
				ai_cache._parallel_physics_worker(p_idx)

		for s_idx in range(ai_cache._serial_count):
			var i: int = ai_cache._serial_indices[s_idx]
			var r: StartingGrid.GridRacerState = grid[i]
			var is_show_solo: bool = params.is_show_mode and r == active_show_car
			var active_mod: RuleTypes.PhysicsModifierData = (
				ai_cache._worker_mods[i] if ai_cache._worker_has_mod[i] != 0 else null
			)
			if is_show_solo:
				solo_racers[0] = r
				if finale_ctx != null:
					finale_ctx.race_time = params.show_car_elapsed
				TrackPhysics.step_grid_racer_physics(
					r,
					course,
					ai_cache._worker_inputs[i],
					solo_racers,
					params.sub_dt,
					params.show_car_elapsed,
					true,
					cfg,
					null,
					-1,
					sc,
					active_mod,
					finale_ctrl,
					finale_ctx,
					eff_pack_catch_up
				)
			else:
				if finale_ctx != null:
					finale_ctx.race_time = params.race_time
				TrackPhysics.step_grid_racer_physics(
					r,
					course,
					ai_cache._worker_inputs[i],
					racers,
					params.sub_dt,
					params.race_time,
					true,
					cfg,
					spatial_idx,
					i,
					sc,
					active_mod,
					finale_ctrl,
					finale_ctx,
					eff_pack_catch_up
				)

		for i in range(n):
			var r: StartingGrid.GridRacerState = grid[i]
			if r == null or r.waiting_to_start:
				continue
			if rule_set != null:
				if r.just_completed_lap:
					rule_set.on_lap_completed(r, r.lap, rule_ctx)
					if r.finished and r.on_finale_spur and (course.finale_spur == null or course.finale_spur.samples.is_empty()):
						if finale_ctrl != null and r.post_finale_mode == FinaleTypes.POST_NONE:
							finale_ctrl.on_racer_cross_finale(r, finale_ctx)
				if r.just_splashed_ocean:
					rule_set.on_racer_out_of_bounds(r, rule_ctx)
			if r.just_respawned:
				any_respawned = true
			if has_events:
				_record_racer_events(r, i, buf)
	elif ai_cache != null:
		for i in range(n):
			var r: StartingGrid.GridRacerState = grid[i]
			if r == null or r.waiting_to_start:
				continue
			active_count += 1
			var is_show_solo: bool = params.is_show_mode and r == active_show_car
			var is_manually_driven: bool = (
				not params.auto_pilot
				and not params.is_demo
				and (is_show_solo if params.is_show_mode else r.is_player)
			)
			var w_in: SimTypes.ControlInputData = ai_cache._worker_inputs[i]
			if is_manually_driven:
				w_in.steer = manual_drive.steer
				w_in.throttle = manual_drive.throttle
				w_in.air_pitch = manual_drive.air_pitch
				w_in.tuck = manual_drive.tuck
				w_in.brake = manual_drive.brake
				if params.drive_mode == "simple" or params.drive_mode == "expert":
					w_in.drive_mode = params.drive_mode
				elif manual_drive.drive_mode == "auto":
					w_in.drive_mode = "simple"
				else:
					w_in.drive_mode = manual_drive.drive_mode
			else:
				var divider: int = maxi(1, params.ai_tick_divider)
				var refresh_ai: bool = (divider <= 1) or (((ai_cache._ai_tick_counter + i) % divider) == 0)
				if refresh_ai or ai_cache._ai_cached_valid[i] == 0 or r.just_respawned:
					Driver.compute_auto_pilot_input_into(
						r, course, racers, params.sub_dt, spatial_idx, w_in, params.race_time
					)
					_apply_pre_exit_staging_steer(r, i, course, rule_ctx, w_in)
					ai_cache._ai_cached_steer[i] = w_in.steer
					ai_cache._ai_cached_tuck[i] = 1 if w_in.tuck else 0
					ai_cache._ai_cached_brake[i] = 1 if w_in.brake else 0
					ai_cache._ai_cached_valid[i] = 1
				else:
					w_in.steer = ai_cache._ai_cached_steer[i]
					w_in.tuck = ai_cache._ai_cached_tuck[i] != 0
					w_in.brake = ai_cache._ai_cached_brake[i] != 0
					w_in.throttle = 0.0
					w_in.air_pitch = 0.0
					w_in.drive_mode = "auto"

		for i in range(n):
			var r: StartingGrid.GridRacerState = grid[i]
			if r == null or r.waiting_to_start:
				continue
			var is_show_solo: bool = params.is_show_mode and r == active_show_car
			var active_mod: RuleTypes.PhysicsModifierData = null
			if rule_set != null and mod_scratch != null:
				mod_scratch.reset()
				rule_set.resolve_racer_modifiers(r, rule_ctx, mod_scratch)
				active_mod = mod_scratch
			if is_show_solo:
				solo_racers[0] = r
				if finale_ctx != null:
					finale_ctx.race_time = params.show_car_elapsed
				TrackPhysics.step_grid_racer_physics(
					r,
					course,
					ai_cache._worker_inputs[i],
					solo_racers,
					params.sub_dt,
					params.show_car_elapsed,
					true,
					cfg,
					null,
					-1,
					sc,
					active_mod,
					finale_ctrl,
					finale_ctx,
					eff_pack_catch_up
				)
			else:
				if finale_ctx != null:
					finale_ctx.race_time = params.race_time
				TrackPhysics.step_grid_racer_physics(
					r,
					course,
					ai_cache._worker_inputs[i],
					racers,
					params.sub_dt,
					params.race_time,
					true,
					cfg,
					spatial_idx,
					i,
					sc,
					active_mod,
					finale_ctrl,
					finale_ctx,
					eff_pack_catch_up
				)
			if rule_set != null:
				if r.just_completed_lap:
					rule_set.on_lap_completed(r, r.lap, rule_ctx)
					if r.finished and r.on_finale_spur and (course.finale_spur == null or course.finale_spur.samples.is_empty()):
						if finale_ctrl != null and r.post_finale_mode == FinaleTypes.POST_NONE:
							finale_ctrl.on_racer_cross_finale(r, finale_ctx)
				if r.just_splashed_ocean:
					rule_set.on_racer_out_of_bounds(r, rule_ctx)
			if r.just_respawned:
				any_respawned = true
			if has_events:
				_record_racer_events(r, i, buf)
	else:
		for i in range(n):
			var r: StartingGrid.GridRacerState = grid[i]
			if r == null or r.waiting_to_start:
				continue
			active_count += 1

			var is_show_solo: bool = params.is_show_mode and r == active_show_car
			var is_manually_driven: bool = (
				not params.auto_pilot
				and not params.is_demo
				and (is_show_solo if params.is_show_mode else r.is_player)
			)
			var input: SimTypes.ControlInputData
			if is_manually_driven:
				if params.drive_mode == "simple" or params.drive_mode == "expert":
					manual_drive.drive_mode = params.drive_mode
				elif manual_drive.drive_mode == "auto":
					manual_drive.drive_mode = "simple"
				input = manual_drive
			else:
				if ai_cache != null:
					var divider: int = maxi(1, params.ai_tick_divider)
					var refresh_ai: bool = (divider <= 1) or (((ai_cache._ai_tick_counter + i) % divider) == 0)
					if refresh_ai or ai_cache._ai_cached_valid[i] == 0 or r.just_respawned:
						input = Driver.compute_auto_pilot_input_into(
							r, course, racers, params.sub_dt, spatial_idx, ai_input_scratch, params.race_time
						)
						_apply_pre_exit_staging_steer(r, i, course, rule_ctx, input)
						ai_cache._ai_cached_steer[i] = input.steer
						ai_cache._ai_cached_tuck[i] = 1 if input.tuck else 0
						ai_cache._ai_cached_brake[i] = 1 if input.brake else 0
						ai_cache._ai_cached_valid[i] = 1
					else:
						ai_input_scratch.steer = ai_cache._ai_cached_steer[i]
						ai_input_scratch.tuck = ai_cache._ai_cached_tuck[i] != 0
						ai_input_scratch.brake = ai_cache._ai_cached_brake[i] != 0
						ai_input_scratch.throttle = 0.0
						ai_input_scratch.air_pitch = 0.0
						ai_input_scratch.drive_mode = "auto"
						input = ai_input_scratch
				else:
					input = Driver.compute_auto_pilot_input_into(
						r, course, racers, params.sub_dt, spatial_idx, ai_input_scratch, params.race_time
					)
					_apply_pre_exit_staging_steer(r, i, course, rule_ctx, input)

			var active_mod: RuleTypes.PhysicsModifierData = null
			if rule_set != null and mod_scratch != null:
				mod_scratch.reset()
				rule_set.resolve_racer_modifiers(r, rule_ctx, mod_scratch)
				active_mod = mod_scratch

			if is_show_solo:
				solo_racers[0] = r
				if finale_ctx != null:
					finale_ctx.race_time = params.show_car_elapsed
				TrackPhysics.step_grid_racer_physics(
					r,
					course,
					input,
					solo_racers,
					params.sub_dt,
					params.show_car_elapsed,
					true,
					cfg,
					null,
					-1,
					sc,
					active_mod,
					finale_ctrl,
					finale_ctx,
					eff_pack_catch_up
				)
			else:
				if finale_ctx != null:
					finale_ctx.race_time = params.race_time
				TrackPhysics.step_grid_racer_physics(
					r,
					course,
					input,
					racers,
					params.sub_dt,
					params.race_time,
					true,
					cfg,
					spatial_idx,
					i,
					sc,
					active_mod,
					finale_ctrl,
					finale_ctx,
					eff_pack_catch_up
				)

			if rule_set != null:
				if r.just_completed_lap:
					rule_set.on_lap_completed(r, r.lap, rule_ctx)
					if r.finished and r.on_finale_spur and (course.finale_spur == null or course.finale_spur.samples.is_empty()):
						if finale_ctrl != null and r.post_finale_mode == FinaleTypes.POST_NONE:
							finale_ctrl.on_racer_cross_finale(r, finale_ctx)
				if r.just_splashed_ocean:
					rule_set.on_racer_out_of_bounds(r, rule_ctx)

			if r.just_respawned:
				any_respawned = true

			if has_events:
				_record_racer_events(r, i, buf)

	if rule_set != null and rule_ctx != null:
		rule_set.step_fixed_rules(rule_ctx)

	if active_count >= 2:
		var post_index: SpatialIndex.TrackSpatialIndex = (
			SpatialIndex.build_track_spatial_index(racers, spatial_idx, grid, loop_len)
			if any_respawned
			else spatial_idx
		)
		if rule_ctx != null:
			rule_ctx.spatial_index = post_index
		Collisions.resolve_pack_collisions(
			racers, cfg, post_index, sc, rule_set, rule_ctx, mod_scratch, mod_scratch_b, course
		)
		if has_events and rule_set != null:
			for i in range(n):
				var r: StartingGrid.GridRacerState = grid[i]
				if r != null and r.just_takedown_impact > 0.0:
					var eo: int = i * EVENT_STRIDE
					if r.just_takedown_impact > buf.events[eo + 8]:
						buf.events[eo + 8] = r.just_takedown_impact
		sc.grid_ready = false
		return post_index

	sc.grid_ready = false
	return spatial_idx


static func pack_racers_to_buffer_into(racers: Array, buf: StateBuffer) -> StateBuffer:
	var out: StateBuffer = buf if buf != null else StateBuffer.new()
	var n: int = racers.size()
	out.ensure_racers(n)

	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var o: int = i * STATE_FLOAT_STRIDE
		out.floats[o] = r.s
		out.floats[o + 1] = r.lateral
		out.floats[o + 2] = r.lateral_vel
		out.floats[o + 3] = r.speed
		out.floats[o + 4] = r.air_time
		out.floats[o + 5] = r.ocean_timer
		out.floats[o + 6] = r.spawn_pop_timer
		out.floats[o + 7] = r.respawn_progress
		out.floats[o + 8] = r.respawn_start_pos.x
		out.floats[o + 9] = r.respawn_start_pos.y
		out.floats[o + 10] = r.respawn_start_pos.z
		out.floats[o + 11] = r.respawn_target_s
		out.floats[o + 12] = r.water_age
		out.floats[o + 13] = r.pos.x
		out.floats[o + 14] = r.pos.y
		out.floats[o + 15] = r.pos.z
		out.floats[o + 16] = r.vel.x
		out.floats[o + 17] = r.vel.y
		out.floats[o + 18] = r.vel.z
		out.floats[o + 19] = r.forward.x
		out.floats[o + 20] = r.forward.y
		out.floats[o + 21] = r.forward.z
		out.floats[o + 22] = r.up.x
		out.floats[o + 23] = r.up.y
		out.floats[o + 24] = r.up.z
		out.floats[o + 25] = r.right.x
		out.floats[o + 26] = r.right.y
		out.floats[o + 27] = r.right.z
		out.floats[o + 28] = r.pitch_offset
		out.floats[o + 29] = r.roll_offset
		out.floats[o + 30] = r.yaw_offset
		out.floats[o + 31] = r.pitch_vel
		out.floats[o + 32] = r.roll_vel
		out.floats[o + 33] = r.yaw_vel
		out.floats[o + 34] = r.normal_offset
		out.floats[o + 35] = r.normal_vel
		out.floats[o + 36] = float(r.bounce_count)
		out.floats[o + 37] = r.wheel_spin
		out.floats[o + 38] = r.g_force
		out.floats[o + 39] = r.peak_g_force
		out.floats[o + 40] = r.top_speed
		out.floats[o + 41] = r.finish_time

		var mask: int = 0
		if r.airborne: mask |= FLAG_AIRBORNE
		if r.loop_detached: mask |= FLAG_LOOP_DETACHED
		if r.in_ocean: mask |= FLAG_IN_OCEAN
		if r.just_splashed_ocean: mask |= FLAG_JUST_SPLASHED_OCEAN
		if r.hidden_for_respawn: mask |= FLAG_HIDDEN_FOR_RESPAWN
		if r.waiting_to_start: mask |= FLAG_WAITING_TO_START
		if r.respawning: mask |= FLAG_RESPAWNING
		if r.just_respawned: mask |= FLAG_JUST_RESPAWNED
		if r.diving_to_ocean: mask |= FLAG_DIVING_TO_OCEAN
		if r.in_water: mask |= FLAG_IN_WATER
		if r.just_splashed: mask |= FLAG_JUST_SPLASHED
		if r.drafting: mask |= FLAG_DRAFTING
		if r.rubber_band_active: mask |= FLAG_RUBBER_BAND_ACTIVE
		if r.finished: mask |= FLAG_FINISHED
		if r.outside_barrier: mask |= FLAG_OUTSIDE_BARRIER
		out.flags[i] = mask

	return out


static func unpack_racers_from_buffer(
	racers: Array,
	buf: StateBuffer,
	apply_events: bool = false
) -> void:
	if buf == null:
		return
	var n: int = mini(racers.size(), buf.flags.size())
	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var o: int = i * STATE_FLOAT_STRIDE
		r.s = buf.floats[o]
		r.lateral = buf.floats[o + 1]
		r.lateral_vel = buf.floats[o + 2]
		r.speed = buf.floats[o + 3]
		r.air_time = buf.floats[o + 4]
		r.ocean_timer = buf.floats[o + 5]
		r.spawn_pop_timer = buf.floats[o + 6]
		r.respawn_progress = buf.floats[o + 7]
		r.respawn_start_pos = Vector3(buf.floats[o + 8], buf.floats[o + 9], buf.floats[o + 10])
		r.respawn_target_s = buf.floats[o + 11]
		r.water_age = buf.floats[o + 12]
		r.pos = Vector3(buf.floats[o + 13], buf.floats[o + 14], buf.floats[o + 15])
		r.vel = Vector3(buf.floats[o + 16], buf.floats[o + 17], buf.floats[o + 18])
		r.forward = Vector3(buf.floats[o + 19], buf.floats[o + 20], buf.floats[o + 21])
		r.up = Vector3(buf.floats[o + 22], buf.floats[o + 23], buf.floats[o + 24])
		r.right = Vector3(buf.floats[o + 25], buf.floats[o + 26], buf.floats[o + 27])
		r.pitch_offset = buf.floats[o + 28]
		r.roll_offset = buf.floats[o + 29]
		r.yaw_offset = buf.floats[o + 30]
		r.pitch_vel = buf.floats[o + 31]
		r.roll_vel = buf.floats[o + 32]
		r.yaw_vel = buf.floats[o + 33]
		r.normal_offset = buf.floats[o + 34]
		r.normal_vel = buf.floats[o + 35]
		r.bounce_count = int(buf.floats[o + 36])
		r.wheel_spin = buf.floats[o + 37]
		r.g_force = buf.floats[o + 38]
		r.peak_g_force = buf.floats[o + 39]
		r.top_speed = buf.floats[o + 40]
		r.finish_time = buf.floats[o + 41]

		var mask: int = buf.flags[i]
		r.airborne = (mask & FLAG_AIRBORNE) != 0
		r.loop_detached = (mask & FLAG_LOOP_DETACHED) != 0
		r.in_ocean = (mask & FLAG_IN_OCEAN) != 0
		r.just_splashed_ocean = (mask & FLAG_JUST_SPLASHED_OCEAN) != 0
		r.hidden_for_respawn = (mask & FLAG_HIDDEN_FOR_RESPAWN) != 0
		r.waiting_to_start = (mask & FLAG_WAITING_TO_START) != 0
		r.respawning = (mask & FLAG_RESPAWNING) != 0
		r.just_respawned = (mask & FLAG_JUST_RESPAWNED) != 0
		r.diving_to_ocean = (mask & FLAG_DIVING_TO_OCEAN) != 0
		r.in_water = (mask & FLAG_IN_WATER) != 0
		r.just_splashed = (mask & FLAG_JUST_SPLASHED) != 0
		r.drafting = (mask & FLAG_DRAFTING) != 0
		r.rubber_band_active = (mask & FLAG_RUBBER_BAND_ACTIVE) != 0
		r.finished = (mask & FLAG_FINISHED) != 0
		r.outside_barrier = (mask & FLAG_OUTSIDE_BARRIER) != 0

		if apply_events and buf.events.size() >= (i + 1) * EVENT_STRIDE:
			var eo: int = i * EVENT_STRIDE
			r.wall_scrub = buf.events[eo + 5]
