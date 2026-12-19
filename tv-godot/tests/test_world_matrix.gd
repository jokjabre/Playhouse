extends RefCounted
## Wave 4 (F6 + F7) Headless Test Suite:
## 1) F6 PropBatchHelper & EnvironmentProvider detail-tier / shader-injection tests.
## 2) F7 Combinatorial Matrix Smoke Test: automatically iterates every registered
##    LocationBlueprint × EventRuleSet × FinishController tuple (+ synthetic enclosed
##    test box location) verifying finite simulation states, valid CameraPoses,
##    seamless/adaptive finish bindings, and clean round completion with 0 errors.


func run_tests(assert_fn: Callable) -> void:
	_test_prop_batch_helper_and_detail_tiers(assert_fn)
	_test_environment_provider_f6_extensions(assert_fn)
	_test_scene_catalog_and_variety_rotation(assert_fn)
	_test_combinatorial_world_matrix(assert_fn)


func _make_enclosed_test_box_blueprint() -> LocationBlueprint.LocationSpatialBlueprint:
	var bp := LocationBlueprint.LocationSpatialBlueprint.new()
	bp.location_id = "enclosed-test-box"
	bp.is_enclosed = true
	bp.floor_y = 0.0
	bp.out_of_bounds_y = -6.0
	bp.world_bounds = AABB(Vector3(-48.0, 0.0, -48.0), Vector3(196.0, 26.0, 96.0))
	bp.capabilities = PackedStringArray(["enclosed-room", "floor-surface"])
	bp.camera_hints = LocationBlueprint.LocationCameraHints.new()
	bp.camera_hints.sightline_cutout_enabled = true
	bp.camera_hints.sightline_cutout_radius = 2.8
	bp.camera_hints.max_cam_y = 24.0
	bp.camera_hints.allow_outside_bounds = false
	bp.camera_hints.camera_bounds_aabb = bp.world_bounds
	bp.camera_hints.fov_offset_deg = 4.0

	var desk_obstacle := LocationBlueprint.ObstacleVolume.make_aabb(
		"desk-block",
		Vector3(30.0, 3.0, -10.0),
		Vector3(6.0, 3.0, 4.0),
		true,
		true
	)
	bp.obstacles = [desk_obstacle]

	var landmark := LocationBlueprint.LandmarkAnchor.make(
		"desk-overpass",
		Vector3(24.0, 7.5, -10.0),
		0.0,
		Vector3(36.0, 7.5, -10.0),
		0.0,
		1.0,
		4.0
	)
	bp.anchors = [landmark]

	var pad := LocationBlueprint.FinishPadSlot.make(
		"enclosed-box-pad",
		Vector3(110.0, 0.0, 0.0),
		0.0,
		AABB(Vector3(108.0, 0.0, -12.0), Vector3(24.0, 14.0, 24.0)),
		0.0,
		false
	)
	bp.finish_pads = [pad]
	return bp


func _test_prop_batch_helper_and_detail_tiers(assert_fn: Callable) -> void:
	# 1) Merged box mesh produces a valid single-surface ArrayMesh
	var boxes: Array[Dictionary] = [
		{"center": Vector3(0.0, 1.0, 0.0), "size": Vector3(2.0, 2.0, 2.0), "color": Color(0.8, 0.3, 0.2)},
		{"center": Vector3(3.0, 0.5, 0.0), "size": Vector3(1.0, 1.0, 1.0), "color": Color(0.2, 0.6, 0.9)},
	]
	var merged := PropBatchHelper.build_merged_box_mesh(boxes)
	assert_fn.call(merged != null and merged.get_surface_count() == 1, "PropBatchHelper.build_merged_box_mesh emits a single-surface ArrayMesh")

	# 2) Recursive world_prop.gdshader injection preserves StandardMaterial3D properties
	var root := Node3D.new()
	var child_mesh := MeshInstance3D.new()
	child_mesh.mesh = BoxMesh.new()
	var std_mat := StandardMaterial3D.new()
	std_mat.albedo_color = Color(0.25, 0.75, 0.45, 1.0)
	std_mat.roughness = 0.42
	std_mat.metallic = 0.18
	child_mesh.material_override = std_mat
	root.add_child(child_mesh)

	var converted_count := PropBatchHelper.inject_world_prop_shader(root)
	assert_fn.call(converted_count == 1, "PropBatchHelper.inject_world_prop_shader converts 1 MeshInstance3D surface")
	assert_fn.call(child_mesh.material_override is ShaderMaterial, "Injected material is a ShaderMaterial")
	var sh_mat := child_mesh.material_override as ShaderMaterial
	assert_fn.call(sh_mat.shader == PropBatchHelper.get_world_prop_shader(), "Injected ShaderMaterial uses world_prop.gdshader")
	var preserved_col: Color = sh_mat.get_shader_parameter(&"albedo_color")
	assert_fn.call(preserved_col.is_equal_approx(Color(0.25, 0.75, 0.45, 1.0)), "Injected ShaderMaterial preserves albedo_color")
	assert_fn.call(absf(float(sh_mat.get_shader_parameter(&"roughness_val")) - 0.42) < 0.01, "Injected ShaderMaterial preserves roughness")
	assert_fn.call(absf(float(sh_mat.get_shader_parameter(&"metallic_val")) - 0.18) < 0.01, "Injected ShaderMaterial preserves metallic")

	var extracted := PropBatchHelper.extract_single_mesh(root)
	assert_fn.call(extracted != null, "PropBatchHelper.extract_single_mesh finds nested MeshInstance3D mesh")

	# 3) Single-draw-call MultiMesh batching & detail tier toggling
	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	for i in range(10):
		transforms.append(Transform3D(Basis.IDENTITY, Vector3(float(i) * 2.0, 0.0, 0.0)))
		colors.append(Color(0.1 * float(i), 0.5, 0.8))

	var mmi := PropBatchHelper.create_multimesh_batch(merged, transforms, colors, null, "TestClutter")
	assert_fn.call(mmi != null and mmi.multimesh != null, "PropBatchHelper.create_multimesh_batch builds MultiMeshInstance3D")
	assert_fn.call(mmi.multimesh.instance_count == 10 and mmi.multimesh.use_colors, "MultiMesh batch populates 10 colored instances")
	assert_fn.call(mmi.material_override is ShaderMaterial, "MultiMesh batch defaults to world_prop ShaderMaterial")

	var tier1_node := Node3D.new()
	var tier2_node := Node3D.new()
	var t1: Array[Node3D] = [tier1_node]
	var t2: Array[Node3D] = [tier2_node]
	var clutter: Array[MultiMeshInstance3D] = [mmi]

	PropBatchHelper.apply_detail_tier(PropBatchHelper.DETAIL_LOW, t1, t2, clutter)
	assert_fn.call(not tier1_node.visible and not tier2_node.visible and not mmi.visible and mmi.multimesh.visible_instance_count == 0, "DETAIL_LOW hides tier1/tier2 props and clutter instances")

	PropBatchHelper.apply_detail_tier(PropBatchHelper.DETAIL_MEDIUM, t1, t2, clutter)
	assert_fn.call(tier1_node.visible and not tier2_node.visible and mmi.visible and mmi.multimesh.visible_instance_count == 5, "DETAIL_MEDIUM shows tier1 and 50% clutter instances")

	PropBatchHelper.apply_detail_tier(PropBatchHelper.DETAIL_HIGH, t1, t2, clutter)
	assert_fn.call(tier1_node.visible and tier2_node.visible and mmi.visible and mmi.multimesh.visible_instance_count == -1, "DETAIL_HIGH shows all detail tiers and full clutter")

	tier1_node.free()
	tier2_node.free()
	mmi.free()
	root.free()


func _test_environment_provider_f6_extensions(assert_fn: Callable) -> void:
	var env := OverSeaEnvironment.new()
	var bp := env.get_blueprint()
	assert_fn.call(bp != null and bp.location_id == "over-sea", "OverSeaEnvironment.get_blueprint returns OverSeaBlueprint")
	assert_fn.call(not env.requires_3d_physics(), "OverSeaEnvironment.requires_3d_physics defaults to false")

	var low_prof := RenderQualityProfile.for_level(3, true)
	env.apply_quality_profile(low_prof)
	assert_fn.call(env.get_detail_tier() == low_prof.env_detail_level, "OverSeaEnvironment.apply_quality_profile syncs base EnvironmentProvider detail_tier (low)")

	var high_prof := RenderQualityProfile.for_level(0, false)
	env.apply_quality_profile(high_prof)
	assert_fn.call(env.get_detail_tier() == high_prof.env_detail_level, "OverSeaEnvironment.apply_quality_profile syncs base EnvironmentProvider detail_tier (high)")
	env.free()


func _test_scene_catalog_and_variety_rotation(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	assert_fn.call(catalog.has_finish_type("ocean-splash"), "Scene catalog includes ocean-splash")
	assert_fn.call(catalog.has_finish_type("photoshoot-stop"), "Scene catalog includes photoshoot-stop")
	assert_fn.call(catalog.has_finish_type("shelf-slot"), "Scene catalog includes shelf-slot")
	assert_fn.call(catalog.has_finish_type("endless"), "Scene catalog includes endless")

	# Verify fallback variety rotation advances across finish types without getting stuck
	var base := PresetLoader.get_default_factory_preset()
	var empty_pool: Array[PresetTypes.ShowPresetData] = []
	var seen_finishes: Dictionary[String, bool] = {}
	for r_idx in range(6):
		var picked := PresetLoader.pick_next_variety_show(base, empty_pool, r_idx)
		seen_finishes[picked.finish_type_id] = true
	assert_fn.call(seen_finishes.size() >= 3, "Fallback variety rotation cycles through all 3 non-endless finish types")


func _test_combinatorial_world_matrix(assert_fn: Callable) -> void:
	var director := ShowDirector.new(1337)
	director.auto_loop_rounds = false
	director.blueprint_registry.register_blueprint(
		"enclosed-test-box",
		Callable(self, &"_make_enclosed_test_box_blueprint")
	)

	var location_ids := director.blueprint_registry.list_location_ids()
	var rule_ids := director.rule_registry.get_registered_ids()
	var raw_finish_ids := director.finish_controller_registry.get_registered_ids()
	var finish_ids := PackedStringArray()
	for fid in raw_finish_ids:
		# Skip legacy alias duplicate so every unique FinishController is exercised once per combo
		if fid == "water-splash":
			continue
		finish_ids.append(fid)

	assert_fn.call(location_ids.size() >= 2, "Matrix tests built-in + synthetic enclosed LocationBlueprints")
	assert_fn.call(rule_ids.size() >= 3, "Matrix tests all registered EventRuleSets (race, show, circuit)")
	assert_fn.call(finish_ids.size() >= 4, "Matrix tests all registered FinishControllers (ocean-splash, photoshoot-stop, shelf-slot, endless)")

	var round_done_flag := [false]
	director.round_finished.connect(func(_snapshot: SimTypes.RaceSnapshotData) -> void:
		round_done_flag[0] = true
	)

	var combo_count: int = 0
	for loc_id in location_ids:
		for race_id in rule_ids:
			for fin_id in finish_ids:
				combo_count += 1
				round_done_flag[0] = false

				var base_preset := PresetLoader.get_default_factory_preset()
				base_preset.car_count = 4
				base_preset.locked_seed = 4000 + combo_count
				base_preset.track_style_id = "endless-no-finish" if fin_id == FinishRegistry.ENDLESS_FINISH_MODE else "sprint"
				base_preset.location_id = loc_id
				base_preset.race_type_id = race_id
				base_preset.start_mode = "show" if race_id == "show" else "race"
				base_preset.finish_type_id = fin_id
				base_preset.rule_config = {"laps": 1} if race_id == "circuit" else {}
				base_preset.finish_config = {}
				director.load_preset(base_preset)

				var label := "%s × %s × %s" % [loc_id, race_id, fin_id]
				assert_fn.call(director.course != null and not director.course.samples.is_empty(), "[%s] built non-empty course" % label)
				assert_fn.call(director.racers.size() == 4, "[%s] spawned 4 racers" % label)

				# Step 180 frames (3 simulated seconds) verifying finite poses & valid camera
				var all_finite := true
				var all_cam_valid := true
				for _f in range(180):
					var pose := director.step(1.0 / 60.0, 16.0 / 9.0)
					if pose == null or not pose.is_valid():
						all_cam_valid = false
						break
					for r in director.racers:
						if not (r.pos.is_finite() and r.vel.is_finite()):
							all_finite = false
							break
					if not all_finite:
						break

				assert_fn.call(all_finite, "[%s] 180-frame simulation kept all racer positions & velocities finite" % label)
				assert_fn.call(all_cam_valid, "[%s] 180-frame simulation produced valid CameraPoses" % label)

				# Verify expected finish binding (enclosed-test-box has no open-water -> water-splash must be adaptive)
				if loc_id == "enclosed-test-box" and fin_id == "ocean-splash":
					assert_fn.call(
						director.get_active_finish_binding() == FinishTypes.BINDING_ADAPTIVE,
						"[%s] resolves adaptive Water Canister binding inside enclosed location" % label
					)

				# For finite finishes, position racers just before finish/lap wrap so ShowDirector executes real finish handoff
				if fin_id != FinishRegistry.ENDLESS_FINISH_MODE:
					var last_smp: SimTypes.TrackSampleData = director.course.samples[director.course.samples.size() - 1]
					for r in director.racers:
						if r is StartingGrid.GridRacerState:
							var gr := r as StartingGrid.GridRacerState
							gr.waiting_to_start = false
							gr.airborne = false
							gr.in_water = false
							gr.pos = last_smp.pos + Vector3(0.0, 0.35, r.lateral)
							gr.vel = last_smp.tangent * 26.0
							gr.forward = last_smp.tangent
							if race_id == "circuit":
								gr.lap = 0
						r.s = maxf(0.0, director.course.total_length - 0.8)
						r.speed = 26.0

					var finish_finite := true
					var max_finish_steps: int = 1500 if race_id == "show" else 720
					for _step_i in range(max_finish_steps):
						if race_id == "show":
							for r_show in director.racers:
								var gr_show := r_show as StartingGrid.GridRacerState
								if gr_show != null and not gr_show.crossed_finish and not gr_show.waiting_to_start and gr_show.s < director.course.total_length - 2.0:
									gr_show.s = maxf(0.0, director.course.total_length - 0.8)
									gr_show.pos = last_smp.pos + Vector3(0.0, 0.35, gr_show.lateral)
									gr_show.vel = last_smp.tangent * 26.0
									gr_show.speed = 26.0
						var pose := director.step(1.0 / 60.0, 16.0 / 9.0)
						if pose == null or not pose.is_valid():
							finish_finite = false
							break
						for r in director.racers:
							if not (r.pos.is_finite() and r.vel.is_finite()):
								finish_finite = false
								break
						if not finish_finite or round_done_flag[0]:
							break

					assert_fn.call(finish_finite, "[%s] post-finish simulation remained finite with valid camera" % label)
					assert_fn.call(round_done_flag[0], "[%s] reached clean round_finished completion" % label)

	assert_fn.call(combo_count >= 24, "Combinatorial matrix verified %d Location × RaceType × FinishType combinations" % combo_count)
