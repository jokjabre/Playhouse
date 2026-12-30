class_name TestFinales extends RefCounted
## Headless unit tests for v5 Finale architecture: FinaleTypes, FinaleControllerRegistry,
## FinaleRigRegistry, WaterSplashFinale, AssistedStopFinale, ScriptedSlotFinale, NoneFinale,
## clear_step_outputs(), KinematicArcHelper, and SPLASHDOWN_SAFETY_CAP_SEC invariant.


func run_tests(assert_fn: Callable) -> void:
	_test_registries_and_bindings(assert_fn)
	_test_runtime_context_clear_step_outputs(assert_fn)
	_test_splashdown_safety_cap_invariant(assert_fn)
	_test_kinematic_arc_helper(assert_fn)
	_test_photoshoot_stop_and_shelf_slot_endcaps(assert_fn)
	_test_shelf_slot_arc_clearance_and_orientation(assert_fn)
	_test_adaptive_water_tank_pileup_and_drain_reset(assert_fn)


func _test_registries_and_bindings(assert_fn: Callable) -> void:
	var ctrl_reg := FinaleControllerRegistry.new()
	var ids := ctrl_reg.get_registered_ids()
	for expected_id in ["water-splash", "photoshoot-stop", "shelf-slot", "none"]:
		assert_fn.call(ids.has(expected_id), "FinaleControllerRegistry registers '%s'" % expected_id)

	var rig_reg := FinaleRigRegistry.new()
	assert_fn.call(rig_reg != null, "FinaleRigRegistry instantiates cleanly")

	var over_sea := OverSeaBlueprint.create()
	var water_ctrl := ctrl_reg.get_controller("water-splash")
	assert_fn.call(water_ctrl != null, "get_controller('water-splash') returns controller")
	assert_fn.call(
		FinaleControllerRegistry.resolve_binding(water_ctrl, over_sea) == FinaleTypes.BINDING_NATIVE,
		"water-splash binds natively on open-water over-sea stage"
	)

	var dry_bp := LocationBlueprint.LocationSpatialBlueprint.new()
	dry_bp.location_id = "dry-test-stage"
	dry_bp.capabilities = PackedStringArray(["indoor", "flat-floor"])
	assert_fn.call(
		FinaleControllerRegistry.resolve_binding(water_ctrl, dry_bp) == FinaleTypes.BINDING_ADAPTIVE,
		"water-splash falls back to adaptive rig on dry stage"
	)

	var shelf_ctrl := ctrl_reg.get_controller("shelf-slot")
	assert_fn.call(shelf_ctrl != null, "get_controller('shelf-slot') returns controller")
	assert_fn.call(
		FinaleControllerRegistry.resolve_binding(shelf_ctrl, over_sea) == FinaleTypes.BINDING_ADAPTIVE,
		"shelf-slot uses adaptive rig on over-sea stage"
	)

	var none_ctrl := ctrl_reg.get_controller("none")
	assert_fn.call(none_ctrl != null, "get_controller('none') returns NoneFinale")
	assert_fn.call(
		FinaleControllerRegistry.resolve_binding(none_ctrl, over_sea) == FinaleTypes.BINDING_NONE,
		"NoneFinale binds as none"
	)

	var kids_bedroom := KidsBedroomBlueprint.create()
	assert_fn.call(
		FinaleControllerRegistry.resolve_binding(shelf_ctrl, kids_bedroom) == FinaleTypes.BINDING_NATIVE,
		"shelf-slot binds natively on kids-bedroom stage"
	)
	assert_fn.call(
		FinaleControllerRegistry.resolve_binding(water_ctrl, kids_bedroom) == FinaleTypes.BINDING_ADAPTIVE,
		"water-splash binds adaptively on kids-bedroom stage"
	)

	var shelf_rig := ShelfSlotFinaleRig.new()
	var native_pad := KidsBedroomBlueprint.create_native_shelf_pad()
	shelf_rig.setup_rig(null, native_pad, FinaleTypes.BINDING_NATIVE, {}, "day")
	assert_fn.call(
		shelf_rig.get_child_count() == 0 and shelf_rig.get_draw_call_estimate() == 0,
		"ShelfSlotFinaleRig emits 0 duplicate geometry/draw calls when BINDING_NATIVE"
	)
	shelf_rig.setup_rig(null, native_pad, FinaleTypes.BINDING_ADAPTIVE, {}, "day")
	assert_fn.call(
		shelf_rig.get_child_count() > 0 and shelf_rig.get_draw_call_estimate() == 2,
		"ShelfSlotFinaleRig builds 2 draw calls when BINDING_ADAPTIVE"
	)
	shelf_rig.teardown_rig()
	shelf_rig.free()


func _test_runtime_context_clear_step_outputs(assert_fn: Callable) -> void:
	var ctx := FinaleTypes.FinaleRuntimeContext.new()
	ctx.camera_cue_active = true
	ctx.camera_exclude_finished_racers = true
	ctx.clear_step_outputs()
	assert_fn.call(not ctx.camera_cue_active, "clear_step_outputs resets camera_cue_active")
	assert_fn.call(
		not ctx.camera_exclude_finished_racers,
		"clear_step_outputs resets camera_exclude_finished_racers"
	)


func _test_splashdown_safety_cap_invariant(assert_fn: Callable) -> void:
	assert_fn.call(
		is_equal_approx(SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC, 11.0),
		"SimulationStep.SPLASHDOWN_SAFETY_CAP_SEC remains exactly 11.0s"
	)


func _test_kinematic_arc_helper(assert_fn: Callable) -> void:
	var start_pos := Vector3(0.0, 2.0, 0.0)
	var start_vel := Vector3(0.0, 0.0, 10.0)
	var target_pos := Vector3(0.0, 4.0, 12.0)
	var target_fwd := Vector3(0.0, 0.0, 1.0)
	var p0 := KinematicArcHelper.evaluate_front_entry_slot_arc(
		start_pos, start_vel, target_pos, target_fwd, 2.0, 2.5, 0.0
	)
	var p1 := KinematicArcHelper.evaluate_front_entry_slot_arc(
		start_pos, start_vel, target_pos, target_fwd, 2.0, 2.5, 1.0
	)
	assert_fn.call(p0.is_finite() and p1.is_finite(), "Front-entry slot arc returns finite endpoints")
	assert_fn.call(p0.distance_to(start_pos) < 0.05, "Front-entry slot arc starts at start_pos")
	assert_fn.call(p1.distance_to(target_pos) < 0.05, "Front-entry slot arc ends at target_pos")


func _test_photoshoot_stop_and_shelf_slot_endcaps(assert_fn: Callable) -> void:
	var ctrl_reg := FinaleControllerRegistry.new()
	var photo := ctrl_reg.get_controller("photoshoot-stop")
	assert_fn.call(photo != null, "photoshoot-stop controller exists")
	var photo_spec := photo.get_endcap_spec(FinaleTypes.BINDING_NATIVE)
	assert_fn.call(photo_spec != null, "photoshoot-stop returns endcap spec")
	assert_fn.call(photo_spec.approach_length > 0.0, "photoshoot-stop runway endcap has positive approach_length")

	var shelf := ctrl_reg.get_controller("shelf-slot")
	assert_fn.call(shelf != null, "shelf-slot controller exists")
	var shelf_spec := shelf.get_endcap_spec(FinaleTypes.BINDING_ADAPTIVE)
	assert_fn.call(shelf_spec != null, "shelf-slot returns endcap spec")


func _test_shelf_slot_arc_clearance_and_orientation(assert_fn: Callable) -> void:
	var shelf := ScriptedSlotFinale.new()
	var pad := LocationBlueprint.FinalePadSlot.new()
	pad.entry_pos = Vector3(0.0, 4.0, 0.0)
	pad.entry_yaw = 0.0
	pad.entry_gap = 6.0
	pad.floor_y = 5.0
	pad.local_width = 16.0
	pad.local_depth = 12.0
	pad.pad_bounds = AABB(Vector3(4.0, 3.0, -10.0), Vector3(20.0, 16.0, 20.0))

	var ctx := FinaleTypes.FinaleRuntimeContext.new()
	ctx.finale_pad = pad
	ctx.physics_config = PhysicsConfig.get_default_config()

	var racer := StartingGrid.GridRacerState.new()
	racer.id = "car_shelf_test"
	racer.pos = Vector3(0.0, 4.2, 0.0)
	racer.vel = Vector3(22.0, 6.5, 0.0)
	racer.speed = racer.vel.length()
	racer.forward = Vector3(0.75, 0.66, 0.0).normalized()
	racer.up = Vector3(-0.66, 0.75, 0.0).normalized()
	racer.right = Vector3(0.0, 0.0, 1.0)
	racer.pitch_vel = 1.4
	shelf.on_racer_cross_finale(racer, ctx)

	var shelf_lip_y: float = pad.floor_y + 1.01
	var plinth_underside_y: float = shelf_lip_y - 0.54
	var clipped_under_plinth := false
	var dt: float = 1.0 / 60.0
	var steps: int = int(ceil(racer.finale_flight_duration / dt))
	for _i in range(steps):
		shelf.step_post_finale_racer(racer, ctx, dt)
		var t_flight: float = racer.finale_phase_timer / maxf(0.25, racer.finale_flight_duration)
		if t_flight < 0.99 and racer.pos.x > pad.entry_pos.x + pad.entry_gap and racer.pos.y < plinth_underside_y:
			clipped_under_plinth = true

	assert_fn.call(not clipped_under_plinth, "Shelf-slot launch arc never passes underneath the plinth apron lip")
	assert_fn.call(racer.up.y > 0.90, "Shelf-slot car stabilizes upright before landing (up.y=%.2f)" % racer.up.y)
	assert_fn.call(
		racer.pos.distance_to(racer.finale_target_pos) < 1.25,
		"Shelf-slot car arrives near target cubby (dist=%.2f)" % racer.pos.distance_to(racer.finale_target_pos)
	)


func _test_adaptive_water_tank_pileup_and_drain_reset(assert_fn: Callable) -> void:
	var ctrl_reg := FinaleControllerRegistry.new()
	var water_ctrl := ctrl_reg.get_controller("water-splash") as WaterSplashFinale
	assert_fn.call(water_ctrl != null, "water-splash resolves to WaterSplashFinale")

	var backyard := BackyardBlueprint.create()
	assert_fn.call(
		FinaleControllerRegistry.resolve_binding(water_ctrl, backyard) == FinaleTypes.BINDING_ADAPTIVE,
		"water-splash binds adaptively on backyard stage"
	)

	var pad := BackyardBlueprint.create_patio_pad()
	var rig := WaterCanisterFinaleRig.new()
	rig.setup_rig(null, pad, FinaleTypes.BINDING_ADAPTIVE, {}, "day")
	assert_fn.call(
		rig.get_child_count() == 3 and rig.get_draw_call_estimate() == 3,
		"WaterCanisterFinaleRig stays at exactly 3 draw calls on backyard patio pad"
	)
	rig.teardown_rig()
	rig.free()

	var tank_bounds := WaterSplashFinale.compute_adaptive_tank_bounds(pad)
	var water_y := WaterSplashFinale.compute_adaptive_water_y(pad)
	var floor_y := maxf(tank_bounds.position.y + WaterPhysics.TANK_FLOOR_CLEARANCE_M, water_y - 4.4)
	assert_fn.call(tank_bounds.has_volume(), "Backyard adaptive tank has valid inner volume")
	assert_fn.call(water_y > floor_y + 2.5, "Backyard adaptive tank provides deep plunge water column")

	var ctx := FinaleTypes.FinaleRuntimeContext.new()
	ctx.binding = FinaleTypes.BINDING_ADAPTIVE
	ctx.finale_pad = pad
	ctx.physics_config = PhysicsConfig.get_default_config()

	var racers: Array[SimTypes.RacerStateData] = []
	var center := pad.pad_bounds.get_center()
	for i in range(12):
		var r := StartingGrid.GridRacerState.new()
		r.id = "tank_car_%d" % i
		r.name = "Tank Car %d" % i
		r.pos = Vector3(center.x - 1.5, water_y + 1.4, center.z)
		r.vel = Vector3(5.0, -2.0, 0.0)
		r.speed = r.vel.length()
		r.forward = Vector3(1.0, 0.0, 0.0)
		r.up = Vector3.UP
		r.right = Vector3(0.0, 0.0, 1.0)
		r.airborne = true
		racers.append(r)
	ctx.racers = racers
	water_ctrl.prepare_round(ctx)

	# Plunge 12 cars sequentially (0.35s stagger) at 120 Hz and let the pile settle.
	var dt: float = 1.0 / 120.0
	var launched_count: int = 0
	var total_steps: int = 120 * 7
	for step_idx in range(total_steps):
		var t_now: float = float(step_idx) * dt
		ctx.race_time = t_now
		ctx.dt = dt
		while launched_count < racers.size() and t_now >= float(launched_count) * 0.35:
			var r_launch := racers[launched_count] as StartingGrid.GridRacerState
			water_ctrl.on_racer_cross_finale(r_launch, ctx)
			launched_count += 1
		for j in range(launched_count):
			var r_step := racers[j] as StartingGrid.GridRacerState
			water_ctrl.step_post_finale_racer(r_step, ctx, dt)

	var lo := tank_bounds.position
	var hi := tank_bounds.position + tank_bounds.size
	var min_sep_xz := WaterPhysics.TANK_BASE_RADIUS_XZ_M * 2.0
	var stack_h := WaterPhysics.TANK_BASE_STACK_HEIGHT_M
	var all_inside := true
	var all_settled := true
	var max_car_y := -INF
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if not r.in_water or not r.finale_settled or not r.pos.is_finite():
			all_settled = false
		if (
			r.pos.x < lo.x - 0.02
			or r.pos.x > hi.x + 0.02
			or r.pos.z < lo.z - 0.02
			or r.pos.z > hi.z + 0.02
			or r.pos.y < floor_y - 0.02
			or r.pos.y > water_y
		):
			all_inside = false
		max_car_y = maxf(max_car_y, r.pos.y)

	var same_layer_overlap := false
	for i in range(racers.size()):
		var a := racers[i] as StartingGrid.GridRacerState
		for j in range(i + 1, racers.size()):
			var b := racers[j] as StartingGrid.GridRacerState
			if absf(a.pos.y - b.pos.y) < stack_h * 0.80:
				var d_xz := Vector2(a.pos.x - b.pos.x, a.pos.z - b.pos.z).length()
				if d_xz < min_sep_xz - 0.14:
					same_layer_overlap = true

	assert_fn.call(all_settled, "All 12 tank cars plunge and settle cleanly inside backyard water tank")
	assert_fn.call(all_inside, "All 12 tank cars remain strictly bounded inside inner tank walls and water depth")
	assert_fn.call(not same_layer_overlap, "Settled tank cars maintain non-overlapping separation on same layer")
	assert_fn.call(
		max_car_y >= floor_y + stack_h * 0.75,
		"Consecutive tank cars stack vertically in a playful underwater pile (max_y=%.2f vs floor=%.2f)" % [max_car_y, floor_y]
	)

	# Verify Show completion respects waiting cars even if active index is the last slot (cycled car).
	var show_ctx := FinaleTypes.FinaleRuntimeContext.new()
	show_ctx.binding = FinaleTypes.BINDING_ADAPTIVE
	show_ctx.is_show_mode = true
	show_ctx.finale_pad = pad
	show_ctx.course = SimTypes.TrackCourseData.new()
	var c0 := StartingGrid.GridRacerState.new()
	c0.waiting_to_start = true
	var c1 := StartingGrid.GridRacerState.new()
	c1.in_water = true
	c1.post_finale_mode = FinaleTypes.POST_NATURAL
	c1.water_age = FinaleController.WATER_ANIM_DONE_AGE_SEC + 0.1
	var show_racers: Array[SimTypes.RacerStateData] = [c0, c1]
	show_ctx.racers = show_racers
	show_ctx.active_show_car = c1
	show_ctx.show_active_index = 1
	show_ctx.dt = FinaleController.SHOW_NEXT_CAR_DELAY_SEC + 0.05
	water_ctrl.step_round_completion(show_ctx)
	assert_fn.call(
		show_ctx.should_advance_show_car and not show_ctx.should_complete_round,
		"WaterSplashFinale advances to remaining waiting cars even when active car is at last index"
	)

	# Verify tank drain / round replay reset clears every car's water & finale state cleanly.
	water_ctrl.prepare_round(ctx)
	var all_drained := true
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if (
			r.in_water
			or r.finale_settled
			or r.crossed_finale
			or r.diving_to_ocean
			or r.water_age != 0.0
			or r.finale_slot_index != -1
			or r.post_finale_mode != FinaleTypes.POST_NONE
		):
			all_drained = false
	assert_fn.call(all_drained, "WaterSplashFinale.prepare_round() drains and resets all submerged tank cars cleanly")

	# Verify ParticlePool underwater bubble plume emission and clear().
	var pool := ParticlePool.new()
	pool.emit_underwater_bubbles(Vector3(center.x, floor_y + 0.5, center.z), Vector3(0.0, -3.0, 0.0), water_y, 1.5)
	assert_fn.call(pool.get_active_count() > 0, "ParticlePool.emit_underwater_bubbles emits buoyant bubble particles")
	pool.clear()
	assert_fn.call(pool.get_active_count() == 0, "ParticlePool.clear() drains active underwater bubbles to 0")
	pool.free()
