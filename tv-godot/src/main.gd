extends Node3D
## Playhouse TV Godot 4.4 main scene controller.
## Wires ShowDirector, EnvironmentRegistry/OverSeaEnvironment, TrackChunkRenderer,
## CarMeshBuilder, ParticlePool, SoundEngine, RemoteReceiver, TvPerfScaler,
## and the 4K-crisp 10-foot TV Presentation UI + Android TV D-pad/Back handling.

const DOUBLE_BACK_EXIT_SEC: float = 2.0
const DIAGNOSTICS_INTERVAL_SEC: float = 0.5
const MAX_TOUCH_FINGERS: int = 8
const TOUCH_HUD_TAP_MAX_MS: int = 240
const TOUCH_HUD_TOP_BAND_RATIO: float = 0.16
const TOUCH_HUD_TAP_MAX_DRAG_PX: float = 18.0

var _world_root: Node3D = null
var _camera: Camera3D = null
var _env_registry: EnvironmentRegistry = null
var _environment: EnvironmentProvider = null
var _track_renderer: TrackChunkRenderer = null
var _car_renderer: CarMeshBuilder = null
var _particle_pool: ParticlePool = null
var _sound_engine: SoundEngine = null
var _perf_scaler: TvPerfScaler = null

var _ui_layer: CanvasLayer = null
var _hud: PresentationHud = null
var _perf_profiler: PerfProfilerOverlay = null
var _preset_picker: PresetPickerOverlay = null
var _qr_overlay: QrOverlay = null

var _http_transport: FirebaseRestClient.GodotHttpTransport = null
var _firebase_client: FirebaseRestClient = null
var _remote_receiver: RemoteReceiver = null
var _update_checker: UpdateChecker = null
var _build_features: BuildFeatures = null
var _device_prefs: DevicePrefs = null
var _director: ShowDirector = null
var _web_bridge: WebBridge = WebBridge.new()

var _visual_elapsed: float = 0.0
var _spray_emit_timer: float = 0.0
var _boost_emit_timer: float = 0.0
var _spark_cooldown: float = 0.0
var _last_back_press_sec: float = -100.0
var _phone_connected: bool = false
var _dominant_siren_kind: String = "none"
var _has_emergency_cars: bool = false
var _embedded_mode: bool = false
var _restoring_device_prefs: bool = false
var _bridge_ready_emitted: bool = false
var _state_emit_epoch: int = 0
var _diagnostics_timer: float = 0.0
var _active_location_id: String = EnvironmentRegistry.DEFAULT_LOCATION_ID
var _active_quality_profile: RenderQualityProfile = null
var _shader_warmup_root: Node3D = null
var _shader_warmup_frames: int = 0

## Pre-allocated web bridge payloads (zero per-frame heap allocations in _process).
var _ready_payload: Dictionary = {
	"version": WebBridge.CONTRACT_VERSION,
	"embedded": false,
	"renderer": "mobile",
	"activePresetId": "",
	"activePresetName": "",
}
var _state_payload: Dictionary = {
	"activePresetId": "",
	"activePresetName": "",
	"paused": false,
	"cameraMode": "tv",
	"lightingMode": "day",
	"sirenMode": "smart",
	"emergencyLightsEnabled": true,
	"simSpeed": 0.78,
	"muted": false,
	"soundPack": "plastic-toy",
	"qualityMode": "auto",
	"driveMode": DomainTypes.DEFAULT_DRIVE_MODE,
	"embedded": false,
}
var _diagnostics_payload: Dictionary = {
	"fps": 0.0,
	"drawCalls": 0,
	"triangles": 0,
	"canvasWidth": 0,
	"canvasHeight": 0,
}

## Pre-allocated action-to-handler dispatch map.
var _hotkey_handlers: Dictionary[String, Callable] = {}
## Pre-allocated native phone touch steering slots (zero per-frame heap allocations).
var _touch_finger_ids: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1, -1, -1, -1, -1])
var _touch_finger_dirs: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])
var _touch_tap_index: int = -1
var _touch_tap_down_ms: int = 0
var _touch_tap_down_pos: Vector2 = Vector2.ZERO
var _touch_tap_moved: bool = false


func _ready() -> void:
	PhysicsServer3D.set_active(false)
	PhysicsServer2D.set_active(false)
	_setup_world_nodes()
	_setup_audio_and_scaler()
	_setup_ui_nodes()
	_setup_web_bridge()
	_setup_remote_and_director()
	_setup_hotkey_handlers()

	if _perf_scaler != null:
		_apply_quality_profile(_perf_scaler.get_quality_profile())

	if "--smoke-exit" not in OS.get_cmdline_user_args():
		_start_shader_warmup()

	if OS.has_feature("web") and _is_hosted_by_web_studio():
		set_embedded_mode(true)

	_web_bridge.install()
	_bridge_ready_emitted = true
	_emit_web_ready()
	_emit_web_state_changed()

	if "--smoke-exit" in OS.get_cmdline_user_args():
		get_tree().quit(0)


func _process(delta: float) -> void:
	if _director == null:
		return

	_step_shader_warmup()

	if not _embedded_mode:
		_update_native_drive_input()

	var profiling: bool = _perf_profiler != null and _perf_profiler.is_profiler_enabled()
	# Clamp visual/sim step to 50ms so OS/GC pauses never cause multi-frame jumps or physics spirals.
	var frame_dt: float = minf(maxf(0.0, delta), 0.05)
	var aspect: float = _compute_viewport_aspect()

	var t0_us: int = Time.get_ticks_usec() if profiling else 0
	var pose: CameraModes.CameraPose = _director.step(frame_dt, aspect)
	_apply_camera_pose(pose)
	var t1_us: int = Time.get_ticks_usec() if profiling else 0

	var paused: bool = _director.is_paused
	var visual_dt: float = 0.0 if paused else frame_dt
	_visual_elapsed += visual_dt

	_update_visual_world(visual_dt, pose)
	var t2_us: int = Time.get_ticks_usec() if profiling else 0

	if not paused:
		_process_simulation_events(visual_dt)
	_update_audio_continuous(visual_dt)
	if profiling:
		var t3_us: int = Time.get_ticks_usec()
		_perf_profiler.record_frame_sample(
			delta * 1000.0,
			float(t1_us - t0_us) * 0.001,
			float(t2_us - t1_us) * 0.001,
			float(t3_us - t2_us) * 0.001,
			_director.get_last_sub_steps_run(),
			delta
		)
	_step_web_diagnostics(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _embedded_mode:
			return
		_handle_back_action()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_clear_all_native_drive_inputs()


func _mark_input_handled() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event == null or not event.is_pressed() or event.is_echo():
		return

	if _sound_engine != null:
		_sound_engine.unlock()

	if _embedded_mode:
		return

	if event.is_action("ui_cancel"):
		_clear_all_native_drive_inputs()
		_handle_back_action()
		_mark_input_handled()
		return

	for action_name in _hotkey_handlers.keys():
		if event.is_action(action_name):
			var handler: Callable = _hotkey_handlers[action_name]
			if handler.is_valid():
				handler.call()
			_mark_input_handled()
			return

	if _is_overlay_open():
		return

	if _is_dpad_wake_action(event):
		if _hud != null and not _hud.is_controls_visible():
			if (
				_director != null
				and not _director.is_paused
				and _director.is_manual_driving()
				and (event.is_action("ui_left") or event.is_action("ui_right"))
			):
				_mark_input_handled()
				return
			_clear_all_native_drive_inputs()
			_hud.show_controls(PresentationHud.BTN_PAUSE_PLAY)
			_mark_input_handled()
		elif _hud != null and _hud.is_controls_visible():
			if event.is_action("ui_up") or event.is_action("ui_down"):
				_hud.show_controls(_hud.get_focused_button_index())
				_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event == null or _embedded_mode or _is_overlay_open():
		return

	if event is InputEventScreenTouch:
		_handle_screen_touch_input(event as InputEventScreenTouch)
		return

	if event is InputEventScreenDrag:
		_handle_screen_drag_input(event as InputEventScreenDrag)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if not PresentationHud.is_primary_pointer_press(mb):
			return
		if _sound_engine != null:
			_sound_engine.unlock()
		if _hud != null:
			_clear_all_native_drive_inputs()
			_hud.toggle_controls()
			_mark_input_handled()


func get_show_director() -> ShowDirector:
	return _director


func get_track_renderer() -> TrackChunkRenderer:
	return _track_renderer


func get_car_renderer() -> CarMeshBuilder:
	return _car_renderer


func get_environment_provider() -> EnvironmentProvider:
	return _environment


func get_presentation_hud() -> PresentationHud:
	return _hud


func get_preset_picker_overlay() -> PresetPickerOverlay:
	return _preset_picker


func get_qr_overlay() -> QrOverlay:
	return _qr_overlay


func get_perf_scaler() -> TvPerfScaler:
	return _perf_scaler


func get_perf_profiler() -> PerfProfilerOverlay:
	return _perf_profiler


func get_web_bridge() -> WebBridge:
	return _web_bridge


func get_update_checker() -> UpdateChecker:
	return _update_checker


func get_build_features() -> BuildFeatures:
	return _build_features


func get_device_prefs() -> DevicePrefs:
	return _device_prefs


func set_device_prefs(prefs: DevicePrefs, apply_saved: bool = true) -> void:
	_device_prefs = prefs if prefs != null else DevicePrefs.for_runtime()
	if apply_saved:
		_restore_device_preferences()


func apply_build_features(features: BuildFeatures) -> void:
	_build_features = features if features != null else BuildFeatures.from_runtime()
	var perf_allowed: bool = _is_perf_profiler_allowed()
	if _hud != null:
		_hud.set_perf_available(perf_allowed)
	if not perf_allowed and _perf_profiler != null and _perf_profiler.is_profiler_enabled():
		_perf_profiler.disable_profiler(true)


func _is_perf_profiler_allowed() -> bool:
	return _build_features != null and _build_features.is_enabled(BuildFeatures.PERF_PROFILER)


func is_embedded_mode() -> bool:
	return _embedded_mode


func _is_hosted_by_web_studio() -> bool:
	if not OS.has_feature("web"):
		return false
	return bool(JavaScriptBridge.eval("typeof window.onPlayhouseGodotEvent === 'function'", true))


func set_embedded_mode(embedded: bool) -> void:
	var prev: bool = _embedded_mode
	_embedded_mode = embedded
	if _director != null:
		_director.auto_loop_rounds = not embedded
		_director.use_drive_camera = not embedded
	if embedded:
		if _perf_profiler != null and _perf_profiler.is_profiler_enabled():
			_perf_profiler.disable_profiler(true)
		if _perf_scaler != null and _perf_scaler.get_fps_cap() != TvPerfScaler.FPS_CAP_OFF:
			_perf_scaler.set_fps_cap(TvPerfScaler.FPS_CAP_OFF)
		if _preset_picker != null and _preset_picker.is_open():
			_preset_picker.close()
		if _qr_overlay != null and _qr_overlay.is_open():
			_qr_overlay.close()
		if _hud != null:
			_hud.hide_controls()
			_hud.visible = false
		if _ui_layer != null:
			_ui_layer.visible = false
	else:
		if _ui_layer != null:
			_ui_layer.visible = true
		if _hud != null:
			_hud.visible = not _is_overlay_open()

	if _bridge_ready_emitted and prev != _embedded_mode:
		_emit_web_state_changed()


func step_simulation_for_preview(dt: float = 1.0 / 60.0) -> void:
	if _director == null:
		return
	var aspect: float = _compute_viewport_aspect()
	var pose: CameraModes.CameraPose = _director.step(dt, aspect)
	_apply_camera_pose(pose)
	var visual_dt: float = 0.0 if _director.is_paused else maxf(0.0, dt)
	_visual_elapsed += visual_dt
	_update_visual_world(visual_dt, pose)
	if not _director.is_paused:
		_process_simulation_events(visual_dt)


func set_lighting_for_preview(mode: String) -> void:
	if _director != null:
		_director.set_lighting_mode(mode)


func load_preset_by_id(preset_id: String) -> bool:
	if _director == null or _director.builtin_catalog == null:
		return false
	for p in _director.builtin_catalog.builtin_presets:
		if p != null and p.id == preset_id:
			_director.load_preset(p)
			return true
	return false


func open_preset_picker() -> void:
	if _embedded_mode:
		return
	if _preset_picker == null or _director == null:
		return
	_clear_all_native_drive_inputs()
	if _perf_profiler != null and _perf_profiler.is_controls_open():
		_perf_profiler.set_controls_open(false)
	if _qr_overlay != null and _qr_overlay.is_open():
		_qr_overlay.close()
	if _hud != null:
		_hud.hide_controls()
		_hud.visible = false
	var catalog := _director.builtin_catalog if _director.builtin_catalog != null else PresetLoader.load_catalog()
	var active_id: String = _director.active_preset.id if _director.active_preset != null else ""
	_preset_picker.open(catalog.builtin_presets, active_id)


func open_qr_overlay(phone_connected: Variant = null) -> void:
	if _embedded_mode:
		return
	if _qr_overlay == null:
		return
	_clear_all_native_drive_inputs()
	if _perf_profiler != null and _perf_profiler.is_controls_open():
		_perf_profiler.set_controls_open(false)
	if _preset_picker != null and _preset_picker.is_open():
		_preset_picker.close()
	if _hud != null:
		_hud.hide_controls()
		_hud.visible = false
	if phone_connected is bool:
		_phone_connected = bool(phone_connected)
	var code: String = _remote_receiver.room_code if _remote_receiver != null else "K7M9P2"
	var url: String = _remote_receiver.get_qr_url() if _remote_receiver != null else ""
	var status: String = _remote_receiver.status if _remote_receiver != null else RemoteReceiver.STATUS_UNCONFIGURED
	_qr_overlay.open(code, url, status, _phone_connected)
	if _can_check_for_updates():
		_update_checker.check_for_updates()


func _can_check_for_updates() -> bool:
	if _update_checker == null or OS.has_feature("web"):
		return false
	if "--smoke-exit" in OS.get_cmdline_user_args():
		return false
	if _update_checker.transport == _http_transport:
		return is_inside_tree()
	return _update_checker.transport != null and _update_checker.transport.is_available()


func close_overlays() -> void:
	if _preset_picker != null and _preset_picker.is_open():
		_preset_picker.close()
	if _qr_overlay != null and _qr_overlay.is_open():
		_qr_overlay.close()
	if _hud != null and not _embedded_mode and not _is_overlay_open():
		_hud.visible = true


func _setup_world_nodes() -> void:
	_world_root = Node3D.new()
	_world_root.name = "WorldRoot"
	add_child(_world_root)

	_camera = Camera3D.new()
	_camera.name = "ShowCamera"
	_camera.near = 0.25
	_camera.far = 1400.0
	_camera.fov = 46.0
	_camera.current = true
	_world_root.add_child(_camera)

	_env_registry = EnvironmentRegistry.new()
	_environment = _env_registry.create_provider(EnvironmentRegistry.DEFAULT_LOCATION_ID)
	_world_root.add_child(_environment)

	_track_renderer = TrackChunkRenderer.new()
	_world_root.add_child(_track_renderer)

	_car_renderer = CarMeshBuilder.new()
	_world_root.add_child(_car_renderer)

	_particle_pool = ParticlePool.new()
	_particle_pool.name = "ParticlePool"
	_world_root.add_child(_particle_pool)


func _start_shader_warmup() -> void:
	if _camera == null or _shader_warmup_root != null:
		return
	var root := Node3D.new()
	root.name = "ShaderWarmupStage"
	root.position = Vector3(0.0, 0.0, -3.0)
	_camera.add_child(root)

	var tiny_quad := QuadMesh.new()
	tiny_quad.size = Vector2(0.002, 0.002)

	var paint_mat := ShaderMaterial.new()
	paint_mat.shader = CarMeshBuilder.CAR_PAINT_SHADER
	_add_warmup_multimesh(root, tiny_quad, paint_mat, true, true)

	var wheel_mat := ShaderMaterial.new()
	wheel_mat.shader = CarMeshBuilder.CAR_WHEEL_SHADER
	_add_warmup_multimesh(root, tiny_quad, wheel_mat, true, false)

	var pad_mat := ShaderMaterial.new()
	pad_mat.shader = TrackMaterials.BOOSTER_PAD_SHADER
	_add_warmup_multimesh(root, tiny_quad, pad_mat, false, false)

	var roller_mat := ShaderMaterial.new()
	roller_mat.shader = TrackMaterials.BOOSTER_ROLLER_SHADER
	_add_warmup_multimesh(root, tiny_quad, roller_mat, false, true)

	var ocean_fast_mat := ShaderMaterial.new()
	ocean_fast_mat.shader = OverSeaEnvironment.OCEAN_FAST_SHADER
	ocean_fast_mat.set_shader_parameter("ripple_tex", OverSeaEnvironment.get_shared_ripple_texture())
	ocean_fast_mat.set_shader_parameter("ripple_enabled", 1.0)
	_add_warmup_mesh(root, tiny_quad, ocean_fast_mat)

	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SkyDome.SKY_DOME_SHADER
	_add_warmup_mesh(root, tiny_quad, sky_mat)

	# Extended Stage 4.4: warm up core StandardMaterial3D Vulkan PSO permutations
	# (opaque textured+vertex-color deck, opaque vertex-color props/hardware,
	# clear alpha track/trough, transparent foam/contact-shadow, additive flame,
	# and unshaded vertex-color particles) so preset switches never compile mid-race.
	var tiny_img := Image.create(2, 2, false, Image.FORMAT_RGB8)
	tiny_img.fill(Color.WHITE)
	var tiny_tex := ImageTexture.create_from_image(tiny_img)

	var opaque_deck_mat := StandardMaterial3D.new()
	opaque_deck_mat.albedo_texture = tiny_tex
	opaque_deck_mat.vertex_color_use_as_albedo = true
	opaque_deck_mat.emission_enabled = true
	opaque_deck_mat.emission = Color.WHITE
	opaque_deck_mat.emission_energy_multiplier = 0.1
	_add_warmup_mesh(root, tiny_quad, opaque_deck_mat)

	var opaque_vcol_mm_mat := StandardMaterial3D.new()
	opaque_vcol_mm_mat.vertex_color_use_as_albedo = true
	opaque_vcol_mm_mat.emission_enabled = true
	opaque_vcol_mm_mat.emission = Color.WHITE
	opaque_vcol_mm_mat.emission_energy_multiplier = 0.1
	_add_warmup_multimesh(root, tiny_quad, opaque_vcol_mm_mat, true, false)

	var clear_deck_mat := StandardMaterial3D.new()
	clear_deck_mat.albedo_texture = tiny_tex
	clear_deck_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.45)
	clear_deck_mat.vertex_color_use_as_albedo = true
	clear_deck_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear_deck_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	clear_deck_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	clear_deck_mat.emission_enabled = true
	clear_deck_mat.emission = Color.WHITE
	_add_warmup_mesh(root, tiny_quad, clear_deck_mat)

	var alpha_mm_mat := StandardMaterial3D.new()
	alpha_mm_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.4)
	alpha_mm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	alpha_mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_warmup_multimesh(root, tiny_quad, alpha_mm_mat, false, false)

	var additive_mm_mat := StandardMaterial3D.new()
	additive_mm_mat.albedo_color = Color(1.0, 0.7, 0.2, 0.85)
	additive_mm_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	additive_mm_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	additive_mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_warmup_multimesh(root, tiny_quad, additive_mm_mat, false, false)

	var particle_mm_mat := StandardMaterial3D.new()
	particle_mm_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_mm_mat.vertex_color_use_as_albedo = true
	_add_warmup_multimesh(root, tiny_quad, particle_mm_mat, true, false)

	_shader_warmup_root = root
	_shader_warmup_frames = 2


func _add_warmup_mesh(parent: Node3D, mesh_res: Mesh, mat: Material) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh_res
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


func _add_warmup_multimesh(
	parent: Node3D,
	mesh_res: Mesh,
	mat: Material,
	use_colors: bool,
	use_custom_data: bool
) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom_data
	mm.mesh = mesh_res
	mm.instance_count = 1
	mm.set_instance_transform(0, Transform3D.IDENTITY)
	if use_colors:
		mm.set_instance_color(0, Color.WHITE)
	if use_custom_data:
		mm.set_instance_custom_data(0, Color(1.0, 0.0, 0.0, 0.0))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(inst)


func _step_shader_warmup() -> void:
	if _shader_warmup_root == null:
		return
	_shader_warmup_frames -= 1
	if _shader_warmup_frames <= 0:
		if is_instance_valid(_shader_warmup_root):
			if _shader_warmup_root.get_parent() != null:
				_shader_warmup_root.get_parent().remove_child(_shader_warmup_root)
			_shader_warmup_root.queue_free()
		_shader_warmup_root = null


func _setup_audio_and_scaler() -> void:
	_sound_engine = SoundEngine.new()
	_sound_engine.name = "SoundEngine"
	add_child(_sound_engine)

	_perf_scaler = TvPerfScaler.new()
	_perf_scaler.name = "TvPerfScaler"
	var is_mobile: bool = OS.has_feature("android") or OS.has_feature("mobile")
	_perf_scaler.set_mobile_tv_mode(is_mobile)
	if is_mobile:
		_perf_scaler.set_low_end_tv_mode(RenderQualityProfile.is_low_end_tv_hardware())
	_perf_scaler.quality_profile_changed.connect(_on_quality_profile_changed)
	add_child(_perf_scaler)


func _on_quality_profile_changed(profile: RenderQualityProfile) -> void:
	_apply_quality_profile(profile)


func _apply_quality_profile(profile: RenderQualityProfile) -> void:
	if profile == null:
		return
	_active_quality_profile = profile
	if _environment != null:
		_environment.apply_quality_profile(profile)
	if _track_renderer != null:
		_track_renderer.apply_quality_profile(profile)
	if _car_renderer != null:
		_car_renderer.apply_quality_profile(profile)
	if _particle_pool != null:
		_particle_pool.apply_quality_profile(profile)
	if _sound_engine != null:
		_sound_engine.apply_quality_profile(profile)
	if _director != null:
		_director.set_max_physics_substeps(profile.max_physics_substeps)
		_director.set_physics_hz(profile.physics_hz)
		_director.set_pose_interpolation_enabled(not profile.disable_pose_interp)
		_director.set_max_active_cars(profile.max_active_cars)
	_sync_perf_profiler_state()


func _ensure_environment_for_location(location_id: String) -> void:
	if _env_registry == null or _world_root == null:
		return
	var resolved_id: String = _env_registry.resolve_location_id(location_id)
	if _environment != null and _active_location_id == resolved_id:
		return
	if _environment != null:
		_environment.teardown_environment()
		if _environment.get_parent() == _world_root:
			_world_root.remove_child(_environment)
		_environment.queue_free()
	_environment = _env_registry.create_provider(resolved_id)
	_active_location_id = resolved_id
	_world_root.add_child(_environment)
	_world_root.move_child(_environment, 1)
	if _active_quality_profile != null:
		_environment.apply_quality_profile(_active_quality_profile)


func _setup_ui_nodes() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "PresentationUiLayer"
	_ui_layer.layer = 10
	add_child(_ui_layer)

	_hud = PresentationHud.new()
	_hud.pause_play_requested.connect(_on_ui_pause_play)
	_hud.next_requested.connect(_on_ui_next)
	_hud.presets_requested.connect(open_preset_picker)
	_hud.qr_requested.connect(open_qr_overlay)
	_hud.sound_pack_cycle_requested.connect(_on_ui_sound_pack_cycle)
	_hud.drive_mode_toggle_requested.connect(_on_ui_drive_mode_toggle)
	_hud.drive_camera_cycle_requested.connect(_on_ui_drive_camera_cycle)
	_hud.perf_toggle_requested.connect(_on_ui_perf_toggle)
	_ui_layer.add_child(_hud)

	_perf_profiler = PerfProfilerOverlay.new()
	_perf_profiler.diagnostic_scale_changed.connect(_on_perf_diagnostic_scale_changed)
	_perf_profiler.quality_mode_selected.connect(_on_perf_quality_mode_selected)
	_perf_profiler.fps_cap_selected.connect(_on_perf_fps_cap_selected)
	_perf_profiler.profiler_disabled.connect(_on_perf_profiler_disabled)
	_perf_profiler.controls_bar_closed.connect(_on_perf_controls_bar_closed)
	_ui_layer.add_child(_perf_profiler)

	_preset_picker = PresetPickerOverlay.new()
	_preset_picker.preset_chosen.connect(_on_ui_preset_chosen)
	_preset_picker.closed.connect(_on_overlay_closed)
	_ui_layer.add_child(_preset_picker)

	_qr_overlay = QrOverlay.new()
	_qr_overlay.closed.connect(_on_overlay_closed)
	_qr_overlay.update_download_requested.connect(_on_update_download_requested)
	_ui_layer.add_child(_qr_overlay)

	apply_build_features(BuildFeatures.from_runtime())


func _setup_remote_and_director() -> void:
	_http_transport = FirebaseRestClient.GodotHttpTransport.new(self)
	_firebase_client = FirebaseRestClient.new(
		FirebaseRestClient.FirebaseConfig.from_environment(),
		_http_transport
	)
	_remote_receiver = RemoteReceiver.new(_firebase_client)
	_remote_receiver.status_changed.connect(_on_remote_status_changed)
	_remote_receiver.command_received.connect(_on_remote_command_received)

	_update_checker = UpdateChecker.new(_http_transport)
	_update_checker.update_available.connect(_on_update_available)
	if _can_check_for_updates():
		_update_checker.check_for_updates()

	_director = ShowDirector.new()
	_director.preset_loaded.connect(_on_preset_loaded)
	_director.course_built.connect(_on_course_built)
	_director.lighting_changed.connect(_on_lighting_changed)
	_director.siren_changed.connect(_on_siren_changed)
	_director.siren_pulsed.connect(_on_siren_pulsed)
	_director.pause_changed.connect(_on_pause_changed)
	_director.camera_mode_changed.connect(_on_camera_mode_changed)
	_director.sound_pack_changed.connect(_on_sound_pack_changed)
	_director.quality_mode_changed.connect(_on_quality_mode_changed)
	_director.drive_mode_changed.connect(_on_drive_mode_changed)
	_director.drive_camera_mode_changed.connect(_on_drive_camera_mode_changed)
	_director.visuals_changed.connect(_on_visuals_changed)
	_director.player_car_changed.connect(_on_player_car_changed)
	_director.pack_nudged.connect(_on_pack_nudged)
	_director.round_finished.connect(_on_round_finished)
	_director.remote_state_updated.connect(_on_director_remote_state_updated)
	_director.endless_chunks_changed.connect(_on_endless_chunks_changed)
	_director.fanfare_requested.connect(_on_fanfare_requested)
	_director.confetti_requested.connect(_on_confetti_requested)

	if _device_prefs == null:
		_device_prefs = DevicePrefs.for_runtime()
	_director.auto_loop_rounds = not _embedded_mode
	_director.use_drive_camera = not _embedded_mode
	if _perf_scaler != null and _perf_scaler.get_quality_profile() != null:
		_director.set_max_active_cars(_perf_scaler.get_quality_profile().max_active_cars)
	_restore_device_preferences()
	_director.initialize(null, _remote_receiver)
	if _hud != null:
		_hud.set_drive_mode(_director.drive_mode)
		_hud.set_drive_camera_mode(_director.drive_camera_mode)
	_sync_remote_ui()


func _restore_device_preferences() -> void:
	if _embedded_mode or _director == null or _device_prefs == null:
		return
	_restoring_device_prefs = true
	var saved_drive_mode := _device_prefs.get_drive_mode("")
	if not saved_drive_mode.is_empty():
		_director.set_drive_mode(saved_drive_mode)
	var saved_cam_mode := _device_prefs.get_drive_camera_mode("")
	if not saved_cam_mode.is_empty():
		_director.set_drive_camera_mode(saved_cam_mode)
	_restoring_device_prefs = false


func _setup_hotkey_handlers() -> void:
	_hotkey_handlers = {
		"tv_pause": Callable(self, &"_hotkey_pause"),
		"tv_next": Callable(self, &"_hotkey_next"),
		"tv_presets": Callable(self, &"_hotkey_presets"),
		"tv_qr": Callable(self, &"_hotkey_qr"),
		"tv_perf": Callable(self, &"_hotkey_perf"),
	}


func _hotkey_pause() -> void:
	if _director != null:
		_director.toggle_play()
	if _hud != null and not _is_overlay_open():
		_hud.show_controls(PresentationHud.BTN_PAUSE_PLAY)


func _hotkey_next() -> void:
	if _director != null:
		_director.next_show()
	if _hud != null and not _is_overlay_open():
		_hud.show_controls(PresentationHud.BTN_NEXT)


func _hotkey_presets() -> void:
	if _preset_picker != null and _preset_picker.is_open():
		_preset_picker.close()
	else:
		open_preset_picker()


func _hotkey_qr() -> void:
	if _qr_overlay != null and _qr_overlay.is_open():
		_qr_overlay.close()
	else:
		open_qr_overlay()


func _hotkey_perf() -> void:
	if _embedded_mode or _perf_profiler == null or not _is_perf_profiler_allowed():
		return
	if _perf_profiler.is_controls_open():
		_perf_profiler.disable_profiler(true)
	else:
		_on_ui_perf_toggle()


func _is_overlay_open() -> bool:
	var picker_open: bool = _preset_picker != null and _preset_picker.is_open()
	var qr_open: bool = _qr_overlay != null and _qr_overlay.is_open()
	var perf_controls_open: bool = _perf_profiler != null and _perf_profiler.is_controls_open()
	return picker_open or qr_open or perf_controls_open


func _is_dpad_wake_action(event: InputEvent) -> bool:
	return (
		event.is_action("ui_up")
		or event.is_action("ui_down")
		or event.is_action("ui_left")
		or event.is_action("ui_right")
		or event.is_action("ui_accept")
	)


func _handle_back_action() -> void:
	if _preset_picker != null and _preset_picker.is_open():
		_preset_picker.close()
		_last_back_press_sec = -100.0
		return
	if _qr_overlay != null and _qr_overlay.is_open():
		_qr_overlay.close()
		_last_back_press_sec = -100.0
		return
	if _perf_profiler != null and _perf_profiler.is_controls_open():
		_perf_profiler.set_controls_open(false)
		_last_back_press_sec = -100.0
		return

	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	if (now_sec - _last_back_press_sec) <= DOUBLE_BACK_EXIT_SEC:
		get_tree().quit(0)
		return

	_last_back_press_sec = now_sec
	if _hud != null:
		if _hud.is_controls_visible():
			_hud.hide_controls()
		_hud.show_exit_hint()


func _compute_viewport_aspect() -> float:
	var vp := get_viewport()
	if vp == null:
		return 16.0 / 9.0
	var sz: Vector2 = vp.get_visible_rect().size
	if sz.y <= 1.0:
		return 16.0 / 9.0
	return clampf(sz.x / sz.y, 0.5, 4.0)


func _get_viewport_size_safe() -> Vector2:
	var vp := get_viewport()
	if vp != null:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0:
			return sz
	return Vector2(1920.0, 1080.0)


func _handle_screen_touch_input(st: InputEventScreenTouch) -> void:
	if _sound_engine != null and st.pressed:
		_sound_engine.unlock()

	if st.pressed and _hud != null and _hud.is_point_over_top_controls(st.position):
		return

	var vp := get_viewport()
	var hud_visible: bool = _hud != null and _hud.is_controls_visible()
	var manual_active: bool = _director != null and not _director.is_paused and _director.is_manual_driving()

	if hud_visible:
		if st.pressed:
			_clear_all_native_drive_inputs()
			_hud.hide_controls()
			if vp != null:
				vp.set_input_as_handled()
		else:
			_clear_touch_steer_finger(st.index)
		return

	if not manual_active:
		if st.pressed and st.index == 0 and _hud != null:
			_hud.toggle_controls()
			if vp != null:
				vp.set_input_as_handled()
		return

	var sz: Vector2 = _get_viewport_size_safe()
	if st.pressed:
		var dir: int = -1 if st.position.x < sz.x * 0.5 else 1
		_set_touch_steer_finger(st.index, dir)
		_update_native_drive_input()
		if _touch_tap_index == -1:
			_touch_tap_index = st.index
			_touch_tap_down_ms = Time.get_ticks_msec()
			_touch_tap_down_pos = st.position
			_touch_tap_moved = false
	else:
		_clear_touch_steer_finger(st.index)
		_update_native_drive_input()
		if st.index == _touch_tap_index:
			var elapsed_ms: int = Time.get_ticks_msec() - _touch_tap_down_ms
			var in_top_band: bool = (
				_touch_tap_down_pos.y <= sz.y * TOUCH_HUD_TOP_BAND_RATIO
				and st.position.y <= sz.y * TOUCH_HUD_TOP_BAND_RATIO
			)
			if not _touch_tap_moved and elapsed_ms <= TOUCH_HUD_TAP_MAX_MS and in_top_band and _hud != null:
				_clear_all_native_drive_inputs()
				_hud.show_controls(PresentationHud.BTN_PAUSE_PLAY)
			_touch_tap_index = -1

	if vp != null:
		vp.set_input_as_handled()


func _handle_screen_drag_input(sd: InputEventScreenDrag) -> void:
	if _director == null or _director.is_paused or not _director.is_manual_driving():
		return
	if _hud != null and _hud.is_controls_visible():
		return
	var sz: Vector2 = _get_viewport_size_safe()
	var dir: int = -1 if sd.position.x < sz.x * 0.5 else 1
	_set_touch_steer_finger(sd.index, dir)
	if sd.index == _touch_tap_index and sd.position.distance_to(_touch_tap_down_pos) > TOUCH_HUD_TAP_MAX_DRAG_PX:
		_touch_tap_moved = true
	_update_native_drive_input()
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _set_touch_steer_finger(finger_id: int, dir: int) -> void:
	var free_idx: int = -1
	for i in range(MAX_TOUCH_FINGERS):
		if _touch_finger_ids[i] == finger_id:
			_touch_finger_dirs[i] = dir
			return
		if free_idx == -1 and _touch_finger_ids[i] == -1:
			free_idx = i
	if free_idx != -1:
		_touch_finger_ids[free_idx] = finger_id
		_touch_finger_dirs[free_idx] = dir


func _clear_touch_steer_finger(finger_id: int) -> void:
	for i in range(MAX_TOUCH_FINGERS):
		if _touch_finger_ids[i] == finger_id:
			_touch_finger_ids[i] = -1
			_touch_finger_dirs[i] = 0
			return


func _clear_all_native_drive_inputs() -> void:
	for i in range(MAX_TOUCH_FINGERS):
		_touch_finger_ids[i] = -1
		_touch_finger_dirs[i] = 0
	_touch_tap_index = -1
	_touch_tap_moved = false
	if _director != null and not _embedded_mode:
		_director.clear_manual_input()


func _compute_touch_steer() -> float:
	var sum_dir: int = 0
	for i in range(MAX_TOUCH_FINGERS):
		if _touch_finger_ids[i] != -1:
			sum_dir += _touch_finger_dirs[i]
	return clampf(float(sum_dir), -1.0, 1.0)


func _compute_tv_remote_steer() -> float:
	var steer: float = 0.0
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		steer -= 1.0
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		steer += 1.0
	var joy_x: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(joy_x) > 0.25:
		steer += joy_x
	return clampf(steer, -1.0, 1.0)


func _update_native_drive_input() -> void:
	if _embedded_mode or _director == null:
		return
	if (
		_is_overlay_open()
		or _director.is_paused
		or not _director.is_manual_driving()
		or (_hud != null and _hud.is_controls_visible())
	):
		_director.clear_manual_input()
		return
	var steer: float = clampf(_compute_touch_steer() + _compute_tv_remote_steer(), -1.0, 1.0)
	_director.set_manual_input(steer, 0.0, false, 0.0)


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


func _update_visual_world(visual_dt: float, pose: CameraModes.CameraPose) -> void:
	var preset := _director.active_preset
	var lighting_mode: String = preset.lighting_mode if preset != null else "day"
	var emergency_lights: bool = preset.emergency_lights_enabled if preset != null else true
	var sim_speed: float = preset.sim_speed if preset != null else 1.0

	if _environment != null:
		_environment.update_sun_target(pose.look_at)
		_environment.update_environment(visual_dt, pose.position)

	if _track_renderer != null:
		_track_renderer.update_visuals(visual_dt, sim_speed)

	if _car_renderer != null:
		_car_renderer.update_pack(
			_director.racers,
			visual_dt,
			_visual_elapsed,
			_director.get_prev_poses(),
			_director.get_interp_alpha(),
			lighting_mode,
			emergency_lights
		)

	if _particle_pool != null:
		_particle_pool.step(visual_dt)


func _process_simulation_events(dt: float) -> void:
	var racers: Array[SimTypes.RacerStateData] = _director.racers
	var events: PackedFloat32Array = _director.get_step_events()
	var n: int = racers.size()
	var ev_count: int = events.size()

	_spray_emit_timer += dt
	_boost_emit_timer += dt
	if _spark_cooldown > 0.0:
		_spark_cooldown = maxf(0.0, _spark_cooldown - dt)

	var emit_spray_tick: bool = _spray_emit_timer >= 0.08
	if emit_spray_tick:
		_spray_emit_timer = 0.0
	var emit_boost_tick: bool = _boost_emit_timer >= 0.06
	if emit_boost_tick:
		_boost_emit_timer = 0.0

	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var eo: int = i * SimulationStep.EVENT_STRIDE
		if eo + 6 < ev_count:
			if events[eo] > 0.5:
				if _sound_engine != null:
					_sound_engine.play_booster_blast()
				if _particle_pool != null:
					_particle_pool.emit_boost(r.pos, r.forward)
			var land_impact: float = events[eo + 1]
			if land_impact > 0.12:
				if _sound_engine != null:
					_sound_engine.play_landing_thump(land_impact)
				if _particle_pool != null:
					_particle_pool.emit_landing_dust(r.pos, r.up, r.right, land_impact)
			if events[eo + 2] > 0.5:
				if _sound_engine != null:
					_sound_engine.play_water_splash()
				if _particle_pool != null:
					_particle_pool.emit_splash(r.pos, 1.15)
			if events[eo + 3] > 0.5:
				if _sound_engine != null:
					_sound_engine.play_water_splash()
				if _particle_pool != null:
					_particle_pool.emit_splash(r.pos, 1.45)
				if _environment != null:
					_environment.trigger_surface_impact(r.pos, 1.0)
			if events[eo + 5] > 0.25 and _spark_cooldown <= 0.0:
				_spark_cooldown = 0.06
				if _particle_pool != null:
					var side_sign: float = 1.0 if r.lateral >= 0.0 else -1.0
					_particle_pool.emit_wall_sparks(r.pos, r.right, side_sign)
			if events[eo + 6] > 0.5 and emit_boost_tick and _particle_pool != null:
				_particle_pool.emit_boost(r.pos, r.forward)

		if emit_spray_tick and r.in_water and r.speed > 5.0 and _particle_pool != null:
			_particle_pool.emit_trough_spray(r.pos, r.vel)


func _update_audio_continuous(dt: float) -> void:
	if _sound_engine == null or _director == null:
		return

	var focus := _director.get_active_show_car() as StartingGrid.GridRacerState
	if focus == null and not _director.sorted_racers.is_empty():
		focus = _director.sorted_racers[0] as StartingGrid.GridRacerState

	var paused: bool = _director.is_paused
	if focus != null and not paused:
		_sound_engine.update_rolling(
			focus.speed,
			focus.airborne,
			focus.g_force,
			not focus.hidden_for_respawn and not focus.in_ocean,
			focus.wall_scrub
		)
	else:
		_sound_engine.update_rolling(0.0, false, 1.0, false, 0.0)

	var preset := _director.active_preset
	var siren_mode: String = preset.siren_mode if preset != null else "off"
	var pulse_active: bool = _director.is_siren_pulse_active()
	var siren_active: bool = (
		not paused
		and _has_emergency_cars
		and (siren_mode != "off" or pulse_active)
	)
	var car_spd: float = focus.speed if focus != null else 22.0
	_sound_engine.update_siren(dt, siren_active, _dominant_siren_kind, car_spd)


func _on_preset_loaded(preset: PresetTypes.ShowPresetData) -> void:
	if _hud != null:
		_hud.set_show_info(preset, _director.is_paused)
	if _sound_engine != null and preset != null:
		_sound_engine.set_siren_mode(preset.siren_mode)
		_sound_engine.set_sound_pack(preset.sound_pack)
	_sync_perf_profiler_state()


func _on_course_built(course: SimTypes.TrackCourseData, racers: Array) -> void:
	var preset := _director.active_preset
	var physics_cfg: PresetTypes.PhysicsConfigData = preset.physics if preset != null else null
	var lighting_mode: String = preset.lighting_mode if preset != null else "day"
	var location_id: String = EnvironmentRegistry.DEFAULT_LOCATION_ID
	if preset != null and preset.extra_fields != null:
		location_id = str(preset.extra_fields.get(
			"locationId",
			preset.extra_fields.get("location_id", EnvironmentRegistry.DEFAULT_LOCATION_ID)
		))

	_ensure_environment_for_location(location_id)
	_refresh_emergency_siren_cache(racers)

	if _environment != null:
		_environment.setup_environment(course, lighting_mode, physics_cfg)
		if _active_quality_profile != null:
			_environment.apply_quality_profile(_active_quality_profile)
	if _track_renderer != null:
		_track_renderer.setup_course(course, physics_cfg, lighting_mode)
		_track_renderer.set_start_countdown_state(3, true)
		if _active_quality_profile != null:
			_track_renderer.apply_quality_profile(_active_quality_profile)
	if _car_renderer != null:
		_car_renderer.setup_pack(racers, physics_cfg, lighting_mode)
		if _active_quality_profile != null:
			_car_renderer.apply_quality_profile(_active_quality_profile)
	if _particle_pool != null:
		_particle_pool.clear()
		if _active_quality_profile != null:
			_particle_pool.apply_quality_profile(_active_quality_profile)
	if _hud != null and preset != null:
		_hud.set_show_info(preset, _director.is_paused)


func _refresh_emergency_siren_cache(racers: Array) -> void:
	_has_emergency_cars = false
	_dominant_siren_kind = "none"
	for item in racers:
		var r := item as SimTypes.RacerStateData
		if r == null or r.customization == null:
			continue
		var sk: String = r.customization.siren_kind
		if sk != "" and sk != "none":
			_has_emergency_cars = true
			_dominant_siren_kind = sk
			return


func _on_lighting_changed(lighting_mode: String) -> void:
	var cfg: PresetTypes.PhysicsConfigData = _director.active_preset.physics if _director.active_preset != null else null
	_apply_live_visuals(cfg, lighting_mode)
	if _hud != null and _director.active_preset != null:
		_hud.set_show_info(_director.active_preset, _director.is_paused)


func _on_visuals_changed(physics_cfg: PresetTypes.PhysicsConfigData, lighting_mode: String) -> void:
	_apply_live_visuals(physics_cfg, lighting_mode)


func _apply_live_visuals(cfg: PresetTypes.PhysicsConfigData, lighting_mode: String) -> void:
	if _environment != null:
		_environment.apply_lighting(lighting_mode, cfg)
	if _track_renderer != null:
		_track_renderer.apply_visuals(cfg, lighting_mode)
	if _car_renderer != null:
		_car_renderer.apply_visuals(cfg, lighting_mode)


func _on_player_car_changed(_car: SimTypes.CarCustomizationData) -> void:
	if _director == null or _director.racers.is_empty():
		return
	var preset := _director.active_preset
	var physics_cfg: PresetTypes.PhysicsConfigData = preset.physics if preset != null else null
	var lighting_mode: String = preset.lighting_mode if preset != null else "day"
	_refresh_emergency_siren_cache(_director.racers)
	if _car_renderer != null:
		_car_renderer.setup_pack(_director.racers, physics_cfg, lighting_mode)
		if _active_quality_profile != null:
			_car_renderer.apply_quality_profile(_active_quality_profile)


func _on_pack_nudged(kind: String) -> void:
	if _sound_engine != null:
		_sound_engine.unlock()
		if kind == "speed-pulse":
			_sound_engine.play_booster_blast()
		elif kind == "drop":
			_sound_engine.play_jump_whoosh()
		elif kind == "rail-kick":
			_sound_engine.play_landing_thump(0.75)
	if _particle_pool != null and _director != null and kind == "speed-pulse":
		for item in _director.racers:
			var r := item as StartingGrid.GridRacerState
			if r != null and not r.waiting_to_start and not r.hidden_for_respawn and not r.in_ocean:
				_particle_pool.emit_boost(r.pos, r.forward)


func _on_siren_changed(siren_mode: String, _lights_enabled: bool) -> void:
	if _sound_engine != null:
		_sound_engine.set_siren_mode(siren_mode)


func _on_siren_pulsed(duration_sec: float) -> void:
	if _sound_engine != null:
		var kind := _dominant_siren_kind if _dominant_siren_kind != "none" else "police"
		_sound_engine.pulse_siren(kind, duration_sec)


func _on_sound_pack_changed(sound_pack: String) -> void:
	if _sound_engine != null:
		_sound_engine.set_sound_pack(sound_pack)
	if _hud != null:
		_hud.set_sound_pack(sound_pack)


func _on_quality_mode_changed(quality_mode: String) -> void:
	if _perf_scaler != null:
		_perf_scaler.set_quality_mode(quality_mode)
	_sync_perf_profiler_state()
	_emit_web_state_changed()


func _on_pause_changed(paused: bool) -> void:
	if _sound_engine != null:
		_sound_engine.set_paused(paused)
	if _hud != null:
		_hud.set_paused(paused)


func _on_endless_chunks_changed() -> void:
	if _track_renderer != null and _director != null and _director.course != null:
		_track_renderer.sync_with_course(_director.course, 1)


func _on_fanfare_requested(is_victory: bool) -> void:
	if _sound_engine != null:
		_sound_engine.play_finish_fanfare(is_victory)


func _on_confetti_requested(world_pos: Vector3) -> void:
	if _particle_pool != null:
		_particle_pool.emit_confetti(world_pos, 24)


func _on_remote_status_changed(_status: String, _room_code: String) -> void:
	_sync_remote_ui()


func _on_remote_command_received(_cmd: PresetTypes.RemoteCommandData) -> void:
	_phone_connected = true
	if _remote_receiver != null:
		_remote_receiver.set_client_active(true)
	_sync_remote_ui()


func _sync_remote_ui() -> void:
	if _remote_receiver == null:
		return
	var code: String = _remote_receiver.room_code
	var url: String = _remote_receiver.get_qr_url()
	var status: String = _remote_receiver.status
	if _hud != null:
		_hud.set_remote_info(code, status, _phone_connected)
	if _qr_overlay != null:
		_qr_overlay.update_remote_status(code, url, status, _phone_connected)


func _on_update_available(info: UpdateChecker.UpdateInfo) -> void:
	if info == null or not info.available:
		return
	if _qr_overlay != null:
		_qr_overlay.set_update_info(info)
	if _hud != null:
		_hud.set_update_available(info.latest_version)


func _on_update_download_requested(url: String) -> void:
	var clean := url.strip_edges()
	if not clean.begins_with("https://"):
		return
	OS.shell_open(clean)


func _on_ui_pause_play() -> void:
	if _director != null:
		_director.toggle_play()


func _on_ui_next() -> void:
	if _director != null:
		_director.next_show()


func _on_ui_preset_chosen(preset: PresetTypes.ShowPresetData) -> void:
	if _director != null and preset != null:
		_director.load_preset(preset)


func _on_ui_sound_pack_cycle() -> void:
	if _director != null:
		_director.cycle_sound_pack()


func _on_ui_drive_mode_toggle() -> void:
	if _director == null:
		return
	_clear_all_native_drive_inputs()
	_director.toggle_manual_drive()


func _on_ui_drive_camera_cycle() -> void:
	if _director == null or not _director.is_manual_driving():
		return
	_director.cycle_drive_camera_mode()


func _on_ui_perf_toggle() -> void:
	if _embedded_mode or _perf_profiler == null or not _is_perf_profiler_allowed():
		return
	_clear_all_native_drive_inputs()
	if _hud != null:
		_hud.hide_controls()
		_hud.set_perf_enabled(true)
	_sync_perf_profiler_state()
	_perf_profiler.open_profiler(true)


func _on_perf_diagnostic_scale_changed(scale_override: float) -> void:
	if _perf_scaler != null:
		_perf_scaler.set_diagnostic_scale_override(scale_override)
	_sync_perf_profiler_state()


func _on_perf_quality_mode_selected(quality_mode: String) -> void:
	if _director != null:
		_director.set_quality_mode(quality_mode)
	elif _perf_scaler != null:
		_perf_scaler.set_quality_mode(quality_mode)
	_sync_perf_profiler_state()


func _on_perf_fps_cap_selected(fps_cap: int) -> void:
	if _perf_scaler != null:
		_perf_scaler.set_fps_cap(fps_cap)
	_sync_perf_profiler_state()


func _on_perf_profiler_disabled() -> void:
	if _hud != null:
		_hud.set_perf_enabled(false)


func _on_perf_controls_bar_closed() -> void:
	_last_back_press_sec = -100.0


func _sync_perf_profiler_state() -> void:
	if _perf_profiler == null:
		return
	var vp_size: Vector2 = _get_viewport_size_safe()
	var q_mode: String = _perf_scaler.get_quality_mode() if _perf_scaler != null else "auto"
	var prof: RenderQualityProfile = _perf_scaler.get_quality_profile() if _perf_scaler != null else _active_quality_profile
	var eff_scale: float = _perf_scaler.get_effective_viewport_scale(vp_size) if _perf_scaler != null else 1.0
	var fps_cap: int = _perf_scaler.get_fps_cap() if _perf_scaler != null else TvPerfScaler.FPS_CAP_OFF
	var preset_lbl: String = ""
	if _director != null and _director.active_preset != null:
		var p := _director.active_preset
		var active_cars: int = _director.racers.size() if not _director.racers.is_empty() else p.car_count
		preset_lbl = "%s (%dc %s)" % [p.name, active_cars, p.lighting_mode.capitalize()]
	var phys_hz: float = _director.get_physics_hz() if _director != null else 120.0
	_perf_profiler.sync_runtime_state(q_mode, prof, eff_scale, vp_size, preset_lbl, phys_hz, fps_cap)


func _on_overlay_closed() -> void:
	if _embedded_mode:
		if _hud != null:
			_hud.visible = false
		return
	if _hud != null and not _is_overlay_open():
		_hud.visible = true
		if _hud.is_controls_visible():
			_hud.focus_button(_hud.get_focused_button_index())


func _setup_web_bridge() -> void:
	if _web_bridge == null:
		_web_bridge = WebBridge.new()
	_web_bridge.load_preset_requested.connect(_on_web_load_preset)
	_web_bridge.set_paused_requested.connect(_on_web_set_paused)
	_web_bridge.next_show_requested.connect(_on_web_next_show)
	_web_bridge.shuffle_track_requested.connect(_on_web_shuffle_track)
	_web_bridge.set_camera_mode_requested.connect(_on_web_set_camera_mode)
	_web_bridge.set_custom_camera_requested.connect(_on_web_set_custom_camera)
	_web_bridge.set_lighting_mode_requested.connect(_on_web_set_lighting_mode)
	_web_bridge.set_siren_mode_requested.connect(_on_web_set_siren_mode)
	_web_bridge.pulse_siren_requested.connect(_on_web_pulse_siren)
	_web_bridge.set_sim_speed_requested.connect(_on_web_set_sim_speed)
	_web_bridge.set_muted_requested.connect(_on_web_set_muted)
	_web_bridge.set_sound_pack_requested.connect(_on_web_set_sound_pack)
	_web_bridge.load_wav_clip_requested.connect(_on_web_load_wav_clip)
	_web_bridge.set_quality_mode_requested.connect(_on_web_set_quality_mode)
	_web_bridge.set_embedded_mode_requested.connect(_on_web_set_embedded_mode)
	_web_bridge.set_drive_mode_requested.connect(_on_web_set_drive_mode)
	_web_bridge.set_drive_input_requested.connect(_on_web_set_drive_input)
	_web_bridge.set_physics_config_requested.connect(_on_web_set_physics_config)
	_web_bridge.set_auto_variety_requested.connect(_on_web_set_auto_variety)
	_web_bridge.set_player_car_requested.connect(_on_web_set_player_car)
	_web_bridge.nudge_pack_requested.connect(_on_web_nudge_pack)
	_web_bridge.set_camera_pointer_requested.connect(_on_web_set_camera_pointer)


func _on_web_load_preset(preset_dict: Dictionary) -> void:
	if _director == null or preset_dict.is_empty():
		return
	var epoch_before: int = _state_emit_epoch
	_director.load_preset(preset_dict)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_paused(paused: bool) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	if paused:
		_director.pause()
	else:
		_director.resume()
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_next_show() -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.next_show()
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_shuffle_track() -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.shuffle_track()
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_camera_mode(raw_mode: String) -> void:
	if _director == null or _director.active_preset == null:
		return
	var migrated: Dictionary = WebBridge.resolve_camera_mode_migration(raw_mode)
	if migrated.is_empty():
		return
	var canonical: String = str(migrated.get("mode", ""))
	if not (canonical in DomainTypes.CAMERA_MODES):
		return
	if migrated.has("orbitSpeed"):
		if _director.active_preset.custom_camera == null:
			_director.active_preset.custom_camera = PresetTypes.CustomCameraRigData.new()
		_director.active_preset.custom_camera.motion = str(migrated.get("motion", "orbit"))
		_director.active_preset.custom_camera.orbit_speed = float(migrated["orbitSpeed"])

	var epoch_before: int = _state_emit_epoch
	_director.set_camera_mode(canonical)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_custom_camera(rig_json: String) -> void:
	if _director == null or _director.active_preset == null:
		return
	var sanitized := WebBridge.sanitize_custom_camera_json(rig_json, _director.active_preset.custom_camera)
	if sanitized == null:
		return
	_director.active_preset.custom_camera = sanitized
	_emit_web_state_changed()


func _on_web_set_lighting_mode(mode: String) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_lighting_mode(mode)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_siren_mode(mode: String, lights_enabled: Variant) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_siren_mode(mode, lights_enabled)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_pulse_siren() -> void:
	if _sound_engine != null:
		_sound_engine.unlock()
	if _director != null:
		_director.pulse_siren()


func _on_web_set_sim_speed(speed: float) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_sim_speed(speed)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_muted(muted: bool) -> void:
	if _sound_engine != null:
		_sound_engine.set_muted(muted)
		if not muted:
			_sound_engine.unlock()
	_emit_web_state_changed()


func _on_web_set_sound_pack(pack_id: String) -> void:
	if _director == null:
		return
	if _sound_engine != null:
		_sound_engine.unlock()
	var epoch_before: int = _state_emit_epoch
	_director.set_sound_pack(pack_id)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_load_wav_clip(pack_id: String, clip_key: String, wav_bytes: PackedByteArray) -> void:
	if _sound_engine == null:
		return
	_sound_engine.apply_runtime_wav_override(pack_id, clip_key, wav_bytes)


func _on_web_set_quality_mode(quality: String) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_quality_mode(quality)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_embedded_mode(embedded: bool) -> void:
	var epoch_before: int = _state_emit_epoch
	set_embedded_mode(embedded)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_drive_mode(mode: String) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_drive_mode(mode)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_drive_input(steer: float, throttle: float, brake: bool, air_pitch: float) -> void:
	if _director == null:
		return
	_director.set_manual_input(steer, throttle, brake, air_pitch)


func _on_web_set_physics_config(physics_dict: Dictionary) -> void:
	if _director == null:
		return
	_director.set_physics_config(physics_dict)


func _on_web_set_auto_variety(enabled: bool) -> void:
	if _director == null:
		return
	var epoch_before: int = _state_emit_epoch
	_director.set_auto_variety(enabled)
	if _state_emit_epoch == epoch_before:
		_emit_web_state_changed()


func _on_web_set_player_car(car_dict: Variant) -> void:
	if _director == null:
		return
	_director.set_player_car(car_dict)


func _on_web_nudge_pack(kind: String) -> void:
	if _director == null:
		return
	_director.nudge_pack(kind)


func _on_web_set_camera_pointer(orbit_angle: float, zoom_offset: float) -> void:
	if _director == null:
		return
	_director.set_camera_pointer(orbit_angle, zoom_offset)


func _on_drive_mode_changed(mode: String) -> void:
	if _hud != null:
		_hud.set_drive_mode(mode)
	if not _embedded_mode and not _restoring_device_prefs and _device_prefs != null:
		_device_prefs.save_drive_mode(mode)
	_emit_web_state_changed()


func _on_drive_camera_mode_changed(cam_mode: String) -> void:
	if _hud != null:
		_hud.set_drive_camera_mode(cam_mode)
	if not _embedded_mode and not _restoring_device_prefs and _device_prefs != null:
		_device_prefs.save_drive_camera_mode(cam_mode)
	_emit_web_state_changed()


func _on_camera_mode_changed(_mode: String) -> void:
	pass


func _on_director_remote_state_updated(_room_state: PresetTypes.RemoteRoomStateData) -> void:
	_emit_web_state_changed()


func _on_round_finished(snapshot: SimTypes.RaceSnapshotData) -> void:
	if _web_bridge == null or snapshot == null or not _web_bridge.is_emit_active():
		return
	_web_bridge.emit_event("roundFinished", snapshot.to_dict())


func _get_active_renderer_name() -> String:
	var method: String = RenderingServer.get_current_rendering_method()
	if not method.is_empty():
		return method
	return str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "gl_compatibility"))


func _emit_web_ready() -> void:
	if _web_bridge == null or not _web_bridge.is_emit_active():
		return
	var preset := _director.active_preset if _director != null else null
	_ready_payload["version"] = WebBridge.CONTRACT_VERSION
	_ready_payload["embedded"] = _embedded_mode
	_ready_payload["renderer"] = _get_active_renderer_name()
	_ready_payload["activePresetId"] = preset.id if preset != null else ""
	_ready_payload["activePresetName"] = preset.name if preset != null else ""
	_web_bridge.emit_event("ready", _ready_payload)


func _emit_web_state_changed() -> void:
	if not _bridge_ready_emitted or _web_bridge == null or _director == null:
		return
	_state_emit_epoch += 1
	if not _web_bridge.is_emit_active():
		return
	var preset := _director.active_preset
	_state_payload["activePresetId"] = preset.id if preset != null else ""
	_state_payload["activePresetName"] = preset.name if preset != null else ""
	_state_payload["paused"] = _director.is_paused
	_state_payload["cameraMode"] = preset.camera_mode if preset != null else "tv"
	_state_payload["lightingMode"] = preset.lighting_mode if preset != null else "day"
	_state_payload["sirenMode"] = preset.siren_mode if preset != null else "smart"
	_state_payload["emergencyLightsEnabled"] = preset.emergency_lights_enabled if preset != null else true
	_state_payload["simSpeed"] = preset.sim_speed if preset != null else 0.78
	_state_payload["muted"] = _sound_engine.is_muted() if _sound_engine != null else false
	_state_payload["soundPack"] = preset.sound_pack if preset != null else DomainTypes.DEFAULT_SOUND_PACK_ID
	_state_payload["qualityMode"] = _director.quality_mode
	_state_payload["driveMode"] = _director.drive_mode
	_state_payload["embedded"] = _embedded_mode
	_web_bridge.emit_event("stateChanged", _state_payload)


func _step_web_diagnostics(delta: float) -> void:
	if _web_bridge == null or not _web_bridge.is_emit_active():
		return
	_diagnostics_timer += maxf(0.0, delta)
	if _diagnostics_timer < DIAGNOSTICS_INTERVAL_SEC:
		return
	_diagnostics_timer = fmod(_diagnostics_timer, DIAGNOSTICS_INTERVAL_SEC)
	_emit_web_diagnostics()


func _emit_web_diagnostics() -> void:
	if _web_bridge == null or not _web_bridge.is_emit_active():
		return
	var canvas_w: int = 0
	var canvas_h: int = 0
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size.x > 0 and win_size.y > 0:
		canvas_w = win_size.x
		canvas_h = win_size.y
	else:
		var vp := get_viewport()
		if vp != null:
			var rect_size: Vector2 = vp.get_visible_rect().size
			canvas_w = int(roundf(rect_size.x))
			canvas_h = int(roundf(rect_size.y))

	_diagnostics_payload["fps"] = Engine.get_frames_per_second()
	_diagnostics_payload["drawCalls"] = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	_diagnostics_payload["triangles"] = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	_diagnostics_payload["canvasWidth"] = canvas_w
	_diagnostics_payload["canvasHeight"] = canvas_h
	_web_bridge.emit_event("diagnostics", _diagnostics_payload)
