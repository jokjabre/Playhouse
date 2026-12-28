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
			shelf_endcap, 0, 0, 0, "toy-plastic", 0.87, 0.72, 220.0, 360.0, "downhill", "shelf-slot"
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
		photo_endcap, 0, 0, 0, "toy-plastic", 0.87, 0.72, 180.0, 320.0, "flat", "photoshoot-stop"
	)
	assert_fn.call(
		flat_photo != null and flat_photo.samples[0].pos.y < 5.0 and flat_photo.finale_pad != null and flat_photo.finale_pad.id == KidsBedroomBlueprint.PAD_FLOOR_ID,
		"kids-bedroom flat photoshoot-stop uses grounded start and bedroom-floor-pad"
	)
	var flat_water := TrackRouter.build_routed_course(
		bp, "mixed", 9.8, 27182, "kb-water", "KB Water", "", "medium",
		water_endcap, 0, 0, 0, "toy-plastic", 0.87, 0.72, 180.0, 320.0, "flat", "water-splash"
	)
	assert_fn.call(
		flat_water != null and flat_water.finale_pad != null and flat_water.finale_pad.id == KidsBedroomBlueprint.PAD_FLOOR_ID,
		"kids-bedroom water-splash selects bedroom-floor-pad"
	)

	# 3. Long pursuit sprint (440m+) at wide width (9.8m)
	var long_pursuit := TrackRouter.build_routed_course(
		bp, "mixed", 9.8, 55555, "kb-pursuit", "KB Pursuit", "", "long",
		photo_endcap, 0, 0, 0, "toy-plastic", 0.87, 0.72, 440.0, 620.0, "rolling", "photoshoot-stop"
	)
	assert_fn.call(
		long_pursuit != null and long_pursuit.total_length >= 360.0 and long_pursuit.samples.size() > 40,
		"kids-bedroom long pursuit generates extended indoor route (len=%.1fm)" % (long_pursuit.total_length if long_pursuit != null else 0.0)
	)

	# 4. Enclosed circuit with native shelf-slot spur
	var circuit := TrackCircuitBuilder.build_circuit(
		bp, "flow", 9.8, 77777, "kb-circuit", "KB Circuit", "", "medium", true,
		shelf_endcap, 180.0, 340.0, "rolling", 0, 0, 0, "toy-plastic", 0.87, 0.72, "shelf-slot"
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
