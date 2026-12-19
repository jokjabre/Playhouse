extends RefCounted
## Headless unit tests for Wave 3 (F4): Three-Tier Finish System & Adaptive Finish Rigs.
## Covers native vs. adaptive water-splash parity, Tier 2 assisted stop, Tier 3 16-car
## scripted shelf slots, zero hardcoded ocean leaks, circuit finish spur handoff,
## adaptive 3D finish rig draw-call budgets, FreeBodyBridge toggling, and ShowDirector wiring.


func run_tests(assert_fn: Callable) -> void:
	_test_binding_resolution(assert_fn)
	_test_water_splash_native_and_adaptive(assert_fn)
	_test_assisted_stop_finish(assert_fn)
	_test_scripted_slot_finish_16_cars(assert_fn)
	_test_zero_hardcoded_ocean_leaks(assert_fn)
	_test_circuit_finish_spur_handoff(assert_fn)
	_test_finish_rigs_and_free_body_bridge(assert_fn)
	_test_show_director_finish_integration(assert_fn)


func _make_test_racer(idx: int, pos: Vector3, vel: Vector3) -> StartingGrid.GridRacerState:
	var r := StartingGrid.GridRacerState.new()
	r.id = "racer_%d" % idx
	r.name = "Racer %d" % idx
	r.pos = pos
	r.vel = vel
	r.speed = vel.length()
	r.forward = vel.normalized() if vel.length_squared() > 1e-6 else Vector3.RIGHT
	r.up = Vector3.UP
	r.right = r.forward.cross(r.up).normalized()
	r.lateral = float((idx % 4) - 1.5) * 1.1
	return r


func _make_enclosed_bedroom_blueprint(pad: LocationBlueprint.FinishPadSlot) -> LocationBlueprint.LocationSpatialBlueprint:
	var bp := LocationBlueprint.LocationSpatialBlueprint.new()
	bp.location_id = "test-bedroom"
	bp.is_enclosed = true
	bp.floor_y = 0.0
	bp.out_of_bounds_y = -6.0
	bp.world_bounds = AABB(Vector3(-40.0, 0.0, -40.0), Vector3(180.0, 24.0, 80.0))
	bp.capabilities = PackedStringArray(["enclosed-room", "floor-surface"])
	bp.finish_pads = [pad]
	return bp


func _test_binding_resolution(assert_fn: Callable) -> void:
	var over_sea_bp := OverSeaBlueprint.create()
	var pad := LocationBlueprint.FinishPadSlot.make(
		"bedroom-pad",
		Vector3(80.0, 0.0, 0.0),
		0.0,
		AABB(Vector3(80.0, 0.0, -10.0), Vector3(20.0, 12.0, 20.0)),
		0.0,
		false
	)
	var bedroom_bp := _make_enclosed_bedroom_blueprint(pad)

	var water_ctrl := WaterSplashFinish.new()
	var assisted_ctrl := AssistedStopFinish.new()
	var scripted_ctrl := ScriptedSlotFinish.new()
	var endless_ctrl := EndlessFinish.new()

	assert_fn.call(
		FinishControllerRegistry.resolve_binding(water_ctrl, over_sea_bp) == FinishTypes.BINDING_NATIVE,
		"WaterSplashFinish resolves native on OverSeaBlueprint (open-water)"
	)
	assert_fn.call(
		FinishControllerRegistry.resolve_binding(water_ctrl, bedroom_bp) == FinishTypes.BINDING_ADAPTIVE,
		"WaterSplashFinish resolves adaptive on enclosed bedroom without open-water"
	)
	assert_fn.call(
		FinishControllerRegistry.resolve_binding(assisted_ctrl, over_sea_bp) == FinishTypes.BINDING_ADAPTIVE,
		"AssistedStopFinish resolves adaptive binding"
	)
	assert_fn.call(
		FinishControllerRegistry.resolve_binding(scripted_ctrl, bedroom_bp) == FinishTypes.BINDING_ADAPTIVE,
		"ScriptedSlotFinish resolves adaptive binding"
	)
	assert_fn.call(
		FinishControllerRegistry.resolve_binding(endless_ctrl, over_sea_bp) == FinishTypes.BINDING_NONE,
		"EndlessFinish resolves none binding"
	)


func _test_water_splash_native_and_adaptive(assert_fn: Callable) -> void:
	# 1) Native Over-Sea plunge
	var bp_sea := OverSeaBlueprint.create()
	var course := TrackGenerator.resolve_course("sprint", "random", 7771, 1, 4, null, bp_sea, "point-to-point")
	var physics_cfg := PresetTypes.PhysicsConfigData.new()
	var water_ctrl := WaterSplashFinish.new()
	var scratch := RigidBody.PhysicsScratch.new()

	var end_sample: SimTypes.TrackSampleData = course.samples[course.samples.size() - 1]
	var racers_native: Array[SimTypes.RacerStateData] = []
	for i in range(4):
		var r := _make_test_racer(
			i,
			end_sample.pos + Vector3(0.0, 0.4, float(i - 1.5) * 1.1),
			end_sample.tangent * 28.0
		)
		r.s = course.total_length
		racers_native.append(r)

	var ctx_native := FinishTypes.FinishRuntimeContext.new()
	ctx_native.course = course
	ctx_native.blueprint = bp_sea
	ctx_native.binding = FinishTypes.BINDING_NATIVE
	ctx_native.physics_config = physics_cfg
	ctx_native.racers = racers_native
	ctx_native.scratch = scratch
	ctx_native.finish_pad = FinishController.resolve_finish_pad(ctx_native)
	water_ctrl.prepare_round(ctx_native)

	for r in racers_native:
		water_ctrl.on_racer_cross_finish(r, ctx_native)

	var dt: float = 1.0 / 120.0
	var completed_native := false
	var saw_confetti_native := false
	for _step in range(1200):
		ctx_native.dt = dt
		ctx_native.race_time += dt
		for r in racers_native:
			water_ctrl.step_post_finish_racer(r as StartingGrid.GridRacerState, ctx_native, dt)
		water_ctrl.step_round_completion(ctx_native)
		if ctx_native.just_triggered_confetti:
			saw_confetti_native = true
		if ctx_native.should_complete_round:
			completed_native = true
			break

	var all_splashed_native := true
	for r in racers_native:
		if not r.in_water or not r.pos.is_finite() or not r.vel.is_finite():
			all_splashed_native = false
	assert_fn.call(all_splashed_native, "Native WaterSplashFinish plunges all racers cleanly into ocean")
	assert_fn.call(saw_confetti_native and ctx_native.celebration_world_pos.is_finite(), "Native WaterSplashFinish triggers celebration")
	assert_fn.call(completed_native, "Native WaterSplashFinish completes round cleanly")

	# 2) Adaptive Bedroom Water Canister plunge
	var pad := LocationBlueprint.FinishPadSlot.make(
		"bedroom-water-canister",
		Vector3(60.0, 5.0, 0.0),
		0.0,
		AABB(Vector3(60.0, 0.0, -10.0), Vector3(20.0, 12.0, 20.0)),
		0.0,
		true
	)
	var bp_bed := _make_enclosed_bedroom_blueprint(pad)
	var racers_adapt: Array[SimTypes.RacerStateData] = []
	for i in range(4):
		var r := _make_test_racer(
			i,
			Vector3(62.0, 6.5, float(i - 1.5) * 1.4),
			Vector3(24.0, 1.5, 0.0)
		)
		racers_adapt.append(r)

	var ctx_adapt := FinishTypes.FinishRuntimeContext.new()
	ctx_adapt.course = course
	ctx_adapt.blueprint = bp_bed
	ctx_adapt.finish_pad = pad
	ctx_adapt.binding = FinishTypes.BINDING_ADAPTIVE
	ctx_adapt.physics_config = physics_cfg
	ctx_adapt.racers = racers_adapt
	ctx_adapt.scratch = scratch
	water_ctrl.prepare_round(ctx_adapt)

	for r in racers_adapt:
		water_ctrl.on_racer_cross_finish(r, ctx_adapt)

	var completed_adapt := false
	for _step in range(1200):
		ctx_adapt.dt = dt
		ctx_adapt.race_time += dt
		for r in racers_adapt:
			water_ctrl.step_post_finish_racer(r as StartingGrid.GridRacerState, ctx_adapt, dt)
		water_ctrl.step_round_completion(ctx_adapt)
		if ctx_adapt.should_complete_round:
			completed_adapt = true
			break

	var b: AABB = pad.pad_bounds
	var all_contained_adapt := true
	var all_splashed_adapt := true
	for r in racers_adapt:
		if not r.in_water or not r.pos.is_finite():
			all_splashed_adapt = false
		if r.pos.x < b.position.x or r.pos.x > b.position.x + b.size.x:
			all_contained_adapt = false
		if r.pos.z < b.position.z or r.pos.z > b.position.z + b.size.z:
			all_contained_adapt = false

	assert_fn.call(all_splashed_adapt, "Adaptive WaterSplashFinish plunges all racers into tank water")
	assert_fn.call(all_contained_adapt, "Adaptive WaterSplashFinish confines all racers strictly inside pad_bounds")
	assert_fn.call(completed_adapt, "Adaptive WaterSplashFinish completes round cleanly")


func _test_assisted_stop_finish(assert_fn: Callable) -> void:
	var pad := LocationBlueprint.FinishPadSlot.make(
		"photoshoot-pad",
		Vector3(100.0, 0.0, 0.0),
		0.0,
		AABB(Vector3(100.0, 0.0, -12.0), Vector3(24.0, 12.0, 24.0)),
		0.0,
		false
	)
	var bp := _make_enclosed_bedroom_blueprint(pad)
	var ctrl := AssistedStopFinish.new()
	var physics_cfg := PresetTypes.PhysicsConfigData.new()
	var scratch := RigidBody.PhysicsScratch.new()

	var racers: Array[SimTypes.RacerStateData] = []
	for i in range(6):
		var r := _make_test_racer(
			i,
			Vector3(101.0, 0.02, float(i - 2.5) * 1.1),
			Vector3(28.0, 0.0, 0.0)
		)
		racers.append(r)

	var ctx := FinishTypes.FinishRuntimeContext.new()
	ctx.blueprint = bp
	ctx.finish_pad = pad
	ctx.binding = FinishTypes.BINDING_ADAPTIVE
	ctx.physics_config = physics_cfg
	ctx.racers = racers
	ctx.scratch = scratch
	ctrl.prepare_round(ctx)

	for r in racers:
		ctrl.on_racer_cross_finish(r, ctx)
		assert_fn.call(r.post_finish_mode == FinishTypes.POST_ASSISTED, "AssistedStopFinish sets POST_ASSISTED mode")

	var dt: float = 1.0 / 120.0
	var completed := false
	var saw_camera_cue := false
	for _step in range(1440):
		ctx.dt = dt
		ctx.race_time += dt
		for r in racers:
			ctrl.step_post_finish_racer(r as StartingGrid.GridRacerState, ctx, dt)
		ctrl.step_round_completion(ctx)
		if ctx.camera_cue_active:
			saw_camera_cue = true
		if ctx.should_complete_round:
			completed = true
			break

	var b: AABB = pad.pad_bounds
	var all_stopped := true
	var all_inside := true
	for r in racers:
		if r.speed > 0.25 or not r.pos.is_finite():
			all_stopped = false
		if r.pos.x < b.position.x or r.pos.x > b.position.x + b.size.x:
			all_inside = false
		if r.pos.z < b.position.z or r.pos.z > b.position.z + b.size.z:
			all_inside = false

	assert_fn.call(all_stopped, "AssistedStopFinish decelerates all 6 racers smoothly to < 0.25 m/s")
	assert_fn.call(all_inside, "AssistedStopFinish keeps all 6 parked racers strictly inside pad_bounds")
	assert_fn.call(saw_camera_cue, "AssistedStopFinish activates hero photoshoot camera cue")
	assert_fn.call(completed, "AssistedStopFinish triggers round completion after settle hold")


func _test_scripted_slot_finish_16_cars(assert_fn: Callable) -> void:
	var pad := LocationBlueprint.FinishPadSlot.make(
		"shelf-pad",
		Vector3(80.0, 0.0, 0.0),
		0.0,
		AABB(Vector3(80.0, 0.0, -14.0), Vector3(24.0, 14.0, 28.0)),
		0.0,
		false
	)
	var bp := _make_enclosed_bedroom_blueprint(pad)
	var ctrl := ScriptedSlotFinish.new()
	var physics_cfg := PresetTypes.PhysicsConfigData.new()
	var scratch := RigidBody.PhysicsScratch.new()

	var racers: Array[SimTypes.RacerStateData] = []
	for i in range(16):
		var r := _make_test_racer(
			i,
			Vector3(80.5, 0.5, float((i % 4) - 1.5) * 1.2),
			Vector3(26.0, 0.0, 0.0)
		)
		racers.append(r)

	var ctx := FinishTypes.FinishRuntimeContext.new()
	ctx.blueprint = bp
	ctx.finish_pad = pad
	ctx.binding = FinishTypes.BINDING_ADAPTIVE
	ctx.physics_config = physics_cfg
	ctx.racers = racers
	ctx.scratch = scratch
	ctrl.prepare_round(ctx)

	var unique_slots: Dictionary = {}
	for r in racers:
		ctrl.on_racer_cross_finish(r, ctx)
		unique_slots[r.finish_slot_index] = true
		assert_fn.call(r.post_finish_mode == FinishTypes.POST_SCRIPTED, "ScriptedSlotFinish sets POST_SCRIPTED mode")

	assert_fn.call(unique_slots.size() == 16, "ScriptedSlotFinish reserves 16 unique cubby slots (0..15)")

	var dt: float = 1.0 / 120.0
	var completed := false
	var saw_camera_cue := false
	for _step in range(960):
		ctx.dt = dt
		ctx.race_time += dt
		for r in racers:
			ctrl.step_post_finish_racer(r as StartingGrid.GridRacerState, ctx, dt)
		ctrl.step_round_completion(ctx)
		if ctx.camera_cue_active:
			saw_camera_cue = true
		if ctx.should_complete_round:
			completed = true
			break

	var all_exact := true
	for r in racers:
		var expected: FinishTypes.FinishSlotTransform = ScriptedSlotFinish.compute_slot_transform(pad, r.finish_slot_index)
		var err: float = r.pos.distance_to(expected.landing_pos)
		if not r.finish_settled or err >= 0.01:
			all_exact = false

	assert_fn.call(all_exact, "All 16 scripted racers settle within < 0.01m of canonical shelf slot landing_pos")
	assert_fn.call(saw_camera_cue, "ScriptedSlotFinish activates display shelf camera cue")
	assert_fn.call(completed, "ScriptedSlotFinish triggers deterministic round completion")


func _test_zero_hardcoded_ocean_leaks(assert_fn: Callable) -> void:
	var track_src: String = FileAccess.get_file_as_string("res://src/core/physics/track_physics.gd")
	var air_src: String = FileAccess.get_file_as_string("res://src/core/physics/airborne_physics.gd")
	assert_fn.call(not track_src.is_empty(), "Loaded track_physics.gd source for static verification")
	assert_fn.call(not air_src.is_empty(), "Loaded airborne_physics.gd source for static verification")
	assert_fn.call(
		not track_src.contains("OCEAN_WATER_Y") and not track_src.contains("_launch_into_ocean_dive"),
		"track_physics.gd contains zero hardcoded OCEAN_WATER_Y or _launch_into_ocean_dive leaks"
	)
	assert_fn.call(
		not air_src.contains("OCEAN_WATER_Y") and not air_src.contains("_launch_into_ocean_dive"),
		"airborne_physics.gd contains zero hardcoded OCEAN_WATER_Y or _launch_into_ocean_dive leaks"
	)


func _test_circuit_finish_spur_handoff(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var course := TrackGenerator.resolve_course("sprint", "random", 4242, 1, 4, null, bp, "closed-circuit")
	assert_fn.call(course != null and course.is_closed_loop, "Circuit topology generates closed-loop course")
	assert_fn.call(course.finish_spur != null and course.finish_spur.total_length > 1.0, "Circuit course includes a finish_spur")

	var spur := course.finish_spur
	var start_s: float = maxf(0.0, spur.total_length - 1.5)
	var sample := SimTypes.TrackSampleData.new()
	RigidBody.sample_track_frame_into(spur, start_s, sample, 0)
	var racer := _make_test_racer(0, sample.pos + sample.normal * 0.35, sample.tangent * 28.0)
	racer.on_finish_spur = true
	racer.spur_s = start_s
	racer.speed = 28.0

	var ctrl := ScriptedSlotFinish.new()
	var physics_cfg := PresetTypes.PhysicsConfigData.new()
	var scratch := RigidBody.PhysicsScratch.new()
	var input := SimTypes.ControlInputData.new()
	var ctx := FinishTypes.FinishRuntimeContext.new()
	ctx.course = course
	ctx.blueprint = bp
	ctx.binding = FinishTypes.BINDING_ADAPTIVE
	ctx.physics_config = physics_cfg
	ctx.racers = [racer]
	ctx.scratch = scratch
	ctx.finish_pad = FinishController.resolve_finish_pad(ctx)
	ctrl.prepare_round(ctx)

	var dt: float = 1.0 / 120.0
	for _i in range(40):
		TrackPhysics.step_grid_racer_physics(
			racer,
			course,
			input,
			[racer],
			dt,
			1.0,
			true,
			physics_cfg,
			null,
			0,
			scratch,
			null,
			ctrl,
			ctx
		)
		if racer.crossed_finish:
			break

	assert_fn.call(racer.crossed_finish, "Circuit racer traveling finish_spur crosses into FinishController")
	assert_fn.call(racer.post_finish_mode == FinishTypes.POST_SCRIPTED, "Circuit finish_spur hands off cleanly to active FinishController")


func _test_finish_rigs_and_free_body_bridge(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var course := TrackGenerator.resolve_course("sprint", "random", 9001, 1, 4, null, bp, "point-to-point")
	var pad := LocationBlueprint.FinishPadSlot.make(
		"rig-pad",
		Vector3(50.0, 0.0, 0.0),
		0.0,
		AABB(Vector3(50.0, 0.0, -12.0), Vector3(24.0, 14.0, 24.0)),
		0.0,
		true
	)

	var registry := FinishRigRegistry.new()
	assert_fn.call(registry.has_rig("ocean-splash"), "FinishRigRegistry registers ocean-splash")
	assert_fn.call(registry.has_rig("photoshoot-stop"), "FinishRigRegistry registers photoshoot-stop")
	assert_fn.call(registry.has_rig("shelf-slot"), "FinishRigRegistry registers shelf-slot")

	# WaterCanisterFinishRig: 0 draw calls in native mode, <= 4 in adaptive mode
	var water_rig := registry.create_rig("ocean-splash")
	water_rig.setup_rig(course, pad, FinishTypes.BINDING_NATIVE, {}, "day")
	assert_fn.call(water_rig.get_draw_call_estimate() == 0, "WaterCanisterFinishRig emits 0 draw calls in native ocean mode")
	water_rig.setup_rig(course, pad, FinishTypes.BINDING_ADAPTIVE, {}, "day")
	var water_dc := water_rig.get_draw_call_estimate()
	assert_fn.call(water_dc > 0 and water_dc <= 4, "WaterCanisterFinishRig stays within <= 4 draw calls in adaptive mode")
	water_rig.update_rig(0.016)
	water_rig.teardown_rig()
	assert_fn.call(water_rig.get_draw_call_estimate() == 0, "WaterCanisterFinishRig teardown resets draw call count")
	water_rig.free()

	# PhotoshootPadFinishRig: <= 4 draw calls
	var photo_rig := registry.create_rig("photoshoot-stop")
	photo_rig.setup_rig(course, pad, FinishTypes.BINDING_ADAPTIVE, {}, "sunset")
	var photo_dc := photo_rig.get_draw_call_estimate()
	assert_fn.call(photo_dc > 0 and photo_dc <= 4, "PhotoshootPadFinishRig stays within <= 4 draw calls")
	photo_rig.update_rig(0.016)
	photo_rig.teardown_rig()
	photo_rig.free()

	# ShelfSlotFinishRig: <= 4 draw calls
	var shelf_rig := registry.create_rig("shelf-slot")
	shelf_rig.setup_rig(course, pad, FinishTypes.BINDING_ADAPTIVE, {}, "night")
	var shelf_dc := shelf_rig.get_draw_call_estimate()
	assert_fn.call(shelf_dc > 0 and shelf_dc <= 4, "ShelfSlotFinishRig stays within <= 4 draw calls")
	shelf_rig.update_rig(0.016)
	shelf_rig.teardown_rig()
	shelf_rig.free()

	# FreeBodyBridge on-demand PhysicsServer3D toggle
	var bridge := FreeBodyBridge.new()
	bridge.activate(pad, false)
	assert_fn.call(not bridge.is_active(), "FreeBodyBridge remains inactive when disabled")
	bridge.activate(pad, true)
	assert_fn.call(bridge.is_active(), "FreeBodyBridge activates on demand when enabled")
	bridge.deactivate()
	assert_fn.call(not bridge.is_active(), "FreeBodyBridge deactivates cleanly and restores PhysicsServer3D inactive")
	bridge.free()


func _test_show_director_finish_integration(assert_fn: Callable) -> void:
	var director := ShowDirector.new(42)
	director.auto_loop_rounds = false
	director.load_preset(PresetLoader.get_default_factory_preset())
	assert_fn.call(
		director.get_active_finish_controller() is WaterSplashFinish,
		"ShowDirector initializes default finish controller as WaterSplashFinish"
	)
	assert_fn.call(
		director.get_active_finish_binding() == FinishTypes.BINDING_NATIVE,
		"ShowDirector resolves native binding for ocean-splash on over-sea"
	)

	director.set_scene_combo({"finishTypeId": "shelf-slot"})
	assert_fn.call(
		director.get_active_finish_controller() is ScriptedSlotFinish,
		"ShowDirector switches active finish controller to ScriptedSlotFinish"
	)
	assert_fn.call(
		director.get_active_finish_pad() != null,
		"ShowDirector resolves valid FinishPadSlot for shelf-slot finish"
	)

	director.set_scene_combo({"finishTypeId": "photoshoot-stop"})
	assert_fn.call(
		director.get_active_finish_controller() is AssistedStopFinish,
		"ShowDirector switches active finish controller to AssistedStopFinish"
	)
