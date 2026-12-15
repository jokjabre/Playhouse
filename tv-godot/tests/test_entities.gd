class_name TestEntities extends RefCounted


func _make_synthetic_course() -> SimTypes.TrackCourseData:
	var course := SimTypes.TrackCourseData.new()
	course.id = "synthetic-test-course"
	course.name = "Synthetic Test Course"
	course.total_length = 100.0
	course.track_half_width = 3.5
	course.track_lanes = 5
	course.start_gate_s = 12.6
	course.seed = 42

	var samples: Array[SimTypes.TrackSampleData] = []
	for i in range(51):
		var s_val := float(i) * 2.0
		var smp := SimTypes.TrackSampleData.new()
		smp.s = s_val
		smp.pos = Vector3(0.0, 10.0, -s_val)
		smp.tangent = Vector3(0.0, 0.0, -1.0)
		smp.normal = Vector3.UP
		smp.right = Vector3.RIGHT
		smp.half_width = 3.5
		smp.segment_index = 0
		samples.append(smp)
	course.samples = samples
	return course


func run_tests(assert_fn: Callable) -> void:
	# 1. All 6 built-in fleets resolve 1..16 cars cleanly and clamp 25 -> 16
	var built_in_fleets := FleetPresets.get_fleet_presets()
	assert_fn.call(built_in_fleets.size() == 6, "FleetPresets defines all 6 built-in fleets")

	var player_car := CarPresets.default_player_car()
	var empty_slots: Array[PresetTypes.CustomFleetSlotData] = []

	for fleet in built_in_fleets:
		for count in [1, 6, 12, 16]:
			var roster := FleetPresets.resolve_fleet_roster(fleet.id, count, empty_slots, player_car, false)
			assert_fn.call(roster.size() == count, "Fleet %s resolves %d cars" % [fleet.id, count])
		var clamped := FleetPresets.resolve_fleet_roster(fleet.id, 25, empty_slots, player_car, false)
		assert_fn.call(clamped.size() == 16, "Fleet %s clamps 25 cars to 16" % fleet.id)

	# 2. Emergency fleets carry non-'none' lightbars and sirens
	for emergency_id in ["police-chase", "fire-rescue", "emergency-mix", "all-police"]:
		assert_fn.call(
			FleetPresets.fleet_has_emergency_vehicles(emergency_id, empty_slots),
			"Emergency fleet %s reports emergency vehicles" % emergency_id
		)
		var em_roster := FleetPresets.resolve_fleet_roster(emergency_id, 6, empty_slots, player_car, false)
		var has_active_gear := false
		for car in em_roster:
			if car.lightbar != "none" and car.siren_kind != "none":
				has_active_gear = true
				break
		assert_fn.call(has_active_gear, "Emergency fleet %s carries non-none lightbar and siren" % emergency_id)

	for non_emergency_id in ["rainbow", "muscle-monster"]:
		assert_fn.call(
			not FleetPresets.fleet_has_emergency_vehicles(non_emergency_id, empty_slots),
			"Non-emergency fleet %s reports has_sirens = false" % non_emergency_id
		)

	# 3. Custom fleet respects custom_fleet_slots and falls back to rainbow when empty
	var slot_a := PresetTypes.CustomFleetSlotData.new()
	slot_a.chassis = "police-cruiser"
	slot_a.paint_hex = "#111827"
	slot_a.accent_hex = "#FFFFFF"
	slot_a.livery = "police"
	slot_a.lightbar = "police-rb"
	slot_a.siren_kind = "police"
	slot_a.name = "Chief 1"

	var slot_b := PresetTypes.CustomFleetSlotData.new()
	slot_b.chassis = "fire-truck"
	slot_b.paint_hex = "#DC2626"
	slot_b.accent_hex = "#FACC15"
	slot_b.livery = "fire-rescue"
	slot_b.lightbar = "fire-red"
	slot_b.siren_kind = "fire"
	slot_b.name = "Engine 2"

	var custom_slots: Array[PresetTypes.CustomFleetSlotData] = [slot_a, slot_b]
	var custom_roster := FleetPresets.resolve_fleet_roster("custom", 4, custom_slots, player_car, false)
	assert_fn.call(custom_roster.size() == 4, "Custom fleet expands to car_count 4")
	assert_fn.call(custom_roster[0].chassis == "police-cruiser", "Custom slot 0 chassis matches")
	assert_fn.call(custom_roster[1].chassis == "fire-truck", "Custom slot 1 chassis matches")
	assert_fn.call(custom_roster[2].chassis == "police-cruiser", "Custom slot 2 cycles back to slot 0")
	assert_fn.call(custom_roster[0].name == "Chief 1", "Custom slot 0 preserves name")
	assert_fn.call(FleetPresets.fleet_has_emergency_vehicles("custom", custom_slots), "Custom fleet detects emergency slots")

	var fallback_roster := FleetPresets.resolve_fleet_roster("custom", 3, empty_slots, player_car, false)
	assert_fn.call(fallback_roster.size() == 3, "Empty custom fleet resolves fallback count 3")
	assert_fn.call(
		fallback_roster[0].chassis == built_in_fleets[0].cars[0].chassis,
		"Empty custom fleet falls back to rainbow"
	)
	assert_fn.call(not FleetPresets.fleet_has_emergency_vehicles("custom", empty_slots), "Empty custom fleet has no emergency vehicles")

	# 4. CarSpec derives positive finite values for all 7 chassis and 4 wheel types
	assert_fn.call(DomainTypes.CHASSIS_IDS.size() == 7, "DomainTypes defines 7 chassis IDs")
	var physics_cfg := PresetTypes.PhysicsConfigData.new()
	for chassis in DomainTypes.CHASSIS_IDS:
		for wheel in CarPresets.WHEEL_IDS:
			var custom := CarPresets.clone_customization(player_car)
			custom.chassis = chassis
			custom.wheels = wheel
			var spec := CarSpec.derive_car_physics_spec(custom, physics_cfg)
			var vals := [
				spec.mass,
				spec.rolling_coeff,
				spec.drag_coeff,
				spec.downforce_coeff,
				spec.lateral_grip,
				spec.booster_efficiency,
			]
			for v in vals:
				assert_fn.call(
					is_finite(v) and v > 0.0,
					"CarSpec positive finite value for %s/%s" % [chassis, wheel]
				)

	# 5. StartingGrid race mode and explicit roster preservation
	var course := _make_synthetic_course()
	var rng := DeterministicRng.new(42)

	var race_preset := PresetTypes.ShowPresetData.new()
	race_preset.fleet_id = "emergency-mix"
	race_preset.car_count = 6
	race_preset.start_mode = "race"

	var race_grid := StartingGrid.build_starting_grid(course, race_preset, rng)
	assert_fn.call(race_grid.size() == 6, "build_starting_grid builds exact car_count for race mode")
	for i in range(race_grid.size()):
		var r := race_grid[i]
		assert_fn.call(r.s > 0.0 and r.s <= course.start_gate_s, "Racer %d starts before start gate" % i)
		assert_fn.call(not bool(r.get("waiting_to_start")), "Race mode racer %d is not waiting_to_start" % i)

	var explicit_roster := FleetPresets.resolve_fleet_roster("emergency-mix", 4, empty_slots, player_car, false)
	var explicit_grid := StartingGrid.create_starting_grid(course, player_car, 4, true, rng, explicit_roster, physics_cfg)
	assert_fn.call(explicit_grid.size() == 4, "Explicit roster grid builds 4 racers")
	for i in range(4):
		assert_fn.call(explicit_grid[i].customization.chassis == explicit_roster[i].chassis, "Grid %d preserves chassis" % i)
		assert_fn.call(explicit_grid[i].customization.lightbar == explicit_roster[i].lightbar, "Grid %d preserves lightbar" % i)
		assert_fn.call(explicit_grid[i].customization.siren_kind == explicit_roster[i].siren_kind, "Grid %d preserves siren_kind" % i)

	# 6. StartingGrid show mode staggered release
	var show_preset := PresetTypes.ShowPresetData.new()
	show_preset.fleet_id = "police-chase"
	show_preset.car_count = 4
	show_preset.start_mode = "show"

	var show_grid := StartingGrid.build_starting_grid(course, show_preset, DeterministicRng.new(77))
	assert_fn.call(show_grid.size() == 4, "Show mode grid builds 4 racers")
	assert_fn.call(not bool(show_grid[0].get("waiting_to_start")), "Show mode car 0 starts immediately")
	for i in range(1, show_grid.size()):
		assert_fn.call(bool(show_grid[i].get("waiting_to_start")), "Show mode car %d waits to start" % i)
		assert_fn.call(show_grid[i - 1].s >= show_grid[i].s - 1e-5, "Show mode front row precedes back row")

	StartingGrid.activate_show_car(show_grid[1])
	assert_fn.call(not bool(show_grid[1].get("waiting_to_start")), "activate_show_car releases waiting car")

	# 7. compute_standings ordering and RaceSnapshotData output
	var r0 := race_grid[0]
	var r1 := race_grid[1]
	var r2 := race_grid[2]
	r0.finished = true
	r0.finish_time = 14.5
	r1.finished = true
	r1.finish_time = 12.0
	r2.finished = false
	r2.s = 85.0
	for j in range(3, race_grid.size()):
		race_grid[j].finished = false
		race_grid[j].s = 40.0 - float(j)

	var snapshot := StartingGrid.compute_standings(race_grid, course)
	assert_fn.call(snapshot.total_racers == 6, "compute_standings reports total_racers = 6")
	assert_fn.call(snapshot.standings.size() == 6, "compute_standings includes all 6 standings entries")
	assert_fn.call(snapshot.standings[0]["id"] == r1.id, "Faster finished racer ranks 1st")
	assert_fn.call(snapshot.standings[1]["id"] == r0.id, "Slower finished racer ranks 2nd")
	assert_fn.call(snapshot.standings[2]["id"] == r2.id, "Leading unfinished racer ranks 3rd")
	assert_fn.call(snapshot.player_rank == 2, "Player rank reflects sorted position (2nd)")
