class_name TestOverhaulPrep extends RefCounted
## Focused contract/core invariant tests for the visual fidelity & racing AI prep wave.


class _DummyCustomProvider extends TrackRendererProvider:
	var last_pos: Vector3 = Vector3.ZERO
	var last_side: float = 0.0
	var last_intensity: float = 0.0
	var impact_count: int = 0
	var stepped_dt: float = 0.0

	func uses_barrier_posts() -> bool:
		return false

	func notify_barrier_impact(world_pos: Vector3, side_sign: float, intensity: float) -> void:
		last_pos = world_pos
		last_side = side_sign
		last_intensity = intensity
		impact_count += 1

	func step_barrier_effects(dt: float) -> void:
		stepped_dt += dt


func run_tests(assert_fn: Callable) -> void:
	_test_hazard_archetypes_and_filtering(assert_fn)
	_test_hazard_mesh_registry_scoping(assert_fn)
	_test_clear_track_defaults_false(assert_fn)
	_test_render_quality_capability_flags(assert_fn)
	_test_blueprint_support_styles_and_provider_hooks(assert_fn)
	_test_water_chute_provider_and_webgl2_shaders(assert_fn)
	_test_grid_personality_seeding_and_car_telemetry(assert_fn)


func _test_hazard_archetypes_and_filtering(assert_fn: Callable) -> void:
	var base_def := HazardDef.new()
	assert_fn.call(base_def.get_archetype() == "cutout", "Base HazardDef archetype defaults to cutout")

	var edge_def := OpenEdgeHazard.new()
	assert_fn.call(edge_def.get_archetype() == "open_edge", "OpenEdgeHazard archetype is open_edge")
	assert_fn.call(edge_def.is_cutout(), "OpenEdgeHazard keeps is_cutout() == true")

	var catalog := SceneCatalogLoader.load_catalog()
	var plastic_meta := catalog.get_track_type("toy-plastic")
	assert_fn.call(plastic_meta != null, "Catalog defines toy-plastic TrackTypeMeta")
	if plastic_meta != null:
		assert_fn.call(plastic_meta.supports_hazard("open_edge"), "toy-plastic supports open_edge")
		assert_fn.call(plastic_meta.supports_hazard("booster_gate"), "toy-plastic supports booster_gate")
		assert_fn.call(plastic_meta.supports_hazard("oil_slick"), "toy-plastic supports oil_slick")
		assert_fn.call(plastic_meta.supports_hazard("sweeper_gate"), "toy-plastic supports sweeper_gate")
		assert_fn.call(not plastic_meta.supports_hazard("hole"), "toy-plastic rejects retired hole hazard")
		assert_fn.call(not plastic_meta.supports_hazard("lava_pool"), "toy-plastic rejects unknown hazard")

	var filtered := TrackHazards.filter_allowed_hazards(
		PackedStringArray(["open_edge", "oil_slick"]),
		PackedStringArray(["open_edge"])
	)
	assert_fn.call(filtered.size() == 1 and filtered[0] == "oil_slick", "filter_allowed_hazards removes disabled IDs")

	var cfg := TrackPresets.get_fallback_custom_track()
	cfg.hazards = 10
	var course_edge := TrackGenerator.generate_course("mixed", cfg, 6, 424242, 0)
	course_edge.hazards.clear()
	TrackHazards.apply_hazards(
		course_edge,
		0,
		cfg.hazards,
		777,
		false,
		0.0,
		INF,
		-1.0,
		0.0,
		PackedStringArray(["open_edge"])
	)
	assert_fn.call(not course_edge.hazards.is_empty(), "Filtering to ['open_edge'] spawns open_edge hazards")
	var all_open_edge := true
	for h in course_edge.hazards:
		if h.kind != "open_edge":
			all_open_edge = false
	assert_fn.call(all_open_edge, "Filtering to ['open_edge'] only emits open_edge hazards")

	var course_other := TrackGenerator.generate_course("mixed", cfg, 6, 424242, 0)
	course_other.hazards.clear()
	TrackHazards.apply_hazards(
		course_other,
		0,
		cfg.hazards,
		777,
		false,
		0.0,
		INF,
		-1.0,
		0.0,
		PackedStringArray(["lava_pool"])
	)
	assert_fn.call(course_other.hazards.is_empty(), "Filtering to unsupported hazard emits zero hazards")


static func _stub_span_global(_h: SimTypes.TrackHazardData, _s: float) -> Vector2:
	return Vector2.ZERO


static func _stub_span_track(_h: SimTypes.TrackHazardData, _s: float) -> Vector2:
	return Vector2(1.0, 2.0)


static func _stub_detail(_a: Variant, _b: Variant, _c: Variant, _d: Variant, _e: Variant) -> void:
	pass


func _test_hazard_mesh_registry_scoping(assert_fn: Callable) -> void:
	var global_span := Callable(TestOverhaulPrep, &"_stub_span_global")
	var global_detail := Callable(TestOverhaulPrep, &"_stub_detail")
	var track_span := Callable(TestOverhaulPrep, &"_stub_span_track")
	HazardMeshRegistry.register("test_kind_prep", global_span, global_detail, false, false)
	HazardMeshRegistry.register_for_track("stone-aqueduct", "test_kind_prep", track_span, global_detail, true, false)

	var h_override := HazardMeshRegistry.get_handler_for_track("stone-aqueduct", "test_kind_prep")
	var h_fallback := HazardMeshRegistry.get_handler_for_track("toy-plastic", "test_kind_prep")
	assert_fn.call(not h_override.is_empty() and bool(h_override.get("is_broken_side", false)), "Scoped registry returns track-specific handler")
	assert_fn.call(not h_fallback.is_empty() and not bool(h_fallback.get("is_broken_side", true)), "Scoped registry falls back to global handler")

	HazardMeshRegistry._handlers.erase("test_kind_prep")
	HazardMeshRegistry._track_handlers.erase("stone-aqueduct")


func _test_clear_track_defaults_false(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	var plastic_meta := catalog.get_track_type("toy-plastic")
	assert_fn.call(plastic_meta != null, "Loaded catalog has toy-plastic track type")
	if plastic_meta != null:
		assert_fn.call(
			not bool(plastic_meta.default_track_config.get("clearTrack", true)),
			"scene-catalog.json defaultTrackConfig.clearTrack defaults to false"
		)
		var found_tunable := false
		for t in plastic_meta.tunables:
			if t is Dictionary and str(t.get("key", "")) == "clearTrack":
				found_tunable = true
				assert_fn.call(not bool(t.get("default", true)), "scene-catalog.json tunable clearTrack default is false")
		assert_fn.call(found_tunable, "toy-plastic retains clearTrack tunable")

	var fallback_cat := SceneCatalogLoader.create_default_catalog()
	var fb_plastic := fallback_cat.get_track_type("toy-plastic")
	assert_fn.call(
		fb_plastic != null and not bool(fb_plastic.default_track_config.get("clearTrack", true)),
		"SceneCatalogLoader fallback catalog clearTrack defaults to false"
	)

	var tm := TrackMaterials.new()
	assert_fn.call(not tm._clear_track, "TrackMaterials.new() defaults _clear_track to false")

	var prov := ToyPlasticTrackProvider.new()
	assert_fn.call(not prov._desired_clear_track, "ToyPlasticTrackProvider defaults _desired_clear_track to false")
	prov.dispose()


func _test_render_quality_capability_flags(assert_fn: Callable) -> void:
	var ultra := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_ULTRA, false)
	var high := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_HIGH, false)
	var balanced := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_BALANCED, false)
	var perf := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_PERFORMANCE, false)
	var ulow := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_ULTRA_LOW, false)

	var is_gl_compat: bool = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var is_sw_gpu: bool = RenderQualityProfile.is_software_renderer()

	assert_fn.call(ultra.ibl_enabled == (not is_sw_gpu), "Ultra ibl_enabled reflects !software_gpu")
	assert_fn.call(ultra.pbr_track_enabled == (not is_sw_gpu), "Ultra pbr_track_enabled reflects !software_gpu")
	assert_fn.call(ultra.pbr_cars_enabled == (not is_sw_gpu), "Ultra pbr_cars_enabled reflects !software_gpu")
	assert_fn.call(ultra.cascaded_shadows_enabled == (not is_gl_compat), "Ultra cascaded_shadows_enabled reflects !gl_compat")
	assert_fn.call(ultra.ssao_enabled == (not is_gl_compat), "Ultra ssao_enabled reflects !gl_compat")

	assert_fn.call(high.ibl_enabled == (not is_sw_gpu), "High ibl_enabled reflects !software_gpu")
	assert_fn.call(high.cascaded_shadows_enabled == (not is_gl_compat), "High cascaded_shadows_enabled reflects !gl_compat")
	assert_fn.call(not high.ssao_enabled, "High disables SSAO")

	assert_fn.call(balanced.ibl_enabled == (not is_sw_gpu), "Balanced ibl_enabled reflects !software_gpu")
	assert_fn.call(balanced.pbr_track_enabled == (not is_sw_gpu), "Balanced pbr_track_enabled reflects !software_gpu")
	assert_fn.call(balanced.pbr_cars_enabled == (not is_sw_gpu), "Balanced pbr_cars_enabled reflects !software_gpu")
	assert_fn.call(not balanced.cascaded_shadows_enabled and not balanced.ssao_enabled, "Balanced disables CSM and SSAO")

	assert_fn.call(
		not perf.ibl_enabled and not perf.cascaded_shadows_enabled and not perf.ssao_enabled and not perf.pbr_track_enabled and not perf.pbr_cars_enabled,
		"Performance disables all PBR/IBL/CSM/SSAO flags"
	)
	assert_fn.call(
		not ulow.ibl_enabled and not ulow.cascaded_shadows_enabled and not ulow.ssao_enabled and not ulow.pbr_track_enabled and not ulow.pbr_cars_enabled,
		"Ultra-Low disables all PBR/IBL/CSM/SSAO flags"
	)


func _test_blueprint_support_styles_and_provider_hooks(assert_fn: Callable) -> void:
	var base_bp := LocationBlueprint.LocationSpatialBlueprint.new()
	assert_fn.call(base_bp.support_style == "default", "LocationSpatialBlueprint support_style defaults to default")
	assert_fn.call(OverSeaBlueprint.create().support_style == "marine-pier", "OverSeaBlueprint support_style is marine-pier")
	assert_fn.call(KidsBedroomBlueprint.create().support_style == "indoor-blocks", "KidsBedroomBlueprint support_style is indoor-blocks")

	var default_prov := TrackRendererProvider.new()
	assert_fn.call(default_prov.uses_barrier_posts(), "TrackRendererProvider defaults uses_barrier_posts() == true")
	default_prov.notify_barrier_impact(Vector3.ZERO, 1.0, 0.5)
	default_prov.step_barrier_effects(0.016)

	var custom_prov := _DummyCustomProvider.new()
	assert_fn.call(not custom_prov.uses_barrier_posts(), "Custom provider can opt out of barrier posts")
	custom_prov.notify_barrier_impact(Vector3(1.0, 2.0, 3.0), -1.0, 0.65)
	custom_prov.step_barrier_effects(0.025)
	assert_fn.call(custom_prov.impact_count == 1 and custom_prov.last_side == -1.0, "Custom provider receives barrier impact telemetry")
	assert_fn.call(is_equal_approx(custom_prov.stepped_dt, 0.025), "Custom provider receives barrier step dt")


func _test_water_chute_provider_and_webgl2_shaders(assert_fn: Callable) -> void:
	# 1. Registry resolves water-chute to WaterChuteTrackProvider.
	var reg := TrackProviderRegistry.new()
	assert_fn.call(reg.has_provider("water-chute"), "TrackProviderRegistry registers water-chute")
	var prov := reg.create_provider("water-chute")
	assert_fn.call(prov is WaterChuteTrackProvider, "TrackProviderRegistry creates WaterChuteTrackProvider")
	var chute_prov := prov as WaterChuteTrackProvider
	if chute_prov == null:
		return

	# 2. Hybrid-clear surface split, Look Theme clearTrack ignore policy, and prop layer specs.
	var bp_backyard := BackyardBlueprint.create()
	var course := TrackRouter.build_routed_course(
		bp_backyard, "slide-run", 1.4, 774201, "water-prov-test", "", "", "", null, 0, 0, PackedStringArray(), "water-chute", 0.55, 0.72, 60.0, 120.0, "downhill", "water-splash"
	)
	var track_cfg := {
		"surfaceMode": "hybrid-clear",
		"clearEndRatio": 0.30,
		"chuteColor": "#262B31",
		"clearTrack": true,
		"trackOpacity": 0.25,
	}
	chute_prov.setup_materials(course, null, track_cfg, "day")
	chute_prov.update_animated(1.25)

	var solid_mat := chute_prov.get_surface_material(WaterChuteTrackProvider.SURFACE_SOLID_TROUGH) as ShaderMaterial
	var clear_mat := chute_prov.get_surface_material(WaterChuteTrackProvider.SURFACE_CLEAR_RAMP) as ShaderMaterial
	var flow_mat := chute_prov.get_surface_material(WaterChuteTrackProvider.SURFACE_WATER_RIBBON) as ShaderMaterial
	assert_fn.call(solid_mat != null and solid_mat.shader == WaterChuteTrackProvider.WATER_CHUTE_SOLID_SHADER, "WaterChute solid trough keeps solid shader even when Look Theme sets clearTrack=true")
	assert_fn.call(clear_mat != null and clear_mat.shader == WaterChuteTrackProvider.WATER_CHUTE_CLEAR_SHADER, "WaterChute clear ramp uses crystal-clear acrylic shader")
	assert_fn.call(flow_mat != null and flow_mat.shader == WaterChuteTrackProvider.WATER_CHUTE_FLOW_SHADER, "WaterChute water ribbon uses scrolling water flow shader")

	var full_slice := SimTypes.TrackChunkSliceData.new()
	full_slice.id = 0
	full_slice.s_start = 0.0
	full_slice.s_end = course.total_length
	full_slice.sample_start_index = 0
	full_slice.sample_end_index = course.samples.size() - 1
	var built := chute_prov.build_chunk(course, full_slice, 0.55, bp_backyard, true)
	assert_fn.call(built.mesh != null and built.surface_kinds.size() == 3, "hybrid-clear water-chute builds 3 surfaces (solid, clear, water ribbon)")
	assert_fn.call(built.props_by_layer.has(WaterChuteTrackProvider.LAYER_CHUTE_SUPPORTS) and not built.props_by_layer[WaterChuteTrackProvider.LAYER_CHUTE_SUPPORTS].is_empty(), "water-chute emits chute-supports prop instances")
	assert_fn.call(built.props_by_layer.has(WaterChuteTrackProvider.LAYER_CHUTE_SEAMS) and not built.props_by_layer[WaterChuteTrackProvider.LAYER_CHUTE_SEAMS].is_empty(), "water-chute emits chute-seams collar instances")

	var lm := chute_prov.build_landmarks(course, bp_backyard)
	assert_fn.call(lm.gantry_mesh == null and lm.banner_mesh == null, "water-chute omits plastic start/finish gantries")
	assert_fn.call(lm.props_by_layer.has(WaterChuteTrackProvider.LAYER_START_WATER_POUR) and not lm.props_by_layer[WaterChuteTrackProvider.LAYER_START_WATER_POUR].is_empty(), "water-chute emits start-water-pour watering can landmark")
	assert_fn.call(lm.props_by_layer.has(WaterChuteTrackProvider.LAYER_START_WATER_ARC) and not lm.props_by_layer[WaterChuteTrackProvider.LAYER_START_WATER_ARC].is_empty(), "water-chute emits start-water-arc animated water stream landmark")

	# 3. full-clear and full-solid modes emit only the requested deck surface + water ribbon.
	chute_prov.apply_visuals(null, {"surfaceMode": "full-clear"}, "day", course)
	var built_clear := chute_prov.build_chunk(course, full_slice, 0.55, bp_backyard, false)
	assert_fn.call(built_clear.surface_kinds.size() == 2 and built_clear.surface_kinds.has(WaterChuteTrackProvider.SURFACE_CLEAR_RAMP) and not built_clear.surface_kinds.has(WaterChuteTrackProvider.SURFACE_SOLID_TROUGH), "full-clear omits solid trough surface")

	chute_prov.apply_visuals(null, {"surfaceMode": "full-solid"}, "day", course)
	var built_solid := chute_prov.build_chunk(course, full_slice, 0.55, bp_backyard, false)
	assert_fn.call(built_solid.surface_kinds.size() == 2 and built_solid.surface_kinds.has(WaterChuteTrackProvider.SURFACE_SOLID_TROUGH) and not built_solid.surface_kinds.has(WaterChuteTrackProvider.SURFACE_CLEAR_RAMP), "full-solid omits clear ramp surface")

	# 4. TrackChunkRenderer live Track Type & Stage switching cleanly rebuilds prop layers without leaks.
	var renderer := TrackChunkRenderer.new()
	renderer.setup_course(course, null, track_cfg, null, "day", bp_backyard, true)
	assert_fn.call(renderer.get_active_provider() is WaterChuteTrackProvider, "TrackChunkRenderer activates WaterChuteTrackProvider")
	assert_fn.call(renderer.has_prop_layer(WaterChuteTrackProvider.LAYER_CHUTE_SUPPORTS), "TrackChunkRenderer creates chute-supports layer")
	assert_fn.call(renderer.has_prop_layer(WaterChuteTrackProvider.LAYER_START_WATER_POUR), "TrackChunkRenderer creates start-water-pour layer")
	assert_fn.call(not renderer.has_prop_layer(ToyPlasticTrackProvider.LAYER_PYLONS), "TrackChunkRenderer does not leak toy-plastic layers on water-chute")

	var bp_bedroom := KidsBedroomBlueprint.create()
	var bedroom_course := TrackRouter.build_routed_course(
		bp_bedroom, "slide-run", 1.4, 774202, "water-bedroom-test", "", "", "", null, 0, 0, PackedStringArray(), "water-chute", 0.55, 0.72, 60.0, 120.0, "downhill", "water-splash"
	)
	renderer.setup_course(bedroom_course, null, track_cfg, null, "day", bp_bedroom, true)
	assert_fn.call(renderer._cached_support_style == "indoor-blocks", "TrackChunkRenderer refreshes support_style when switching stages on water-chute")

	var plastic_course := TrackGenerator.generate_course("flow", null, 2, 774203, 0)
	renderer.setup_course(plastic_course, null, {}, null, "day", OverSeaBlueprint.create(), true)
	assert_fn.call(renderer.get_active_provider() is ToyPlasticTrackProvider, "TrackChunkRenderer switches cleanly back to ToyPlasticTrackProvider")
	assert_fn.call(not renderer.has_prop_layer(WaterChuteTrackProvider.LAYER_CHUTE_SUPPORTS), "TrackChunkRenderer tears down water-chute prop layers when switching to toy-plastic")
	assert_fn.call(renderer.has_prop_layer(ToyPlasticTrackProvider.LAYER_PYLONS), "TrackChunkRenderer restores toy-plastic prop layers")
	renderer.free()
	chute_prov.dispose()

	# 5. WebGL2/ANGLE compatibility: all new water-chute shaders must avoid `uniform int`.
	var shader_paths: Array[String] = [
		"res://src/rendering/track/water_chute_solid.gdshader",
		"res://src/rendering/track/water_chute_clear.gdshader",
		"res://src/rendering/track/water_chute_flow.gdshader",
	]
	for spath in shader_paths:
		var code: String = FileAccess.get_file_as_string(spath)
		assert_fn.call(not code.is_empty(), "Shader file readable: %s" % spath)
		assert_fn.call(code.find("uniform int") == -1 and code.find("uniform uint") == -1, "Shader %s contains no int/uint uniforms (WebGL2/ANGLE safe)" % spath)


func _test_grid_personality_seeding_and_car_telemetry(assert_fn: Callable) -> void:
	var course := TrackGenerator.generate_course("hill-jumps", null, 4, 229183, 0)
	var player := CarPresets.default_player_car()
	var g1 := StartingGrid.create_starting_grid(course, player, 6, true, DeterministicRng.new(98765))
	var g2 := StartingGrid.create_starting_grid(course, player, 6, true, DeterministicRng.new(98765))
	assert_fn.call(g1.size() == 6 and g2.size() == 6, "Both grids spawn 6 racers")
	for i in range(6):
		var r1 := g1[i] as StartingGrid.GridRacerState
		var r2 := g2[i] as StartingGrid.GridRacerState
		assert_fn.call(is_equal_approx(r1.ai_preferred_line, r2.ai_preferred_line), "ai_preferred_line is deterministic for racer %d" % i)
		assert_fn.call(is_equal_approx(r1.ai_aggression, r2.ai_aggression), "ai_aggression is deterministic for racer %d" % i)
		assert_fn.call(is_equal_approx(r1.ai_pace_phase, r2.ai_pace_phase), "ai_pace_phase is deterministic for racer %d" % i)
		assert_fn.call(is_equal_approx(r1.ai_pace_freq, r2.ai_pace_freq), "ai_pace_freq is deterministic for racer %d" % i)
		assert_fn.call(r1.ai_preferred_line >= -1.0 and r1.ai_preferred_line <= 1.0, "ai_preferred_line in [-1, 1] for racer %d" % i)
		assert_fn.call(r1.ai_aggression >= 0.0 and r1.ai_aggression <= 1.0, "ai_aggression in [0, 1] for racer %d" % i)
		assert_fn.call(r1.ai_pace_phase >= 0.0 and r1.ai_pace_phase <= TAU, "ai_pace_phase in [0, TAU] for racer %d" % i)

	var flat_smp: SimTypes.TrackSampleData = null
	for smp in course.samples:
		if smp.s > 20.0 and not smp.is_gap and not smp.is_loop:
			flat_smp = smp
			break
	assert_fn.call(flat_smp != null, "Course provides flat sample for wall_scrub_side test")
	if flat_smp == null:
		return

	var cfg := PhysicsConfig.clone_config(PhysicsConfig.get_default_config())
	cfg.prevent_fall_off_track = true
	var inp := SimTypes.ControlInputData.new()
	inp.drive_mode = "expert"
	inp.steer = 1.0
	inp.brake = true
	inp.throttle = 0.0

	var r_right := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	r_right.s = flat_smp.s
	r_right.pos = flat_smp.pos + flat_smp.normal * 0.02
	r_right.speed = 18.0
	r_right.lateral = flat_smp.half_width - 0.36
	r_right.lateral_vel = 6.0
	TrackPhysics.step_racer_physics(r_right, course, inp, [r_right], 1.0 / 60.0, 2.0, true, cfg)
	assert_fn.call(r_right.wall_scrub > 0.08 and r_right.wall_scrub_side == 1, "Right rail hit sets wall_scrub_side = +1")
	assert_fn.call(r_right.steer_visual_angle > 0.0, "Steer input updates steer_visual_angle")
	assert_fn.call(r_right.brake_intensity > 0.0, "Brake input updates brake_intensity")
	assert_fn.call(r_right.slip_intensity >= 0.0 and r_right.slip_intensity <= 1.0, "slip_intensity stays normalized")

	var r_left := StartingGrid.create_starting_grid(course, player, 1, false)[0] as StartingGrid.GridRacerState
	r_left.s = flat_smp.s
	r_left.pos = flat_smp.pos + flat_smp.normal * 0.02
	r_left.speed = 18.0
	r_left.lateral = -flat_smp.half_width + 0.36
	r_left.lateral_vel = -6.0
	inp.brake = false
	inp.throttle = 0.85
	inp.steer = -1.0
	TrackPhysics.step_racer_physics(r_left, course, inp, [r_left], 1.0 / 60.0, 2.0, true, cfg)
	assert_fn.call(r_left.wall_scrub > 0.08 and r_left.wall_scrub_side == -1, "Left rail hit sets wall_scrub_side = -1")
	assert_fn.call(r_left.throttle_intensity > 0.0, "Throttle input updates throttle_intensity")
