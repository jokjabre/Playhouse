extends SceneTree
## Reusable Vulkan Forward Mobile / OpenGL3 car chassis preview & verification script.
## Loads requested chassis IDs through the real CarChassisCatalog + CarMeshBuilder pipeline,
## validates PBR + unshaded fallback modes, integrated strobes, and original wheel batching,
## and renders lineup, closeup, and opposite-phase strobe PNGs.
##
## Environment variables:
##   PLAYHOUSE_PREVIEW_CHASSIS  Comma-separated chassis IDs (required)
##   PLAYHOUSE_PREVIEW_DIR      Output directory (default: /workspace/.temp/car-preview)

const STROBE_FREQ_RAD_PER_SEC: float = 18.0
const CAR_SPACING_X: float = 1.35

var _failed: bool = false


func _initialize() -> void:
	call_deferred(&"_run_preview")


func _resolve_out_dir() -> String:
	var env_dir: String = OS.get_environment("PLAYHOUSE_PREVIEW_DIR").strip_edges()
	if not env_dir.is_empty():
		return env_dir
	return "/workspace/.temp/car-preview"


func _resolve_chassis_ids() -> PackedStringArray:
	var raw: String = OS.get_environment("PLAYHOUSE_PREVIEW_CHASSIS").strip_edges()
	var out := PackedStringArray()
	if raw.is_empty():
		return out
	for part in raw.split(",", false):
		var cid: String = part.strip_edges()
		if not cid.is_empty():
			out.append(cid)
	return out


func _count_mesh_tris(mesh: ArrayMesh) -> int:
	if mesh == null:
		return 0
	var total: int = 0
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		if arrays.size() <= Mesh.ARRAY_INDEX:
			continue
		var idxs := arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
		if not idxs.is_empty():
			total += idxs.size() / 3
		else:
			var verts := arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
			total += verts.size() / 3
	return total


func _make_racers(chassis_ids: PackedStringArray) -> Array:
	var cat := SceneCatalogLoader.load_catalog()
	var racers: Array = []
	var start_x: float = -0.5 * float(chassis_ids.size() - 1) * CAR_SPACING_X
	for i in range(chassis_ids.size()):
		var cid: String = chassis_ids[i]
		var r := StartingGrid.GridRacerState.new()
		r.id = "%s_%d" % [cid, i]
		r.name = cid
		r.is_player = (i == 0)
		r.pos = Vector3(start_x + float(i) * CAR_SPACING_X, 0.0, 0.0)
		r.forward = Vector3(0.0, 0.0, 1.0)
		r.up = Vector3(0.0, 1.0, 0.0)
		r.right = Vector3(1.0, 0.0, 0.0)
		r.airborne = false
		r.waiting_to_start = false
		r.hidden_for_respawn = false

		var custom := SimTypes.CarCustomizationData.new()
		custom.chassis = cid
		custom.paint_hex = "#1D4ED8"
		custom.accent_hex = "#F8FAFC"
		custom.livery = "clean"
		custom.wheels = "chrome-5spoke"
		custom.wheel_size = "stock"
		custom.emergency_gear = "police" if EmergencyParts.is_emergency_chassis(cid) else "none"
		if cat != null and cat.has_chassis(cid):
			var meta: SceneCatalogLoader.ChassisMeta = cat.get_chassis(cid)
			if meta != null and not meta.default_slot.is_empty():
				var ds: Dictionary = meta.default_slot
				custom.paint_hex = str(ds.get("paintHex", custom.paint_hex))
				custom.accent_hex = str(ds.get("accentHex", custom.accent_hex))
				custom.livery = str(ds.get("livery", custom.livery))
				custom.wheels = str(ds.get("wheels", custom.wheels))
				custom.emergency_gear = str(ds.get("emergencyGear", custom.emergency_gear))
		custom.lightbar = custom.emergency_gear
		r.customization = custom
		racers.append(r)
	return racers


func _build_studio_env(is_night: bool) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.08) if is_night else Color(0.76, 0.84, 0.94)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.18, 0.24, 0.36) if is_night else Color(0.86, 0.91, 0.98)
	env.ambient_light_energy = 0.35 if is_night else 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	return env


func _wait_frames(count: int = 2) -> void:
	for _i in range(count):
		await process_frame
		await RenderingServer.frame_post_draw


func _capture_png(out_path: String) -> void:
	await _wait_frames(2)
	var img := root.get_texture().get_image()
	if img == null or img.is_empty():
		printerr("ERROR: Empty viewport image for %s" % out_path)
		_failed = true
		return
	var err := img.save_png(out_path)
	if err != OK:
		printerr("ERROR: Failed to save PNG %s (err=%d)" % [out_path, err])
		_failed = true
		return
	print("Saved: %s (%dx%d)" % [out_path, img.get_width(), img.get_height()])


func _run_preview() -> void:
	var chassis_ids := _resolve_chassis_ids()
	if chassis_ids.is_empty():
		printerr("ERROR: PLAYHOUSE_PREVIEW_CHASSIS env var is empty.")
		quit(1)
		return

	var out_dir := _resolve_out_dir()
	DirAccess.make_dir_recursive_absolute(out_dir)

	var cat := SceneCatalogLoader.load_catalog()
	var strobe_ids := PackedStringArray()
	var wheel_ids := PackedStringArray()

	for cid in chassis_ids:
		if cat == null or not cat.has_chassis(cid):
			printerr("ERROR: Chassis '%s' is not registered in scene-catalog.json" % cid)
			_failed = true
		var cm := CarChassisCatalog.get_or_build_chassis_meshes(cid)
		if cm == null or cm.paint_mesh == null:
			printerr("ERROR: Failed to build chassis mesh for '%s'" % cid)
			_failed = true
			continue
		var tris := _count_mesh_tris(cm.paint_mesh)
		if tris <= 0:
			printerr("ERROR: Chassis '%s' has 0 triangles" % cid)
			_failed = true
		var has_alb := cm.baked_albedo_tex != null
		var has_str := cm.baked_strobe_tex != null
		var integrated := cm.has_integrated_strobes
		var has_wm := cm.wheel_mesh != null
		var has_wt := cm.wheel_albedo_tex != null
		print("[CHECK] %s: tris=%d albedo=%s strobe=%s integrated=%s wheel_mesh=%s wheel_tex=%s" % [
			cid, tris, str(has_alb), str(has_str), str(integrated), str(has_wm), str(has_wt)
		])
		if integrated or EmergencyParts.is_emergency_chassis(cid):
			strobe_ids.append(cid)
		if has_wm:
			wheel_ids.append(cid)

	if _failed:
		quit(1)
		return

	var stage := Node3D.new()
	root.add_child(stage)

	var world_env := WorldEnvironment.new()
	world_env.environment = _build_studio_env(false)
	stage.add_child(world_env)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-42.0, -34.0, 0.0)
	key_light.light_energy = 1.45
	key_light.shadow_enabled = true
	stage.add_child(key_light)

	var fill_light := DirectionalLight3D.new()
	fill_light.rotation_degrees = Vector3(-24.0, 145.0, 0.0)
	fill_light.light_energy = 0.55
	fill_light.light_color = Color(0.76, 0.86, 1.0)
	stage.add_child(fill_light)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 40.0)
	ground.mesh = plane
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.32, 0.35, 0.40)
	gmat.roughness = 0.82
	ground.material_override = gmat
	stage.add_child(ground)

	var cam := Camera3D.new()
	cam.fov = 38.0
	stage.add_child(cam)
	cam.current = true

	var racers := _make_racers(chassis_ids)
	var builder := CarMeshBuilder.new()
	stage.add_child(builder)

	var pbr_profile := RenderQualityProfile.new()
	pbr_profile.pbr_cars_enabled = true
	pbr_profile.clearcoat_enabled = true
	pbr_profile.rich_shading_enabled = true
	pbr_profile.env_detail_level = 3
	builder.apply_quality_profile(pbr_profile)
	builder.setup_pack(racers, null, "day", TrackGeometry.BASE_CAR_WIDTH_M)

	for wid in wheel_ids:
		var node_name := "CarWheels_%s" % wid
		var found := builder.get_node_or_null(node_name) != null
		print("[CHECK] %s batch node %s: %s" % [wid, node_name, str(found)])
		if not found:
			printerr("ERROR: Missing expected per-chassis wheel batch node '%s'" % node_name)
			_failed = true

	var lb_rig := builder.get_lightbar_rig()
	var lb_count: int = lb_rig._lightbar_racer_indices.size() if lb_rig != null else 0
	var expected_lb: int = 0
	for i in range(chassis_ids.size()):
		var cid: String = chassis_ids[i]
		var r := racers[i] as StartingGrid.GridRacerState
		if r != null and r.customization != null and EmergencyParts.LIGHTBAR_SPECS.has(r.customization.lightbar) and not CarChassisCatalog.has_integrated_strobes(cid):
			expected_lb += 1
	print("[CHECK] LightbarRig bolted count=%d (expected=%d)" % [lb_count, expected_lb])
	if lb_count != expected_lb:
		printerr("ERROR: LightbarRig bolted count mismatch (got %d, expected %d)" % [lb_count, expected_lb])
		_failed = true

	# Exercise unshaded fallback path once, then return to PBR for screenshots.
	var unshaded_profile := RenderQualityProfile.new()
	unshaded_profile.pbr_cars_enabled = false
	builder.apply_quality_profile(unshaded_profile)
	builder.update_pack(racers, 0.016, 0.5, PackedFloat32Array(), 1.0, "day", true)
	await _wait_frames(1)

	builder.apply_quality_profile(pbr_profile)
	builder.update_pack(racers, 0.016, 0.5, PackedFloat32Array(), 1.0, "day", true)

	# 1. Lineup Front 3/4 (Day)
	var span_x: float = maxf(1.8, float(chassis_ids.size()) * CAR_SPACING_X)
	cam.look_at_from_position(Vector3(span_x * 0.72, 1.35, span_x * 1.15), Vector3(0.0, 0.25, 0.0), Vector3.UP)
	await _capture_png(out_dir.path_join("lineup_front_day.png"))

	# 2. Lineup Rear 3/4 (Day)
	cam.look_at_from_position(Vector3(-span_x * 0.72, 1.35, -span_x * 1.15), Vector3(0.0, 0.25, 0.0), Vector3.UP)
	await _capture_png(out_dir.path_join("lineup_rear_day.png"))

	# 3. Per-car front-side 3/4 closeup (Day)
	for i in range(chassis_ids.size()):
		var cid: String = chassis_ids[i]
		var r := racers[i] as StartingGrid.GridRacerState
		var cx: float = r.pos.x
		cam.look_at_from_position(Vector3(cx + 1.55, 0.72, 1.45), Vector3(cx, 0.24, 0.0), Vector3.UP)
		await _capture_png(out_dir.path_join("closeup_%s.png" % cid))

	# 4. Night opposite-phase strobe shots for emergency / integrated-strobe cars
	if not strobe_ids.is_empty():
		world_env.environment = _build_studio_env(true)
		key_light.light_energy = 0.22
		fill_light.light_energy = 0.16
		gmat.albedo_color = Color(0.10, 0.11, 0.14)
		for i in range(chassis_ids.size()):
			var cid: String = chassis_ids[i]
			if not strobe_ids.has(cid):
				continue
			var r := racers[i] as StartingGrid.GridRacerState
			var cx: float = r.pos.x
			var s_phase: float = EmergencyParts.compute_strobe_phase_norm(i) * TAU
			var period: float = TAU / STROBE_FREQ_RAD_PER_SEC
			var t_red: float = fposmod((PI * 0.5 - s_phase) / STROBE_FREQ_RAD_PER_SEC, period)
			var t_blue: float = fposmod(t_red + period * 0.5, period)
			cam.look_at_from_position(Vector3(cx + 1.35, 0.78, 1.60), Vector3(cx, 0.28, 0.0), Vector3.UP)

			builder.update_pack(racers, 0.016, t_red, PackedFloat32Array(), 1.0, "night", true)
			await _capture_png(out_dir.path_join("strobe_red_%s.png" % cid))

			builder.update_pack(racers, 0.016, t_blue, PackedFloat32Array(), 1.0, "night", true)
			await _capture_png(out_dir.path_join("strobe_blue_%s.png" % cid))

	if _failed:
		printerr("PREVIEW_CHECKS_FAILED")
		quit(1)
		return

	print("ALL_CHECKS_PASSED")
	quit(0)
