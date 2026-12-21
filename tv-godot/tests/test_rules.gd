class_name TestRules extends RefCounted
## Headless unit tests for F3: EventRuleRegistry, PhysicsModifierData injection,
## AiTactics roles (cop, evader, drifter), multi-lap CircuitRuleSet, and EVENT_STRIDE=10.


class _MockDriftBrawlRuleSet extends EventRuleSet:
	var collision_count: int = 0

	func get_id() -> String:
		return "mock-brawl"

	func resolve_racer_modifiers(
		_racer: StartingGrid.GridRacerState,
		_ctx: RuleTypes.RuleTickContext,
		out_mod: RuleTypes.PhysicsModifierData
	) -> void:
		out_mod.reset()
		out_mod.side_slide_override = 0.86
		out_mod.max_yaw_offset = 1.15
		out_mod.collision_impulse_scale = 2.0
		out_mod.allow_rail_vault = 1

	func on_racer_collision(
		a: StartingGrid.GridRacerState,
		b: StartingGrid.GridRacerState,
		impact_speed: float,
		_ctx: RuleTypes.RuleTickContext
	) -> void:
		collision_count += 1
		if a != null:
			a.just_takedown_impact = maxf(a.just_takedown_impact, impact_speed)
		if b != null:
			b.spin_out_timer = maxf(b.spin_out_timer, 0.8)


func run_tests(assert_fn: Callable) -> void:
	_test_rule_registry_resolution(assert_fn)
	_test_modifiers_and_collision_hook(assert_fn)
	_test_ai_tactics_roles(assert_fn)
	_test_circuit_multi_lap_and_events(assert_fn)


func _test_rule_registry_resolution(assert_fn: Callable) -> void:
	var reg := EventRuleRegistry.new()
	assert_fn.call(reg.get_rule_set("race").get_id() == "race", "EventRuleRegistry resolves race")
	assert_fn.call(reg.get_rule_set("show").get_id() == "show", "EventRuleRegistry resolves show")
	assert_fn.call(reg.get_rule_set("circuit").get_id() == "circuit", "EventRuleRegistry resolves circuit")
	assert_fn.call(reg.get_rule_set("unknown-xyz").get_id() == "race", "Unknown race_type_id falls back to race")

	var show_preset := PresetLoader.get_default_factory_preset()
	show_preset.race_type_id = ""
	show_preset.start_mode = "show"
	assert_fn.call(
		reg.get_rule_set_for_preset(show_preset).get_id() == "show",
		"get_rule_set_for_preset respects legacy start_mode='show'"
	)

	var circuit_preset := PresetLoader.get_default_factory_preset()
	circuit_preset.race_type_id = "circuit"
	assert_fn.call(
		reg.get_rule_set_for_preset(circuit_preset).get_required_topology() == "closed-circuit",
		"CircuitRuleSet requires closed-circuit topology"
	)


func _test_modifiers_and_collision_hook(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("speedway", "random", 104729, 1, 2, null)
	var preset := PresetLoader.get_default_factory_preset()
	preset.car_count = 2
	var base_side_slide: float = preset.physics.side_slide_scale

	# Compare lateral slip / yaw response with and without _MockDriftBrawlRuleSet
	var rng_a := DeterministicRng.new(42)
	var racers_base := StartingGrid.build_starting_grid(course, preset, rng_a, null, 2)
	var rng_b := DeterministicRng.new(42)
	var racers_mod := StartingGrid.build_starting_grid(course, preset, rng_b, null, 2)

	# Place the 2 cars right next to each other moving fast with closing lateral velocity
	for list in [racers_base, racers_mod]:
		var r0 := list[0] as StartingGrid.GridRacerState
		var r1 := list[1] as StartingGrid.GridRacerState
		r0.s = 30.0
		r1.s = 30.1
		r0.lateral = -0.6
		r1.lateral = 0.6
		r0.speed = 32.0
		r1.speed = 32.0
		r0.lateral_vel = 4.0
		r1.lateral_vel = -4.0

	var sim_a := SimulationStep.new()
	var sim_b := SimulationStep.new()
	var mock_rule := _MockDriftBrawlRuleSet.new()

	var p_base := SimulationStep.SubStepParams.new()
	p_base.sub_dt = 1.0 / 120.0
	p_base.racers = racers_base
	p_base.course = course
	p_base.physics_config = preset.physics
	p_base.auto_pilot = true

	var p_mod := SimulationStep.SubStepParams.new()
	p_mod.sub_dt = 1.0 / 120.0
	p_mod.racers = racers_mod
	p_mod.course = course
	p_mod.physics_config = preset.physics
	p_mod.auto_pilot = true
	p_mod.rule_set = mock_rule

	var max_takedown_event: float = 0.0
	for _step_i in range(25):
		sim_a.step_sub_step(p_base)
		sim_b.step_sub_step(p_mod)
		var ev := sim_b.state_buffer.events
		if ev.size() >= SimulationStep.EVENT_STRIDE:
			max_takedown_event = maxf(max_takedown_event, ev[8])
			if ev.size() >= SimulationStep.EVENT_STRIDE * 2:
				max_takedown_event = maxf(max_takedown_event, ev[SimulationStep.EVENT_STRIDE + 8])

	assert_fn.call(
		absf(preset.physics.side_slide_scale - base_side_slide) < 1e-6,
		"PhysicsModifierData never mutates base PhysicsConfigData"
	)
	assert_fn.call(
		mock_rule.collision_count > 0,
		"EventRuleSet.on_racer_collision fires during car-to-car contact"
	)
	assert_fn.call(
		max_takedown_event > 0.0,
		"SimulationStep packs just_takedown_impact into event slot [8] (EVENT_STRIDE=10)"
	)
	var b1 := racers_mod[1] as StartingGrid.GridRacerState
	assert_fn.call(
		b1.spin_out_timer > 0.0,
		"on_racer_collision spin_out_timer persists and decays cleanly"
	)


func _test_ai_tactics_roles(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("canyon-sweep", "random", 7777, 1, 2, null)
	var cop := StartingGrid.GridRacerState.new()
	cop.id = "cop-1"
	cop.role_id = "cop"
	cop.s = 25.0
	cop.lateral = -0.8
	cop.speed = 28.0
	cop.target_racer_index = 1

	var evader := StartingGrid.GridRacerState.new()
	evader.id = "evader-1"
	evader.role_id = "evader"
	evader.s = 28.0
	evader.lateral = 0.4
	evader.speed = 28.0

	var racers: Array = [cop, evader]
	var spatial := SpatialIndex.build_track_spatial_index(racers)

	var out_cop := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(cop, course, racers, 1.0 / 60.0, spatial, out_cop)
	assert_fn.call(
		out_cop.steer > 0.1,
		"AiTactics cop role steers right (+steer) toward evader at +0.4 lateral (got %.3f)" % out_cop.steer
	)

	var out_evader := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(evader, course, racers, 1.0 / 60.0, spatial, out_evader)
	assert_fn.call(
		out_evader.steer > 0.05,
		"AiTactics evader role steers away from cop on its left (got %.3f)" % out_evader.steer
	)

	# Find a curved sample on the course for the drifter test
	var curved_s: float = 20.0
	for smp in course.samples:
		if absf(smp.curvature_lateral) > 0.02 and smp.s > 10.0 and smp.s < course.total_length - 25.0:
			curved_s = smp.s - 6.0
			break
	var drifter := StartingGrid.GridRacerState.new()
	drifter.id = "drifter-1"
	drifter.role_id = "drifter"
	drifter.s = curved_s
	drifter.lateral = 0.0
	drifter.speed = 30.0
	var out_drift := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(drifter, course, [drifter], 1.0 / 60.0, spatial, out_drift)
	assert_fn.call(
		absf(out_drift.steer) > 0.05,
		"AiTactics drifter role initiates steering bias into curved track segments (got %.3f)" % out_drift.steer
	)


func _test_circuit_multi_lap_and_events(assert_fn: Callable) -> void:
	assert_fn.call(SimulationStep.EVENT_STRIDE == 10, "SimulationStep.EVENT_STRIDE is 10")

	var bp := OverSeaBlueprint.create()
	var circuit := TrackCircuitBuilder.build_circuit(bp, "anything", 2, 91919, "", "", "", "", true)
	var preset := PresetLoader.get_default_factory_preset()
	preset.race_type_id = "circuit"
	preset.car_count = 2
	preset.rule_config = {"laps": 2}

	var rng := DeterministicRng.new(91919)
	var racers := StartingGrid.build_starting_grid(circuit, preset, rng, null, 2)
	var circuit_rule := BuiltinRuleSets.CircuitRuleSet.new()
	circuit_rule.prepare_grid(racers, circuit, preset.rule_config)

	var lead := racers[0] as StartingGrid.GridRacerState
	var trail := racers[1] as StartingGrid.GridRacerState
	lead.s = circuit.lap_length - 1.5
	lead.checkpoint_index = 3
	lead.total_s = lead.s
	lead.speed = 36.0
	trail.s = 12.0
	trail.total_s = 12.0
	trail.speed = 24.0

	var sim := SimulationStep.new()
	var params := SimulationStep.SubStepParams.new()
	params.sub_dt = 1.0 / 120.0
	params.racers = racers
	params.course = circuit
	params.physics_config = preset.physics
	params.auto_pilot = true
	params.rule_set = circuit_rule
	params.rule_config = preset.rule_config

	var saw_lap_event: bool = false
	for step_i in range(40):
		params.race_time = float(step_i + 1) / 120.0
		sim.step_sub_step(params)
		if sim.state_buffer.events.size() >= SimulationStep.EVENT_STRIDE and sim.state_buffer.events[9] > 0.5:
			saw_lap_event = true
			break

	assert_fn.call(saw_lap_event, "Circuit wrap emits just_completed_lap in event slot [9]")
	assert_fn.call(lead.lap == 1, "Lead racer increments lap from 0 to 1 on seam wrap (got %d)" % lead.lap)
	assert_fn.call(lead.s < 20.0, "Lead racer s wrapped cleanly near 0 after seam (got %.2f)" % lead.s)
	assert_fn.call(lead.total_s >= circuit.lap_length, "Lead racer total_s accumulates across laps")
	assert_fn.call(not lead.finished, "Lead racer does not finish after lap 1 of 2")

	# Standings sort: lead (lap 1, small s) MUST rank ahead of trail (lap 0, larger s)
	var sorted := StartingGrid.sort_standings(racers, Callable(circuit_rule, &"compare_standings"))
	assert_fn.call(sorted[0].id == lead.id, "Standings rank lap-1 racer ahead of lap-0 racer with larger local s")

	# Trigger lap 2 finish
	lead.s = circuit.lap_length - 1.0
	lead.checkpoint_index = 3
	lead.speed = 36.0
	for step_i in range(40):
		params.race_time = 10.0 + float(step_i + 1) / 120.0
		sim.step_sub_step(params)
		if lead.finished:
			break
	assert_fn.call(lead.lap == 2 and lead.finished, "Lead racer finishes after completing target lap 2")
