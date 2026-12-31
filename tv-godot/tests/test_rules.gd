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
	_test_pursuit_event_rules(assert_fn)
	_test_dynamic_pursuit_and_driving(assert_fn)
	_test_ai_racer_lines_and_overtaking(assert_fn)
	_test_pack_catch_up_rule_defaults_and_modifiers(assert_fn)
	_test_show_side_lineup_drop_in_and_dpad_seam(assert_fn)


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
	var course := TrackGenerator.resolve_course("canyon-sweep", "random", 7777, 1, 2.8, null)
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
	scene.custom_track.width_meters = 8.4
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


func _test_pursuit_event_rules(assert_fn: Callable) -> void:
	var pursuit_rule := BuiltinRuleSets.PursuitRuleSet.new()
	assert_fn.call(pursuit_rule.get_id() == "pursuit", "PursuitRuleSet id is pursuit")
	assert_fn.call(pursuit_rule.get_required_topology() == "sprint", "PursuitRuleSet requires sprint")
	assert_fn.call(not pursuit_rule.is_show_mode(), "PursuitRuleSet is not show mode")

	# Test team distribution across car counts: floor(n / 3) police, rest racers
	var test_counts := [3, 4, 5, 6, 8, 12, 16]
	var expected_police := [1, 1, 1, 2, 2, 4, 5]
	var course := TrackGenerator.resolve_course("speedway", "random", 200, 1, 6, null)
	for idx in range(test_counts.size()):
		var n: int = test_counts[idx]
		var exp_p: int = expected_police[idx]
		var exp_r := n - exp_p
		var racers: Array[StartingGrid.GridRacerState] = []
		for c in range(n):
			var gr := StartingGrid.GridRacerState.new()
			gr.id = "car_%d" % c
			racers.append(gr)
		pursuit_rule.prepare_grid(racers, course, {})
		var police_found := 0
		var racer_found := 0
		for i in range(n):
			var r := racers[i]
			if r.team_id == 1:
				police_found += 1
				assert_fn.call(r.role_id == "pursuer", "Police car %d has pursuer role" % i)
				assert_fn.call(r.oob_mode == "respawn", "Police car %d has respawn oob_mode" % i)
			elif r.team_id == 0:
				racer_found += 1
				assert_fn.call(r.role_id == "evader", "Racer car %d has evader role" % i)
				assert_fn.call(r.oob_mode == "eliminate", "Racer car %d has eliminate oob_mode" % i)
		assert_fn.call(
			police_found == exp_p and racer_found == exp_r,
			"Pursuit team distribution for n=%d: %d police, %d racers (expected %d, %d)" % [n, police_found, racer_found, exp_p, exp_r]
		)

	# Test deterministic split-rows vs head-start(18) selection from seed
	var even_course := TrackGenerator.resolve_course("speedway", "random", 100, 1, 6, null)
	even_course.seed = 100
	var odd_course := TrackGenerator.resolve_course("speedway", "random", 101, 1, 6, null)
	odd_course.seed = 101
	var even_racers: Array[StartingGrid.GridRacerState] = []
	var odd_racers: Array[StartingGrid.GridRacerState] = []
	for c in range(6):
		even_racers.append(StartingGrid.GridRacerState.new())
		odd_racers.append(StartingGrid.GridRacerState.new())
	pursuit_rule.prepare_grid(even_racers, even_course, {})
	pursuit_rule.prepare_grid(odd_racers, odd_course, {})
	assert_fn.call(even_racers[0].s > even_racers[5].s, "Even seed uses split-rows (racers in front row)")
	assert_fn.call(odd_racers[0].s > odd_racers[5].s, "Odd seed gives racers head-start lead")

	# Test timed-pin-bust: wall-pin accumulates and busts at bustPinSec
	var ctx := RuleTypes.RuleTickContext.new()
	ctx.course = course
	ctx.dt = 0.1
	ctx.rule_config = {"bustPinSec": 1.0}
	var victim := StartingGrid.GridRacerState.new()
	victim.team_id = 0
	victim.role_id = "evader"
	victim.s = 50.0
	victim.lateral = course.track_half_width - 0.5
	var pursuer1 := StartingGrid.GridRacerState.new()
	pursuer1.team_id = 1
	pursuer1.role_id = "pursuer"
	pursuer1.s = 51.0
	pursuer1.lateral = course.track_half_width - 1.0
	ctx.racers = [victim, pursuer1]

	# Step 5 ticks (0.5s): should accumulate timer to 0.5s, not yet eliminated
	for _t in range(5):
		pursuit_rule.step_fixed_rules(ctx)
	assert_fn.call(not victim.eliminated, "Victim not eliminated after 0.5s wall pin")
	assert_fn.call(is_equal_approx(victim.bust_pin_timer, 0.5), "Victim timer accumulated to 0.5s")

	# Step 6 more ticks (1.1s total >= 1.0s): should bust
	for _t in range(6):
		pursuit_rule.step_fixed_rules(ctx)
	assert_fn.call(victim.eliminated, "Victim busted after exceeding 1.0s wall pin")
	assert_fn.call(victim.elimination_reason == "busted", "Victim elimination reason is busted")

	# Test 2-police sandwich busts
	var victim2 := StartingGrid.GridRacerState.new()
	victim2.team_id = 0
	victim2.role_id = "evader"
	victim2.s = 80.0
	victim2.lateral = 0.0
	var cop_left := StartingGrid.GridRacerState.new()
	cop_left.team_id = 1
	cop_left.role_id = "pursuer"
	cop_left.s = 80.5
	cop_left.lateral = -1.2
	var cop_right := StartingGrid.GridRacerState.new()
	cop_right.team_id = 1
	cop_right.role_id = "pursuer"
	cop_right.s = 79.8
	cop_right.lateral = 1.2
	ctx.racers = [victim2, cop_left, cop_right]
	ctx.rule_config = {"bustPinSec": 1.0}
	for _t in range(11):
		pursuit_rule.step_fixed_rules(ctx)
	assert_fn.call(victim2.eliminated and victim2.elimination_reason == "busted", "Sandwiched victim busted between 2 police")

	# Test decay at 1.5x when freed
	var victim3 := StartingGrid.GridRacerState.new()
	victim3.team_id = 0
	victim3.role_id = "evader"
	victim3.s = 100.0
	victim3.lateral = course.track_half_width - 0.5
	var cop_near := StartingGrid.GridRacerState.new()
	cop_near.team_id = 1
	cop_near.role_id = "pursuer"
	cop_near.s = 100.5
	cop_near.lateral = course.track_half_width - 1.0
	ctx.racers = [victim3, cop_near]
	ctx.rule_config = {"bustPinSec": 2.0}
	for _t in range(4):
		pursuit_rule.step_fixed_rules(ctx)
	var accumulated_time: float = victim3.bust_pin_timer
	assert_fn.call(accumulated_time > 0.35, "Victim accumulated pin time before release")
	cop_near.s = 150.0
	pursuit_rule.step_fixed_rules(ctx)
	assert_fn.call(victim3.bust_pin_timer < accumulated_time, "Pin timer decays when pursuer moves away")
	for _t in range(5):
		pursuit_rule.step_fixed_rules(ctx)
	assert_fn.call(victim3.bust_pin_timer == 0.0, "Pin timer decayed smoothly to 0.0")
	assert_fn.call(not victim3.eliminated, "Victim not eliminated after escaping pin")

	# Test group-oob: racer OOB eliminates (busted), police OOB respawns
	var oob_racer := StartingGrid.GridRacerState.new()
	oob_racer.team_id = 0
	oob_racer.role_id = "evader"
	oob_racer.oob_mode = "eliminate"
	var oob_cop := StartingGrid.GridRacerState.new()
	oob_cop.team_id = 1
	oob_cop.role_id = "pursuer"
	oob_cop.oob_mode = "respawn"
	var oob_ctx := RuleTypes.RuleTickContext.new()
	oob_ctx.oob_mode = "eliminate"
	pursuit_rule.on_racer_out_of_bounds(oob_racer, oob_ctx)
	pursuit_rule.on_racer_out_of_bounds(oob_cop, oob_ctx)
	assert_fn.call(oob_racer.eliminated and oob_racer.elimination_reason == "busted", "Racer eliminated with busted on OOB")
	assert_fn.call(not oob_cop.eliminated, "Police not eliminated on OOB (respawn mode respected)")

	# Test win conditions
	var win_ctx := RuleTypes.RuleTickContext.new()
	var w_racer1 := StartingGrid.GridRacerState.new()
	w_racer1.team_id = 0
	var w_racer2 := StartingGrid.GridRacerState.new()
	w_racer2.team_id = 0
	var w_cop := StartingGrid.GridRacerState.new()
	w_cop.team_id = 1
	win_ctx.racers = [w_racer1, w_racer2, w_cop]
	assert_fn.call(not pursuit_rule.is_event_goal_reached(win_ctx), "Pursuit goal not reached while racers are running")
	w_racer1.finished = true
	assert_fn.call(pursuit_rule.is_event_goal_reached(win_ctx), "Pursuit goal reached when a racer finishes (Racers Win)")
	w_racer1.finished = false
	w_racer1.eliminated = true
	w_racer2.eliminated = true
	assert_fn.call(pursuit_rule.is_event_goal_reached(win_ctx), "Pursuit goal reached when all racers eliminated (Police Win)")


func _test_dynamic_pursuit_and_driving(assert_fn: Callable) -> void:
	# 1. Modifier parsing supports both colon and parenthesis syntax
	var mod_ctx := RuleTypes.RuleTickContext.new()
	mod_ctx.set_team_modifiers(0, PackedStringArray(["speed-scale(1.08)", "heavy-impact"]))
	mod_ctx.set_team_modifiers(1, PackedStringArray(["speed-scale:1.15"]))
	assert_fn.call(
		mod_ctx.team_modifiers[0][0] == "speed-scale" and is_equal_approx(mod_ctx.team_modifier_params[0][0], 1.08),
		"set_team_modifiers parses speed-scale(1.08) parenthesis syntax"
	)
	assert_fn.call(
		mod_ctx.team_modifiers[1][0] == "speed-scale" and is_equal_approx(mod_ctx.team_modifier_params[1][0], 1.15),
		"set_team_modifiers parses speed-scale:1.15 colon syntax"
	)

	# 2. Unified full-aggression tactical Pursuit profile from tick 0 (no gradual heat ramp).
	var full_prof := RuleTypes.get_heat_profile(1)
	assert_fn.call(
		full_prof.level == 4 and full_prof.pit_power >= 1.8 and full_prof.dive_bomb_chance > 0.2,
		"Pursuit starts immediately at full tactical aggression (lvl=%d pit=%.2f dive=%.2f)" % [full_prof.level, full_prof.pit_power, full_prof.dive_bomb_chance]
	)

	# 3. Cop target spreading & zero friendly fire
	var cop_a := StartingGrid.GridRacerState.new()
	cop_a.id = "cop-a"; cop_a.role_id = "pursuer"; cop_a.team_id = 1; cop_a.s = 30.0; cop_a.lateral = -0.35; cop_a.speed = 26.0
	var cop_b := StartingGrid.GridRacerState.new()
	cop_b.id = "cop-b"; cop_b.role_id = "pursuer"; cop_b.team_id = 1; cop_b.s = 30.6; cop_b.lateral = 0.25; cop_b.speed = 26.0
	var ev_1 := StartingGrid.GridRacerState.new()
	ev_1.id = "ev-1"; ev_1.role_id = "evader"; ev_1.team_id = 0; ev_1.s = 38.0; ev_1.lateral = -0.8; ev_1.speed = 26.0
	var ev_2 := StartingGrid.GridRacerState.new()
	ev_2.id = "ev-2"; ev_2.role_id = "evader"; ev_2.team_id = 0; ev_2.s = 38.0; ev_2.lateral = 0.8; ev_2.speed = 26.0
	var ally_course := TrackGenerator.resolve_course("speedway", "random", 77, 1, 4, null)
	var pack: Array = [cop_a, cop_b, ev_1, ev_2]
	var sp := SpatialIndex.build_track_spatial_index(pack)
	var inp_a := SimTypes.ControlInputData.new()
	var inp_b := SimTypes.ControlInputData.new()
	cop_a.ai_heat_level = 3
	cop_b.ai_heat_level = 3
	AiTactics.compute_input_into(cop_a, ally_course, pack, 1.0 / 60.0, sp, inp_a)
	AiTactics.compute_input_into(cop_b, ally_course, pack, 1.0 / 60.0, sp, inp_b)
	assert_fn.call(
		cop_a.target_racer_index >= 2 and cop_b.target_racer_index >= 2,
		"Pursuers only target opposing evaders, never fellow cops"
	)

	Collisions.resolve_pair_collision(cop_a, cop_b, 1.0, 1.0, 0.0, 1.8)
	assert_fn.call(
		cop_a.spin_out_timer == 0.0 and cop_b.spin_out_timer == 0.0,
		"Cop-to-cop contact never triggers PIT spin-out"
	)

	# 4. Cop side-ram and rear-ram impact without artificial PIT speed scrubbing
	var ram_cop := StartingGrid.GridRacerState.new()
	ram_cop.id = "ram-cop"; ram_cop.role_id = "pursuer"; ram_cop.team_id = 1; ram_cop.s = 40.0; ram_cop.lateral = -0.35; ram_cop.speed = 28.0
	var ram_ev := StartingGrid.GridRacerState.new()
	ram_ev.id = "ram-ev"; ram_ev.role_id = "evader"; ram_ev.team_id = 0; ram_ev.s = 40.8; ram_ev.lateral = 0.25; ram_ev.speed = 26.0
	Collisions.resolve_pair_collision(ram_cop, ram_ev, 1.0, 1.0, 0.0, 1.6)
	assert_fn.call(
		ram_ev.spin_out_timer == 0.0,
		"Cop side ram does not trigger artificial PIT spin_out_timer (timer=%.2f)" % ram_ev.spin_out_timer
	)
	assert_fn.call(
		ram_ev.speed >= 25.0,
		"Cop side ram does not artificially brake or scrub evader speed (speed=%.2f)" % ram_ev.speed
	)
	assert_fn.call(
		absf(ram_ev.roll_vel) > 3.0 and absf(ram_ev.yaw_vel) > 1.5 and ram_ev.normal_vel > 0.5,
		"Cop side ram imparts strong roll, yaw, and normal pop to flip the racer (roll=%.2f yaw=%.2f norm=%.2f)" % [ram_ev.roll_vel, ram_ev.yaw_vel, ram_ev.normal_vel]
	)

	# 4b. Cop hit scales with physics preset: grounded/no-swerve is dampened vs bouncy gets car flying
	var grounded_cop := StartingGrid.GridRacerState.new()
	grounded_cop.id = "g-cop"; grounded_cop.role_id = "pursuer"; grounded_cop.team_id = 1; grounded_cop.s = 40.0; grounded_cop.lateral = -0.35; grounded_cop.speed = 28.0
	var grounded_ev := StartingGrid.GridRacerState.new()
	grounded_ev.id = "g-ev"; grounded_ev.role_id = "evader"; grounded_ev.team_id = 0; grounded_ev.s = 40.8; grounded_ev.lateral = 0.25; grounded_ev.speed = 26.0
	# Glued rails: flip_rot_scale ~ 0.16, cop_force_scale ~ 0.54
	Collisions.resolve_pair_collision(grounded_cop, grounded_ev, 0.16, 1.0, 0.0, 0.54)
	assert_fn.call(
		absf(grounded_ev.roll_vel) < 1.5 and grounded_ev.normal_vel < 0.3 and grounded_ev.normal_offset == 0.0,
		"Grounded no-swerve physics dampens cop hit so car stays planted on rails (roll=%.2f norm=%.2f)" % [grounded_ev.roll_vel, grounded_ev.normal_vel]
	)

	var bouncy_cop := StartingGrid.GridRacerState.new()
	bouncy_cop.id = "b-cop"; bouncy_cop.role_id = "pursuer"; bouncy_cop.team_id = 1; bouncy_cop.s = 40.0; bouncy_cop.lateral = -0.35; bouncy_cop.speed = 28.0
	var bouncy_ev := StartingGrid.GridRacerState.new()
	bouncy_ev.id = "b-ev"; bouncy_ev.role_id = "evader"; bouncy_ev.team_id = 0; bouncy_ev.s = 40.8; bouncy_ev.lateral = 0.25; bouncy_ev.speed = 26.0
	# Bouncy chaos / free physics: flip_rot_scale = 1.0, cop_force_scale = 2.2
	Collisions.resolve_pair_collision(bouncy_cop, bouncy_ev, 1.0, 1.0, 0.0, 2.2)
	assert_fn.call(
		absf(bouncy_ev.roll_vel) > 8.0 and bouncy_ev.normal_vel > 2.0 and bouncy_ev.normal_offset > 0.15,
		"Bouncy / raw physics cop hit delivers high feedback and gets car flying (roll=%.2f norm=%.2f norm_off=%.2f)" % [bouncy_ev.roll_vel, bouncy_ev.normal_vel, bouncy_ev.normal_offset]
	)

	# 5. Running-start backup stages behind target_s without spawn_pop_timer shimmer
	var flat_c := SimTypes.TrackCourseData.new()
	flat_c.total_length = 200.0
	flat_c.track_half_width = 4.2
	flat_c.track_width_meters = 8.4
	for k in range(101):
		var s := SimTypes.TrackSampleData.new()
		s.s = float(k) * 2.0
		s.pos = Vector3(0.0, 4.0, s.s)
		s.tangent = Vector3(0.0, 0.0, 1.0)
		s.normal = Vector3(0.0, 1.0, 0.0)
		s.right = Vector3(-1.0, 0.0, 0.0)
		s.half_width = 4.2
		flat_c.samples.append(s)

	var backup_cop := StartingGrid.GridRacerState.new()
	backup_cop.id = "backup-1"; backup_cop.role_id = "pursuer"; backup_cop.team_id = 1
	backup_cop.ai_heat_level = 2; backup_cop.s = 120.0; backup_cop.pos = Vector3(0.0, -1.0, 120.0)
	WaterPhysics.enter_ocean_for_respawn(backup_cop, flat_c, 120.0, false)
	assert_fn.call(
		backup_cop.ai_backup_active and backup_cop.respawn_target_s < 85.0,
		"Backup cop stages well behind target_s (target=%.1f)" % backup_cop.respawn_target_s
	)
	assert_fn.call(
		backup_cop.ai_backup_delay > 1.8,
		"Backup cop delays longer than standard respawn (delay=%.2f)" % backup_cop.ai_backup_delay
	)

	# 5b. Cop ahead of target clears the lane without nose-braking, then slows down strongly to stay on target
	var front_cop := StartingGrid.GridRacerState.new()
	front_cop.id = "front-cop"; front_cop.role_id = "pursuer"; front_cop.team_id = 1
	front_cop.s = 62.2; front_cop.lateral = 0.0; front_cop.speed = 28.0
	var chase_ev := StartingGrid.GridRacerState.new()
	chase_ev.id = "chase-ev"; chase_ev.role_id = "evader"; chase_ev.team_id = 0
	chase_ev.s = 60.0; chase_ev.lateral = 0.0; chase_ev.speed = 24.0
	var wait_inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(front_cop, flat_c, [front_cop, chase_ev], 1.0 / 60.0, null, wait_inp)
	assert_fn.call(
		front_cop.ai_maneuver == AiRolePursuer.MANEUVER_WAIT_PASS and not wait_inp.brake and not wait_inp.tuck and absf(wait_inp.steer) > 0.2,
		"Close in-lane cop ahead clears lane without brake-checking nose (man=%d brake=%s steer=%.2f)" % [front_cop.ai_maneuver, str(wait_inp.brake), wait_inp.steer]
	)

	front_cop.s = 63.5; front_cop.lateral = 1.6; front_cop.speed = 28.0
	AiTactics.compute_input_into(front_cop, flat_c, [front_cop, chase_ev], 1.0 / 60.0, null, wait_inp)
	assert_fn.call(
		front_cop.ai_maneuver == AiRolePursuer.MANEUVER_WAIT_PASS and wait_inp.brake and not wait_inp.tuck,
		"Off-lane cop ahead brakes strongly to wait for target to pass (man=%d brake=%s)" % [front_cop.ai_maneuver, str(wait_inp.brake)]
	)

	front_cop.s = 88.0; front_cop.lateral = 0.2; front_cop.speed = 28.0
	AiTactics.compute_input_into(front_cop, flat_c, [front_cop, chase_ev], 1.0 / 60.0, null, wait_inp)
	assert_fn.call(
		front_cop.ai_maneuver == AiRolePursuer.MANEUVER_WAIT_PASS and wait_inp.brake and not wait_inp.tuck,
		"Far-ahead cop on sprint slows down strongly instead of racing to finish line (man=%d brake=%s)" % [front_cop.ai_maneuver, str(wait_inp.brake)]
	)

	var wait_mod := RuleTypes.PhysicsModifierData.new()
	var wait_rctx := RuleTypes.RuleTickContext.new()
	wait_rctx.racers = [front_cop, chase_ev]
	wait_rctx.course = flat_c
	var pr_check := BuiltinRuleSets.PursuitRuleSet.new()
	pr_check.resolve_racer_modifiers(front_cop, wait_rctx, wait_mod)
	assert_fn.call(
		wait_mod.speed_multiplier <= 0.60 and wait_mod.rubber_band_scale == 0.0,
		"Waiting cop drops pursuit speed and catchup bonuses (speed_mult=%.2f rb=%.2f)" % [wait_mod.speed_multiplier, wait_mod.rubber_band_scale]
	)
	for _t in range(400):
		WaterPhysics.step_ocean_respawn_physics(backup_cop, flat_c, 1.0 / 60.0)
		if backup_cop.just_respawned:
			break
	assert_fn.call(
		not backup_cop.respawning and backup_cop.spawn_pop_timer == 0.0 and backup_cop.speed >= 25.0,
		"Backup cop arrives running-start with no pop shimmer (spd=%.1f pop=%.2f)" % [backup_cop.speed, backup_cop.spawn_pop_timer]
	)

	# 6. Flat straight achieves high speed under default PhysicsConfig (rb=0.9)
	var player_car := CarPresets.default_player_car()
	var spd_arr := StartingGrid.create_starting_grid(flat_c, player_car, 1, false)
	var spd_r := spd_arr[0] as StartingGrid.GridRacerState
	spd_r.waiting_to_start = false; spd_r.s = 20.0; spd_r.speed = 13.0; spd_r.pos = Vector3(0.0, 4.02, 20.0)
	var auto_inp := SimTypes.ControlInputData.new()
	auto_inp.drive_mode = "auto"
	var cfg_def := PhysicsConfig.get_default_config()
	for step_i in range(240):
		TrackPhysics.step_racer_physics(spd_r, flat_c, auto_inp, spd_arr, 1.0 / 60.0, float(step_i) / 60.0, true, cfg_def)
	assert_fn.call(
		spd_r.speed > 21.0,
		"Flat straight accelerates auto-pilot car past 21 m/s (got %.2f m/s)" % spd_r.speed
	)

	# 7. 3-point overhang drops/leans and tips off broken edge after sustained overhang
	var oh_course := SimTypes.TrackCourseData.new()
	oh_course.total_length = 200.0
	oh_course.track_half_width = 4.2
	oh_course.track_width_meters = 8.4
	for k in range(101):
		var s := SimTypes.TrackSampleData.new()
		s.s = float(k) * 2.0
		s.pos = Vector3(0.0, 4.0, s.s)
		s.tangent = Vector3(0.0, 0.0, 1.0)
		s.normal = Vector3(0.0, 1.0, 0.0)
		s.right = Vector3(-1.0, 0.0, 0.0)
		s.half_width = 4.2
		oh_course.samples.append(s)
	var brk := SimTypes.TrackHazardData.new()
	brk.kind = OpenEdgeHazard.KIND; brk.side = 1; brk.s_start = 15.0; brk.s_end = 150.0
	brk.lat_left = 1.6; brk.lat_right = 4.2 + OpenEdgeHazard.OUTER_SAFE_BOUND; brk.severity = 0.9
	oh_course.hazards.append(brk)

	var oh_arr := StartingGrid.create_starting_grid(oh_course, player_car, 1, false)
	var oh_r := oh_arr[0] as StartingGrid.GridRacerState
	oh_r.waiting_to_start = false; oh_r.s = 30.0; oh_r.lateral = 1.50; oh_r.speed = 16.0
	oh_r.pos = Vector3(-1.50, 4.02, 30.0)
	var oh_inp := SimTypes.ControlInputData.new()
	oh_inp.drive_mode = "simple"
	var saw_overhang := false
	var saw_tip_airborne := false
	var cfg_oh := PhysicsConfig.clone_config(cfg_def)
	cfg_oh.edge_avoidance = 0.0
	for step_i in range(45):
		TrackPhysics.step_racer_physics(oh_r, oh_course, oh_inp, oh_arr, 1.0 / 60.0, float(step_i) / 60.0, true, cfg_oh)
		if oh_r.overhang_side == 1:
			saw_overhang = true
		if oh_r.airborne:
			saw_tip_airborne = true
			break
	assert_fn.call(saw_overhang, "One wheel track over broken edge engages overhang lean state")
	assert_fn.call(saw_tip_airborne, "Sustained overhang over broken edge tips car into free-fall")

	# 8. Pursuit evaders (oob_mode="eliminate") never respawn across ocean, waterless, loop, endless, or floor-fall paths.
	var elim_course := SimTypes.TrackCourseData.new()
	elim_course.total_length = 200.0
	elim_course.track_half_width = 4.2
	elim_course.track_width_meters = 8.4
	elim_course.floor_y = 0.0
	elim_course.out_of_bounds_y = -2.0
	elim_course.location_id = "over-sea"
	for k in range(101):
		var es := SimTypes.TrackSampleData.new()
		es.s = float(k) * 2.0
		es.pos = Vector3(0.0, 4.0, es.s)
		es.tangent = Vector3(0.0, 0.0, 1.0)
		es.normal = Vector3(0.0, 1.0, 0.0)
		es.right = Vector3(-1.0, 0.0, 0.0)
		es.half_width = 4.2
		elim_course.samples.append(es)

	var ev_ocean := StartingGrid.GridRacerState.new()
	ev_ocean.id = "ev-ocean"
	ev_ocean.role_id = "evader"
	ev_ocean.team_id = 0
	ev_ocean.oob_mode = "eliminate"
	ev_ocean.s = 40.0
	ev_ocean.pos = Vector3(0.0, 0.0, 40.0)
	ev_ocean.vel = Vector3(0.0, -3.0, 12.0)
	WaterPhysics.enter_ocean_for_respawn(ev_ocean, elim_course, 45.0, false)
	for _os in range(240):
		WaterPhysics.step_ocean_respawn_physics(ev_ocean, elim_course, 1.0 / 60.0)
		assert_fn.call(not ev_ocean.just_respawned, "Eliminated evader never triggers just_respawned in ocean")
	assert_fn.call(
		ev_ocean.eliminated and not ev_ocean.respawning and ev_ocean.hidden_for_respawn,
		"Evader falling in ocean stays eliminated and hidden permanently"
	)

	var ev_loop := StartingGrid.GridRacerState.new()
	ev_loop.id = "ev-loop"
	ev_loop.role_id = "evader"
	ev_loop.team_id = 0
	ev_loop.oob_mode = "eliminate"
	ev_loop.s = 40.0
	ev_loop.airborne = true
	ev_loop.loop_detached = true
	ev_loop.air_time = 5.0
	ev_loop.pos = Vector3(0.0, 0.0, 40.0)
	ev_loop.forward = Vector3(0.0, 0.0, 1.0)
	ev_loop.up = Vector3(0.0, 1.0, 0.0)
	ev_loop.right = Vector3(-1.0, 0.0, 0.0)
	AirbornePhysics.step_airborne_physics(ev_loop, elim_course, 1.0 / 60.0, cfg_def)
	for _ls in range(180):
		TrackPhysics.step_racer_physics(ev_loop, elim_course, oh_inp, [ev_loop], 1.0 / 60.0, 1.0, true, cfg_def)
	assert_fn.call(
		ev_loop.eliminated and not ev_loop.respawning and not ev_loop.just_respawned and ev_loop.pos.y < 1.5,
		"Loop-detached evader stays eliminated below track without snapping back (y=%.2f)" % ev_loop.pos.y
	)

	var ev_floor := StartingGrid.GridRacerState.new()
	ev_floor.id = "ev-floor"
	ev_floor.role_id = "evader"
	ev_floor.team_id = 0
	ev_floor.oob_mode = "eliminate"
	ev_floor.s = 40.0
	ev_floor.airborne = true
	ev_floor.pos = Vector3(0.0, -0.2, 40.0)
	ev_floor.forward = Vector3(0.0, 0.0, 1.0)
	ev_floor.up = Vector3(0.0, 1.0, 0.0)
	ev_floor.right = Vector3(-1.0, 0.0, 0.0)
	AirbornePhysics.step_airborne_physics(ev_floor, elim_course, 1.0 / 60.0, cfg_def)
	for _fs in range(60):
		TrackPhysics.step_racer_physics(ev_floor, elim_course, oh_inp, [ev_floor], 1.0 / 60.0, 1.0, true, cfg_def)
	assert_fn.call(
		ev_floor.eliminated and not ev_floor.respawning and ev_floor.pos.y < 1.5,
		"Floor-fall evader never snaps back up onto road deck (y=%.2f)" % ev_floor.pos.y
	)

	var ev_demo := StartingGrid.GridRacerState.new()
	ev_demo.id = "ev-demo"
	ev_demo.role_id = "evader"
	ev_demo.team_id = 0
	ev_demo.oob_mode = "eliminate"
	ev_demo.s = 40.0
	ev_demo.airborne = true
	ev_demo.air_time = 4.0
	ev_demo.pos = Vector3(0.0, -4.0, 40.0)
	ev_demo.forward = Vector3(0.0, 0.0, 1.0)
	ev_demo.up = Vector3(0.0, 1.0, 0.0)
	ev_demo.right = Vector3(-1.0, 0.0, 0.0)
	elim_course.topology = "endless"
	AirbornePhysics.step_airborne_physics(ev_demo, elim_course, 1.0 / 60.0, cfg_def)
	assert_fn.call(
		ev_demo.eliminated and not ev_demo.respawning and ev_demo.hidden_for_respawn,
		"Endless-demo evader drop eliminates permanently without respawn"
	)

	# 9. Survival priority: cop steers away from an upcoming open_edge (right) even when chasing an evader on the right.
	var surv_c := SimTypes.TrackCourseData.new()
	surv_c.total_length = 200.0
	surv_c.track_half_width = 4.2
	surv_c.track_width_meters = 8.4
	for k in range(101):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 4.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 4.2
		surv_c.samples.append(ss)
	var brk_r := SimTypes.TrackHazardData.new()
	brk_r.kind = OpenEdgeHazard.KIND; brk_r.side = 1; brk_r.s_start = 42.0; brk_r.s_end = 70.0
	brk_r.lat_left = 0.6; brk_r.lat_right = 4.2 + OpenEdgeHazard.OUTER_SAFE_BOUND; brk_r.severity = 0.9
	surv_c.hazards.append(brk_r)

	var surv_cop := StartingGrid.GridRacerState.new()
	surv_cop.id = "surv-cop"; surv_cop.role_id = "pursuer"; surv_cop.team_id = 1
	surv_cop.s = 32.0; surv_cop.lateral = 1.6; surv_cop.speed = 28.0; surv_cop.target_racer_index = 1
	var surv_ev := StartingGrid.GridRacerState.new()
	surv_ev.id = "surv-ev"; surv_ev.role_id = "evader"; surv_ev.team_id = 0
	surv_ev.s = 38.0; surv_ev.lateral = 3.2; surv_ev.speed = 26.0
	var surv_pack: Array = [surv_cop, surv_ev]
	var surv_sp := SpatialIndex.build_track_spatial_index(surv_pack)
	var surv_inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(surv_cop, surv_c, surv_pack, 1.0 / 60.0, surv_sp, surv_inp)
	assert_fn.call(
		surv_inp.steer < -0.1,
		"AiTactics steers away from right open_edge cutout even while pursuing target on right (steer=%.3f)" % surv_inp.steer
	)

	# 10. Pursuit standings HUD excludes non-eliminable police from aliveCount / totalCount.
	var sd := ShowDirector.new()
	sd.active_rule_set = BuiltinRuleSets.PursuitRuleSet.new()
	var hud_racers: Array[StartingGrid.GridRacerState] = []
	for i in range(6):
		var hr := StartingGrid.GridRacerState.new()
		hr.id = "hr-%d" % i
		hud_racers.append(hr)
	sd.active_rule_set.prepare_grid(hud_racers, surv_c, {})
	sd.racers.assign(hud_racers)
	var hud_payload := {}
	var hud_groups := {}
	sd.populate_hud_telemetry(hud_payload, hud_groups)
	assert_fn.call(
		int(hud_payload.get("totalCount", -1)) == 4 and int(hud_payload.get("aliveCount", -1)) == 4,
		"Pursuit HUD counts only the 4 evaders, excluding 2 cops (got %s/%s)" % [str(hud_payload.get("aliveCount")), str(hud_payload.get("totalCount"))]
	)
	hud_racers[0].eliminated = true
	sd.populate_hud_telemetry(hud_payload, hud_groups)
	assert_fn.call(
		int(hud_payload.get("totalCount", -1)) == 4 and int(hud_payload.get("aliveCount", -1)) == 3,
		"Pursuit HUD drops to 3/4 after 1 evader elimination (got %s/%s)" % [str(hud_payload.get("aliveCount")), str(hud_payload.get("totalCount"))]
	)

	# 11. Auto-mode braking cancels rubber band push so cars approaching hazards aren't thrust forward.
	var rb_inp := SimTypes.ControlInputData.new()
	rb_inp.drive_mode = "auto"
	rb_inp.brake = true
	var rb_scratch := RigidBody.PhysicsScratch.new()
	rb_scratch.gap_behind_leader = 40.0
	TrackPhysics._compute_rubber_band_and_min_speed(
		spd_r, flat_c.samples[0], rb_inp, [spd_r, surv_ev], 10.0, 0.0, 0.0, cfg_def, rb_scratch, null
	)
	assert_fn.call(
		rb_scratch.rubber_band_push == 0.0,
		"Auto-mode braking zeroes rubber_band_push completely (got %.2f)" % rb_scratch.rubber_band_push
	)

	# 12. WaterPhysics rejects sharp curve directly before a cutout for backup respawn.
	var crv_course := SimTypes.TrackCourseData.new()
	crv_course.total_length = 200.0
	crv_course.track_half_width = 4.2
	crv_course.track_width_meters = 8.4
	for k in range(101):
		var cs := SimTypes.TrackSampleData.new()
		cs.s = float(k) * 2.0
		cs.pos = Vector3(0.0, 4.0, cs.s)
		cs.tangent = Vector3(0.0, 0.0, 1.0)
		cs.normal = Vector3(0.0, 1.0, 0.0)
		cs.right = Vector3(-1.0, 0.0, 0.0)
		cs.half_width = 4.2
		cs.curvature_lateral = 0.025 if (cs.s >= 20.0 and cs.s <= 60.0) else 0.0
		crv_course.samples.append(cs)
	var crv_brk := SimTypes.TrackHazardData.new()
	crv_brk.kind = OpenEdgeHazard.KIND; crv_brk.side = -1; crv_brk.s_start = 35.0; crv_brk.s_end = 45.0
	crv_brk.lat_left = -4.2 - OpenEdgeHazard.OUTER_SAFE_BOUND; crv_brk.lat_right = -1.0; crv_brk.severity = 0.9
	crv_course.hazards.append(crv_brk)
	assert_fn.call(
		not WaterPhysics._has_safe_spawn_corridor(crv_course, 30.0),
		"_has_safe_spawn_corridor rejects sharp curve directly ahead of cutout"
	)


func _test_ai_racer_lines_and_overtaking(assert_fn: Callable) -> void:
	# 1. Corner apex carving: racer entering a curved turn from outside steers toward inside apex.
	var curve_c := SimTypes.TrackCourseData.new()
	curve_c.total_length = 240.0
	curve_c.track_half_width = 4.2
	curve_c.track_width_meters = 8.4
	curve_c.car_width_meters = TrackGeometry.BASE_CAR_WIDTH_M
	for k in range(121):
		var s := SimTypes.TrackSampleData.new()
		s.s = float(k) * 2.0
		s.pos = Vector3(0.0, 4.0, s.s)
		s.tangent = Vector3(0.0, 0.0, 1.0)
		s.normal = Vector3(0.0, 1.0, 0.0)
		s.right = Vector3(-1.0, 0.0, 0.0)
		s.half_width = 4.2
		s.curvature_lateral = 0.032 if (s.s >= 20.0 and s.s <= 90.0) else 0.0
		curve_c.samples.append(s)

	var apex_car := StartingGrid.GridRacerState.new()
	apex_car.id = "apex-car"; apex_car.role_id = "racer"
	apex_car.s = 30.0; apex_car.lateral = -2.2; apex_car.speed = 24.0
	apex_car.ai_skill = 0.96; apex_car.ai_preferred_line = 0.0
	var inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(apex_car, curve_c, [apex_car], 1.0 / 60.0, null, inp)
	assert_fn.call(
		inp.steer > 0.10,
		"AiRoleRacer steers toward inside right apex on right-hand curve (steer=%.3f)" % inp.steer
	)

	# 2. Slipstream -> committed overtake: faster racer behind slower blocker locks side & tucks.
	var flat_c := SimTypes.TrackCourseData.new()
	flat_c.total_length = 400.0
	flat_c.track_half_width = 4.2
	flat_c.track_width_meters = 8.4
	flat_c.car_width_meters = TrackGeometry.BASE_CAR_WIDTH_M
	for k in range(201):
		var s := SimTypes.TrackSampleData.new()
		s.s = float(k) * 2.0
		s.pos = Vector3(0.0, 4.0, s.s)
		s.tangent = Vector3(0.0, 0.0, 1.0)
		s.normal = Vector3(0.0, 1.0, 0.0)
		s.right = Vector3(-1.0, 0.0, 0.0)
		s.half_width = 4.2
		flat_c.samples.append(s)

	var chaser := StartingGrid.GridRacerState.new()
	chaser.id = "chaser"; chaser.role_id = "racer"
	chaser.s = 40.0; chaser.lateral = 0.0; chaser.speed = 26.0
	chaser.ai_aggression = 0.7; chaser.ai_preferred_line = 0.0
	var slow := StartingGrid.GridRacerState.new()
	slow.id = "slow"; slow.role_id = "racer"
	slow.s = 45.0; slow.lateral = 0.0; slow.speed = 21.0
	var pass_pack: Array = [chaser, slow]
	var pass_sp := SpatialIndex.build_track_spatial_index(pass_pack)
	AiTactics.compute_input_into(chaser, flat_c, pass_pack, 1.0 / 60.0, pass_sp, inp)
	assert_fn.call(
		chaser.ai_overtake_side != 0 and chaser.ai_overtake_commit_timer > 0.0 and inp.tuck and absf(inp.steer) > 0.1,
		"AiRoleRacer commits to overtake side with hysteresis and tucks (side=%d t=%.2f steer=%.3f)" % [chaser.ai_overtake_side, chaser.ai_overtake_commit_timer, inp.steer]
	)

	# 3. Side-by-side racing room: two overlapped racers hold space without steering into each other.
	var left_r := StartingGrid.GridRacerState.new()
	left_r.id = "left-r"; left_r.role_id = "racer"
	left_r.s = 60.0; left_r.lateral = -0.45; left_r.speed = 24.0
	left_r.ai_preferred_line = 0.8 # wants right, but right_r is alongside
	var right_r := StartingGrid.GridRacerState.new()
	right_r.id = "right-r"; right_r.role_id = "racer"
	right_r.s = 60.4; right_r.lateral = 0.45; right_r.speed = 24.0
	right_r.ai_preferred_line = -0.8 # wants left, but left_r is alongside
	var sbs_pack: Array = [left_r, right_r]
	var sbs_sp := SpatialIndex.build_track_spatial_index(sbs_pack)
	var inp_l := SimTypes.ControlInputData.new()
	var inp_r := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(left_r, flat_c, sbs_pack, 1.0 / 60.0, sbs_sp, inp_l)
	AiTactics.compute_input_into(right_r, flat_c, sbs_pack, 1.0 / 60.0, sbs_sp, inp_r)
	assert_fn.call(
		inp_l.steer <= 0.05 and inp_r.steer >= -0.05,
		"Side-by-side racers respect wheel-to-wheel room (steerL=%.3f steerR=%.3f)" % [inp_l.steer, inp_r.steer]
	)

	# 4. show-solo cleanliness: carves corners without triggering overtake commitment.
	var solo := StartingGrid.GridRacerState.new()
	solo.id = "solo-1"; solo.role_id = "show-solo"
	solo.s = 40.0; solo.lateral = 0.0; solo.speed = 26.0
	var solo_pack: Array = [solo, slow]
	AiTactics.compute_input_into(solo, flat_c, solo_pack, 1.0 / 60.0, SpatialIndex.build_track_spatial_index(solo_pack), inp)
	assert_fn.call(
		solo.ai_overtake_side == 0 and solo.ai_overtake_commit_timer == 0.0,
		"show-solo never commits to overtaking"
	)
	solo.s = 30.0; solo.lateral = -2.2
	AiTactics.compute_input_into(solo, curve_c, [solo], 1.0 / 60.0, null, inp)
	assert_fn.call(
		inp.steer > 0.05,
		"show-solo still carves smoothly toward inside apex (steer=%.3f)" % inp.steer
	)

	# 5. 6-car Pack Race simulation on clean flow track (12s) produces real spread & overtakes.
	var flow_cfg := TrackPresets.get_fallback_custom_track()
	flow_cfg.narrowings = 0
	flow_cfg.hazards = 0
	flow_cfg.length_meters = 520
	var flow_course := TrackGenerator.generate_course("flow", flow_cfg, 6, 70707, 0)
	var cfg := PhysicsConfig.sanitize_existing(PhysicsConfig.clone_config(PhysicsConfig.get_default_config()))
	cfg.prevent_fall_off_track = true
	var racers := StartingGrid.create_starting_grid(flow_course, CarPresets.default_player_car(), 6, true, DeterministicRng.new(70707))
	for r_base in racers:
		var gr := r_base as StartingGrid.GridRacerState
		gr.role_id = "racer"
		gr.waiting_to_start = false
	var sc := RigidBody.PhysicsScratch.new()
	var sp := SpatialIndex.create_track_spatial_index(16)
	var ai_inp := SimTypes.ControlInputData.new()
	var nans: int = 0
	var stalls: int = 0
	var falls: int = 0
	var lat_spread_sum: float = 0.0
	var lat_spread_n: int = 0
	var overtakes: int = 0
	var prev_s := PackedFloat32Array()
	prev_s.resize(racers.size())
	for i in range(racers.size()):
		prev_s[i] = racers[i].s
	const DT_SIM: float = 1.0 / 60.0
	for tick in range(60 * 12):
		var t: float = float(tick) * DT_SIM
		var grid: Array[StartingGrid.GridRacerState] = sc.sync_grid_racers(racers)
		sc.grid_ready = true
		sp = SpatialIndex.build_track_spatial_index(racers, sp, grid, 0.0)
		var min_lat: float = INF
		var max_lat: float = -INF
		for i in range(grid.size()):
			var gr := grid[i]
			if gr.finished:
				continue
			AiTactics.compute_input_into(gr, flow_course, racers, DT_SIM, sp, ai_inp)
			TrackPhysics.step_grid_racer_physics(gr, flow_course, ai_inp, racers, DT_SIM, t, true, cfg, sp, i, sc)
			if not is_finite(gr.s) or not is_finite(gr.lateral) or not is_finite(gr.speed):
				nans += 1
				continue
			if gr.in_ocean:
				falls += 1
			if tick > 120 and gr.speed < 2.5 and not gr.finished:
				stalls += 1
			min_lat = minf(min_lat, gr.lateral)
			max_lat = maxf(max_lat, gr.lateral)
		Collisions.resolve_pack_collisions(racers, cfg, sp, sc, null, null, null, null, flow_course)
		if is_finite(min_lat) and is_finite(max_lat):
			lat_spread_sum += (max_lat - min_lat)
			lat_spread_n += 1
		if tick > 0:
			for i in range(grid.size()):
				for j in range(i + 1, grid.size()):
					var pd: float = prev_s[i] - prev_s[j]
					var cd: float = grid[i].s - grid[j].s
					if (pd > 0.0 and cd < 0.0) or (pd < 0.0 and cd > 0.0):
						overtakes += 1
		for i in range(grid.size()):
			prev_s[i] = grid[i].s
		sc.grid_ready = false
	var mean_lat_spread: float = lat_spread_sum / float(lat_spread_n) if lat_spread_n > 0 else 0.0
	assert_fn.call(nans == 0, "6-car Pack Race has zero NaNs (got %d)" % nans)
	assert_fn.call(stalls == 0, "6-car Pack Race has zero stalls (got %d)" % stalls)
	assert_fn.call(falls == 0, "6-car clean Pack Race has zero falls (got %d)" % falls)
	assert_fn.call(mean_lat_spread > 1.2, "6-car Pack Race uses width naturally (mean_lat_spread=%.2fm)" % mean_lat_spread)
	assert_fn.call(overtakes >= 2, "6-car Pack Race generates real overtakes (got %d)" % overtakes)

	# 6. Hazard individuality: cautious driver spots hazards much earlier than aggressive driver
	#    and does not slam brakes 30m out from a hole.
	var haz_c := SimTypes.TrackCourseData.new()
	haz_c.total_length = 240.0
	haz_c.track_half_width = 4.2
	haz_c.track_width_meters = 8.4
	haz_c.car_width_meters = TrackGeometry.BASE_CAR_WIDTH_M
	for k in range(121):
		var hs := SimTypes.TrackSampleData.new()
		hs.s = float(k) * 2.0
		hs.pos = Vector3(0.0, 4.0, hs.s)
		hs.tangent = Vector3(0.0, 0.0, 1.0)
		hs.normal = Vector3(0.0, 1.0, 0.0)
		hs.right = Vector3(-1.0, 0.0, 0.0)
		hs.half_width = 4.2
		haz_c.samples.append(hs)
	var mid_h := SimTypes.TrackHazardData.new()
	mid_h.kind = OpenEdgeHazard.KIND; mid_h.side = 1; mid_h.s_start = 60.0; mid_h.s_end = 70.0
	mid_h.lat_left = 4.02; mid_h.lat_right = 4.2 + OpenEdgeHazard.OUTER_SAFE_BOUND; mid_h.severity = 0.9
	haz_c.hazards.append(mid_h)
	var cautious := StartingGrid.GridRacerState.new()
	cautious.id = "cautious"; cautious.role_id = "racer"
	cautious.s = 30.0; cautious.lateral = 3.8; cautious.speed = 24.0
	cautious.ai_aggression = 0.10; cautious.ai_skill = 0.99
	var agg := StartingGrid.GridRacerState.new()
	agg.id = "agg"; agg.role_id = "racer"
	agg.s = 30.0; agg.lateral = 3.8; agg.speed = 24.0
	agg.ai_aggression = 0.95; agg.ai_skill = 0.90
	var ctx_c := AiContext.new()
	var ctx_a := AiContext.new()
	ctx_c.populate(cautious, haz_c, [cautious], 1.0 / 60.0, null)
	ctx_a.populate(agg, haz_c, [agg], 1.0 / 60.0, null)
	assert_fn.call(
		ctx_c.look_dist > ctx_a.look_dist + 12.0,
		"Cautious driver spots hazards much earlier than aggressive driver (%.1fm vs %.1fm)" % [ctx_c.look_dist, ctx_a.look_dist]
	)
	AiTactics.compute_input_into(cautious, haz_c, [cautious], 1.0 / 60.0, null, inp)
	assert_fn.call(
		not inp.brake and absf(inp.steer) > 0.05,
		"Cautious driver glides smoothly around open_edge 30m ahead without slamming brakes (steer=%.3f brake=%s)" % [inp.steer, str(inp.brake)]
	)

	# 7. Live 6-car Pursuit on clean flow track (prevent_fall_off_track=true): real PITs, on-track busts, low allyHit.
	var pursuit_cfg := TrackPresets.get_fallback_custom_track()
	pursuit_cfg.narrowings = 0
	pursuit_cfg.hazards = 0
	pursuit_cfg.length_meters = 580
	var pursuit_course := TrackGenerator.generate_course("flow", pursuit_cfg, 6, 424242, 0)
	var p_phys := PhysicsConfig.sanitize_existing(PhysicsConfig.clone_config(PhysicsConfig.get_default_config()))
	p_phys.prevent_fall_off_track = true
	var p_rule := BuiltinRuleSets.PursuitRuleSet.new()
	var p_racers := StartingGrid.create_starting_grid(pursuit_course, CarPresets.default_player_car(), 6, true, DeterministicRng.new(424242))
	p_rule.prepare_grid(p_racers, pursuit_course, {})
	var p_sim := SimulationStep.new()
	var p_params := SimulationStep.SubStepParams.new()
	p_params.racers = p_racers
	p_params.course = pursuit_course
	p_params.physics_config = p_phys
	p_params.auto_pilot = true
	p_params.rule_set = p_rule
	p_params.rule_config = {}
	p_params.sub_dt = 1.0 / 120.0
	var cop_hits: int = 0
	var ally_close: int = 0
	for tick in range(120 * 16):
		p_params.race_time = float(tick + 1) * p_params.sub_dt
		p_sim.step_sub_step(p_params)
		for i in range(p_racers.size()):
			var gr := p_racers[i] as StartingGrid.GridRacerState
			if gr.just_takedown_impact > 1.2 or absf(gr.roll_offset) > 0.08:
				cop_hits += 1
		for i in range(p_racers.size()):
			var a := p_racers[i] as StartingGrid.GridRacerState
			if not RuleTypes.is_pursuer_role(a.role_id) or a.in_ocean or a.airborne:
				continue
			for j in range(i + 1, p_racers.size()):
				var b := p_racers[j] as StartingGrid.GridRacerState
				if not RuleTypes.are_pursuer_teammates(a, b) or b.in_ocean or b.airborne:
					continue
				if absf(a.s - b.s) < 1.8 and absf(a.lateral - b.lateral) < 0.72:
					ally_close += 1
	var busted_count: int = 0
	for i in range(p_racers.size()):
		var gr := p_racers[i] as StartingGrid.GridRacerState
		if gr.eliminated and gr.elimination_reason == "busted":
			busted_count += 1
	assert_fn.call(cop_hits >= 1, "Live Pursuit delivers powerful cop impacts and disbalance (got %d)" % cop_hits)
	assert_fn.call(busted_count >= 1, "Live Pursuit busts evaders on track without falling (got %d)" % busted_count)
	assert_fn.call(ally_close < 20, "Live Pursuit minimizes cop-on-cop overlaps (ally_close=%d)" % ally_close)

	# 8. Booster gate contesting: aggressive racer pulls toward unblocked booster, open_edge survival still wins.
	var bg_course := SimTypes.TrackCourseData.new()
	bg_course.total_length = 90.0
	bg_course.track_half_width = 3.5
	bg_course.track_width_meters = 7.0
	for k in range(46):
		var bs := SimTypes.TrackSampleData.new()
		bs.s = float(k) * 2.0
		bs.pos = Vector3(0.0, 6.0, bs.s)
		bs.tangent = Vector3(0.0, 0.0, 1.0)
		bs.normal = Vector3(0.0, 1.0, 0.0)
		bs.right = Vector3(-1.0, 0.0, 0.0)
		bs.half_width = 3.5
		bg_course.samples.append(bs)
	var b_hz := SimTypes.TrackHazardData.new()
	b_hz.kind = BoosterGateHazard.KIND
	b_hz.side = 1
	b_hz.s_start = 24.0
	b_hz.s_end = 29.2
	b_hz.lat_left = 1.9
	b_hz.lat_right = 3.45
	bg_course.hazards.append(b_hz)

	var bg_agg := StartingGrid.create_starting_grid(bg_course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	bg_agg.waiting_to_start = false
	bg_agg.role_id = "racer"
	bg_agg.s = 10.0
	bg_agg.speed = 22.0
	bg_agg.lateral = 1.6
	bg_agg.ai_aggression = 0.98
	var b_inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(bg_agg, bg_course, [bg_agg], 1.0 / 60.0, null, b_inp)
	assert_fn.call(
		b_inp.steer > 0.05 and b_inp.tuck,
		"Aggressive racer contests unblocked right booster_gate (steer=%.3f tuck=%s)" % [b_inp.steer, str(b_inp.tuck)]
	)

	var oe_hz := SimTypes.TrackHazardData.new()
	oe_hz.kind = OpenEdgeHazard.KIND
	oe_hz.side = 1
	oe_hz.s_start = 20.0
	oe_hz.s_end = 30.0
	oe_hz.lat_left = 2.0
	oe_hz.lat_right = 15.5
	bg_course.hazards.push_front(oe_hz)
	var s_inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(bg_agg, bg_course, [bg_agg], 1.0 / 60.0, null, s_inp)
	assert_fn.call(
		s_inp.steer <= 0.0,
		"Open-edge survival overrides booster contesting on blocked right lane (steer=%.3f)" % s_inp.steer
	)

	# 9. Oil slick routing: cautious driver steers onto dry lane, while open_edge survival still dominates.
	var oil_course := SimTypes.TrackCourseData.new()
	oil_course.total_length = 90.0
	oil_course.track_half_width = 3.5
	oil_course.track_width_meters = 7.0
	for k in range(46):
		var os := SimTypes.TrackSampleData.new()
		os.s = float(k) * 2.0
		os.pos = Vector3(0.0, 6.0, os.s)
		os.tangent = Vector3(0.0, 0.0, 1.0)
		os.normal = Vector3(0.0, 1.0, 0.0)
		os.right = Vector3(-1.0, 0.0, 0.0)
		os.half_width = 3.5
		oil_course.samples.append(os)
	var o_hz := SimTypes.TrackHazardData.new()
	o_hz.kind = OilSlickHazard.KIND
	o_hz.side = 0
	o_hz.s_start = 24.0
	o_hz.s_end = 30.0
	o_hz.lat_left = -0.8
	o_hz.lat_right = 1.6
	oil_course.hazards.append(o_hz)
	var oil_cautious := StartingGrid.create_starting_grid(oil_course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	oil_cautious.waiting_to_start = false
	oil_cautious.role_id = "racer"
	oil_cautious.s = 10.0
	oil_cautious.speed = 22.0
	oil_cautious.lateral = 0.0
	oil_cautious.ai_aggression = 0.05
	oil_cautious.ai_skill = 0.99
	var o_inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(oil_cautious, oil_course, [oil_cautious], 1.0 / 60.0, null, o_inp)
	assert_fn.call(
		absf(o_inp.steer) > 0.05,
		"Cautious driver routes around upcoming oil_slick onto dry lane (steer=%.3f)" % o_inp.steer
	)
	var oil_edge := SimTypes.TrackHazardData.new()
	oil_edge.kind = OpenEdgeHazard.KIND
	oil_edge.side = -1
	oil_edge.s_start = 20.0
	oil_edge.s_end = 32.0
	oil_edge.lat_left = -15.5
	oil_edge.lat_right = -1.0
	oil_course.hazards.push_front(oil_edge)
	var os_inp := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(oil_cautious, oil_course, [oil_cautious], 1.0 / 60.0, null, os_inp)
	assert_fn.call(
		os_inp.steer >= 0.0,
		"Open-edge survival overrides left oil_slick escape toward right side (steer=%.3f)" % os_inp.steer
	)

	# 10. Sweeper arrival-time gap splitting: two cars arriving half a period apart split opposite ways.
	var sw_course := SimTypes.TrackCourseData.new()
	sw_course.total_length = 90.0
	sw_course.track_half_width = 3.5
	sw_course.track_width_meters = 7.0
	for k in range(46):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		sw_course.samples.append(ss)
	var sw_hz := SimTypes.TrackHazardData.new()
	sw_hz.kind = SweeperGateHazard.KIND
	sw_hz.s_start = 30.0
	sw_hz.s_end = 31.15
	sw_hz.lat_left = -3.38
	sw_hz.lat_right = 3.38
	sw_hz.severity = 0.6
	sw_hz.phase = 0.0
	sw_course.hazards.append(sw_hz)

	var sw_racer := StartingGrid.create_starting_grid(sw_course, CarPresets.default_player_car(), 1, false)[0] as StartingGrid.GridRacerState
	sw_racer.waiting_to_start = false
	sw_racer.role_id = "racer"
	sw_racer.s = 10.0
	sw_racer.speed = 20.0
	sw_racer.lateral = 0.0
	sw_racer.ai_skill = 1.0
	var sw_fr: float = SweeperGateHazard.get_freq(sw_hz)
	var travel_t: float = 20.0 / 20.0
	var sim_block_right: float = asin(0.35) / sw_fr - travel_t
	var sim_block_left: float = asin(-0.35) / sw_fr - travel_t
	var sw_inp_r := SimTypes.ControlInputData.new()
	var sw_inp_l := SimTypes.ControlInputData.new()
	AiTactics.compute_input_into(sw_racer, sw_course, [sw_racer], 1.0 / 60.0, null, sw_inp_r, sim_block_right)
	AiTactics.compute_input_into(sw_racer, sw_course, [sw_racer], 1.0 / 60.0, null, sw_inp_l, sim_block_left)
	assert_fn.call(
		sw_inp_r.steer < -0.05 and sw_inp_l.steer > 0.05,
		"Sweeper arrival-time prediction splits cars left/right (block_right=%.3f block_left=%.3f)" % [sw_inp_r.steer, sw_inp_l.steer]
	)


func _test_pack_catch_up_rule_defaults_and_modifiers(assert_fn: Callable) -> void:
	var cat := SceneCatalogLoader.load_catalog()
	var expected_defaults := {
		"race": true,
		"circuit": true,
		"pursuit": true,
		"show": false,
		"endless": false,
	}
	for ev_id in expected_defaults.keys():
		var expected: bool = expected_defaults[ev_id]
		var ev_meta := cat.get_event(ev_id)
		assert_fn.call(ev_meta != null, "Catalog defines event '%s'" % ev_id)
		if ev_meta != null:
			assert_fn.call(
				ev_meta.default_rule_config.get("packCatchUp", null) == expected,
				"Catalog event '%s' default_rule_config.packCatchUp == %s" % [ev_id, str(expected)]
			)
		var sc := SceneLoader.get_default_factory_scene(cat)
		sc.event_id = ev_id
		sc.rule_config = {}
		var resolved := SceneLoader.resolve_scene(sc, cat)
		assert_fn.call(
			resolved.rule_config.get("packCatchUp", null) == expected,
			"SceneLoader.resolve_scene resolves '%s' packCatchUp == %s" % [ev_id, str(expected)]
		)

	var chaos_lab: SceneTypes.SceneData = null
	for sc in SceneLoader.load_builtin_scenes():
		if sc != null and sc.id == "builtin-chaos-lab":
			chaos_lab = sc
			break
	assert_fn.call(chaos_lab != null, "Builtin scenes include 'builtin-chaos-lab'")
	if chaos_lab != null:
		assert_fn.call(
			chaos_lab.rule_config.get("packCatchUp", null) == false,
			"builtin-chaos-lab resolves rule_config.packCatchUp == false"
		)

	var rule := EventRuleSet.new()
	var normal_racer := StartingGrid.GridRacerState.new()
	normal_racer.id = "racer-1"
	normal_racer.team_id = 0
	var out_mod := RuleTypes.PhysicsModifierData.new()
	var ctx := RuleTypes.RuleTickContext.new()

	ctx.pack_catch_up = false
	ctx.rule_config = {}
	rule.resolve_racer_modifiers(normal_racer, ctx, out_mod)
	assert_fn.call(
		out_mod.rubber_band_scale == 0.0,
		"resolve_racer_modifiers sets rubber_band_scale=0.0 when ctx.pack_catch_up=false"
	)

	ctx.pack_catch_up = true
	ctx.rule_config = {"packCatchUp": false}
	rule.resolve_racer_modifiers(normal_racer, ctx, out_mod)
	assert_fn.call(
		out_mod.rubber_band_scale == 0.0,
		"resolve_racer_modifiers sets rubber_band_scale=0.0 when ctx.rule_config.packCatchUp=false"
	)

	ctx.pack_catch_up = true
	ctx.rule_config = {"packCatchUp": true}
	rule.resolve_racer_modifiers(normal_racer, ctx, out_mod)
	assert_fn.call(
		out_mod.rubber_band_scale > 0.0,
		"resolve_racer_modifiers preserves rubber_band_scale > 0.0 when packCatchUp=true (got %.2f)" % out_mod.rubber_band_scale
	)

	ctx.set_team_modifiers(0, PackedStringArray(["no-rubber-band"]))
	rule.resolve_racer_modifiers(normal_racer, ctx, out_mod)
	assert_fn.call(
		out_mod.rubber_band_scale == 0.0,
		"no-rubber-band modifier still forces rubber_band_scale=0.0 even when packCatchUp=true"
	)


func _test_show_side_lineup_drop_in_and_dpad_seam(assert_fn: Callable) -> void:
	# 1. Build a routed Backyard single-width water-chute course
	var bp := BackyardBlueprint.create()
	var chute_course := TrackRouter.build_routed_course(
		bp,
		"slide-run",
		1.4,
		202607,
		"",
		"",
		"",
		"",
		WaterSplashFinale.new().get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE),
		0,
		0,
		PackedStringArray(),
		"water-chute",
		0.36,
		0.72,
		95.0,
		140.0,
		"downhill",
		"water-splash"
	)
	var wide_course := TrackGenerator.resolve_course("speedway", "random", 31337, 1, 6, null)

	# Auto-selection of side-lineup on single width + explicit overrides
	assert_fn.call(
		StartingGrid.should_use_side_lineup(chute_course, {}),
		"side-lineup auto-selects on single-width water-chute track"
	)
	assert_fn.call(
		not StartingGrid.should_use_side_lineup(chute_course, {"staging": "centered-grid"}),
		"Explicit staging=centered-grid overrides single-width side-lineup auto-selection"
	)
	assert_fn.call(
		not StartingGrid.should_use_side_lineup(wide_course, {}),
		"Wide track defaults to centered-grid when staging is omitted"
	)
	assert_fn.call(
		StartingGrid.should_use_side_lineup(wide_course, {"staging": "side-lineup"}),
		"Explicit staging=side-lineup enables side-lineup on wide tracks"
	)

	# 2. 10-car side-lineup + auto drop-in on Backyard deck
	var show_rule := BuiltinRuleSets.ShowRuleSet.new()
	var scene := SceneLoader.get_default_factory_scene()
	scene.event_id = "show"
	scene.car_count = 10
	scene.rule_config = {
		"staggeredSolo": true,
		"packCatchUp": false,
		"staging": "side-lineup",
		"startState": "drop-in",
		"launchTrigger": "auto",
	}
	var racers := StartingGrid.create_starting_grid(
		chute_course,
		CarPresets.default_player_car(),
		10,
		true,
		DeterministicRng.new(202607),
		[],
		scene.physics
	)
	show_rule.prepare_grid(racers, chute_course, scene.rule_config)

	var s0 := TrackGeometry.sample_track_at_s(chute_course, StartingGrid.SHOW_LAUNCH_S_M)
	var mouth_center: Vector3 = s0.pos + s0.right * s0.width_offset
	var all_slots_clear: bool = true
	var all_on_deck: bool = true
	var min_pair_dist: float = INF
	for i in range(racers.size()):
		var gr := racers[i] as StartingGrid.GridRacerState
		assert_fn.call(gr.role_id == "show-solo", "Show racer %d gets show-solo role" % i)
		assert_fn.call(gr.has_side_lineup_slot, "Show racer %d assigned verified side-lineup slot" % i)
		if i > 0:
			assert_fn.call(gr.waiting_to_start, "Waiting car %d stays parked in side-lineup" % i)
			if absf(gr.pos.y - (BackyardBlueprint.DECK_TOP_Y + 0.04)) > 0.08:
				all_on_deck = false
			var probe := Vector3(gr.pos.x, BackyardBlueprint.DECK_TOP_Y + 0.42, gr.pos.z)
			if not bp.is_point_clear(probe, 0.35, 1.2):
				all_slots_clear = false
			var dist_mouth: float = Vector2(gr.pos.x - mouth_center.x, gr.pos.z - mouth_center.z).length()
			assert_fn.call(
				dist_mouth >= 2.0,
				"Parked car %d sits clearly beside chute mouth (dist=%.2fm)" % [i, dist_mouth]
			)
			for j in range(i + 1, racers.size()):
				var other := racers[j] as StartingGrid.GridRacerState
				min_pair_dist = minf(min_pair_dist, gr.pos.distance_to(other.pos))

	assert_fn.call(all_on_deck, "All 9 waiting cars rest flush on Backyard wooden deck (y=%.2f)" % (BackyardBlueprint.DECK_TOP_Y + 0.04))
	assert_fn.call(all_slots_clear, "All side-lineup car slots pass LocationSpatialBlueprint.is_point_clear()")
	assert_fn.call(min_pair_dist >= 1.15, "Waiting side-lineup cars have clean spacing without overlap (min=%.2fm)" % min_pair_dist)

	# 3. Auto drop-in (~1.2s hover/tilt reveal -> smooth zero-bounce release & glide)
	var r0 := racers[0] as StartingGrid.GridRacerState
	assert_fn.call(
		r0.waiting_to_start and r0.show_launch_phase == StartingGrid.SHOW_LAUNCH_DROP_IN,
		"Car 0 starts in SHOW_LAUNCH_DROP_IN hover reveal"
	)
	assert_fn.call(
		r0.pos.y > s0.pos.y + 0.50,
		"Car 0 hovers visibly above launch mouth during Beat 1 reveal (y=%.2f vs mouth=%.2f)" % [r0.pos.y, s0.pos.y]
	)

	var ctx := RuleTypes.RuleTickContext.new()
	ctx.racers = racers
	ctx.course = chute_course
	ctx.rule_config = scene.rule_config
	ctx.dt = 1.0 / 60.0
	show_rule.bind_context(ctx)

	var saw_tilt_during_hover: bool = false
	for _f in range(35): # ~0.58s into hover showcase
		show_rule.step_pacing(ctx)
		if absf(r0.pitch_offset) + absf(r0.roll_offset) + absf(r0.yaw_offset) > 0.06:
			saw_tilt_during_hover = true
	assert_fn.call(saw_tilt_during_hover, "drop-in animates playful hover/tilt showcase before dropping")
	assert_fn.call(
		r0.waiting_to_start and r0.show_launch_phase == StartingGrid.SHOW_LAUNCH_DROP_IN,
		"Car 0 remains in drop-in showcase at t=0.58s"
	)

	for _f in range(45): # total ~1.33s > DROP_IN_TOTAL_SEC (1.20s)
		show_rule.step_pacing(ctx)
	assert_fn.call(
		not r0.waiting_to_start and r0.show_launch_phase == StartingGrid.SHOW_LAUNCH_NONE,
		"Car 0 releases cleanly after ~1.2s drop-in reveal"
	)
	assert_fn.call(
		not r0.airborne and absf(r0.normal_vel) < 1e-4 and absf(r0.lateral) < 0.05 and r0.speed >= 5.0,
		"Car 0 touches down with zero bounce-out (air=%s nv=%.3f lat=%.3f spd=%.2f)" % [str(r0.airborne), r0.normal_vel, r0.lateral, r0.speed]
	)

	# Run 1.5s of 120 Hz SimulationStep to verify clean chute glide without bounce-out or rim snag
	var sim := SimulationStep.new()
	var sp := SimulationStep.SubStepParams.new()
	sp.sub_dt = 1.0 / 120.0
	sp.racers = racers
	sp.course = chute_course
	sp.physics_config = scene.physics
	sp.auto_pilot = true
	sp.is_show_mode = true
	sp.show_active_index = 0
	sp.rule_set = show_rule
	sp.rule_ctx = ctx
	sp.rule_config = scene.rule_config
	var bounced_out: bool = false
	for tick in range(180):
		sp.race_time = float(tick + 1) * sp.sub_dt
		sim.step_sub_step(sp)
		if r0.outside_barrier or r0.in_ocean or not is_finite(r0.s) or absf(r0.lateral) > chute_course.track_half_width + 0.05:
			bounced_out = true
			break
	assert_fn.call(
		not bounced_out and r0.s > 12.0,
		"Car 0 glides cleanly down water-chute after drop-in with zero bounce-out (s=%.2fm)" % r0.s
	)

	# 4. launchTrigger="manual" + cycle_next_car(delta) + trigger_next_launch() D-pad seam
	var manual_rule := BuiltinRuleSets.ShowRuleSet.new()
	var manual_cfg := {
		"staging": "side-lineup",
		"startState": "drop-in",
		"launchTrigger": "manual",
	}
	var m_racers := StartingGrid.create_starting_grid(
		chute_course,
		CarPresets.default_player_car(),
		6,
		true,
		DeterministicRng.new(777),
		[],
		scene.physics
	)
	manual_rule.prepare_grid(m_racers, chute_course, manual_cfg)
	var m_ctx := RuleTypes.RuleTickContext.new()
	m_ctx.racers = m_racers
	m_ctx.course = chute_course
	m_ctx.rule_config = manual_cfg
	m_ctx.dt = 1.0 / 60.0
	manual_rule.bind_context(m_ctx)

	var m0 := m_racers[0] as StartingGrid.GridRacerState
	for _f in range(150): # 2.5s idle hold
		manual_rule.step_pacing(m_ctx)
	assert_fn.call(
		m0.waiting_to_start and m0.show_launch_phase == StartingGrid.SHOW_LAUNCH_AWAITING and m_ctx.show_car_elapsed == 0.0,
		"launchTrigger=manual holds car 0 playfully idling in SHOW_LAUNCH_AWAITING"
	)

	# Cycle forward (+1): car 0 returns to deck slot, car 1 hops to launch mouth
	manual_rule.cycle_next_car(1)
	var m1 := m_racers[1] as StartingGrid.GridRacerState
	assert_fn.call(
		m_ctx.show_active_index == 1 and m_ctx.active_show_car == m1 and m_ctx.focus_car == m1,
		"cycle_next_car(+1) promotes car 1 into active launch preview slot"
	)
	assert_fn.call(
		m0.pos.distance_to(m0.side_lineup_pos) < 0.01 and m0.show_launch_phase == StartingGrid.SHOW_LAUNCH_NONE,
		"cycle_next_car(+1) returns car 0 cleanly to its side-lineup parking slot"
	)
	assert_fn.call(
		m1.show_launch_phase == StartingGrid.SHOW_LAUNCH_AWAITING and m1.pos.y > s0.pos.y + 0.45,
		"cycle_next_car(+1) places car 1 hovering at launch mouth"
	)

	# Cycle backward (-2) wrapping modulo waiting cars: 1 -> 0 -> 5
	manual_rule.cycle_next_car(-2)
	var m5 := m_racers[5] as StartingGrid.GridRacerState
	assert_fn.call(
		m_ctx.show_active_index == 5 and m_ctx.active_show_car == m5,
		"cycle_next_car(-2) wraps cleanly backward to car 5"
	)
	assert_fn.call(
		m1.pos.distance_to(m1.side_lineup_pos) < 0.01 and m5.show_launch_phase == StartingGrid.SHOW_LAUNCH_AWAITING,
		"cycle_next_car(-2) parks car 1 back in lineup and poises car 5 at launch mouth"
	)

	# Trigger manual launch -> transitions into drop-in, second call returns false, cycle mid-drop is ignored
	var launched_first: bool = manual_rule.trigger_next_launch()
	var launched_second: bool = manual_rule.trigger_next_launch()
	assert_fn.call(launched_first, "trigger_next_launch() returns true from SHOW_LAUNCH_AWAITING")
	assert_fn.call(not launched_second, "trigger_next_launch() returns false when already dropping")
	assert_fn.call(m5.show_launch_phase == StartingGrid.SHOW_LAUNCH_DROP_IN, "trigger_next_launch() starts drop-in reveal")
	manual_rule.cycle_next_car(1)
	assert_fn.call(m_ctx.show_active_index == 5, "cycle_next_car() is ignored once drop-in has begun")

	# Finish drop-in and verify next waiting car wraps cleanly back to car 0
	for _f in range(80):
		manual_rule.step_pacing(m_ctx)
	assert_fn.call(not m5.waiting_to_start, "Manually triggered car 5 releases cleanly after drop-in")
	assert_fn.call(
		BuiltinRuleSets.ShowRuleSet.find_next_waiting_index(m_racers, 5) == 0,
		"find_next_waiting_index wraps cleanly to car 0 after cycled car 5 launches"
	)


