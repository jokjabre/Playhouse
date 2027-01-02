extends Node3D
## Playhouse TV Godot 4.4 main scene controller.
## Coordinates ShowDirector, EnvironmentRegistry, TrackChunkRenderer, CarMeshBuilder,
## ParticlePool, SoundEngine, RemoteReceiver, TvPerfScaler, unified HostUiShell, and
## delegates shader warmup, native drive input, and sim-event FX.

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
var _host_shell: HostUiShell = null
var _toybox_deck: ToyboxDeck = null
var _studio_drawer: DesignStudioDrawer = null
var _garage_overlay: GarageUiOverlay = null
var _settings_modal: SettingsModalOverlay = null
var _perf_profiler: PerfProfilerOverlay = null

var _library_store: UserLibraryStore = null
var _community_scenes: CommunityScenesClient = null
var _community_packs: CommunityPacksClient = null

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
var _respawn_viz: RespawnVisualizerController = null
var _stream_host_ctrl: StreamHostController = null
var _viewport_recorder: ViewportRecorderController = null
var _thumbnail_capturer: SceneThumbnailCapturer = null
var _lab_mode: LabModeController = null
var _boot_lab_request: Dictionary = {}
var _boot_in_lab: bool = false

var _visual_elapsed: float = 0.0
var _was_paused: bool = false
var _pause_visual_dirty: bool = true
var _hud_telemetry_timer: float = 0.0
var _hud_telemetry_buf: Dictionary = {}
var _hud_group_status_buf: Dictionary = {}
var _occlusion_targets_buf: PackedVector3Array = PackedVector3Array()
var _last_back_press_sec: float = -100.0
var _phone_connected: bool = false
var _restoring_device_prefs: bool = false
var _active_stage_id: String = SceneCatalogLoader.DEFAULT_STAGE_ID
var _active_quality_profile: RenderQualityProfile = null

var _hotkey_handlers: Dictionary[String, Callable] = {}


func _ready() -> void:
	var is_smoke: bool = "--smoke-exit" in OS.get_cmdline_user_args()
	if not is_smoke and LabPresets.should_boot_lab_mode():
		_boot_in_lab = true
		_boot_lab_request = LabPresets.parse_launch_request()

	PhysicsServer3D.set_active(false)
	PhysicsServer2D.set_active(false)
	_setup_world_nodes()
	_setup_audio_and_scaler()
	_setup_ui_nodes()
	_setup_remote_and_director()
	_setup_desktop_stream_host()
	_setup_viewport_recorder()
	_setup_thumbnail_capturer()
	_bind_host_ui_runtime()
	_setup_hotkey_handlers()

	if _perf_scaler != null:
		_apply_quality_profile(_perf_scaler.get_quality_profile())

	if _boot_in_lab:
		_enter_lab_mode(_boot_lab_request, false)

	if not is_smoke:
		_shader_warmup.start(_camera)

	if is_smoke:
		get_tree().quit(0)


func _exit_tree() -> void:
	SceneThumbnailCache.clear_cache()



func _process(delta: float) -> void:
	if _director == null:
		return

	_shader_warmup.step()
	var in_lab: bool = _is_lab_mode_active()
	if not in_lab:
		_native_input.update_drive_input(_director, _host_shell, false, _is_overlay_open())

	var profiling: bool = _perf_profiler != null and _perf_profiler.is_profiler_enabled()
	# Clamp visual/sim step to 50ms so OS/GC pauses never cause multi-frame jumps or physics spirals.
	var frame_dt: float = minf(maxf(0.0, delta), 0.05)
	var aspect: float = _compute_viewport_aspect()

	var t0_us: int = Time.get_ticks_usec() if profiling else 0
	var pose: CameraModes.CameraPose = _lab_mode.step_frame(frame_dt, aspect) if in_lab else _director.step(frame_dt, aspect)
	_apply_camera_pose(pose)
	var t1_us: int = Time.get_ticks_usec() if profiling else 0

	var paused: bool = _director.is_paused
	var scale_mult: float = clampf(_director.lab_time_scale, 0.1, 2.5) if in_lab else 1.0
	var visual_dt: float = 0.0 if paused else frame_dt * scale_mult
	_visual_elapsed += visual_dt

	var entering_pause: bool = paused and not _was_paused
	_was_paused = paused
	if not paused or _director.in_garage or entering_pause or _pause_visual_dirty:
		_pause_visual_dirty = false
		_update_visual_world(visual_dt, pose)
	var t2_us: int = Time.get_ticks_usec() if profiling else 0

	if not paused:
		_sim_fx.process_simulation_events(visual_dt, _director, _sound_engine, _particle_pool, _environment, _track_renderer)
	if not paused or entering_pause:
		_sim_fx.update_audio_continuous(visual_dt, _director, _sound_engine)
	if profiling:
		var sim_ms: float = float(t1_us - t0_us) * 0.001
		var vis_ms: float = float(t2_us - t1_us) * 0.001
		var substeps: int = _director.get_last_sub_steps_run()
		var t3_us: int = Time.get_ticks_usec()
		_perf_profiler.record_frame_sample(
			delta * 1000.0,
			sim_ms,
			vis_ms,
			float(t3_us - t2_us) * 0.001,
			substeps,
			delta
		)
	if _host_shell != null and not in_lab:
		_host_shell.step_idle(delta)
		if not _director.in_garage:
			_hud_telemetry_timer += maxf(0.0, delta)
			if _hud_telemetry_timer >= 0.25:
				_hud_telemetry_timer = fmod(_hud_telemetry_timer, 0.25)
				_director.populate_hud_telemetry(_hud_telemetry_buf, _hud_group_status_buf)
				_host_shell.update_telemetry(_hud_telemetry_buf)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_action()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_native_input.clear_all(_director, false)


func _mark_input_handled() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _input(event: InputEvent) -> void:
	if event == null:
		return

	if _is_lab_mode_active() and _lab_mode.handle_input(event):
		_mark_input_handled()
		return

	if not event.is_pressed() or event.is_echo():
		return

	if _sound_engine != null:
		_sound_engine.unlock()

	if event is InputEventKey and (event as InputEventKey).keycode == KEY_F9:
		if not _is_text_input_focused() and (_director == null or not _director.in_garage):
			_toggle_lab_mode()
			_mark_input_handled()
			return

	if event is InputEventKey and (event as InputEventKey).keycode == KEY_F11:
		var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
		var is_fs: bool = (
			mode == DisplayServer.WINDOW_MODE_FULLSCREEN
			or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		)
		DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN
		)
		_mark_input_handled()
		return

	if _is_lab_mode_active():
		return

	if event.is_action("ui_cancel"):
		_native_input.clear_all(_director, false)
		_handle_back_action()
		_mark_input_handled()
		return

	if event is InputEventKey and _is_text_input_focused():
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

	if _is_dpad_wake_action(event) and _host_shell != null:
		var play_hud := _host_shell.get_play_hud()
		if play_hud == null:
			return
		if not play_hud.are_controls_visible():
			if (
				_director != null
				and not _director.is_paused
				and _director.is_manual_driving()
				and (event.is_action("ui_left") or event.is_action("ui_right"))
			):
				_mark_input_handled()
				return
			_native_input.clear_all(_director, false)
			_host_shell.wake_hud()
			play_hud.focus_primary_button()
			_mark_input_handled()
		elif event.is_action("ui_up") or event.is_action("ui_down"):
			var vp := get_viewport()
			var owner := vp.gui_get_focus_owner() if vp != null else null
			if owner == null or not play_hud.is_ancestor_of(owner):
				_host_shell.wake_hud()
				play_hud.focus_primary_button()
				_mark_input_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event == null:
		return
	if _is_lab_mode_active():
		if _lab_mode.handle_unhandled_input(event):
			_mark_input_handled()
		return
	if _is_overlay_open():
		return

	if event is InputEventScreenTouch:
		_native_input.handle_screen_touch(
			event as InputEventScreenTouch,
			_director,
			_host_shell,
			_sound_engine,
			_get_viewport_size_safe(),
			get_viewport(),
			false,
			_is_overlay_open()
		)
		return

	if event is InputEventScreenDrag:
		_native_input.handle_screen_drag(
			event as InputEventScreenDrag,
			_director,
			_host_shell,
			_get_viewport_size_safe(),
			get_viewport(),
			false,
			_is_overlay_open()
		)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if not (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT):
			return
		if _sound_engine != null:
			_sound_engine.unlock()
		if _host_shell != null and _host_shell.get_play_hud() != null:
			_native_input.clear_all(_director, false)
			if _host_shell.is_clean_mode():
				_host_shell.set_clean_mode(false)
			else:
				var play_hud := _host_shell.get_play_hud()
				if play_hud.are_controls_visible():
					play_hud.set_controls_visible(false)
				else:
					_host_shell.wake_hud()
			_mark_input_handled()


func get_show_director() -> ShowDirector:
	return _director


func get_track_renderer() -> TrackChunkRenderer:
	return _track_renderer


func get_car_renderer() -> CarMeshBuilder:
	return _car_renderer


func get_environment_provider() -> EnvironmentProvider:
	return _environment


func get_host_ui_shell() -> HostUiShell:
	return _host_shell


func get_library_store() -> UserLibraryStore:
	return _library_store


func get_community_scenes() -> CommunityScenesClient:
	return _community_scenes


func get_community_packs() -> CommunityPacksClient:
	return _community_packs


func get_perf_scaler() -> TvPerfScaler:
	return _perf_scaler


func get_perf_profiler() -> PerfProfilerOverlay:
	return _perf_profiler


func get_stream_host_controller() -> StreamHostController:
	return _stream_host_ctrl


func get_viewport_recorder() -> ViewportRecorderController:
	return _viewport_recorder


func get_thumbnail_capturer() -> SceneThumbnailCapturer:
	return _thumbnail_capturer


func get_update_checker() -> UpdateChecker:
	return _update_checker


func get_build_features() -> BuildFeatures:
	return _build_features


func get_device_prefs() -> DevicePrefs:
	return _device_prefs


func set_device_prefs(prefs: DevicePrefs, apply_saved: bool = true) -> void:
	_device_prefs = prefs if prefs != null else DevicePrefs.for_runtime()
	if _host_shell != null:
		_bind_host_ui_runtime()
	if apply_saved:
		_restore_device_preferences()


func apply_build_features(features: BuildFeatures) -> void:
	_build_features = features if features != null else BuildFeatures.from_runtime()
	if not _is_perf_profiler_allowed() and _perf_profiler != null and _perf_profiler.is_profiler_enabled():
		_perf_profiler.disable_profiler(true)
	if _host_shell != null and _director != null:
		_bind_host_ui_runtime()
	elif _settings_modal != null:
		_settings_modal.refresh()


func _is_perf_profiler_allowed() -> bool:
	return _build_features != null and _build_features.is_enabled(BuildFeatures.PERF_PROFILER)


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
		_sim_fx.process_simulation_events(visual_dt, _director, _sound_engine, _particle_pool, _environment, _track_renderer)


func set_lighting_for_preview(mode: String) -> void:
	if _director != null:
		_director.set_lighting_mode(mode)


func load_scene_by_id(scene_id: String) -> bool:
	if _director == null:
		return false
	var target := _resolve_scene_by_id(scene_id)
	if target == null:
		return false
	_director.load_scene(target)
	return true


func _resolve_scene_by_id(scene_id: String) -> SceneTypes.SceneData:
	var clean_id := scene_id.strip_edges()
	if clean_id.is_empty():
		return null
	if _library_store != null:
		var user_scene := _library_store.get_user_scene(clean_id)
		if user_scene != null:
			return user_scene
	var catalog := _director.builtin_catalog if (_director != null and _director.builtin_catalog != null) else SceneLoader.load_catalog()
	if catalog != null:
		for s in catalog.builtin_scenes:
			if s != null and s.id == clean_id:
				return s
	return null


func _can_check_for_updates() -> bool:
	if _update_checker == null or OS.has_feature("web"):
		return false
	if "--smoke-exit" in OS.get_cmdline_user_args():
		return false
	if _update_checker.transport == _http_transport:
		return is_inside_tree() and not _boot_in_lab
	return _update_checker.transport != null and _update_checker.transport.is_available() and not _boot_in_lab


func _is_lab_mode_active() -> bool:
	return _lab_mode != null and _lab_mode.is_lab_active()


func _ensure_lab_mode_controller() -> LabModeController:
	if _lab_mode != null:
		return _lab_mode
	_lab_mode = LabModeController.new()
	_lab_mode.name = "LabModeController"
	_lab_mode.exit_lab_requested.connect(_exit_lab_mode)
	add_child(_lab_mode)
	_lab_mode.bind_host(_director, _camera, _world_root, _ui_layer, _host_shell, _viewport_recorder)
	return _lab_mode


func _enter_lab_mode(boot_request: Dictionary = {}, preserve_current_run: bool = false) -> void:
	if _director == null:
		return
	var ctrl := _ensure_lab_mode_controller()
	_native_input.clear_all(_director, false)
	ctrl.enter_lab(boot_request, preserve_current_run)


func _exit_lab_mode() -> void:
	if _lab_mode == null or not _lab_mode.is_lab_active():
		return
	_lab_mode.exit_lab()
	if _boot_in_lab:
		_boot_in_lab = false
		if _director != null and _remote_receiver != null:
			_director.attach_remote_receiver(_remote_receiver)
	_pause_visual_dirty = true


func _toggle_lab_mode() -> void:
	if _is_lab_mode_active():
		_exit_lab_mode()
	else:
		_enter_lab_mode({}, true)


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
	if _device_prefs != null:
		_device_prefs.save_quality_mode(tier)
	if _director != null and _director.quality_mode != tier:
		_director.set_quality_mode(tier)
	_sync_perf_profiler_state()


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
	_ui_layer.name = "HostUiLayer"
	_ui_layer.layer = 10
	add_child(_ui_layer)

	_host_shell = HostUiShell.new()
	_host_shell.set_external_idle_driven(true)
	_ui_layer.add_child(_host_shell)

	_toybox_deck = ToyboxDeck.new()
	_toybox_deck.open_studio_requested.connect(_on_deck_open_studio_requested)
	_toybox_deck.open_garage_requested.connect(_on_deck_open_garage_requested)
	_toybox_deck.surprise_mix_requested.connect(_on_ui_mix_scene_combo)
	_toybox_deck.toast_requested.connect(_on_ui_toast_requested)
	_host_shell.mount_surface_panel(HostUiShell.SURFACE_TOYBOX_DECK, _toybox_deck)

	_studio_drawer = DesignStudioDrawer.new()
	_studio_drawer.toast_requested.connect(_on_ui_toast_requested)
	_host_shell.mount_surface_panel(HostUiShell.SURFACE_DESIGN_STUDIO, _studio_drawer)

	_garage_overlay = GarageUiOverlay.new()
	_garage_overlay.toast_requested.connect(_on_ui_toast_requested)
	_host_shell.mount_surface_panel(HostUiShell.SURFACE_GARAGE, _garage_overlay)

	_settings_modal = SettingsModalOverlay.new()
	_host_shell.mount_surface_panel(HostUiShell.SURFACE_SETTINGS, _settings_modal)

	_perf_profiler = PerfProfilerOverlay.new()
	_perf_profiler.diagnostic_scale_changed.connect(_on_perf_diagnostic_scale_changed)
	_perf_profiler.quality_mode_selected.connect(_on_perf_quality_mode_selected)
	_perf_profiler.fps_cap_selected.connect(_on_perf_fps_cap_selected)
	_perf_profiler.profiler_disabled.connect(_on_perf_profiler_disabled)
	_perf_profiler.controls_bar_closed.connect(_on_perf_controls_bar_closed)
	_ui_layer.add_child(_perf_profiler)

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
		_update_checker.check_for_updates.call_deferred()

	_library_store = UserLibraryStore.for_runtime()
	_community_scenes = CommunityScenesClient.for_runtime(_firebase_client)
	_community_packs = CommunityPacksClient.for_runtime(_firebase_client)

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
	_director.mix_state_changed.connect(_on_mix_state_changed)
	_director.replay_pin_changed.connect(_on_replay_pin_changed)
	_director.set_user_packs_provider(Callable(_library_store, &"list_car_packs"))

	if _device_prefs == null:
		_device_prefs = DevicePrefs.for_runtime()
	_director.auto_loop_rounds = true
	_director.use_drive_camera = true
	if _perf_scaler != null and _perf_scaler.get_quality_profile() != null:
		_director.set_max_active_cars(_perf_scaler.get_quality_profile().max_active_cars)

	var saved_recipe: Dictionary = _device_prefs.get_mix_recipe() if not _boot_in_lab else {}
	var initial_scene: SceneTypes.SceneData = null
	if not _boot_in_lab and saved_recipe.is_empty():
		initial_scene = _resolve_scene_by_id(_device_prefs.get_last_scene_id(""))
	_restoring_device_prefs = true
	_director.initialize(initial_scene, null if _boot_in_lab else _remote_receiver)
	_restoring_device_prefs = false

	if not _boot_in_lab:
		_restore_device_preferences()
	if _perf_scaler != null:
		_perf_scaler.set_calibration_paused(_director.is_paused or _director.in_garage)


func _setup_desktop_stream_host() -> void:
	if OS.has_feature("web") or OS.has_feature("android"):
		return
	if "--smoke-exit" in OS.get_cmdline_user_args():
		return

	_stream_host_ctrl = StreamHostController.new()
	_stream_host_ctrl.name = "StreamHostController"
	add_child(_stream_host_ctrl)
	_stream_host_ctrl.initialize(_director, self, _remote_receiver)
	_stream_host_ctrl.stats_updated.connect(_on_stream_stats_updated)

	if _device_prefs != null:
		var saved_preset := _device_prefs.get_stream_preset("")
		if not saved_preset.is_empty():
			_stream_host_ctrl.set_preset(saved_preset)


func _setup_viewport_recorder() -> void:
	if "--smoke-exit" in OS.get_cmdline_user_args():
		return
	_viewport_recorder = ViewportRecorderController.new()
	_viewport_recorder.name = "ViewportRecorderController"
	add_child(_viewport_recorder)


func _setup_thumbnail_capturer() -> void:
	_thumbnail_capturer = SceneThumbnailCapturer.new()
	_thumbnail_capturer.name = "SceneThumbnailCapturer"
	add_child(_thumbnail_capturer)
	_thumbnail_capturer.bind_scene_runtime(
		self,
		_director,
		_camera,
		_environment,
		_car_renderer,
		_host_shell
	)


func _bind_host_ui_runtime() -> void:
	if _host_shell == null:
		return
	_host_shell.bind_runtime({
		"director": _director,
		"sound_engine": _sound_engine,
		"library_store": _library_store,
		"device_prefs": _device_prefs,
		"community_scenes": _community_scenes,
		"community_packs": _community_packs,
		"perf_scaler": _perf_scaler,
		"perf_profiler": _perf_profiler,
		"remote_receiver": _remote_receiver,
		"update_checker": _update_checker,
		"stream_host_ctrl": _stream_host_ctrl,
		"viewport_recorder": _viewport_recorder,
		"thumbnail_capturer": _thumbnail_capturer,
		"build_features": _build_features,
	})
	_sync_remote_ui()
	_sync_stream_ui()


func _restore_device_preferences() -> void:
	if _director == null or _device_prefs == null:
		return
	_restoring_device_prefs = true

	var saved_broadcast_cam := _device_prefs.get_camera_mode("")
	if not saved_broadcast_cam.is_empty():
		_director.set_camera_mode(saved_broadcast_cam)

	var saved_recipe: Dictionary = _device_prefs.get_mix_recipe()
	var saved_pinned: bool = _device_prefs.get_replay_pinned(false)
	if not saved_recipe.is_empty():
		_director.restore_mix_recipe(saved_recipe, saved_pinned)
	else:
		var last_scene_id := _device_prefs.get_last_scene_id("")
		if not last_scene_id.is_empty() and (_director.active_scene == null or _director.active_scene.id != last_scene_id):
			load_scene_by_id(last_scene_id)
		_director.set_replay_pinned(saved_pinned)

	var saved_drive_mode := _device_prefs.get_drive_mode("")
	if not saved_drive_mode.is_empty():
		_director.set_drive_mode(saved_drive_mode)
	var saved_cam_mode := _device_prefs.get_drive_camera_mode("")
	if not saved_cam_mode.is_empty():
		_director.set_drive_camera_mode(saved_cam_mode)
	var saved_respawn_style := _device_prefs.get_respawn_style("")
	if not saved_respawn_style.is_empty():
		_director.set_respawn_style(saved_respawn_style)
	var saved_quality := _device_prefs.get_quality_mode("")
	if not saved_quality.is_empty():
		_director.set_quality_mode(saved_quality)

	if _perf_scaler != null:
		_perf_scaler.set_fps_cap(_device_prefs.get_fps_cap(TvPerfScaler.FPS_CAP_60))

	var cur_variety: bool = _director.active_scene.auto_variety if _director.active_scene != null else false
	_director.set_auto_variety(_device_prefs.get_auto_variety(cur_variety))

	if _sound_engine != null:
		_sound_engine.set_muted(_device_prefs.get_audio_muted(false))

	if _stream_host_ctrl != null:
		var saved_preset := _device_prefs.get_stream_preset("")
		if not saved_preset.is_empty():
			_stream_host_ctrl.set_preset(saved_preset)

	if _viewport_recorder != null:
		_viewport_recorder.set_format(_device_prefs.get_recording_format("mp4"))
		_viewport_recorder.set_framing(_device_prefs.get_viewport_framing("fill"))
		_viewport_recorder.set_save_dir(_device_prefs.get_recording_save_dir(""))

	if _host_shell != null:
		_host_shell.notify_design_studio_enabled_changed(_device_prefs.get_design_studio_enabled(false))
		_host_shell.notify_prefs_changed()
	if _settings_modal != null:
		_settings_modal.refresh()

	_restoring_device_prefs = false


func _setup_hotkey_handlers() -> void:
	_hotkey_handlers = {
		"tv_pause": Callable(self, &"_hotkey_pause"),
		"tv_next": Callable(self, &"_hotkey_next"),
		"tv_presets": Callable(self, &"_hotkey_presets"),
		"tv_qr": Callable(self, &"_hotkey_qr"),
		"tv_perf": Callable(self, &"_hotkey_perf"),
		"tv_record": Callable(self, &"_hotkey_record"),
		"tv_clean_mode": Callable(self, &"_hotkey_clean_mode"),
	}


func _hotkey_pause() -> void:
	if _director != null:
		_director.toggle_play()
	if _host_shell != null and not _is_overlay_open():
		_host_shell.wake_hud()
		if _host_shell.get_play_hud() != null:
			_host_shell.get_play_hud().focus_primary_button()


func _hotkey_next() -> void:
	if _director != null:
		_director.next_scene()
	if _host_shell != null and not _is_overlay_open():
		_host_shell.wake_hud()


func _hotkey_presets() -> void:
	if _host_shell == null:
		return
	if _host_shell.get_active_surface() == HostUiShell.SURFACE_TOYBOX_DECK:
		_host_shell.close_surface()
	else:
		_native_input.clear_all(_director, false)
		_host_shell.open_surface(HostUiShell.SURFACE_TOYBOX_DECK)


func _hotkey_qr() -> void:
	if _host_shell == null:
		return
	if (
		_host_shell.get_active_surface() == HostUiShell.SURFACE_SETTINGS
		and _settings_modal != null
		and _settings_modal.get_active_tab_id() == SettingsModalOverlay.TAB_STREAMING
	):
		_host_shell.close_surface()
	else:
		_native_input.clear_all(_director, false)
		_host_shell.open_surface(HostUiShell.SURFACE_SETTINGS, {"tab": "streaming"})
		if _can_check_for_updates():
			_update_checker.check_for_updates()


func _hotkey_perf() -> void:
	if _perf_profiler == null or not _is_perf_profiler_allowed():
		return
	if _perf_profiler.is_controls_open():
		_perf_profiler.disable_profiler(true)
	else:
		_on_ui_perf_toggle()


func _hotkey_record() -> void:
	if _viewport_recorder == null or not _viewport_recorder.is_supported():
		return
	var scene_name: String = "playhouse"
	if _director != null and _director.active_scene != null and not _director.active_scene.name.is_empty():
		scene_name = _director.active_scene.name
	_viewport_recorder.toggle_recording(scene_name)


func _hotkey_clean_mode() -> void:
	if _host_shell == null or _is_overlay_open():
		return
	_host_shell.toggle_clean_mode()


func _is_text_input_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var owner := vp.gui_get_focus_owner()
	return owner is LineEdit or owner is TextEdit


func _is_overlay_open() -> bool:
	var modal_open: bool = _host_shell != null and _host_shell.is_modal_open()
	var perf_controls_open: bool = _perf_profiler != null and _perf_profiler.is_controls_open()
	return modal_open or perf_controls_open


func _is_dpad_wake_action(event: InputEvent) -> bool:
	return (
		event.is_action("ui_up")
		or event.is_action("ui_down")
		or event.is_action("ui_left")
		or event.is_action("ui_right")
		or event.is_action("ui_accept")
	)


func _handle_back_action() -> void:
	if _perf_profiler != null and _perf_profiler.is_controls_open():
		_perf_profiler.set_controls_open(false)
		_last_back_press_sec = -100.0
		return
	if _host_shell != null and _host_shell.handle_back():
		_last_back_press_sec = -100.0
		return

	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	if (now_sec - _last_back_press_sec) <= DOUBLE_BACK_EXIT_SEC:
		get_tree().quit(0)
		return

	_last_back_press_sec = now_sec
	if _host_shell != null:
		_host_shell.show_toast("Press Back again to exit", ToyboxTheme.ACCENT_SUN)


func _compute_viewport_aspect() -> float:
	var vp := get_viewport()
	if vp == null:
		return 16.0 / 9.0
	var sz: Vector2 = vp.get_visible_rect().size
	if not OS.has_feature("web") and _viewport_recorder != null:
		return ViewportRecorderController.compute_framed_aspect(sz, _viewport_recorder.get_framing())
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
		_occlusion_targets_buf.clear()
		_occlusion_targets_buf.append(pose.look_at)
		for r in _director.racers:
			if r == null or r.hidden_for_respawn or r.waiting_to_start or r.in_ocean or r.in_water or r.respawning or r.eliminated:
				continue
			var car_c: Vector3 = r.pos + Vector3(0.0, 0.35, 0.0)
			_occlusion_targets_buf.append(car_c)
			_occlusion_targets_buf.append(car_c + r.forward * 6.0)
		_environment.update_camera_occlusion_targets(visual_dt, pose.position, pose.look_at, _occlusion_targets_buf)

	if _track_renderer != null:
		_track_renderer.update_visuals(visual_dt, sim_speed, _director.race_time)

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

	if _respawn_viz == null and _world_root != null:
		_respawn_viz = RespawnVisualizerController.new()
		_world_root.add_child(_respawn_viz)
	if _respawn_viz != null:
		_respawn_viz.update(_director.racers, _director.respawn_style, visual_dt)


func _on_scene_loaded(scene: SceneTypes.SceneData) -> void:
	_pause_visual_dirty = true
	_sync_pose_interpolation_policy()
	if not _restoring_device_prefs and _device_prefs != null and scene != null and not scene.id.is_empty():
		_device_prefs.set_last_scene_id(scene.id)
	if _host_shell != null:
		_host_shell.refresh_hud()
	if _sound_engine != null and scene != null:
		_sound_engine.set_siren_mode(scene.siren_mode)
		_sound_engine.set_sound_pack(scene.sound_pack)
	_sync_perf_profiler_state()


func _on_course_built(course: SimTypes.TrackCourseData, racers: Array) -> void:
	_pause_visual_dirty = true
	var scene := _director.active_scene
	var physics_cfg: SceneTypes.PhysicsConfigData = scene.physics if scene != null else null
	var visuals_cfg: SceneTypes.VisualsConfigData = scene.visuals if scene != null else null
	var track_cfg: Dictionary = scene.track_config if scene != null else {}
	var lighting_mode: String = scene.lighting_mode if scene != null else "day"
	var stage_id: String = scene.stage_id if (scene != null and not scene.stage_id.is_empty()) else SceneCatalogLoader.DEFAULT_STAGE_ID
	var car_width_m: float = course.car_width_meters if course != null else (scene.car_width_meters if scene != null else TrackGeometry.BASE_CAR_WIDTH_M)
	var active_bp: LocationBlueprint.LocationSpatialBlueprint = _director.get_active_blueprint() if _director != null else null
	var ctrl: FinaleController = _director.get_active_finale_controller() if _director != null else null
	var binding: String = _director.get_active_finale_binding() if _director != null else FinaleTypes.BINDING_NATIVE
	var endcap: FinaleTypes.FinaleEndcapSpec = ctrl.get_endcap_spec(binding) if ctrl != null else null

	_ensure_environment_for_stage(stage_id)
	_sim_fx.refresh_emergency_siren_cache(racers)

	if _environment != null:
		_environment.setup_environment(course, lighting_mode, visuals_cfg)
	if _track_renderer != null:
		_track_renderer.setup_course(course, visuals_cfg, track_cfg, physics_cfg, lighting_mode, active_bp, false, endcap)
		var sb := _director.sandbox_overrides
		var skip_cd: bool = sb != null and (sb.start_speed >= 0.0 or sb.roster_preset != "scene")
		_track_renderer.set_start_countdown_state(0 if skip_cd else 3, not skip_cd)
	if _car_renderer != null:
		_car_renderer.setup_pack(racers, visuals_cfg, lighting_mode, car_width_m)
	if _particle_pool != null:
		_particle_pool.clear()
	_rebuild_finale_rig_and_physics_bridge(course, scene, lighting_mode)
	if _is_lab_mode_active():
		_lab_mode.on_course_built()
	elif _host_shell != null:
		_host_shell.refresh_hud()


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
	var vis: SceneTypes.VisualsConfigData = _director.active_scene.visuals if _director.active_scene != null else null
	var track_cfg: Dictionary = _director.active_scene.track_config if _director.active_scene != null else {}
	_apply_live_visuals(vis, track_cfg, lighting_mode)
	if _host_shell != null:
		_host_shell.refresh_hud()


func _on_visuals_changed(
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary,
	lighting_mode: String
) -> void:
	_apply_live_visuals(visuals, track_config, lighting_mode)


func _apply_live_visuals(
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary,
	lighting_mode: String
) -> void:
	_pause_visual_dirty = true
	var physics_cfg: SceneTypes.PhysicsConfigData = _director.active_scene.physics if (_director != null and _director.active_scene != null) else null
	if _environment != null:
		_environment.apply_lighting(lighting_mode, visuals)
	if _track_renderer != null:
		_track_renderer.apply_visuals(visuals, track_config, lighting_mode, physics_cfg)
	if _car_renderer != null:
		_car_renderer.apply_visuals(visuals, lighting_mode)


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


func _build_showroom_visuals(lighting_mode: String) -> SceneTypes.VisualsConfigData:
	var vis := SceneTypes.VisualsConfigData.new()
	vis.sun_intensity = 0.92 if lighting_mode == "day" else 0.55
	vis.ambient_intensity = 1.05 if lighting_mode == "day" else 0.72
	vis.car_clearcoat = 0.85
	vis.car_metalness = 0.25
	vis.car_roughness = 0.24
	return vis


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
		var vis := _build_showroom_visuals(lighting_mode)
		_car_renderer.setup_pack(_garage_racers_buf, vis, lighting_mode, TrackGeometry.BASE_CAR_WIDTH_M)
		_car_renderer.set_exact_window_tint(true, CarMaterials.DEFAULT_GLASS_TINT_COLOR)


func _on_garage_car_updated(_car: SimTypes.CarCustomizationData) -> void:
	_garage_racers_buf.clear()
	var r := _director.get_garage_racer()
	if r != null:
		_garage_racers_buf.append(r)
	if _car_renderer != null and not _garage_racers_buf.is_empty():
		var vstate := _director.get_garage_view_state()
		var lighting_mode := str(vstate.get("lightingMode", "day"))
		var vis := _build_showroom_visuals(lighting_mode)
		_car_renderer.setup_pack(_garage_racers_buf, vis, lighting_mode, TrackGeometry.BASE_CAR_WIDTH_M)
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
		var vis := _build_showroom_visuals(lighting_mode)
		_car_renderer.apply_visuals(vis, lighting_mode)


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


func _on_quality_mode_changed(quality_mode: String) -> void:
	if _perf_scaler != null:
		_perf_scaler.set_quality_mode(quality_mode)
	if not _restoring_device_prefs and _device_prefs != null:
		if quality_mode == "auto":
			_device_prefs.clear_quality_mode()
		else:
			_device_prefs.save_quality_mode(quality_mode)
	_sync_perf_profiler_state()


func _on_pause_changed(paused: bool) -> void:
	_pause_visual_dirty = true
	if _perf_scaler != null and _director != null:
		_perf_scaler.set_calibration_paused(paused or _director.in_garage)
	if _sound_engine != null:
		_sound_engine.set_paused(paused)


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
	if _remote_receiver == null or _host_shell == null:
		return
	var is_conn: bool = _remote_receiver.status == RemoteReceiver.STATUS_CONNECTED or _phone_connected
	_host_shell.set_remote_status(is_conn, _remote_receiver.room_code)


func _sync_stream_ui() -> void:
	if _host_shell == null:
		return
	if _stream_host_ctrl == null:
		_host_shell.set_stream_status(false, "", false)
		return
	var stats := _stream_host_ctrl.get_stats()
	var text := StreamHostController.format_status_pill(
		stats,
		_stream_host_ctrl.get_http_port(),
		_stream_host_ctrl.get_lan_ip(),
		_stream_host_ctrl.is_headless_host_mode()
	)
	_on_stream_stats_updated(stats, text)


func _on_stream_stats_updated(stats: Dictionary, summary_text: String) -> void:
	if _host_shell == null:
		return
	var running := _stream_host_ctrl != null and _stream_host_ctrl.is_host_running()
	var connected := bool(stats.get("connected", false))
	_host_shell.set_stream_status(
		StreamHostController.is_extension_available(),
		summary_text,
		running or connected
	)


func _on_update_available(info: UpdateChecker.UpdateInfo) -> void:
	if info == null or not info.available:
		return
	if _settings_modal != null and _settings_modal.visible:
		_settings_modal.refresh()
	if _host_shell != null:
		var ver_lbl := UpdateChecker.format_version_label(info.latest_version)
		_host_shell.show_toast("Update %s available in Settings" % ver_lbl, ToyboxTheme.ACCENT_MINT)


func _on_deck_open_studio_requested() -> void:
	if _host_shell != null:
		_host_shell.open_surface(HostUiShell.SURFACE_DESIGN_STUDIO)


func _on_deck_open_garage_requested(pack_id: String) -> void:
	if _host_shell != null:
		_host_shell.open_surface(HostUiShell.SURFACE_GARAGE, {"pack_id": pack_id})


func _on_ui_toast_requested(msg: String) -> void:
	if _host_shell != null:
		_host_shell.show_toast(msg)


func _on_mix_state_changed() -> void:
	if _restoring_device_prefs or _device_prefs == null or _director == null or _director.mix_recipe == null:
		return
	_device_prefs.save_mix_recipe(_director.mix_recipe.to_dict())


func _on_replay_pin_changed(pinned: bool) -> void:
	if _restoring_device_prefs or _device_prefs == null:
		return
	_device_prefs.set_replay_pinned(pinned)


func _on_ui_mix_scene_combo() -> void:
	if _director == null:
		return
	_director.next_round()
	_director.resume()
	if _host_shell != null:
		_host_shell.show_toast("Rolled unlocked options!", ToyboxTheme.ACCENT_TANGERINE)


func _on_ui_perf_toggle() -> void:
	if _perf_profiler == null or not _is_perf_profiler_allowed():
		return
	_native_input.clear_all(_director, false)
	if _host_shell != null and _host_shell.get_play_hud() != null:
		_host_shell.get_play_hud().set_controls_visible(false)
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
	if _settings_modal != null and _settings_modal.visible:
		_settings_modal.refresh()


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


func _on_drive_mode_changed(mode: String) -> void:
	if not _restoring_device_prefs and _device_prefs != null:
		_device_prefs.save_drive_mode(mode)


func _on_drive_camera_mode_changed(cam_mode: String) -> void:
	_pause_visual_dirty = true
	if not _restoring_device_prefs and _device_prefs != null:
		_device_prefs.save_drive_camera_mode(cam_mode)


func _on_camera_mode_changed(mode: String) -> void:
	_pause_visual_dirty = true
	if not _restoring_device_prefs and _device_prefs != null and _director != null and not _director.chosen_camera_mode.is_empty():
		_device_prefs.save_camera_mode(mode)


func _on_director_remote_state_updated(_room_state: SceneTypes.RemoteRoomStateData) -> void:
	_sync_pose_interpolation_policy()


func _on_round_finished(snapshot: SimTypes.RaceSnapshotData) -> void:
	if _host_shell != null:
		_host_shell.on_round_finished(snapshot)

