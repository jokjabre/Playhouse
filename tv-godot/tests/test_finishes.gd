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
	_test_finish_endcap_track_shaping(assert_fn)
	_test_shelf_front_entry_zero_clip(assert_fn)
	_test_shelf_trajectory_slot_matching_and_pre_jump_guidance(assert_fn)
	_test_pack_finish_camera_handoff(assert_fn)
	_test_show_mode_synced_countdown_and_camera_release(assert_fn)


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

	var pad_fwd := Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw))
	var pad_right := Vector3(-pad_fwd.z, 0.0, pad_fwd.x)
	var all_settled_clean := true
	var all_inside_cubby := true
	var all_natural_facing := true
	var world_floor_y: float = ctx.course.floor_y if (ctx != null and ctx.course != null) else 0.0
	for r in racers:
		var expected: FinishTypes.FinishSlotTransform = ScriptedSlotFinish.compute_slot_transform(pad, r.finish_slot_index)
		var delta: Vector3 = r.pos - expected.landing_pos
		var on_deck_or_floor: bool = (absf(delta.y) <= 0.06 or (r.up.y < 0.0 and delta.y >= 0.4 and delta.y <= 0.65) or absf(r.pos.y - world_floor_y) <= 0.06 or (r.up.y < 0.0 and r.pos.y >= world_floor_y + 0.4 and r.pos.y <= world_floor_y + 0.65))
		if not r.finish_settled or not on_deck_or_floor:
			all_settled_clean = false
		if delta.dot(pad_fwd) > ScriptedSlotFinish.SHELF_DEPTH_M * 0.5 - 0.6:
			all_inside_cubby = false
		if r.forward.dot(pad_fwd) < 0.8:
			all_natural_facing = false

	assert_fn.call(all_settled_clean, "All 16 scripted racers settle naturally on either their cubby deck or the floor")
	assert_fn.call(all_inside_cubby, "Scripted racers do not clip past backwall when open-front shelf is active")
	assert_fn.call(all_natural_facing, "All 16 scripted racers rest facing naturally into their cubbies without forced 180-deg spin")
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


func _test_finish_endcap_track_shaping(assert_fn: Callable) -> void:
	var director := ShowDirector.new(99)
	director.auto_loop_rounds = false
	var preset := PresetLoader.get_default_factory_preset()
	preset.location_id = "over-sea"
	preset.track_style_id = "grand-flow"
	preset.locked_seed = 8080
	preset.finish_type_id = "photoshoot-stop"
	director.load_preset(preset)

	# 1) Photoshoot Stop: level widened runway flush with elevated finish pad over sea
	var photo_course := director.course
	var photo_pad := director.get_active_finish_pad()
	var photo_last: SimTypes.TrackSampleData = photo_course.samples[photo_course.samples.size() - 1]
	var photo_fwd := Vector3(cos(photo_pad.entry_yaw), 0.0, sin(photo_pad.entry_yaw))
	var photo_slot0 := AssistedStopFinish.compute_parking_slot(photo_pad, 0)
	var photo_slot0_fwd_dist: float = (photo_slot0.landing_pos - photo_pad.entry_pos).dot(photo_fwd)

	assert_fn.call(
		photo_last.half_width > photo_course.track_half_width * 1.6,
		"Photoshoot Stop smoothly flares final track endcap wider for the podium deck"
	)
	assert_fn.call(
		absf(photo_last.tangent.y) < 0.08,
		"Photoshoot Stop levels out the final track approach"
	)
	assert_fn.call(
		absf(photo_pad.floor_y - photo_last.pos.y) < 0.05 and photo_pad.floor_y > 2.0,
		"Photoshoot Stop elevates FinishPadSlot flush with the track lip instead of dropping to ocean y=0"
	)
	assert_fn.call(
		photo_pad.entry_gap <= 0.05 and not photo_course.show_ocean_buoys and photo_course.finish_arch_inset <= 1.5,
		"Photoshoot Stop attaches deck flush at the finish arch with zero gap and no ocean buoys"
	)
	assert_fn.call(
		photo_slot0_fwd_dist > 4.0 and absf(photo_slot0.landing_pos.y - photo_pad.floor_y) < 0.1,
		"Photoshoot Stop parking slots sit strictly ahead of finish line at elevated deck height"
	)

	# Verify flush entry onto the elevated Photoshoot deck has zero backward bounce or teleport
	var photo_ctrl := AssistedStopFinish.new()
	var entry_car := _make_test_racer(
		0,
		photo_pad.entry_pos - photo_fwd * 0.15 + Vector3(0.0, 0.04, 0.0),
		photo_fwd * 22.0
	)
	var photo_ctx := FinishTypes.FinishRuntimeContext.new()
	photo_ctx.course = photo_course
	photo_ctx.finish_pad = photo_pad
	photo_ctx.binding = FinishTypes.BINDING_ADAPTIVE
	photo_ctx.racers = [entry_car]
	photo_ctrl.prepare_round(photo_ctx)
	photo_ctrl.on_racer_cross_finish(entry_car, photo_ctx)
	var before_pos: Vector3 = entry_car.pos
	photo_ctrl.step_post_finish_racer(entry_car, photo_ctx, 1.0 / 120.0)
	var step_disp: float = entry_car.pos.distance_to(before_pos)
	assert_fn.call(
		entry_car.vel.dot(photo_fwd) > 10.0 and step_disp < 0.35,
		"Photoshoot Stop rolls smoothly across flush entry threshold with zero backward bounce or teleport"
	)

	# Verify extended finish runway dimensions & aggressive visual-first braking from 36 m/s
	assert_fn.call(
		photo_pad.local_depth >= 30.0 and photo_slot0_fwd_dist > 14.0,
		"Photoshoot Stop provides extended runway depth (>= 30m) and generous braking apron before Row 0"
	)
	var fast_car := _make_test_racer(
		1,
		photo_pad.entry_pos + Vector3(0.0, 0.04, 0.0),
		photo_fwd * 36.0
	)
	var fast_ctx := FinishTypes.FinishRuntimeContext.new()
	fast_ctx.course = photo_course
	fast_ctx.finish_pad = photo_pad
	fast_ctx.binding = FinishTypes.BINDING_ADAPTIVE
	fast_ctx.racers = [fast_car]
	photo_ctrl.prepare_round(fast_ctx)
	photo_ctrl.on_racer_cross_finish(fast_car, fast_ctx)
	var fast_target: Vector3 = fast_car.finish_target_pos
	for _s in range(480):
		photo_ctrl.step_post_finish_racer(fast_car, fast_ctx, 1.0 / 120.0)
		if fast_car.finish_settled:
			break
	var fast_err: float = Vector2(fast_car.pos.x - fast_target.x, fast_car.pos.z - fast_target.z).length()
	assert_fn.call(
		fast_car.finish_settled and fast_err < 0.25 and fast_car.speed < 0.05,
		"Aggressive visual-first handling brakes a 36 m/s car within < 0.25m of its hero bay (err=%.3f)" % fast_err
	)

	# 2) Collector Shelf: taller upward launch kicker with extended jump corridor above the ocean
	director.set_scene_combo({"finishTypeId": "shelf-slot"})
	var shelf_course := director.course
	var shelf_pad := director.get_active_finish_pad()
	var shelf_last: SimTypes.TrackSampleData = shelf_course.samples[shelf_course.samples.size() - 1]
	var shelf_fwd := Vector3(cos(shelf_pad.entry_yaw), 0.0, sin(shelf_pad.entry_yaw))
	var shelf_slot0 := ScriptedSlotFinish.compute_slot_transform(shelf_pad, 0)
	var shelf_slot0_fwd_dist: float = (shelf_slot0.landing_pos - shelf_pad.entry_pos).dot(shelf_fwd)

	assert_fn.call(
		shelf_last.tangent.y > 0.15 and shelf_last.pos.y > TrackGeometry.OCEAN_CHUTE_LIP_Y + 1.0,
		"Collector Shelf shapes a taller upward launch kicker ramp at the finish line"
	)
	assert_fn.call(
		shelf_pad.floor_y > 2.0 and shelf_pad.entry_gap >= 8.5 and not shelf_course.show_ocean_buoys,
		"Collector Shelf elevates display cabinet across an extended jump gap (>= 8.5m) above the ocean"
	)
	assert_fn.call(
		shelf_slot0_fwd_dist > 14.0 and shelf_slot0.landing_pos.y > 3.0,
		"Collector Shelf cubbies sit across the extended jump corridor at jump elevation"
	)

	# 3) Ocean Splash: preserves classic sea-level ocean plunge and buoys
	director.set_scene_combo({"finishTypeId": "ocean-splash"})
	var ocean_course := director.course
	var ocean_pad := director.get_active_finish_pad()
	assert_fn.call(
		absf(ocean_pad.floor_y) < 0.05 and ocean_course.show_ocean_buoys,
		"Ocean Splash preserves native sea-level plunge pad and ocean buoys"
	)


func _test_shelf_front_entry_zero_clip(assert_fn: Callable) -> void:
	var director := ShowDirector.new(101)
	director.auto_loop_rounds = false
	var preset := PresetLoader.get_default_factory_preset()
	preset.location_id = "over-sea"
	preset.track_style_id = "sprint"
	preset.locked_seed = 4444
	preset.finish_type_id = "shelf-slot"
	director.load_preset(preset)

	var pad := director.get_active_finish_pad()
	var fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
	var right := Vec3Math.safe_normalize(Vector3(-fwd.z, 0.0, fwd.x), Vector3.BACK)
	var start_pos: Vector3 = pad.entry_pos + Vector3(0.0, 0.4, 0.0)
	var start_vel: Vector3 = fwd * 24.0 + Vector3.UP * 8.2

	var all_clear_phase1 := true
	var all_monotonic_phase2 := true
	var all_zero_drift_phase2 := true
	var all_exact_landing := true

	for slot_idx in range(16):
		var slot := ScriptedSlotFinish.compute_slot_transform(pad, slot_idx)
		var slot_fwd_proj: float = (slot.landing_pos - pad.entry_pos).dot(fwd)
		var slot_lat_proj: float = (slot.landing_pos - pad.entry_pos).dot(right)
		var span: float = start_pos.distance_to(slot.landing_pos)
		var apex_h: float = clampf(2.6 + span * 0.13, 2.4, 5.8)

		# Phase 1 (t in [0, 0.76]): must remain strictly in front of the shelf front face (never clips into cabinet)
		for step_i in range(0, 77):
			var t: float = float(step_i) / 100.0
			var p: Vector3 = KinematicArcHelper.evaluate_front_entry_slot_arc(
				start_pos,
				start_vel,
				slot.landing_pos,
				fwd,
				ScriptedSlotFinish.FRONT_PORTAL_CLEARANCE_M,
				apex_h,
				t
			)
			var p_fwd: float = (p - pad.entry_pos).dot(fwd)
			if p_fwd > slot_fwd_proj - 1.35:
				all_clear_phase1 = false

		# Phase 2 (t in [0.76, 1.0]): monotonic forward glide straight into target cubby with zero lat/Y drift
		var prev_fwd: float = -INF
		for step_i in range(76, 101):
			var t: float = float(step_i) / 100.0
			var p: Vector3 = KinematicArcHelper.evaluate_front_entry_slot_arc(
				start_pos,
				start_vel,
				slot.landing_pos,
				fwd,
				ScriptedSlotFinish.FRONT_PORTAL_CLEARANCE_M,
				apex_h,
				t
			)
			var p_fwd: float = (p - pad.entry_pos).dot(fwd)
			var p_lat: float = (p - pad.entry_pos).dot(right)
			if p_fwd < prev_fwd - 1e-4 or p_fwd > slot_fwd_proj + 0.001:
				all_monotonic_phase2 = false
			if absf(p_lat - slot_lat_proj) > 0.01 or absf(p.y - slot.landing_pos.y) > 0.01:
				all_zero_drift_phase2 = false
			prev_fwd = p_fwd

		var p_end: Vector3 = KinematicArcHelper.evaluate_front_entry_slot_arc(
			start_pos,
			start_vel,
			slot.landing_pos,
			fwd,
			ScriptedSlotFinish.FRONT_PORTAL_CLEARANCE_M,
			apex_h,
			1.0
		)
		if p_end.distance_to(slot.landing_pos) > 0.001:
			all_exact_landing = false

	assert_fn.call(all_clear_phase1, "All 16 shelf trajectories stay strictly ahead of the cabinet face throughout open-air Phase 1")
	assert_fn.call(all_monotonic_phase2, "All 16 shelf trajectories glide monotonically forward into their cubby without backwall overshoot")
	assert_fn.call(all_zero_drift_phase2, "All 16 shelf trajectories have < 0.01m lateral/vertical drift inside the cubby throat")
	assert_fn.call(all_exact_landing, "All 16 shelf trajectories land with exact 0.0m error at t=1.0")

	# Verify finish_settled waits until the magnetic settle bounce completes (SETTLE_BOUNCE_DONE_SEC)
	var ctrl := ScriptedSlotFinish.new()
	var car := _make_test_racer(0, start_pos, start_vel)
	var ctx := FinishTypes.FinishRuntimeContext.new()
	ctx.course = director.course
	ctx.finish_pad = pad
	ctx.binding = FinishTypes.BINDING_ADAPTIVE
	ctx.racers = [car]
	ctrl.prepare_round(ctx)
	ctrl.on_racer_cross_finish(car, ctx)
	var dur: float = car.finish_flight_duration
	var dt: float = 1.0 / 120.0
	var settled_before_bounce_done := false
	while car.finish_phase_timer < dur + ScriptedSlotFinish.SETTLE_BOUNCE_DONE_SEC - 0.08:
		ctrl.step_post_finish_racer(car, ctx, dt)
		if car.finish_settled:
			settled_before_bounce_done = true
	assert_fn.call(not settled_before_bounce_done, "ScriptedSlotFinish holds finish_settled=false until magnetic bounce finishes")
	while not car.finish_settled and car.finish_phase_timer < dur + ScriptedSlotFinish.SETTLE_SAFETY_CAP_SEC + 0.1:
		ctrl.step_post_finish_racer(car, ctx, dt)
	assert_fn.call(car.finish_settled, "ScriptedSlotFinish sets finish_settled=true once car naturally comes to rest")


func _test_pack_finish_camera_handoff(assert_fn: Callable) -> void:
	var bp := OverSeaBlueprint.create()
	var course := TrackGenerator.resolve_course("sprint", "random", 5555, 1, 2, null, bp, "point-to-point")
	var pad := LocationBlueprintRegistry.create_dynamic_finish_pad(course, 0.0)
	var dt: float = 1.0 / 60.0

	var finish_cases: Array = [
		{"name": "Photoshoot Stop", "ctrl": AssistedStopFinish.new(), "mode": FinishTypes.POST_ASSISTED},
		{"name": "Collector Shelf", "ctrl": ScriptedSlotFinish.new(), "mode": FinishTypes.POST_SCRIPTED},
		{"name": "Water Splash", "ctrl": WaterSplashFinish.new(), "mode": FinishTypes.POST_NATURAL},
	]

	for entry in finish_cases:
		var cname: String = entry["name"]
		var ctrl: FinishController = entry["ctrl"]
		var pmode: int = entry["mode"]

		# Case A: Far straggler (160m behind finish) -> camera holds during Car 1 anim + linger,
		# then returns to race camera mode with finished car excluded, then re-enters finish mode when Car 2 crosses.
		var car1 := _make_test_racer(0, pad.entry_pos, Vector3(22.0, 0.0, 0.0))
		car1.s = course.total_length
		car1.crossed_finish = true
		car1.finished = true
		car1.post_finish_mode = pmode
		car1.finish_settled = false
		car1.in_water = false
		car1.water_age = 0.0

		var car2 := _make_test_racer(1, Vector3.ZERO, Vector3(18.0, 0.0, 0.0))
		car2.s = maxf(0.0, course.total_length - 160.0)
		car2.crossed_finish = false

		var ctx := FinishTypes.FinishRuntimeContext.new()
		ctx.course = course
		ctx.blueprint = bp
		ctx.finish_pad = pad
		ctx.binding = FinishTypes.BINDING_NATIVE if pmode == FinishTypes.POST_NATURAL else FinishTypes.BINDING_ADAPTIVE
		ctx.racers = [car1, car2]
		ctx.dt = dt
		ctrl.prepare_round(ctx)

		# 1) Mid-animation: camera MUST stay in finish mode
		ctrl.step_round_completion(ctx)
		assert_fn.call(
			ctx.camera_in_finish_mode,
			"%s keeps camera in finish mode while Car 1 animation is playing" % cname
		)

		# 2) Finish Car 1 animation, step past linger window -> must release to non-finish mode
		if pmode == FinishTypes.POST_NATURAL:
			car1.in_water = true
			car1.water_age = FinishController.WATER_ANIM_DONE_AGE_SEC + 0.1
		else:
			car1.finish_settled = true
		for _i in range(45):
			ctrl.step_round_completion(ctx)
		assert_fn.call(
			not ctx.camera_in_finish_mode and not ctx.camera_cue_active and ctx.camera_exclude_finished_racers,
			"%s returns to non-finish racing camera & excludes finished car when straggler is 160m behind" % cname
		)

		# 3) Straggler crosses finish -> camera MUST re-enter finish mode
		car2.s = course.total_length
		car2.crossed_finish = true
		car2.finished = true
		car2.post_finish_mode = pmode
		car2.finish_settled = false
		car2.in_water = false
		ctrl.step_round_completion(ctx)
		assert_fn.call(
			ctx.camera_in_finish_mode,
			"%s re-enters finish camera mode when far straggler crosses finish line" % cname
		)

		# Case B: Close straggler (28m behind, <= 55m threshold) -> camera MUST stay in finish mode with zero jump
		var close1 := _make_test_racer(0, pad.entry_pos, Vector3(22.0, 0.0, 0.0))
		close1.s = course.total_length
		close1.crossed_finish = true
		close1.finished = true
		close1.post_finish_mode = pmode
		if pmode == FinishTypes.POST_NATURAL:
			close1.in_water = true
			close1.water_age = FinishController.WATER_ANIM_DONE_AGE_SEC + 0.2
		else:
			close1.finish_settled = true

		var close2 := _make_test_racer(1, Vector3.ZERO, Vector3(20.0, 0.0, 0.0))
		close2.s = maxf(0.0, course.total_length - 28.0)
		close2.crossed_finish = false

		var close_ctx := FinishTypes.FinishRuntimeContext.new()
		close_ctx.course = course
		close_ctx.blueprint = bp
		close_ctx.finish_pad = pad
		close_ctx.binding = ctx.binding
		close_ctx.racers = [close1, close2]
		close_ctx.dt = dt
		ctrl.prepare_round(close_ctx)
		close_ctx.camera_in_finish_mode = true

		for _j in range(60):
			ctrl.step_round_completion(close_ctx)
		assert_fn.call(
			close_ctx.camera_in_finish_mode,
			"%s keeps camera locked on finish without jumping when next car is close (28m <= 55m)" % cname
		)


func _test_show_mode_synced_countdown_and_camera_release(assert_fn: Callable) -> void:
	for finish_id in ["photoshoot-stop", "shelf-slot"]:
		var director := ShowDirector.new(303)
		director.auto_loop_rounds = false
		var preset := PresetLoader.get_default_factory_preset()
		preset.start_mode = "show"
		preset.race_type_id = "show"
		preset.finish_type_id = finish_id
		preset.car_count = 3
		preset.track_style_id = "sprint"
		preset.locked_seed = 6161
		director.load_preset(preset)

		var car0 := director.racers[0] as StartingGrid.GridRacerState
		var car1 := director.racers[1] as StartingGrid.GridRacerState
		car0.waiting_to_start = false

		# Teleport Car 0 across the finish line to trigger its finish animation cleanly
		var end_sample: SimTypes.TrackSampleData = director.course.samples[director.course.samples.size() - 1]
		car0.s = director.course.total_length
		car0.pos = end_sample.pos + Vector3(0.0, 0.35, 0.0)
		car0.vel = end_sample.tangent * 24.0
		car0.speed = 24.0
		director.get_active_finish_controller().on_racer_cross_finish(car0, director._finish_runtime_ctx)

		# Step a few frames while Car 0 is mid-animation: countdown MUST stay 0.0 and finish camera MUST be active
		for _a in range(15):
			director.step(1.0 / 60.0)
		assert_fn.call(
			not car0.finish_settled and director._finish_runtime_ctx.show_next_car_timer == 0.0 and director._finish_runtime_ctx.camera_cue_active,
			"Show Mode (%s) holds next-car countdown at 0.0 and keeps finish camera active during Car 1 animation" % finish_id
		)

		# Step until Car 0 finishes its animation AND countdown advances to Car 1
		var advanced := false
		var saw_panning := false
		var car1_waited_during_pan := true
		var car1_released_after_pan := false
		var cue_released_on_car1 := false
		for _b in range(420):
			director.step(1.0 / 60.0)
			if director._run_mode_ctx.show_active_index == 1 and not advanced:
				advanced = true
				if director._run_mode_ctx.show_panning_to_next:
					saw_panning = true
				if not director._finish_runtime_ctx.camera_cue_active:
					cue_released_on_car1 = true
			if advanced and director._run_mode_ctx.show_panning_to_next:
				if not car1.waiting_to_start:
					car1_waited_during_pan = false
			if advanced and not director._run_mode_ctx.show_panning_to_next and not car1.waiting_to_start:
				car1_released_after_pan = true
				if not director._finish_runtime_ctx.camera_cue_active:
					cue_released_on_car1 = true
				break

		assert_fn.call(advanced, "Show Mode (%s) advances to Car 2 after Car 1 finish animation + countdown" % finish_id)
		assert_fn.call(saw_panning and car1_waited_during_pan, "Show Mode (%s) pans camera back to start before releasing Car 2" % finish_id)
		assert_fn.call(car1_released_after_pan, "Show Mode (%s) launches Car 2 once camera pan arrives at start line" % finish_id)
		assert_fn.call(
			cue_released_on_car1 and not director._finish_runtime_ctx.camera_cue_active and director._run_mode_ctx.focus_car == car1,
			"Show Mode (%s) releases finish camera cue and tracks Car 2 instead of locking on finish prop" % finish_id
		)


func _test_shelf_trajectory_slot_matching_and_pre_jump_guidance(assert_fn: Callable) -> void:
	var director := ShowDirector.new(404)
	director.auto_loop_rounds = false
	var preset := PresetLoader.get_default_factory_preset()
	preset.location_id = "over-sea"
	preset.track_style_id = "sprint"
	preset.locked_seed = 7272
	preset.finish_type_id = "shelf-slot"
	director.load_preset(preset)

	var course := director.course
	var pad := director.get_active_finish_pad()
	var ctrl := ScriptedSlotFinish.new()
	var ctx := FinishTypes.FinishRuntimeContext.new()
	ctx.course = course
	ctx.finish_pad = pad
	ctx.binding = FinishTypes.BINDING_ADAPTIVE
	ctrl.prepare_round(ctx)

	# 1) Cars with distinct lane + speed trajectories claim matching columns & rows across the 4x4 shelf
	# (NOT sequentially lined up along the bottom row 0, 1, 2, 3!)
	var hw: float = course.track_half_width
	var car_top_right := _make_test_racer(10, pad.entry_pos, Vector3(32.5, 0.0, 0.0))
	car_top_right.lateral = hw * 0.85
	car_top_right.speed = 32.5

	var car_bot_left := _make_test_racer(11, pad.entry_pos, Vector3(18.0, 0.0, 0.0))
	car_bot_left.lateral = -hw * 0.85
	car_bot_left.speed = 18.0

	var car_mid_left := _make_test_racer(12, pad.entry_pos, Vector3(22.5, 0.0, 0.0))
	car_mid_left.lateral = -hw * 0.28
	car_mid_left.speed = 22.5

	var car_upper_right := _make_test_racer(13, pad.entry_pos, Vector3(27.2, 0.0, 0.0))
	car_upper_right.lateral = hw * 0.28
	car_upper_right.speed = 27.2

	ctx.racers = [car_top_right, car_bot_left, car_mid_left, car_upper_right]
	ctrl.on_racer_cross_finish(car_top_right, ctx)
	ctrl.on_racer_cross_finish(car_bot_left, ctx)
	ctrl.on_racer_cross_finish(car_mid_left, ctx)
	ctrl.on_racer_cross_finish(car_upper_right, ctx)

	assert_fn.call(car_top_right.finish_slot_index == 15, "Fast far-right car claims top-right slot 15 (col=3, row=3) instead of bottom row (got %d)" % car_top_right.finish_slot_index)
	assert_fn.call(car_bot_left.finish_slot_index == 0, "Slow far-left car claims bottom-left slot 0 (col=0, row=0) (got %d)" % car_bot_left.finish_slot_index)
	assert_fn.call(car_mid_left.finish_slot_index == 5, "Mid-speed inner-left car claims slot 5 (col=1, row=1) (got %d)" % car_mid_left.finish_slot_index)
	assert_fn.call(car_upper_right.finish_slot_index == 10, "Fast inner-right car claims slot 10 (col=2, row=2) (got %d)" % car_upper_right.finish_slot_index)

	# 2) Two cars approaching on identical lane & speed heading for the SAME slot:
	# second car reserves closest adjacent free slot and smoothly shifts trajectory BEFORE the kicker!
	var ctrl2 := ScriptedSlotFinish.new()
	var physics_cfg := PresetTypes.PhysicsConfigData.new()
	var scratch := RigidBody.PhysicsScratch.new()
	var input := SimTypes.ControlInputData.new()

	var approach_s: float = maxf(20.0, course.total_length - 30.0)
	var smp := SimTypes.TrackSampleData.new()
	TrackGeometry.sample_track_at_s_into(course, approach_s, smp)

	var c1 := _make_test_racer(20, smp.pos + smp.right * (smp.half_width * 0.72), smp.tangent * 31.5)
	c1.s = approach_s
	c1.lateral = smp.half_width * 0.72
	c1.speed = 31.5

	var c2 := _make_test_racer(21, smp.pos + smp.right * (smp.half_width * 0.72), smp.tangent * 31.5)
	c2.s = approach_s - 2.5
	c2.lateral = smp.half_width * 0.72
	c2.speed = 31.5

	var ctx2 := FinishTypes.FinishRuntimeContext.new()
	ctx2.course = course
	ctx2.finish_pad = pad
	ctx2.binding = FinishTypes.BINDING_ADAPTIVE
	ctx2.physics_config = physics_cfg
	ctx2.racers = [c1, c2]
	ctx2.scratch = scratch
	ctrl2.prepare_round(ctx2)

	var c2_initial_speed: float = c2.speed
	var c2_initial_lat: float = c2.lateral
	var c2_reserved_before_jump := false
	var c2_pre_jump_speed: float = c2.speed
	var c2_pre_jump_lat: float = c2.lateral
	var c2_slot_before_jump: int = -1
	var dt: float = 1.0 / 120.0

	for _step in range(300):
		TrackPhysics.step_grid_racer_physics(c1, course, input, [c1, c2], dt, float(_step) * dt, true, physics_cfg, null, 0, scratch, null, ctrl2, ctx2)
		var c2_was_crossed: bool = c2.crossed_finish
		if not c2_was_crossed:
			c2_pre_jump_speed = c2.speed
			c2_pre_jump_lat = c2.lateral
			if c2.finish_slot_index >= 0:
				c2_reserved_before_jump = true
				c2_slot_before_jump = c2.finish_slot_index
		TrackPhysics.step_grid_racer_physics(c2, course, input, [c1, c2], dt, float(_step) * dt, true, physics_cfg, null, 1, scratch, null, ctrl2, ctx2)
		if c1.crossed_finish and c2.crossed_finish:
			break

	assert_fn.call(c1.crossed_finish and c2.crossed_finish, "Both identical-trajectory cars launch cleanly off the kicker")
	assert_fn.call(c2_reserved_before_jump, "Second car resolves slot conflict BEFORE reaching the kicker lip")
	assert_fn.call(
		c1.finish_slot_index != c2.finish_slot_index and c2.finish_slot_index == c2_slot_before_jump,
		"Second car keeps its unique pre-reserved free slot upon crossing (c1=%d, c2=%d)" % [c1.finish_slot_index, c2.finish_slot_index]
	)
	var c1_col: int = c1.finish_slot_index % ScriptedSlotFinish.SLOT_COLS
	@warning_ignore("integer_division")
	var c1_row: int = c1.finish_slot_index / ScriptedSlotFinish.SLOT_COLS
	var c2_col: int = c2.finish_slot_index % ScriptedSlotFinish.SLOT_COLS
	@warning_ignore("integer_division")
	var c2_row: int = c2.finish_slot_index / ScriptedSlotFinish.SLOT_COLS
	var manhattan: int = absi(c1_col - c2_col) + absi(c1_row - c2_row)
	assert_fn.call(
		manhattan == 1,
		"Conflicting second car picks an immediately adjacent cubby (manhattan=%d)" % manhattan
	)
	var shifted_pre_jump: bool = absf(c2_pre_jump_speed - c2_initial_speed) > 0.8 or absf(c2_pre_jump_lat - c2_initial_lat) > 0.35
	assert_fn.call(
		shifted_pre_jump,
		"Second car subtly adjusts its pre-jump speed/lane before launching (dSpd=%.2f, dLat=%.2f)" % [c2_pre_jump_speed - c2_initial_speed, c2_pre_jump_lat - c2_initial_lat]
	)

	# 3) Stale reservation release: if a pre-reserved car falls into ocean before finish, its slot is freed
	var ctrl3 := ScriptedSlotFinish.new()
	var fallen := _make_test_racer(30, smp.pos, smp.tangent * 32.0)
	fallen.lateral = smp.half_width * 0.85
	fallen.speed = 32.0
	var trailing := _make_test_racer(31, smp.pos, smp.tangent * 32.0)
	trailing.lateral = smp.half_width * 0.85
	trailing.speed = 32.0
	var ctx3 := FinishTypes.FinishRuntimeContext.new()
	ctx3.course = course
	ctx3.finish_pad = pad
	ctx3.binding = FinishTypes.BINDING_ADAPTIVE
	ctx3.racers = [fallen, trailing]
	ctx3.dt = 1.0 / 60.0
	ctrl3.prepare_round(ctx3)
	ctrl3.step_pre_finish_approach(fallen, 20.0, smp, input, -smp.half_width + 0.4, smp.half_width - 0.4, ctx3, 1.0 / 60.0)
	var claimed_slot: int = fallen.finish_slot_index
	fallen.in_ocean = true
	ctrl3.step_round_completion(ctx3)
	ctrl3.on_racer_cross_finish(trailing, ctx3)
	assert_fn.call(
		claimed_slot == 15 and fallen.finish_slot_index == -1 and trailing.finish_slot_index == 15,
		"Orphaned pre-jump reservation is released when a car falls off track so trailing car can claim slot %d" % claimed_slot
	)

	# 4) Natural flight orientation & organic landing imperfections:
	# Cars keep nose-forward orientation throughout the jump (no 180-deg flip), pitch naturally with velocity,
	# and land with slight organic yaw/position imperfections driven by their approach trajectory.
	var ctrl4 := ScriptedSlotFinish.new()
	var pad_fwd := Vec3Math.safe_normalize(Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw)), Vector3.RIGHT)
	var pad_right := Vec3Math.safe_normalize(Vector3(-pad_fwd.z, 0.0, pad_fwd.x), Vector3.BACK)
	var drifted_car := _make_test_racer(40, pad.entry_pos + pad_right * 1.4, pad_fwd * 29.0 + pad_right * 2.4 + Vector3.UP * 6.0)
	drifted_car.lateral = 1.4
	drifted_car.lateral_vel = 2.4
	drifted_car.yaw_offset = 0.22
	drifted_car.speed = 29.0

	var ctx4 := FinishTypes.FinishRuntimeContext.new()
	ctx4.course = course
	ctx4.finish_pad = pad
	ctx4.binding = FinishTypes.BINDING_ADAPTIVE
	ctx4.racers = [drifted_car]
	ctrl4.prepare_round(ctx4)
	ctrl4.on_racer_cross_finish(drifted_car, ctx4)

	var stayed_nose_forward := true
	var saw_upward_pitch := false
	for _f in range(720):
		ctrl4.step_post_finish_racer(drifted_car, ctx4, 1.0 / 120.0)
		if drifted_car.forward.dot(pad_fwd) < 0.65:
			stayed_nose_forward = false
		if drifted_car.finish_phase_timer < drifted_car.finish_flight_duration * 0.4 and drifted_car.forward.y > 0.08:
			saw_upward_pitch = true
		if drifted_car.finish_settled:
			break

	var canonical := ScriptedSlotFinish.compute_slot_transform(pad, drifted_car.finish_slot_index)
	var rest_delta := drifted_car.pos - canonical.landing_pos
	var rest_yaw_sin: float = absf(drifted_car.forward.dot(pad_right))
	assert_fn.call(stayed_nose_forward, "Shelf jump maintains natural nose-forward orientation throughout flight (no 180-deg flip)")
	assert_fn.call(saw_upward_pitch, "Shelf jump pitches nose naturally upward during climb off kicker")
	var rest_on_deck_or_floor: bool = absf(rest_delta.y) < 0.05 or absf(drifted_car.pos.y - course.floor_y) < 0.05
	assert_fn.call(
		drifted_car.finish_settled and rest_delta.length() > 0.04 and rest_on_deck_or_floor,
		"Settled car comes to rest naturally on either the cubby deck or floor (offset=%.3fm)" % rest_delta.length()
	)
	assert_fn.call(
		rest_yaw_sin > 0.04 and rest_yaw_sin < 0.38,
		"Settled car retains natural slight approach yaw instead of robotic dead-straight pose (sinYaw=%.3f)" % rest_yaw_sin
	)

