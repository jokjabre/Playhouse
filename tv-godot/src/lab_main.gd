extends Node3D
## Standalone Scenario Lab entry point (res://src/lab_main.tscn).
## Completely isolated from HostUiShell, ToyboxDeck, Settings, Remote/Firebase, and Show Mode.
## Reuses only core simulation, EnvironmentRegistry, TrackChunkRenderer, CarMeshBuilder, and ParticlePool.

var _world_root: Node3D = null
var _camera: Camera3D = null
var _env_registry: EnvironmentRegistry = null
var _environment: EnvironmentProvider = null
var _track_renderer: TrackChunkRenderer = null
var _car_renderer: CarMeshBuilder = null
var _particle_pool: ParticlePool = null
var _respawn_viz: RespawnVisualizerController = null
var _debug_mesh_inst: MeshInstance3D = null
var _debug_mesh: ImmediateMesh = null
var _debug_mat: StandardMaterial3D = null
var _ui_layer: CanvasLayer = null
var _lab_overlay: LabOverlay = null
var _lab_ctrl: LabHostController = LabHostController.new()

var _active_stage_id: String = ""
var _visual_elapsed: float = 0.0
var _quality_profile: RenderQualityProfile = null
var _orbit_dragging: bool = false
var _recorder: ViewportRecorderController = null
var _save_file_dialog: FileDialog = null
var _open_file_dialog: FileDialog = null
var _web_name_dialog: ConfirmationDialog = null
var _web_name_edit: LineEdit = null
var _preset_name_dialog: ConfirmationDialog = null
var _preset_name_edit: LineEdit = null
var _pending_preset_json: String = ""
var _awaiting_web_import: bool = false
var _active_preset_name: String = ""
var _tire_smoke_cooldowns: PackedFloat32Array = PackedFloat32Array()
var _boost_fx_cooldowns: PackedFloat32Array = PackedFloat32Array()


func _ready() -> void:
	PhysicsServer3D.set_active(false)
	PhysicsServer2D.set_active(false)
	_quality_profile = RenderQualityProfile.for_level(RenderQualityProfile.LEVEL_HIGH, false)
	_setup_world()
	_setup_recorder()
	_setup_ui()

	var req := _lab_ctrl.parse_launch_request()
	var scenario_id: String = str(req.get("scenario", LabRegistry.DEFAULT_SCENARIO_ID))
	var params: Dictionary = req.get("params", {}) as Dictionary
	var seed_val: int = int(req.get("seed", 42))
	_start_scenario(scenario_id, params, seed_val)


func _exit_tree() -> void:
	if _lab_ctrl != null:
		_lab_ctrl.stop()


func _process(delta: float) -> void:
	if _lab_ctrl == null or not _lab_ctrl.is_active():
		return
	var frame_dt: float = minf(maxf(0.0, delta), 0.05)
	var aspect: float = _compute_viewport_aspect()
	var pose: CameraModes.CameraPose = _lab_ctrl.step_visual_frame(frame_dt, aspect)
	_apply_camera_pose(pose)

	var visual_dt: float = 0.0 if _lab_ctrl.runner.is_paused else frame_dt * _lab_ctrl.runner.time_scale
	_visual_elapsed += visual_dt
	var scene := _lab_ctrl.runner.scene
	var lighting_mode: String = scene.lighting_mode if scene != null else "day"

	if _environment != null:
		_environment.update_sun_target(pose.look_at)
		_environment.update_environment(visual_dt, pose.position)
	if _track_renderer != null:
		_track_renderer.update_visuals(visual_dt, _lab_ctrl.runner.time_scale, _lab_ctrl.runner.race_time)
	if _car_renderer != null:
		_car_renderer.update_pack(
			_lab_ctrl.runner.racers,
			visual_dt,
			_visual_elapsed,
			_lab_ctrl.runner.fixed_step.prev_poses_buf.data,
			_lab_ctrl.runner.fixed_step.last_alpha,
			lighting_mode,
			true
		)
	if _particle_pool != null:
		_step_lab_fx(visual_dt)
		_particle_pool.step(visual_dt)
	if _respawn_viz != null:
		var r_style: String = str(_lab_ctrl.runner.params.get("respawn_style", DomainTypes.DEFAULT_RESPAWN_STYLE))
		_respawn_viz.update(_lab_ctrl.runner.racers, r_style, visual_dt)
	if _lab_overlay != null and _lab_ctrl.should_refresh_hud(delta):
		_lab_overlay.update_telemetry(_lab_ctrl.runner.get_live_hud(), _lab_ctrl.runner.seed_val, _lab_ctrl.runner.is_paused, _lab_ctrl.get_camera_target_label())
	if _awaiting_web_import:
		_poll_web_import()


func _step_lab_fx(dt: float) -> void:
	if _particle_pool == null or _lab_ctrl == null or _lab_ctrl.runner == null:
		return
	if dt <= 0.0:
		return
	var racers := _lab_ctrl.runner.racers
	var n: int = racers.size()
	if _tire_smoke_cooldowns.size() < n:
		var prev_sz: int = _tire_smoke_cooldowns.size()
		_tire_smoke_cooldowns.resize(n)
		for k in range(prev_sz, n):
			_tire_smoke_cooldowns[k] = 0.0
	if _boost_fx_cooldowns.size() < n:
		var prev_bsz: int = _boost_fx_cooldowns.size()
		_boost_fx_cooldowns.resize(n)
		for k in range(prev_bsz, n):
			_boost_fx_cooldowns[k] = 0.0

	if LabTuning.pending_impact_fx > 0.0:
		LabTuning.pending_impact_fx = 0.0

	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if _tire_smoke_cooldowns[i] > 0.0:
			_tire_smoke_cooldowns[i] = maxf(0.0, _tire_smoke_cooldowns[i] - dt)
		if _boost_fx_cooldowns[i] > 0.0:
			_boost_fx_cooldowns[i] = maxf(0.0, _boost_fx_cooldowns[i] - dt)
		if r.just_boosted > 0.1:
			_particle_pool.emit_booster_burst(
				r.pos, r.forward, r.right, r.up, r.vel, clampf(r.just_boosted, 0.45, 0.90)
			)
			_boost_fx_cooldowns[i] = 0.11
			r.just_boosted = 0.0
		elif not r.in_ocean and not r.in_water and r.booster_fx_timer > 0.08 and _boost_fx_cooldowns[i] <= 0.0:
			_particle_pool.emit_booster_burst(
				r.pos, r.forward, r.right, r.up, r.vel, 0.55
			)
			_boost_fx_cooldowns[i] = 0.11
		if r.just_self_righted > 0.1:
			_particle_pool.emit_self_right_pulse(
				r.pos, r.forward, r.right, r.up, r.vel, clampf(r.just_self_righted, 0.5, 1.2)
			)
			r.just_self_righted = 0.0
		if r.just_oil_slipped > 0.1:
			_particle_pool.emit_oil_spray(
				r.pos, r.forward, r.right, r.up, r.vel, clampf(r.just_oil_slipped, 0.5, 1.2)
			)
			r.just_oil_slipped = 0.0
		if r.just_takedown_impact > 0.0:
			r.just_takedown_impact = 0.0
		var is_drifter: bool = r.role_id == Wheel3DRoles.ROLE_DRIFTER
		var smoke_thresh: float = 0.28 if is_drifter else 0.45
		var want_smoke: bool = (r.slip_intensity > smoke_thresh or r.spin_out_timer > 0.05)
		if (
			not r.airborne
			and not r.in_ocean
			and not r.in_water
			and want_smoke
			and _tire_smoke_cooldowns[i] <= 0.0
		):
			_tire_smoke_cooldowns[i] = 0.10
			var base_smoke: float = maxf(r.slip_intensity, 0.85 if r.spin_out_timer > 0.05 else 0.45)
			var smoke_int: float = clampf(base_smoke * (1.22 if is_drifter else 1.0), 0.45, 1.0)
			_particle_pool.emit_tire_smoke(r.pos, r.forward, r.right, r.up, r.vel, smoke_int)


func _input(event: InputEvent) -> void:
	if event == null:
		return
	if _orbit_dragging and event is InputEventMouseButton:
		var mb_rel := event as InputEventMouseButton
		if mb_rel.button_index == MOUSE_BUTTON_MIDDLE and not mb_rel.pressed:
			_orbit_dragging = false
			return
	if not event.is_pressed() or event.is_echo():
		return
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_SPACE:
			_on_play_pause_toggled()
			get_viewport().set_input_as_handled()
		elif key_ev.keycode == KEY_R:
			_on_reset_requested()
			get_viewport().set_input_as_handled()
		elif key_ev.keycode == KEY_PERIOD:
			_on_step_tick_requested(1)
			get_viewport().set_input_as_handled()
		elif key_ev.keycode == KEY_F11:
			var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
			var is_fs: bool = (
				mode == DisplayServer.WINDOW_MODE_FULLSCREEN
				or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
			)
			DisplayServer.window_set_mode(
				DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN
			)
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event == null or _camera == null or _lab_ctrl == null:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_orbit_dragging = mb.pressed
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var origin: Vector3 = _camera.project_ray_origin(mb.position)
			var dir: Vector3 = _camera.project_ray_normal(mb.position)
			var hit_idx: int = _lab_ctrl.pick_racer_at_ray(origin, dir)
			_lab_ctrl.lock_on_racer(hit_idx)
			_refresh_hud_now()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_lab_ctrl.zoom_by(1.0)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_lab_ctrl.zoom_by(-1.0)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _orbit_dragging:
		var mm := event as InputEventMouseMotion
		_lab_ctrl.orbit_by(mm.relative.x, mm.relative.y)
		get_viewport().set_input_as_handled()


func _setup_world() -> void:
	_world_root = Node3D.new()
	_world_root.name = "LabWorldRoot"
	add_child(_world_root)

	_camera = Camera3D.new()
	_camera.name = "LabCamera"
	_camera.near = 0.25
	_camera.far = 1400.0
	_camera.fov = 50.0
	_camera.current = true
	_world_root.add_child(_camera)

	_env_registry = EnvironmentRegistry.new()
	_environment = _env_registry.create_provider(SceneCatalogLoader.DEFAULT_STAGE_ID)
	_active_stage_id = SceneCatalogLoader.DEFAULT_STAGE_ID
	_world_root.add_child(_environment)

	_track_renderer = TrackChunkRenderer.new()
	_world_root.add_child(_track_renderer)

	_car_renderer = CarMeshBuilder.new()
	_world_root.add_child(_car_renderer)

	_particle_pool = ParticlePool.new()
	_particle_pool.name = "LabParticlePool"
	_world_root.add_child(_particle_pool)

	_respawn_viz = RespawnVisualizerController.new()
	_world_root.add_child(_respawn_viz)

	_debug_mesh = ImmediateMesh.new()
	_debug_mat = StandardMaterial3D.new()
	_debug_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_debug_mat.vertex_color_use_as_albedo = true
	_debug_mat.no_depth_test = true
	_debug_mesh_inst = MeshInstance3D.new()
	_debug_mesh_inst.name = "LabDebugGizmos"
	_debug_mesh_inst.mesh = _debug_mesh
	_debug_mesh_inst.material_override = _debug_mat
	_debug_mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_debug_mesh_inst.visible = false
	_world_root.add_child(_debug_mesh_inst)

	if _quality_profile != null:
		_environment.apply_quality_profile(_quality_profile)
		_track_renderer.apply_quality_profile(_quality_profile)
		_car_renderer.apply_quality_profile(_quality_profile)
		_particle_pool.apply_quality_profile(_quality_profile)


func _setup_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "LabUiLayer"
	_ui_layer.layer = 10
	add_child(_ui_layer)

	_lab_overlay = LabOverlay.new()
	_lab_overlay.visible = true
	_lab_overlay.param_changed.connect(_on_param_changed)
	_lab_overlay.play_pause_toggled.connect(_on_play_pause_toggled)
	_lab_overlay.step_tick_requested.connect(_on_step_tick_requested)
	_lab_overlay.time_scale_selected.connect(_on_time_scale_selected)
	_lab_overlay.reset_requested.connect(_on_reset_requested)
	_lab_overlay.reroll_seed_requested.connect(_on_reroll_seed_requested)
	_lab_overlay.camera_mode_selected.connect(_on_camera_mode_selected)
	_lab_overlay.debug_toggled.connect(_on_debug_toggled)
	_lab_overlay.copy_seed_requested.connect(_on_copy_seed_requested)
	_lab_overlay.copy_repro_requested.connect(_on_copy_repro_requested)
	_lab_overlay.copy_web_url_requested.connect(_on_copy_web_url_requested)
	_lab_overlay.copy_json_requested.connect(_on_copy_json_requested)
	_lab_overlay.save_file_requested.connect(_on_save_file_requested)
	_lab_overlay.save_preset_requested.connect(_on_save_preset_requested)
	_lab_overlay.load_saved_preset_requested.connect(_on_load_saved_preset_requested)
	_lab_overlay.delete_saved_preset_requested.connect(_on_delete_saved_preset_requested)
	_lab_overlay.import_preset_requested.connect(_on_import_preset_requested)
	_lab_overlay.record_toggled.connect(_on_record_toggled)
	_lab_overlay.save_log_requested.connect(_on_save_log_requested)
	_lab_overlay.exit_requested.connect(_on_exit_requested)
	_lab_overlay.scenario_selected.connect(_on_scenario_selected)
	_ui_layer.add_child(_lab_overlay)
	_setup_save_dialogs()
	if _recorder != null:
		_lab_overlay.set_recording_state(_recorder.get_status(), 0.0, _recorder.is_supported())


func _setup_save_dialogs() -> void:
	_preset_name_dialog = ConfirmationDialog.new()
	_preset_name_dialog.title = "Save Named Preset"
	_preset_name_dialog.ok_button_text = "Save"
	_preset_name_edit = LineEdit.new()
	_preset_name_edit.custom_minimum_size = Vector2(280, 0)
	_preset_name_edit.placeholder_text = "e.g. Wall Grind Test"
	_preset_name_dialog.add_child(_preset_name_edit)
	_preset_name_dialog.confirmed.connect(_on_named_preset_confirmed)
	_ui_layer.add_child(_preset_name_dialog)

	if OS.has_feature("web"):
		_web_name_dialog = ConfirmationDialog.new()
		_web_name_dialog.title = "Save JSON File"
		_web_name_dialog.ok_button_text = "Download"
		_web_name_edit = LineEdit.new()
		_web_name_edit.custom_minimum_size = Vector2(280, 0)
		_web_name_edit.placeholder_text = "pursuit_1v1-preset"
		_web_name_dialog.add_child(_web_name_edit)
		_web_name_dialog.confirmed.connect(_on_web_file_name_confirmed)
		_ui_layer.add_child(_web_name_dialog)
	else:
		_save_file_dialog = FileDialog.new()
		_save_file_dialog.title = "Save JSON File"
		_save_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_save_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_save_file_dialog.filters = PackedStringArray(["*.json ; JSON Preset"])
		_save_file_dialog.file_selected.connect(_on_desktop_file_selected)
		_ui_layer.add_child(_save_file_dialog)

		_open_file_dialog = FileDialog.new()
		_open_file_dialog.title = "Import Fixture Preset or Log"
		_open_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_open_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_open_file_dialog.filters = PackedStringArray(["*.json ; JSON Preset or Log"])
		_open_file_dialog.file_selected.connect(_on_desktop_import_file_selected)
		_ui_layer.add_child(_open_file_dialog)


func _setup_recorder() -> void:
	_recorder = ViewportRecorderController.new()
	_recorder.status_changed.connect(_on_recorder_status_changed)
	_recorder.recording_ready_to_save.connect(_on_recording_ready_to_save)
	_recorder.recording_saved.connect(_on_recording_saved)
	_recorder.recording_failed.connect(_on_recording_failed)
	add_child(_recorder)


func _start_scenario(scenario_id: String, params: Dictionary, seed_val: int) -> void:
	if not _lab_ctrl.start(scenario_id, params, seed_val):
		push_error("LabMain: failed to start scenario '%s'" % scenario_id)
		return
	_lab_overlay.bind_scenario(_lab_ctrl.runner.scenario, _lab_ctrl.runner.params, _lab_ctrl.runner.seed_val)
	_refresh_saved_presets_ui()
	_sync_world_renderers()
	_refresh_hud_now()


func _refresh_saved_presets_ui() -> void:
	if _lab_overlay == null or _lab_ctrl == null or _lab_ctrl.runner.scenario == null:
		return
	var sid: String = _lab_ctrl.runner.scenario.get_id()
	var combined: Array[Dictionary] = []
	if sid == Pursuit1v1Scenario.ID:
		for bp in Pursuit1v1Scenario.get_builtin_presets():
			combined.append({
				"name": "★ " + str(bp.get("name", "")),
				"meta": "builtin:" + str(bp.get("id", "")),
				"builtin": true,
			})
	for entry in LabPresetStore.list_for_scenario(sid):
		var pname: String = str(entry.get("name", ""))
		combined.append({"name": pname, "meta": pname, "builtin": false})
	_lab_overlay.set_saved_presets(combined, _active_preset_name)


func _ensure_environment_for_stage(stage_id: String) -> void:
	if _env_registry == null or _world_root == null:
		return
	var resolved_id: String = _env_registry.resolve_location_id(stage_id)
	if _environment != null and _active_stage_id == resolved_id:
		return
	if _environment != null:
		_environment.teardown_environment()
		if _environment.get_parent() == _world_root:
			_world_root.remove_child(_environment)
		_environment.queue_free()
	_environment = _env_registry.create_provider(resolved_id)
	_active_stage_id = resolved_id
	_world_root.add_child(_environment)
	_world_root.move_child(_environment, 1)
	if _quality_profile != null:
		_environment.apply_quality_profile(_quality_profile)


func _sync_world_renderers() -> void:
	var r := _lab_ctrl.runner
	var course := r.course
	var scene := r.scene
	if course == null:
		return
	var lighting_mode: String = scene.lighting_mode if scene != null else "day"
	var visuals_cfg: SceneTypes.VisualsConfigData = scene.visuals if scene != null else null
	var track_cfg: Dictionary = scene.track_config if scene != null else {}
	var stage_id: String = scene.stage_id if (scene != null and not scene.stage_id.is_empty()) else SceneCatalogLoader.DEFAULT_STAGE_ID
	_ensure_environment_for_stage(stage_id)
	if _environment != null:
		_environment.setup_environment(course, lighting_mode, visuals_cfg)
		_lab_ctrl.active_blueprint = _environment.get_blueprint()
		_lab_ctrl.rebuild_camera_network()
	if _track_renderer != null:
		_track_renderer.setup_course(course, visuals_cfg, track_cfg, r.physics_config, lighting_mode, null, false, null)
		_track_renderer.set_start_countdown_state(0, false)
	if _car_renderer != null:
		_car_renderer.setup_pack(r.racers, visuals_cfg, lighting_mode, course.car_width_meters)
	if _particle_pool != null:
		_particle_pool.clear()
	_rebuild_debug_gizmos()


func _apply_camera_pose(pose: CameraModes.CameraPose) -> void:
	if _camera == null or pose == null or not pose.is_valid():
		return
	var dir: Vector3 = pose.look_at - pose.position
	if dir.length_squared() <= 1e-6:
		return
	var fwd: Vector3 = dir.normalized()
	var up_vec: Vector3 = pose.up.normalized()
	if absf(fwd.dot(up_vec)) > 0.998:
		up_vec = Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	_camera.look_at_from_position(pose.position, pose.look_at, up_vec)
	_camera.fov = clampf(pose.fov, 28.0, 78.0)


func _compute_viewport_aspect() -> float:
	var vp := get_viewport()
	if vp == null:
		return 16.0 / 9.0
	var sz: Vector2 = vp.get_visible_rect().size
	if sz.y <= 1.0:
		return 16.0 / 9.0
	return clampf(sz.x / sz.y, 0.5, 4.0)


func _refresh_hud_now() -> void:
	if _lab_overlay != null and _lab_ctrl != null:
		_lab_overlay.update_telemetry(
			_lab_ctrl.runner.get_live_hud(),
			_lab_ctrl.runner.seed_val,
			_lab_ctrl.runner.is_paused,
			_lab_ctrl.get_camera_target_label()
		)


func _on_param_changed(key: String, value: Variant) -> void:
	var rebuilt: bool = _lab_ctrl.runner.set_param(key, value)
	if rebuilt:
		_lab_ctrl.on_world_rebuilt()
		_sync_world_renderers()
		_refresh_hud_now()


func _on_play_pause_toggled() -> void:
	_lab_ctrl.runner.is_paused = not _lab_ctrl.runner.is_paused
	_refresh_hud_now()


func _on_step_tick_requested(ticks: int) -> void:
	_lab_ctrl.runner.is_paused = true
	_lab_ctrl.runner.step_fixed_ticks(ticks)
	_refresh_hud_now()


func _on_time_scale_selected(scale: float) -> void:
	_lab_ctrl.runner.time_scale = clampf(scale, 0.1, 2.5)


func _on_reset_requested() -> void:
	_lab_ctrl.runner.rebuild_world()
	_lab_ctrl.on_world_rebuilt()
	_sync_world_renderers()
	_refresh_hud_now()


func _on_reroll_seed_requested() -> void:
	_lab_ctrl.runner.reroll_seed()
	_lab_ctrl.on_world_rebuilt()
	_sync_world_renderers()
	_refresh_hud_now()


func _on_camera_mode_selected(cam_mode: String) -> void:
	_lab_ctrl.set_camera_preset(cam_mode)


func _on_debug_toggled(enabled: bool) -> void:
	_lab_ctrl.toggle_debug_overlay(enabled)
	if _debug_mesh_inst != null:
		_debug_mesh_inst.visible = enabled
	_rebuild_debug_gizmos()


func _rebuild_debug_gizmos() -> void:
	if _debug_mesh == null or _debug_mesh_inst == null:
		return
	_debug_mesh.clear_surfaces()
	if not _lab_ctrl.debug_overlay_enabled or _lab_ctrl.runner == null or _lab_ctrl.runner.course == null:
		return
	_debug_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_draw_debug_overlays(_debug_mesh, _lab_ctrl.runner.course)
	_debug_mesh.surface_end()


func _draw_debug_overlays(mesh: ImmediateMesh, course: SimTypes.TrackCourseData) -> void:
	# TrackValidator violation markers (red vertical spikes).
	var report := TrackValidator.validate_course(course, _lab_ctrl.active_blueprint, "mixed")
	for idx in report.violation_indices:
		if idx < 0 or idx >= course.samples.size():
			continue
		var p: Vector3 = course.samples[idx].pos
		mesh.surface_set_color(Color(1.0, 0.2, 0.2, 1.0))
		mesh.surface_add_vertex(p + Vector3.UP * 0.2)
		mesh.surface_add_vertex(p + Vector3.UP * 4.5)
	# Danger-zone guard rails (cyan ticks).
	for i in range(0, course.samples.size(), 4):
		var smp: SimTypes.TrackSampleData = course.samples[i]
		if smp.left_guard_intensity > 0.25:
			var lp: Vector3 = smp.pos - smp.right * smp.half_width
			mesh.surface_set_color(Color(0.2, 0.95, 1.0, 1.0))
			mesh.surface_add_vertex(lp)
			mesh.surface_add_vertex(lp + smp.normal * (1.2 + smp.left_guard_intensity))
		if smp.right_guard_intensity > 0.25:
			var rp: Vector3 = smp.pos + smp.right * smp.half_width
			mesh.surface_set_color(Color(0.2, 0.95, 1.0, 1.0))
			mesh.surface_add_vertex(rp)
			mesh.surface_add_vertex(rp + smp.normal * (1.2 + smp.right_guard_intensity))
	# CourseCameraNetwork station frustums & aim lines (active station = green, others = yellow).
	var net := _lab_ctrl.course_camera_network
	if net != null:
		var active_st := _lab_ctrl._host_cam_modes._broadcast_director.active_station
		for st in net.stations:
			if st == null:
				continue
			var is_act: bool = (active_st != null and st.id == active_st.id)
			var col := Color(0.2, 1.0, 0.35, 1.0) if is_act else Color(1.0, 0.85, 0.2, 1.0)
			var fwd := Vec3Math.safe_normalize(st.focus_anchor_pos - st.pos, Vector3.FORWARD)
			var right := Vec3Math.safe_normalize(fwd.cross(Vector3.UP), Vector3.RIGHT)
			var up := Vec3Math.safe_normalize(right.cross(fwd), Vector3.UP)
			var c_tip := st.pos + fwd * 2.2
			var hw := 0.85
			var hh := 0.55
			var corners: Array[Vector3] = [
				c_tip + right * hw + up * hh,
				c_tip - right * hw + up * hh,
				c_tip - right * hw - up * hh,
				c_tip + right * hw - up * hh,
			]
			mesh.surface_set_color(col)
			for ci in range(4):
				mesh.surface_add_vertex(st.pos)
				mesh.surface_add_vertex(corners[ci])
				mesh.surface_add_vertex(corners[ci])
				mesh.surface_add_vertex(corners[(ci + 1) % 4])
			mesh.surface_add_vertex(st.pos)
			mesh.surface_add_vertex(st.focus_anchor_pos)


func _on_scenario_selected(scenario_id: String) -> void:
	call_deferred(&"_start_scenario", scenario_id, {}, _lab_ctrl.runner.seed_val)


func _on_copy_seed_requested() -> void:
	var seed_str := str(_lab_ctrl.runner.seed_val)
	DisplayServer.clipboard_set(seed_str)
	print("LAB_SEED: %s" % seed_str)
	_lab_overlay.flash_copy_seed_confirmed()


func _on_copy_repro_requested() -> void:
	var cmd := _lab_ctrl.runner.build_repro_cli()
	DisplayServer.clipboard_set(cmd)
	print("LAB_REPRO: %s" % cmd)
	_lab_overlay.flash_copy_confirmed()


func _on_copy_web_url_requested() -> void:
	var query := _lab_ctrl.runner.build_repro_web_query()
	var prefix := "/"
	if OS.has_feature("web"):
		var base_v: Variant = JavaScriptBridge.eval("window.location.origin + window.location.pathname", true)
		var base_s := str(base_v).strip_edges() if base_v != null else ""
		if not base_s.is_empty():
			prefix = base_s
	var url := prefix + query
	DisplayServer.clipboard_set(url)
	print("LAB_WEB_URL: %s" % url)
	_lab_overlay.flash_copy_web_confirmed()


func _on_record_toggled() -> void:
	if _recorder == null:
		return
	var sid: String = _lab_ctrl.runner.scenario.get_id() if _lab_ctrl.runner.scenario != null else "lab"
	var label := "lab-%s-s%d" % [sid, _lab_ctrl.runner.seed_val]
	_recorder.toggle_recording(label)


func _on_recorder_status_changed(status: String, elapsed_sec: float) -> void:
	if _lab_overlay != null and _recorder != null:
		_lab_overlay.set_recording_state(status, elapsed_sec, _recorder.is_supported())


func _on_recording_ready_to_save(temp_path: String, suggested_filename: String, default_dir: String, _fmt: String) -> void:
	if _recorder == null:
		return
	var target_path := default_dir.path_join(suggested_filename)
	if _recorder.commit_staged_recording(temp_path, target_path):
		print("LAB_VIDEO_SAVED: %s" % target_path)
	else:
		_lab_overlay.flash_rec_message("Save err")


func _on_recording_saved(display_name: String, full_path: String) -> void:
	print("LAB_VIDEO_SAVED: %s (%s)" % [display_name, full_path])
	if _lab_overlay != null:
		_lab_overlay.flash_rec_message("Saved!")


func _on_recording_failed(error_message: String) -> void:
	push_warning("LabMain recording failed: %s" % error_message)
	if _lab_overlay != null:
		_lab_overlay.flash_rec_message("Rec err")


func _on_copy_json_requested() -> void:
	var r := _lab_ctrl.runner
	if r == null or r.scenario == null:
		return
	var json_text := JSON.stringify(r.build_settings_payload(), "\t")
	DisplayServer.clipboard_set(json_text)
	print("LAB_SETTINGS_JSON: %s" % json_text)
	_lab_overlay.flash_copy_json_confirmed()


func _on_save_file_requested() -> void:
	var r := _lab_ctrl.runner
	if r == null or r.scenario == null:
		return
	_pending_preset_json = JSON.stringify(r.build_settings_payload(), "\t")
	var default_name := "%s-settings" % r.scenario.get_id()
	if OS.has_feature("web") and _web_name_dialog != null and _web_name_edit != null and _web_name_dialog.is_inside_tree():
		_web_name_edit.text = default_name
		_web_name_dialog.popup_centered()
		if _web_name_edit.is_inside_tree():
			_web_name_edit.grab_focus()
			_web_name_edit.select_all()
		return
	if _save_file_dialog != null:
		var preset_dir := "user://lab-presets"
		DirAccess.make_dir_recursive_absolute(preset_dir)
		_save_file_dialog.current_dir = ProjectSettings.globalize_path(preset_dir)
		_save_file_dialog.current_file = default_name + ".json"
		_save_file_dialog.popup_centered_ratio(0.55)


func _on_web_file_name_confirmed() -> void:
	if _web_name_edit == null or _pending_preset_json.is_empty():
		return
	var raw_name := _web_name_edit.text.strip_edges()
	if raw_name.is_empty():
		raw_name = "lab-settings"
	var safe_name := raw_name.replace("/", "-").replace("\\", "-").replace(" ", "-")
	if not safe_name.to_lower().ends_with(".json"):
		safe_name += ".json"
	_download_json_web(safe_name, _pending_preset_json)
	print("LAB_FILE_DOWNLOADED: %s (%d bytes)" % [safe_name, _pending_preset_json.length()])
	_pending_preset_json = ""
	_lab_overlay.flash_save_file_status("Saved!")


func _on_desktop_file_selected(file_path: String) -> void:
	if _pending_preset_json.is_empty():
		return
	var target := file_path if file_path.to_lower().ends_with(".json") else (file_path + ".json")
	var fa := FileAccess.open(target, FileAccess.WRITE)
	if fa == null:
		push_warning("LabMain: could not save file %s" % target)
		_lab_overlay.flash_save_file_status("Save err")
		return
	fa.store_string(_pending_preset_json)
	fa.close()
	print("LAB_FILE_SAVED: %s" % target)
	_pending_preset_json = ""
	_lab_overlay.flash_save_file_status("Saved!")


func _on_save_preset_requested() -> void:
	var r := _lab_ctrl.runner
	if r == null or r.scenario == null or _preset_name_dialog == null or _preset_name_edit == null:
		return
	if not _preset_name_dialog.is_inside_tree():
		return
	var default_name := (
		_active_preset_name
		if (not _active_preset_name.is_empty() and not _active_preset_name.begins_with("builtin:"))
		else ("%s tuned" % r.scenario.get_title())
	)
	_preset_name_edit.text = default_name
	_preset_name_dialog.popup_centered()
	if _preset_name_edit.is_inside_tree():
		_preset_name_edit.grab_focus()
		_preset_name_edit.select_all()


func _on_named_preset_confirmed() -> void:
	var r := _lab_ctrl.runner
	if r == null or r.scenario == null or _preset_name_edit == null:
		return
	var pname := _preset_name_edit.text.strip_edges()
	if pname.is_empty():
		return
	if LabPresetStore.upsert(pname, r.scenario.get_id(), r.seed_val, r.params):
		_active_preset_name = pname
		_refresh_saved_presets_ui()
		_lab_overlay.flash_save_preset_status("Saved!")
		print("LAB_PRESET_SAVED: name=%s scenario=%s" % [pname, r.scenario.get_id()])
	else:
		_lab_overlay.flash_save_preset_status("Save err")


func _on_load_saved_preset_requested(preset_key: String) -> void:
	var r := _lab_ctrl.runner
	if r == null or r.scenario == null:
		return
	var sid := r.scenario.get_id()
	if preset_key.begins_with("builtin:"):
		if sid != Pursuit1v1Scenario.ID:
			return
		var target_id: String = preset_key.substr(8)
		for bp in Pursuit1v1Scenario.get_builtin_presets():
			if str(bp.get("id", "")) == target_id:
				_active_preset_name = preset_key
				var bp_seed := int(bp.get("seed", r.seed_val))
				var raw_bp: Variant = bp.get("params", {})
				var bp_params: Dictionary = (raw_bp as Dictionary).duplicate(true) if raw_bp is Dictionary else {}
				var cam_hint: String = str(bp.get("camera", ""))
				if not cam_hint.is_empty():
					_lab_ctrl.set_camera_preset(cam_hint)
					if _lab_overlay != null:
						_lab_overlay.set_active_camera(cam_hint)
				call_deferred(&"_start_scenario", sid, bp_params, bp_seed)
				print("LAB_PRESET_LOADED: builtin=%s scenario=%s seed=%d" % [target_id, sid, bp_seed])
				return
		return
	for entry in LabPresetStore.list_for_scenario(sid):
		if str(entry.get("name", "")).to_lower() == preset_key.to_lower():
			_active_preset_name = str(entry.get("name", preset_key))
			var next_seed := int(entry.get("seed", r.seed_val))
			var raw_params: Variant = entry.get("params", {})
			var next_params: Dictionary = (raw_params as Dictionary).duplicate(true) if raw_params is Dictionary else {}
			call_deferred(&"_start_scenario", sid, next_params, next_seed)
			print("LAB_PRESET_LOADED: name=%s scenario=%s seed=%d" % [_active_preset_name, sid, next_seed])
			return


func _on_delete_saved_preset_requested(preset_name: String) -> void:
	var r := _lab_ctrl.runner
	if r == null or r.scenario == null or preset_name.begins_with("builtin:"):
		return
	if LabPresetStore.delete_preset(preset_name, r.scenario.get_id()):
		if _active_preset_name.to_lower() == preset_name.to_lower():
			_active_preset_name = ""
		_refresh_saved_presets_ui()


func _on_import_preset_requested() -> void:
	if OS.has_feature("web"):
		_awaiting_web_import = true
		var js := (
			"(function(){window.__playhouseLabImport=null;"
			+ "var inp=document.createElement('input');inp.type='file';inp.accept='.json,application/json';"
			+ "inp.onchange=function(e){var f=e.target.files&&e.target.files[0];"
			+ "if(!f){window.__playhouseLabImport={done:true,ok:false,text:''};return;}"
			+ "var r=new FileReader();"
			+ "r.onload=function(){window.__playhouseLabImport={done:true,ok:true,text:String(r.result||'')};};"
			+ "r.onerror=function(){window.__playhouseLabImport={done:true,ok:false,text:''};};"
			+ "r.readAsText(f);};"
			+ "inp.oncancel=function(){window.__playhouseLabImport={done:true,ok:false,text:''};};"
			+ "inp.click();})();"
		)
		JavaScriptBridge.eval(js)
		return
	if _open_file_dialog != null:
		var preset_dir := "user://lab-presets"
		DirAccess.make_dir_recursive_absolute(preset_dir)
		_open_file_dialog.current_dir = ProjectSettings.globalize_path(preset_dir)
		_open_file_dialog.popup_centered_ratio(0.55)


func _poll_web_import() -> void:
	var raw_res: Variant = JavaScriptBridge.eval(
		"window.__playhouseLabImport && window.__playhouseLabImport.done ? JSON.stringify(window.__playhouseLabImport) : ''",
		true
	)
	var res_str := str(raw_res) if raw_res != null else ""
	if res_str.is_empty():
		return
	JavaScriptBridge.eval("window.__playhouseLabImport=null;")
	_awaiting_web_import = false
	var parsed: Variant = JSON.parse_string(res_str)
	if not (parsed is Dictionary):
		return
	var d := parsed as Dictionary
	if not bool(d.get("ok", false)):
		return
	_apply_imported_json(str(d.get("text", "")))


func _on_desktop_import_file_selected(file_path: String) -> void:
	var fa := FileAccess.open(file_path, FileAccess.READ)
	if fa == null:
		push_warning("LabMain: could not open preset %s" % file_path)
		_lab_overlay.flash_import_preset_status("Read err")
		return
	var text := fa.get_as_text()
	fa.close()
	_apply_imported_json(text)


func _apply_imported_json(json_text: String) -> void:
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Dictionary):
		push_warning("LabMain: invalid JSON preset/log")
		_lab_overlay.flash_import_preset_status("Bad JSON")
		return
	var data := parsed as Dictionary
	var current_sid: String = _lab_ctrl.runner.scenario.get_id() if _lab_ctrl.runner.scenario != null else LabRegistry.DEFAULT_SCENARIO_ID
	var sid: String = str(data.get("scenario", current_sid)).strip_edges().to_lower()
	if not LabRegistry.has_scenario(sid):
		sid = current_sid
	var next_seed: int = int(data.get("seed", _lab_ctrl.runner.seed_val))
	var raw_params: Variant = data.get("params", data.get("overrides", {}))
	var next_params: Dictionary = (raw_params as Dictionary).duplicate(true) if raw_params is Dictionary else {}
	_start_scenario(sid, next_params, next_seed)
	print("LAB_PRESET_LOADED: scenario=%s seed=%d keys=%d" % [sid, next_seed, next_params.size()])
	_lab_overlay.flash_import_preset_status("Loaded!")


func _download_json_web(filename: String, json_text: String) -> void:
	var esc_json := JSON.stringify(json_text)
	var esc_name := JSON.stringify(filename)
	var js := (
		"(function(){var b=new Blob([%s],{type:'application/json'});"
		+ "var u=URL.createObjectURL(b);var a=document.createElement('a');"
		+ "a.href=u;a.download=%s;document.body.appendChild(a);a.click();"
		+ "setTimeout(function(){document.body.removeChild(a);URL.revokeObjectURL(u);},1500);})();"
	) % [esc_json, esc_name]
	JavaScriptBridge.eval(js)


func _on_save_log_requested() -> void:
	var r := _lab_ctrl.runner
	if r == null or r.scenario == null:
		return
	var payload := r.build_log_payload()
	var json_text := JSON.stringify(payload, "\t")
	var filename := LabLogBuffer.build_filename(r.scenario.get_id(), r.seed_val)
	var cmd := r.build_repro_cli()
	DisplayServer.clipboard_set(cmd)
	print("LAB_REPRO: %s" % cmd)

	if OS.has_feature("web"):
		_download_json_web(filename, json_text)
		print("LAB_LOG_DOWNLOADED: %s (%d bytes)" % [filename, json_text.length()])
		_lab_overlay.flash_log_saved("Saved!")
		return

	var dir_path := "user://lab-logs"
	DirAccess.make_dir_recursive_absolute(dir_path)
	var full_path := dir_path.path_join(filename)
	var fa := FileAccess.open(full_path, FileAccess.WRITE)
	if fa == null:
		push_warning("LabMain: could not write log %s" % full_path)
		_lab_overlay.flash_log_saved("Log err")
		return
	fa.store_string(json_text)
	fa.close()
	print("LAB_LOG_SAVED: %s" % ProjectSettings.globalize_path(full_path))
	_lab_overlay.flash_log_saved("Saved!")


func _on_exit_requested() -> void:
	_lab_ctrl.stop()
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.location.href = './'")
		return
	if is_inside_tree():
		get_tree().change_scene_to_file.call_deferred("res://src/main.tscn")
