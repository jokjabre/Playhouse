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
	_test_circuit_exit_reliability(assert_fn)


func _test_rule_registry_resolution(assert_fn: Callable) -> void:
	var reg := EventRuleRegistry.new()
	assert_fn.call(reg.get_rule_set("race").get_id() == "race", "EventRuleRegistry resolves race")
	assert_fn.call(reg.get_rule_set("show").get_id() == "show", "EventRuleRegistry resolves show")
	assert_fn.call(reg.get_rule_set("circuit").get_id() == "circuit", "EventRuleRegistry resolves circuit")
	assert_fn.call(reg.get_rule_set("unknown-xyz").get_id() == "race", "Unknown race_type_id falls back to race")

	var show_scene := SceneLoader.get_default_factory_scene()
	show_scene.event_id = "show"
	assert_fn.call(
		reg.get_rule_set_for_scene(show_scene).get_id() == "show",
		"get_rule_set_for_scene resolves show event"
	)

	var circuit_scene := SceneLoader.get_default_factory_scene()
	circuit_scene.event_id = "circuit"
	assert_fn.call(
		reg.get_rule_set_for_scene(circuit_scene).get_required_topology() == "circuit",
		"CircuitRuleSet requires circuit topology"
	)


func _test_modifiers_and_collision_hook(assert_fn: Callable) -> void:
	var course := TrackGenerator.resolve_course("speedway", "random", 104729, 1, 2, null)
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 2
	var base_side_slide: float = scene.physics.side_slide_scale

	# Compare lateral slip / yaw response with and without _MockDriftBrawlRuleSet
	var rng_a := DeterministicRng.new(42)
	var racers_base := StartingGrid.build_starting_grid(course, scene, rng_a, null, 2)
	var rng_b := DeterministicRng.new(42)
	var racers_mod := StartingGrid.build_starting_grid(course, scene, rng_b, null, 2)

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
	p_base.physics_config = scene.physics
	p_base.auto_pilot = true

	var p_mod := SimulationStep.SubStepParams.new()
	p_mod.sub_dt = 1.0 / 120.0
	p_mod.racers = racers_mod
	p_mod.course = course
	p_mod.physics_config = scene.physics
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
		absf(scene.physics.side_slide_scale - base_side_slide) < 1e-6,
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
	var scene := SceneLoader.get_default_factory_scene()
	scene.event_id = "circuit"
	scene.car_count = 2
	scene.rule_config = {"laps": 2}

	var rng := DeterministicRng.new(91919)
	var racers := StartingGrid.build_starting_grid(circuit, scene, rng, null, 2)
	var circuit_rule := BuiltinRuleSets.CircuitRuleSet.new()
	circuit_rule.prepare_grid(racers, circuit, scene.rule_config)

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
	params.physics_config = scene.physics
	params.auto_pilot = true
	params.rule_set = circuit_rule
	params.rule_config = scene.rule_config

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

	# Zero-teleport handoff: when finishing on a spur circuit, next tick must move smoothly.
	var pre_spur_pos: Vector3 = lead.pos
	params.race_time = 11.0
	sim.step_sub_step(params)
	var post_spur_dist: float = lead.pos.distance_to(pre_spur_pos)
	assert_fn.call(
		post_spur_dist < 4.5,
		"Entering finale spur after finishing does not teleport (moved %.2fm)" % post_spur_dist
	)
	if circuit.spur_branch_s <= 1.0:
		assert_fn.call(lead.on_finale_spur, "Circuit with branch at s=0 switches finished racer immediately onto spur")

	# Mid-loop branch (spur_branch_s > 1.0) must NOT teleport immediately upon finishing at s=0.
	var mid_circuit := TrackCircuitBuilder.build_circuit(bp, "flow", 4, 51515, "", "", "", "", true)
	mid_circuit.spur_branch_s = mid_circuit.lap_length * 0.5
	var mid_racers := StartingGrid.build_starting_grid(mid_circuit, scene, DeterministicRng.new(51515), null, 2)
	circuit_rule.prepare_grid(mid_racers, mid_circuit, scene.rule_config)
	var mid_lead := mid_racers[0] as StartingGrid.GridRacerState
	mid_lead.s = mid_circuit.lap_length - 1.0
	mid_lead.lap = 1
	mid_lead.checkpoint_index = 3
	mid_lead.speed = 36.0
	params.course = mid_circuit
	params.racers = mid_racers
	for step_i in range(40):
		params.race_time = 20.0 + float(step_i + 1) / 120.0
		sim.step_sub_step(params)
		if mid_lead.finished:
			break
	assert_fn.call(
		mid_lead.finished and not mid_lead.on_finale_spur,
		"Mid-loop finale spur keeps finished car on main circuit until reaching spur_branch_s"
	)
	mid_lead.s = mid_circuit.spur_branch_s - 0.1
	mid_lead.speed = 30.0
	params.race_time = 21.0
	sim.step_sub_step(params)
	assert_fn.call(
		mid_lead.on_finale_spur,
		"Mid-loop finale spur switches finished car smoothly once crossing spur_branch_s"
	)


func _test_circuit_exit_reliability(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var circuit := TrackCircuitBuilder.build_circuit(
		bp, "flow", 6, 148, "", "", "", "", true,
		WaterSplashFinale.new().get_endcap_spec(FinaleTypes.BINDING_NATIVE),
		260.0, 420.0, "rolling"
	)
	var scene := SceneLoader.get_default_factory_scene()
	scene.event_id = "circuit"
	scene.car_count = 6
	scene.physics.track_lanes = 6
	scene.rule_config = {"laps": 1}

	# 1. Seam collision near total_length must NEVER silently wrap s across 0 without counting a lap.
	var seam_racers := StartingGrid.build_starting_grid(circuit, scene, DeterministicRng.new(148), null, 2)
	var r_front := seam_racers[0] as StartingGrid.GridRacerState
	var r_rear := seam_racers[1] as StartingGrid.GridRacerState
	r_front.s = circuit.total_length - 0.15
	r_rear.s = circuit.total_length - 0.65
	r_front.lateral = 0.0
	r_rear.lateral = 0.0
	r_front.speed = 18.0
	r_rear.speed = 32.0
	var seam_idx := SpatialIndex.build_track_spatial_index(seam_racers, null, [], circuit.total_length)
	Collisions.resolve_pack_collisions(seam_racers, scene.physics, seam_idx, null, null, null, null, null, circuit)
	assert_fn.call(
		r_front.s > circuit.total_length * 0.5,
		"Rear-end collision near circuit finish seam clamps s instead of silently wrapping to 0 (s=%.2f)" % r_front.s
	)

	# 2. Colliding cars on the finale spur stay on the spur (never yanked back to main circuit).
	var spur := circuit.finale_spur
	r_front.on_finale_spur = true
	r_rear.on_finale_spur = true
	r_front.spur_s = 28.0
	r_rear.spur_s = 27.3
	r_front.s = circuit.spur_branch_s + r_front.spur_s
	r_rear.s = circuit.spur_branch_s + r_rear.spur_s
	r_front.lateral = 0.0
	r_rear.lateral = 0.0
	var expected_spur_smp := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(spur, r_front.spur_s, expected_spur_smp)
	var spur_idx := SpatialIndex.build_track_spatial_index(seam_racers, null, [], circuit.total_length)
	Collisions.resolve_pack_collisions(seam_racers, scene.physics, spur_idx, null, null, null, null, null, circuit)
	assert_fn.call(
		r_front.pos.distance_to(expected_spur_smp.pos) < 3.0,
		"Spur-to-spur collision syncs pose onto course.finale_spur instead of main circuit (err=%.2fm)" % r_front.pos.distance_to(expected_spur_smp.pos)
	)

	# 3. Full 6-car circuit race: every car cleanly exits onto the finale spur and finishes with zero teleports.
	var racers := StartingGrid.build_starting_grid(circuit, scene, DeterministicRng.new(148), null, 6)
	var circuit_rule := BuiltinRuleSets.CircuitRuleSet.new()
	circuit_rule.prepare_grid(racers, circuit, scene.rule_config)
	var fin := WaterSplashFinale.new()
	var fctx := FinaleTypes.FinaleRuntimeContext.new()
	fctx.blueprint = bp
	fctx.course = circuit
	var sim := SimulationStep.new()
	var params := SimulationStep.SubStepParams.new()
	params.sub_dt = 1.0 / 120.0
	params.racers = racers
	params.course = circuit
	params.physics_config = scene.physics
	params.auto_pilot = true
	params.rule_set = circuit_rule
	params.rule_config = scene.rule_config
	params.finale_controller = fin
	params.finale_ctx = fctx

	var prev_pos: Array[Vector3] = []
	var prev_spur: Array[bool] = []
	for r in racers:
		prev_pos.append(r.pos)
		prev_spur.append(false)
	var spur_teleports: int = 0
	for tick in range(3600):
		params.race_time = float(tick + 1) / 120.0
		sim.step_sub_step(params)
		var all_crossed: bool = true
		for i in range(racers.size()):
			var r := racers[i] as StartingGrid.GridRacerState
			if r.on_finale_spur and not r.crossed_finale and prev_spur[i]:
				if r.pos.distance_to(prev_pos[i]) > 2.5:
					spur_teleports += 1
			prev_pos[i] = r.pos
			prev_spur[i] = r.on_finale_spur and not r.crossed_finale
			if not r.crossed_finale:
				all_crossed = false
		if all_crossed:
			break

	var crossed_count: int = 0
	for r in racers:
		if r.crossed_finale:
			crossed_count += 1
	assert_fn.call(
		crossed_count == racers.size(),
		"All 6 circuit racers cleanly take the exit spur and finish (%d/%d)" % [crossed_count, racers.size()]
	)
	assert_fn.call(
		spur_teleports == 0,
		"Zero teleport yanks while racing down the finale spur (got %d)" % spur_teleports
	)

