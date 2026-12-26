extends Node3D
## Playhouse TV Godot 4.4 main scene controller.
## Coordinates ShowDirector, EnvironmentRegistry, TrackChunkRenderer, CarMeshBuilder,
## ParticlePool, SoundEngine, RemoteReceiver, TvPerfScaler, Presentation UI, and delegates
## shader warmup, native drive input, sim-event FX, and WebBridge wiring to focused helpers.

const DOUBLE_BACK_EXIT_SEC: float = 2.0

var _world_root: Node3D = null
var _camera: Camera3D = null
var _env_registry: EnvironmentRegistry = null
var _environment: EnvironmentProvider = null
var _finale_rig_registry: FinaleRigRegistry = null
var _finale_rig: FinaleRigProvider = null
var _free_body_bridge: FreeBodyBridge = null
var _track_renderer: TrackChunkRenderer = null
var _car_renderer: CarMeshBuilder = null
var _particle_pool: ParticlePool = null
var _sound_engine: SoundEngine = null
var _perf_scaler: TvPerfScaler = null
var _garage_showroom: GarageShowroom = null
var _garage_racers_buf: Array[SimTypes.RacerStateData] = []

var _ui_layer: CanvasLayer = null
var _hud: PresentationHud = null
var _perf_profiler: PerfProfilerOverlay = null
var _scene_picker: ScenePickerOverlay = null
var _qr_overlay: QrOverlay = null

var _http_transport: FirebaseRestClient.GodotHttpTransport = null
var _firebase_client: FirebaseRestClient = null
var _remote_receiver: RemoteReceiver = null
var _update_checker: UpdateChecker = null
var _build_features: BuildFeatures = null
var _device_prefs: DevicePrefs = null
var _director: ShowDirector = null

var _shader_warmup: ShaderWarmup = ShaderWarmup.new()
var _native_input: NativeDriveInput = NativeDriveInput.new()
var _sim_fx: SimEventFx = SimEventFx.new()
var _web_bridge_ctrl: WebBridgeController = WebBridgeController.new()
var _stream_host_ctrl: StreamHostController = null
var _ws_bridge_server: WsBridgeServer = null

var _visual_elapsed: float = 0.0
var _was_paused: bool = false
var _paused_before_scene_picker: bool = false
var _pause_visual_dirty: bool = true
var _hud_telemetry_timer: float = 0.0
var _hud_telemetry_buf: Dictionary = {}
var _hud_group_status_buf: Dictionary = {}
var _last_back_press_sec: float = -100.0
var _phone_connected: bool = false
var _embedded_mode: bool = false
var _restoring_device_prefs: bool = false
var _active_stage_id: String = SceneCatalogLoader.DEFAULT_STAGE_ID
var _active_quality_profile: RenderQualityProfile = null

var _hotkey_handlers: Dictionary[String, Callable] = {}


func _ready() -> void:
	PhysicsServer3D.set_active(false)
	PhysicsServer2D.set_active(false)
	_setup_world_nodes()
	_setup_audio_and_scaler()
	_setup_ui_nodes()
	_web_bridge_ctrl.setup_signals()
	_setup_remote_and_director()
	_web_bridge_ctrl.bind_runtime(
		self,
		_director,
		_sound_engine,
		Callable(self, &"set_embedded_mode"),
		Callable(self, &"is_embedded_mode")
	)
	_setup_hotkey_handlers()

	if _perf_scaler != null:
		_apply_quality_profile(_perf_scaler.get_quality_profile())

	if "--smoke-exit" not in OS.get_cmdline_user_args():
		_shader_warmup.start(_camera)

	if OS.has_feature("web") and _is_hosted_by_web_studio():
		set_embedded_mode(true)

	_web_bridge_ctrl.install_and_emit_initial()
	_setup_desktop_stream_and_ws_bridge()

	if "--smoke-exit" in OS.get_cmdline_user_args():
		get_tree().quit(0)


func _process(delta: float) -> void:
	if _director == null:
		return

	_shader_warmup.step()

	if not _embedded_mode:
		_native_input.update_drive_input(_director, _hud, _embedded_mode, _is_overlay_open())

	var profiling: bool = _perf_profiler != null and _perf_profiler.is_profiler_enabled()
	var diag_timing: bool = profiling or _web_bridge_ctrl.is_diagnostics_active()
	# Clamp visual/sim step to 50ms so OS/GC pauses never cause multi-frame jumps or physics spirals.
	var frame_dt: float = minf(maxf(0.0, delta), 0.05)
	var aspect: float = _compute_viewport_aspect()

	var t0_us: int = Time.get_ticks_usec() if diag_timing else 0
	var pose: CameraModes.CameraPose = _director.step(frame_dt, aspect)
	_apply_camera_pose(pose)
	var t1_us: int = Time.get_ticks_usec() if diag_timing else 0

	var paused: bool = _director.is_paused
	var visual_dt: float = 0.0 if paused else frame_dt
	_visual_elapsed += visual_dt

	var entering_pause: bool = paused and not _was_paused
	_was_paused = paused
	if not paused or _director.in_garage or entering_pause or _pause_visual_dirty:
		_pause_visual_dirty = false
		_update_visual_world(visual_dt, pose)
	var t2_us: int = Time.get_ticks_usec() if diag_timing else 0

	if not paused:
		_sim_fx.process_simulation_events(visual_dt, _director, _sound_engine, _particle_pool, _environment)
	if not paused or entering_pause:
		_sim_fx.update_audio_continuous(visual_dt, _director, _sound_engine)
	if diag_timing:
		var sim_ms: float = float(t1_us - t0_us) * 0.001
		var vis_ms: float = float(t2_us - t1_us) * 0.001
		var substeps: int = _director.get_last_sub_steps_run()
		if _web_bridge_ctrl.is_diagnostics_active():
			_web_bridge_ctrl.record_frame_timing(sim_ms, vis_ms, substeps)
		if profiling:
			var t3_us: int = Time.get_ticks_usec()
			_perf_profiler.record_frame_sample(
				delta * 1000.0,
				sim_ms,
				vis_ms,
				float(t3_us - t2_us) * 0.001,
				substeps,
				delta
			)
	if not _embedded_mode and not _director.in_garage and _hud != null:
		_hud_telemetry_timer += maxf(0.0, delta)
		if _hud_telemetry_timer >= 0.25:
			_hud_telemetry_timer = fmod(_hud_telemetry_timer, 0.25)
			_director.populate_hud_telemetry(_hud_telemetry_buf, _hud_group_status_buf)
			_hud.set_hud_telemetry(_hud_telemetry_buf)
	_web_bridge_ctrl.step_diagnostics(delta)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _embedded_mode:
			return
		_handle_back_action()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_native_input.clear_all(_director, _embedded_mode)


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
		_native_input.clear_all(_director, _embedded_mode)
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
			_native_input.clear_all(_director, _embedded_mode)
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
		_native_input.handle_screen_touch(
			event as InputEventScreenTouch,
			_director,
			_hud,
			_sound_engine,
			_get_viewport_size_safe(),
			get_viewport(),
			_embedded_mode,
			_is_overlay_open()
		)
		return

	if event is InputEventScreenDrag:
		_native_input.handle_screen_drag(
			event as InputEventScreenDrag,
			_director,
			_hud,
			_get_viewport_size_safe(),
			get_viewport(),
			_embedded_mode,
			_is_overlay_open()
		)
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
			_native_input.clear_all(_director, _embedded_mode)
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


func get_scene_picker_overlay() -> ScenePickerOverlay:
	return _scene_picker


func get_qr_overlay() -> QrOverlay:
	return _qr_overlay


func get_perf_scaler() -> TvPerfScaler:
	return _perf_scaler


func get_perf_profiler() -> PerfProfilerOverlay:
	return _perf_profiler


func get_web_bridge() -> WebBridge:
	return _web_bridge_ctrl.get_bridge()


func get_stream_host_controller() -> StreamHostController:
	return _stream_host_ctrl


func get_ws_bridge_server() -> WsBridgeServer:
	return _ws_bridge_server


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


func _resolve_default_web_fps_cap() -> int:
	if OS.has_feature("web"):
		var raw_param: Variant = JavaScriptBridge.eval(
			"new URLSearchParams(window.location.search).get('maxfps') || ''",
			true
		)
		var text: String = str(raw_param).strip_edges()
		if not text.is_empty() and text.is_valid_int():
			return TvPerfScaler.normalize_fps_cap(int(text))
	return TvPerfScaler.FPS_CAP_60


func set_embedded_mode(embedded: bool) -> void:
	var prev: bool = _embedded_mode
	_embedded_mode = embedded
	if _director != null:
		_director.auto_loop_rounds = not embedded
		_director.use_drive_camera = not embedded
	if embedded:
		if _perf_profiler != null and _perf_profiler.is_profiler_enabled():
			_perf_profiler.disable_profiler(true)
		if not prev and _perf_scaler != null:
			var default_web_cap: int = _resolve_default_web_fps_cap()
			if _perf_scaler.get_fps_cap() != default_web_cap:
				_perf_scaler.set_fps_cap(default_web_cap)
		if _scene_picker != null and _scene_picker.is_open():
			_scene_picker.close()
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

	if _stream_host_ctrl != null:
		_stream_host_ctrl.set_embedded_mode(_embedded_mode)

	if _web_bridge_ctrl.is_ready_emitted() and prev != _embedded_mode:
		_web_bridge_ctrl.emit_state_changed()


func step_simulation_for_preview(dt: float = 1.0 / 60.0) -> void:
	if _director == null:
		return
	_shader_warmup.step()
	var aspect: float = _compute_viewport_aspect()
	var pose: CameraModes.CameraPose = _director.step(dt, aspect)
	_apply_camera_pose(pose)
	var visual_dt: float = 0.0 if _director.is_paused else maxf(0.0, dt)
	_visual_elapsed += visual_dt
	_update_visual_world(visual_dt, pose)
	if not _director.is_paused:
		_sim_fx.process_simulation_events(visual_dt, _director, _sound_engine, _particle_pool, _environment)


func set_lighting_for_preview(mode: String) -> void:
	if _director != null:
		_director.set_lighting_mode(mode)


func load_scene_by_id(scene_id: String) -> bool:
	if _director == null or _director.builtin_catalog == null:
		return false
	for s in _director.builtin_catalog.builtin_scenes:
		if s != null and s.id == scene_id:
			_director.load_scene(s)
			return true
	return false


func open_scene_picker() -> void:
	if _embedded_mode:
		return
	if _scene_picker == null or _director == null:
		return
	_native_input.clear_all(_director, _embedded_mode)
	if _perf_profiler != null and _perf_profiler.is_controls_open():
		_perf_profiler.set_controls_open(false)
	if _qr_overlay != null and _qr_overlay.is_open():
		_qr_overlay.close()
	if _hud != null:
		_hud.hide_controls()
		_hud.visible = false
	_paused_before_scene_picker = _director.is_paused
	if not _director.is_paused:
		_director.pause()
	var catalog := _director.builtin_catalog if _director.builtin_catalog != null else SceneLoader.load_catalog()
	var active_id: String = _director.active_scene.id if _director.active_scene != null else ""
	_scene_picker.open(catalog.builtin_scenes, active_id)


func open_qr_overlay(phone_connected: Variant = null) -> void:
	if _embedded_mode:
		return
	if _qr_overlay == null:
		return
	_native_input.clear_all(_director, _embedded_mode)
	if _perf_profiler != null and _perf_profiler.is_controls_open():
		_perf_profiler.set_controls_open(false)
	if _scene_picker != null and _scene_picker.is_open():
		_scene_picker.close()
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
	if _scene_picker != null and _scene_picker.is_open():
		_scene_picker.close()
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
	_environment = _env_registry.create_provider(SceneCatalogLoader.DEFAULT_STAGE_ID)
	_world_root.add_child(_environment)

	_finale_rig_registry = FinaleRigRegistry.new()

	_track_renderer = TrackChunkRenderer.new()
	_world_root.add_child(_track_renderer)

	_car_renderer = CarMeshBuilder.new()
	_world_root.add_child(_car_renderer)

	_particle_pool = ParticlePool.new()
	_particle_pool.name = "ParticlePool"
	_world_root.add_child(_particle_pool)

	_free_body_bridge = FreeBodyBridge.new()
	_world_root.add_child(_free_body_bridge)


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
	_perf_scaler.calibration_locked.connect(_on_calibration_locked)
	add_child(_perf_scaler)


func _on_quality_profile_changed(profile: RenderQualityProfile) -> void:
	_apply_quality_profile(profile)


func _on_calibration_locked(tier: String) -> void:
	if not _embedded_mode and _device_prefs != null:
		_device_prefs.save_quality_mode(tier)
	if _director != null and _director.quality_mode != tier:
		_director.set_quality_mode(tier)
	_sync_perf_profiler_state()
	_web_bridge_ctrl.emit_state_changed()


func _apply_quality_profile(profile: RenderQualityProfile) -> void:
	if profile == null:
		return
	_active_quality_profile = profile
	if _environment != null:
		_environment.apply_quality_profile(profile)
	if _finale_rig != null:
		_finale_rig.apply_quality_profile(profile)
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
		_director.set_ai_tick_divider(profile.ai_tick_divider)
		_director.set_max_active_cars(profile.max_active_cars)
		_sync_pose_interpolation_policy()
	_sync_perf_profiler_state()


func _sync_pose_interpolation_policy() -> void:
	if _director == null:
		return
	var sim_speed: float = _director.active_scene.sim_speed if _director.active_scene != null else SceneCatalogLoader.DEFAULT_SIM_SPEED
	var profile_allows: bool = _active_quality_profile == null or not _active_quality_profile.disable_pose_interp
	# Keep pose interpolation active during slow-motion playback (< 0.85x) so cars never judder.
	_director.set_pose_interpolation_enabled(profile_allows or sim_speed < 0.85)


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
	_hud.scenes_requested.connect(open_scene_picker)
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

	_scene_picker = ScenePickerOverlay.new()
	_scene_picker.scene_chosen.connect(_on_ui_scene_chosen)
	_scene_picker.mix_combo_requested.connect(_on_ui_mix_scene_combo)
	_scene_picker.closed.connect(_on_scene_picker_closed)
	_ui_layer.add_child(_scene_picker)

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
	_director.scene_loaded.connect(_on_scene_loaded)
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
	_director.garage_entered.connect(_on_garage_entered)
	_director.garage_car_updated.connect(_on_garage_car_updated)
	_director.garage_view_changed.connect(_on_garage_view_changed)
	_director.garage_siren_pulsed.connect(_on_garage_siren_pulsed)
	_director.garage_exited.connect(_on_garage_exited)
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
	if _perf_scaler != null:
		_perf_scaler.set_calibration_paused(_director.is_paused or _director.in_garage)
	if _hud != null:
		_hud.set_drive_mode(_director.drive_mode)
		_hud.set_drive_camera_mode(_director.drive_camera_mode)
	_sync_remote_ui()


func _setup_desktop_stream_and_ws_bridge() -> void:
	if OS.has_feature("web") or OS.has_feature("android"):
		return
	if "--smoke-exit" in OS.get_cmdline_user_args():
		return

	_stream_host_ctrl = StreamHostController.new()
	_stream_host_ctrl.name = "StreamHostController"
	add_child(_stream_host_ctrl)
	_stream_host_ctrl.initialize(_director, self)

	var args := StreamHostController.collect_all_cmdline_args()
	var want_ws := (
		_stream_host_ctrl.is_host_running()
		or StreamHostController.has_cli_flag("--host-stream", args)
		or StreamHostController.has_cli_flag("--ws-bridge", args)
	)
	var ws_port := _stream_host_ctrl.get_configured_ws_port()
	if want_ws and ws_port > 0:
		_ws_bridge_server = WsBridgeServer.new()
		_ws_bridge_server.name = "WsBridgeServer"
		add_child(_ws_bridge_server)
		_ws_bridge_server.bind_bridge(_web_bridge_ctrl.get_bridge(), _web_bridge_ctrl)
		_ws_bridge_server.start(ws_port)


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
	var saved_quality := _device_prefs.get_quality_mode("")
	if not saved_quality.is_empty():
		_director.set_quality_mode(saved_quality)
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
		_director.next_scene()
	if _hud != null and not _is_overlay_open():
		_hud.show_controls(PresentationHud.BTN_NEXT)


func _hotkey_presets() -> void:
	if _scene_picker != null and _scene_picker.is_open():
		_scene_picker.close()
	else:
		open_scene_picker()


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
	var picker_open: bool = _scene_picker != null and _scene_picker.is_open()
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
	if _scene_picker != null and _scene_picker.is_open():
		_scene_picker.close()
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
	if DisplayServer.get_name() != "headless":
		var win_sz: Vector2i = DisplayServer.window_get_size()
		if win_sz.x > 1 and win_sz.y > 1:
			return Vector2(float(win_sz.x), float(win_sz.y))
	var vp := get_viewport()
	if vp != null:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0:
			return sz
	return Vector2(1920.0, 1080.0)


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
	if _director.in_garage:
		var vstate := _director.get_garage_view_state()
		if _garage_showroom != null:
			_garage_showroom.update_showroom(
				visual_dt,
				_director.get_garage_spin_angle(),
				float(vstate.get("orbitYaw", 0.62))
			)
		if _car_renderer != null and not _garage_racers_buf.is_empty():
			if _garage_showroom != null:
				_car_renderer.position = _garage_showroom.get_car_slide_offset()
				_car_renderer.rotation.y = _garage_showroom.get_car_yaw_offset()
			var g_light := str(vstate.get("lightingMode", "day"))
			var g_lights := bool(vstate.get("lightsActive", true))
			_car_renderer.update_pack(
				_garage_racers_buf,
				visual_dt,
				_visual_elapsed,
				[],
				1.0,
				g_light,
				g_lights
			)
		return

	var scene := _director.active_scene
	var lighting_mode: String = scene.lighting_mode if scene != null else "day"
	var emergency_lights: bool = scene.emergency_lights_enabled if scene != null else true
	var sim_speed: float = scene.sim_speed if scene != null else SceneCatalogLoader.DEFAULT_SIM_SPEED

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

	if _finale_rig != null:
		_finale_rig.update_rig(visual_dt)

	if _free_body_bridge != null and _free_body_bridge.is_active():
		_free_body_bridge.sync_to_racers(_director.racers)

	if _particle_pool != null:
		_particle_pool.step(visual_dt)


func _on_scene_loaded(scene: SceneTypes.SceneData) -> void:
	_pause_visual_dirty = true
	_sync_pose_interpolation_policy()
	if _hud != null:
		_hud.set_show_info(scene, _director.is_paused)
	if _sound_engine != null and scene != null:
		_sound_engine.set_siren_mode(scene.siren_mode)
		_sound_engine.set_sound_pack(scene.sound_pack)
	_sync_perf_profiler_state()


func _on_course_built(course: SimTypes.TrackCourseData, racers: Array) -> void:
	_pause_visual_dirty = true
	var scene := _director.active_scene
	var physics_cfg: SceneTypes.PhysicsConfigData = scene.physics if scene != null else null
	var lighting_mode: String = scene.lighting_mode if scene != null else "day"
	var stage_id: String = scene.stage_id if (scene != null and not scene.stage_id.is_empty()) else SceneCatalogLoader.DEFAULT_STAGE_ID

	_ensure_environment_for_stage(stage_id)
	_sim_fx.refresh_emergency_siren_cache(racers)

	if _environment != null:
		_environment.setup_environment(course, lighting_mode, physics_cfg)
	if _track_renderer != null:
		_track_renderer.setup_course(course, physics_cfg, lighting_mode)
		_track_renderer.set_start_countdown_state(3, true)
	if _car_renderer != null:
		_car_renderer.setup_pack(racers, physics_cfg, lighting_mode)
	if _particle_pool != null:
		_particle_pool.clear()
	_rebuild_finale_rig_and_physics_bridge(course, scene, lighting_mode)
	if _hud != null and scene != null:
		_hud.set_show_info(scene, _director.is_paused)


func _rebuild_finale_rig_and_physics_bridge(
	course: SimTypes.TrackCourseData,
	scene: SceneTypes.SceneData,
	lighting_mode: String
) -> void:
	if _finale_rig != null:
		_finale_rig.teardown_rig()
		if _finale_rig.get_parent() == _world_root:
			_world_root.remove_child(_finale_rig)
		_finale_rig.queue_free()
		_finale_rig = null

	var ctrl: FinaleController = _director.get_active_finale_controller() if _director != null else null
	var finale_pad: LocationBlueprint.FinalePadSlot = _director.get_active_finale_pad() if _director != null else null
	var binding: String = _director.get_active_finale_binding() if _director != null else FinaleTypes.BINDING_NATIVE
	var finale_id: String = ctrl.get_id() if ctrl != null else (scene.finale_id if scene != null else FinaleControllerRegistry.DEFAULT_FINALE_ID)
	var finale_cfg: Dictionary = scene.finale_config if scene != null else {}

	if _finale_rig_registry != null and _world_root != null:
		_finale_rig = _finale_rig_registry.create_rig(finale_id)
		_finale_rig.name = "ActiveFinaleRig"
		_world_root.add_child(_finale_rig)
		_finale_rig.setup_rig(course, finale_pad, binding, finale_cfg, lighting_mode)
		if _active_quality_profile != null:
			_finale_rig.apply_quality_profile(_active_quality_profile)

	if _free_body_bridge != null:
		var env_needs_3d: bool = _environment != null and _environment.requires_3d_physics()
		var needs_3d_physics: bool = (ctrl != null and ctrl.uses_3d_physics()) or env_needs_3d
		_free_body_bridge.activate(finale_pad, needs_3d_physics)


func _on_lighting_changed(lighting_mode: String) -> void:
	var cfg: SceneTypes.PhysicsConfigData = _director.active_scene.physics if _director.active_scene != null else null
	_apply_live_visuals(cfg, lighting_mode)
	if _hud != null and _director.active_scene != null:
		_hud.set_show_info(_director.active_scene, _director.is_paused)


func _on_visuals_changed(physics_cfg: SceneTypes.PhysicsConfigData, lighting_mode: String) -> void:
	_apply_live_visuals(physics_cfg, lighting_mode)


func _apply_live_visuals(cfg: SceneTypes.PhysicsConfigData, lighting_mode: String) -> void:
	_pause_visual_dirty = true
	if _environment != null:
		_environment.apply_lighting(lighting_mode, cfg)
	if _track_renderer != null:
		_track_renderer.apply_visuals(cfg, lighting_mode)
	if _car_renderer != null:
		_car_renderer.apply_visuals(cfg, lighting_mode)


func _teardown_race_world() -> void:
	if _environment != null:
		_environment.teardown_environment()
		if _environment.get_parent() != null:
			_environment.get_parent().remove_child(_environment)
		_environment.queue_free()
		_environment = null
		_active_stage_id = ""
	if _track_renderer != null:
		_track_renderer.teardown()
	if _finale_rig != null:
		_finale_rig.teardown_rig()
		if _finale_rig.get_parent() != null:
			_finale_rig.get_parent().remove_child(_finale_rig)
		_finale_rig.queue_free()
		_finale_rig = null
	if _free_body_bridge != null:
		_free_body_bridge.activate(null, false)
	if _particle_pool != null:
		_particle_pool.clear()
	if _car_renderer != null:
		_car_renderer.teardown()
	if _sound_engine != null:
		_sound_engine.silence_continuous()


func _build_showroom_physics_cfg(lighting_mode: String) -> SceneTypes.PhysicsConfigData:
	var cfg := SceneTypes.PhysicsConfigData.new()
	cfg.lighting_mode = lighting_mode
	cfg.visual_sun_intensity = 0.92 if lighting_mode == "day" else 0.55
	cfg.visual_ambient_intensity = 1.05 if lighting_mode == "day" else 0.72
	cfg.visual_car_clearcoat = 0.85
	cfg.visual_car_metalness = 0.25
	cfg.visual_car_roughness = 0.24
	return cfg


func _on_garage_entered(_car: SimTypes.CarCustomizationData, view_state: Dictionary) -> void:
	if _perf_scaler != null:
		_perf_scaler.set_calibration_paused(true)
	_teardown_race_world()
	var lighting_mode := str(view_state.get("lightingMode", "day"))

	if _garage_showroom == null:
		_garage_showroom = GarageShowroom.new()
		_world_root.add_child(_garage_showroom)
	_garage_showroom.setup_showroom(lighting_mode, _active_quality_profile)

	_garage_racers_buf.clear()
	var r := _director.get_garage_racer()
	if r != null:
		_garage_racers_buf.append(r)

	if _car_renderer != null and not _garage_racers_buf.is_empty():
		_car_renderer.position = Vector3.ZERO
		_car_renderer.rotation = Vector3.ZERO
		var cfg := _build_showroom_physics_cfg(lighting_mode)
		_car_renderer.setup_pack(_garage_racers_buf, cfg, lighting_mode)
		_car_renderer.set_exact_window_tint(true, CarMaterials.DEFAULT_GLASS_TINT_COLOR)


func _on_garage_car_updated(_car: SimTypes.CarCustomizationData) -> void:
	_garage_racers_buf.clear()
	var r := _director.get_garage_racer()
	if r != null:
		_garage_racers_buf.append(r)
	if _car_renderer != null and not _garage_racers_buf.is_empty():
		var vstate := _director.get_garage_view_state()
		var lighting_mode := str(vstate.get("lightingMode", "day"))
		var cfg := _build_showroom_physics_cfg(lighting_mode)
		_car_renderer.setup_pack(_garage_racers_buf, cfg, lighting_mode)
		_car_renderer.set_exact_window_tint(true, CarMaterials.DEFAULT_GLASS_TINT_COLOR)


func _on_garage_view_changed(view_state: Dictionary) -> void:
	var lighting_mode := str(view_state.get("lightingMode", "day"))
	if _garage_showroom != null:
		_garage_showroom.apply_lighting(lighting_mode)
		var t_dir := str(view_state.get("transitionDir", "none"))
		var t_nonce := int(view_state.get("transitionNonce", 0))
		var g_yaw := float(view_state.get("orbitYaw", 0.62))
		if _garage_showroom.trigger_car_transition(t_dir, t_nonce, g_yaw) and _car_renderer != null:
			_car_renderer.position = _garage_showroom.get_car_slide_offset()
			_car_renderer.rotation.y = _garage_showroom.get_car_yaw_offset()
	if _car_renderer != null:
		var cfg := _build_showroom_physics_cfg(lighting_mode)
		_car_renderer.apply_visuals(cfg, lighting_mode)


func _on_garage_siren_pulsed(siren_kind: String) -> void:
	if _sound_engine != null:
		_sound_engine.unlock()
		_sound_engine.pulse_siren(siren_kind, 2.0)


func _on_garage_exited() -> void:
	if _perf_scaler != null and _director != null:
		_perf_scaler.set_calibration_paused(_director.is_paused)
	_garage_racers_buf.clear()
	if _garage_showroom != null:
		_garage_showroom.teardown_showroom()
		if _garage_showroom.get_parent() != null:
			_garage_showroom.get_parent().remove_child(_garage_showroom)
		_garage_showroom.queue_free()
		_garage_showroom = null
	if _car_renderer != null:
		_car_renderer.position = Vector3.ZERO
		_car_renderer.rotation = Vector3.ZERO
		_car_renderer.set_exact_window_tint(false)
		_car_renderer.teardown()
	if _sound_engine != null:
		_sound_engine.silence_continuous()


func _on_pack_nudged(kind: String) -> void:
	_sim_fx.handle_pack_nudged(kind, _director, _sound_engine, _particle_pool)


func _on_siren_changed(siren_mode: String, _lights_enabled: bool) -> void:
	if _sound_engine != null:
		_sound_engine.set_siren_mode(siren_mode)


func _on_siren_pulsed(duration_sec: float) -> void:
	if _sound_engine != null:
		var dominant := _sim_fx.get_dominant_siren_kind()
		var kind := dominant if dominant != "none" else "police"
		_sound_engine.pulse_siren(kind, duration_sec)


func _on_sound_pack_changed(sound_pack: String) -> void:
	if _sound_engine != null:
		_sound_engine.set_sound_pack(sound_pack)
	if _hud != null:
		_hud.set_sound_pack(sound_pack)


func _on_quality_mode_changed(quality_mode: String) -> void:
	if _perf_scaler != null:
		_perf_scaler.set_quality_mode(quality_mode)
	if not _embedded_mode and not _restoring_device_prefs and _device_prefs != null:
		if quality_mode == "auto":
			_device_prefs.clear_quality_mode()
		else:
			_device_prefs.save_quality_mode(quality_mode)
	_sync_perf_profiler_state()
	_web_bridge_ctrl.emit_state_changed()


func _on_pause_changed(paused: bool) -> void:
	_pause_visual_dirty = true
	if _perf_scaler != null and _director != null:
		_perf_scaler.set_calibration_paused(paused or _director.in_garage)
	if _sound_engine != null:
		_sound_engine.set_paused(paused)
	if _hud != null:
		_hud.set_paused(paused)


func _on_endless_chunks_changed() -> void:
	_pause_visual_dirty = true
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


func _on_remote_command_received(_cmd: SceneTypes.RemoteCommandData) -> void:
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
		_director.next_scene()


func _on_ui_scene_chosen(scene: SceneTypes.SceneData) -> void:
	if _director != null and scene != null:
		_director.load_scene(scene)
		_director.resume()


func _on_ui_mix_scene_combo() -> void:
	if _director == null:
		return
	var catalog := SceneCatalogLoader.load_catalog()
	var active := _director.active_scene
	var current_stage := active.stage_id if active != null else SceneCatalogLoader.DEFAULT_STAGE_ID
	var current_event := active.event_id if active != null else SceneCatalogLoader.DEFAULT_EVENT_ID
	var current_fin := active.finale_id if active != null else SceneCatalogLoader.DEFAULT_FINALE_ID

	var fin_pool: Array[SceneCatalogLoader.FinaleMeta] = []
	for fn in catalog.finales:
		if fn != null and fn.id != SceneCatalogLoader.NONE_FINALE_ID:
			fin_pool.append(fn)
	if fin_pool.is_empty():
		fin_pool = catalog.finales

	var event_idx: int = randi() % maxi(1, catalog.events.size())
	var next_event := catalog.events[event_idx] if not catalog.events.is_empty() else null

	var valid_stages: Array[SceneCatalogLoader.StageMeta] = []
	for st in catalog.stages:
		if st != null and (next_event == null or EnvelopeResolver.is_stage_allowed_for_event(st, next_event, catalog)):
			valid_stages.append(st)
	if valid_stages.is_empty():
		valid_stages = catalog.stages

	var stage_idx: int = randi() % maxi(1, valid_stages.size())
	var fin_idx: int = randi() % maxi(1, fin_pool.size())

	var next_stage := valid_stages[stage_idx] if not valid_stages.is_empty() else null
	var next_fin := fin_pool[fin_idx] if not fin_pool.is_empty() else null

	var next_stage_id := next_stage.id if next_stage != null else current_stage
	var next_event_id := next_event.id if next_event != null else current_event
	var next_fin_id := next_fin.id if next_fin != null else current_fin
	if next_event != null and next_event.topology == "endless":
		next_fin_id = SceneCatalogLoader.NONE_FINALE_ID
		next_fin = catalog.get_finale(next_fin_id)

	if next_stage_id == current_stage and next_event_id == current_event and next_fin_id == current_fin:
		if next_event != null and next_event.topology != "endless" and fin_pool.size() > 1:
			next_fin = fin_pool[(fin_idx + 1) % fin_pool.size()]
			next_fin_id = next_fin.id
		elif catalog.events.size() > 1:
			next_event = catalog.events[(event_idx + 1) % catalog.events.size()]
			next_event_id = next_event.id

	var rule_cfg: Dictionary = next_event.default_rule_config.duplicate(true) if next_event != null else {}
	var fin_cfg: Dictionary = next_fin.default_finale_config.duplicate(true) if next_fin != null else {}
	_director.set_scene_combo({
		"stageId": next_stage_id,
		"eventId": next_event_id,
		"finaleId": next_fin_id,
		"ruleConfig": rule_cfg,
		"finaleConfig": fin_cfg,
	})
	_director.resume()


func _on_ui_sound_pack_cycle() -> void:
	if _director != null:
		_director.cycle_sound_pack()


func _on_ui_drive_mode_toggle() -> void:
	if _director == null:
		return
	_native_input.clear_all(_director, _embedded_mode)
	_director.toggle_manual_drive()


func _on_ui_drive_camera_cycle() -> void:
	if _director == null or not _director.is_manual_driving():
		return
	_director.cycle_drive_camera_mode()


func _on_ui_perf_toggle() -> void:
	if _embedded_mode or _perf_profiler == null or not _is_perf_profiler_allowed():
		return
	_native_input.clear_all(_director, _embedded_mode)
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
	var scene_lbl: String = ""
	if _director != null and _director.active_scene != null:
		var s := _director.active_scene
		var active_cars: int = _director.racers.size() if not _director.racers.is_empty() else s.car_count
		scene_lbl = "%s (%dc %s)" % [s.name, active_cars, s.lighting_mode.capitalize()]
	var phys_hz: float = _director.get_physics_hz() if _director != null else 120.0
	_perf_profiler.sync_runtime_state(q_mode, prof, eff_scale, vp_size, scene_lbl, phys_hz, fps_cap)


func _on_scene_picker_closed() -> void:
	if _director != null and not _paused_before_scene_picker and _director.is_paused:
		_director.resume()
	_on_overlay_closed()


func _on_overlay_closed() -> void:
	if _embedded_mode:
		if _hud != null:
			_hud.visible = false
		return
	if _hud != null and not _is_overlay_open():
		_hud.visible = true
		if _hud.is_controls_visible():
			_hud.focus_button(_hud.get_focused_button_index())


func _on_drive_mode_changed(mode: String) -> void:
	if _hud != null:
		_hud.set_drive_mode(mode)
	if not _embedded_mode and not _restoring_device_prefs and _device_prefs != null:
		_device_prefs.save_drive_mode(mode)
	_web_bridge_ctrl.emit_state_changed()


func _on_drive_camera_mode_changed(cam_mode: String) -> void:
	_pause_visual_dirty = true
	if _hud != null:
		_hud.set_drive_camera_mode(cam_mode)
	if not _embedded_mode and not _restoring_device_prefs and _device_prefs != null:
		_device_prefs.save_drive_camera_mode(cam_mode)
	_web_bridge_ctrl.emit_state_changed()


func _on_camera_mode_changed(_mode: String) -> void:
	_pause_visual_dirty = true


func _on_director_remote_state_updated(_room_state: SceneTypes.RemoteRoomStateData) -> void:
	_sync_pose_interpolation_policy()
	_web_bridge_ctrl.emit_state_changed()


func _on_round_finished(snapshot: SimTypes.RaceSnapshotData) -> void:
	_web_bridge_ctrl.emit_round_finished(snapshot)
