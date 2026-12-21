class_name TestEnvelopeResolver extends RefCounted
## Headless unit tests for v4 Universal Filter Grammar, EnvelopeResolver non-destructive
## coercion, Cast Group quota scaling (2..16), fluid fleet coercion (e.g. Santa Campers),
## and unified ShowRuleSet pacing.


func run_tests(assert_fn: Callable) -> void:
	_test_universal_filter_grammar(assert_fn)
	_test_cast_quota_scaling(assert_fn)
	_test_fluid_fleet_coercion_santa_vs_police(assert_fn)
	_test_non_destructive_envelope_coercion(assert_fn)
	_test_unified_show_rule_pacing(assert_fn)


func _test_universal_filter_grammar(assert_fn: Callable) -> void:
	assert_fn.call(EnvelopeResolver.matches_filter("any", "water-splash"), "'any' matches everything")
	assert_fn.call(EnvelopeResolver.matches_filter("sprint", "sprint"), "Exact string match succeeds")
	assert_fn.call(not EnvelopeResolver.matches_filter("sprint", "circuit"), "Exact string mismatch fails")
	assert_fn.call(EnvelopeResolver.matches_filter(["rolling", "flat"], "flat"), "Array membership match succeeds")
	assert_fn.call(not EnvelopeResolver.matches_filter(["rolling", "flat"], "downhill"), "Array membership mismatch fails")
	assert_fn.call(EnvelopeResolver.matches_filter("not [none]", "water-splash"), "Negation allows non-excluded ID")
	assert_fn.call(not EnvelopeResolver.matches_filter("not [none]", "none"), "Negation excludes listed ID")

	var flow_traits := PackedStringArray(["has-turns", "continuous-road", "high-speed"])
	var mixed_traits := PackedStringArray(["has-jumps", "has-loops", "has-turns", "has-gaps"])
	assert_fn.call(
		EnvelopeResolver.matches_filter("any(continuous-road)", "flow", flow_traits),
		"Trait filter matches flow"
	)
	assert_fn.call(
		not EnvelopeResolver.matches_filter("any(continuous-road)", "mixed", mixed_traits),
		"Trait filter rejects mixed"
	)
	assert_fn.call(
		EnvelopeResolver.matches_filter("any(continuous-road, high-speed)", "flow", flow_traits),
		"Multi-trait filter requires all listed traits"
	)

	var width_order := PackedStringArray(["single", "narrow", "medium", "wide"])
	assert_fn.call(
		not EnvelopeResolver.matches_filter("narrow..", "single", PackedStringArray(), width_order),
		"Ordered range 'narrow..' rejects 'single'"
	)
	assert_fn.call(
		EnvelopeResolver.matches_filter("narrow..", "medium", PackedStringArray(), width_order),
		"Ordered range 'narrow..' accepts 'medium'"
	)
	assert_fn.call(EnvelopeResolver.matches_numeric_range("2..16", 6.0), "Numeric range accepts 6")
	assert_fn.call(not EnvelopeResolver.matches_numeric_range("2..16", 1.0), "Numeric range rejects 1")


func _test_cast_quota_scaling(assert_fn: Callable) -> void:
	# Fixed count + rest
	var fixed_groups := [
		{"id": "chasers", "visual": "any(police)", "quota": {"mode": "count", "value": 1}, "ai": "pursuer"},
		{"id": "runners", "visual": "any", "quota": {"mode": "rest"}, "ai": "evader"},
	]
	for total in [2, 4, 8, 12, 16]:
		var q := EnvelopeResolver.allocate_cast_quotas(fixed_groups, total)
		assert_fn.call(q[0] == 1 and q[1] == total - 1, "Fixed count=1 + rest sums to %d" % total)

	# Share + min + rest across 2..16 cars
	var share_groups := [
		{"id": "chasers", "visual": "any(police)", "quota": {"mode": "share", "min": 1, "share": 0.33}, "ai": "pursuer"},
		{"id": "runners", "visual": "any", "quota": {"mode": "rest"}, "ai": "evader"},
	]
	for total in [2, 3, 6, 8, 10, 12, 16]:
		var q := EnvelopeResolver.allocate_cast_quotas(share_groups, total)
		assert_fn.call(q.size() == 2, "Share groups allocate 2 quotas for total=%d" % total)
		assert_fn.call(q[0] >= 1, "Share min>=1 respected for total=%d (got %d)" % [total, q[0]])
		assert_fn.call(q[0] + q[1] == total, "Share + rest sum equals total=%d (got %d+%d)" % [total, q[0], q[1]])


func _test_fluid_fleet_coercion_santa_vs_police(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	var santa_fleet := FleetPresets.resolve_fleet_roster("christmas-campers", 6)
	var chase_groups := [
		{"id": "chasers", "visual": "any(police)", "quota": {"mode": "share", "min": 2, "share": 0.33}, "ai": "pursuer"},
		{"id": "runners", "visual": "any", "quota": {"mode": "rest"}, "ai": "evader"},
	]
	var alloc := EnvelopeResolver.build_fluid_cast_roster(santa_fleet, chase_groups, 6, catalog)
	assert_fn.call(alloc.roster.size() == 6, "Fluid cast allocation returns 6 cars")
	assert_fn.call(alloc.swapped_count == 2, "Only the 2 missing police slots are swapped from Santa Campers fleet")

	var police_count := 0
	var camper_count := 0
	for i in range(alloc.roster.size()):
		var car := alloc.roster[i]
		var asn := alloc.assignments[i]
		if asn.role_id == "pursuer":
			if car.chassis == "police-cruiser":
				police_count += 1
		elif asn.role_id == "evader":
			if car.chassis == "santa-camper":
				camper_count += 1
	assert_fn.call(police_count == 2, "Fluid coercion injected 2 authentic police-cruiser chasers")
	assert_fn.call(camper_count == 4, "Fluid coercion preserved 4 Santa Campers as runners")


func _test_non_destructive_envelope_coercion(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)

	# Show event with finish='none' coerces to 'water-splash' without mutating preset
	var show_preset := PresetLoader.get_default_factory_preset()
	show_preset.race_type_id = "show"
	show_preset.finish_type_id = "none"
	var res_show := EnvelopeResolver.resolve_round_envelope(show_preset, catalog, 10)
	assert_fn.call(res_show.finish_id == "water-splash", "show + finish=none coerces to water-splash")
	assert_fn.call(show_preset.finish_type_id == "none", "Envelope coercion does not mutate saved preset")

	# Circuit event with downhill + stunts + 1 lane coerces to valid circuit envelope
	var circ_preset := PresetLoader.get_default_factory_preset()
	circ_preset.race_type_id = "circuit"
	circ_preset.track_style_id = "stunts"
	circ_preset.custom_track.elevation_profile = "downhill"
	circ_preset.physics.track_lanes = 1
	circ_preset.car_count = 12
	var res_circ := EnvelopeResolver.resolve_round_envelope(circ_preset, catalog, 8)
	assert_fn.call(res_circ.track_style_id == "flow", "circuit coerces stunts -> flow")
	assert_fn.call(res_circ.elevation_profile in ["rolling", "flat"], "circuit coerces downhill -> rolling/flat")
	assert_fn.call(res_circ.track_lanes >= 2, "circuit coerces single lane -> >=2 lanes")
	assert_fn.call(res_circ.car_count == 8, "EnvelopeResolver enforces low-end quality cap of 8 cars")


func _test_unified_show_rule_pacing(assert_fn: Callable) -> void:
	var show_rule := BuiltinRuleSets.ShowRuleSet.new()
	var ctx := RuleTypes.RuleTickContext.new()
	var r0 := StartingGrid.GridRacerState.new()
	r0.id = "c0"
	var r1 := StartingGrid.GridRacerState.new()
	r1.id = "c1"
	r1.waiting_to_start = true
	ctx.racers = [r0, r1]

	ctx.show_active_index = 1
	ctx.show_panning_to_next = true
	ctx.show_pan_elapsed = 0.0
	ctx.dt = 0.6
	show_rule.step_pacing(ctx)
	assert_fn.call(ctx.show_panning_to_next, "ShowRuleSet stays panning before PAN_ARRIVAL_SEC")
	assert_fn.call(ctx.active_show_car == r1 and ctx.focus_car == r1, "ShowRuleSet tracks active_show_car and focus_car")

	ctx.dt = 0.6
	show_rule.step_pacing(ctx)
	assert_fn.call(not ctx.show_panning_to_next, "ShowRuleSet completes pan after PAN_ARRIVAL_SEC")
	assert_fn.call(not r1.waiting_to_start, "ShowRuleSet activates next waiting car on pan arrival")
