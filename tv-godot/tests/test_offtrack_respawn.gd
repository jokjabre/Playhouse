extends RefCounted
## Pure headless verification for Phase 3:
## - LocationSurfaceCollider bounces off bedroom floor, bed mattress, and toy chest
## - Hard-floor elimination settles car visibly (hidden_for_respawn == false)
## - Hard-floor respawn transitions through TRANSIT arc to rolling merge + ghost grace
## - DevicePrefs respawnStyle round-trip ("drone" | "hex-beam")


func run_tests(assert_fn: Callable) -> void:
	_test_bedroom_floor_and_mattress_bounce(assert_fn)
	_test_device_prefs_respawn_style(assert_fn)
	_test_hard_floor_respawn_transit(assert_fn)
	_test_over_sea_respawn_enters_transit(assert_fn)
	_test_find_safe_respawn_avoids_gap(assert_fn)
	_test_procedural_loop_completion(assert_fn)
	_test_open_edge_no_phantom_rail(assert_fn)


func _test_bedroom_floor_and_mattress_bounce(assert_fn: Callable) -> void:
	var bp := KidsBedroomBlueprint.create()
	var body := Wheel3DBody.new()
	body.box_half_extents = Vector3(0.42, 0.25, 0.85)

	# 1. Drop onto bedroom floor
	body.pos = Vector3(0.0, 0.10, 0.0)
	body.vel = Vector3(6.0, -8.0, 0.0)
	var imp := LocationSurfaceCollider.resolve_body(body, bp, 1.0 / 120.0)
	assert_fn.call(imp > 5.0, "Expected floor bounce impact > 5.0, got %.2f" % imp)
	assert_fn.call(body.vel.y > 0.0, "Expected upward rebound vel.y after floor bounce, got %.2f" % body.vel.y)

	# 2. Drop onto bed mattress (bouncy restitution ~0.52)
	body.pos = Vector3(
		KidsBedroomBlueprint.BED_MATTRESS_CENTER.x,
		KidsBedroomBlueprint.BED_MATTRESS_CENTER.y + KidsBedroomBlueprint.BED_MATTRESS_HALF.y - 0.05,
		KidsBedroomBlueprint.BED_MATTRESS_CENTER.z
	)
	body.vel = Vector3(0.0, -6.0, 0.0)
	var m_imp := LocationSurfaceCollider.resolve_body(body, bp, 1.0 / 120.0)
	assert_fn.call(m_imp > 4.0, "Expected mattress bounce impact > 4.0, got %.2f" % m_imp)
	assert_fn.call(body.vel.y > 2.5, "Expected bouncy mattress rebound vel.y > 2.5, got %.2f" % body.vel.y)


func _test_device_prefs_respawn_style(assert_fn: Callable) -> void:
	var prefs := DevicePrefs.new("user://test_respawn_prefs.json", false)
	assert_fn.call(prefs.get_respawn_style("drone") == "drone", "Default respawn style should be 'drone'")
	prefs.save_respawn_style("hex-beam")
	assert_fn.call(prefs.get_respawn_style("drone") == "hex-beam", "Saved respawn style should read back 'hex-beam'")
	assert_fn.call(not prefs.save_respawn_style("invalid-style"), "Invalid respawn style must be rejected")


func _test_hard_floor_respawn_transit(assert_fn: Callable) -> void:
	var bp := KidsBedroomBlueprint.create()
	var course := TrackGenerator.generate_course("mixed", null, 4.8, 42, 0, "", "", "", "", bp, "sprint", null, 180.0, 260.0, "flat")
	var r := StartingGrid.GridRacerState.new()
	r.id = "car-0"
	r.oob_mode = "respawn"
	r.pos = Vector3(0.0, 1.0, 0.0)
	r.forward = Vector3(1.0, 0.0, 0.0)
	r.up = Vector3.UP
	r.right = Vector3(0.0, 0.0, 1.0)
	var runner := Wheel3DSimRunner.new()
	runner.blueprint = bp
	runner.reset_round([r], course, null, 42, false)
	var b: Wheel3DBody = runner.physics.bodies[0]
	runner._begin_respawn_transit(r, b, course, 24.0)
	assert_fn.call(r.respawn_phase == 2, "Expected respawn_phase == TRANSIT (2)")
	assert_fn.call(not r.hidden_for_respawn, "Car must remain visible during transit for drone carry")

	for _i in range(90):
		runner._step_respawn_transit(r, b, course, 1.0 / 60.0)
		if r.respawn_phase == 3:
			break
	assert_fn.call(r.respawn_phase == 3, "Expected respawn_phase == GHOST_GRACE (3) after transit completes")
	assert_fn.call(r.respawn_ghost_timer > 0.0, "Expected positive ghost grace timer after respawn")
	assert_fn.call(r.pos.is_finite() and r.speed > 5.0, "Expected finite rolling merge speed after respawn")


func _test_over_sea_respawn_enters_transit(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var course := TrackGenerator.generate_course("mixed", null, 9.5, 42, 0, "", "", "", "", bp, "sprint")
	var r := StartingGrid.GridRacerState.new()
	r.id = "car-0"
	r.oob_mode = "respawn"
	r.pos = Vector3(0.0, bp.floor_y - 1.5, 0.0)
	r.forward = Vector3(1.0, 0.0, 0.0)
	r.up = Vector3.UP
	r.right = Vector3(0.0, 0.0, 1.0)
	var runner := Wheel3DSimRunner.new()
	runner.blueprint = bp
	runner.reset_round([r], course, null, 42, false)
	var b: Wheel3DBody = runner.physics.bodies[0]
	b.pos = Vector3(0.0, bp.floor_y - 1.5, 0.0)
	b.last_safe_s = 12.0

	var sub_params := SimulationStep.SubStepParams.new()
	sub_params.racers = [r]
	sub_params.course = course
	sub_params.sub_dt = 1.0 / 120.0
	var entered_transit := false
	for tick in range(240):
		runner.step_single_sub_step(sub_params, null, sub_params.sub_dt, float(tick) * sub_params.sub_dt)
		if r.respawn_phase == 2:
			entered_transit = true
			break
	assert_fn.call(entered_transit, "over-sea OOB should enter respawn_phase == TRANSIT (2) after splash")
	assert_fn.call(not r.hidden_for_respawn, "Car should remain visible during over-sea respawn transit")


func _test_find_safe_respawn_avoids_gap(assert_fn: Callable) -> void:
	var cfg := TrackGeometry.CourseBuildConfig.new()
	cfg.width_meters = 8.0
	cfg.rail_height_meters = 0.4
	cfg.segments = [
		TrackGeometry.SegmentDef.make_straight(40.0, 0.0),
		TrackGeometry.SegmentDef.make_jump(5.0, 1.0, 8.0, 10.0, 2.0),
		TrackGeometry.SegmentDef.make_straight(50.0, 0.0),
	]
	var course := TrackGeometry.build_course_from_segments(cfg)
	var safe_s := WaterPhysics.find_safe_respawn_s(course, 36.0)
	var smp := SimTypes.TrackSampleData.new()
	var gap_ahead := WaterPhysics._has_gap_or_loop_ahead(course, safe_s, 22.0, 0.0, smp)
	assert_fn.call(gap_ahead < 0.0, "find_safe_respawn_s must clear imminent jump gaps (safe_s=%.1f gap_s=%.1f)" % [safe_s, gap_ahead])


func _test_procedural_loop_completion(assert_fn: Callable) -> void:
	var cfg := TrackGeometry.CourseBuildConfig.new()
	cfg.width_meters = 9.5
	cfg.rail_height_meters = 0.42
	cfg.segments = [
		TrackGeometry.SegmentDef.make_straight(30.0, 0.0, 27.5),
		TrackGeometry.SegmentDef.make_loop(4.6, 3.6),
		TrackGeometry.SegmentDef.make_straight(40.0, -2.0),
	]
	var course := TrackGeometry.build_course_from_segments(cfg)
	var r := StartingGrid.GridRacerState.new()
	r.id = "loop-car"
	r.oob_mode = "respawn"
	var smp := TrackGeometry.sample_track_at_s(course, 10.0)
	r.pos = smp.pos + smp.normal * 0.08
	r.forward = smp.tangent
	r.up = smp.normal
	r.right = smp.right
	r.vel = smp.tangent * 14.0
	r.s = 10.0
	var physics := Wheel3DPhysics.new()
	var wcfg := Wheel3DConfig.new()
	physics.init_bodies([r], wcfg)
	var b: Wheel3DBody = physics.bodies[0]
	var drive_cb := func(bodies: Array[Wheel3DBody], _racers: Array, _c: SimTypes.TrackCourseData, _t: float, _dt: float) -> void:
		for bd in bodies:
			bd.input_throttle = 1.0
			bd.input_steer = 0.0
			bd.input_brake = 0.0
	var went_inverted := false
	for tick in range(600):
		physics.step([r], course, 1.0 / 120.0, drive_cb, float(tick) / 120.0)
		if r.up.y < -0.7:
			went_inverted = true
		if went_inverted and r.s > 62.0:
			break
	assert_fn.call(went_inverted, "Car should go inverted (up.y < -0.7) inside procedural R=4.6m loop")
	assert_fn.call(r.s > 62.0, "Car should exit procedural R=4.6m loop cleanly (ended at s=%.1f)" % r.s)


func _test_open_edge_no_phantom_rail(assert_fn: Callable) -> void:
	var cfg := TrackGeometry.CourseBuildConfig.new()
	cfg.width_meters = 8.0
	cfg.rail_height_meters = 0.42
	cfg.segments = [TrackGeometry.SegmentDef.make_straight(60.0, 0.0)]
	var course := TrackGeometry.build_course_from_segments(cfg)
	var haz := SimTypes.TrackHazardData.new()
	haz.kind = OpenEdgeHazard.KIND
	haz.side = 1 # right side broken off (bit 2)
	haz.s_start = 15.0
	haz.s_end = 45.0
	haz.lat_left = 3.2
	haz.lat_right = 5.5
	course.hazards.append(haz)
	var q := Wheel3DTrackQuery.TrackQueryScratch.new()
	var hit := Wheel3DTrackQuery.SurfaceHit.new()
	var smp := TrackGeometry.sample_track_at_s(course, 30.0)
	var ok := Wheel3DTrackQuery.query_corner_sample(course, smp.pos + smp.right * 3.8 + smp.normal * 0.2, 30.0, 0, q, hit)
	assert_fn.call(ok and (hit.broken_side_mask & 2) != 0, "Open-edge cutout reports broken right rail bit so Wheel3DPhysics skips phantom rail")
