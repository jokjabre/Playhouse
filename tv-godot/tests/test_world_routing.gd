class_name TestWorldRouting extends RefCounted
## Headless unit tests for F2: LocationSpatialBlueprint, ObstacleVolume, TrackRouter,
## TrackCircuitBuilder, SpatialIndex seam wrap-around, and OverSeaBlueprint legacy parity.


func run_tests(assert_fn: Callable) -> void:
	_test_obstacle_volume_geometry(assert_fn)
	_test_bedroom_router_25_seeds(assert_fn)
	_test_closed_circuit_and_seam_wrap(assert_fn)
	_test_over_sea_legacy_parity(assert_fn)
	_test_blueprint_registry_fallback(assert_fn)
	_test_kids_bedroom_routing_and_circuits(assert_fn)
	_test_kids_bedroom_options_matrix(assert_fn)
	_test_backyard_blueprint_and_routing(assert_fn)


func _make_synthetic_bedroom_blueprint() -> LocationBlueprint.LocationSpatialBlueprint:
	var bp := LocationBlueprint.LocationSpatialBlueprint.new()
	bp.location_id = "bedroom-test"
	bp.is_enclosed = true
	bp.capabilities = PackedStringArray(["enclosed", "walls", "shelf-wall", "floor"])
	bp.world_bounds = AABB(Vector3(-40.0, 0.0, -40.0), Vector3(80.0, 52.0, 80.0))
	bp.floor_y = 0.0
	bp.min_track_y = 2.0
	bp.max_track_y = 38.0
	bp.out_of_bounds_y = -0.5

	# Desk AABB obstacle (center near X=4, Z=8) and cylindrical chair obstacle (near X=-10, Z=-8)
	bp.obstacles = [
		LocationBlueprint.ObstacleVolume.make_aabb(
			"desk",
			Vector3(4.0, 5.0, 8.0),
			Vector3(6.0, 5.0, 4.0),
			true,
			true
		),
		LocationBlueprint.ObstacleVolume.make_cylinder(
			"chair",
			Vector3(-10.0, 4.5, -8.0),
			3.8,
			4.5,
			true,
			true
		),
	]

	bp.start_anchors = [
		LocationBlueprint.PoseAnchor.make("bed-launch", Vector3(-28.0, 12.0, -24.0), 0.15),
	]

	bp.anchors = [
		LocationBlueprint.LandmarkAnchor.make(
			"under-desk",
			Vector3(-8.0, 3.0, 18.0),
			0.2,
			Vector3(14.0, 3.0, 18.0),
			0.1,
			1.5,
			3.0
		),
		LocationBlueprint.LandmarkAnchor.make(
			"bookshelf-loop",
			Vector3(24.0, 10.0, 12.0),
			-1.4,
			Vector3(24.0, 8.0, -8.0),
			-1.6,
			1.2,
			3.0
		),
	]

	bp.finale_pads = [
		LocationBlueprint.FinalePadSlot.make(
			"shelf-pad",
			Vector3(18.0, 6.0, -26.0),
			PI,
			AABB(Vector3(-2.0, 0.0, -34.0), Vector3(22.0, 16.0, 16.0)),
			0.0,
			false
		),
	]

	bp.camera_hints.distance_scale = 0.72
	bp.camera_hints.height_scale = 0.78
	bp.camera_hints.min_cam_y = 2.4
	bp.camera_hints.max_cam_y = 44.0
	bp.camera_hints.allow_outside_bounds = false
	bp.camera_hints.camera_bounds_aabb = AABB(Vector3(-37.0, 2.0, -37.0), Vector3(74.0, 44.0, 74.0))
	bp.camera_hints.sightline_cutout_enabled = true
	bp.camera_hints.sightline_cutout_radius = 2.8
	return bp


func _test_obstacle_volume_geometry(assert_fn: Callable) -> void:
	var box := LocationBlueprint.ObstacleVolume.make_aabb("box", Vector3(0.0, 5.0, 0.0), Vector3(3.0, 4.0, 2.0))
	assert_fn.call(box.contains_point(Vector3(0.0, 5.0, 0.0)), "AABB ObstacleVolume contains center")
	assert_fn.call(not box.contains_point(Vector3(5.0, 5.0, 0.0)), "AABB ObstacleVolume excludes outside point")
	assert_fn.call(box.intersects_segment(Vector3(-10.0, 5.0, 0.0), Vector3(10.0, 5.0, 0.0)), "Segment crossing AABB intersects")
	assert_fn.call(not box.intersects_segment(Vector3(-10.0, 12.0, 0.0), Vector3(10.0, 12.0, 0.0)), "Segment above AABB misses")

	var cyl := LocationBlueprint.ObstacleVolume.make_cylinder("cyl", Vector3(5.0, 4.0, -5.0), 2.5, 4.0)
	assert_fn.call(cyl.contains_point(Vector3(6.0, 4.0, -4.0)), "Cylinder ObstacleVolume contains interior point")
	assert_fn.call(not cyl.contains_point(Vector3(9.0, 4.0, -5.0)), "Cylinder ObstacleVolume excludes outside point")
	assert_fn.call(cyl.intersects_segment(Vector3(0.0, 4.0, -5.0), Vector3(10.0, 4.0, -5.0)), "Segment crossing cylinder intersects")
	assert_fn.call(not cyl.intersects_segment(Vector3(0.0, 4.0, 2.0), Vector3(10.0, 4.0, 2.0)), "Segment beside cylinder misses")


func _test_bedroom_router_25_seeds(assert_fn: Callable) -> void:
	var bp := _make_synthetic_bedroom_blueprint()
	var pad := bp.finale_pads[0]
	var pad_dir := Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)).normalized()

	var all_inside: bool = true
	var all_clear_obstacles: bool = true
	var all_docked_pos: bool = true
	var all_docked_yaw: bool = true
	var first_failure: String = ""

	for i in range(25):
		var seed_val: int = 1000 + i * 7919
		var course := TrackRouter.build_routed_course(bp, "anything", 2, seed_val)
		if course == null or course.samples.size() < 20:
			all_inside = false
			first_failure = "seed %d produced empty course" % seed_val
			break

		var min_p := bp.world_bounds.position
		var max_p := bp.world_bounds.position + bp.world_bounds.size
		for smp in course.samples:
			if smp.pos.x < min_p.x or smp.pos.x > max_p.x or smp.pos.z < min_p.z or smp.pos.z > max_p.z:
				all_inside = false
				if first_failure.is_empty():
					first_failure = "seed %d sample %s outside XZ bounds" % [seed_val, str(smp.pos)]
			if smp.pos.y < bp.world_bounds.position.y or smp.pos.y > max_p.y:
				all_inside = false
				if first_failure.is_empty():
					first_failure = "seed %d sample %s outside Y bounds" % [seed_val, str(smp.pos)]
			for obs in bp.obstacles:
				if obs.contains_point(smp.pos, 0.0, 0.0, 0.0):
					all_clear_obstacles = false
					if first_failure.is_empty():
						first_failure = "seed %d sample %s penetrated obstacle %s" % [seed_val, str(smp.pos), obs.id]

		var last_smp := course.samples[course.samples.size() - 1]
		var pos_err: float = last_smp.pos.distance_to(pad.entry_pos)
		if pos_err > 0.5:
			all_docked_pos = false
			if first_failure.is_empty():
				first_failure = "seed %d finish pos error %.3f > 0.5" % [seed_val, pos_err]

		var last_flat := Vector3(last_smp.tangent.x, 0.0, last_smp.tangent.z).normalized()
		var yaw_dot: float = clampf(last_flat.dot(pad_dir), -1.0, 1.0)
		var yaw_err_deg: float = rad_to_deg(acos(yaw_dot))
		if yaw_err_deg > 10.0:
			all_docked_yaw = false
			if first_failure.is_empty():
				first_failure = "seed %d finish yaw error %.2f deg > 10 deg" % [seed_val, yaw_err_deg]

	assert_fn.call(all_inside, "TrackRouter keeps all samples inside enclosed bounds across 25 seeds (%s)" % first_failure)
	assert_fn.call(all_clear_obstacles, "TrackRouter clears all AABB/cylinder obstacles across 25 seeds (%s)" % first_failure)
	assert_fn.call(all_docked_pos, "TrackRouter docks within 0.5m of FinalePadSlot across 25 seeds (%s)" % first_failure)
	assert_fn.call(all_docked_yaw, "TrackRouter aligns within 10 deg of FinalePadSlot yaw across 25 seeds (%s)" % first_failure)


func _test_closed_circuit_and_seam_wrap(assert_fn: Callable) -> void:
	var bp := _make_synthetic_bedroom_blueprint()
	var circuit := TrackCircuitBuilder.build_circuit(bp, "anything", 2, 424242, "", "", "", "", true)
	assert_fn.call(circuit != null and circuit.is_closed_loop, "TrackCircuitBuilder sets is_closed_loop=true")
	assert_fn.call(circuit.topology == "circuit", "TrackCircuitBuilder sets topology='circuit'")
	assert_fn.call(circuit.lap_length > 40.0, "Closed circuit has valid lap_length")
	assert_fn.call(circuit.samples.size() >= 40, "Closed circuit has dense samples")

	var first := circuit.samples[0]
	var last := circuit.samples[circuit.samples.size() - 1]
	var pos_err: float = first.pos.distance_to(last.pos)
	var tan_dot: float = clampf(first.tangent.normalized().dot(last.tangent.normalized()), -1.0, 1.0)
	var tan_err_deg: float = rad_to_deg(acos(tan_dot))
	assert_fn.call(pos_err < 0.05, "Closed circuit C0 seam error < 0.05m (got %.4f)" % pos_err)
	assert_fn.call(tan_err_deg < 3.0, "Closed circuit C1 tangent seam error < 3 deg (got %.3f)" % tan_err_deg)

	# Wrap-around sampling at negative s and s > lap_length
	var s_wrap_hi := SimTypes.TrackSampleData.new()
	var s_base := SimTypes.TrackSampleData.new()
	var s_wrap_lo := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(circuit, 5.0, s_base)
	TrackGeometry.sample_track_at_s_into(circuit, circuit.lap_length + 5.0, s_wrap_hi)
	TrackGeometry.sample_track_at_s_into(circuit, -3.0, s_wrap_lo)
	var s_near_end := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(circuit, circuit.lap_length - 3.0, s_near_end)

	assert_fn.call(
		s_base.pos.distance_to(s_wrap_hi.pos) < 0.05,
		"sample_track_at_s_into wraps s > lap_length seamlessly"
	)
	assert_fn.call(
		s_wrap_lo.pos.distance_to(s_near_end.pos) < 0.05,
		"sample_track_at_s_into wraps negative s seamlessly"
	)

	# Fast RigidBody lookup also wraps seamlessly
	var fast_a := SimTypes.TrackSampleData.new()
	var fast_b := SimTypes.TrackSampleData.new()
	RigidBody.sample_track_fast_into(circuit, 7.5, fast_a)
	RigidBody.sample_track_fast_into(circuit, circuit.lap_length + 7.5, fast_b)
	assert_fn.call(
		fast_a.pos.distance_to(fast_b.pos) < 0.05,
		"RigidBody.sample_track_fast_into wraps s > lap_length seamlessly"
	)

	# SpatialIndex seam wrap-around neighbor discovery
	var r_start := StartingGrid.GridRacerState.new()
	r_start.id = "car-start"
	r_start.s = 1.5
	var r_end := StartingGrid.GridRacerState.new()
	r_end.id = "car-end"
	r_end.s = circuit.lap_length - 1.5
	var seam_racers: Array = [r_start, r_end]
	var idx := SpatialIndex.build_track_spatial_index(seam_racers, null, [], circuit.lap_length)
	var found_neighbor: Array[int] = []
	SpatialIndex.for_each_nearby_by_s(
		seam_racers,
		idx,
		0,
		6.0,
		6.0,
		func(_other: SimTypes.RacerStateData, other_i: int, _ds: float) -> bool:
			found_neighbor.append(other_i)
			return false
	)
	assert_fn.call(
		found_neighbor.has(1),
		"TrackSpatialIndex finds neighbor across closed-loop seam"
	)

	# Finish spur tangent match
	assert_fn.call(circuit.finale_spur != null and circuit.finale_spur.samples.size() >= 6, "Closed circuit builds finale_spur when requested")
	if circuit.finale_spur != null and not circuit.finale_spur.samples.is_empty():
		var branch_smp := SimTypes.TrackSampleData.new()
		TrackGeometry.sample_track_at_s_into(circuit, circuit.spur_branch_s, branch_smp)
		var spur_start: SimTypes.TrackSampleData = circuit.finale_spur.samples[0]
		assert_fn.call(
			branch_smp.pos.distance_to(spur_start.pos) < 0.25,
			"Finish spur starts right at circuit branch point"
		)


func _test_over_sea_legacy_parity(assert_fn: Callable) -> void:
	var legacy := TrackGenerator.resolve_course("anything", "random", 104729, 1, 2, null)
	var via_bp := TrackGenerator.resolve_course("anything", "random", 104729, 1, 2, null, OverSeaBlueprint.create(), "sprint")
	assert_fn.call(
		legacy.samples.size() == via_bp.samples.size(),
		"OverSeaBlueprint preserves exact sample count for locked seed"
	)
	assert_fn.call(
		absf(legacy.total_length - via_bp.total_length) < 0.001,
		"OverSeaBlueprint preserves exact total_length for locked seed"
	)
	assert_fn.call(
		legacy.samples[legacy.samples.size() - 1].pos.distance_to(via_bp.samples[via_bp.samples.size() - 1].pos) < 0.001,
		"OverSeaBlueprint preserves exact final sample position"
	)


func _test_blueprint_registry_fallback(assert_fn: Callable) -> void:
	var reg := LocationBlueprintRegistry.new()
	assert_fn.call(reg.has_blueprint("over-sea"), "LocationBlueprintRegistry registers built-in over-sea")
	assert_fn.call(reg.has_blueprint("kids-bedroom"), "LocationBlueprintRegistry registers built-in kids-bedroom")
	assert_fn.call(reg.has_blueprint("backyard"), "LocationBlueprintRegistry registers built-in backyard")
	var bp := reg.get_blueprint("non-existent-location")
	assert_fn.call(bp != null and bp.location_id == "over-sea", "Unknown location falls back to over-sea blueprint")


func _test_kids_bedroom_routing_and_circuits(assert_fn: Callable) -> void:
	var bp := KidsBedroomBlueprint.create()
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var shelf_ctrl := ScriptedSlotFinale.new()
	var shelf_endcap := shelf_ctrl.get_endcap_spec(FinaleTypes.BINDING_NATIVE)
	var photo_ctrl := AssistedStopFinale.new()
	var photo_endcap := photo_ctrl.get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)
	var water_ctrl := WaterSplashFinale.new()
	var water_endcap := water_ctrl.get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)

	# 1. Downhill sprint -> elevated start, docks on bedroom-native-shelf-pad
	var all_sprint_ok: bool = true
	var sprint_fail: String = ""
	var saw_under_obstacle: bool = false
	for seed_val in [101, 2027, 4242, 8888, 12345]:
		var course := TrackRouter.build_routed_course(
			bp, "mixed", 9.8, seed_val, "kb-dh-%d" % seed_val, "KB", "", "medium",
			shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 220.0, 360.0, "downhill", "shelf-slot"
		)
		if course == null or course.samples.size() < 20:
			all_sprint_ok = false
			sprint_fail = "seed %d empty course" % seed_val
			break
		if course.samples[0].pos.y < 10.0:
			all_sprint_ok = false
			sprint_fail = "seed %d downhill start not elevated (y=%.2f)" % [seed_val, course.samples[0].pos.y]
		if course.finale_pad == null or course.finale_pad.id != KidsBedroomBlueprint.PAD_NATIVE_SHELF_ID:
			all_sprint_ok = false
			sprint_fail = "seed %d shelf-slot did not select native shelf pad" % seed_val
		for smp in course.samples:
			if smp.pos.x < min_p.x or smp.pos.x > max_p.x or smp.pos.z < min_p.z or smp.pos.z > max_p.z or smp.pos.y < min_p.y or smp.pos.y > max_p.y:
				all_sprint_ok = false
				sprint_fail = "seed %d sample out of bounds %s" % [seed_val, str(smp.pos)]
				break
			for obs in bp.obstacles:
				if obs.contains_point(smp.pos, 0.0, 0.0, 0.0):
					all_sprint_ok = false
					sprint_fail = "seed %d sample hit obstacle %s at %s" % [seed_val, obs.id, str(smp.pos)]
					break
			if smp.pos.y < 6.0 and smp.pos.x > -44.0 and smp.pos.x < -16.0 and smp.pos.z > -16.0 and smp.pos.z < 24.0:
				saw_under_obstacle = true
			if smp.pos.y < 10.0 and smp.pos.x > 12.0 and smp.pos.x < 44.0 and smp.pos.z > -36.0 and smp.pos.z < -20.0:
				saw_under_obstacle = true

	assert_fn.call(all_sprint_ok, "kids-bedroom downhill shelf-slot sprints stay clear inside bounds (%s)" % sprint_fail)
	assert_fn.call(saw_under_obstacle, "kids-bedroom routes route underneath bed-mattress or study-desk-top")

	# 2. Grounded flat sprint with adaptive photoshoot-stop & water-splash -> bedroom-floor-pad
	var flat_photo := TrackRouter.build_routed_course(
		bp, "mixed", 9.8, 31415, "kb-photo", "KB Photo", "", "medium",
		photo_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 180.0, 320.0, "flat", "photoshoot-stop"
	)
	assert_fn.call(
		flat_photo != null and flat_photo.samples[0].pos.y < 5.0 and flat_photo.finale_pad != null and flat_photo.finale_pad.id == KidsBedroomBlueprint.PAD_FLOOR_ID,
		"kids-bedroom flat photoshoot-stop uses grounded start and bedroom-floor-pad"
	)
	var flat_water := TrackRouter.build_routed_course(
		bp, "mixed", 9.8, 27182, "kb-water", "KB Water", "", "medium",
		water_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 180.0, 320.0, "flat", "water-splash"
	)
	assert_fn.call(
		flat_water != null and flat_water.finale_pad != null and flat_water.finale_pad.id == KidsBedroomBlueprint.PAD_FLOOR_ID,
		"kids-bedroom water-splash selects bedroom-floor-pad"
	)

	# 3. Long pursuit sprint (440m+) at wide width (9.8m)
	var long_pursuit := TrackRouter.build_routed_course(
		bp, "mixed", 9.8, 55555, "kb-pursuit", "KB Pursuit", "", "long",
		photo_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 440.0, 620.0, "rolling", "photoshoot-stop"
	)
	assert_fn.call(
		long_pursuit != null and long_pursuit.total_length >= 360.0 and long_pursuit.samples.size() > 40,
		"kids-bedroom long pursuit generates extended indoor route (len=%.1fm)" % (long_pursuit.total_length if long_pursuit != null else 0.0)
	)

	# 4. Enclosed circuit with native shelf-slot spur
	var circuit := TrackCircuitBuilder.build_circuit(
		bp, "flow", 9.8, 77777, "kb-circuit", "KB Circuit", "", "medium", true,
		shelf_endcap, 180.0, 340.0, "rolling", 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, "shelf-slot"
	)
	var circ_ok: bool = circuit != null and circuit.is_closed_loop and circuit.samples.size() >= 40
	var circ_err: String = ""
	if circ_ok:
		for smp in circuit.samples:
			if smp.pos.x < min_p.x or smp.pos.x > max_p.x or smp.pos.z < min_p.z or smp.pos.z > max_p.z:
				circ_ok = false
				circ_err = "circuit sample outside bounds %s" % str(smp.pos)
				break
			for obs in bp.obstacles:
				if obs.contains_point(smp.pos, 0.0, 0.0, 0.0):
					circ_ok = false
					circ_err = "circuit sample hit %s at %s" % [obs.id, str(smp.pos)]
					break
	assert_fn.call(circ_ok, "kids-bedroom closed circuit stays clear of all room obstacles (%s)" % circ_err)
	assert_fn.call(
		circuit != null and circuit.finale_pad != null and circuit.finale_pad.id == KidsBedroomBlueprint.PAD_NATIVE_SHELF_ID,
		"kids-bedroom circuit shelf-slot targets bedroom-native-shelf-pad"
	)

	# 5. Smoothness & zero same-level self-overlap regression invariants at medium width (6.4m)
	var medium_w: float = 6.4
	var smooth_ok: bool = true
	var smooth_err: String = ""
	for seed_val in [77, 101, 202, 303, 404]:
		var dh_med := TrackRouter.build_routed_course(
			bp, "mixed", medium_w, seed_val, "kb-dh-med-%d" % seed_val, "KB", "", "medium",
			shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 220.0, 360.0, "downhill", "shelf-slot"
		)
		smooth_err = _check_kids_bedroom_route_invariants("dh_shelf[%d]" % seed_val, dh_med, bp, medium_w)
		if not smooth_err.is_empty():
			smooth_ok = false
			break
	if smooth_ok:
		var flat_med := TrackRouter.build_routed_course(
			bp, "mixed", medium_w, 77, "kb-flat-med", "KB", "", "medium",
			photo_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 180.0, 320.0, "flat", "photoshoot-stop"
		)
		smooth_err = _check_kids_bedroom_route_invariants("flat_photo[77]", flat_med, bp, medium_w)
		smooth_ok = smooth_err.is_empty()
	if smooth_ok:
		var long_photo_med := TrackRouter.build_routed_course(
			bp, "mixed", medium_w, 77, "kb-lp-photo", "KB", "", "long",
			photo_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 440.0, 620.0, "rolling", "photoshoot-stop"
		)
		smooth_err = _check_kids_bedroom_route_invariants("long_photo[77]", long_photo_med, bp, medium_w)
		smooth_ok = smooth_err.is_empty()
	if smooth_ok:
		var long_shelf_med := TrackRouter.build_routed_course(
			bp, "mixed", medium_w, 77, "kb-lp-shelf", "KB", "", "long",
			shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 440.0, 620.0, "downhill", "shelf-slot"
		)
		smooth_err = _check_kids_bedroom_route_invariants("long_shelf[77]", long_shelf_med, bp, medium_w)
		smooth_ok = smooth_err.is_empty()
	assert_fn.call(
		smooth_ok,
		"kids-bedroom 6.4m routes have zero teleports, zero kinks, zero obstacle hits, and zero same-level overlaps (%s)" % smooth_err
	)

	# 6. Elevation & seed variety invariants even when native shelf-slot finale is selected
	var flat_shelf_starts: Dictionary = {}
	var flat_shelf_ok: bool = true
	var flat_shelf_err: String = ""
	for seed_val in [1, 7, 13, 42, 77, 101]:
		var fs := TrackRouter.build_routed_course(
			bp, "mixed", medium_w, seed_val, "kb-flat-shelf-%d" % seed_val, "KB Flat", "", "medium",
			shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 240.0, 440.0, "flat", "shelf-slot"
		)
		var inv_err := _check_kids_bedroom_route_invariants("flat_shelf[%d]" % seed_val, fs, bp, medium_w)
		if not inv_err.is_empty():
			flat_shelf_ok = false
			flat_shelf_err = inv_err
			break
		var s0: Vector3 = fs.samples[0].pos
		if s0.y >= 3.5:
			flat_shelf_ok = false
			flat_shelf_err = "flat_shelf[%d] start not grounded (y=%.2f)" % [seed_val, s0.y]
			break
		flat_shelf_starts["%d,%d" % [int(round(s0.x)), int(round(s0.z))]] = true
	assert_fn.call(
		flat_shelf_ok and flat_shelf_starts.size() >= 2,
		"kids-bedroom flat + shelf-slot stays grounded and varies across seeds (starts=%d %s)" % [flat_shelf_starts.size(), flat_shelf_err]
	)

	var roll_shelf := TrackRouter.build_routed_course(
		bp, "hill-jumps", medium_w, 77, "kb-roll-shelf", "KB Roll", "", "medium",
		shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 240.0, 440.0, "rolling", "shelf-slot"
	)
	var roll_max_y: float = -10.0
	for smp in roll_shelf.samples:
		roll_max_y = maxf(roll_max_y, smp.pos.y)
	assert_fn.call(
		_check_kids_bedroom_route_invariants("roll_shelf[77]", roll_shelf, bp, medium_w).is_empty()
		and roll_shelf.samples[0].pos.y < 3.5
		and roll_max_y >= 6.5,
		"kids-bedroom rolling + shelf-slot starts grounded and creates hills (max_y=%.2f)" % roll_max_y
	)


func _check_kids_bedroom_route_invariants(
	label: String,
	course: SimTypes.TrackCourseData,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	track_width: float
) -> String:
	if course == null or course.samples.size() < 24:
		return "%s produced too few samples" % label
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var smps := course.samples
	var n: int = smps.size()
	for i in range(n):
		var p: Vector3 = smps[i].pos
		if p.x < min_p.x or p.x > max_p.x or p.y < min_p.y or p.y > max_p.y or p.z < min_p.z or p.z > max_p.z:
			return "%s sample %d out of bounds %s" % [label, i, str(p)]
		for obs in bp.obstacles:
			if obs.contains_point(p, 0.0, 0.0, 0.0):
				return "%s sample %d hit obstacle %s" % [label, i, obs.id]
		if i > 0:
			var d: float = smps[i - 1].pos.distance_to(p)
			if d > 1.2:
				return "%s teleport step %.2fm at i=%d" % [label, d, i]
			var t0 := Vector2(smps[i - 1].tangent.x, smps[i - 1].tangent.z)
			var t1 := Vector2(smps[i].tangent.x, smps[i].tangent.z)
			if t0.length() > 0.01 and t1.length() > 0.01:
				var ang: float = absf(acos(clampf(t0.normalized().dot(t1.normalized()), -1.0, 1.0)))
				if ang > 0.25:
					return "%s kink %.3frad at i=%d" % [label, ang, i]
	for i in range(n):
		for j in range(i + 24, n):
			var dx: float = smps[i].pos.x - smps[j].pos.x
			var dz: float = smps[i].pos.z - smps[j].pos.z
			var hdist: float = sqrt(dx * dx + dz * dz)
			if hdist < (track_width + 1.0) and absf(smps[i].pos.y - smps[j].pos.y) < 3.5:
				return "%s self-overlap i=%d vs j=%d (h=%.2f dy=%.2f)" % [label, i, j, hdist, absf(smps[i].pos.y - smps[j].pos.y)]
	return ""


func _test_kids_bedroom_options_matrix(assert_fn: Callable) -> void:
	var bp := KidsBedroomBlueprint.create()
	var shelf_endcap := ScriptedSlotFinale.new().get_endcap_spec(FinaleTypes.BINDING_NATIVE)
	var photo_endcap := AssistedStopFinale.new().get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)
	var med_w: float = 7.0

	# 1. All 6 track styles on rolling + shelf-slot (invariants + style differentiation)
	var style_max_y: Dictionary = {}
	var style_err: String = ""
	for sty in ["mixed", "flow", "hill-jumps", "stunts", "twisty", "highway"]:
		var c := TrackRouter.build_routed_course(
			bp, sty, med_w, 12345, "kb-sty-%s" % sty, "KB Style", "", "medium",
			shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 250.0, 420.0, "rolling", "shelf-slot"
		)
		var inv := _check_kids_bedroom_route_invariants("style[%s]" % sty, c, bp, med_w)
		if not inv.is_empty():
			style_err = inv
			break
		var my: float = -10.0
		for smp in c.samples:
			my = maxf(my, smp.pos.y)
		style_max_y[sty] = my
	assert_fn.call(
		style_err.is_empty() and style_max_y.size() == 6,
		"kids-bedroom all 6 track styles pass smoothness/clearance/overlap invariants (%s)" % style_err
	)
	if style_max_y.size() == 6:
		assert_fn.call(
			float(style_max_y["stunts"]) > float(style_max_y["hill-jumps"])
			and float(style_max_y["hill-jumps"]) > float(style_max_y["highway"]) + 1.0,
			"kids-bedroom stunts/hill-jumps crest higher than highway on rolling (stunts=%.1f hj=%.1f hwy=%.1f)" % [
				float(style_max_y["stunts"]), float(style_max_y["hill-jumps"]), float(style_max_y["highway"])
			]
		)

	# 2. All 4 length buckets across downhill, rolling, and flat (strict monotonic order + marathon 3-tier invariants)
	var len_buckets := [
		{"id": "short", "min": 120.0, "max": 250.0},
		{"id": "medium", "min": 250.0, "max": 420.0},
		{"id": "long", "min": 420.0, "max": 600.0},
		{"id": "marathon", "min": 600.0, "max": 1000.0},
	]
	for elev in ["downhill", "rolling", "flat"]:
		var lengths: Array[float] = []
		var err: String = ""
		var mar_max_y: float = 0.0
		var count: int = 3 if elev == "flat" else 4
		for bi in range(count):
			var b: Dictionary = len_buckets[bi]
			var c := TrackRouter.build_routed_course(
				bp, "mixed", med_w, 12345, "kb-len-%s-%s" % [elev, str(b["id"])], "KB Len", "", str(b["id"]),
				shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72,
				float(b["min"]), float(b["max"]), elev, "shelf-slot"
			)
			var inv := _check_kids_bedroom_route_invariants("%s_%s" % [elev, str(b["id"])], c, bp, med_w)
			if not inv.is_empty():
				err = inv
				break
			lengths.append(c.total_length)
			if str(b["id"]) == "marathon":
				for smp in c.samples:
					mar_max_y = maxf(mar_max_y, smp.pos.y)
		var ordered: bool = err.is_empty() and lengths.size() == count
		if ordered:
			for k in range(1, lengths.size()):
				if lengths[k] <= lengths[k - 1] + 20.0:
					ordered = false
					err = "non-monotonic lengths %s" % str(lengths)
					break
		assert_fn.call(
			ordered,
			"kids-bedroom %s length buckets ordered cleanly with zero defects (%s | %s)" % [elev, str(lengths), err]
		)
		if elev != "flat":
			assert_fn.call(
				mar_max_y >= 26.0,
				"kids-bedroom %s marathon reaches 3rd sky tier (max_y=%.1f)" % [elev, mar_max_y]
			)

	# 3. All 4 supported width buckets (single, narrow, medium, wide)
	var wid_ok: bool = true
	var wid_err: String = ""
	for wid in [1.4, 4.2, 7.0, 9.8]:
		var c := TrackRouter.build_routed_course(
			bp, "mixed", wid, 12345, "kb-wid-%.1f" % wid, "KB Wid", "", "medium",
			shelf_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 250.0, 420.0, "downhill", "shelf-slot"
		)
		var min_gap: int = int(ceil(maxf(wid * 2.5, 15.6) / 0.65))
		var inv := _check_course_smooth_and_clear("wid[%.1f]" % wid, c, bp, wid, min_gap, false)
		if not inv.is_empty():
			wid_ok = false
			wid_err = inv
			break
		if absf(c.track_width_meters - wid) > 0.05:
			wid_ok = false
			wid_err = "expected width %.1f got %.1f" % [wid, c.track_width_meters]
			break
	assert_fn.call(wid_ok, "kids-bedroom single/narrow/medium/wide widths preserve width & clear room (%s)" % wid_err)

	# 4. Closed-loop circuits across flat/rolling and short/medium/long + styles
	var circ_configs := [
		{"id": "short_flat", "sty": "flow", "elev": "flat", "min": 120.0, "max": 250.0},
		{"id": "med_roll", "sty": "flow", "elev": "rolling", "min": 250.0, "max": 420.0},
		{"id": "long_roll", "sty": "twisty", "elev": "rolling", "min": 420.0, "max": 600.0},
	]
	var circ_lens: Dictionary = {}
	var circ_max_y: Dictionary = {}
	var circ_err: String = ""
	for cfg in circ_configs:
		var cc := TrackCircuitBuilder.build_circuit(
			bp, str(cfg["sty"]), med_w, 12345, "kb-circ-%s" % str(cfg["id"]), "KB Circ", "", "medium", true,
			shelf_endcap, float(cfg["min"]), float(cfg["max"]), str(cfg["elev"]), 0, 0, PackedStringArray(),
			"toy-plastic", 0.87, 0.72, "shelf-slot"
		)
		var inv := _check_course_smooth_and_clear("circ[%s]" % str(cfg["id"]), cc, bp, med_w, 28, true)
		if not inv.is_empty():
			circ_err = inv
			break
		var first_s := cc.samples[0]
		var last_s := cc.samples[cc.samples.size() - 1]
		if first_s.pos.distance_to(last_s.pos) > 0.08:
			circ_err = "circ[%s] C0 seam error %.3f" % [str(cfg["id"]), first_s.pos.distance_to(last_s.pos)]
			break
		circ_lens[str(cfg["id"])] = cc.total_length
		var cmy: float = -10.0
		for smp in cc.samples:
			cmy = maxf(cmy, smp.pos.y)
		circ_max_y[str(cfg["id"])] = cmy
	assert_fn.call(
		circ_err.is_empty()
		and float(circ_lens["short_flat"]) < float(circ_lens["med_roll"])
		and float(circ_lens["med_roll"]) < float(circ_lens["long_roll"])
		and float(circ_max_y["med_roll"]) > float(circ_max_y["short_flat"]) + 2.0,
		"kids-bedroom circuits scale short<medium<long, honor flat vs rolling, and have zero defects (%s | lens=%s)" % [circ_err, str(circ_lens)]
	)

	# 5. Floor-pad flat long route (no shelf apron overlap)
	var fl_long := TrackRouter.build_routed_course(
		bp, "mixed", med_w, 12345, "kb-fl-long-photo", "KB Flat Long", "", "long",
		photo_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.87, 0.72, 420.0, 600.0, "flat", "photoshoot-stop"
	)
	var fl_err := _check_course_smooth_and_clear("fl_long_photo", fl_long, bp, med_w, 28, false)
	assert_fn.call(
		fl_err.is_empty() and fl_long.total_length >= 220.0,
		"kids-bedroom flat long photoshoot-stop route stays clear and extended (len=%.1f %s)" % [
			fl_long.total_length if fl_long != null else 0.0, fl_err
		]
	)


func _check_course_smooth_and_clear(
	label: String,
	course: SimTypes.TrackCourseData,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	track_width: float,
	min_gap: int,
	is_closed: bool
) -> String:
	if course == null or course.samples.size() < 24:
		return "%s produced too few samples" % label
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var smps := course.samples
	var n: int = smps.size()
	for i in range(n):
		var p: Vector3 = smps[i].pos
		if p.x < min_p.x or p.x > max_p.x or p.y < min_p.y or p.y > max_p.y or p.z < min_p.z or p.z > max_p.z:
			return "%s sample %d out of bounds %s" % [label, i, str(p)]
		for obs in bp.obstacles:
			if obs.contains_point(p, 0.0, 0.0, 0.0):
				return "%s sample %d hit obstacle %s" % [label, i, obs.id]
		if i > 0:
			var t0 := Vector2(smps[i - 1].tangent.x, smps[i - 1].tangent.z)
			var t1 := Vector2(smps[i].tangent.x, smps[i].tangent.z)
			if t0.length() > 0.01 and t1.length() > 0.01:
				var ang: float = absf(acos(clampf(t0.normalized().dot(t1.normalized()), -1.0, 1.0)))
				if ang > 0.25:
					return "%s kink %.3frad at i=%d" % [label, ang, i]
	var thr: float = maxf(track_width * 0.85, 2.0)
	for i in range(0, n, 2):
		for j in range(i + min_gap, n, 2):
			if is_closed and (n - (j - i)) < min_gap:
				continue
			if absf(smps[i].pos.y - smps[j].pos.y) < 3.6:
				var dx: float = smps[i].pos.x - smps[j].pos.x
				var dz: float = smps[i].pos.z - smps[j].pos.z
				var hdist: float = sqrt(dx * dx + dz * dz)
				if hdist < thr:
					return "%s self-overlap i=%d vs j=%d (h=%.2f dy=%.2f)" % [label, i, j, hdist, absf(smps[i].pos.y - smps[j].pos.y)]
	return ""


func _test_backyard_blueprint_and_routing(assert_fn: Callable) -> void:
	var bp := BackyardBlueprint.create()
	assert_fn.call(bp.location_id == "backyard", "BackyardBlueprint location_id is backyard")
	assert_fn.call(not bp.is_enclosed, "BackyardBlueprint is open (not enclosed)")
	assert_fn.call(bp.support_style == "cinder-blocks", "BackyardBlueprint support_style is cinder-blocks")
	assert_fn.call(bp.has_capability("sky-open") and bp.has_capability("outdoor"), "BackyardBlueprint exposes sky-open and outdoor capabilities")
	assert_fn.call(not bp.has_capability("open-water"), "BackyardBlueprint omits open-water for adaptive water-canister tank")
	assert_fn.call(bp.world_bounds.size.is_equal_approx(Vector3(160.0, 64.0, 140.0)), "BackyardBlueprint world_bounds are 160x64x140m")
	assert_fn.call(is_equal_approx(bp.camera_hints.min_cam_y, 0.55), "BackyardBlueprint min_cam_y is 0.55m for under-track & finale-side")
	assert_fn.call(bp.obstacles.size() == 7, "BackyardBlueprint defines 7 named obstacles")
	assert_fn.call(bp.start_anchors.size() == 2, "BackyardBlueprint defines elevated-start and ground-start")
	assert_fn.call(bp.finale_pads.size() == 1 and bp.finale_pads[0].id == BackyardBlueprint.PAD_PATIO_ID, "BackyardBlueprint defines patio-pad finale slot")

	# Verify >= 10m obstacle-free lateral deck clearance beside elevated-start for side-lineup
	var start_pos := BackyardBlueprint.ELEVATED_START_POS
	var lateral_clear_ok: bool = true
	for dz in [-12.0, -8.0, -4.0, 0.0, 4.0, 8.0, 12.0]:
		if not bp.is_point_clear(Vector3(start_pos.x, start_pos.y, start_pos.z + dz), 0.7, 1.6):
			lateral_clear_ok = false
			break
	assert_fn.call(lateral_clear_ok, "BackyardBlueprint elevated-start has >= 12m clear deck space laterally for side-lineup")

	# Verify lateral tank sightlines on both sides of patio-pad are strictly obstacle-free for finale-side camera
	var pad_center := BackyardBlueprint.PATIO_PAD_BOUNDS.position + BackyardBlueprint.PATIO_PAD_BOUNDS.size * 0.5
	var tank_sightlines_clear: bool = true
	for obs in bp.obstacles:
		if obs.intersects_segment(Vector3(pad_center.x, 3.0, pad_center.z - 22.0), Vector3(pad_center.x, 3.0, pad_center.z + 22.0), 0.5):
			tank_sightlines_clear = false
			break
	assert_fn.call(tank_sightlines_clear, "BackyardBlueprint patio-pad has unobstructed lateral sightlines for finale-side camera")

	# Route downhill water-chute / water-splash sprint across multiple seeds
	var water_endcap := WaterSplashFinale.new().get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)
	var min_p := bp.world_bounds.position
	var max_p := bp.world_bounds.position + bp.world_bounds.size
	var downhill_ok: bool = true
	var downhill_err: String = ""
	for seed_val in [101, 777, 4242, 90210]:
		var course := TrackRouter.build_routed_course(
			bp, "slide-run", 1.4, seed_val, "by-dh-%d" % seed_val, "Backyard Slide", "", "short",
			water_endcap, 0, 0, PackedStringArray(), "water-chute", 0.55, 0.72, 120.0, 220.0, "downhill", "water-splash"
		)
		if course == null or course.samples.size() < 20:
			downhill_ok = false
			downhill_err = "seed %d empty course" % seed_val
			break
		if course.samples[0].pos.y < 12.0:
			downhill_ok = false
			downhill_err = "seed %d downhill did not use elevated-start (y=%.2f)" % [seed_val, course.samples[0].pos.y]
			break
		if course.finale_pad == null or course.finale_pad.id != BackyardBlueprint.PAD_PATIO_ID:
			downhill_ok = false
			downhill_err = "seed %d did not target patio-pad" % seed_val
			break
		for smp in course.samples:
			if smp.pos.x < min_p.x or smp.pos.x > max_p.x or smp.pos.y < min_p.y or smp.pos.y > max_p.y or smp.pos.z < min_p.z or smp.pos.z > max_p.z:
				downhill_ok = false
				downhill_err = "seed %d sample out of bounds %s" % [seed_val, str(smp.pos)]
				break
			for obs in bp.obstacles:
				if obs.contains_point(smp.pos, 0.0, 0.0, 0.0):
					downhill_ok = false
					downhill_err = "seed %d sample hit obstacle %s at %s" % [seed_val, obs.id, str(smp.pos)]
					break
			if not downhill_ok:
				break
		if not downhill_ok:
			break
	assert_fn.call(downhill_ok, "BackyardBlueprint downhill water-chute routes stay inside bounds & clear obstacles (%s)" % downhill_err)

	# Verify grounded flat Toy Plastic route uses ground-start and closed circuit clears all obstacles
	var photo_endcap := AssistedStopFinale.new().get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)
	var flat_course := TrackRouter.build_routed_course(
		bp, "flow", 7.0, 31415, "by-flat", "Backyard Flat", "", "medium",
		photo_endcap, 0, 0, PackedStringArray(), "toy-plastic", 0.36, 0.72, 220.0, 360.0, "flat", "photoshoot-stop"
	)
	assert_fn.call(
		flat_course != null and flat_course.samples[0].pos.y < 3.0 and flat_course.finale_pad != null and flat_course.finale_pad.id == BackyardBlueprint.PAD_PATIO_ID,
		"BackyardBlueprint flat sprint uses ground-start and targets patio-pad"
	)

	var circuit := TrackCircuitBuilder.build_circuit(
		bp, "flow", 7.0, 54321, "by-circuit", "Backyard Circuit", "", "medium", true,
		photo_endcap, 220.0, 380.0, "rolling", 0, 0, PackedStringArray(), "toy-plastic", 0.36, 0.72, "photoshoot-stop"
	)
	var circ_ok: bool = circuit != null and circuit.is_closed_loop and circuit.samples.size() >= 40
	var circ_err: String = ""
	if circ_ok:
		for smp in circuit.samples:
			if smp.pos.x < min_p.x or smp.pos.x > max_p.x or smp.pos.z < min_p.z or smp.pos.z > max_p.z:
				circ_ok = false
				circ_err = "circuit sample outside bounds %s" % str(smp.pos)
				break
			for obs in bp.obstacles:
				if obs.contains_point(smp.pos, 0.0, 0.0, 0.0):
					circ_ok = false
					circ_err = "circuit sample hit %s at %s" % [obs.id, str(smp.pos)]
					break
			if not circ_ok:
				break
	assert_fn.call(circ_ok, "BackyardBlueprint closed circuit stays clear of all yard obstacles (%s)" % circ_err)

