class_name TestGameplayBricks extends RefCounted
## Phase 4 (T-18) headless verification of start formations/states, takeoff pacing,
## all AI roles (including dormant pursuer/evader/drifter + overtaker/aggressive),
## composable physics modifiers, collision/OOB interactions, periodic eliminations,
## round-end conditions, scoring metrics, and all 5 focus modes.


func run_tests(assert_fn: Callable) -> void:
	_test_formations_and_start_states(assert_fn)
	_test_takeoff_schedulers(assert_fn)
	_test_ai_roles_sprint_and_circuit(assert_fn)
	_test_physics_modifiers(assert_fn)
	_test_interactions_ghost_spinout_takedown_oob(assert_fn)
	_test_periodic_elims_and_scoring(assert_fn)
	_test_round_ends_and_focus_modes(assert_fn)


func _test_formations_and_start_states(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("flow", null, 4, 1234, 0)
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 6

	var sf := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(1), null, 6)
	StartingGrid.apply_formation_and_start_state(sf, course, "single-file", "standing")
	var all_centered := true
	var ordered_s := true
	for i in range(sf.size()):
		if absf(sf[i].lateral) > 1e-4:
			all_centered = false
		if i > 0 and sf[i].s >= sf[i - 1].s:
			ordered_s = false
	assert_fn.call(all_centered and ordered_s, "single-file centers all cars in strictly descending s")

	var sr := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(2), null, 6)
	for i in range(sr.size()):
		(sr[i] as StartingGrid.GridRacerState).team_id = 0 if i < 3 else 1
	StartingGrid.apply_formation_and_start_state(sr, course, "split-rows", "rolling", 0.0, 0, 15.0)
	assert_fn.call(sr[0].s > sr[3].s, "split-rows places group A ahead of group B")
	assert_fn.call(absf(sr[0].speed - 15.0) < 1e-3 and not sr[0].airborne, "rolling start sets initial cruise speed")

	var hs := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(3), null, 4)
	for i in range(hs.size()):
		(hs[i] as StartingGrid.GridRacerState).team_id = 0 if i < 2 else 1
	StartingGrid.apply_formation_and_start_state(hs, course, "head-start", "drop-in", 18.0, 0, 14.0, 2.5)
	assert_fn.call(hs[0].s > hs[2].s + 10.0, "head-start spawns group A cleanly ahead of group B")
	var hs_smp := TrackGeometry.sample_track_at_s(course, hs[0].s)
	assert_fn.call(hs[0].airborne and hs[0].pos.y > hs_smp.pos.y + 1.5, "drop-in spawns elevated airborne racers")


func _test_takeoff_schedulers(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("flow", null, 4, 2222, 0)
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 4
	var rule := EventRuleSet.new()

	var staggered := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(4), null, 4)
	for i in range(staggered.size()):
		(staggered[i] as StartingGrid.GridRacerState).waiting_to_start = true
	var ctx := RuleTypes.RuleTickContext.new()
	ctx.racers = staggered
	ctx.takeoff_mode = "staggered"
	ctx.takeoff_param_sec = 0.5
	ctx.dt = 0.1
	rule.step_takeoff_scheduler(ctx)
	assert_fn.call(not (staggered[0] as StartingGrid.GridRacerState).waiting_to_start and (staggered[1] as StartingGrid.GridRacerState).waiting_to_start, "staggered releases car 0 immediately and holds car 1")
	ctx.dt = 0.55
	rule.step_takeoff_scheduler(ctx)
	assert_fn.call(not (staggered[1] as StartingGrid.GridRacerState).waiting_to_start and (staggered[2] as StartingGrid.GridRacerState).waiting_to_start, "staggered releases car 1 after interval")

	var waves := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(5), null, 4)
	for i in range(waves.size()):
		var g := waves[i] as StartingGrid.GridRacerState
		g.team_id = 0 if i < 2 else 1
		g.waiting_to_start = true
	ctx.reset_round_timers()
	ctx.racers = waves
	ctx.takeoff_mode = "waves"
	ctx.takeoff_param_sec = 1.0
	ctx.race_time = 0.2
	rule.step_takeoff_scheduler(ctx)
	assert_fn.call(not (waves[0] as StartingGrid.GridRacerState).waiting_to_start and (waves[2] as StartingGrid.GridRacerState).waiting_to_start, "waves launches team 0 immediately and holds team 1")
	ctx.race_time = 1.2
	rule.step_takeoff_scheduler(ctx)
	assert_fn.call(not (waves[2] as StartingGrid.GridRacerState).waiting_to_start, "waves launches team 1 after delay")


func _test_ai_roles_sprint_and_circuit(assert_fn: Callable) -> void:
	for role_id in ["neutral", "pursuer", "cop", "evader", "drifter", "overtaker", "aggressive"]:
		assert_fn.call(AiTactics.has_role(role_id), "AiTactics registers role '%s'" % role_id)

	var clean_cfg := TrackPresets.get_fallback_custom_track()
	clean_cfg.narrowings = 0
	clean_cfg.holes = 0
	clean_cfg.broken_track = 0
	var sprint := TrackGenerator.generate_course("twisty", clean_cfg, 5.6, 3333, 0)
	var circuit := TrackCircuitBuilder.build_circuit(OverSeaBlueprint.create(), "twisty", 5.6, 4444, "", "", "", "", false, null, 0.0, 0.0, "rolling", 0, 0, 0)
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 4
	var inp := SimTypes.ControlInputData.new()

	for c in [sprint, circuit]:
		var racers := StartingGrid.build_starting_grid(c, scene, DeterministicRng.new(6), null, 4)
		var g0 := racers[0] as StartingGrid.GridRacerState
		var g1 := racers[1] as StartingGrid.GridRacerState
		var g2 := racers[2] as StartingGrid.GridRacerState
		var g3 := racers[3] as StartingGrid.GridRacerState
		g0.role_id = "pursuer"; g0.team_id = 1; g0.s = 20.0; g0.lateral = -0.8; g0.speed = 18.0
		g1.role_id = "evader"; g1.team_id = 0; g1.s = 24.0; g1.lateral = -0.6; g1.speed = 18.0
		g2.role_id = "overtaker"; g2.team_id = 1; g2.s = 60.0; g2.lateral = -0.6; g2.speed = 20.0
		g3.role_id = "aggressive"; g3.team_id = 2; g3.s = 65.0; g3.lateral = -0.5; g3.speed = 18.0
		var idx := SpatialIndex.build_track_spatial_index(racers, null, [], c.total_length if c.is_closed_loop else 0.0)

		AiTactics.compute_input_into(g0, c, racers, 1.0 / 60.0, idx, inp)
		assert_fn.call(inp.tuck and inp.steer > 0.0, "pursuer tucks & steers toward opposing team target")
		AiTactics.compute_input_into(g1, c, racers, 1.0 / 60.0, idx, inp)
		assert_fn.call(inp.steer > 0.0, "evader steers away from nearby pursuer")
		AiTactics.compute_input_into(g2, c, racers, 1.0 / 60.0, idx, inp)
		assert_fn.call(inp.tuck and absf(inp.steer) > 0.05, "overtaker drafts and steers around blocker ahead")
		AiTactics.compute_input_into(g3, c, racers, 1.0 / 60.0, idx, inp)
		assert_fn.call(absf(inp.steer) > 0.05, "aggressive steers into nearby rival")

		g0.role_id = "drifter"
		AiTactics.compute_input_into(g0, c, racers, 1.0 / 60.0, idx, inp)
		assert_fn.call(is_finite(inp.steer), "drifter produces finite steer on %s" % c.topology)


func _test_physics_modifiers(assert_fn: Callable) -> void:
	var mod := RuleTypes.PhysicsModifierData.new()
	mod.apply_modifier_id("no-rubber-band")
	assert_fn.call(mod.rubber_band_scale == 0.0, "no-rubber-band zeroes rubber_band_scale")
	mod.apply_modifier_id("drift-slip")
	assert_fn.call(mod.lateral_grip_scale < 0.8 and mod.side_slide_override == 1.0, "drift-slip lowers grip & sets full slide")
	mod.reset()
	mod.apply_modifier_id("high-grip")
	assert_fn.call(mod.lateral_grip_scale > 1.3 and mod.side_slide_override < 0.2, "high-grip raises grip & minimizes slide")
	mod.apply_modifier_id("heavy-impact")
	assert_fn.call(mod.collision_impulse_scale > 1.5, "heavy-impact boosts collision impulse")
	mod.apply_modifier_id("speed-scale", 1.25)
	assert_fn.call(is_equal_approx(mod.speed_multiplier, 1.25), "speed-scale multiplies speed")
	mod.apply_modifier_id("loose-edges")
	assert_fn.call(mod.allow_rail_vault == 1 and mod.edge_avoidance_scale < 0.5, "loose-edges enables vaulting & trims edge avoidance")
	mod.apply_modifier_id("walled")
	assert_fn.call(mod.allow_rail_vault == 0, "walled forces barrier containment")


func _test_interactions_ghost_spinout_takedown_oob(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("flow", null, 4, 5555, 0)
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 2
	var racers := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(7), null, 2)
	var a := racers[0] as StartingGrid.GridRacerState
	var b := racers[1] as StartingGrid.GridRacerState
	a.s = 20.0; a.lateral = 0.0; a.speed = 22.0
	b.s = 20.5; b.lateral = 0.1; b.speed = 14.0

	var rule := EventRuleSet.new()
	var ctx := RuleTypes.RuleTickContext.new()
	ctx.racers = racers
	ctx.ghost_collisions = true
	Collisions.resolve_pack_collisions(racers, scene.physics, null, null, rule, ctx)
	assert_fn.call(is_equal_approx(a.speed, 22.0) and is_equal_approx(b.speed, 14.0), "ghost_collisions skips car-car pair impulse")

	ctx.ghost_collisions = false
	ctx.collision_mode = "spinout-on-hit"
	rule.on_racer_collision(a, b, 4.0, ctx)
	assert_fn.call(b.spin_out_timer > 0.5, "spinout-on-hit spins out slower impacted car")

	ctx.collision_mode = "takedown-on-hit"
	ctx.scoring_mode = "score"
	ctx.score_metric = "takedowns"
	rule.on_racer_collision(a, b, 5.0, ctx)
	assert_fn.call(b.eliminated and b.elimination_reason == "takedown" and is_equal_approx(a.rule_score, 1.0), "takedown-on-hit eliminates victim & awards attacker score")

	ctx.oob_mode = "eliminate"
	rule.on_racer_out_of_bounds(a, ctx)
	assert_fn.call(a.eliminated and a.elimination_reason == "oob", "eliminate OOB marks racer eliminated")
	assert_fn.call(is_equal_approx(SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC, 11.0), "SPLASHDOWN_SAFETY_CAP_SEC invariant preserved at 11.0")


func _test_periodic_elims_and_scoring(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("flow", null, 4, 6666, 0)
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 3
	var racers := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(8), null, 3)
	var r0 := racers[0] as StartingGrid.GridRacerState
	var r1 := racers[1] as StartingGrid.GridRacerState
	var r2 := racers[2] as StartingGrid.GridRacerState
	r0.total_s = 100.0; r0.lap = 1; r0.drift_intensity = 0.8; r0.airborne = true; r0.top_speed = 31.0
	r1.total_s = 60.0; r1.lap = 0
	r2.total_s = 20.0; r2.lap = 0

	var rule := EventRuleSet.new()
	var ctx := RuleTypes.RuleTickContext.new()
	ctx.racers = racers
	ctx.dt = 0.5
	ctx.periodic_elim_mode = "last-every"
	ctx.periodic_elim_grace_sec = 4.0
	ctx.periodic_elim_param_sec = 2.0
	ctx.race_time = 2.0
	rule.step_periodic_eliminations(ctx)
	assert_fn.call(not r2.eliminated, "last-every respects grace window")

	ctx.race_time = 5.0
	ctx.dt = 2.5
	rule.step_periodic_eliminations(ctx)
	assert_fn.call(r2.eliminated, "last-every eliminates trailing racer after grace + interval")

	ctx.periodic_elim_mode = "last-each-lap"
	rule.step_periodic_eliminations(ctx)
	assert_fn.call(r1.eliminated and not r0.eliminated, "last-each-lap eliminates trailing active racer on new lap")

	ctx.scoring_mode = "score"
	ctx.score_metric = "drift"
	ctx.dt = 0.5
	rule.step_scoring(ctx)
	assert_fn.call(r0.rule_score > 0.0, "score(drift) accumulates into rule_score")
	var pre_air := r0.rule_score
	ctx.score_metric = "airtime"
	rule.step_scoring(ctx)
	assert_fn.call(r0.rule_score > pre_air, "score(airtime) accumulates airborne duration")
	ctx.score_metric = "top-speed"
	rule.step_scoring(ctx)
	assert_fn.call(r0.rule_score >= 31.0, "score(top-speed) tracks peak speed")

	r1.rule_score = 999.0
	assert_fn.call(rule.compare_standings_for_mode(r1, r0, "score") < 0, "score comparator ranks higher rule_score first")
	assert_fn.call(rule.compare_standings_for_mode(r0, r1, "survival-order") < 0, "survival-order ranks active ahead of eliminated")


func _test_round_ends_and_focus_modes(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("flow", null, 4, 7777, 0)
	var scene := SceneLoader.get_default_factory_scene()
	scene.car_count = 3
	var racers := StartingGrid.build_starting_grid(course, scene, DeterministicRng.new(9), null, 3)
	var r0 := racers[0] as StartingGrid.GridRacerState
	var r1 := racers[1] as StartingGrid.GridRacerState
	var r2 := racers[2] as StartingGrid.GridRacerState
	r0.team_id = 0; r0.role_id = "pursuer"; r0.s = 50.0; r0.total_s = 50.0
	r1.team_id = 1; r1.s = 54.0; r1.total_s = 54.0; r1.rule_score = 20.0
	r2.team_id = 1; r2.s = 12.0; r2.total_s = 12.0

	var rule := EventRuleSet.new()
	var ctx := RuleTypes.RuleTickContext.new()
	ctx.racers = racers
	ctx.course = course

	# first-finishes waits for finish_settled (never freezes coasting racers)
	ctx.round_end_mode = "first-finishes"
	r0.finished = true; r0.finale_settled = false; r0.finale_free_body_active = false
	ctx.first_finisher_index = 0
	assert_fn.call(not rule.evaluate_round_end(ctx), "first-finishes waits until winner animation settles")
	r0.finale_settled = true
	assert_fn.call(rule.evaluate_round_end(ctx), "first-finishes ends once winner animation settles")

	# timer-expires & never
	ctx.round_end_mode = "timer-expires"; ctx.time_limit_sec = 30.0; ctx.race_time = 29.0
	assert_fn.call(not rule.evaluate_round_end(ctx), "timer-expires stays open before limit")
	ctx.race_time = 30.5
	assert_fn.call(rule.evaluate_round_end(ctx), "timer-expires ends at time limit")
	ctx.round_end_mode = "never"
	assert_fn.call(not rule.evaluate_round_end(ctx), "never round_end returns false")

	# group-resolved & last-standing
	ctx.round_end_mode = "group-resolved"; ctx.target_group_team_id = 1
	assert_fn.call(not rule.evaluate_round_end(ctx), "group-resolved waits for entire target group")
	r1.eliminated = true; r2.eliminated = true
	assert_fn.call(rule.evaluate_round_end(ctx), "group-resolved ends once target group resolved")
	ctx.round_end_mode = "last-standing"
	assert_fn.call(rule.evaluate_round_end(ctx), "last-standing ends when <=1 racer alive")

	# Focus modes (excluding eliminated/finished)
	r0.finished = false; r1.eliminated = false; r2.eliminated = false
	ctx.race_time = 1.0
	ctx.focus_mode = "bubble-last"
	assert_fn.call(rule.select_focus_racer(ctx) == r2, "bubble-last focuses trailing active racer")
	ctx.focus_mode = "action-leader"
	assert_fn.call(rule.select_focus_racer(ctx) == r1, "action-leader focuses highest rule_score active racer")
	ctx.focus_mode = "chase-pair"
	assert_fn.call(rule.select_focus_racer(ctx) == r0, "chase-pair anchors on pursuer closest to an opposing target")
	ctx.active_show_car = r0
	ctx.focus_mode = "active-solo"
	assert_fn.call(rule.select_focus_racer(ctx) == r0, "active-solo focuses active_show_car")
