class_name TestTrack extends RefCounted


func run_tests(assert_fn: Callable) -> void:
	_test_presets_and_defaults(assert_fn)
	_test_determinism_across_styles(assert_fn)
	_test_canonical_style_invariants(assert_fn)
	_test_slide_run_and_water_chute_invariants(assert_fn)
	_test_marathon_elevation_and_widths(assert_fn)
	_test_endless_topology_routing(assert_fn)
	_test_circuit_styles_lengths_and_multilap(assert_fn)
	_test_orthonormal_frames_and_right_handed_parity(assert_fn)
	_test_sampling_and_world_point(assert_fn)
	_test_rail_geometry_and_chunks(assert_fn)
	_test_safety_barrier_skips_jump_gaps(assert_fn)
	_test_endless_stream_advance_and_prune(assert_fn)
	_test_circuit_smoothness_and_spur_weld(assert_fn)
	_test_road_narrowings_and_pack_traversal(assert_fn)
	_test_open_edge_hazards(assert_fn)
	_test_booster_gate_hazards(assert_fn)
	_test_oil_slick_hazards(assert_fn)
	_test_sweeper_gate_hazards(assert_fn)
	_test_open_and_endless_no_self_overlap(assert_fn)


func _test_presets_and_defaults(assert_fn: Callable) -> void:
	var presets := TrackPresets.get_course_presets()
	assert_fn.call(presets.size() == 7, "TrackPresets exposes 7 canonical styles (got %d)" % presets.size())

	var custom_defaults := TrackPresets.get_fallback_custom_track()
	assert_fn.call(custom_defaults.slopes == 6, "CustomTrackData default slopes == 6")
	assert_fn.call(custom_defaults.length_meters == 340, "CustomTrackData default length_meters == 340")
	assert_fn.call(TrackPresets.normalize_style_id("stunts") == "stunts", "Canonical style ID 'stunts' preserved")
	assert_fn.call(TrackPresets.normalize_style_id("mixed") == "mixed", "Canonical style ID 'mixed' preserved")
	assert_fn.call(TrackPresets.normalize_style_id("hill-jumps") == "hill-jumps", "Canonical style ID 'hill-jumps' preserved")
	assert_fn.call(TrackPresets.normalize_style_id("flow") == "flow", "Canonical style ID 'flow' preserved")
	assert_fn.call(TrackPresets.normalize_style_id("twisty") == "twisty", "Canonical style ID 'twisty' preserved")
	assert_fn.call(TrackPresets.normalize_style_id("highway") == "highway", "Canonical style ID 'highway' preserved")
	assert_fn.call(TrackPresets.normalize_style_id("slide-run") == "slide-run", "Canonical style ID 'slide-run' preserved")
	assert_fn.call(TrackPresets.normalize_style_id("unknown-style") == "mixed", "Unknown style falls back to mixed")


func _test_determinism_across_styles(assert_fn: Callable) -> void:
	var styles: Array[String] = ["mixed", "hill-jumps", "stunts", "flow", "twisty", "highway", "custom"]
	for style_id in styles:
		var custom_cfg := TrackPresets.get_fallback_custom_track()
		var c1 := TrackGenerator.generate_course(style_id, custom_cfg, 4, 517331)
		var c2 := TrackGenerator.generate_course(style_id, custom_cfg, 4, 517331)
		assert_fn.call(c1.total_length == c2.total_length, "Determinism total_length matches for %s" % style_id)
		assert_fn.call(c1.loop_count == c2.loop_count, "Determinism loop_count matches for %s" % style_id)
		assert_fn.call(c1.jump_count == c2.jump_count, "Determinism jump_count matches for %s" % style_id)
		assert_fn.call(c1.samples.size() == c2.samples.size(), "Determinism sample count matches for %s" % style_id)
		assert_fn.call(c1.splash_zone.center.is_equal_approx(c2.splash_zone.center), "Determinism splash_zone matches for %s" % style_id)

		if not c1.samples.is_empty():
			var mid_idx: int = c1.samples.size() >> 1
			var last_idx: int = c1.samples.size() - 1
			assert_fn.call(c1.samples[0].pos.is_equal_approx(c2.samples[0].pos), "Determinism start sample pos for %s" % style_id)
			assert_fn.call(c1.samples[mid_idx].pos.is_equal_approx(c2.samples[mid_idx].pos), "Determinism mid sample pos for %s" % style_id)
			assert_fn.call(c1.samples[last_idx].pos.is_equal_approx(c2.samples[last_idx].pos), "Determinism end sample pos for %s" % style_id)

	var diff_a := TrackGenerator.generate_course("mixed", null, 2, 104729)
	var diff_b := TrackGenerator.generate_course("mixed", null, 2, 229183)
	var last_a := diff_a.samples[diff_a.samples.size() - 1].pos
	var last_b := diff_b.samples[diff_b.samples.size() - 1].pos
	assert_fn.call(not last_a.is_equal_approx(last_b), "Different seeds produce distinct courses")


func _test_canonical_style_invariants(assert_fn: Callable) -> void:
	var seeds: Array[int] = [101, 229183, 517331, 90210]
	for seed_val in seeds:
		var hj := TrackGenerator.generate_course("hill-jumps", null, 4, seed_val)
		assert_fn.call(hj.loop_count == 0, "hill-jumps (seed %d) has 0 loops (got %d)" % [seed_val, hj.loop_count])

		for cont_style in ["flow", "twisty", "highway"]:
			var c := TrackGenerator.generate_course(cont_style, null, 4, seed_val)
			assert_fn.call(c.loop_count == 0, "%s (seed %d) has 0 loops" % [cont_style, seed_val])
			assert_fn.call(c.jump_count == 0, "%s (seed %d) has 0 gap jumps" % [cont_style, seed_val])

	var twisty := TrackGenerator.generate_course("twisty", null, 4, 424242)
	var max_lat_curv: float = 0.0
	for smp in twisty.samples:
		max_lat_curv = maxf(max_lat_curv, absf(smp.curvature_lateral))
	assert_fn.call(max_lat_curv > 0.04, "twisty produces sharp corner curvature (got %.4f)" % max_lat_curv)

	var highway := TrackGenerator.generate_course("highway", null, 4, 424242)
	var highway_has_floor := false
	for smp in highway.samples:
		if smp.stunt_floor_speed > 0.0 and smp.s < highway.total_length - 40.0:
			highway_has_floor = true
			break
	assert_fn.call(not highway_has_floor, "highway uses pure natural momentum without mid-course stunt floors")


func _test_slide_run_and_water_chute_invariants(assert_fn: Callable) -> void:
	var seeds: Array[int] = [101, 229183, 517331, 90210]
	for seed_val in seeds:
		var sr := TrackGenerator.generate_course("slide-run", null, 4.2, seed_val)
		assert_fn.call(sr.loop_count == 0, "slide-run (seed %d) has 0 loops" % seed_val)
		assert_fn.call(sr.jump_count == 0, "slide-run (seed %d) has 0 gap jumps" % seed_val)
		assert_fn.call(sr.samples[0].pos.y > sr.samples[sr.samples.size() - 1].pos.y, "slide-run (seed %d) descends downhill" % seed_val)

		# Water Chute suppresses loops, gaps, and hazards even on mixed + explicit loop request
		var wc := TrackGenerator.generate_course(
			"mixed", null, 4.2, seed_val, 3, "", "", "", "", null, "sprint", null,
			160.0, 220.0, "downhill", "water-chute", 0.55, 0.72
		)
		assert_fn.call(wc.track_type_id == "water-chute", "water-chute preserves track_type_id")
		assert_fn.call(wc.loop_count == 0, "water-chute suppresses loops even when explicitly requested")
		assert_fn.call(wc.jump_count == 0, "water-chute suppresses gap jumps")
		assert_fn.call(wc.hazards.is_empty(), "water-chute suppresses hazards")

	# Inner-trough width clamp >= carWidthMeters * 2.1 for half-pipe / water-chute across micro..giant cars
	for cw in [0.48, 0.72, 1.15, 1.55]:
		var chute := TrackGenerator.generate_course(
			"slide-run", null, 1.4, 777, 0, "", "", "", "", null, "sprint", null,
			140.0, 180.0, "downhill", "water-chute", 0.55, cw
		)
		var expected_min_w: float = maxf(1.4, cw * TrackGeometry.HALF_PIPE_MIN_WIDTH_FACTOR)
		assert_fn.call(
			chute.track_width_meters >= expected_min_w - 1e-4,
			"water-chute inner width (%.2fm) >= max(1.4, %.2f * 2.1 = %.2fm)" % [chute.track_width_meters, cw, expected_min_w]
		)

	# Routed backyard + slide-run + water-chute stays direct & downhill without sky-high loops
	var by_bp := BackyardBlueprint.create()
	var chute_endcap := FinaleTypes.FinaleEndcapSpec.new()
	chute_endcap.endcap_kind = FinaleTypes.ENDCAP_CHUTE
	var by_course := TrackGenerator.generate_course(
		"slide-run", null, 1.4, 202607, 0, "", "", "", "", by_bp, "sprint", chute_endcap,
		120.0, 240.0, "downhill", "water-chute", 0.55, 0.72, "water-splash"
	)
	var by_max_y: float = -INF
	for smp in by_course.samples:
		by_max_y = maxf(by_max_y, smp.pos.y)
	assert_fn.call(by_course.samples[0].pos.y > by_course.samples[by_course.samples.size() - 1].pos.y, "Backyard slide-run descends from wooden deck to patio tank")
	assert_fn.call(by_max_y <= by_course.samples[0].pos.y + 1.5, "Backyard short slide-run never climbs into sky-high rings (max_y=%.2f, start_y=%.2f)" % [by_max_y, by_course.samples[0].pos.y])
	assert_fn.call(by_course.hazards.is_empty(), "Backyard water-chute has 0 hazards")


func _test_marathon_elevation_and_widths(assert_fn: Callable) -> void:
	var marathon := TrackGenerator.generate_course(
		"flow", null, 4, 777123, "random", "", "", "", "", null, "sprint", null, 650.0, 950.0, "downhill"
	)
	assert_fn.call(marathon.total_length >= 620.0, "Marathon track exceeds 620m (got %.1f)" % marathon.total_length)
	assert_fn.call(marathon.start_elevation < 130.0, "Marathon downhill start elevation stays reasonable (got %.1f)" % marathon.start_elevation)

	var flat := TrackGenerator.generate_course(
		"highway", null, 4, 333111, "random", "", "", "", "", null, "sprint", null, 280.0, 380.0, "flat"
	)
	var flat_min_y: float = INF
	var flat_max_y: float = -INF
	for smp in flat.samples:
		flat_min_y = minf(flat_min_y, smp.pos.y)
		flat_max_y = maxf(flat_max_y, smp.pos.y)
	assert_fn.call(flat_min_y >= TrackGeometry.TRACK_MIN_ELEVATION - 0.1, "Flat track stays above TRACK_MIN_ELEVATION")
	assert_fn.call((flat_max_y - flat_min_y) < 12.0, "Flat track elevation range stays compact (got %.1fm)" % (flat_max_y - flat_min_y))

	var rolling := TrackGenerator.generate_course(
		"flow", null, 4, 444222, "random", "", "", "", "", null, "sprint", null, 350.0, 480.0, "rolling"
	)
	assert_fn.call(rolling.start_elevation < 55.0, "Rolling track keeps start elevation moderate (got %.1f)" % rolling.start_elevation)

	for width_m in [1.4, 2.8, 5.6, 8.4, 11.2, 14.0]:
		var w := TrackGenerator.generate_course("flow", null, width_m, 12345)
		assert_fn.call(absf(w.track_width_meters - width_m) < 1e-4, "Track preserves %.1fm width" % width_m)
		assert_fn.call(absf(w.track_half_width - width_m * 0.5) < 1e-4, "Track half_width matches %.1fm width" % width_m)


func _test_endless_topology_routing(assert_fn: Callable) -> void:
	for style_id in ["mixed", "hill-jumps", "flow", "twisty", "highway"]:
		var course := TrackGenerator.resolve_course(style_id, "random", 9911, 1, 5.6, null, null, "endless", null, 0.0, 0.0, "rolling")
		assert_fn.call(course.is_endless() and course.topology == "endless", "resolve_course routes topology='endless' for style '%s'" % style_id)
		assert_fn.call(course.total_length > 300.0, "Endless stream for '%s' pre-streams >300m" % style_id)


func _test_circuit_styles_lengths_and_multilap(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	for style_id in ["flow", "twisty", "highway"]:
		var circuit := TrackCircuitBuilder.build_circuit(bp, style_id, 4, 55501, "", "", "", "", true, null, 240.0, 320.0, "flat")
		assert_fn.call(circuit.topology == "circuit" and circuit.is_closed_loop, "Circuit '%s' marked circuit" % style_id)
		assert_fn.call(circuit.finale_spur != null and not circuit.finale_spur.samples.is_empty(), "Circuit '%s' attaches tangent finish spur" % style_id)
		assert_fn.call(circuit.checkpoints.size() == 4, "Circuit '%s' defines 4 anti-skip checkpoints" % style_id)

		var first := circuit.samples[0]
		var last := circuit.samples[circuit.samples.size() - 1]
		assert_fn.call(first.pos.distance_to(last.pos) < 1e-3, "Circuit '%s' closes C0 seam position" % style_id)
		assert_fn.call(first.tangent.dot(last.tangent) > 0.9999, "Circuit '%s' closes C1 seam tangent" % style_id)

		var min_y: float = INF
		var max_y: float = -INF
		for smp in circuit.samples:
			min_y = minf(min_y, smp.pos.y)
			max_y = maxf(max_y, smp.pos.y)
		assert_fn.call((max_y - min_y) < 0.25, "Flat circuit '%s' keeps deck level (delta %.3f)" % [style_id, max_y - min_y])

	var marathon_c := TrackCircuitBuilder.build_circuit(bp, "highway", 6, 88802, "", "", "", "", true, null, 650.0, 900.0, "rolling")
	assert_fn.call(marathon_c.total_length >= 580.0 and marathon_c.total_length <= 1020.0, "Marathon circuit circumference hits target range (got %.1f)" % marathon_c.total_length)

	# Verify multi-lap anti-skip: jumping straight to lap end without hitting checkpoints MUST NOT increment lap.
	var scene := SceneLoader.get_default_factory_scene()
	scene.event_id = "circuit"
	scene.rule_config = {"laps": 2}
	var racers := StartingGrid.build_starting_grid(marathon_c, scene, DeterministicRng.new(7), null, 2)
	var rule := BuiltinRuleSets.CircuitRuleSet.new()
	rule.prepare_grid(racers, marathon_c, scene.rule_config)
	var r0 := racers[0] as StartingGrid.GridRacerState
	r0.s = marathon_c.lap_length - 1.0
	r0.checkpoint_index = 0
	r0.speed = 34.0
	var sim := SimulationStep.new()
	var params := SimulationStep.SubStepParams.new()
	params.sub_dt = 1.0 / 120.0
	params.racers = racers
	params.course = marathon_c
	params.physics_config = scene.physics
	params.auto_pilot = true
	params.rule_set = rule
	params.rule_config = scene.rule_config
	for i in range(15):
		params.race_time = float(i + 1) / 120.0
		sim.step_sub_step(params)
	assert_fn.call(r0.lap == 0, "Anti-skip prevents lap increment when checkpoints were skipped")


func _test_orthonormal_frames_and_right_handed_parity(assert_fn: Callable) -> void:
	var stunt_course := TrackGenerator.generate_course("stunts", null, 4, 517331, 3)
	assert_fn.call(stunt_course.loop_count == 3, "Stunt course generated 3 loops")

	var flow_course := TrackGenerator.generate_course("flow", null, 4, 381947, 0)
	var has_banked_sample: bool = false
	var has_loop_sample: bool = false

	var courses: Array[SimTypes.TrackCourseData] = [stunt_course, flow_course]
	for course: SimTypes.TrackCourseData in courses:
		for smp: SimTypes.TrackSampleData in course.samples:
			if smp.is_loop:
				has_loop_sample = true
			if absf(smp.bank_angle) > 0.1:
				has_banked_sample = true
			assert_fn.call(absf(smp.tangent.length() - 1.0) < 1e-4, "Sample tangent unit length")
			assert_fn.call(absf(smp.normal.length() - 1.0) < 1e-4, "Sample normal unit length")
			assert_fn.call(absf(smp.right.length() - 1.0) < 1e-4, "Sample right unit length")
			assert_fn.call(absf(smp.tangent.dot(smp.normal)) < 1e-4, "Tangent/normal orthogonal")
			assert_fn.call(absf(smp.tangent.dot(smp.right)) < 1e-4, "Tangent/right orthogonal")
			assert_fn.call(absf(smp.normal.dot(smp.right)) < 1e-4, "Normal/right orthogonal")
			var cross_right: Vector3 = smp.tangent.cross(smp.normal).normalized()
			assert_fn.call(cross_right.distance_to(smp.right) < 1e-4, "Right-handed Y-up cross parity")

	assert_fn.call(has_loop_sample, "Loop samples tested for orthonormality")
	assert_fn.call(has_banked_sample, "Banked turn samples tested for orthonormality")


func _test_sampling_and_world_point(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("stunts", null, 4, 517331, 2)
	var mid_s: float = course.total_length * 0.4321
	var s_interp := TrackGeometry.sample_track_at_s(course, mid_s)
	assert_fn.call(absf(s_interp.s - mid_s) < 1e-4, "Interpolated sample preserves s")
	assert_fn.call(absf(s_interp.tangent.dot(s_interp.normal)) < 1e-4, "Interpolated tangent/normal orthogonal")
	assert_fn.call(absf(s_interp.tangent.dot(s_interp.right)) < 1e-4, "Interpolated tangent/right orthogonal")
	assert_fn.call(absf(s_interp.normal.dot(s_interp.right)) < 1e-4, "Interpolated normal/right orthogonal")

	var scratch := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(course, mid_s, scratch)
	assert_fn.call(scratch.pos.is_equal_approx(s_interp.pos), "sample_track_at_s_into matches sample_track_at_s")

	var wp := TrackGeometry.world_point_on_track(s_interp, 1.25, 0.5)
	var expected_wp := s_interp.pos + s_interp.right * 1.25 + s_interp.normal * 0.5
	assert_fn.call(wp.is_equal_approx(expected_wp), "world_point_on_track offsets along right and normal")

	var clamped_low := TrackGeometry.sample_track_at_s(course, -25.0)
	var clamped_high := TrackGeometry.sample_track_at_s(course, course.total_length + 50.0)
	assert_fn.call(clamped_low.pos.is_equal_approx(course.samples[0].pos), "sample_track_at_s clamps low s")
	assert_fn.call(clamped_high.pos.is_equal_approx(course.samples[course.samples.size() - 1].pos), "sample_track_at_s clamps high s")


func _test_rail_geometry_and_chunks(assert_fn: Callable) -> void:
	var narrow := TrackGenerator.generate_course("flow", null, 1.4, 381947, 0)
	assert_fn.call(absf(narrow.track_width_meters - 1.4) < 1e-4, "1.4m track width clamped properly")
	assert_fn.call(absf(narrow.track_half_width - 0.7) < 1e-4, "1.4m track half_width == 0.7")

	var chunks := TrackGeometry.get_chunks(narrow)
	assert_fn.call(chunks.size() >= 2, "Procedural course splits into spatial chunks")
	assert_fn.call(absf(chunks[0].s_start) < 1e-4, "First chunk starts at s = 0")
	assert_fn.call(absf(chunks[chunks.size() - 1].s_end - narrow.total_length) < 1e-4, "Last chunk ends at total_length")

	for chunk in chunks:
		assert_fn.call(chunk.sample_start_index >= 0 and chunk.sample_end_index < narrow.samples.size(), "Chunk sample indices within bounds")
		assert_fn.call(chunk.loop_start_index <= chunk.loop_end_index and chunk.loop_end_index <= narrow.loops.size(), "Chunk loop indices valid")

	var banked_smp: SimTypes.TrackSampleData = narrow.samples[0]
	for smp in narrow.samples:
		if absf(smp.bank_angle) > 0.1:
			banked_smp = smp
			break
	var rg := TrackGeometry.compute_track_rail_geometry(banked_smp, 0.87)
	assert_fn.call(rg.left_wall_height > 0.0 and rg.right_wall_height > 0.0, "Rail geometry heights positive")
	assert_fn.call(
		absf(rg.left_wall_height - 0.87) < 1e-4 and absf(rg.right_wall_height - 0.87) < 1e-4,
		"Banked left and right wall heights match uniform rail_height"
	)
	assert_fn.call(
		absf((rg.left_top_y - rg.left_floor_y) - (rg.right_top_y - rg.right_floor_y)) < 1e-4,
		"Banked left and right wall offsets above deck are equal"
	)
	assert_fn.call(rg.min_lat_for_body(0.36) < 0.0 and rg.max_lat_for_body(0.36) > 0.0, "Body lateral bounds stay non-inverted")


func _test_endless_stream_advance_and_prune(assert_fn: Callable) -> void:
	var endless := EndlessStream.create_initial_endless_course(88421, "mixed", 5.6)
	assert_fn.call(endless.is_endless(), "Endless course marked topology='endless'")
	assert_fn.call(endless.total_length > 350.0, "Endless course pre-streams initial chunks")
	var initial_chunks := EndlessStream.get_chunks(endless)
	assert_fn.call(initial_chunks.size() == 4, "Endless course starts with 1 opening + 3 pre-streamed chunks")

	var early_emit := EndlessStream.advance_endless_course(endless, 20.0)
	assert_fn.call(early_emit.is_empty(), "EndlessStream does not emit prematurely at s = 20")

	var prev_len: float = endless.total_length
	var lead_s: float = prev_len - 50.0
	var emitted := EndlessStream.advance_endless_course(endless, lead_s)
	assert_fn.call(not emitted.is_empty(), "EndlessStream emits new chunks when lead_s approaches total_length")
	assert_fn.call(endless.total_length > prev_len + 100.0, "EndlessStream extends total_length smoothly")

	for _step in range(12):
		lead_s = endless.total_length - 40.0
		EndlessStream.advance_endless_course(endless, lead_s)

	var active_chunks := EndlessStream.get_chunks(endless)
	assert_fn.call(active_chunks.size() >= 3 and active_chunks.size() <= 8, "EndlessStream prunes behind-pack chunks while keeping >= 3")
	assert_fn.call(endless.samples.size() < 2500, "EndlessStream keeps sample array bounded after long streaming")
	assert_fn.call(endless.total_length > 2000.0, "EndlessStream extended total_length beyond 2000m")

	for c in active_chunks:
		assert_fn.call(c.sample_start_index >= 0 and c.sample_end_index < endless.samples.size(), "Pruned chunk sample indices stay aligned")
		assert_fn.call(c.loop_start_index >= 0 and c.loop_end_index <= endless.loops.size(), "Pruned chunk loop indices stay aligned")
		assert_fn.call(absf(endless.samples[c.sample_start_index].s - c.s_start) < 1e-3, "Pruned chunk s_start matches sample s")

	var far_sample := TrackGeometry.sample_track_at_s(endless, endless.total_length - 25.0)
	assert_fn.call(absf(far_sample.tangent.length() - 1.0) < 1e-4, "Sample near streamed end remains valid orthonormal")

	var pier_test_course := EndlessStream.create_initial_endless_course(88421, "mixed", 5.6)
	var pier_chunks := EndlessStream.get_chunks(pier_test_course)
	var pier_mats := TrackMaterials.new()
	var total_endless_piers: int = 0
	for p_slice in pier_chunks:
		var out := ToyPlasticTrackProvider.build_chunk_output(pier_test_course, p_slice, pier_mats, 0.36, OverSeaBlueprint.create(), false)
		var pier_batch: TrackRendererProvider.PropBatch = out.props_by_layer.get(ToyPlasticTrackProvider.LAYER_PIERS, null)
		if pier_batch != null:
			total_endless_piers += pier_batch.transforms.size()
	assert_fn.call(total_endless_piers > 0, "Endless track chunks emit support piers (got %d)" % total_endless_piers)


func _test_safety_barrier_skips_jump_gaps(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0)
	assert_fn.call(course.jump_count > 0, "hill-jumps course has jump gaps")
	var chunks := TrackGeometry.get_chunks(course)
	assert_fn.call(not chunks.is_empty(), "hill-jumps course has chunks")

	var total_posts: int = 0
	var any_mesh: bool = false
	var post_in_gap: bool = false
	var nearest_smp := SimTypes.TrackSampleData.new()

	for slice in chunks:
		var res := ToyPlasticTrackProvider.build_safety_barrier_output(course, slice, null, 0.87)
		if res.mesh != null and res.mesh.get_surface_count() > 0:
			any_mesh = true
		for xf in res.post_transforms:
			total_posts += 1
			var best_dist_sq: float = INF
			var best_smp: SimTypes.TrackSampleData = null
			var i_lo: int = clampi(slice.sample_start_index, 0, course.samples.size() - 1)
			var i_hi: int = clampi(slice.sample_end_index, i_lo, course.samples.size() - 1)
			for si in range(i_lo, i_hi + 1):
				var cand := course.samples[si]
				var d2: float = cand.pos.distance_squared_to(xf.origin)
				if d2 < best_dist_sq:
					best_dist_sq = d2
					best_smp = cand
			if best_smp != null and best_smp.is_gap:
				post_in_gap = true
	assert_fn.call(any_mesh, "Safety barrier builder produces non-empty ribbon mesh")
	assert_fn.call(total_posts == 0, "ToyPlasticTrackProvider omits physical stanchion posts for force-field barrier")
	assert_fn.call(not post_in_gap, "Safety barrier builder places zero posts on jump gap samples")

	var test_prov := ToyPlasticTrackProvider.new()
	assert_fn.call(not test_prov.uses_barrier_posts(), "ToyPlasticTrackProvider reports uses_barrier_posts() == false")
	test_prov.notify_barrier_impact(Vector3(1.0, 2.0, 3.0), 1.0, 0.85)
	assert_fn.call(test_prov._impact_pos_int[0].w > 0.8, "notify_barrier_impact populates ring buffer slot")
	test_prov.step_barrier_effects(0.6)
	assert_fn.call(test_prov._impact_pos_int[0].w <= 0.002, "step_barrier_effects decays impact pulse cleanly")

	var mats := TrackMaterials.new(4)
	var opaque_res := ToyPlasticTrackProvider.build_safety_barrier_output(course, chunks[0], mats, 0.87, true)
	assert_fn.call(
		opaque_res.mesh != null and opaque_res.mesh.get_surface_count() > 0,
		"Opaque safety barrier builder produces non-empty rail mesh"
	)
	assert_fn.call(
		opaque_res.mesh.surface_get_material(0) == mats.safety_barrier_opaque_mat,
		"Opaque safety barrier uses safety_barrier_opaque_mat"
	)
	assert_fn.call(
		mats.safety_barrier_opaque_mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
		"Opaque safety barrier material disables alpha transparency"
	)

	var renderer := TrackChunkRenderer.new()
	renderer.setup_course(course, null, {}, PhysicsConfig.get_default_config(), "day", null, true)
	var low_prof := RenderQualityProfile.for_level(3, true)
	renderer.apply_quality_profile(low_prof)
	var rec0 := renderer._chunk_records[0]
	var fence_inst := renderer.get_chunk_fence_mesh_instance(0)
	assert_fn.call(rec0.track_inst != null and rec0.track_inst.mesh != null, "Each chunk owns a pooled track MeshInstance3D")
	assert_fn.call(rec0.fence_built_opaque == true, "Low-TV profile switches chunk fence to opaque mode")
	assert_fn.call(
		fence_inst != null and fence_inst.mesh != null and fence_inst.mesh.surface_get_material(0) == renderer.get_materials().safety_barrier_opaque_mat,
		"Low-TV profile binds opaque barrier material to chunk fence mesh"
	)
	var high_prof := RenderQualityProfile.for_level(0, false)
	renderer.apply_quality_profile(high_prof)
	assert_fn.call(renderer.has_prop_layer(ToyPlasticTrackProvider.LAYER_BOOSTERS), "TrackChunkRenderer registers motorized booster prop layer")
	assert_fn.call(renderer.has_prop_layer(ToyPlasticTrackProvider.LAYER_BOOSTER_ARROWS), "TrackChunkRenderer registers booster chevron prop layer")
	assert_fn.call(not renderer.has_prop_layer(ToyPlasticTrackProvider.LAYER_FENCE_POSTS), "ToyPlasticTrackProvider omits fence_posts prop layer")
	var block_pier := ToyPlasticTrackProvider.build_indoor_block_pier_mesh()
	var marine_pier := ToyPlasticTrackProvider.build_marine_truss_pier_mesh()
	assert_fn.call(block_pier != null and block_pier.get_surface_count() > 0, "Indoor block pier mesh builds cleanly")
	assert_fn.call(marine_pier != null and marine_pier.get_surface_count() > 0, "Marine truss pier mesh builds cleanly")
	assert_fn.call(rec0.fence_built_opaque == false, "High profile restores translucent barrier mode")
	assert_fn.call(
		fence_inst != null and fence_inst.mesh != null and fence_inst.mesh.surface_get_material(0) == renderer.get_materials().safety_barrier_mat,
		"High profile binds translucent shader material to chunk fence mesh"
	)
	var pylons_layer: TrackChunkRenderer._PropLayer = renderer._prop_layers[ToyPlasticTrackProvider.LAYER_PYLONS]
	var initial_pylons: int = pylons_layer.active_count
	var drop_id: int = rec0.chunk_id
	var drop_ids := PackedInt32Array([drop_id])
	renderer.prune_chunk_ids(drop_ids)
	assert_fn.call(
		pylons_layer.active_count <= initial_pylons,
		"Pruning a chunk removes its incremental prop MultiMesh slots"
	)
	assert_fn.call(
		renderer._track_inst_pool.size() >= 1,
		"Pruning a chunk returns its track MeshInstance3D to the reuse pool"
	)
	assert_fn.call(
		pylons_layer.xforms.size() == pylons_layer.active_count and pylons_layer.mm.visible_instance_count == pylons_layer.active_count,
		"Incremental prop layer keeps CPU and MultiMesh instance counts in sync after prune"
	)
	renderer.teardown()
	renderer.free()

	# Elevated finale on over-sea circuit must keep global splash water at bp.floor_y
	# and render the connecting finale_spur chunks.
	var bp := OverSeaBlueprint.create()
	var endcap := AssistedStopFinale.new().get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)
	var circuit := TrackCircuitBuilder.build_circuit(
		bp, "mixed", 6, 4242, "", "", "", "", true, endcap
	)
	assert_fn.call(
		circuit.finale_spur != null and not circuit.finale_spur.samples.is_empty(),
		"Circuit with endcap builds a non-empty finale spur"
	)
	assert_fn.call(
		circuit.finale_pad != null and circuit.finale_pad.floor_y > bp.floor_y + 0.5,
		"Assisted runway finale pad sits elevated above over-sea floor_y"
	)
	assert_fn.call(
		is_equal_approx(circuit.splash_zone.water_level, bp.floor_y),
		"Circuit splash_zone.water_level stays at bp.floor_y instead of elevated finale pad floor_y"
	)
	var circuit_renderer := TrackChunkRenderer.new()
	circuit_renderer.setup_course(circuit, null, {}, PhysicsConfig.get_default_config(), "day", bp, true)
	var expected_chunks: int = circuit.chunks.size() + circuit.finale_spur.chunks.size()
	assert_fn.call(
		circuit_renderer.get_active_chunk_count() == expected_chunks,
		"TrackChunkRenderer renders both main circuit chunks and finale_spur chunks"
	)
	circuit_renderer.teardown()
	circuit_renderer.free()

	# Progressive chunk streaming on default setup_course() builds initial chunks synchronously
	# and drains the remaining chunks via update_visuals().
	var prog_renderer := TrackChunkRenderer.new()
	prog_renderer.setup_course(course, null, {}, PhysicsConfig.get_default_config(), "day")
	var total_course_chunks: int = TrackGeometry.get_chunks(course).size()
	if total_course_chunks > TrackChunkRenderer.INITIAL_SYNC_CHUNKS:
		assert_fn.call(
			prog_renderer.get_active_chunk_count() <= 3 and prog_renderer._pending_chunk_slices.size() > 0,
			"Progressive setup_course builds initial chunks sync and queues remaining chunks"
		)
		for _step in range(total_course_chunks + 2):
			prog_renderer.update_visuals(1.0 / 60.0)
		assert_fn.call(
			prog_renderer._pending_chunk_slices.is_empty() and prog_renderer.get_active_chunk_count() == total_course_chunks,
			"Progressive chunk queue drains all remaining chunks via update_visuals"
		)
	prog_renderer.teardown()
	prog_renderer.free()

	# Verify circuit finale spurs stay clear of the main circuit across styles/seeds/lane counts.
	var check_styles: Array[String] = ["mixed", "flow", "highway", "twisty"]
	var check_seeds: Array[int] = [12345, 4242, 88802, 229183]
	var any_spur_overlap: bool = false
	for si in range(check_styles.size()):
		var c := TrackCircuitBuilder.build_circuit(
			bp, check_styles[si], 6 if si < 2 else 2, check_seeds[si], "", "", "", "", true,
			WaterSplashFinale.new().get_endcap_spec(FinaleTypes.BINDING_NATIVE),
			260.0, 420.0, "rolling"
		)
		var spur := c.finale_spur
		if spur == null or spur.samples.is_empty():
			any_spur_overlap = true
			break
		var req_clear: float = c.track_half_width + spur.track_half_width + 1.5
		var skip_s: float = maxf(24.0, c.track_half_width * 5.0 + 10.0)
		for sp_smp in spur.samples:
			if sp_smp.s < skip_s:
				continue
			for mp_smp in c.samples:
				if absf(sp_smp.pos.y - mp_smp.pos.y) >= 5.0:
					continue
				var dx: float = sp_smp.pos.x - mp_smp.pos.x
				var dz: float = sp_smp.pos.z - mp_smp.pos.z
				if sqrt(dx * dx + dz * dz) < req_clear:
					any_spur_overlap = true
					break
			if any_spur_overlap:
				break
		if any_spur_overlap:
			break
	assert_fn.call(not any_spur_overlap, "Circuit finale spurs never cross or graze the main circuit across styles/seeds")

	# Verify masked spur deck, rails, pylons, and safety barrier place zero geometry inside the parent circuit driving deck,
	# and verify the main circuit opens its exit-side rail across the Y-junction throat.
	var mask_circuit := TrackCircuitBuilder.build_circuit(bp, "flow", 6, 4242, "", "", "", "", true)
	var mask_spur := mask_circuit.finale_spur
	var mask_mats := TrackMaterials.new(6)
	assert_fn.call(
		absf(mask_spur.samples[0].curvature_lateral) < 0.08,
		"Circuit finale spur begins with a gentle sweeping curve (curv=%.4f)" % absf(mask_spur.samples[0].curvature_lateral)
	)
	var spur_floor_in_parent: int = 0
	var spur_rail_in_parent: int = 0
	var spur_pylon_in_parent: int = 0
	var post_inside_parent: bool = false
	for sp_slice in mask_spur.chunks:
		var built := ToyPlasticTrackProvider.build_chunk_output(mask_spur, sp_slice, mask_mats, 0.87, bp, false, mask_circuit, null)
		for surf_i in range(built.surface_kinds.size()):
			var kind: int = built.surface_kinds[surf_i]
			var verts: PackedVector3Array = built.surface_arrays[surf_i][Mesh.ARRAY_VERTEX]
			for v in verts:
				if TrackMeshUtil.is_point_inside_course_deck(v, mask_circuit, -0.06):
					if kind == ToyPlasticTrackProvider.SURFACE_REGULAR_FLOOR or kind == ToyPlasticTrackProvider.SURFACE_LOOP_FLOOR:
						spur_floor_in_parent += 1
					else:
						spur_rail_in_parent += 1
		if built.props_by_layer.has(ToyPlasticTrackProvider.LAYER_PYLONS):
			for pxf in built.props_by_layer[ToyPlasticTrackProvider.LAYER_PYLONS].transforms:
				if TrackMeshUtil.is_point_inside_course_deck(pxf.origin, mask_circuit, 0.2):
					spur_pylon_in_parent += 1
		var barrier := ToyPlasticTrackProvider.build_safety_barrier_output(
			mask_spur, sp_slice, mask_mats, 0.87, false, false, mask_circuit
		)
		for xf in barrier.post_transforms:
			if TrackMeshUtil.is_point_inside_circuit_deck(xf.origin, mask_circuit):
				post_inside_parent = true
				break
	assert_fn.call(spur_floor_in_parent == 0, "Trimmed spur floor places zero vertices inside parent driving deck (got %d)" % spur_floor_in_parent)
	assert_fn.call(spur_rail_in_parent == 0, "Masked spur rails place zero vertices inside parent driving deck (got %d)" % spur_rail_in_parent)
	assert_fn.call(spur_pylon_in_parent == 0, "Masked spur places zero pylon cross-ties inside parent deck (got %d)" % spur_pylon_in_parent)
	assert_fn.call(not post_inside_parent, "Masked spur safety barrier places zero posts inside the parent circuit deck")

	var main_rail_masked: int = 0
	var main_rail_unmasked: int = 0
	for m_slice in mask_circuit.chunks:
		var bm := ToyPlasticTrackProvider.build_chunk_output(mask_circuit, m_slice, mask_mats, 0.87, bp, false, null, mask_spur)
		var bu := ToyPlasticTrackProvider.build_chunk_output(mask_circuit, m_slice, mask_mats, 0.87, bp, false, null, null)
		for surf_i in range(bm.surface_kinds.size()):
			if bm.surface_kinds[surf_i] == ToyPlasticTrackProvider.SURFACE_REGULAR_RAILS:
				main_rail_masked += bm.surface_arrays[surf_i][Mesh.ARRAY_VERTEX].size()
		for surf_i in range(bu.surface_kinds.size()):
			if bu.surface_kinds[surf_i] == ToyPlasticTrackProvider.SURFACE_REGULAR_RAILS:
				main_rail_unmasked += bu.surface_arrays[surf_i][Mesh.ARRAY_VERTEX].size()
	assert_fn.call(
		main_rail_unmasked > main_rail_masked,
		"Main circuit opens its exit-side rail across the Y-junction throat (cut %d verts)" % (main_rail_unmasked - main_rail_masked)
	)


func _test_circuit_smoothness_and_spur_weld(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var styles: Array[String] = ["flow", "twisty", "highway", "mixed"]
	var seeds: Array[int] = [12, 16, 25, 77]
	var max_db: float = 0.0
	var max_dedge: float = 0.0
	var max_weld_err: float = 0.0
	var max_spur_db: float = 0.0

	for style_id in styles:
		for sd in seeds:
			var course := TrackCircuitBuilder.build_circuit(
				bp, style_id, 6, sd, "", "", "", "", true, null, 280.0, 420.0, "rolling"
			)
			var smps := course.samples
			var hw: float = course.track_half_width
			for i in range(1, smps.size()):
				var a := smps[i - 1]
				var b := smps[i]
				max_db = maxf(max_db, absf(b.bank_angle - a.bank_angle))
				var al := a.pos - a.right * hw
				var ar := a.pos + a.right * hw
				var bl := b.pos - b.right * hw
				var br := b.pos + b.right * hw
				max_dedge = maxf(max_dedge, maxf(absf(bl.y - al.y), absf(br.y - ar.y)))

			var spur := course.finale_spur
			if spur == null or spur.samples.size() < 4:
				continue
			var sep_found: bool = false
			for si in range(spur.samples.size()):
				var sp := spur.samples[si]
				if si > 0:
					max_spur_db = maxf(max_spur_db, absf(sp.bank_angle - spur.samples[si - 1].bank_angle))
				var best_d2: float = 1e18
				var best_p: SimTypes.TrackSampleData = null
				for pi in range(smps.size() - 1):
					var ps := smps[pi]
					var dx: float = sp.pos.x - ps.pos.x
					var dz: float = sp.pos.z - ps.pos.z
					var d2: float = dx * dx + dz * dz
					if d2 < best_d2:
						best_d2 = d2
						best_p = ps
				if best_p != null:
					var lat_m: float = (sp.pos - best_p.pos).dot(best_p.right)
					if not sep_found and absf(lat_m) < hw * 2.0:
						var side_sign: float = 1.0 if lat_m >= 0.0 else -1.0
						var p_edge := best_p.pos + best_p.right * (side_sign * hw)
						var lx_on_spur: float = clampf((p_edge - sp.pos).dot(sp.right), -hw, hw)
						var sp_at_weld := sp.pos + sp.right * lx_on_spur
						max_weld_err = maxf(max_weld_err, absf(sp_at_weld.y - p_edge.y))
					elif not sep_found and sp.s > 2.0:
						sep_found = true

	assert_fn.call(
		max_db < 0.035,
		"Circuit banking transitions smoothly without station-joint kinks (max_db=%.4f rad)" % max_db
	)
	assert_fn.call(
		max_dedge < 0.25,
		"Circuit outer deck edges stay vertically smooth on wide 6-lane tracks (max_dedge=%.3fm)" % max_dedge
	)
	assert_fn.call(
		max_weld_err < 0.15,
		"Circuit finale spur welds flush to parent outer edge height across overlap zone (max_weld_err=%.3fm)" % max_weld_err
	)
	assert_fn.call(
		max_spur_db < 0.035,
		"Circuit finale spur levels banking smoothly from parent circuit (max_spur_db=%.4f rad)" % max_spur_db
	)


func _test_road_narrowings_and_pack_traversal(assert_fn: Callable) -> void:
	var cfg_off := TrackPresets.get_fallback_custom_track()
	cfg_off.narrowings = 0
	var off_course := TrackGenerator.generate_course("stunts", cfg_off, 6, 444555, 1)
	var off_base_hw: float = off_course.track_half_width
	var off_any_narrowed := false
	for smp in off_course.samples:
		if absf(smp.half_width - off_base_hw) > 1e-4 or absf(smp.width_offset) > 1e-4:
			off_any_narrowed = true
			break
	assert_fn.call(not off_any_narrowed, "narrowings=0 keeps every sample at uniform full width and zero offset")

	var cfg_on := TrackPresets.get_fallback_custom_track()
	cfg_on.narrowings = 7
	var c1 := TrackGenerator.generate_course("mixed", cfg_on, 6, 444555, 1)
	var c2 := TrackGenerator.generate_course("mixed", cfg_on, 6, 444555, 1)
	var base_hw: float = c1.track_half_width
	var narrowed_count: int = 0
	var offset_count: int = 0
	var out_of_bounds := false
	var protected_violated := false
	var mismatch_det := false

	for i in range(c1.samples.size()):
		var s1 := c1.samples[i]
		var s2 := c2.samples[i]
		if absf(s1.half_width - s2.half_width) > 1e-5 or absf(s1.width_offset - s2.width_offset) > 1e-5:
			mismatch_det = true
		var is_narrow: bool = s1.half_width < base_hw - 0.05
		if is_narrow:
			narrowed_count += 1
			if absf(s1.width_offset) > 0.1:
				offset_count += 1
			if s1.is_gap or s1.is_loop or s1.stunt_floor_speed > 0.0 or s1.s < c1.start_gate_s + 13.5 or s1.s > c1.total_length - 27.5:
				protected_violated = true
		if (s1.width_offset - s1.half_width) < -base_hw - 1e-3 or (s1.width_offset + s1.half_width) > base_hw + 1e-3:
			out_of_bounds = true

	assert_fn.call(not mismatch_det, "Road narrowings are deterministic across identical seeds")
	assert_fn.call(narrowed_count > 10, "narrowings=7 on 6-lane course produces narrowing samples (got %d)" % narrowed_count)
	assert_fn.call(offset_count > 0, "6-lane track narrowings include asymmetric off-center lane windows")
	assert_fn.call(not out_of_bounds, "All narrowed deck edges stay strictly inside original base track bounds")
	assert_fn.call(not protected_violated, "Protected start, loop, jump, stunt-floor, and finale zones stay full width")

	# Closed circuit preserves start/finish seam width.
	var circ := TrackGenerator.generate_course("flow", cfg_on, 6, 99123, 0, "", "", "", "", null, "circuit")
	var f0 := circ.samples[0]
	var fn := circ.samples[circ.samples.size() - 1]
	assert_fn.call(
		absf(f0.half_width - circ.track_half_width) < 1e-4 and absf(fn.half_width - circ.track_half_width) < 1e-4,
		"Closed circuit start/finish seam stays full width when narrowings enabled"
	)

	# Multi-car pack traversal through narrowed 6-lane course stays contained inside asymmetric walls.
	var player := CarPresets.default_player_car()
	var racers := StartingGrid.create_starting_grid(c1, player, 6, false)
	var input := SimTypes.ControlInputData.new()
	var escaped_wall := false
	var bad_state := false
	var cfg_phys := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	var dt: float = 1.0 / 60.0
	var pack_scratch := RigidBody.PhysicsScratch.new()
	for step in range(240):
		for ri in range(racers.size()):
			var r := racers[ri] as StartingGrid.GridRacerState
			TrackPhysics.step_racer_physics(r, c1, input, racers, dt, float(step) * dt, true, cfg_phys, null, ri, pack_scratch)
		Collisions.resolve_pack_collisions(racers, cfg_phys, null, pack_scratch, null, null, null, null, c1)
		for ri in range(racers.size()):
			var r := racers[ri] as StartingGrid.GridRacerState
			if not is_finite(r.s) or not is_finite(r.lateral) or not is_finite(r.speed):
				bad_state = true
			if not r.airborne and not r.in_ocean and not r.waiting_to_start:
				var smp := TrackGeometry.sample_track_at_s(c1, r.s)
				if r.lateral < (smp.width_offset - smp.half_width) - 0.15 or r.lateral > (smp.width_offset + smp.half_width) + 0.15:
					escaped_wall = true
	assert_fn.call(not bad_state, "Pack traversing narrowed 6-lane track maintains finite speed/position")
	assert_fn.call(not escaped_wall, "On-track racers stay contained inside asymmetric narrowed walls")

	# Direct regression: RigidBody.sample_track_fast_into must copy/interpolate width_offset
	# even when reusing a scratch sample with a stale non-zero width_offset.
	var probe_off: SimTypes.TrackSampleData = null
	var probe_idx: int = -1
	for i in range(1, c1.samples.size() - 1):
		if c1.samples[i].half_width < base_hw - 0.1 and absf(c1.samples[i].width_offset) > 0.5:
			probe_off = c1.samples[i]
			probe_idx = i
			break
	assert_fn.call(probe_off != null, "Found asymmetric narrowed sample for fast-sampler regression test")
	if probe_off != null:
		var mid_s: float = (probe_off.s + c1.samples[probe_idx + 1].s) * 0.5
		var ref_smp := TrackGeometry.sample_track_at_s(c1, mid_s)
		var fast_smp := SimTypes.TrackSampleData.new()
		fast_smp.width_offset = 99.0
		RigidBody.sample_track_fast_into(c1, mid_s, fast_smp, -1)
		assert_fn.call(
			absf(fast_smp.width_offset - ref_smp.width_offset) < 1e-4,
			"sample_track_fast_into matches sample_track_at_s width_offset (got %.4f, expected %.4f)" % [fast_smp.width_offset, ref_smp.width_offset]
		)
		fast_smp.width_offset = 99.0
		RigidBody.sample_track_fast_into(c1, c1.samples[0].s - 1.0, fast_smp, -1)
		assert_fn.call(
			absf(fast_smp.width_offset - c1.samples[0].width_offset) < 1e-4,
			"sample_track_fast_into copies width_offset on start-clamp branch"
		)
		fast_smp.width_offset = 99.0
		RigidBody.sample_track_fast_into(c1, c1.total_length + 1.0, fast_smp, -1)
		assert_fn.call(
			absf(fast_smp.width_offset - c1.samples[c1.samples.size() - 1].width_offset) < 1e-4,
			"sample_track_fast_into copies width_offset on end-clamp branch"
		)

		# High-speed car pushed hard into BOTH walls across the off-center narrowing taper.
		var scratch_pin := RigidBody.PhysicsScratch.new()
		var pin_start_s: float = maxf(2.0, probe_off.s - 20.0)
		var pin_end_s: float = minf(c1.total_length - 5.0, probe_off.s + 26.0)
		var wall_pin_escaped := false
		var world_pin_escaped := false
		var cfg_walled := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
		cfg_walled.prevent_fall_off_track = true
		for side in [-1.0, 1.0]:
			var pin_racers := StartingGrid.create_starting_grid(c1, player, 1, false)
			var pr := pin_racers[0] as StartingGrid.GridRacerState
			pr.waiting_to_start = false
			pr.s = pin_start_s
			pr.total_s = pin_start_s
			pr.speed = 38.0
			pr.lateral = side * (base_hw - 0.5)
			pr.lateral_vel = side * 6.0
			var pin_input := SimTypes.ControlInputData.new()
			pin_input.drive_mode = "expert"
			pin_input.throttle = true
			pin_input.steer = side
			for step in range(90):
				if pr.s >= pin_end_s or pr.airborne or pr.crossed_finale:
					break
				TrackPhysics.step_racer_physics(pr, c1, pin_input, pin_racers, dt, float(step) * dt, true, cfg_walled, null, 0, scratch_pin)
				var smp_now := TrackGeometry.sample_track_at_s(c1, pr.s)
				if smp_now.is_gap:
					continue
				var cos_b: float = maxf(0.55, cos(0.0 if smp_now.is_loop else clampf(smp_now.bank_angle, -0.78, 0.78)))
				var left_lim: float = (smp_now.width_offset - smp_now.half_width) / cos_b
				var right_lim: float = (smp_now.width_offset + smp_now.half_width) / cos_b
				if pr.lateral < left_lim - 0.02 or pr.lateral > right_lim + 0.02:
					wall_pin_escaped = true
				var world_lat: float = (pr.pos - smp_now.pos).dot(smp_now.right)
				if world_lat < left_lim - 0.04 or world_lat > right_lim + 0.04:
					world_pin_escaped = true
		assert_fn.call(not wall_pin_escaped, "High-speed car steered hard into asymmetric narrowing stays inside wall lateral bounds")
		assert_fn.call(not world_pin_escaped, "High-speed car world position stays inside rendered asymmetric narrowing walls")

	# Two cars colliding side-by-side in an off-center 1-lane chute must remain strictly inside the chute walls.
	var chute_course := SimTypes.TrackCourseData.new()
	chute_course.total_length = 40.0
	chute_course.track_half_width = 4.2
	for k in range(21):
		var cs := SimTypes.TrackSampleData.new()
		cs.s = float(k) * 2.0
		cs.pos = Vector3(0.0, 2.0, cs.s)
		cs.tangent = Vector3(0.0, 0.0, 1.0)
		cs.normal = Vector3(0.0, 1.0, 0.0)
		cs.right = Vector3(-1.0, 0.0, 0.0)
		cs.half_width = 0.7
		cs.width_offset = 2.8
		chute_course.samples.append(cs)
	var chute_racers := StartingGrid.create_starting_grid(chute_course, player, 2, false)
	var ca := chute_racers[0] as StartingGrid.GridRacerState
	var cb := chute_racers[1] as StartingGrid.GridRacerState
	ca.waiting_to_start = false
	cb.waiting_to_start = false
	ca.s = 20.0
	cb.s = 20.1
	ca.lateral = 2.65
	cb.lateral = 2.95
	ca.speed = 20.0
	cb.speed = 20.0
	var chute_scratch := RigidBody.PhysicsScratch.new()
	Collisions.resolve_pack_collisions(chute_racers, cfg_phys, null, chute_scratch, null, null, null, null, chute_course)
	var chute_left: float = 2.8 - 0.7
	var chute_right: float = 2.8 + 0.7
	assert_fn.call(
		ca.lateral >= chute_left and ca.lateral <= chute_right and cb.lateral >= chute_left and cb.lateral <= chute_right,
		"Side-by-side collision inside off-center 1-lane chute keeps both cars inside rendered walls (a=%.3f, b=%.3f, bounds=[%.2f, %.2f])" % [ca.lateral, cb.lateral, chute_left, chute_right]
	)


func _test_open_edge_hazards(assert_fn: Callable) -> void:
	# 1. Seed-randomized band intensity resolution (0 = off, 1..4 = Some, 5..8 = More, 9..10 = Lots).
	var saw_ten := false
	var saw_some_min := false
	var saw_more_ok := true
	var saw_some_ok := true
	var saw_lots_ok := true
	for sd in range(1, 65):
		assert_fn.call(TrackNarrowing.resolve_band_intensity(0, sd, 0x11) == 0, "Band 0 always resolves to 0")
		var v_some: int = TrackNarrowing.resolve_band_intensity(3, sd, 0x22)
		var v_more: int = TrackNarrowing.resolve_band_intensity(6, sd, 0x33)
		var v_lots: int = TrackNarrowing.resolve_band_intensity(10, sd, 0x44)
		if v_some < 1 or v_some > 4:
			saw_some_ok = false
		if v_some == 1:
			saw_some_min = true
		if v_more < 5 or v_more > 8:
			saw_more_ok = false
		if v_lots < 9 or v_lots > 10:
			saw_lots_ok = false
		if v_lots == 10:
			saw_ten = true
	assert_fn.call(saw_some_ok and saw_some_min, "Some band resolves deterministically inside 1..4")
	assert_fn.call(saw_more_ok, "More band resolves deterministically inside 5..8")
	assert_fn.call(saw_lots_ok and saw_ten, "Lots band resolves deterministically inside 9..10 and reaches 10")

	# 2. Off settings produce zero hazards.
	var cfg_off := TrackPresets.get_fallback_custom_track()
	cfg_off.hazards = 0
	var c_off := TrackGenerator.generate_course("stunts", cfg_off, 6, 881122, 1)
	assert_fn.call(c_off.hazards.is_empty(), "hazards=0 produces zero hazards")

	# 3. Lots settings produce deterministic shallow-lip open_edge hazards preserving >=85% deck width.
	var cfg_lots := TrackPresets.get_fallback_custom_track()
	cfg_lots.narrowings = 6
	cfg_lots.hazards = 10
	cfg_lots.length_meters = 520
	var c1 := TrackGenerator.generate_course("mixed", cfg_lots, 6, 314159, 1)
	var c2 := TrackGenerator.generate_course("mixed", cfg_lots, 6, 314159, 1)
	assert_fn.call(c1.hazards.size() == c2.hazards.size(), "Hazard count is deterministic across identical seeds")
	var cnt_unexpected: int = 0
	var cnt_open_edge: int = 0
	var violated_shallow_lip := false
	var violated_full_width := false
	var violated_protected := false
	var base_hw: float = c1.track_half_width
	for h in c1.hazards:
		if h.kind == OpenEdgeHazard.KIND and h.side != 0:
			cnt_open_edge += 1
			var lip_bite: float = (h.lat_right - (-base_hw)) if h.side < 0 else (base_hw - h.lat_left)
			if lip_bite > 0.30 or lip_bite < 0.0:
				violated_shallow_lip = true
			var rem_w: float = (base_hw * 2.0) - lip_bite
			if rem_w < (base_hw * 2.0) * 0.85:
				violated_shallow_lip = true
		elif h.kind == BoosterGateHazard.KIND and (h.side == -1 or h.side == 1):
			pass
		elif h.kind == OilSlickHazard.KIND:
			pass
		elif h.kind == SweeperGateHazard.KIND:
			pass
		else:
			cnt_unexpected += 1
		if h.s_start < c1.start_gate_s + 15.5 or h.s_end > c1.total_length - 29.5:
			violated_protected = true
		if h.is_cutout():
			var mid_s: float = (h.s_start + h.s_end) * 0.5
			var smp := TrackGeometry.sample_track_at_s(c1, mid_s)
			if smp.is_gap or smp.is_loop or smp.stunt_floor_speed > 0.0:
				violated_protected = true
			if smp.half_width < base_hw - 0.05 or absf(smp.width_offset) > 0.05:
				violated_full_width = true
	assert_fn.call(cnt_unexpected == 0, "No legacy hole/broken/unknown hazard kinds spawn (got %d)" % cnt_unexpected)
	assert_fn.call(cnt_open_edge > 0, "Lots hazards spawns open_edge hazards (got %d)" % cnt_open_edge)
	assert_fn.call(not violated_shallow_lip, "Every open_edge has shallow lip <= 0.30m preserving >= 85% deck width")
	assert_fn.call(not violated_full_width, "Open edges spawn strictly on full-width sections")
	assert_fn.call(not violated_protected, "Hazards skip start gate, loops, gaps, stunt floors, and finale zones")
	assert_fn.call(HazardRegistry.has_kind(OpenEdgeHazard.KIND), "HazardRegistry exposes open_edge")
	assert_fn.call(not HazardRegistry.has_kind("hole") and not HazardRegistry.has_kind("pothole"), "HazardRegistry does not register hole or pothole")

	# 4. Shared fixtures for open-edge drop & mesh tests.
	var player := CarPresets.default_player_car()
	var cfg_safe := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg_safe.prevent_fall_off_track = true
	var inp := SimTypes.ControlInputData.new()
	var sc_haz := RigidBody.PhysicsScratch.new()

	# 5. Open edge drops car airborne when shoved over the edge even when Safe Walls is on,
	#    and outer bound safety covers cars far past ±5.0m outside the edge.
	var edge_course := SimTypes.TrackCourseData.new()
	edge_course.total_length = 80.0
	edge_course.track_half_width = 4.2
	edge_course.track_width_meters = 8.4
	for k in range(41):
		var hs := SimTypes.TrackSampleData.new()
		hs.s = float(k) * 2.0
		hs.pos = Vector3(0.0, 6.0, hs.s)
		hs.tangent = Vector3(0.0, 0.0, 1.0)
		hs.normal = Vector3(0.0, 1.0, 0.0)
		hs.right = Vector3(-1.0, 0.0, 0.0)
		hs.half_width = 4.2
		edge_course.samples.append(hs)

	var brk_h := SimTypes.TrackHazardData.new()
	brk_h.kind = OpenEdgeHazard.KIND
	brk_h.side = 1
	brk_h.s_start = 42.0
	brk_h.s_end = 54.0
	brk_h.lat_left = 4.02
	brk_h.lat_right = 4.2 + OpenEdgeHazard.OUTER_SAFE_BOUND
	brk_h.severity = 0.9
	edge_course.hazards.append(brk_h)

	var sp_far := TrackHazards.get_jagged_cutout_span_at(brk_h, 48.0)
	assert_fn.call(sp_far.y >= 4.2 + 5.0, "OpenEdgeHazard outer bound catches fast cars shoved well past the edge (hi=%.1f)" % sp_far.y)
	assert_fn.call(TrackHazards.is_cutout_at(edge_course.hazards, 48.0, 9.2), "is_cutout_at returns true 5.0m outside open right edge")

	var r_brk_arr := StartingGrid.create_starting_grid(edge_course, player, 1, false)
	var rb := r_brk_arr[0] as StartingGrid.GridRacerState
	rb.waiting_to_start = false
	rb.s = 46.0
	rb.lateral = 4.35
	rb.pos = Vector3(-4.35, 6.02, 46.0)
	rb.speed = 16.0
	TrackPhysics.step_racer_physics(rb, edge_course, inp, r_brk_arr, 1.0 / 60.0, 1.0, true, cfg_safe, null, 0, sc_haz)
	assert_fn.call(rb.airborne, "Open edge drops car airborne even when Safe Walls is on")

	# 6. Mesh builder produces valid cutout + shoulder strip + end-cap geometry.
	var slice := SimTypes.TrackChunkSliceData.new()
	slice.id = 0
	slice.s_start = 0.0
	slice.s_end = 80.0
	slice.sample_start_index = 0
	slice.sample_end_index = edge_course.samples.size() - 1
	var mats := TrackMaterials.new()
	var build_res := ToyPlasticTrackProvider.build_chunk_output(edge_course, slice, mats, 0.87, OverSeaBlueprint.create(), false)
	assert_fn.call(build_res.surface_arrays.size() >= 2, "Hazard chunk mesh builds floor and rail surfaces")
	assert_fn.call(not build_res.surface_arrays[0].is_empty(), "Hazard chunk floor surface arrays are populated")
	assert_fn.call(build_res.surface_arrays[0][Mesh.ARRAY_INDEX].size() > 0, "Hazard chunk floor has valid triangle indices")

	# 7. Open-edge curve-outside preference on twisty courses.
	var cfg_crv := TrackPresets.get_fallback_custom_track()
	cfg_crv.hazards = 10
	cfg_crv.length_meters = 520
	var c_crv := TrackGenerator.generate_course("twisty", cfg_crv, 6, 445566, 0)
	var on_curve_outside: int = 0
	var on_curve_total: int = 0
	for h in c_crv.hazards:
		if h.kind != OpenEdgeHazard.KIND:
			continue
		var mid_s: float = (h.s_start + h.s_end) * 0.5
		var avg_c: float = OpenEdgeHazard._avg_span_curvature(c_crv.samples, 0, h.s_start, h.s_end)
		if absf(avg_c) >= OpenEdgeHazard.CURVE_OUTSIDE_THRESH:
			on_curve_total += 1
			var expected_side: int = -1 if avg_c > 0.0 else 1
			if h.side == expected_side:
				on_curve_outside += 1
		assert_fn.call(mid_s >= c_crv.start_gate_s + 64.9, "Twisty open_edge starts past start gate protect zone")
	if on_curve_total > 0:
		assert_fn.call(on_curve_outside == on_curve_total, "Curved open_edge hazards always sit on the outside of curves (%d/%d)" % [on_curve_outside, on_curve_total])

	# Clean course clears stale hazard cache immediately.
	var empty_c := SimTypes.TrackCourseData.new()
	empty_c.total_length = 80.0
	empty_c.track_half_width = 4.2
	for k in range(41):
		var es := SimTypes.TrackSampleData.new()
		es.s = float(k) * 2.0
		es.pos = Vector3(0.0, 4.0, es.s)
		es.tangent = Vector3(0.0, 0.0, 1.0)
		es.normal = Vector3(0.0, 1.0, 0.0)
		es.right = Vector3(-1.0, 0.0, 0.0)
		es.half_width = 4.2
		empty_c.samples.append(es)
	TrackHazards.find_safe_corridor_ahead(edge_course, 10.0, 26.0, 0.0, 0.46)
	var clean_res := TrackHazards.find_safe_corridor_ahead(empty_c, 10.0, 26.0, 0.0, 0.46)
	assert_fn.call(clean_res.y == 0.0 and not TrackHazards.has_cutouts_ahead(empty_c, 10.0, 26.0), "Clean course has zero cutout urgency and clears stale hazard cache")

	# 8. Shielding wall (safety barrier fence) is omitted on the open right side while intact left remains.
	var fence_res := ToyPlasticTrackProvider.build_safety_barrier_output(edge_course, slice, mats, 0.87, false, false)
	var fence_opaque_res := ToyPlasticTrackProvider.build_safety_barrier_output(edge_course, slice, mats, 0.87, true, false)
	var fence_verts: PackedVector3Array = fence_res.mesh_arrays[Mesh.ARRAY_VERTEX]
	var opaque_verts: PackedVector3Array = fence_opaque_res.mesh_arrays[Mesh.ARRAY_VERTEX]
	var leaked_right_fence := false
	var saw_left_fence := false
	for fv in fence_verts:
		if fv.z > 43.0 and fv.z < 53.0:
			if fv.x < -2.0:
				leaked_right_fence = true
			elif fv.x > 2.0:
				saw_left_fence = true
	var leaked_right_opaque := false
	for ov in opaque_verts:
		if ov.z > 43.0 and ov.z < 53.0 and ov.x < -2.0:
			leaked_right_opaque = true
	assert_fn.call(not leaked_right_fence and saw_left_fence, "Translucent shielding fence is removed on open right side while intact left side remains")
	assert_fn.call(not leaked_right_opaque, "Opaque shielding fence bars are removed on open right side")
	assert_fn.call(fence_res.post_transforms.is_empty(), "Force-field barrier emits zero fence posts on open-edge course")

	var saw_cut_boundary := false
	for fv in fence_verts:
		if fv.x < -2.0 and (absf(fv.z - brk_h.s_start) < 0.35 or absf(fv.z - brk_h.s_end) < 0.35):
			saw_cut_boundary = true
	assert_fn.call(saw_cut_boundary and fence_res.post_transforms.is_empty(), "Open-edge force-field cuts flush at hazard boundaries with zero posts")

	# Double-sided CW winding emits both -flat_right and +flat_right faces for intact fence ribbons.
	var fence_norms: PackedVector3Array = fence_res.mesh_arrays[Mesh.ARRAY_NORMAL]
	var saw_left_neg := false
	var saw_left_pos := false
	for vi in range(fence_verts.size()):
		if fence_verts[vi].z > 10.0 and fence_verts[vi].z < 18.0 and fence_verts[vi].x > 2.0:
			if fence_norms[vi].x < -0.5:
				saw_left_neg = true
			elif fence_norms[vi].x > 0.5:
				saw_left_pos = true
	assert_fn.call(saw_left_neg and saw_left_pos, "Safety barrier emits both outward and inward CW-wound faces per side")

	# 9. Measure actual chunk triangle-count overhead (Off vs Lots) on a 520m course.
	var cfg_bench_off := TrackPresets.get_fallback_custom_track()
	cfg_bench_off.narrowings = 0
	cfg_bench_off.hazards = 0
	cfg_bench_off.length_meters = 520
	var c_bench_off := TrackGenerator.generate_course("mixed", cfg_bench_off, 6, 314159, 1)
	var sl_off := SimTypes.TrackChunkSliceData.new()
	sl_off.sample_end_index = c_bench_off.samples.size() - 1
	var br_off := ToyPlasticTrackProvider.build_chunk_output(c_bench_off, sl_off, mats, 0.87, OverSeaBlueprint.create(), false)
	var tris_off: int = 0
	for arr in br_off.surface_arrays:
		tris_off += arr[Mesh.ARRAY_INDEX].size() / 3

	var sl_lots := SimTypes.TrackChunkSliceData.new()
	sl_lots.sample_end_index = c1.samples.size() - 1
	var br_lots := ToyPlasticTrackProvider.build_chunk_output(c1, sl_lots, mats, 0.87, OverSeaBlueprint.create(), false)
	var tris_lots: int = 0
	for arr in br_lots.surface_arrays:
		tris_lots += arr[Mesh.ARRAY_INDEX].size() / 3
	print("HAZARD_PERF_BENCH: hazards=%d tris_off=%d tris_lots=%d delta=%d (%.1f%%)" % [
		c1.hazards.size(), tris_off, tris_lots, tris_lots - tris_off,
		100.0 * float(tris_lots - tris_off) / maxf(1.0, float(tris_off))
	])
	assert_fn.call(tris_lots != tris_off and tris_lots < tris_off + 4000, "Lots open_edge mesh modifies track geometry with low triangle overhead (delta=%d)" % (tris_lots - tris_off))

	# 10. Generated courses keep cutouts well past the start gate so cars have reaction room.
	var custom_start := SceneTypes.CustomTrackData.new()
	custom_start.hazards = 3
	for start_seed in [101, 4242, 91919]:
		var sc_gen := TrackGenerator.resolve_course("flow", "random", start_seed, 1, 6, custom_start)
		for h in sc_gen.hazards:
			if h.kind == OpenEdgeHazard.KIND:
				assert_fn.call(
					h.s_start >= sc_gen.start_gate_s + 64.9,
					"Seed %d cutout %s starts at %.1f >= gate+65 (%.1f)" % [start_seed, h.kind, h.s_start, sc_gen.start_gate_s + 65.0]
				)

	# 11. disabled_hazards filtering disables open_edge cleanly (leaving booster_gate), and disabling both yields empty.
	var cfg_dis := TrackPresets.get_fallback_custom_track()
	cfg_dis.hazards = 10
	cfg_dis.disabled_hazards = PackedStringArray([OpenEdgeHazard.KIND])
	var c_dis := TrackGenerator.generate_course("mixed", cfg_dis, 6, 314159, 1)
	var dis_open_count: int = 0
	for h in c_dis.hazards:
		if h.kind == OpenEdgeHazard.KIND:
			dis_open_count += 1
	assert_fn.call(dis_open_count == 0, "disabled_hazards=['open_edge'] suppresses all open_edge spawns")

	var cfg_dis_all := TrackPresets.get_fallback_custom_track()
	cfg_dis_all.hazards = 10
	cfg_dis_all.disabled_hazards = PackedStringArray([OpenEdgeHazard.KIND, BoosterGateHazard.KIND, OilSlickHazard.KIND, SweeperGateHazard.KIND])
	var c_dis_all := TrackGenerator.generate_course("mixed", cfg_dis_all, 6, 314159, 1)
	assert_fn.call(c_dis_all.hazards.is_empty(), "disabled_hazards suppresses all toy-plastic spawns")

	# 12. Chronological hazard avoidance: never steer across a near open edge to pre-dodge a later one.
	var seq_course := SimTypes.TrackCourseData.new()
	seq_course.total_length = 80.0
	seq_course.track_half_width = 4.2
	seq_course.track_width_meters = 8.4
	for k in range(41):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 4.2
		seq_course.samples.append(ss)
	var near_hole := SimTypes.TrackHazardData.new()
	near_hole.kind = OpenEdgeHazard.KIND
	near_hole.side = -1
	near_hole.s_start = 18.0
	near_hole.s_end = 23.0
	near_hole.lat_left = -4.2 - OpenEdgeHazard.OUTER_SAFE_BOUND
	near_hole.lat_right = -4.02
	near_hole.severity = 0.9
	seq_course.hazards.append(near_hole)
	var far_broken := SimTypes.TrackHazardData.new()
	far_broken.kind = OpenEdgeHazard.KIND
	far_broken.side = 1
	far_broken.s_start = 30.0
	far_broken.s_end = 36.0
	far_broken.lat_left = 4.02
	far_broken.lat_right = 4.2 + OpenEdgeHazard.OUTER_SAFE_BOUND
	far_broken.severity = 0.9
	seq_course.hazards.append(far_broken)

	# Car in safe right lane (lat=+2.8) must stay clear of both outer edges.
	var right_lane_res := TrackHazards.find_safe_corridor_ahead(seq_course, 10.0, 32.0, 2.8, 0.46)
	assert_fn.call(
		right_lane_res.x > near_hole.lat_right + TrackHazards.CUTOUT_CLEAR_PAD - 0.01,
		"Safe right lane stays clear of near open edge (safe_lat=%.2f)" % right_lane_res.x
	)
	# Car crowded near left edge moves back inside safe corridor.
	var center_res := TrackHazards.find_safe_corridor_ahead(seq_course, 10.0, 32.0, -3.9, 0.46)
	assert_fn.call(
		center_res.x > near_hole.lat_right + TrackHazards.CUTOUT_CLEAR_PAD - 0.01,
		"Car near left open edge steers right into safe lane (safe_lat=%.2f)" % center_res.x
	)


func _find_same_level_self_overlap(course: SimTypes.TrackCourseData) -> String:
	var smps := course.samples
	var n: int = smps.size()
	var width_m: float = course.track_width_meters
	var min_hdist: float = width_m + 0.6
	var min_hdist_sq: float = min_hdist * min_hdist
	var min_s_gap: float = maxf(width_m * 2.5, 18.0)
	var grid: Dictionary = {}
	var max_yaw_limit: float = TrackGeometry.MAX_OPEN_YAW_DEG + 0.5
	for i in range(0, n, 3):
		var a := smps[i]
		if a.is_loop:
			continue
		var yaw_deg: float = rad_to_deg(atan2(a.tangent.z, a.tangent.x))
		if absf(yaw_deg) > max_yaw_limit:
			return "heading %.1f deg exceeded limit at s=%.1f" % [yaw_deg, a.s]
		var cx: int = int(floor(a.pos.x / min_hdist))
		var cz: int = int(floor(a.pos.z / min_hdist))
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var key := Vector2i(cx + dx, cz + dz)
				if not grid.has(key):
					continue
				var bucket: Array = grid[key]
				for bi in bucket:
					var b := smps[bi]
					if (a.s - b.s) < min_s_gap:
						continue
					var ddx: float = a.pos.x - b.pos.x
					var ddz: float = a.pos.z - b.pos.z
					var h2: float = ddx * ddx + ddz * ddz
					if h2 < min_hdist_sq and absf(a.pos.y - b.pos.y) < 3.5:
						return "s=%.1f vs s=%.1f (h=%.2f dy=%.2f)" % [b.s, a.s, sqrt(h2), absf(a.pos.y - b.pos.y)]
		var self_key := Vector2i(cx, cz)
		if not grid.has(self_key):
			grid[self_key] = [i]
		else:
			grid[self_key].append(i)
	return ""


func _test_open_and_endless_no_self_overlap(assert_fn: Callable) -> void:
	var endless_err: String = ""
	for style_id in ["twisty", "flow", "mixed", "stunts", "highway"]:
		for width_m in [7.0, 14.0]:
			for elev in ["rolling", "flat", "downhill"]:
				for seed_i in range(4):
					var p_seed: int = 1000 + seed_i * 7919
					var course := EndlessStream.create_initial_endless_course(p_seed, style_id, width_m, null, elev)
					for _step in range(8):
						var err := _find_same_level_self_overlap(course)
						if not err.is_empty():
							endless_err = "endless %s w=%.1f %s seed=%d: %s" % [style_id, width_m, elev, p_seed, err]
							break
						EndlessStream.advance_endless_course(course, course.total_length - 40.0)
					if not endless_err.is_empty():
						break
				if not endless_err.is_empty():
					break
			if not endless_err.is_empty():
				break
		if not endless_err.is_empty():
			break
	assert_fn.call(endless_err.is_empty(), "Endless streams keep forward heading and never self-overlap (%s)" % endless_err)

	var sprint_err: String = ""
	for style_id in ["twisty", "flow", "mixed", "stunts", "hill-jumps", "highway"]:
		for elev in ["rolling", "flat", "downhill"]:
			for seed_i in range(5):
				var p_seed: int = 2000 + seed_i * 7919
				var course := TrackGenerator.generate_course(
					style_id, null, 7.0, p_seed, "random", "", "", "", "", null,
					"sprint", null, 300.0, 520.0, elev
				)
				var err := _find_same_level_self_overlap(course)
				if not err.is_empty():
					sprint_err = "sprint %s %s seed=%d: %s" % [style_id, elev, p_seed, err]
					break
			if not sprint_err.is_empty():
				break
		if not sprint_err.is_empty():
			break
	assert_fn.call(sprint_err.is_empty(), "Open sprint courses keep forward heading and never self-overlap (%s)" % sprint_err)


func _test_booster_gate_hazards(assert_fn: Callable) -> void:
	assert_fn.call(HazardRegistry.has_kind(BoosterGateHazard.KIND), "HazardRegistry exposes booster_gate")
	var def := HazardRegistry.get_def(BoosterGateHazard.KIND)
	assert_fn.call(def != null, "BoosterGateHazard def is non-null")
	if def != null:
		assert_fn.call(def.get_archetype() == "surface_zone", "BoosterGateHazard archetype is surface_zone")
		assert_fn.call(not def.is_cutout(), "BoosterGateHazard is non-cutout")
		assert_fn.call(def.get_display_label() == "Boosters", "BoosterGateHazard label is 'Boosters'")

	var cfg := TrackPresets.get_fallback_custom_track()
	cfg.hazards = 10
	cfg.length_meters = 520
	var course := TrackGenerator.generate_course("mixed", cfg, 6, 773311, 1)
	var full_w: float = course.track_half_width * 2.0
	var booster_count: int = 0
	var valid_width := true
	var valid_side := true
	var no_overlap := true
	for i in range(course.hazards.size()):
		var h := course.hazards[i]
		if h.kind != BoosterGateHazard.KIND:
			continue
		booster_count += 1
		if h.is_cutout():
			valid_width = false
		if (h.lat_right - h.lat_left) > full_w * 0.46:
			valid_width = false
		if h.side != -1 and h.side != 1:
			valid_side = false
		for j in range(course.hazards.size()):
			if i == j:
				continue
			var o := course.hazards[j]
			if o.kind == OpenEdgeHazard.KIND and h.s_end >= o.s_start and h.s_start <= o.s_end:
				no_overlap = false
	assert_fn.call(booster_count > 0, "Lots hazards spawns booster_gate hazards (got %d)" % booster_count)
	assert_fn.call(valid_width, "Every booster_gate is non-cutout and spans <= 46% of deck width")
	assert_fn.call(valid_side, "Every booster_gate has side -1 or +1")
	assert_fn.call(no_overlap, "No booster_gate overlaps an open_edge cutout")

	# Verify ToyPlasticTrackProvider emits valid det > 0 prop transforms for both left and right gates.
	var prop_course := SimTypes.TrackCourseData.new()
	prop_course.total_length = 80.0
	prop_course.track_half_width = 3.5
	prop_course.track_width_meters = 7.0
	for k in range(41):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		prop_course.samples.append(ss)
	for side_val in [-1, 1]:
		var bh := SimTypes.TrackHazardData.new()
		bh.kind = BoosterGateHazard.KIND
		bh.side = side_val
		bh.s_start = 18.0 if side_val < 0 else 44.0
		bh.s_end = bh.s_start + BoosterGateHazard.SEG_LEN_M
		bh.lat_left = -3.46 if side_val < 0 else 1.96
		bh.lat_right = -1.96 if side_val < 0 else 3.46
		prop_course.hazards.append(bh)

	var slice := SimTypes.TrackChunkSliceData.new()
	slice.s_start = 0.0
	slice.s_end = 80.0
	slice.sample_start_index = 0
	slice.sample_end_index = prop_course.samples.size() - 1
	var mats := TrackMaterials.new()
	var built: TrackRendererProvider.ChunkBuildOutput = ToyPlasticTrackProvider.build_chunk_output(prop_course, slice, mats, 0.36, null, false)
	var gate_batch: TrackRendererProvider.PropBatch = built.get_or_create_batch(ToyPlasticTrackProvider.LAYER_LANE_BOOSTERS)
	var arrow_batch: TrackRendererProvider.PropBatch = built.get_or_create_batch(ToyPlasticTrackProvider.LAYER_LANE_BOOSTER_ARROWS)
	assert_fn.call(gate_batch.transforms.size() == 2, "ToyPlasticTrackProvider emits 2 lane booster gate housings (got %d)" % gate_batch.transforms.size())
	assert_fn.call(arrow_batch.transforms.size() == 2, "ToyPlasticTrackProvider emits 2 lane booster chevron strips (got %d)" % arrow_batch.transforms.size())
	var all_det_pos := true
	for xf in gate_batch.transforms:
		if not xf.basis.determinant() > 0.0 or not is_finite(xf.origin.x):
			all_det_pos = false
	for xf in arrow_batch.transforms:
		if not xf.basis.determinant() > 0.0 or not is_finite(xf.origin.x):
			all_det_pos = false
	assert_fn.call(all_det_pos, "All lane booster gate and chevron transforms are finite with det > 0")


func _test_oil_slick_hazards(assert_fn: Callable) -> void:
	assert_fn.call(HazardRegistry.has_kind(OilSlickHazard.KIND), "HazardRegistry exposes oil_slick")
	var def := HazardRegistry.get_def(OilSlickHazard.KIND)
	assert_fn.call(def != null, "OilSlickHazard def is non-null")
	if def != null:
		assert_fn.call(def.get_archetype() == "surface_zone", "OilSlickHazard archetype is surface_zone")
		assert_fn.call(not def.is_cutout(), "OilSlickHazard is non-cutout")
		assert_fn.call(def.get_display_label() == "Oil Slicks", "OilSlickHazard label is 'Oil Slicks'")

	var cfg := TrackPresets.get_fallback_custom_track()
	cfg.hazards = 10
	cfg.length_meters = 520
	var course := TrackGenerator.generate_course("mixed", cfg, 6, 882244, 1)
	var full_w: float = course.track_half_width * 2.0
	var oil_count: int = 0
	var leaves_dry_lane := true
	var non_cutout := true
	var no_overlap := true
	for i in range(course.hazards.size()):
		var h := course.hazards[i]
		if h.kind != OilSlickHazard.KIND:
			continue
		oil_count += 1
		if h.is_cutout():
			non_cutout = false
		if (h.lat_right - h.lat_left) > full_w * 0.58:
			leaves_dry_lane = false
		for j in range(course.hazards.size()):
			if i == j:
				continue
			var o := course.hazards[j]
			if h.s_end >= o.s_start and h.s_start <= o.s_end:
				no_overlap = false
	assert_fn.call(oil_count > 0, "Lots hazards spawns oil_slick hazards (got %d)" % oil_count)
	assert_fn.call(non_cutout, "Every oil_slick is non-cutout")
	assert_fn.call(leaves_dry_lane, "Every oil_slick leaves >= 42% dry track width")
	assert_fn.call(no_overlap, "No oil_slick overlaps another hazard")

	# Verify SURFACE_OIL_SLICK surface emission with and without oil_slick hazards.
	var mesh_course := SimTypes.TrackCourseData.new()
	mesh_course.total_length = 60.0
	mesh_course.track_half_width = 3.5
	mesh_course.track_width_meters = 7.0
	for k in range(31):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		mesh_course.samples.append(ss)
	var slice := SimTypes.TrackChunkSliceData.new()
	slice.s_start = 0.0
	slice.s_end = 60.0
	slice.sample_start_index = 0
	slice.sample_end_index = mesh_course.samples.size() - 1
	var mats := TrackMaterials.new()
	assert_fn.call(mats.oil_slick_mat != null, "TrackMaterials initializes oil_slick_mat")

	var clean_built: TrackRendererProvider.ChunkBuildOutput = ToyPlasticTrackProvider.build_chunk_output(mesh_course, slice, mats, 0.36, null, false)
	assert_fn.call(not clean_built.surface_kinds.has(ToyPlasticTrackProvider.SURFACE_OIL_SLICK), "Clean chunk omits SURFACE_OIL_SLICK")

	var oh := SimTypes.TrackHazardData.new()
	oh.kind = OilSlickHazard.KIND
	oh.side = 0
	oh.s_start = 18.0
	oh.s_end = 24.0
	oh.lat_left = -1.2
	oh.lat_right = 1.2
	oh.edge_seed = 42
	mesh_course.hazards.append(oh)
	var oil_built: TrackRendererProvider.ChunkBuildOutput = ToyPlasticTrackProvider.build_chunk_output(mesh_course, slice, mats, 0.36, null, false)
	var oil_surf_idx: int = oil_built.surface_kinds.find(ToyPlasticTrackProvider.SURFACE_OIL_SLICK)
	assert_fn.call(oil_surf_idx >= 0, "Oil slick chunk emits SURFACE_OIL_SLICK")
	if oil_surf_idx >= 0:
		var oil_indices: PackedInt32Array = oil_built.surface_arrays[oil_surf_idx][Mesh.ARRAY_INDEX]
		assert_fn.call(oil_indices.size() >= 12, "SURFACE_OIL_SLICK has valid triangles (got %d indices)" % oil_indices.size())


func _test_sweeper_gate_hazards(assert_fn: Callable) -> void:
	assert_fn.call(HazardRegistry.has_kind(SweeperGateHazard.KIND), "HazardRegistry exposes sweeper_gate")
	var def := HazardRegistry.get_def(SweeperGateHazard.KIND)
	assert_fn.call(def != null, "SweeperGateHazard def is non-null")
	if def != null:
		assert_fn.call(def.get_archetype() == "mover", "SweeperGateHazard archetype is mover")
		assert_fn.call(not def.is_cutout(), "SweeperGateHazard is non-cutout")
		assert_fn.call(def.get_display_label() == "Sweepers", "SweeperGateHazard label is 'Sweepers'")

	var cfg := TrackPresets.get_fallback_custom_track()
	cfg.hazards = 10
	cfg.length_meters = 520
	var course := TrackGenerator.generate_course("mixed", cfg, 6, 551199, 1)
	var sweeper_count: int = 0
	var valid_motion := true
	var no_overlap := true
	for i in range(course.hazards.size()):
		var h := course.hazards[i]
		if h.kind != SweeperGateHazard.KIND:
			continue
		sweeper_count += 1
		if h.is_cutout():
			valid_motion = false
		var c0: float = SweeperGateHazard.get_center_lat_at(h, 0.0)
		var c1: float = SweeperGateHazard.get_center_lat_at(h, 0.85)
		if is_equal_approx(c0, c1) or c0 < h.lat_left or c0 > h.lat_right or c1 < h.lat_left or c1 > h.lat_right:
			valid_motion = false
		for j in range(course.hazards.size()):
			if i == j:
				continue
			var o := course.hazards[j]
			if h.s_end >= o.s_start and h.s_start <= o.s_end:
				no_overlap = false
	assert_fn.call(sweeper_count > 0, "Lots hazards spawns sweeper_gate hazards (got %d)" % sweeper_count)
	assert_fn.call(valid_motion, "Every sweeper_gate is non-cutout and oscillates cleanly within its corridor")
	assert_fn.call(no_overlap, "No sweeper_gate overlaps another hazard")

	# Verify gantry & arm MultiMesh emission + live sim_time animation in TrackChunkRenderer.
	var sc := SimTypes.TrackCourseData.new()
	sc.total_length = 60.0
	sc.track_half_width = 3.5
	sc.track_width_meters = 7.0
	for k in range(31):
		var ss := SimTypes.TrackSampleData.new()
		ss.s = float(k) * 2.0
		ss.pos = Vector3(0.0, 6.0, ss.s)
		ss.tangent = Vector3(0.0, 0.0, 1.0)
		ss.normal = Vector3(0.0, 1.0, 0.0)
		ss.right = Vector3(-1.0, 0.0, 0.0)
		ss.half_width = 3.5
		sc.samples.append(ss)
	var sh := SimTypes.TrackHazardData.new()
	sh.kind = SweeperGateHazard.KIND
	sh.s_start = 20.0
	sh.s_end = 20.0 + SweeperGateHazard.SLAB_DEPTH_M
	sh.lat_left = -3.38
	sh.lat_right = 3.38
	sh.severity = 0.65
	sh.phase = 0.0
	sc.hazards.append(sh)

	var slice := SimTypes.TrackChunkSliceData.new()
	slice.s_start = 0.0
	slice.s_end = 60.0
	slice.sample_start_index = 0
	slice.sample_end_index = sc.samples.size() - 1
	var mats := TrackMaterials.new()
	var built: TrackRendererProvider.ChunkBuildOutput = ToyPlasticTrackProvider.build_chunk_output(sc, slice, mats, 0.36, null, false)
	var gantry_batch: TrackRendererProvider.PropBatch = built.get_or_create_batch(ToyPlasticTrackProvider.LAYER_SWEEPER_GANTRIES)
	var arm_batch: TrackRendererProvider.PropBatch = built.get_or_create_batch(ToyPlasticTrackProvider.LAYER_SWEEPER_ARMS)
	assert_fn.call(gantry_batch.transforms.size() == 1, "ToyPlasticTrackProvider emits 1 sweeper gantry")
	assert_fn.call(arm_batch.transforms.size() == 1 and arm_batch.custom_data.size() == 1, "ToyPlasticTrackProvider emits 1 sweeper arm with custom motion metadata")

	var renderer := TrackChunkRenderer.new()
	renderer.setup_course(sc, null, {}, null, "day")
	renderer.update_visuals(0.016, 1.0, 0.0)
	var arm_layer := renderer._prop_layers.get(ToyPlasticTrackProvider.LAYER_SWEEPER_ARMS, null) as TrackChunkRenderer._PropLayer
	if arm_layer != null and arm_layer.mm != null and arm_layer.active_count > 0:
		var x0: float = renderer.compute_sweeper_arm_transform(0, 0.0).origin.x
		var x1: float = renderer.compute_sweeper_arm_transform(0, 0.75).origin.x
		assert_fn.call(absf(x1 - x0) > 0.25, "TrackChunkRenderer animates sweeper arm transform across sim_time (x0=%.3f x1=%.3f)" % [x0, x1])
	renderer.teardown()
	renderer.free()
