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
	_test_over_sea_endless_atmosphere(assert_fn)
	_test_scene_catalog_and_variety_rotation(assert_fn)
	_test_kids_bedroom_environment_and_occlusion(assert_fn)
	_test_backyard_environment_and_lighting(assert_fn)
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

	var pad := LocationBlueprint.FinalePadSlot.make(
		"enclosed-box-pad",
		Vector3(110.0, 0.0, 0.0),
		0.0,
		AABB(Vector3(108.0, 0.0, -12.0), Vector3(24.0, 14.0, 24.0)),
		0.0,
		false
	)
	bp.finale_pads = [pad]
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

	# Slice 4 maritime diorama nodes & shaders
	var slice4_shaders: Array[Shader] = [
		OverSeaEnvironment.SKY_CLOUD_SHADER,
		OverSeaEnvironment.LIGHTHOUSE_BEAM_SHADER,
		KidsBedroomEnvironment.DUST_MOTE_SHADER,
	]
	for sh in slice4_shaders:
		assert_fn.call(sh != null and not sh.code.contains("uniform int "), "Slice 4 shader loads cleanly without int uniforms")

	env.setup_environment(null, "sunset", null)
	for node_name in ["CoastalIslands", "CoastalLighthouse", "LighthouseBeacon", "CoastalSailboats", "SkyClouds", "CoastalSeagulls"]:
		assert_fn.call(env.get_node_or_null(node_name) != null, "OverSeaEnvironment builds %s" % node_name)
	env.apply_quality_profile(RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_PERFORMANCE))
	var islands_low := env.get_node_or_null("CoastalIslands") as Node3D
	assert_fn.call(islands_low != null and not islands_low.visible, "CoastalIslands hides on tier 0")
	env.apply_quality_profile(RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_HIGH))
	assert_fn.call(islands_low != null and islands_low.visible, "CoastalIslands visible on tier 2")
	env.teardown_environment()
	assert_fn.call(env.get_node_or_null("CoastalIslands") == null, "OverSeaEnvironment cleans up CoastalIslands on teardown")
	env.free()


func _test_over_sea_endless_atmosphere(assert_fn: Callable) -> void:
	for sh in [OverSeaEnvironment.OCEAN_SHADER, OverSeaEnvironment.OCEAN_FAST_SHADER, OverSeaEnvironment.SKY_CLOUD_SHADER]:
		assert_fn.call(sh != null and not sh.code.contains("uniform int "), "OverSea shader complies with WebGL2 (no int uniforms)")

	var endless_course := SimTypes.TrackCourseData.new()
	endless_course.topology = "endless"
	endless_course.location_id = "over-sea"
	endless_course.splash_zone = null
	assert_fn.call(endless_course.is_endless(), "Synthetic endless TrackCourseData reports is_endless() == true")

	var env := OverSeaEnvironment.new()
	env.apply_quality_profile(RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_HIGH))
	env.setup_environment(endless_course, "day", null)

	var islands := env.get_node_or_null("CoastalIslands") as Node3D
	var lighthouse := env.get_node_or_null("CoastalLighthouse") as Node3D
	var beacon := env.get_node_or_null("LighthouseBeacon") as Node3D
	var clouds := env.get_node_or_null("SkyClouds") as MultiMeshInstance3D
	var sailboats := env.get_node_or_null("CoastalSailboats") as MultiMeshInstance3D
	var seagulls := env.get_node_or_null("CoastalSeagulls") as MultiMeshInstance3D
	var splash_rings := env.get_node_or_null("SplashRings") as MultiMeshInstance3D

	assert_fn.call(islands != null and islands.visible, "Endless OverSeaEnvironment builds and keeps CoastalIslands active")
	assert_fn.call(lighthouse != null and lighthouse.visible and beacon != null and beacon.visible, "Endless OverSeaEnvironment builds and keeps CoastalLighthouse + beacon active")
	assert_fn.call(clouds != null and clouds.visible and clouds.multimesh != null, "Endless OverSeaEnvironment builds and keeps SkyClouds active")
	assert_fn.call(sailboats != null and sailboats.visible and sailboats.multimesh != null, "Endless OverSeaEnvironment builds and keeps CoastalSailboats active")
	assert_fn.call(seagulls != null and seagulls.visible and seagulls.multimesh != null, "Endless OverSeaEnvironment builds and keeps CoastalSeagulls active")
	assert_fn.call(splash_rings != null and not splash_rings.visible, "Endless OverSeaEnvironment keeps SplashRings disabled when splash zone is inactive")

	# Verify two-layer cloud placement: lower horizon band (34..84m) + upper sky band (115..195m).
	var cloud_specs := OverSeaDioramaBuilder.generate_cloud_placements(
		OverSeaEnvironment.CLOUD_COUNT,
		OverSeaEnvironment.CLOUD_HORIZON_COUNT
	)
	var low_clouds: int = 0
	var high_clouds: int = 0
	for csp in cloud_specs:
		var cy: float = (csp["pos"] as Vector3).y
		if cy >= 34.0 and cy <= 85.0:
			low_clouds += 1
		elif cy >= 115.0 and cy <= 196.0:
			high_clouds += 1
	assert_fn.call(clouds.multimesh.instance_count == OverSeaEnvironment.CLOUD_COUNT and low_clouds >= 18 and high_clouds >= 12, "SkyClouds splits into lower horizon (%d) and upper sky (%d) layers" % [low_clouds, high_clouds])

	var initial_beacon_pos: Vector3 = beacon.position
	var cam_target := Vector3(1200.0, 25.0, 900.0)
	env.update_environment(0.016, cam_target)

	assert_fn.call(islands.visible and clouds.visible and sailboats.visible and seagulls.visible, "Endless OverSeaEnvironment keeps all maritime layers active after distant camera update")
	assert_fn.call(islands.position.is_finite() and Vector2(islands.position.x - cam_target.x, islands.position.z - cam_target.z).length() < 1.0, "Endless CoastalIslands tracks distant camera XZ")
	assert_fn.call(lighthouse.position.is_finite() and Vector2(lighthouse.position.x - cam_target.x, lighthouse.position.z - cam_target.z).length() < 1.0, "Endless CoastalLighthouse tracks distant camera XZ")
	assert_fn.call(beacon.position.is_finite() and Vector2(beacon.position.x - (initial_beacon_pos.x + cam_target.x), beacon.position.z - (initial_beacon_pos.z + cam_target.z)).length() < 1.0, "Endless LighthouseBeacon tracks lighthouse headland cleanly")
	assert_fn.call(clouds.position.is_finite() and Vector2(clouds.position.x - cam_target.x, clouds.position.z - cam_target.z).length() < 1.0, "Endless SkyClouds tracks distant camera XZ")
	assert_fn.call(sailboats.position.is_finite() and Vector2(sailboats.position.x - cam_target.x, sailboats.position.z - cam_target.z).length() < 1.0, "Endless CoastalSailboats re-anchors tile around camera XZ")
	assert_fn.call(seagulls.position.is_finite() and Vector2(seagulls.position.x - cam_target.x, seagulls.position.z - cam_target.z).length() < 1.0, "Endless CoastalSeagulls re-anchors tile around camera XZ")

	# Verify coarse XZ tile wrapping keeps all boats (including direct camera overlap) outside the safe lateral buffer.
	var boats_clear: bool = env._boat_positions.size() >= 12
	for bi in range(env._boat_positions.size()):
		var bp: Vector3 = env._boat_positions[bi]
		var wrapped := env._wrap_endless_xz(
			bp.x, bp.z, cam_target.x, cam_target.z,
			OverSeaEnvironment.ENDLESS_BOAT_HALF_TILE,
			OverSeaEnvironment.ENDLESS_BOAT_SAFE_BUFFER,
			OverSeaEnvironment.ENDLESS_BOAT_DEFLECT_RADIUS,
			1.0 if (bi % 2 == 0) else -1.0,
			env._boat_phases[bi]
		)
		if not wrapped.is_finite() or wrapped.length() < OverSeaEnvironment.ENDLESS_BOAT_SAFE_BUFFER - 0.5:
			boats_clear = false
			break
	var bullseye := env._wrap_endless_xz(
		cam_target.x, cam_target.z, cam_target.x, cam_target.z,
		OverSeaEnvironment.ENDLESS_BOAT_HALF_TILE,
		OverSeaEnvironment.ENDLESS_BOAT_SAFE_BUFFER,
		OverSeaEnvironment.ENDLESS_BOAT_DEFLECT_RADIUS,
		1.0, 0.5
	)
	boats_clear = boats_clear and bullseye.is_finite() and bullseye.length() >= OverSeaEnvironment.ENDLESS_BOAT_SAFE_BUFFER - 0.5
	assert_fn.call(boats_clear, "Endless CoastalSailboats remain finite and outside safe lateral buffer")

	var gulls_clear: bool = env._gull_centers.size() == OverSeaEnvironment.SEAGULL_COUNT
	for gi in range(env._gull_centers.size()):
		var gc: Vector3 = env._gull_centers[gi]
		var wrapped_g := env._wrap_endless_xz(
			gc.x, gc.z, cam_target.x, cam_target.z,
			OverSeaEnvironment.ENDLESS_GULL_HALF_TILE,
			OverSeaEnvironment.ENDLESS_GULL_SAFE_BUFFER,
			OverSeaEnvironment.ENDLESS_GULL_DEFLECT_RADIUS,
			1.0 if (gi % 2 == 0) else -1.0,
			env._gull_phases[gi]
		)
		if not wrapped_g.is_finite() or wrapped_g.length() < OverSeaEnvironment.ENDLESS_GULL_SAFE_BUFFER - 0.5:
			gulls_clear = false
			break
	assert_fn.call(gulls_clear, "Endless CoastalSeagulls remain finite and outside safe lateral buffer after distant tile wrap")

	env.teardown_environment()
	env.free()


func _test_scene_catalog_and_variety_rotation(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	assert_fn.call(catalog.has_finale("water-splash"), "Scene catalog includes water-splash")
	assert_fn.call(catalog.has_finale("photoshoot-stop"), "Scene catalog includes photoshoot-stop")
	assert_fn.call(catalog.has_finale("shelf-slot"), "Scene catalog includes shelf-slot")
	assert_fn.call(catalog.has_finale("none"), "Scene catalog includes none")

	# Verify unlocked Live Mix rotation spans multiple finales
	var recipe := SceneLoader.get_default_factory_scene(catalog)
	recipe.locks = {}
	var prev: SceneTypes.SceneData = SceneLoader.clone_scene(recipe)
	var rng := DeterministicRng.new(12345)
	var seen_finales: Dictionary[String, bool] = {}
	for _i in range(12):
		var rolled := SurpriseMix.roll_unlocked_mix(recipe, prev, rng, catalog)
		seen_finales[rolled.finale_id] = true
		prev = rolled
	assert_fn.call(seen_finales.size() >= 2, "Unlocked Live Mix covers multiple finales")


func _test_kids_bedroom_environment_and_occlusion(assert_fn: Callable) -> void:
	var env_reg := EnvironmentRegistry.new()
	assert_fn.call(env_reg.has_provider("kids-bedroom"), "EnvironmentRegistry registers kids-bedroom")
	var env := env_reg.create_provider("kids-bedroom")
	assert_fn.call(env is KidsBedroomEnvironment, "EnvironmentRegistry instantiates KidsBedroomEnvironment")
	var kb_env := env as KidsBedroomEnvironment

	var native_course := SimTypes.TrackCourseData.new()
	native_course.finale_pad = KidsBedroomBlueprint.create_native_shelf_pad()
	kb_env.setup_environment(native_course, "day", null)
	var bg_toys_native := kb_env.get_node_or_null("CollectorShelfBackgroundToys") as Node3D
	assert_fn.call(bg_toys_native != null and not bg_toys_native.visible, "Background shelf toys hidden when native shelf-slot is active")

	var floor_course := SimTypes.TrackCourseData.new()
	floor_course.finale_pad = KidsBedroomBlueprint.create_floor_pad()
	kb_env.setup_environment(floor_course, "night", null)
	var bg_toys_floor := kb_env.get_node_or_null("CollectorShelfBackgroundToys") as Node3D
	assert_fn.call(bg_toys_floor != null and bg_toys_floor.visible, "Background shelf toys shown when adaptive floor finale is active")
	var night_emissive := kb_env.get_node_or_null("NightEmissiveAccents") as Node3D
	assert_fn.call(night_emissive != null and night_emissive.visible, "Night emissive accents visible in night mode")

	for node_name in ["BedroomHardwoodFloor", "BedroomPlayRug", "BedroomDustMotes", "NightstandLampLight", "DeskLampLight"]:
		assert_fn.call(kb_env.get_node_or_null(node_name) != null, "KidsBedroomEnvironment builds %s" % node_name)
	var ns_light := kb_env.get_node_or_null("NightstandLampLight") as OmniLight3D
	var desk_light := kb_env.get_node_or_null("DeskLampLight") as OmniLight3D
	assert_fn.call(ns_light != null and ns_light.visible and desk_light != null and desk_light.visible, "Indoor lamp lights visible in night mode")

	kb_env.apply_lighting("sunset", null)
	kb_env.apply_lighting("day", null)
	assert_fn.call(night_emissive != null and not night_emissive.visible, "Night emissive accents hidden in day mode")
	assert_fn.call(ns_light != null and not ns_light.visible and desk_light != null and not desk_light.visible, "Indoor lamp lights hidden in day mode")

	# Occlusion prober fades bed-mattress when camera sightline crosses it, restores when clear
	var prober := kb_env.get_occlusion_prober()
	assert_fn.call(prober != null and prober.get_tracked_count() >= 5, "CameraOcclusionProber tracks occludable bedroom furniture")
	var hits_bed := prober.update_occlusion(Vector3(-30.0, 9.5, -24.0), Vector3(-30.0, 9.5, 28.0), 0.25)
	assert_fn.call(hits_bed >= 1 and prober.get_prop_fade("bed-mattress") < 0.99, "CameraOcclusionProber fades bed-mattress on intersecting sightline")
	var hits_desk := prober.update_occlusion(Vector3(28.0, 12.0, -39.0), Vector3(28.0, 12.0, -10.0), 0.25)
	assert_fn.call(hits_desk >= 1 and prober.get_prop_fade("study-desk-top") < 0.99, "CameraOcclusionProber fades study-desk-top on intersecting sightline")
	for _i in range(25):
		prober.update_occlusion(Vector3(0.0, 18.0, 32.0), Vector3(0.0, 2.0, 18.0), 0.1)
	assert_fn.call(prober.get_prop_fade("bed-mattress") > 0.99, "CameraOcclusionProber restores bed-mattress when sightline clears")

	kb_env.teardown_environment()
	kb_env.free()

	# Explicit stage selection from endless must switch event -> compatible (race) rather than reverting to over-sea
	var director := ShowDirector.new(4242)
	var endless_sc := SceneLoader.get_default_factory_scene()
	endless_sc.stage_id = "over-sea"
	endless_sc.event_id = "endless"
	endless_sc.finale_id = "none"
	director.load_scene(endless_sc)
	var switched: bool = director.set_scene_combo({"stageId": "kids-bedroom"})
	assert_fn.call(switched and director.active_scene.stage_id == "kids-bedroom", "set_scene_combo(kids-bedroom) from endless switches stage to kids-bedroom")
	assert_fn.call(director.active_scene.event_id == "race", "set_scene_combo(kids-bedroom) from endless coerces event to race (got %s)" % director.active_scene.event_id)


func _test_backyard_environment_and_lighting(assert_fn: Callable) -> void:
	var env_reg := EnvironmentRegistry.new()
	assert_fn.call(env_reg.has_provider("backyard"), "EnvironmentRegistry registers backyard")
	var env := env_reg.create_provider("backyard")
	assert_fn.call(env is BackyardEnvironment, "EnvironmentRegistry instantiates BackyardEnvironment")
	var by_env := env as BackyardEnvironment

	var bp := by_env.get_blueprint()
	assert_fn.call(bp != null and bp.location_id == "backyard", "BackyardEnvironment.get_blueprint returns BackyardBlueprint")
	assert_fn.call(not by_env.requires_3d_physics(), "BackyardEnvironment.requires_3d_physics defaults to false")

	by_env.setup_environment(null, "night", null)
	var expected_nodes := [
		"BackyardLawnGround",
		"BackyardStonePavers",
		"BackyardWoodenDeck",
		"BackyardMasonryStacks",
		"BackyardFenceSlats",
		"BackyardFenceFrame",
		"BackyardGardenHedges",
		"BackyardPlanters",
		"BackyardClutter",
		"BackyardStringLights",
		"BackyardPatioLamp",
		"BackyardDeckLamp",
		"BackyardSkyClouds",
	]
	for node_name in expected_nodes:
		assert_fn.call(by_env.get_node_or_null(node_name) != null, "BackyardEnvironment builds %s" % node_name)

	# Repeated props must be batched via MultiMeshInstance3D
	for mmi_name in ["BackyardStonePavers", "BackyardFenceSlats", "BackyardGardenHedges", "BackyardClutter", "BackyardSkyClouds"]:
		var mmi := by_env.get_node_or_null(mmi_name) as MultiMeshInstance3D
		assert_fn.call(mmi != null and mmi.multimesh != null and mmi.multimesh.instance_count > 0, "BackyardEnvironment batches %s via MultiMeshInstance3D" % mmi_name)

	# Lighting presets: string lights & warm yard lamps active in night and sunset, hidden in day
	var string_lights := by_env.get_node_or_null("BackyardStringLights") as Node3D
	var patio_lamp := by_env.get_node_or_null("BackyardPatioLamp") as OmniLight3D
	var deck_lamp := by_env.get_node_or_null("BackyardDeckLamp") as OmniLight3D
	assert_fn.call(string_lights.visible and patio_lamp.visible and deck_lamp.visible, "Backyard night lighting enables patio/deck lamps and string lights")

	by_env.apply_lighting("sunset", null)
	assert_fn.call(string_lights.visible and patio_lamp.visible and deck_lamp.visible, "Backyard sunset lighting enables warm patio/deck lamps and string lights")

	by_env.apply_lighting("day", null)
	assert_fn.call(not string_lights.visible and not patio_lamp.visible and not deck_lamp.visible, "Backyard day lighting hides night/sunset string lights and lamps")

	# Detail tiers via PropBatchHelper
	var clutter := by_env.get_node_or_null("BackyardClutter") as MultiMeshInstance3D
	var planters := by_env.get_node_or_null("BackyardPlanters") as Node3D
	var clouds := by_env.get_node_or_null("BackyardSkyClouds") as MultiMeshInstance3D
	by_env.set_detail_tier(PropBatchHelper.DETAIL_LOW)
	assert_fn.call(not clutter.visible and clutter.multimesh.visible_instance_count == 0 and not planters.visible and not clouds.visible, "Backyard DETAIL_LOW hides clutter and tier1 props")
	by_env.set_detail_tier(PropBatchHelper.DETAIL_HIGH)
	assert_fn.call(clutter.visible and clutter.multimesh.visible_instance_count == -1 and planters.visible and clouds.visible, "Backyard DETAIL_HIGH restores clutter and tier1 props")

	# Per-frame update runs cleanly with zero errors and keeps clouds centered on camera XZ
	by_env.update_environment(0.016, Vector3(24.0, 6.0, -10.0))
	assert_fn.call(clouds.position.is_equal_approx(Vector3(24.0, 0.0, -10.0)), "Backyard update_environment tracks camera XZ on SkyClouds")

	by_env.teardown_environment()
	assert_fn.call(by_env.get_node_or_null("BackyardWoodenDeck") == null, "BackyardEnvironment cleans up children on teardown")
	by_env.free()


func _test_combinatorial_world_matrix(assert_fn: Callable) -> void:
	var director := ShowDirector.new(1337)
	director.auto_loop_rounds = false
	director.blueprint_registry.register_blueprint(
		"enclosed-test-box",
		Callable(self, &"_make_enclosed_test_box_blueprint")
	)

	var location_ids := director.blueprint_registry.list_location_ids()
	var rule_ids := director.rule_registry.get_registered_ids()
	var raw_finale_ids := director.finale_controller_registry.get_registered_ids()
	var finale_ids := PackedStringArray()
	for fid in raw_finale_ids:
		finale_ids.append(fid)

	assert_fn.call(location_ids.size() >= 2, "Matrix tests built-in + synthetic enclosed LocationBlueprints")
	assert_fn.call(rule_ids.size() >= 4, "Matrix tests all registered EventRuleSets (race, show, circuit, endless)")
	assert_fn.call(finale_ids.size() >= 4, "Matrix tests all registered FinaleControllers (water-splash, photoshoot-stop, shelf-slot, none)")

	var round_done_flag := [false]
	director.round_finished.connect(func(_snapshot: SimTypes.RaceSnapshotData) -> void:
		round_done_flag[0] = true
	)

	var combo_count: int = 0
	for loc_id in location_ids:
		for race_id in rule_ids:
			for fin_id in finale_ids:
				combo_count += 1
				round_done_flag[0] = false

				var base_scene := SceneLoader.get_default_factory_scene()
				base_scene.car_count = 4
				base_scene.locked_seed = 4000 + combo_count
				base_scene.track_style_id = "mixed"
				base_scene.stage_id = loc_id
				base_scene.event_id = race_id
				base_scene.finale_id = fin_id
				base_scene.rule_config = {"laps": 1} if race_id == "circuit" else {}
				base_scene.finale_config = {}
				director.load_scene(base_scene)

				var label := "%s × %s × %s" % [loc_id, race_id, fin_id]
				assert_fn.call(director.course != null and not director.course.samples.is_empty(), "[%s] built non-empty course" % label)
				assert_fn.call(director.racers.size() >= 1, "[%s] spawned racers (%d)" % [label, director.racers.size()])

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

				# Verify expected finale binding directly against the enclosed blueprint
				# (ShowDirector sanitizes unknown stage IDs not in scene-catalog.json to default over-sea)
				if loc_id == "enclosed-test-box" and fin_id == "water-splash" and race_id != "endless":
					var water_ctrl := director.finale_controller_registry.get_controller("water-splash")
					var enclosed_bp := _make_enclosed_test_box_blueprint()
					assert_fn.call(
						FinaleControllerRegistry.resolve_binding(water_ctrl, enclosed_bp) == FinaleTypes.BINDING_ADAPTIVE,
						"[%s] resolves adaptive Water Canister binding inside enclosed location" % label
					)

				# For finite finales, position racers just before finish/lap wrap so ShowDirector executes real finale handoff
				if fin_id != "none" and race_id != "endless":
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
								gr.checkpoint_index = 3
						r.s = maxf(0.0, director.course.total_length - 0.8)
						r.total_s = r.s
						r.speed = 26.0
					director.sim_v2.sync_from_racers(director.racers, director.course)

					var finish_finite := true
					var max_finish_steps: int = 1920 if race_id == "show" else (1200 if race_id == "circuit" else 720)
					for _step_i in range(max_finish_steps):
						if race_id == "show":
							var moved_show := false
							for r_show in director.racers:
								var gr_show := r_show as StartingGrid.GridRacerState
								if gr_show != null and not gr_show.crossed_finale and not gr_show.waiting_to_start and gr_show.s < director.course.total_length - 2.0:
									gr_show.s = maxf(0.0, director.course.total_length - 0.8)
									gr_show.total_s = gr_show.s
									gr_show.pos = last_smp.pos + Vector3(0.0, 0.35, gr_show.lateral)
									gr_show.vel = last_smp.tangent * 26.0
									gr_show.speed = 26.0
									moved_show = true
							if moved_show:
								director.sim_v2.sync_from_racers(director.racers, director.course)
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

	assert_fn.call(combo_count >= 24, "Combinatorial matrix verified %d Stage × Event × Finale combinations" % combo_count)
