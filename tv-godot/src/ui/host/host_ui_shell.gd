class_name HostUiShell extends Control
## Unified Host UI coordinator hosting PlayHud, TouchDriveOverlay, ResultsBanner,
## and pluggable surface panels (ToyboxDeck, DesignStudioDrawer, GarageUiOverlay,
## SettingsModalOverlay, QrOverlay) via a clean navigation stack.

signal surface_changed(active_surface: String, opts: Dictionary)
signal surface_mounted(surface: String, panel: Control)
signal design_studio_enabled_changed(enabled: bool)

const SURFACE_PLAY: String = "play"
const SURFACE_TOYBOX_DECK: String = "deck"
const SURFACE_DESIGN_STUDIO: String = "studio"
const SURFACE_GARAGE: String = "garage"
const SURFACE_SETTINGS: String = "settings"
const SURFACE_QR_PAIRING: String = "qr"

const VALID_SURFACES: Array[String] = [
	SURFACE_PLAY,
	SURFACE_TOYBOX_DECK,
	SURFACE_DESIGN_STUDIO,
	SURFACE_GARAGE,
	SURFACE_SETTINGS,
	SURFACE_QR_PAIRING,
]

const SPEED_PRESETS: PackedFloat32Array = [0.25, 0.5, 1.0, 1.5]
const HUD_AUTO_HIDE_SEC: float = 5.0
const FPS_REFRESH_INTERVAL_SEC: float = 0.25

var _nav_stack: Array[String] = [SURFACE_PLAY]
var _surface_panels: Dictionary = {}
var _runtime_ctx: Dictionary = {}

var _director: ShowDirector = null
var _sound_engine: SoundEngine = null
var _library_store: UserLibraryStore = null
var _device_prefs: DevicePrefs = null
var _community_scenes: Variant = null
var _community_packs: Variant = null
var _perf_scaler: TvPerfScaler = null
var _perf_profiler: PerfProfilerOverlay = null
var _remote_receiver: RemoteReceiver = null
var _update_checker: Variant = null
var _stream_host_ctrl: StreamHostController = null
var _viewport_recorder: ViewportRecorderController = null
var _build_features: BuildFeatures = null

var _play_hud: PlayHud = null
var _touch_drive_overlay: TouchDriveOverlay = null
var _results_banner: ResultsBanner = null
var _surface_host: Control = null
var _toast_layer: Control = null

var _hud_idle_timer: float = HUD_AUTO_HIDE_SEC
var _fps_refresh_accum: float = 0.0
var _remote_connected: bool = false
var _remote_room_code: String = ""
var _stream_available: bool = false
var _stream_text: String = ""
var _stream_active: bool = false
var _closing_surface: bool = false
var _design_studio_enabled: bool = false
var _external_idle_driven: bool = false
var _clean_mode: bool = false
var _save_file_dialog: FileDialog = null
var _pending_staged_recording_path: String = ""


func _init() -> void:
	name = "HostUiShell"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ToyboxTheme.apply_to_control(self)
	_build_layers()
	_connect_child_signals()


func _process(delta: float) -> void:
	if not _external_idle_driven:
		step_idle(delta)
	_step_fps_badge(delta)


func set_external_idle_driven(enabled: bool) -> void:
	_external_idle_driven = enabled


func _input(event: InputEvent) -> void:
	if not visible or is_modal_open():
		return
	if _is_hud_wake_event(event):
		wake_hud()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var kev := event as InputEventKey
		if kev.pressed and not kev.echo and kev.keycode == KEY_F9:
			if toggle_design_studio_shortcut():
				var vp_f9 := get_viewport()
				if vp_f9 != null:
					vp_f9.set_input_as_handled()
				return
	if event.is_action_pressed(&"ui_cancel"):
		var has_hud_popover: bool = _play_hud != null and (_play_hud.is_more_menu_open() or _play_hud.is_record_menu_open())
		if has_hud_popover or _clean_mode or is_modal_open() or (_results_banner != null and _results_banner.is_shown()):
			if handle_back():
				var vp := get_viewport()
				if vp != null:
					vp.set_input_as_handled()


func toggle_design_studio_shortcut() -> bool:
	if not _surface_panels.has(SURFACE_DESIGN_STUDIO):
		return false
	if get_active_surface() == SURFACE_DESIGN_STUDIO:
		close_surface()
		return true
	open_surface(SURFACE_DESIGN_STUDIO, {"from_shortcut": true})
	return true


func bind_runtime(ctx: Dictionary) -> void:
	_disconnect_runtime_signals()
	_runtime_ctx = ctx.duplicate()

	_director = ctx.get("director", null) as ShowDirector
	_sound_engine = ctx.get("sound_engine", null) as SoundEngine
	_library_store = ctx.get("library_store", null) as UserLibraryStore
	_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
	_community_scenes = ctx.get("community_scenes", null)
	_community_packs = ctx.get("community_packs", null)
	_perf_scaler = ctx.get("perf_scaler", null) as TvPerfScaler
	_perf_profiler = ctx.get("perf_profiler", null) as PerfProfilerOverlay
	_remote_receiver = ctx.get("remote_receiver", null) as RemoteReceiver
	_update_checker = ctx.get("update_checker", null)
	_stream_host_ctrl = ctx.get("stream_host_ctrl", null) as StreamHostController
	_viewport_recorder = ctx.get("viewport_recorder", null) as ViewportRecorderController
	_build_features = ctx.get("build_features", null) as BuildFeatures

	_connect_runtime_signals()
	_forward_runtime_to_mounted_panels()

	_design_studio_enabled = (
		_device_prefs.get_design_studio_enabled(false)
		if _device_prefs != null
		else false
	)
	if _play_hud != null:
		_play_hud.set_studio_enabled(_design_studio_enabled)
	_forward_design_studio_enabled(_design_studio_enabled)
	_sync_remote_from_receiver()
	_sync_stream_from_controller()
	_sync_recorder_from_controller()
	_sync_mute_button()
	_sync_fps_badge()
	_sync_touch_drive_visibility()
	refresh_hud()


func mount_surface_panel(surface: String, panel: Control) -> void:
	if not (surface in VALID_SURFACES) or surface == SURFACE_PLAY or panel == null:
		return
	var existing: Control = _surface_panels.get(surface, null) as Control
	if existing != null and existing != panel:
		if existing.get_parent() == _surface_host:
			_surface_host.remove_child(existing)
		existing.queue_free()

	_surface_panels[surface] = panel
	if panel.get_parent() != _surface_host:
		if panel.get_parent() != null:
			panel.get_parent().remove_child(panel)
		_surface_host.add_child(panel)

	panel.visible = (get_active_surface() == surface)
	if panel.has_signal(&"closed"):
		var cb := Callable(self, &"_on_panel_closed").bind(surface)
		if not panel.is_connected(&"closed", cb):
			panel.connect(&"closed", cb)
	if panel.has_method(&"set_host_shell"):
		panel.call(&"set_host_shell", self)
	if panel.has_method(&"bind_runtime") and not _runtime_ctx.is_empty():
		panel.call(&"bind_runtime", _runtime_ctx)
	surface_mounted.emit(surface, panel)


func get_mounted_panel(surface: String) -> Control:
	return _surface_panels.get(surface, null) as Control


func get_runtime_context() -> Dictionary:
	return _runtime_ctx


func open_surface(surface: String, opts: Dictionary = {}) -> void:
	if not (surface in VALID_SURFACES):
		return
	var allow_shortcut_studio: bool = surface == SURFACE_DESIGN_STUDIO and bool(opts.get("from_shortcut", false))
	if surface == SURFACE_DESIGN_STUDIO and not _design_studio_enabled and not allow_shortcut_studio:
		return
	ToyboxWidgets.ToyTooltip.hide_active()
	if _play_hud != null:
		_play_hud.close_more_menu()
		_play_hud.close_record_menu()
	if surface == SURFACE_PLAY:
		_nav_stack.clear()
		_nav_stack.append(SURFACE_PLAY)
		_hide_all_surface_panels()
		_sync_play_hud_visibility()
		_sync_touch_drive_visibility()
		wake_hud()
		surface_changed.emit(SURFACE_PLAY, opts)
		return

	if _results_banner != null:
		_results_banner.dismiss()

	var prev_top := get_active_surface()
	if prev_top != surface and prev_top != SURFACE_PLAY:
		_hide_surface_panel(prev_top)

	var existing_idx := _nav_stack.find(surface)
	if existing_idx >= 0:
		_nav_stack.remove_at(existing_idx)
	_nav_stack.append(surface)

	_show_surface_panel(surface, opts)
	_sync_play_hud_visibility()
	_sync_touch_drive_visibility()
	surface_changed.emit(surface, opts)


func close_surface() -> void:
	if _nav_stack.size() <= 1:
		return
	ToyboxWidgets.ToyTooltip.hide_active()
	var popped: String = _nav_stack.pop_back()
	_hide_surface_panel(popped)

	var next_surface := get_active_surface()
	if next_surface != SURFACE_PLAY:
		_show_surface_panel(next_surface, {})
	else:
		wake_hud()

	_sync_play_hud_visibility()
	_sync_touch_drive_visibility()
	surface_changed.emit(next_surface, {})


func handle_back() -> bool:
	if _play_hud != null and _play_hud.is_more_menu_open():
		_play_hud.close_more_menu(true)
		return true

	if _play_hud != null and _play_hud.is_record_menu_open():
		_play_hud.close_record_menu()
		return true

	if _clean_mode:
		set_clean_mode(false)
		return true

	if is_modal_open():
		var active := get_active_surface()
		var panel: Control = _surface_panels.get(active, null) as Control
		if panel != null and panel.has_method(&"handle_back"):
			if bool(panel.call(&"handle_back")):
				return true
		close_surface()
		return true

	if _results_banner != null and _results_banner.is_shown():
		_results_banner.dismiss()
		return true

	return false


func get_active_surface() -> String:
	if _nav_stack.is_empty():
		return SURFACE_PLAY
	return _nav_stack[_nav_stack.size() - 1]


func is_modal_open() -> bool:
	return get_active_surface() != SURFACE_PLAY


func wake_hud() -> void:
	if _clean_mode:
		return
	_hud_idle_timer = HUD_AUTO_HIDE_SEC
	if _play_hud != null and not _play_hud.are_controls_visible():
		_play_hud.set_controls_visible(true)


func set_clean_mode(enabled: bool) -> void:
	_clean_mode = enabled
	if enabled and _results_banner != null:
		_results_banner.dismiss()
	if _play_hud != null:
		_play_hud.set_clean_mode(enabled)
	if not enabled:
		wake_hud()
	_sync_touch_drive_visibility()


func toggle_clean_mode() -> void:
	set_clean_mode(not _clean_mode)


func is_clean_mode() -> bool:
	return _clean_mode


func step_idle(dt: float) -> void:
	if dt <= 0.0:
		return
	if _clean_mode or is_modal_open() or not _is_auto_hide_enabled():
		return
	if _play_hud != null and (_play_hud.is_record_menu_open() or _play_hud.is_more_menu_open()):
		return
	if _director != null and _director.is_paused:
		return
	if _play_hud == null or not _play_hud.are_controls_visible():
		return
	_hud_idle_timer -= dt
	if _hud_idle_timer <= 0.0:
		_hud_idle_timer = 0.0
		_play_hud.set_controls_visible(false)


func show_toast(text: String, accent: Color = ToyboxTheme.ACCENT_MINT) -> void:
	if text.strip_edges().is_empty():
		return
	if not is_inside_tree() or _toast_layer == null:
		return
	ToyboxWidgets.ToyToast.show_toast(_toast_layer, text, accent)


func refresh_hud() -> void:
	if _play_hud == null:
		return
	var scene: SceneTypes.SceneData = _director.active_scene if _director != null else null
	var paused: bool = _director.is_paused if _director != null else false
	var is_fav: bool = false
	if _library_store != null and scene != null and not scene.id.is_empty():
		is_fav = _library_store.is_favorite(scene.id)
	var has_emergency: bool = _has_emergency_vehicles(scene)
	var effective_cam: String = _director.get_effective_camera_mode() if _director != null else ""
	_play_hud.update_scene_summary(scene, paused, is_fav, has_emergency, effective_cam)
	if _director != null:
		var car_pool: Array = _director.sorted_racers if not _director.sorted_racers.is_empty() else _director.racers
		_play_hud.update_car_focus_list(car_pool, _director.focused_racer_id)

	var d_mode: String = _director.drive_mode if _director != null else DomainTypes.DEFAULT_DRIVE_MODE
	_play_hud.set_drive_mode_label(d_mode)
	_play_hud.set_can_prev(_director.can_step_prev() if _director != null else false)
	_play_hud.set_replay_pinned(_director.replay_pinned if _director != null else false)
	_sync_mute_button()
	_sync_fps_badge()
	_sync_touch_drive_visibility()


func update_telemetry(telemetry: Dictionary) -> void:
	if _play_hud != null:
		_play_hud.set_hud_telemetry(telemetry)


func on_round_finished(snapshot: SimTypes.RaceSnapshotData) -> void:
	if _director != null and not ShowDirector.should_show_results_banner(_director.active_scene):
		if _results_banner != null:
			_results_banner.dismiss()
		return
	if _clean_mode or is_modal_open():
		return
	if _results_banner != null:
		_results_banner.show_snapshot(snapshot)


func _sync_play_hud_visibility() -> void:
	if _play_hud == null:
		return
	var active := get_active_surface()
	_play_hud.visible = (active == SURFACE_PLAY or active == SURFACE_DESIGN_STUDIO)


func set_remote_status(connected: bool, room_code: String) -> void:
	_remote_connected = connected
	_remote_room_code = room_code
	if _play_hud != null:
		_play_hud.set_remote_status(connected, room_code)


func set_stream_status(available: bool, text: String, active: bool) -> void:
	_stream_available = available
	_stream_text = text
	_stream_active = active
	if _play_hud != null:
		_play_hud.set_stream_status(available, text, active)


func get_play_hud() -> PlayHud:
	return _play_hud


func get_touch_drive_overlay() -> TouchDriveOverlay:
	return _touch_drive_overlay


func get_results_banner() -> ResultsBanner:
	return _results_banner


func notify_design_studio_enabled_changed(enabled: bool) -> void:
	_design_studio_enabled = enabled
	if _play_hud != null:
		_play_hud.set_studio_enabled(enabled)
	_forward_design_studio_enabled(enabled)
	if not enabled:
		if get_active_surface() == SURFACE_DESIGN_STUDIO:
			close_surface()
		else:
			var idx: int = _nav_stack.find(SURFACE_DESIGN_STUDIO)
			if idx >= 0:
				_nav_stack.remove_at(idx)
			_hide_surface_panel(SURFACE_DESIGN_STUDIO)
	design_studio_enabled_changed.emit(enabled)


func _forward_design_studio_enabled(enabled: bool) -> void:
	for surface_key in _surface_panels.keys():
		var panel: Control = _surface_panels[surface_key] as Control
		if panel == null:
			continue
		if panel.has_method(&"notify_design_studio_enabled_changed"):
			panel.call(&"notify_design_studio_enabled_changed", enabled)
		elif panel.has_method(&"set_design_studio_enabled"):
			panel.call(&"set_design_studio_enabled", enabled)


func notify_prefs_changed() -> void:
	_sync_mute_button()
	_sync_fps_badge()
	_sync_touch_drive_visibility()
	if not _is_auto_hide_enabled():
		wake_hud()


func _sync_mute_button() -> void:
	if _play_hud == null:
		return
	var muted: bool = (
		_sound_engine.is_muted()
		if _sound_engine != null
		else (_device_prefs.get_audio_muted(false) if _device_prefs != null else false)
	)
	_play_hud.set_muted(muted)


func _build_layers() -> void:
	_play_hud = PlayHud.new()
	add_child(_play_hud)

	_touch_drive_overlay = TouchDriveOverlay.new()
	add_child(_touch_drive_overlay)

	_results_banner = ResultsBanner.new()
	add_child(_results_banner)

	_surface_host = Control.new()
	_surface_host.name = "SurfaceHost"
	_surface_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_surface_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_surface_host)

	_toast_layer = Control.new()
	_toast_layer.name = "ToastLayer"
	_toast_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toast_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast_layer)
	ToyboxWidgets.ToyTooltip.set_host_layer(_toast_layer)


func _connect_child_signals() -> void:
	_play_hud.favorite_toggled.connect(_on_hud_favorite_toggled)
	_play_hud.stream_status_pressed.connect(_on_hud_stream_status_pressed)
	_play_hud.remote_status_pressed.connect(_on_hud_remote_status_pressed)
	_play_hud.mute_toggled.connect(_on_hud_mute_toggled)
	_play_hud.fullscreen_pressed.connect(_on_hud_fullscreen_pressed)
	_play_hud.settings_pressed.connect(_on_hud_settings_pressed)
	_play_hud.deck_pressed.connect(_on_hud_deck_pressed)
	_play_hud.studio_pressed.connect(_on_hud_studio_pressed)
	_play_hud.pause_play_pressed.connect(_on_hud_pause_play_pressed)
	_play_hud.prev_pressed.connect(_on_hud_prev_pressed)
	_play_hud.next_pressed.connect(_on_hud_next_pressed)
	_play_hud.shuffle_pressed.connect(_on_hud_shuffle_pressed)
	_play_hud.replay_pin_toggled.connect(_on_hud_replay_pin_toggled)
	_play_hud.camera_cycle_pressed.connect(_on_hud_camera_cycle_pressed)
	_play_hud.focus_racer_selected.connect(_on_hud_focus_racer_selected)
	_play_hud.speed_cycle_pressed.connect(_on_hud_speed_cycle_pressed)
	_play_hud.drive_toggle_pressed.connect(_on_hud_drive_toggle_pressed)
	_play_hud.siren_pulse_pressed.connect(_on_hud_siren_pulse_pressed)
	_play_hud.record_toggle_pressed.connect(_on_hud_record_toggle_pressed)
	_play_hud.record_framing_selected.connect(_on_hud_record_framing_selected)
	_play_hud.record_format_selected.connect(_on_hud_record_format_selected)
	_play_hud.clean_mode_toggled.connect(_on_hud_clean_mode_toggled)

	_touch_drive_overlay.input_changed.connect(_on_touch_drive_input_changed)

	_results_banner.dismissed.connect(_on_results_dismissed)


func _connect_runtime_signals() -> void:
	if _director != null:
		_director.scene_loaded.connect(_on_director_scene_loaded)
		_director.scene_combo_changed.connect(_on_director_combo_changed)
		_director.course_built.connect(_on_director_course_built)
		_director.pause_changed.connect(_on_director_pause_changed)
		_director.camera_mode_changed.connect(_on_director_camera_mode_changed)
		_director.drive_camera_mode_changed.connect(_on_director_camera_mode_changed)
		_director.focused_racer_changed.connect(_on_director_camera_mode_changed)
		_director.drive_mode_changed.connect(_on_director_drive_mode_changed)
		_director.lighting_changed.connect(_on_director_lighting_changed)
		_director.finale_results_shown.connect(on_round_finished)
		_director.garage_entered.connect(_on_director_garage_entered)
		_director.garage_exited.connect(_on_director_garage_exited)
		_director.mix_state_changed.connect(_on_director_mix_state_changed)
		_director.history_changed.connect(_on_director_history_changed)
		_director.replay_pin_changed.connect(_on_director_replay_pin_changed)

	if _remote_receiver != null:
		_remote_receiver.status_changed.connect(_on_remote_receiver_status_changed)

	if _stream_host_ctrl != null:
		_stream_host_ctrl.status_changed.connect(_on_stream_ctrl_status_changed)

	if _viewport_recorder != null:
		_viewport_recorder.status_changed.connect(_on_recorder_status_changed)
		_viewport_recorder.recording_ready_to_save.connect(_on_recorder_ready_to_save)
		_viewport_recorder.recording_saved.connect(_on_recorder_saved)
		_viewport_recorder.recording_failed.connect(_on_recorder_failed)
		_viewport_recorder.framing_changed.connect(_on_recorder_framing_changed)
		_viewport_recorder.format_changed.connect(_on_recorder_format_changed)


func _disconnect_runtime_signals() -> void:
	if _director != null:
		_safe_disconnect(_director.scene_loaded, _on_director_scene_loaded)
		_safe_disconnect(_director.scene_combo_changed, _on_director_combo_changed)
		_safe_disconnect(_director.course_built, _on_director_course_built)
		_safe_disconnect(_director.pause_changed, _on_director_pause_changed)
		_safe_disconnect(_director.camera_mode_changed, _on_director_camera_mode_changed)
		_safe_disconnect(_director.drive_camera_mode_changed, _on_director_camera_mode_changed)
		_safe_disconnect(_director.focused_racer_changed, _on_director_camera_mode_changed)
		_safe_disconnect(_director.drive_mode_changed, _on_director_drive_mode_changed)
		_safe_disconnect(_director.lighting_changed, _on_director_lighting_changed)
		_safe_disconnect(_director.finale_results_shown, on_round_finished)
		_safe_disconnect(_director.garage_entered, _on_director_garage_entered)
		_safe_disconnect(_director.garage_exited, _on_director_garage_exited)
		_safe_disconnect(_director.mix_state_changed, _on_director_mix_state_changed)
		_safe_disconnect(_director.history_changed, _on_director_history_changed)
		_safe_disconnect(_director.replay_pin_changed, _on_director_replay_pin_changed)

	if _remote_receiver != null:
		_safe_disconnect(_remote_receiver.status_changed, _on_remote_receiver_status_changed)

	if _stream_host_ctrl != null:
		_safe_disconnect(_stream_host_ctrl.status_changed, _on_stream_ctrl_status_changed)

	if _viewport_recorder != null:
		_safe_disconnect(_viewport_recorder.status_changed, _on_recorder_status_changed)
		_safe_disconnect(_viewport_recorder.recording_ready_to_save, _on_recorder_ready_to_save)
		_safe_disconnect(_viewport_recorder.recording_saved, _on_recorder_saved)
		_safe_disconnect(_viewport_recorder.recording_failed, _on_recorder_failed)
		_safe_disconnect(_viewport_recorder.framing_changed, _on_recorder_framing_changed)
		_safe_disconnect(_viewport_recorder.format_changed, _on_recorder_format_changed)


static func _safe_disconnect(sig: Signal, handler: Callable) -> void:
	if sig.is_connected(handler):
		sig.disconnect(handler)


func _forward_runtime_to_mounted_panels() -> void:
	for surface_key in _surface_panels.keys():
		var panel: Control = _surface_panels[surface_key] as Control
		if panel != null and panel.has_method(&"bind_runtime"):
			panel.call(&"bind_runtime", _runtime_ctx)


func _show_surface_panel(surface: String, opts: Dictionary) -> void:
	var panel: Control = _surface_panels.get(surface, null) as Control
	if panel == null:
		return
	panel.visible = true
	if panel.has_method(&"on_surface_opened"):
		panel.call(&"on_surface_opened", opts)
	elif panel.has_method(&"open_surface"):
		panel.call(&"open_surface", opts)
	elif surface == SURFACE_QR_PAIRING and panel.has_method(&"open"):
		var qr_url := _remote_receiver.get_qr_url() if _remote_receiver != null else ""
		var status := _remote_receiver.status if _remote_receiver != null else RemoteReceiver.STATUS_UNCONFIGURED
		panel.call(&"open", _remote_room_code, qr_url, status, _remote_connected)
	if panel.has_method(&"focus_primary_button"):
		panel.call(&"focus_primary_button")


func _hide_surface_panel(surface: String) -> void:
	var panel: Control = _surface_panels.get(surface, null) as Control
	if panel == null:
		return
	_closing_surface = true
	if panel.has_method(&"on_surface_closed"):
		panel.call(&"on_surface_closed")
	elif panel.has_method(&"close"):
		panel.call(&"close")
	panel.visible = false
	_closing_surface = false


func _hide_all_surface_panels() -> void:
	for surface_key in _surface_panels.keys():
		_hide_surface_panel(str(surface_key))


func _on_panel_closed(surface: String) -> void:
	if _closing_surface:
		return
	if get_active_surface() == surface:
		close_surface()


func _has_emergency_vehicles(scene: SceneTypes.SceneData) -> bool:
	if scene != null and FleetPresets.fleet_has_emergency_vehicles(scene.fleet_id, scene.custom_fleet_slots):
		return true
	if _director != null:
		for r in _director.racers:
			if r != null and r.customization != null and r.customization.emergency_gear != "none":
				return true
	return false


func _is_auto_hide_enabled() -> bool:
	if _device_prefs != null:
		return _device_prefs.get_auto_hide_hud(true)
	return true


func _sync_fps_badge() -> void:
	if _play_hud == null:
		return
	var pin_fps := _device_prefs.get_pin_fps(false) if _device_prefs != null else false
	var fps_val := int(roundf(Engine.get_frames_per_second()))
	_play_hud.set_fps_badge(pin_fps, fps_val)


func _step_fps_badge(delta: float) -> void:
	if _device_prefs == null or not _device_prefs.get_pin_fps(false):
		return
	_fps_refresh_accum += maxf(0.0, delta)
	if _fps_refresh_accum < FPS_REFRESH_INTERVAL_SEC:
		return
	_fps_refresh_accum = fmod(_fps_refresh_accum, FPS_REFRESH_INTERVAL_SEC)
	_sync_fps_badge()


func _sync_touch_drive_visibility() -> void:
	if _touch_drive_overlay == null:
		return
	if _clean_mode or is_modal_open():
		_touch_drive_overlay.visible = false
		return
	var d_mode := _director.drive_mode if _director != null else DomainTypes.DEFAULT_DRIVE_MODE
	var manual_ok := _director.is_manual_drive_supported() if _director != null else true
	var pref := _device_prefs.get_touch_drive_mode("auto") if _device_prefs != null else "auto"
	_touch_drive_overlay.visible = manual_ok and TouchDriveOverlay.should_show(d_mode, pref)


func _sync_remote_from_receiver() -> void:
	if _remote_receiver == null:
		return
	var is_conn := _remote_receiver.status == RemoteReceiver.STATUS_CONNECTED
	set_remote_status(is_conn, _remote_receiver.room_code)


func _sync_stream_from_controller() -> void:
	if _stream_host_ctrl == null:
		set_stream_status(false, "", false)
		return
	var avail := StreamHostController.is_extension_available()
	var running := _stream_host_ctrl.is_host_running()
	var stats := _stream_host_ctrl.get_stats()
	var viewer_connected := bool(stats.get("connected", false))
	var label := "Streaming" if viewer_connected else ("Stream Ready" if running else "Stream Off")
	set_stream_status(avail, label, running or viewer_connected)


func _sync_recorder_from_controller() -> void:
	if _play_hud == null:
		return
	if _viewport_recorder == null:
		_play_hud.set_recording_supported(false)
		return
	_play_hud.set_recording_supported(_viewport_recorder.is_supported())
	_play_hud.set_recording_state(_viewport_recorder.get_status(), _viewport_recorder.get_elapsed_sec())
	_play_hud.set_recording_options(
		_viewport_recorder.get_framing(),
		_viewport_recorder.get_format(),
		_viewport_recorder.is_format_supported(ViewportRecorderController.FORMAT_MP4),
		_viewport_recorder.is_format_supported(ViewportRecorderController.FORMAT_WEBM),
		_viewport_recorder.get_save_label()
	)


func _is_hud_wake_event(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		return (event as InputEventMouseMotion).relative.length_squared() > 0.5
	if event is InputEventMouseButton:
		return (event as InputEventMouseButton).pressed
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	if event is InputEventKey:
		return (event as InputEventKey).pressed
	if event is InputEventJoypadButton:
		return (event as InputEventJoypadButton).pressed
	if event is InputEventJoypadMotion:
		return absf((event as InputEventJoypadMotion).axis_value) > 0.35
	return false


func _on_hud_favorite_toggled() -> void:
	wake_hud()
	if _library_store == null or _director == null or _director.active_scene == null:
		return
	var next_fav := _library_store.toggle_favorite(_director.active_scene.id)
	refresh_hud()
	show_toast(
		"Added to Favorites" if next_fav else "Removed from Favorites",
		ToyboxTheme.ACCENT_SUN if next_fav else ToyboxTheme.INK_MUTED
	)


func _on_hud_stream_status_pressed() -> void:
	wake_hud()
	if _surface_panels.has(SURFACE_SETTINGS):
		open_surface(SURFACE_SETTINGS, {"tab": "stream"})
		return
	var msg := _stream_text if not _stream_text.is_empty() else "Stream host ready"
	show_toast(msg, ToyboxTheme.ACCENT_SKY)


func _on_hud_remote_status_pressed() -> void:
	wake_hud()
	if _surface_panels.has(SURFACE_QR_PAIRING):
		open_surface(SURFACE_QR_PAIRING)
		return
	if _surface_panels.has(SURFACE_SETTINGS):
		open_surface(SURFACE_SETTINGS, {"tab": "streaming"})


func _on_hud_mute_toggled() -> void:
	wake_hud()
	var cur_muted: bool = (
		_sound_engine.is_muted()
		if _sound_engine != null
		else (_device_prefs.get_audio_muted(false) if _device_prefs != null else false)
	)
	var next_muted := not cur_muted
	if _sound_engine != null:
		_sound_engine.set_muted(next_muted)
	if _device_prefs != null:
		_device_prefs.set_audio_muted(next_muted)
	_sync_mute_button()
	show_toast(
		"Audio Muted" if next_muted else "Audio Unmuted",
		ToyboxTheme.ACCENT_RED if next_muted else ToyboxTheme.ACCENT_MINT
	)


func _on_hud_fullscreen_pressed() -> void:
	wake_hud()
	var mode: DisplayServer.WindowMode = DisplayServer.window_get_mode()
	var is_fs: bool = (
		mode == DisplayServer.WINDOW_MODE_FULLSCREEN
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	)
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_WINDOWED if is_fs else DisplayServer.WINDOW_MODE_FULLSCREEN
	)


func _on_hud_settings_pressed() -> void:
	wake_hud()
	open_surface(SURFACE_SETTINGS)


func _on_hud_deck_pressed() -> void:
	wake_hud()
	open_surface(SURFACE_TOYBOX_DECK)


func _on_hud_studio_pressed() -> void:
	wake_hud()
	if not _design_studio_enabled:
		return
	open_surface(SURFACE_DESIGN_STUDIO)


func _on_hud_pause_play_pressed() -> void:
	wake_hud()
	if _director == null:
		return
	_director.toggle_play()
	refresh_hud()


func _on_hud_prev_pressed() -> void:
	wake_hud()
	if _director == null:
		return
	if _director.prev_round():
		refresh_hud()


func _on_hud_next_pressed() -> void:
	wake_hud()
	if _director == null:
		return
	_director.next_round()
	refresh_hud()


func _on_hud_shuffle_pressed() -> void:
	wake_hud()
	if _director == null:
		return
	_director.replay_round()
	refresh_hud()


func _on_hud_replay_pin_toggled() -> void:
	wake_hud()
	if _director == null:
		return
	var pinned := _director.toggle_replay_pinned()
	refresh_hud()
	show_toast(
		"Setup Pinned — rounds replay this matchup" if pinned else "Setup Unpinned — unlocked options will roll",
		ToyboxTheme.ACCENT_SUN if pinned else ToyboxTheme.ACCENT_SKY
	)


func _on_hud_focus_racer_selected(racer_id: String) -> void:
	wake_hud()
	if _director == null:
		return
	var next_id := _director.toggle_focused_racer(racer_id)
	refresh_hud()
	if next_id.is_empty():
		show_toast("Camera Focus: Auto Story", ToyboxTheme.ACCENT_SKY)
	else:
		show_toast("Following car", ToyboxTheme.ACCENT_SKY)


func _on_hud_camera_cycle_pressed() -> void:
	wake_hud()
	if _director == null or _director.active_scene == null:
		return
	if _director.is_manual_driving():
		var cur_d := _director.drive_camera_mode
		if cur_d == "chase-close":
			_director.set_drive_camera_mode("chase-far")
			show_toast("Camera: Follow Far", ToyboxTheme.ACCENT_SKY)
		elif _director.get_effective_camera_mode() != "onboard":
			_director.set_camera_mode("onboard")
			show_toast("Camera: Toy-Eye", ToyboxTheme.ACCENT_SKY)
		else:
			_director.set_camera_mode("auto")
			show_toast("Camera: Broadcast", ToyboxTheme.ACCENT_SKY)
		refresh_hud()
		return

	var modes: Array[String] = DomainTypes.HOST_CYCLE_CAMERA_MODES.duplicate()
	if _director.active_scene.overrides.has("customCamera") and not modes.has("custom"):
		modes.append("custom")
	var current_mode := _director.get_effective_camera_mode()
	var idx := modes.find(current_mode)
	var next_mode: String = modes[(idx + 1) % modes.size()]
	_director.set_camera_mode(next_mode)
	refresh_hud()
	show_toast(
		"Camera: %s" % str(PlayHud.CAMERA_SHORT_LABELS.get(next_mode, next_mode.capitalize())),
		ToyboxTheme.ACCENT_SKY
	)


func _on_hud_speed_cycle_pressed() -> void:
	wake_hud()
	if _director == null or _director.active_scene == null:
		return
	var cur := _director.active_scene.sim_speed
	var next_speed: float = SPEED_PRESETS[0]
	for i in range(SPEED_PRESETS.size()):
		if cur < SPEED_PRESETS[i] - 0.05:
			next_speed = SPEED_PRESETS[i]
			break
		if absf(cur - SPEED_PRESETS[i]) <= 0.05:
			next_speed = SPEED_PRESETS[(i + 1) % SPEED_PRESETS.size()]
			break
	_director.set_sim_speed(next_speed)
	var applied := _director.active_scene.sim_speed
	refresh_hud()
	show_toast("Speed %s" % PlayHud.format_speed_label(applied), ToyboxTheme.ACCENT_TANGERINE)


func _on_hud_drive_toggle_pressed() -> void:
	wake_hud()
	if _director == null:
		return
	if not _director.is_manual_drive_supported():
		show_toast("Auto-drive only in this event", ToyboxTheme.ACCENT_SUN)
		return
	var modes := DomainTypes.DRIVE_MODES
	var idx := modes.find(_director.drive_mode)
	var next_mode: String = modes[(idx + 1) % modes.size()]
	var applied := _director.set_drive_mode(next_mode)
	if _device_prefs != null:
		_device_prefs.save_drive_mode(applied)
	_sync_touch_drive_visibility()
	refresh_hud()
	show_toast("Drive: %s" % applied.capitalize(), ToyboxTheme.ACCENT_MINT)


func _on_hud_siren_pulse_pressed() -> void:
	wake_hud()
	if _director == null:
		return
	_director.pulse_siren()


func _on_hud_record_toggle_pressed() -> void:
	wake_hud()
	if _viewport_recorder == null:
		return
	var scene_name: String = "playhouse"
	if _director != null and _director.active_scene != null and not _director.active_scene.name.is_empty():
		scene_name = _director.active_scene.name
	_viewport_recorder.toggle_recording(scene_name)


func _on_hud_record_framing_selected(framing: String) -> void:
	wake_hud()
	if _viewport_recorder == null:
		return
	var applied: String = _viewport_recorder.set_framing(framing)
	if _device_prefs != null:
		_device_prefs.set_viewport_framing(applied)
	_sync_recorder_from_controller()


func _on_hud_record_format_selected(fmt: String) -> void:
	wake_hud()
	if _viewport_recorder == null:
		return
	var applied: String = _viewport_recorder.set_format(fmt)
	if _device_prefs != null:
		_device_prefs.set_recording_format(applied)
	_sync_recorder_from_controller()


func _on_hud_clean_mode_toggled() -> void:
	toggle_clean_mode()


func _on_recorder_status_changed(status: String, elapsed_sec: float) -> void:
	if _play_hud != null:
		_play_hud.set_recording_state(status, elapsed_sec)


func _on_recorder_ready_to_save(
	temp_path: String,
	suggested_filename: String,
	default_dir: String,
	fmt: String
) -> void:
	if _clean_mode:
		set_clean_mode(false)
	_pending_staged_recording_path = temp_path
	if _save_file_dialog == null:
		_save_file_dialog = FileDialog.new()
		_save_file_dialog.name = "RecordingSaveDialog"
		_save_file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_save_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_save_file_dialog.use_native_dialog = true
		_save_file_dialog.title = "Save Recording"
		_save_file_dialog.file_selected.connect(_on_save_dialog_file_selected)
		_save_file_dialog.canceled.connect(_on_save_dialog_canceled)
		add_child(_save_file_dialog)
	var filter_str: String = (
		"*.webm ; WebM Video"
		if fmt == ViewportRecorderController.FORMAT_WEBM
		else "*.mp4 ; MP4 Video"
	)
	_save_file_dialog.filters = PackedStringArray([filter_str])
	_save_file_dialog.current_dir = default_dir
	_save_file_dialog.current_file = suggested_filename
	_save_file_dialog.popup_centered_ratio(0.6)


func _on_save_dialog_file_selected(target_path: String) -> void:
	var temp_path: String = _pending_staged_recording_path
	_pending_staged_recording_path = ""
	if temp_path.is_empty() or _viewport_recorder == null:
		return
	if _viewport_recorder.commit_staged_recording(temp_path, target_path):
		if _device_prefs != null:
			_device_prefs.set_recording_save_dir(_viewport_recorder.get_save_dir())
		_sync_recorder_from_controller()


func _on_save_dialog_canceled() -> void:
	var temp_path: String = _pending_staged_recording_path
	_pending_staged_recording_path = ""
	if _viewport_recorder != null:
		_viewport_recorder.discard_staged_recording(temp_path)
	show_toast("Recording discarded", ToyboxTheme.INK_MUTED)


func _on_recorder_saved(display_name: String, full_path: String) -> void:
	if not full_path.is_empty() and full_path != display_name:
		var folder: String = ViewportRecorderController.abbreviate_path(full_path.get_base_dir())
		show_toast("Saved %s in %s" % [display_name, folder], ToyboxTheme.ACCENT_MINT)
	else:
		show_toast("Saved %s" % display_name, ToyboxTheme.ACCENT_MINT)


func _on_recorder_failed(error_message: String) -> void:
	show_toast(error_message, ToyboxTheme.ACCENT_RED)


func _on_recorder_framing_changed(_framing: String) -> void:
	_sync_recorder_from_controller()


func _on_recorder_format_changed(_fmt: String) -> void:
	_sync_recorder_from_controller()


func _on_touch_drive_input_changed(
	steer: float,
	throttle: float,
	brake: bool,
	air_pitch: float
) -> void:
	if _director == null:
		return
	if steer == 0.0 and throttle == 0.0 and not brake and air_pitch == 0.0:
		_director.clear_manual_input()
	else:
		_director.set_manual_input(steer, throttle, brake, air_pitch)


func _on_results_replay_requested() -> void:
	if _results_banner != null:
		_results_banner.dismiss()
	if _director == null:
		return
	_director.reset_round(_director.current_seed)
	refresh_hud()


func _on_results_shuffle_requested() -> void:
	if _results_banner != null:
		_results_banner.dismiss()
	if _director == null:
		return
	_director.shuffle_track()
	refresh_hud()


func _on_results_next_requested() -> void:
	if _results_banner != null:
		_results_banner.dismiss()
	if _director == null:
		return
	_director.next_scene()
	refresh_hud()


func _on_results_dismissed() -> void:
	wake_hud()


func _on_director_scene_loaded(_scene: SceneTypes.SceneData) -> void:
	if _results_banner != null:
		_results_banner.dismiss()
	refresh_hud()


func _on_director_combo_changed(_stage_id: String, _event_id: String, _finale_id: String) -> void:
	if _results_banner != null:
		_results_banner.dismiss()
	refresh_hud()


func _on_director_course_built(_course: SimTypes.TrackCourseData, _racers: Array) -> void:
	if _results_banner != null:
		_results_banner.dismiss()
	refresh_hud()


func _on_director_pause_changed(is_paused: bool) -> void:
	if is_paused:
		wake_hud()
	refresh_hud()


func _on_director_camera_mode_changed(_mode: String) -> void:
	refresh_hud()


func _on_director_drive_mode_changed(_mode: String) -> void:
	_sync_touch_drive_visibility()
	refresh_hud()


func _on_director_lighting_changed(_mode: String) -> void:
	refresh_hud()


func _on_director_mix_state_changed() -> void:
	refresh_hud()


func _on_director_history_changed(_can_prev: bool, _can_forward: bool) -> void:
	if _play_hud != null and _director != null:
		_play_hud.set_can_prev(_director.can_step_prev())


func _on_director_replay_pin_changed(pinned: bool) -> void:
	if _play_hud != null:
		_play_hud.set_replay_pinned(pinned)


func _on_director_garage_entered(car: SimTypes.CarCustomizationData, view_state: Dictionary) -> void:
	if _surface_panels.has(SURFACE_GARAGE) and get_active_surface() != SURFACE_GARAGE:
		var opts: Dictionary = {
			"from_director": true,
			"view_state": view_state,
		}
		if car != null:
			opts["slots"] = [car.to_dict()]
		open_surface(SURFACE_GARAGE, opts)


func _on_director_garage_exited() -> void:
	if get_active_surface() == SURFACE_GARAGE:
		close_surface()


func _on_remote_receiver_status_changed(status: String, room_code: String) -> void:
	set_remote_status(status == RemoteReceiver.STATUS_CONNECTED, room_code)


func _on_stream_ctrl_status_changed(text: String) -> void:
	if _stream_host_ctrl == null:
		return
	var stats := _stream_host_ctrl.get_stats()
	var active := _stream_host_ctrl.is_host_running() or bool(stats.get("connected", false))
	set_stream_status(StreamHostController.is_extension_available(), text, active)
