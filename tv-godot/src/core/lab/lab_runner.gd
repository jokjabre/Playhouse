class_name LabRunner extends RefCounted
## Pure RefCounted Scenario Lab executor shared by BOTH headless CLI sweeps and live 3D visual mode.
## Drives the real SimulationStep + FixedStep + EventRuleSet pipeline so headless and visual runs
## stay bit-for-bit aligned.

var active: bool = false
var scenario: LabScenario = null
var params: Dictionary = {}
var seed_val: int = 42
var time_scale: float = 1.0
var is_paused: bool = false

var course: SimTypes.TrackCourseData = null
var racers: Array = []
var scene: SceneTypes.SceneData = null
var rule_set: EventRuleSet = null
var rule_config: Dictionary = {}
var physics_config: SceneTypes.PhysicsConfigData = null
var pack_catch_up: bool = true
var telemetry: RefCounted = null
var log_buffer: LabLogBuffer = LabLogBuffer.new()
var race_time: float = 0.0

var fixed_step: FixedStep = FixedStep.new()
var sim_step: SimulationStep = SimulationStep.new()
var sim_v2: Wheel3DSimRunner = Wheel3DSimRunner.new()
var _sub_params: SimulationStep.SubStepParams = SimulationStep.SubStepParams.new()
var _rule_ctx: RuleTypes.RuleTickContext = RuleTypes.RuleTickContext.new()

var _saved_flags: Dictionary = {}
var _has_saved_flags: bool = false


func start_scenario(
	scenario_id: String = LabRegistry.DEFAULT_SCENARIO_ID,
	param_overrides: Dictionary = {},
	p_seed: int = 42
) -> bool:
	var next_scenario := LabRegistry.create(scenario_id)
	if next_scenario == null:
		return false
	if not _has_saved_flags:
		_snapshot_ai_flags()

	scenario = next_scenario
	seed_val = p_seed
	params = scenario.get_default_params()
	for k in param_overrides.keys():
		params[String(k)] = param_overrides[k]
	active = true
	LabTuning.active = true
	rebuild_world()
	return true


func stop() -> void:
	active = false
	LabTuning.deactivate()
	_restore_ai_flags()
	scenario = null
	course = null
	racers = []
	telemetry = null
	race_time = 0.0


func rebuild_world() -> void:
	if scenario == null:
		return
	LabTuning.active = true
	LabTuning.reset_telemetry()
	race_time = 0.0
	fixed_step.reset()
	_rule_ctx = RuleTypes.RuleTickContext.new()

	var world := scenario.build_world(params, seed_val)
	course = world.get("course", null) as SimTypes.TrackCourseData
	racers = world.get("racers", [])
	scene = world.get("scene", null) as SceneTypes.SceneData
	rule_set = world.get("rule_set", null) as EventRuleSet
	rule_config = world.get("rule_config", {})
	physics_config = world.get("physics_config", PhysicsConfig.get_default_config()) as SceneTypes.PhysicsConfigData
	pack_catch_up = bool(world.get("pack_catch_up", true))

	scenario.apply_live_params(params)
	if not scenario.has_custom_physics():
		var bp_reg := LocationBlueprintRegistry.new()
		sim_v2.blueprint = bp_reg.get_blueprint(course.location_id if course != null else "over-sea")
		sim_v2.reset_round(racers, course, scene, seed_val, pack_catch_up)
	log_buffer.reset(scenario.get_id(), seed_val, params)
	telemetry = scenario.create_telemetry()
	if telemetry != null and course != null:
		scenario.record_telemetry(telemetry, racers, course, 0.0, 0.0)
	if course != null:
		log_buffer.record_step(racers, 0.0, 0.0)


func set_param(key: String, value: Variant) -> bool:
	if scenario == null:
		return false
	params[key] = value
	if key == "time_scale":
		time_scale = clampf(float(value), 0.1, 2.5)
		return false
	if scenario.is_rebuild_knob(key):
		rebuild_world()
		return true
	scenario.apply_live_params(params)
	log_buffer.record_event(race_time, "param", {"key": key, "value": value})
	return false


func reroll_seed() -> void:
	var rng := DeterministicRng.new(seed_val * 1664525 + 1013904223 + int(race_time * 1000.0))
	seed_val = rng.next_int(1, 999999)
	rebuild_world()


func step_frame(frame_dt: float) -> int:
	if not active or scenario == null or course == null or is_paused:
		return 0
	var scaled_dt: float = maxf(0.0, frame_dt) * clampf(time_scale, 0.1, 2.5)
	if scenario.has_custom_physics():
		var steps: int = fixed_step.advance(
			scaled_dt,
			Callable(self, &"_step_custom_sub_step"),
			Callable(self, &"_capture_custom_prev_pose")
		)
		if steps > 0 and not fixed_step.skip_pose_capture:
			FixedStep.snap_discontinuous_poses_into(fixed_step.prev_poses_buf, racers)
		_record_steps(steps, fixed_step.fixed_dt)
		return steps
	_sync_sub_params()
	var steps: int = sim_v2.step_fixed(fixed_step, scaled_dt, _sub_params, sim_step.state_buffer, fixed_step.prev_poses_buf)
	_record_steps(steps, fixed_step.fixed_dt)
	return steps


func _capture_custom_prev_pose() -> void:
	if not fixed_step.skip_pose_capture:
		FixedStep.capture_racer_poses_into(racers, fixed_step.prev_poses_buf)


func _step_custom_sub_step(sub_dt: float, step_idx: int, _total_steps: int) -> void:
	if scenario != null and course != null:
		scenario.step_custom_physics(racers, course, race_time + float(step_idx) * sub_dt, sub_dt, params)


func step_fixed_ticks(count: int = 1) -> int:
	if not active or scenario == null or course == null or count <= 0:
		return 0
	var dt: float = fixed_step.fixed_dt
	var ran: int = 0
	var use_custom: bool = scenario.has_custom_physics()
	for _i in range(count):
		if use_custom:
			scenario.step_custom_physics(racers, course, race_time, dt, params)
		else:
			_sync_sub_params()
			_sub_params.sub_dt = dt
			_sub_params.race_time = race_time
			sim_v2.step_fixed(fixed_step, dt, _sub_params, sim_step.state_buffer, null)
		race_time += dt
		ran += 1
		scenario.on_tick(racers, course, race_time, dt, params)
		if telemetry != null:
			scenario.record_telemetry(telemetry, racers, course, race_time, dt)
		log_buffer.record_step(racers, race_time, dt)
	return ran


func run_headless(duration_sec: float, tick_dt: float = FixedStep.FIXED_STEP_DT) -> Dictionary:
	if not active or scenario == null or course == null:
		return {}
	var ticks: int = maxi(1, int(round(duration_sec / maxf(0.001, tick_dt))))
	fixed_step.set_physics_hz(1.0 / maxf(0.001, tick_dt))
	step_fixed_ticks(ticks)
	return get_summary()


func get_live_hud() -> Dictionary:
	if scenario == null or course == null:
		return {"title": "Lab", "lines": []}
	return scenario.format_live_hud(telemetry, racers, course, race_time)


func get_summary() -> Dictionary:
	if scenario == null or course == null:
		return {}
	return scenario.summarize_run(telemetry, racers, course, race_time)


func get_assertions() -> Array[String]:
	if scenario == null:
		return []
	return scenario.evaluate_assertions(get_summary())


func build_log_payload() -> Dictionary:
	var sid: String = scenario.get_id() if scenario != null else "lab"
	return log_buffer.build_payload(sid, seed_val, params, get_summary(), build_repro_cli())


func build_settings_payload() -> Dictionary:
	var sid: String = scenario.get_id() if scenario != null else "lab"
	var title: String = scenario.get_title() if scenario != null else sid
	var defaults: Dictionary = scenario.get_default_params() if scenario != null else {}
	var overrides: Dictionary = {}
	for k in params.keys():
		if defaults.get(k) != params[k]:
			overrides[k] = params[k]
	return {
		"format": "playhouse-lab-preset-v1",
		"timestamp": Time.get_datetime_string_from_system(true),
		"scenario": sid,
		"title": title,
		"seed": seed_val,
		"params": params.duplicate(true),
		"overrides": overrides,
	}


func build_repro_cli() -> String:
	if scenario == null:
		return ""
	var parts: PackedStringArray = PackedStringArray([
		"./scripts/gis-godot.sh lab",
		"--scenario %s" % scenario.get_id(),
		"--seed %d" % seed_val,
	])
	var track_val: String = str(params.get("track", ""))
	if not track_val.is_empty():
		parts.append("--track %s" % track_val)
	var preset_val: String = str(params.get("physics_profile", ""))
	if not preset_val.is_empty():
		parts.append("--preset %s" % preset_val)
	var defaults := scenario.get_default_params()
	for k in params.keys():
		if k == "track" or k == "physics_profile" or k == "time_scale":
			continue
		if defaults.get(k) != params[k]:
			parts.append("--param %s=%s" % [k, str(params[k])])
	return " ".join(parts)


func build_repro_web_query() -> String:
	if scenario == null:
		return ""
	var parts: PackedStringArray = PackedStringArray([
		"lab=1",
		"scenario=%s" % scenario.get_id().uri_encode(),
		"seed=%d" % seed_val,
	])
	var track_val: String = str(params.get("track", ""))
	if not track_val.is_empty():
		parts.append("track=%s" % track_val.uri_encode())
	var preset_val: String = str(params.get("physics_profile", ""))
	if not preset_val.is_empty():
		parts.append("preset=%s" % preset_val.uri_encode())
	var defaults := scenario.get_default_params()
	for k in params.keys():
		if k == "track" or k == "physics_profile" or k == "time_scale":
			continue
		if defaults.get(k) == params[k]:
			continue
		if k == "base_scene":
			parts.append("scene=%s" % str(params[k]).uri_encode())
		else:
			parts.append("param=%s" % ("%s=%s" % [k, str(params[k])]).uri_encode())
	return "?" + "&".join(parts)


func _sync_sub_params() -> void:
	_sub_params.racers = racers
	_sub_params.course = course
	_sub_params.physics_config = physics_config
	_sub_params.auto_pilot = true
	_sub_params.drive_mode = "auto"
	_sub_params.is_demo = false
	_sub_params.is_show_mode = false
	_sub_params.race_time = race_time
	_sub_params.sub_dt = fixed_step.fixed_dt
	_sub_params.ai_tick_divider = 1
	_sub_params.spatial_index = sim_step.spatial_index
	_sub_params.state_buffer = sim_step.state_buffer
	_sub_params.scratch = sim_step.scratch
	_sub_params.rule_set = rule_set
	_sub_params.rule_ctx = _rule_ctx
	_sub_params.rule_config = rule_config
	_sub_params.pack_catch_up = pack_catch_up
	_sub_params.finale_controller = null
	_sub_params.finale_ctx = null


func _record_steps(steps: int, dt: float) -> void:
	if steps <= 0:
		return
	var step_total_dt: float = float(steps) * dt
	race_time += step_total_dt
	scenario.on_tick(racers, course, race_time, step_total_dt, params)
	if telemetry != null:
		scenario.record_telemetry(telemetry, racers, course, race_time, step_total_dt)
	log_buffer.record_step(racers, race_time, step_total_dt)


func _snapshot_ai_flags() -> void:
	var f := AiTactics.flags
	_saved_flags = {
		"survival_narrowing": f.survival_narrowing,
		"survival_cutout": f.survival_cutout,
		"survival_edge_clamp": f.survival_edge_clamp,
		"role_tactics": f.role_tactics,
		"racer_line_and_passing": f.racer_line_and_passing,
		"crowd_weave": f.crowd_weave,
		"friendly_fire_guard": f.friendly_fire_guard,
		"pursuer_wait_pass": f.pursuer_wait_pass,
		"pursuer_side_ram": f.pursuer_side_ram,
		"pursuer_brake_check": f.pursuer_brake_check,
		"pursuer_close_quarters": f.pursuer_close_quarters,
		"pursuer_intercept": f.pursuer_intercept,
	}
	_has_saved_flags = true


func _restore_ai_flags() -> void:
	if not _has_saved_flags:
		return
	var f := AiTactics.flags
	for k in _saved_flags.keys():
		f.set(String(k), bool(_saved_flags[k]))
	_has_saved_flags = false
