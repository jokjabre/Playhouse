class_name TestEnvelopeResolver extends RefCounted
## Headless unit tests for v4 Universal Filter Grammar, EnvelopeResolver non-destructive
## coercion, Cast Group quota scaling (2..16), fluid fleet coercion (e.g. Santa Campers),
## and unified ShowRuleSet pacing.


func run_tests(assert_fn: Callable) -> void:
	_test_universal_filter_grammar(assert_fn)
	_test_cast_quota_scaling(assert_fn)
	_test_fluid_fleet_coercion_santa_vs_police(assert_fn)
	_test_preferred_role_pass0_and_open_race(assert_fn)
	_test_non_destructive_envelope_coercion(assert_fn)
	_test_unified_show_rule_pacing(assert_fn)
	_test_pursuit_envelope_resolution(assert_fn)
	_test_kids_bedroom_stage_and_builtin(assert_fn)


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
		{"id": "chasers", "visual": "any(police)", "quota": {"mode": "count", "count": 1}, "ai": "pursuer"},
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


func _test_preferred_role_pass0_and_open_race(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)

	# 1. Pursuit Pass 0: preferred_role claims matching group ai before visual matching, honoring quotas.
	var custom_scene := SceneLoader.get_default_factory_scene(catalog)
	custom_scene.event_id = "pursuit"
	custom_scene.fleet_id = "custom"
	custom_scene.car_count = 6
	var specs := [
		["police-cruiser", "evader"],
		["santa-camper", "pursuer"],
		["santa-camper", "cop"],
		["twin-mill", "auto"],
		["apex-proto", "pursuer"],
		["baja-gt", "auto"],
	]
	custom_scene.custom_fleet_slots.clear()
	for idx in range(specs.size()):
		var slot := SceneTypes.CustomFleetSlotData.new()
		slot.name = "Slot %d" % idx
		slot.chassis = specs[idx][0]
		slot.paint_hex = "#FF5500"
		slot.accent_hex = "#FFFFFF"
		slot.livery = "clean"
		slot.wheels = "chrome-5spoke"
		slot.emergency_gear = "none"
		slot.preferred_role = specs[idx][1]
		custom_scene.custom_fleet_slots.append(slot)

	var pursuit_res := EnvelopeResolver.resolve_round_envelope(custom_scene, catalog, 16)
	var p_alloc := pursuit_res.cast_allocation
	assert_fn.call(p_alloc.roster.size() == 6, "Pursuit preferred-role allocation returns 6 cars")
	assert_fn.call(p_alloc.swapped_count == 0, "Pass 0 prevents swapping campers claimed as pursuers")

	var pursuer_campers := 0
	var evader_cruisers := 0
	var total_pursuers := 0
	var total_evaders := 0
	for i in range(p_alloc.roster.size()):
		var car := p_alloc.roster[i]
		var asn := p_alloc.assignments[i]
		if asn.role_id == "pursuer":
			total_pursuers += 1
			if car.chassis == "santa-camper":
				pursuer_campers += 1
		elif asn.role_id == "evader":
			total_evaders += 1
			if car.chassis == "police-cruiser":
				evader_cruisers += 1
	assert_fn.call(total_pursuers == 2 and total_evaders == 4, "Pursuit quotas remain 4 evaders / 2 pursuers")
	assert_fn.call(pursuer_campers == 2, "Pass 0 assigned both pursuer/cop campers to police group")
	assert_fn.call(evader_cruisers == 1, "Pass 0 assigned police-cruiser with preferred_role='evader' to racers group")

	# 2. Standard open-role race preserves explicit preferred roles alongside 'auto'.
	var race_scene := SceneLoader.get_default_factory_scene(catalog)
	race_scene.event_id = "race"
	race_scene.fleet_id = "custom"
	race_scene.car_count = 5
	var race_roles := ["drifter", "aggressive", "overtaker", "racer", "auto"]
	race_scene.custom_fleet_slots.clear()
	for idx in range(race_roles.size()):
		var slot := SceneTypes.CustomFleetSlotData.new()
		slot.name = "Mix %d" % idx
		slot.chassis = "twin-mill"
		slot.paint_hex = "#35AEE0"
		slot.accent_hex = "#FFFFFF"
		slot.livery = "clean"
		slot.wheels = "chrome-5spoke"
		slot.emergency_gear = "none"
		slot.preferred_role = race_roles[idx]
		race_scene.custom_fleet_slots.append(slot)

	var race_res := EnvelopeResolver.resolve_round_envelope(race_scene, catalog, 16)
	var r_alloc := race_res.cast_allocation
	assert_fn.call(r_alloc.assignments.size() == 5, "Open race allocation returns 5 assignments")
	assert_fn.call(r_alloc.assignments[0].role_id == "drifter", "Open race preserves 'drifter'")
	assert_fn.call(r_alloc.assignments[1].role_id == "aggressive", "Open race preserves 'aggressive'")
	assert_fn.call(r_alloc.assignments[2].role_id == "overtaker", "Open race preserves 'overtaker'")
	assert_fn.call(r_alloc.assignments[3].role_id == "racer", "Open race preserves 'racer'")
	assert_fn.call(r_alloc.assignments[4].role_id == "neutral", "Open race keeps event default 'neutral' for 'auto'")


func _test_non_destructive_envelope_coercion(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)

	# Show event with finale='none' coerces to 'water-splash' without mutating scene
	var show_scene := SceneLoader.get_default_factory_scene()
	show_scene.event_id = "show"
	show_scene.finale_id = "none"
	var res_show := EnvelopeResolver.resolve_round_envelope(show_scene, catalog, 10)
	assert_fn.call(res_show.finale_id == "water-splash", "show + finale=none coerces to water-splash")
	assert_fn.call(show_scene.finale_id == "none", "Envelope coercion does not mutate saved scene")

	# Circuit event with downhill + stunts + 1.4m width coerces to valid circuit envelope
	var circ_scene := SceneLoader.get_default_factory_scene()
	circ_scene.event_id = "circuit"
	circ_scene.track_style_id = "stunts"
	circ_scene.custom_track.elevation_profile = "downhill"
	circ_scene.custom_track.width_meters = 1.4
	circ_scene.car_count = 12
	var res_circ := EnvelopeResolver.resolve_round_envelope(circ_scene, catalog, 8)
	assert_fn.call(res_circ.track_style_id == "flow", "circuit coerces stunts -> flow")
	assert_fn.call(res_circ.elevation_profile in ["rolling", "flat"], "circuit coerces downhill -> rolling/flat")
	assert_fn.call(res_circ.width_meters >= 2.8, "circuit coerces single-width 1.4m -> >=2.8m (got %.2f)" % res_circ.width_meters)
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


func _test_pursuit_envelope_resolution(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	assert_fn.call(catalog.has_event("pursuit"), "Catalog contains registered pursuit event")

	var pursuit_meta := catalog.get_event("pursuit")
	assert_fn.call(pursuit_meta.topology == "sprint", "Pursuit topology is sprint")
	assert_fn.call(pursuit_meta.cast_groups.size() == 2, "Pursuit defines 2 cast groups (racers & police)")

	# Coercion tests for pursuit fluid envelope
	var pursuit_scene := SceneLoader.get_default_factory_scene()
	pursuit_scene.event_id = "pursuit"
	pursuit_scene.custom_track.length_meters = 150.0
	pursuit_scene.custom_track.width_meters = 1.4
	pursuit_scene.car_count = 1
	pursuit_scene.finale_id = "none"

	var res := EnvelopeResolver.resolve_round_envelope(pursuit_scene, catalog, 16)
	assert_fn.call(res.event_id == "pursuit", "Resolved envelope preserves pursuit event_id")
	assert_fn.call(res.topology == "sprint", "Resolved topology is sprint")
	assert_fn.call(res.length_bucket_id in ["long", "marathon"], "Pursuit coerces short length to long.. (got %s)" % res.length_bucket_id)
	assert_fn.call(res.length_meters >= 440.0, "Pursuit length_meters >= 440m (got %.1f)" % res.length_meters)
	assert_fn.call(res.width_meters >= 5.0, "Pursuit coerces single-width 1.4m to medium.. (>=5.0m, got %.2f)" % res.width_meters)
	assert_fn.call(res.car_count >= 3, "Pursuit coerces 1 car to 3..16 (got %d)" % res.car_count)
	assert_fn.call(res.finale_id != "none", "Pursuit coerces finale=none to valid finale (got %s)" % res.finale_id)

	# Quota scaling tests with pursuit cast_groups
	var quotas_3 := EnvelopeResolver.allocate_cast_quotas(pursuit_meta.cast_groups, 3)
	assert_fn.call(quotas_3[0] == 2 and quotas_3[1] == 1, "Pursuit cast quota 3 cars: 2 racers, 1 police")
	var quotas_6 := EnvelopeResolver.allocate_cast_quotas(pursuit_meta.cast_groups, 6)
	assert_fn.call(quotas_6[0] == 4 and quotas_6[1] == 2, "Pursuit cast quota 6 cars: 4 racers, 2 police")
	var quotas_8 := EnvelopeResolver.allocate_cast_quotas(pursuit_meta.cast_groups, 8)
	assert_fn.call(quotas_8[0] == 6 and quotas_8[1] == 2, "Pursuit cast quota 8 cars: 6 racers, 2 police")
	var quotas_16 := EnvelopeResolver.allocate_cast_quotas(pursuit_meta.cast_groups, 16)
	assert_fn.call(quotas_16[0] == 11 and quotas_16[1] == 5, "Pursuit cast quota 16 cars: 11 racers, 5 police")


func _test_kids_bedroom_stage_and_builtin(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog(SceneCatalogLoader.DEFAULT_CATALOG_PATH, false)
	assert_fn.call(catalog.has_stage("kids-bedroom"), "Catalog contains kids-bedroom stage")

	var bedroom := catalog.get_stage("kids-bedroom")
	assert_fn.call(bedroom != null and bedroom.id == "kids-bedroom", "get_stage returns kids-bedroom")
	assert_fn.call(bedroom.category == "enclosed", "kids-bedroom category is enclosed")
	assert_fn.call(bedroom.max_width == "wide", "kids-bedroom max_width is wide")
	for cap in ["indoor", "ceiling", "aperture-lit", "under-obstacle", "collector-shelf"]:
		assert_fn.call(bedroom.has_capability(cap), "kids-bedroom has capability %s" % cap)

	# Finale binding checks
	assert_fn.call(
		catalog.resolve_finale_binding("kids-bedroom", "shelf-slot") == "native",
		"shelf-slot binds natively on kids-bedroom"
	)
	assert_fn.call(
		catalog.resolve_finale_binding("over-sea", "shelf-slot") == "adaptive",
		"shelf-slot binds adaptively on over-sea"
	)
	assert_fn.call(
		catalog.resolve_finale_binding("kids-bedroom", "water-splash") == "adaptive",
		"water-splash binds adaptively on kids-bedroom"
	)

	# Event allowance checks: endless excluded, pursuit/circuit/race/show allowed
	assert_fn.call(
		not EnvelopeResolver.is_stage_allowed_for_event(bedroom, catalog.get_event("endless"), catalog),
		"endless event is excluded on kids-bedroom"
	)
	for event_id in ["pursuit", "circuit", "race", "show"]:
		assert_fn.call(
			EnvelopeResolver.is_stage_allowed_for_event(bedroom, catalog.get_event(event_id), catalog),
			"%s event is allowed on kids-bedroom" % event_id
		)

	# Endless event on kids-bedroom coerces stage -> over-sea
	var endless_scene := SceneLoader.get_default_factory_scene(catalog)
	endless_scene.stage_id = "kids-bedroom"
	endless_scene.event_id = "endless"
	endless_scene.finale_id = "none"
	var endless_env := EnvelopeResolver.resolve_scene_envelope(endless_scene, catalog, 16)
	assert_fn.call(endless_env.stage_id == "over-sea", "endless on kids-bedroom coerces stage to over-sea")

	# Mega width (14.0m) on kids-bedroom coerces to <= 12.6m (wide)
	var wide_scene := SceneLoader.get_default_factory_scene(catalog)
	wide_scene.stage_id = "kids-bedroom"
	wide_scene.event_id = "race"
	wide_scene.finale_id = "shelf-slot"
	wide_scene.custom_track.width_meters = 14.0
	var wide_env := EnvelopeResolver.resolve_scene_envelope(wide_scene, catalog, 16)
	assert_fn.call(wide_env.width_meters <= 12.6, "mega 14.0m on kids-bedroom coerces to <= 12.6m (got %.2f)" % wide_env.width_meters)
	assert_fn.call(wide_env.width_bucket_id == "wide", "mega 14.0m on kids-bedroom coerces to wide bucket (got %s)" % wide_env.width_bucket_id)

	# builtin-bedroom-shelf resolves with zero coercions
	var builtins := SceneLoader.load_builtin_scenes()
	var bedroom_builtin: SceneTypes.SceneData = null
	for sc in builtins:
		if sc != null and sc.id == "builtin-bedroom-shelf":
			bedroom_builtin = sc
			break
	assert_fn.call(bedroom_builtin != null, "builtin-bedroom-shelf exists in SceneLoader.load_builtin_scenes()")
	if bedroom_builtin != null:
		assert_fn.call(bedroom_builtin.stage_id == "kids-bedroom", "builtin-bedroom-shelf stage is kids-bedroom")
		assert_fn.call(bedroom_builtin.finale_id == "shelf-slot", "builtin-bedroom-shelf finale is shelf-slot")
		assert_fn.call(bedroom_builtin.coercions.is_empty(), "builtin-bedroom-shelf resolves with zero coercions")

