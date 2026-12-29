class_name TestMaterials extends RefCounted


func run_tests(assert_fn: Callable) -> void:
	_test_track_tex_cache_lru(assert_fn)
	_test_car_materials_lighting_sync(assert_fn)
	_test_car_player_tint_and_batching(assert_fn)
	_test_santa_camper_chassis_mesh(assert_fn)
	_test_viviva_auto_chassis_and_wheel_sizing(assert_fn)
	_test_world_prop_shader_and_cutout_include(assert_fn)
	_test_track_provider_registry_and_prop_gating(assert_fn)
	_test_slice3_cars_and_vfx(assert_fn)


func _test_track_tex_cache_lru(assert_fn: Callable) -> void:
	TrackMaterials.clear_texture_caches()
	assert_fn.call(TrackMaterials.get_track_texture_cache_size() == 0, "Track texture cache starts empty after clear")
	assert_fn.call(TrackMaterials._track_tex_cache_order.is_empty(), "Track texture cache order starts empty after clear")

	var tm := TrackMaterials.new(2, "#000000")
	var vis := SceneTypes.VisualsConfigData.new()
	var total_unique: int = 32
	for i in range(1, total_unique):
		tm.apply_visuals(vis, {"trackColor": "#%06X" % i}, "day", 2)
		assert_fn.call(
			TrackMaterials.get_track_texture_cache_size() <= TrackMaterials.MAX_TRACK_TEX_CACHE,
			"Track texture cache never exceeds MAX_TRACK_TEX_CACHE (step %d)" % i
		)

	assert_fn.call(
		TrackMaterials.get_track_texture_cache_size() == TrackMaterials.MAX_TRACK_TEX_CACHE,
		"Track texture cache fills to MAX_TRACK_TEX_CACHE (%d)" % TrackMaterials.MAX_TRACK_TEX_CACHE
	)
	assert_fn.call(
		TrackMaterials._track_tex_cache_order.size() == TrackMaterials.MAX_TRACK_TEX_CACHE,
		"Track texture cache order stays synchronized with cache size"
	)
	assert_fn.call(
		TrackMaterials.get_track_texture_build_count() == total_unique,
		"All 32 unique track colors were built exactly once"
	)

	# Oldest surviving key after inserting 0..31 into a 24-slot LRU is #000008.
	# Re-accessing it must hit cache and promote it ahead of #000009.
	var builds_before_hit: int = TrackMaterials.get_track_texture_build_count()
	tm.apply_visuals(vis, {"trackColor": "#000008"}, "day", 2)
	assert_fn.call(
		TrackMaterials.get_track_texture_build_count() == builds_before_hit,
		"Re-visiting oldest surviving key #000008 is a cache hit"
	)

	# Inserting a new key (#000020) should evict #000009 (the LRU key), not #000008.
	tm.apply_visuals(vis, {"trackColor": "#000020"}, "day", 2)
	assert_fn.call(
		TrackMaterials.get_track_texture_cache_size() == TrackMaterials.MAX_TRACK_TEX_CACHE,
		"Cache stays capped at MAX_TRACK_TEX_CACHE after inserting #000020"
	)

	var builds_after_insert: int = TrackMaterials.get_track_texture_build_count()
	tm.apply_visuals(vis, {"trackColor": "#000008"}, "day", 2)
	assert_fn.call(
		TrackMaterials.get_track_texture_build_count() == builds_after_insert,
		"Promoted LRU key #000008 remains cached after eviction"
	)

	tm.apply_visuals(vis, {"trackColor": "#000009"}, "day", 2)
	assert_fn.call(
		TrackMaterials.get_track_texture_build_count() == builds_after_insert + 1,
		"Evicted LRU key #000009 triggers rebuild when requested again"
	)

	TrackMaterials.clear_texture_caches()
	assert_fn.call(TrackMaterials.get_track_texture_cache_size() == 0, "clear_texture_caches clears cache dictionary")
	assert_fn.call(TrackMaterials._track_tex_cache_order.is_empty(), "clear_texture_caches clears cache order array")


func _test_car_materials_lighting_sync(assert_fn: Callable) -> void:
	var paint_mat := ShaderMaterial.new()
	paint_mat.shader = CarMaterials.CAR_PAINT_SHADER
	var wheel_mat := ShaderMaterial.new()
	wheel_mat.shader = CarMaterials.CAR_WHEEL_SHADER

	var cfg := SceneTypes.VisualsConfigData.new()
	cfg.sun_intensity = 0.35
	CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, "day")
	var sun_low: float = float(paint_mat.get_shader_parameter("sun_energy"))

	cfg.sun_intensity = 1.55
	CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, "day")
	var sun_mid: float = float(paint_mat.get_shader_parameter("sun_energy"))

	cfg.sun_intensity = 2.2
	CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, "day")
	var sun_22: float = float(paint_mat.get_shader_parameter("sun_energy"))

	cfg.sun_intensity = 3.2
	CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, "day")
	var sun_32: float = float(paint_mat.get_shader_parameter("sun_energy"))

	assert_fn.call(sun_mid > sun_low, "sun_energy increases from sun_intensity 0.35 to 1.55")
	assert_fn.call(sun_22 > sun_mid, "sun_energy increases from sun_intensity 1.55 to 2.2")
	assert_fn.call(sun_32 > sun_22, "sun_energy increases from sun_intensity 2.2 to 3.2 in day mode")
	assert_fn.call(sun_32 <= 2.3501, "sun_energy clamps to safe upper bound 2.35 at 3.2")

	var modes: Array[String] = ["day", "sunset", "night"]
	for mode in modes:
		cfg.ambient_intensity = 0.5
		CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, mode)
		var amb_low: float = float(paint_mat.get_shader_parameter("ambient_energy"))

		cfg.ambient_intensity = 1.5
		CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, mode)
		var amb_default: float = float(paint_mat.get_shader_parameter("ambient_energy"))

		cfg.ambient_intensity = 2.5
		CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, mode)
		var amb_high: float = float(paint_mat.get_shader_parameter("ambient_energy"))

		assert_fn.call(amb_default > amb_low, "ambient_energy increases from 0.5 to 1.5 in %s mode" % mode)
		assert_fn.call(amb_high > amb_default, "ambient_energy increases from 1.5 to 2.5 in %s mode" % mode)

	cfg.ambient_intensity = 0.0
	CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, "day")
	assert_fn.call(float(paint_mat.get_shader_parameter("ambient_energy")) >= 0.2499, "ambient_energy respects lower clamp 0.25")

	cfg.ambient_intensity = 10.0
	CarMaterials.sync_stylized_shader_materials(paint_mat, wheel_mat, cfg, "night")
	assert_fn.call(float(paint_mat.get_shader_parameter("ambient_energy")) <= 1.6501, "ambient_energy respects upper clamp 1.65")


func _test_car_player_tint_and_batching(assert_fn: Callable) -> void:
	var builder := CarMeshBuilder.new()
	var player := _make_racer("player", true, "apex-proto", "ambulance")
	var rival_same := _make_racer("rival-1", false, "apex-proto", "rally-stripes")
	var rival_other := _make_racer("rival-2", false, "twin-mill", "police")

	builder.setup_pack([player, rival_same, rival_other], SceneTypes.VisualsConfigData.new(), "day")
	assert_fn.call(builder.get_paint_batch_count() == 2, "Unified batching keeps 1 MultiMesh per unique chassis (2 for 3 cars)")
	assert_fn.call(
		is_equal_approx(float(builder._paint_shader_mat.get_shader_parameter("use_exact_window_tint")), 0.0),
		"Racing pack disables exact showcase tint override"
	)

	var exact_col := Color.from_string("#7C4A0B", CarMaterials.DEFAULT_GLASS_TINT_COLOR)
	builder.set_exact_window_tint(true, exact_col)
	assert_fn.call(
		is_equal_approx(float(builder._paint_shader_mat.get_shader_parameter("use_exact_window_tint")), 1.0),
		"set_exact_window_tint enables exact showcase tint override"
	)
	var tint_val: Color = builder._paint_shader_mat.get_shader_parameter("exact_window_tint")
	assert_fn.call(tint_val.is_equal_approx(exact_col), "exact_window_tint uniform matches requested color")

	assert_fn.call(CarMeshBuilder.nearest_tint_bucket("#0F1B2E") == 0, "Midnight maps to bucket 0")
	assert_fn.call(CarMeshBuilder.nearest_tint_bucket("#7C4A0B") == 4, "Amber maps to bucket 4")
	assert_fn.call(CarMeshBuilder.nearest_tint_bucket("#242933") == 7, "Smoke maps to bucket 7")

	# Godot's --headless dummy RenderingServer stubs MultiMesh.get_instance_custom_data()
	# to (0,0,0,1), so verify the exact pack/unpack contract matching car_paint.gdshader directly.
	for lid in range(7):
		for has_sr in [false, true]:
			for tb in range(8):
				var encoded: float = CarMeshBuilder.pack_instance_flags(lid, has_sr, tb)
				var packed_flags: int = int(floor(clampf(encoded, 0.0, 1.0) * 256.0 + 0.5))
				@warning_ignore("integer_division")
				var dec_tb: int = clampi(packed_flags / 16, 0, 7)
				var rem: int = packed_flags - dec_tb * 16
				var dec_sr: bool = rem >= 8
				var dec_lid: int = rem - (8 if dec_sr else 0)
				assert_fn.call(
					dec_lid == lid and dec_sr == has_sr and dec_tb == tb,
					"INSTANCE_CUSTOM.a round-trips lid=%d sunroof=%s tint_bucket=%d" % [lid, str(has_sr), tb]
				)

	builder.teardown()
	builder.free()


func _test_santa_camper_chassis_mesh(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	assert_fn.call(catalog.get_chassis("santa-camper") != null, "SceneCatalog includes santa-camper")
	assert_fn.call(CarSpec.compute_car_physics_spec(CarPresets.default_player_car()) != null, "CarSpec computes physics spec from catalog")

	var cm := CarChassisCatalog.get_or_build_chassis_meshes("santa-camper")
	assert_fn.call(cm != null and cm.paint_mesh != null, "santa-camper builds a unified ArrayMesh")
	assert_fn.call(cm.paint_mesh.get_surface_count() == 1, "santa-camper uses a single unified surface (1 draw call)")

	var arrays: Array = cm.paint_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var tri_count: int = indices.size() / 3
	assert_fn.call(verts.size() > 100 and tri_count > 100, "santa-camper mesh has sculpted geometry (%d tris)" % tri_count)
	assert_fn.call(tri_count <= 2600, "santa-camper stays within low-poly diecast triangle budget (%d <= 2600)" % tri_count)

	var paint_verts: int = 0
	var accent_verts: int = 0
	var chrome_verts: int = 0
	var glass_verts: int = 0
	var headlight_verts: int = 0
	var taillight_verts: int = 0
	for uv2 in uv2s:
		var mid: int = int(roundf(uv2.x))
		if mid == int(CarMaterials.MAT_PAINT):
			paint_verts += 1
		elif mid == int(CarMaterials.MAT_ACCENT):
			accent_verts += 1
		elif mid == int(CarMaterials.MAT_CHROME):
			chrome_verts += 1
		elif mid == int(CarMaterials.MAT_GLASS):
			glass_verts += 1
		elif mid == int(CarMaterials.MAT_HEADLIGHT):
			headlight_verts += 1
		elif mid == int(CarMaterials.MAT_TAILLIGHT):
			taillight_verts += 1
	assert_fn.call(paint_verts > 40, "santa-camper has customizable MAT_PAINT body vertices")
	assert_fn.call(accent_verts > 40, "santa-camper has customizable MAT_ACCENT trim/hat/door vertices")
	assert_fn.call(chrome_verts > 40 and glass_verts > 20, "santa-camper has chrome hardware and tinted glass vertices")
	assert_fn.call(headlight_verts > 12 and taillight_verts > 12, "santa-camper has glowing headlights, taillights, and festive bulbs")

	var builder := CarMeshBuilder.new()
	var player := _make_racer("santa-1", true, "santa-camper", "clean")
	player.customization.paint_hex = "#15803D"
	player.customization.accent_hex = "#D91E36"
	builder.setup_pack([player], SceneTypes.VisualsConfigData.new(), "day")
	assert_fn.call(builder.get_paint_batch_count() == 1, "santa-camper batches into 1 MultiMesh draw call")
	builder.teardown()
	builder.free()


func _test_viviva_auto_chassis_and_wheel_sizing(assert_fn: Callable) -> void:
	var catalog := SceneCatalogLoader.load_catalog()
	assert_fn.call(catalog.get_chassis("viviva-auto") != null, "SceneCatalog includes viviva-auto")
	assert_fn.call(catalog.has_wheel("toy-6spoke"), "SceneCatalog includes toy-6spoke wheel style")
	assert_fn.call(catalog.has_wheel_size("stock") and catalog.has_wheel_size("staggered") and catalog.has_wheel_size("equal") and catalog.has_wheel_size("oversized"), "SceneCatalog includes all 4 wheelSize options")
	assert_fn.call(CarMaterials.WHEEL_STYLE_INDEX.has("toy-6spoke"), "CarMaterials registers toy-6spoke shader index")
	assert_fn.call(CarMaterials.RIM_COLOR_MAP.has("toy-6spoke"), "CarMaterials registers toy-6spoke rim color")

	var cm := CarChassisCatalog.get_or_build_chassis_meshes("viviva-auto")
	assert_fn.call(cm != null and cm.paint_mesh != null, "viviva-auto builds a unified ArrayMesh")
	assert_fn.call(cm.paint_mesh.get_surface_count() == 1, "viviva-auto uses a single unified surface (1 draw call)")

	var arrays: Array = cm.paint_mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	@warning_ignore("integer_division")
	var tri_count: int = indices.size() / 3
	assert_fn.call(verts.size() > 120 and tri_count > 120, "viviva-auto mesh has sculpted geometry (%d tris)" % tri_count)
	assert_fn.call(tri_count <= 2600, "viviva-auto stays within low-poly diecast triangle budget (%d <= 2600)" % tri_count)

	var paint_verts: int = 0
	var accent_verts: int = 0
	var trim_verts: int = 0
	var glass_verts: int = 0
	var headlight_verts: int = 0
	var taillight_verts: int = 0
	for uv2 in uv2s:
		var mid: int = int(roundf(uv2.x))
		if mid == int(CarMaterials.MAT_PAINT):
			paint_verts += 1
		elif mid == int(CarMaterials.MAT_ACCENT):
			accent_verts += 1
		elif mid == int(CarMaterials.MAT_DARK_TRIM):
			trim_verts += 1
		elif mid == int(CarMaterials.MAT_GLASS):
			glass_verts += 1
		elif mid == int(CarMaterials.MAT_HEADLIGHT):
			headlight_verts += 1
		elif mid == int(CarMaterials.MAT_TAILLIGHT):
			taillight_verts += 1
	assert_fn.call(paint_verts > 60, "viviva-auto has customizable MAT_PAINT body vertices")
	assert_fn.call(accent_verts > 60, "viviva-auto has customizable MAT_ACCENT supercharger blower vertices")
	assert_fn.call(trim_verts > 60 and glass_verts > 20, "viviva-auto has dark trim wing/diffuser/hood bay and glass vertices")
	assert_fn.call(headlight_verts >= 16 and taillight_verts >= 32, "viviva-auto has headlights and twin-bar taillight clusters")

	var viviva_stock := CarMeshBuilder.resolve_wheel_profile("viviva-auto", "stock")
	assert_fn.call(float(viviva_stock["r_scale"]) > float(viviva_stock["f_scale"]) + 0.25, "viviva-auto stock stance is prominently staggered")
	var apex_equal := CarMeshBuilder.resolve_wheel_profile("apex-proto", "equal")
	assert_fn.call(is_equal_approx(float(apex_equal["f_scale"]), float(apex_equal["r_scale"])), "equal wheelSize matches front and rear scales")
	var apex_stag := CarMeshBuilder.resolve_wheel_profile("apex-proto", "staggered")
	assert_fn.call(float(apex_stag["r_scale"]) > float(apex_stag["f_scale"]) + 0.25 and float(apex_stag["body_pitch"]) > 0.0, "staggered wheelSize enlarges rear wheels with rake on standard cars")
	var apex_big := CarMeshBuilder.resolve_wheel_profile("apex-proto", "oversized")
	assert_fn.call(float(apex_big["f_scale"]) > 1.2 and float(apex_big["body_y"]) > 0.03, "oversized wheelSize enlarges all wheels with clearance lift")

	var builder := CarMeshBuilder.new()
	var viviva := _make_racer("viviva-1", true, "viviva-auto", "clean")
	viviva.customization.paint_hex = "#D91E36"
	viviva.customization.accent_hex = "#FACC15"
	viviva.customization.wheels = "toy-6spoke"
	viviva.customization.wheel_size = "staggered"
	builder.setup_pack([viviva], SceneTypes.VisualsConfigData.new(), "day")
	assert_fn.call(builder.get_paint_batch_count() == 1, "viviva-auto batches into 1 MultiMesh draw call")
	assert_fn.call(is_equal_approx(builder._racer_style_r[0], 4.0 / 8.0), "toy-6spoke packs style index 4 into /8 wheel shader channel")
	builder.teardown()
	builder.free()


func _make_racer(
	id: String,
	is_player_flag: bool,
	chassis: String,
	livery: String
) -> StartingGrid.GridRacerState:
	var r := StartingGrid.GridRacerState.new()
	r.id = id
	r.is_player = is_player_flag
	var c := CarPresets.default_player_car()
	c.chassis = chassis
	c.livery = livery
	r.customization = c
	return r


func _test_world_prop_shader_and_cutout_include(assert_fn: Callable) -> void:
	assert_fn.call(
		not FileAccess.file_exists("res://src/rendering/shaders/sightline_cutout.gdshaderinc"),
		"sightline_cutout.gdshaderinc has been removed"
	)

	var shader_paths: Array[String] = [
		"res://src/rendering/shaders/world_prop.gdshader",
		"res://src/rendering/track/track_surface_opaque.gdshader",
		"res://src/rendering/track/track_surface_clear.gdshader",
		"res://src/rendering/track/track_prop_opaque.gdshader",
	]
	for path in shader_paths:
		var sh := load(path) as Shader
		assert_fn.call(sh != null, "%s loads cleanly" % path.get_file())
		if sh != null:
			var no_legacy_cutout: bool = (
				not sh.code.contains("sightline_cutout.gdshaderinc")
				and not sh.code.contains("u_sight_")
				and not sh.code.contains("apply_sightline_cutout")
				and not sh.code.contains("apply_track_sightline_cutout")
			)
			if path.ends_with("world_prop.gdshader"):
				assert_fn.call(
					no_legacy_cutout
					and sh.code.contains("u_prop_fade")
					and sh.code.contains("discard;"),
					"%s uses u_prop_fade Bayer dither discard without legacy sightline_cutout" % path.get_file()
				)
			else:
				assert_fn.call(
					no_legacy_cutout and not sh.code.contains("discard;"),
					"%s has no sightline cutout uniforms or discard instructions" % path.get_file()
				)

	var clear_shader := load("res://src/rendering/track/track_surface_clear.gdshader") as Shader
	assert_fn.call(
		clear_shader != null and clear_shader.code.contains("ALPHA ="),
		"track_surface_clear.gdshader preserves translucency alpha blending"
	)

	var track_prop_shader := load("res://src/rendering/track/track_prop_opaque.gdshader") as Shader
	var tm := TrackMaterials.new(4)
	assert_fn.call(
		tm.gantry_mat is ShaderMaterial and (tm.gantry_mat as ShaderMaterial).shader == track_prop_shader,
		"TrackMaterials gantry_mat uses unshaded track_prop_opaque.gdshader"
	)
	assert_fn.call(
		tm.pylon_clip_mat == tm.pier_mat
		and tm.pier_mat == tm.gantry_mat
		and tm.gantry_mat == tm.buoy_mat
		and tm.buoy_mat == tm.fence_post_mat,
		"Vertex-colored opaque track props share a single ShaderMaterial instance"
	)

	var lit_surf_shader := load("res://src/rendering/track/track_surface_opaque_lit.gdshader") as Shader
	var lit_prop_shader := load("res://src/rendering/track/track_prop_opaque_lit.gdshader") as Shader
	assert_fn.call(lit_surf_shader != null and not lit_surf_shader.code.contains("render_mode unshaded"), "track_surface_opaque_lit.gdshader loads as lit shader")
	assert_fn.call(lit_prop_shader != null and not lit_prop_shader.code.contains("render_mode unshaded"), "track_prop_opaque_lit.gdshader loads as lit shader")
	tm.set_shadow_receiving(true)
	assert_fn.call(
		tm.is_shadow_receiving()
		and tm.track_opaque_mat.shader == lit_surf_shader
		and (tm.gantry_mat as ShaderMaterial).shader == lit_prop_shader,
		"TrackMaterials.set_shadow_receiving(true) swaps opaque track & props to lit shaders"
	)
	tm.set_shadow_receiving(false)
	assert_fn.call(
		not tm.is_shadow_receiving()
		and tm.track_opaque_mat.shader == TrackMaterials.TRACK_SURFACE_OPAQUE_SHADER
		and (tm.gantry_mat as ShaderMaterial).shader == track_prop_shader,
		"TrackMaterials.set_shadow_receiving(false) restores unshaded shaders"
	)


func _test_track_provider_registry_and_prop_gating(assert_fn: Callable) -> void:
	var registry := TrackProviderRegistry.new()
	assert_fn.call(registry.has_provider("toy-plastic"), "TrackProviderRegistry registers toy-plastic by default")
	assert_fn.call(registry.resolve_track_type_id("nonexistent-type") == "toy-plastic", "Unknown track type falls back to toy-plastic")

	var provider := registry.create_provider("toy-plastic")
	assert_fn.call(provider is ToyPlasticTrackProvider, "Registry instantiates ToyPlasticTrackProvider")
	var course := SimTypes.TrackCourseData.new()
	course.track_width_meters = 8.4
	course.track_half_width = 4.2
	provider.setup_materials(course, SceneTypes.VisualsConfigData.new(), {}, "day")

	var water_specs := provider.get_prop_layer_specs(course, OverSeaBlueprint.create())
	var water_ids: PackedStringArray = PackedStringArray()
	for s in water_specs:
		water_ids.append(s.layer_id)
	assert_fn.call(
		water_ids.has(ToyPlasticTrackProvider.LAYER_FOAM) and water_ids.has(ToyPlasticTrackProvider.LAYER_BUOYS),
		"Open-water blueprint enables foam and buoy prop layers"
	)

	var dry_bp := LocationBlueprint.LocationSpatialBlueprint.new()
	var dry_specs := provider.get_prop_layer_specs(course, dry_bp)
	var dry_ids: PackedStringArray = PackedStringArray()
	for s in dry_specs:
		dry_ids.append(s.layer_id)
	assert_fn.call(
		not dry_ids.has(ToyPlasticTrackProvider.LAYER_FOAM) and not dry_ids.has(ToyPlasticTrackProvider.LAYER_BUOYS),
		"Non-open-water blueprint omits foam and buoy prop layers"
	)
	provider.dispose()


func _test_slice3_cars_and_vfx(assert_fn: Callable) -> void:
	var new_shaders: Array[Shader] = [
		CarMaterials.CAR_PAINT_LIT_SHADER,
		CarMaterials.CAR_WHEEL_LIT_SHADER,
		CarMaterials.CAR_LIGHT_POOL_SHADER,
		CarMaterials.CAR_SIREN_GLOW_SHADER,
		ParticlePool.PARTICLE_ADDITIVE_SHADER,
		ParticlePool.PARTICLE_SOFT_SHADER,
		TrackMaterials.OIL_SLICK_SHADER,
	]
	for sh in new_shaders:
		assert_fn.call(sh != null, "Slice 3 shader loads cleanly")
		if sh != null:
			assert_fn.call(not sh.code.contains("uniform int "), "Slice 3 shader avoids int uniforms (ANGLE safe)")
	assert_fn.call(not CarMaterials.CAR_PAINT_LIT_SHADER.code.contains("render_mode unshaded"), "car_paint_lit.gdshader is lit PBR")
	assert_fn.call(not CarMaterials.CAR_WHEEL_LIT_SHADER.code.contains("render_mode unshaded"), "car_wheel_lit.gdshader is lit PBR")

	# All 8 catalog chassis build clean single-surface meshes with paint/headlight/taillight tags.
	var cat := SceneCatalogLoader.load_catalog()
	var chassis_ids := cat.get_chassis_ids()
	assert_fn.call(chassis_ids.size() >= 8, "Catalog defines at least 8 chassis")
	for cid in chassis_ids:
		var cm := CarChassisCatalog.get_or_build_chassis_meshes(str(cid))
		assert_fn.call(cm != null and cm.paint_mesh != null and cm.paint_mesh.get_surface_count() == 1, "%s builds 1-surface ArrayMesh" % cid)
		var arr: Array = cm.paint_mesh.surface_get_arrays(0)
		var uv2s: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
		var has_p := false
		var has_hl := false
		var has_tl := false
		for uv2 in uv2s:
			var m := int(roundf(uv2.x))
			if m == int(CarMaterials.MAT_PAINT): has_p = true
			elif m == int(CarMaterials.MAT_HEADLIGHT): has_hl = true
			elif m == int(CarMaterials.MAT_TAILLIGHT): has_tl = true
		assert_fn.call(has_p and has_hl and has_tl, "%s has paint, headlight & taillight tags" % cid)

	# PBR toggle switches shaders & preserves exact window tint override.
	var builder := CarMeshBuilder.new()
	var player := _make_racer("p-s3", true, "apex-proto", "rally-stripes")
	builder.setup_pack([player], SceneTypes.VisualsConfigData.new(), "night")
	builder.set_exact_window_tint(true, Color("#0C3B78"))
	var pbr_prof := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_ULTRA)
	pbr_prof.pbr_cars_enabled = true
	builder.apply_quality_profile(pbr_prof)
	assert_fn.call(builder._paint_shader_mat.shader == CarMaterials.CAR_PAINT_LIT_SHADER, "pbr_cars_enabled=true activates car_paint_lit.gdshader")
	assert_fn.call(builder._wheel_shader_mat.shader == CarMaterials.CAR_WHEEL_LIT_SHADER, "pbr_cars_enabled=true activates car_wheel_lit.gdshader")
	assert_fn.call(is_equal_approx(float(builder._paint_shader_mat.get_shader_parameter("use_exact_window_tint")), 1.0), "PBR swap preserves exact window tint")
	var low_prof := RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_PERFORMANCE)
	builder.apply_quality_profile(low_prof)
	assert_fn.call(builder._paint_shader_mat.shader == CarMaterials.CAR_PAINT_SHADER, "pbr_cars_enabled=false restores car_paint.gdshader")
	assert_fn.call(builder._wheel_shader_mat.shader == CarMaterials.CAR_WHEEL_SHADER, "pbr_cars_enabled=false restores car_wheel.gdshader")
	builder.teardown()
	builder.free()

	# 3-layer ParticlePool emits and auto-clears cleanly.
	var pool := ParticlePool.new()
	pool.emit_spark(Vector3.ZERO, Vector3.UP, Vector3(0.0, 0.0, 20.0))
	pool.emit_impact_sparks(Vector3.ZERO, Vector3.UP, Vector3.ZERO, 1.0)
	pool.emit_tire_smoke(Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, Vector3(0.0, 0.0, 15.0), 1.0)
	pool.emit_slipstream_ribbon(Vector3.ZERO, Vector3.FORWARD, Vector3.RIGHT, Vector3.UP, 28.0, true)
	pool.emit_splash(Vector3.ZERO, 1.0)
	pool.emit_landing_dust(Vector3.ZERO, Vector3.UP, Vector3.RIGHT, 1.0)
	assert_fn.call(pool.get_active_count() > 30, "3-layer ParticlePool tracks emitted particles across all layers")
	pool.step(2.5)
	assert_fn.call(pool.get_active_count() == 0, "ParticlePool auto-clears expired particles across all layers")
	pool.free()



