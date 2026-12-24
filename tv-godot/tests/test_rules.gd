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


