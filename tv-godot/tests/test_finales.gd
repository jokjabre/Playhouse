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
