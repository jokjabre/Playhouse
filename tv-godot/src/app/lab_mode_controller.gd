class_name LabModeController extends Node
## Thin in-place Sandbox Lab controller mounted inside main.gd ONLY when Lab Mode is active.
## Drives LabSession against the live ShowDirector, reusing main.gd's exact renderers,
## SimEventFx, SoundEngine, CameraOcclusionProber, RespawnVisualizer, and ViewportRecorderController.

signal exit_lab_requested()

var session: LabSession = LabSession.new()
var overlay: LabOverlay = null
var gizmos: LabDebugGizmos = null

var _director: ShowDirector = null
var _camera: Camera3D = null
var _world_root: Node3D = null
var _ui_layer: CanvasLayer = null
var _host_shell: HostUiShell = null
var _recorder: ViewportRecorderController = null

var _active: bool = false
var _orbit_dragging: bool = false
var _active_preset_name: String = ""

var _save_file_dialog: FileDialog = null
var _open_file_dialog: FileDialog = null
var _web_name_dialog: ConfirmationDialog = null
var _web_name_edit: LineEdit = null
var _preset_name_dialog: ConfirmationDialog = null
var _preset_name_edit: LineEdit = null
var _pending_preset_json: String = ""
var _awaiting_web_import: bool = false


func is_lab_active() -> bool:
	return _active


func bind_host(
	director: ShowDirector,
	camera: Camera3D,
	world_root: Node3D,
	ui_layer: CanvasLayer,
	host_shell: HostUiShell,
	recorder: ViewportRecorderController
) -> void:
	_director = director
	_camera = camera
	_world_root = world_root
	_ui_layer = ui_layer
	_host_shell = host_shell
	_recorder = recorder


func enter_lab(boot_request: Dictionary = {}, preserve_current_run: bool = false) -> void:
	if _active or _director == null:
		return
	_active = true
	if _host_shell != null:
		_host_shell.close_surface()
		_host_shell.visible = false

	_ensure_ui()
	if gizmos == null and _world_root != null:
		gizmos = LabDebugGizmos.new()
		_world_root.add_child(gizmos)

	if preserve_current_run:
		session.attach_director(_director, true)
	else:
		session.attach_director(_director, false)
		session.start_from_request(boot_request)

	if _recorder != null:
		if not _recorder.status_changed.is_connected(_on_recorder_status_changed):
			_recorder.status_changed.connect(_on_recorder_status_changed)
		if not _recorder.recording_ready_to_save.is_connected(_on_recording_ready_to_save):
			_recorder.recording_ready_to_save.connect(_on_recording_ready_to_save)
		if not _recorder.recording_saved.is_connected(_on_recording_saved):
			_recorder.recording_saved.connect(_on_recording_saved)
		if not _recorder.recording_failed.is_connected(_on_recording_failed):
			_recorder.recording_failed.connect(_on_recording_failed)
		overlay.set_recording_state(_recorder.get_status(), 0.0, _recorder.is_supported())

	overlay.visible = true
	_rebind_overlay()
	_refresh_saved_presets_ui()
	_refresh_hud_now()
	if gizmos != null:
		gizmos.set_enabled(gizmos.enabled, _director)


func exit_lab() -> void:
	if not _active:
		return
	_active = false
	_orbit_dragging = false
	session.detach_director()
	if overlay != null:
		overlay.visible = false
	if gizmos != null:
		gizmos.set_enabled(false)
	if _recorder != null:
		if _recorder.status_changed.is_connected(_on_recorder_status_changed):
			_recorder.status_changed.disconnect(_on_recorder_status_changed)
		if _recorder.recording_ready_to_save.is_connected(_on_recording_ready_to_save):
			_recorder.recording_ready_to_save.disconnect(_on_recording_ready_to_save)
		if _recorder.recording_saved.is_connected(_on_recording_saved):
			_recorder.recording_saved.disconnect(_on_recording_saved)
		if _recorder.recording_failed.is_connected(_on_recording_failed):
			_recorder.recording_failed.disconnect(_on_recording_failed)
	if _host_shell != null:
		_host_shell.visible = true
		_host_shell.refresh_hud()


func on_course_built() -> void:
	if not _active:
		return
	if gizmos != null and gizmos.enabled:
		gizmos.rebuild_static(_director)
	_rebind_overlay()
	_refresh_hud_now()


func step_frame(frame_dt: float, aspect: float) -> CameraModes.CameraPose:
	var pose: CameraModes.CameraPose = session.step_visual_frame(frame_dt, aspect)
	if gizmos != null and gizmos.enabled:
		gizmos.update_dynamic(_director)
	if overlay != null and session.should_refresh_hud(frame_dt):
		overlay.update_telemetry(
			session.get_live_hud(),
			_director.current_seed if _director != null else 42,
			_director.is_paused if _director != null else false,
			session.get_camera_target_label()
		)
	if _awaiting_web_import:
		_poll_web_import()
	return pose


func handle_input(event: InputEvent) -> bool:
	if not _active or event == null:
		return false
	if _orbit_dragging and event is InputEventMouseButton:
		var mb_rel := event as InputEventMouseButton
		if mb_rel.button_index == MOUSE_BUTTON_MIDDLE and not mb_rel.pressed:
			_orbit_dragging = false
			return true
	if not event.is_pressed() or event.is_echo():
		return false
	if _is_text_input_focused():
		return false
	if event is InputEventKey:
		var key_ev := event as InputEventKey
		if key_ev.keycode == KEY_SPACE:
			_on_play_pause_toggled()
			return true
		elif key_ev.keycode == KEY_R:
			_on_reset_requested()
			return true
		elif key_ev.keycode == KEY_PERIOD:
			_on_step_tick_requested(1)
			return true
	return false


func handle_unhandled_input(event: InputEvent) -> bool:
	if not _active or event == null or _camera == null:
		return false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_orbit_dragging = mb.pressed
			return true
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			var origin: Vector3 = _camera.project_ray_origin(mb.position)
			var dir: Vector3 = _camera.project_ray_normal(mb.position)
			var hit_id: String = session.pick_racer_at_ray(origin, dir)
			session.focus_racer_id(hit_id)
			_refresh_hud_now()
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			session.zoom_by(1.0)
			overlay.set_active_camera(session.camera_mode)
			return true
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			session.zoom_by(-1.0)
			overlay.set_active_camera(session.camera_mode)
			return true
	elif event is InputEventMouseMotion and _orbit_dragging:
		var mm := event as InputEventMouseMotion
		session.orbit_by(mm.relative.x, mm.relative.y)
		overlay.set_active_camera(session.camera_mode)
		return true
	return false


func _is_text_input_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var owner := vp.gui_get_focus_owner()
	return owner is LineEdit or owner is TextEdit


func _ensure_ui() -> void:
	if overlay != null or _ui_layer == null:
		return
	overlay = LabOverlay.new()
	overlay.param_changed.connect(_on_param_changed)
	overlay.play_pause_toggled.connect(_on_play_pause_toggled)
	overlay.step_tick_requested.connect(_on_step_tick_requested)
	overlay.time_scale_selected.connect(_on_time_scale_selected)
	overlay.reset_requested.connect(_on_reset_requested)
	overlay.reroll_seed_requested.connect(_on_reroll_seed_requested)
	overlay.reset_tuning_requested.connect(_on_reset_tuning_requested)
	overlay.camera_mode_selected.connect(_on_camera_mode_selected)
	overlay.debug_toggled.connect(_on_debug_toggled)
	overlay.copy_seed_requested.connect(_on_copy_seed_requested)
	overlay.copy_repro_requested.connect(_on_copy_repro_requested)
	overlay.copy_web_url_requested.connect(_on_copy_web_url_requested)
	overlay.copy_json_requested.connect(_on_copy_json_requested)
	overlay.save_file_requested.connect(_on_save_file_requested)
	overlay.save_preset_requested.connect(_on_save_preset_requested)
	overlay.load_saved_preset_requested.connect(_on_load_saved_preset_requested)
	overlay.delete_saved_preset_requested.connect(_on_delete_saved_preset_requested)
	overlay.import_preset_requested.connect(_on_import_preset_requested)
	overlay.record_toggled.connect(_on_record_toggled)
	overlay.save_log_requested.connect(_on_save_log_requested)
	overlay.exit_requested.connect(_on_exit_requested)
	overlay.fixture_selected.connect(_on_fixture_selected)
	_ui_layer.add_child(overlay)
	_setup_save_dialogs()


func _setup_save_dialogs() -> void:
	_preset_name_dialog = ConfirmationDialog.new()
	_preset_name_dialog.title = "Save Named Lab Preset"
	_preset_name_dialog.ok_button_text = "Save"
	_preset_name_edit = LineEdit.new()
	_preset_name_edit.custom_minimum_size = Vector2(280, 0)
	_preset_name_edit.placeholder_text = "e.g. Loop Tuning Test"
	_preset_name_dialog.add_child(_preset_name_edit)
	_preset_name_dialog.confirmed.connect(_on_named_preset_confirmed)
	_ui_layer.add_child(_preset_name_dialog)

	if OS.has_feature("web"):
		_web_name_dialog = ConfirmationDialog.new()
		_web_name_dialog.title = "Save JSON File"
		_web_name_dialog.ok_button_text = "Download"
		_web_name_edit = LineEdit.new()
		_web_name_edit.custom_minimum_size = Vector2(280, 0)
		_web_name_edit.placeholder_text = "lab-preset"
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
		_open_file_dialog.title = "Import Lab Preset or Log"
		_open_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		_open_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_open_file_dialog.filters = PackedStringArray(["*.json ; JSON Preset or Log"])
		_open_file_dialog.file_selected.connect(_on_desktop_import_file_selected)
		_ui_layer.add_child(_open_file_dialog)


func _rebind_overlay() -> void:
	if overlay == null or _director == null:
		return
	var fx := LabPresets.get_fixture(session.active_fixture_id)
	overlay.bind_lab_state(
		str(fx.get("title", "Lab")),
		LabPresets.list_fixtures(),
		session.active_fixture_id,
		session.get_world_and_tuning_knobs(),
		session.get_current_knob_values(),
		_director.current_seed,
		session.camera_mode
	)


func _refresh_saved_presets_ui() -> void:
	if overlay == null:
		return
	var combined: Array[Dictionary] = []
	for entry in LabPresetStore.list_all_unified():
		var pname: String = str(entry.get("name", ""))
		if not pname.is_empty():
			combined.append({"name": pname, "meta": pname, "builtin": false})
	overlay.set_saved_presets(combined, _active_preset_name)


func _refresh_hud_now() -> void:
	if overlay == null or _director == null:
		return
	overlay.update_telemetry(
		session.get_live_hud(),
		_director.current_seed,
		_director.is_paused,
		session.get_camera_target_label()
	)


func _on_param_changed(key: String, value: Variant) -> void:
	var rebuilt: bool = session.set_knob(key, value)
	if rebuilt:
		_rebind_overlay()
		_refresh_hud_now()


func _on_fixture_selected(fixture_id: String) -> void:
	session.apply_fixture(fixture_id, _director.current_seed if _director != null else 42)
	_rebind_overlay()
	_refresh_hud_now()


func _on_play_pause_toggled() -> void:
	if _director != null:
		_director.toggle_play()
		_refresh_hud_now()


func _on_step_tick_requested(ticks: int) -> void:
	session.step_fixed_ticks(ticks)
	if gizmos != null and gizmos.enabled:
		gizmos.update_dynamic(_director)
	_refresh_hud_now()


func _on_time_scale_selected(scale: float) -> void:
	session.set_knob("time_scale", scale)


func _on_reset_requested() -> void:
	session.reset_world()
	_refresh_hud_now()


func _on_reroll_seed_requested() -> void:
	session.reroll_seed()
	_rebind_overlay()
	_refresh_hud_now()


func _on_reset_tuning_requested() -> void:
	session.reset_tuning()
	_rebind_overlay()
	_refresh_hud_now()


func _on_camera_mode_selected(cam_mode: String) -> void:
	session.set_camera_mode(cam_mode)
	_refresh_hud_now()


func _on_debug_toggled(enabled: bool) -> void:
	if gizmos != null:
		gizmos.set_enabled(enabled, _director)


func _on_copy_seed_requested() -> void:
	var seed_str := str(_director.current_seed if _director != null else 42)
	DisplayServer.clipboard_set(seed_str)
	print("LAB_SEED: %s" % seed_str)
	overlay.flash_copy_seed_confirmed()


func _on_copy_repro_requested() -> void:
	var cmd := session.build_repro_cli()
	DisplayServer.clipboard_set(cmd)
	print("LAB_REPRO: %s" % cmd)
	overlay.flash_copy_confirmed()


func _on_copy_web_url_requested() -> void:
	var query := session.build_repro_web_query()
	var prefix := "/"
	if OS.has_feature("web"):
		var base_v: Variant = JavaScriptBridge.eval("window.location.origin + window.location.pathname", true)
		var base_s := str(base_v).strip_edges() if base_v != null else ""
		if not base_s.is_empty():
			prefix = base_s
	var url := prefix + query
	DisplayServer.clipboard_set(url)
	print("LAB_WEB_URL: %s" % url)
	overlay.flash_copy_web_confirmed()


func _on_copy_json_requested() -> void:
	var json_text := JSON.stringify(session.build_snapshot_payload(), "\t")
	DisplayServer.clipboard_set(json_text)
	print("LAB_SETTINGS_JSON: %s" % json_text)
	overlay.flash_copy_json_confirmed()


func _on_save_file_requested() -> void:
	_pending_preset_json = JSON.stringify(session.build_snapshot_payload(), "\t")
	var default_name := "%s-preset" % session.active_fixture_id
	if OS.has_feature("web") and _web_name_dialog != null and _web_name_edit != null and _web_name_dialog.is_inside_tree():
		_web_name_edit.text = default_name
		_web_name_dialog.popup_centered()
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
	var safe_name := (raw_name if not raw_name.is_empty() else "lab-preset").replace("/", "-").replace("\\", "-").replace(" ", "-")
	if not safe_name.to_lower().ends_with(".json"):
		safe_name += ".json"
	_download_json_web(safe_name, _pending_preset_json)
	_pending_preset_json = ""
	overlay.flash_save_file_status("Saved!")


func _on_desktop_file_selected(file_path: String) -> void:
	if _pending_preset_json.is_empty():
		return
	var target := file_path if file_path.to_lower().ends_with(".json") else (file_path + ".json")
	var fa := FileAccess.open(target, FileAccess.WRITE)
	if fa == null:
		overlay.flash_save_file_status("Save err")
		return
	fa.store_string(_pending_preset_json)
	fa.close()
	_pending_preset_json = ""
	overlay.flash_save_file_status("Saved!")


func _on_save_preset_requested() -> void:
	if _preset_name_dialog == null or _preset_name_edit == null or not _preset_name_dialog.is_inside_tree():
		return
	_preset_name_edit.text = _active_preset_name if not _active_preset_name.is_empty() else ("%s tuned" % session.active_fixture_id)
	_preset_name_dialog.popup_centered()


func _on_named_preset_confirmed() -> void:
	if _preset_name_edit == null:
		return
	var pname := _preset_name_edit.text.strip_edges()
	if pname.is_empty():
		return
	if LabPresetStore.upsert_snapshot(pname, session.build_snapshot_payload()):
		_active_preset_name = pname
		_refresh_saved_presets_ui()
		overlay.flash_save_preset_status("Saved!")
	else:
		overlay.flash_save_preset_status("Save err")


func _on_load_saved_preset_requested(preset_name: String) -> void:
	for entry in LabPresetStore.list_all_unified():
		if str(entry.get("name", "")).to_lower() == preset_name.to_lower():
			_active_preset_name = str(entry.get("name", preset_name))
			session.import_snapshot_payload(entry)
			_rebind_overlay()
			_refresh_hud_now()
			return


func _on_delete_saved_preset_requested(preset_name: String) -> void:
	if LabPresetStore.delete_by_name(preset_name):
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
		JavaScriptBridge.eval(js, true)
		return
	if _open_file_dialog != null:
		_open_file_dialog.popup_centered_ratio(0.55)


func _poll_web_import() -> void:
	var done_v: Variant = JavaScriptBridge.eval("window.__playhouseLabImport && window.__playhouseLabImport.done ? true : false", true)
	if not bool(done_v):
		return
	_awaiting_web_import = false
	var ok_v: Variant = JavaScriptBridge.eval("window.__playhouseLabImport.ok ? true : false", true)
	var text_v: Variant = JavaScriptBridge.eval("window.__playhouseLabImport.text || ''", true)
	JavaScriptBridge.eval("window.__playhouseLabImport=null;", true)
	if bool(ok_v):
		_import_json_text(str(text_v))


func _on_desktop_import_file_selected(file_path: String) -> void:
	var fa := FileAccess.open(file_path, FileAccess.READ)
	if fa == null:
		overlay.flash_import_preset_status("Read err")
		return
	var text := fa.get_as_text()
	fa.close()
	_import_json_text(text)


func _import_json_text(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		overlay.flash_import_preset_status("Bad JSON")
		return
	if session.import_snapshot_payload(parsed as Dictionary):
		overlay.flash_import_preset_status("Loaded!")
		_rebind_overlay()
		_refresh_hud_now()
	else:
		overlay.flash_import_preset_status("Load err")


func _on_record_toggled() -> void:
	if _recorder == null:
		return
	var label := "lab-%s-s%d" % [session.active_fixture_id, _director.current_seed if _director != null else 42]
	_recorder.toggle_recording(label)


func _on_recorder_status_changed(status: String, elapsed_sec: float) -> void:
	if overlay != null and _recorder != null:
		overlay.set_recording_state(status, elapsed_sec, _recorder.is_supported())


func _on_recording_ready_to_save(temp_path: String, suggested_filename: String, default_dir: String, _fmt: String) -> void:
	if _recorder == null:
		return
	var target_path := default_dir.path_join(suggested_filename)
	if _recorder.commit_staged_recording(temp_path, target_path):
		print("LAB_VIDEO_SAVED: %s" % target_path)
	else:
		overlay.flash_rec_message("Save err")


func _on_recording_saved(display_name: String, full_path: String) -> void:
	print("LAB_VIDEO_SAVED: %s (%s)" % [display_name, full_path])
	if overlay != null:
		overlay.flash_rec_message("Saved!")


func _on_recording_failed(error_message: String) -> void:
	push_warning("LabModeController recording failed: %s" % error_message)
	if overlay != null:
		overlay.flash_rec_message("Rec err")


func _on_save_log_requested() -> void:
	var payload := session.build_log_payload()
	var json_text := JSON.stringify(payload, "\t")
	var fname := LabLogBuffer.build_filename(session.active_fixture_id, _director.current_seed if _director != null else 42)
	if OS.has_feature("web"):
		_download_json_web(fname, json_text)
		overlay.flash_log_saved("Saved!")
		return
	var log_dir := "user://lab-logs"
	DirAccess.make_dir_recursive_absolute(log_dir)
	var target := log_dir.path_join(fname)
	var fa := FileAccess.open(target, FileAccess.WRITE)
	if fa == null:
		overlay.flash_log_saved("Save err")
		return
	fa.store_string(json_text)
	fa.close()
	print("LAB_LOG_SAVED: %s" % ProjectSettings.globalize_path(target))
	overlay.flash_log_saved("Saved!")


func _on_exit_requested() -> void:
	exit_lab_requested.emit()


func _download_json_web(filename: String, json_text: String) -> void:
	if not OS.has_feature("web"):
		return
	var b64 := Marshalls.utf8_to_base64(json_text)
	var js := (
		"(function(){var bin=atob('%s');var bytes=new Uint8Array(bin.length);"
		+ "for(var i=0;i<bin.length;i++){bytes[i]=bin.charCodeAt(i);}"
		+ "var blob=new Blob([bytes],{type:'application/json'});"
		+ "var a=document.createElement('a');a.href=URL.createObjectURL(blob);"
		+ "a.download='%s';document.body.appendChild(a);a.click();"
		+ "setTimeout(function(){URL.revokeObjectURL(a.href);a.remove();},1000);})();"
	) % [b64, filename.replace("'", "")]
	JavaScriptBridge.eval(js, true)
