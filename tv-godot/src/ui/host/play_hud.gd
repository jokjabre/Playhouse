class_name PlayHud extends Control
## Bright Playful Toybox floating HUD over the live 3D viewport.
## Empty regions use MOUSE_FILTER_IGNORE so pointer drag/orbit passes through to 3D.

signal favorite_toggled()
signal stream_status_pressed()
signal remote_status_pressed()
signal mute_toggled()
signal fullscreen_pressed()
signal settings_pressed()
signal deck_pressed()
signal studio_pressed()
signal pause_play_pressed()
signal prev_pressed()
signal next_pressed()
signal replay_pressed()
signal replay_pin_toggled()
signal shuffle_pressed()
signal camera_cycle_pressed()
signal speed_cycle_pressed()
signal drive_toggle_pressed()
signal siren_pulse_pressed()
signal record_toggle_pressed()
signal record_framing_selected(framing: String)
signal record_format_selected(format: String)
signal clean_mode_toggled()
signal focus_racer_selected(racer_id: String)

const CAMERA_SHORT_LABELS: Dictionary = {
	"auto": "Broadcast",
	"diorama": "Diorama",
	"chase": "Follow",
	"onboard": "Toy-Eye",
	"custom": "Custom",
	"tv": "TV 3/4",
	"front": "Front",
	"flyby": "Flyby",
}

const DRIVE_SHORT_LABELS: Dictionary = {
	"auto": "Auto",
	"simple": "Simple",
	"expert": "Expert",
}

const REPLAY_HOLD_PIN_SEC: float = 0.55

var _controls_visible: bool = true
var _clean_mode: bool = false
var _studio_enabled: bool = false
var _is_paused: bool = false
var _is_favorite: bool = false
var _is_muted: bool = false
var _has_emergency: bool = false
var _can_prev: bool = false
var _replay_pinned: bool = false
var _replay_hold_fired: bool = false
var _replay_hold_timer: Timer = null
var _pin_fps: bool = false
var _stream_available: bool = false
var _stream_active: bool = false
var _remote_connected: bool = false
var _remote_active: bool = false
var _drive_mode: String = DomainTypes.DEFAULT_DRIVE_MODE
var _recording_supported: bool = false
var _recording_status: String = ViewportRecorderController.STATUS_IDLE
var _recording_elapsed_sec: float = 0.0
var _recording_framing: String = ViewportRecorderController.FRAMING_FILL
var _recording_format: String = ViewportRecorderController.FORMAT_MP4
var _mp4_supported: bool = false
var _webm_supported: bool = false
var _recording_save_label: String = "Downloads"

var _show_pill: PanelContainer = null
var _title_label: Label = null
var _stage_chip_lbl: Label = null
var _cars_chip_lbl: Label = null
var _time_chip_lbl: Label = null
var _paused_tag: PanelContainer = null
var _pinned_tag: PanelContainer = null
var _fav_btn: ToyboxWidgets.ToyButton = null

var _fps_badge: PanelContainer = null
var _fps_label: Label = null
var _stream_btn: ToyboxWidgets.ToyButton = null
var _remote_btn: ToyboxWidgets.ToyButton = null
var _record_split: HBoxContainer = null
var _record_btn: ToyboxWidgets.ToyButton = null
var _record_menu_btn: ToyboxWidgets.ToyButton = null
var _record_popover: RecordPopover = null
var _mute_btn: ToyboxWidgets.ToyButton = null
var _fullscreen_btn: ToyboxWidgets.ToyButton = null
var _settings_btn: ToyboxWidgets.ToyButton = null

var _frame_matte_root: Control = null
var _matte_top: ColorRect = null
var _matte_bottom: ColorRect = null
var _matte_left: ColorRect = null
var _matte_right: ColorRect = null
var _matte_border: ReferenceRect = null

var _telemetry_pill: PanelContainer = null
var _telemetry_label: Label = null

var _bottom_bar: PanelContainer = null
var _btn_deck: ToyboxWidgets.ToyButton = null
var _btn_play_pause: ToyboxWidgets.ToyButton = null
var _btn_next: ToyboxWidgets.ToyButton = null
var _btn_more: ToyboxWidgets.ToyButton = null

var _more_overlay: Control = null
var _more_panel: PanelContainer = null
var _more_grid: GridContainer = null
var _btn_studio: ToyboxWidgets.ToyButton = null
var _btn_prev: ToyboxWidgets.ToyButton = null
var _btn_shuffle: ToyboxWidgets.ToyButton = null
var _btn_camera: ToyboxWidgets.ToyButton = null
var _btn_speed: ToyboxWidgets.ToyButton = null
var _btn_drive: ToyboxWidgets.ToyButton = null
var _btn_siren: ToyboxWidgets.ToyButton = null

var _action_buttons: Array[ToyboxWidgets.ToyButton] = []
var _more_buttons: Array[ToyboxWidgets.ToyButton] = []
var _action_buttons_by_id: Dictionary = {}

var _car_focus_strip: CarFocusStrip = null
var _car_focus_btn: ToyboxWidgets.ToyButton = null
var _car_focus_open: bool = false
var _following_badge: PanelContainer = null
var _following_label: Label = null


func _init() -> void:
	name = "PlayHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ToyboxTheme.apply_to_control(self)
	_build_layout()
	_build_car_focus_ui()
	_refresh_favorite_button()
	_refresh_mute_button()
	_refresh_pause_button()
	_refresh_prev_button()
	_refresh_replay_button()
	_refresh_siren_visibility()


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		_wire_action_bar_focus()
		_update_frame_matte()
	elif what == NOTIFICATION_RESIZED:
		_update_frame_matte()


func update_scene_summary(
	scene: Variant,
	is_paused: bool,
	is_favorite: bool,
	has_emergency: bool,
	effective_camera_mode: String = ""
) -> void:
	_is_paused = is_paused
	_is_favorite = is_favorite
	_has_emergency = has_emergency

	var title_text := "Playhouse Show"
	var stage_text := "Over Sea"
	var cars_count := 6
	var lighting_text := "Day"
	var cam_mode := "auto"
	var sim_speed := 1.0

	if scene is SceneTypes.SceneData:
		var sc := scene as SceneTypes.SceneData
		title_text = sc.name if not sc.name.is_empty() else "Playhouse Show"
		stage_text = _resolve_stage_label(sc.stage_id)
		cars_count = sc.car_count
		lighting_text = sc.lighting_mode.capitalize() if not sc.lighting_mode.is_empty() else "Day"
		cam_mode = sc.camera_mode
		sim_speed = sc.sim_speed
	elif scene is Dictionary:
		var d := scene as Dictionary
		title_text = str(d.get("name", title_text))
		stage_text = _resolve_stage_label(str(d.get("stageId", d.get("stage_id", "over-sea"))))
		cars_count = int(d.get("carCount", d.get("car_count", 6)))
		lighting_text = str(d.get("lightingMode", d.get("lighting_mode", "day"))).capitalize()
		cam_mode = str(d.get("cameraMode", d.get("camera_mode", "auto")))
		sim_speed = float(d.get("simSpeed", d.get("sim_speed", 1.0)))

	if _title_label != null:
		_title_label.text = title_text
	if _stage_chip_lbl != null:
		_stage_chip_lbl.text = stage_text
	if _cars_chip_lbl != null:
		_cars_chip_lbl.text = "%d Cars" % maxi(1, cars_count)
	if _time_chip_lbl != null:
		_time_chip_lbl.text = lighting_text
	if _paused_tag != null:
		_paused_tag.visible = is_paused
	if _show_pill != null:
		_show_pill.visible = (not _clean_mode) and (_controls_visible or is_paused)

	if not effective_camera_mode.is_empty():
		cam_mode = effective_camera_mode

	_refresh_favorite_button()
	_refresh_pause_button()
	_refresh_camera_button(cam_mode)
	_refresh_speed_button(sim_speed)
	_refresh_siren_visibility()


func set_muted(muted: bool) -> void:
	_is_muted = muted
	_refresh_mute_button()


func set_can_prev(can_prev: bool) -> void:
	_can_prev = can_prev
	_refresh_prev_button()


func set_replay_pinned(pinned: bool) -> void:
	_replay_pinned = pinned
	if _pinned_tag != null:
		_pinned_tag.visible = _replay_pinned
	_refresh_replay_button()


func set_drive_mode_label(drive_mode: String) -> void:
	_drive_mode = drive_mode.strip_edges().to_lower()
	if _btn_drive == null:
		return
	var short_lbl: String = str(DRIVE_SHORT_LABELS.get(_drive_mode, "Auto"))
	_btn_drive.text = "Drive: %s" % short_lbl
	var fill := ToyboxTheme.ACCENT_MINT if _drive_mode != "auto" else ToyboxTheme.BG_SKY
	var text_col := Color.WHITE if _drive_mode != "auto" else ToyboxTheme.INK_DARK
	_btn_drive.accent_color = fill
	_btn_drive.text_color_override = text_col
	_btn_drive._update_styles()


func set_hud_telemetry(telemetry: Dictionary) -> void:
	if _telemetry_pill == null or _telemetry_label == null:
		return
	if telemetry.is_empty():
		_telemetry_pill.visible = false
		return

	var parts := PackedStringArray()
	var raw_tags: Variant = telemetry.get("hud", [])
	var tags: Array = raw_tags if raw_tags is Array else []

	var lap_total := int(telemetry.get("lapTotal", 0))
	if lap_total > 0 and (tags.is_empty() or tags.has("lap-counter")):
		var lap_cur := clampi(int(telemetry.get("lapCurrent", 1)), 1, lap_total)
		parts.append("LAP %d/%d" % [lap_cur, lap_total])

	if telemetry.has("catches"):
		var catches := int(telemetry.get("catches", 0))
		parts.append("%d CATCHES" % catches)

	if telemetry.has("survivors"):
		var surv := int(telemetry.get("survivors", 0))
		parts.append("%d SURVIVORS" % surv)
	elif tags.has("group-status"):
		var total := int(telemetry.get("totalCount", 0))
		if total > 0:
			var alive := int(telemetry.get("aliveCount", total))
			parts.append("%d/%d LEFT" % [alive, total])

	if telemetry.has("progress"):
		var prog := clampf(float(telemetry.get("progress", 0.0)), 0.0, 1.0)
		parts.append("%d%%" % int(roundf(prog * 100.0)))

	var timer_sec := float(telemetry.get("countdownSec", telemetry.get("timerSec", 0.0)))
	if timer_sec > 0.0 and (tags.is_empty() or tags.has("countdown") or telemetry.has("timerSec")):
		parts.append(_format_timer_text(timer_sec))

	var pts := float(telemetry.get("leaderScore", 0.0))
	if pts > 0.0 and tags.has("score-feed"):
		parts.append("%d PTS" % int(roundf(pts)))

	if parts.is_empty():
		_telemetry_pill.visible = false
		return

	_telemetry_label.text = "  •  ".join(parts)
	_telemetry_pill.visible = not _clean_mode


func set_fps_badge(visible_flag: bool, fps: int) -> void:
	_pin_fps = visible_flag
	if _fps_badge != null:
		_fps_badge.visible = visible_flag and not _clean_mode
	if _fps_label != null:
		_fps_label.text = "%d FPS" % maxi(0, fps)


func set_stream_status(available: bool, text: String, active: bool) -> void:
	_stream_available = available
	_stream_active = active
	if _stream_btn == null:
		return
	_stream_btn.visible = available and _controls_visible and not _clean_mode
	var clean_text := text.strip_edges()
	_stream_btn.text = clean_text if not clean_text.is_empty() else ("Streaming" if active else "Stream Ready")
	_stream_btn.accent_color = ToyboxTheme.ACCENT_MINT if active else ToyboxTheme.ACCENT_SKY
	_stream_btn.text_color_override = Color.WHITE
	_stream_btn._update_styles()


func set_remote_status(connected: bool, room_code: String) -> void:
	_remote_connected = connected
	var clean_code := RemoteReceiver.normalize_room_code(room_code)
	_remote_active = connected and not clean_code.is_empty()
	if _remote_btn == null:
		return
	_remote_btn.visible = _remote_active and _controls_visible and not _clean_mode
	if not _remote_active:
		return
	var formatted := _format_room_code(room_code)
	_remote_btn.text = "Remote • %s" % formatted
	_remote_btn.accent_color = ToyboxTheme.ACCENT_MINT
	_remote_btn.text_color_override = Color.WHITE
	_remote_btn._update_styles()


func set_controls_visible(vis: bool) -> void:
	_controls_visible = vis
	var eff: bool = vis and not _clean_mode
	if _bottom_bar != null:
		_bottom_bar.visible = eff
		_bottom_bar.mouse_filter = Control.MOUSE_FILTER_STOP if eff else Control.MOUSE_FILTER_IGNORE
	if _show_pill != null:
		_show_pill.visible = (not _clean_mode) and (vis or _is_paused)
		_show_pill.mouse_filter = Control.MOUSE_FILTER_STOP if _show_pill.visible else Control.MOUSE_FILTER_IGNORE
	if _remote_btn != null:
		_remote_btn.visible = eff and _remote_active
	if _record_split != null:
		_record_split.visible = eff and _recording_supported
	if _fullscreen_btn != null:
		_fullscreen_btn.visible = eff
	if _settings_btn != null:
		_settings_btn.visible = eff
	if _stream_btn != null:
		_stream_btn.visible = eff and _stream_available
	if _fps_badge != null:
		_fps_badge.visible = _pin_fps and not _clean_mode
	if _car_focus_btn != null:
		_car_focus_btn.visible = eff
	if _car_focus_strip != null:
		_car_focus_strip.visible = eff and _car_focus_open
	if _following_badge != null:
		_following_badge.visible = (not _clean_mode) and (not _following_label.text.is_empty()) and (not _car_focus_open)
	if not eff:
		close_record_menu()
		close_more_menu()
		ToyboxWidgets.ToyTooltip.hide_active()
	if not eff and is_inside_tree():
		var vp := get_viewport()
		var owner := vp.gui_get_focus_owner() if vp != null else null
		if owner != null and is_ancestor_of(owner):
			owner.release_focus()


func are_controls_visible() -> bool:
	return _controls_visible and not _clean_mode


func set_clean_mode(enabled: bool) -> void:
	_clean_mode = enabled
	if enabled:
		close_record_menu()
		close_more_menu()
		ToyboxWidgets.ToyTooltip.hide_active()
		if _telemetry_pill != null:
			_telemetry_pill.visible = false
	elif _telemetry_pill != null and _telemetry_label != null and not _telemetry_label.text.is_empty():
		_telemetry_pill.visible = true
	set_controls_visible(_controls_visible)
	_sync_record_popover()


func _build_car_focus_ui() -> void:
	_car_focus_btn = ToyboxWidgets.ToyButton.make("Cars", ToyboxTheme.ACCENT_SKY, "", Color.WHITE, 40.0)
	_car_focus_btn.name = "CarFocusToggleBtn"
	_car_focus_btn.anchor_left = 0.0
	_car_focus_btn.anchor_top = 0.0
	_car_focus_btn.offset_left = 24.0
	_car_focus_btn.offset_top = 112.0
	_car_focus_btn.custom_minimum_size = Vector2(96.0, 40.0)
	_car_focus_btn.pressed.connect(_on_car_focus_toggle_pressed)
	add_child(_car_focus_btn)

	_following_badge = PanelContainer.new()
	_following_badge.visible = false
	_following_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_following_badge.anchor_left = 0.0
	_following_badge.anchor_top = 0.0
	_following_badge.offset_left = 128.0
	_following_badge.offset_top = 116.0
	var b_style := ToyboxTheme.make_panel_style(Color(0.08, 0.14, 0.24, 0.86), ToyboxTheme.ACCENT_SKY, 12, 2, 2)
	b_style.content_margin_left = 12.0
	b_style.content_margin_right = 12.0
	b_style.content_margin_top = 5.0
	b_style.content_margin_bottom = 5.0
	_following_badge.add_theme_stylebox_override("panel", b_style)
	_following_label = Label.new()
	_following_label.text = ""
	_following_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_following_label.add_theme_font_size_override("font_size", 14)
	_following_label.add_theme_color_override("font_color", Color(0.75, 0.94, 1.0))
	_following_badge.add_child(_following_label)
	add_child(_following_badge)

	_car_focus_strip = CarFocusStrip.new()
	_car_focus_strip.anchor_left = 0.0
	_car_focus_strip.anchor_top = 0.0
	_car_focus_strip.offset_left = 24.0
	_car_focus_strip.offset_top = 160.0
	_car_focus_strip.racer_selected.connect(func(rid: String) -> void:
		focus_racer_selected.emit(rid)
	)
	_car_focus_strip.close_requested.connect(func() -> void:
		_car_focus_open = false
		_car_focus_strip.visible = false
		if _car_focus_btn != null and _car_focus_btn.is_inside_tree():
			_car_focus_btn.grab_focus()
	)
	add_child(_car_focus_strip)


func _on_car_focus_toggle_pressed() -> void:
	_car_focus_open = not _car_focus_open
	var eff: bool = _controls_visible and not _clean_mode
	if _car_focus_strip != null:
		_car_focus_strip.visible = eff and _car_focus_open
		if _car_focus_strip.visible:
			_car_focus_strip.focus_first_row()
	if _following_badge != null:
		_following_badge.visible = (not _clean_mode) and (not _following_label.text.is_empty()) and (not _car_focus_open)


func update_car_focus_list(sorted_racers: Array, locked_racer_id: String) -> void:
	if _car_focus_strip != null:
		_car_focus_strip.update_racers(sorted_racers, locked_racer_id)
	var badge_text: String = ""
	if not locked_racer_id.is_empty():
		for r_any in sorted_racers:
			var r := r_any as StartingGrid.GridRacerState
			if r != null and r.id == locked_racer_id:
				var dname: String = r.customization.name if (r.customization != null and not r.customization.name.is_empty()) else r.name
				badge_text = "Following: %s" % dname.left(18)
				break
	if _following_label != null:
		_following_label.text = badge_text
	if _following_badge != null:
		_following_badge.visible = (not _clean_mode) and (not badge_text.is_empty()) and (not _car_focus_open)


func is_clean_mode() -> bool:
	return _clean_mode


func is_record_menu_open() -> bool:
	return _record_popover != null and _record_popover.is_open()


func close_record_menu() -> void:
	if _record_popover != null:
		_record_popover.close()


func is_more_menu_open() -> bool:
	return _more_overlay != null and _more_overlay.visible


func open_more_menu() -> void:
	if _more_overlay == null:
		return
	close_record_menu()
	_refresh_prev_button()
	_refresh_siren_visibility()
	if _btn_studio != null:
		_btn_studio.visible = _studio_enabled
	_more_overlay.visible = true
	_refresh_more_button_style()
	_wire_more_menu_focus()
	if is_inside_tree():
		ToyboxWidgets.FocusHelper.grab_first_focus(_more_buttons)


func close_more_menu(restore_focus: bool = false) -> void:
	if _more_overlay == null or not _more_overlay.visible:
		return
	_more_overlay.visible = false
	ToyboxWidgets.ToyTooltip.hide_active()
	_refresh_more_button_style()
	if restore_focus and is_inside_tree() and _btn_more != null and _btn_more.visible:
		_btn_more.grab_focus()


func set_recording_supported(supported: bool) -> void:
	_recording_supported = supported
	if _record_split != null:
		_record_split.visible = supported and _controls_visible and not _clean_mode
	if not supported:
		close_record_menu()


func set_recording_state(status: String, elapsed_sec: float) -> void:
	_recording_status = status
	_recording_elapsed_sec = maxf(0.0, elapsed_sec)
	_refresh_record_buttons()
	_sync_record_popover()


func set_recording_options(
	framing: String,
	fmt: String,
	mp4_ok: bool,
	webm_ok: bool,
	save_label: String
) -> void:
	_recording_framing = framing
	_recording_format = fmt
	_mp4_supported = mp4_ok
	_webm_supported = webm_ok
	_recording_save_label = save_label
	_update_frame_matte()
	_sync_record_popover()


func set_studio_enabled(enabled: bool) -> void:
	var changed: bool = (_studio_enabled != enabled)
	_studio_enabled = enabled
	if _btn_studio != null:
		_btn_studio.visible = _studio_enabled
	if changed:
		_wire_more_menu_focus()


func focus_primary_button() -> void:
	if not is_inside_tree() or not _controls_visible:
		return
	if _btn_play_pause != null and _btn_play_pause.visible:
		_btn_play_pause.grab_focus()
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_action_buttons)


func get_action_button(id: String) -> ToyboxWidgets.ToyButton:
	return _action_buttons_by_id.get(id, null) as ToyboxWidgets.ToyButton


func _build_layout() -> void:
	_replay_hold_timer = Timer.new()
	_replay_hold_timer.name = "ReplayHoldTimer"
	_replay_hold_timer.one_shot = true
	_replay_hold_timer.wait_time = REPLAY_HOLD_PIN_SEC
	_replay_hold_timer.timeout.connect(_on_replay_hold_timeout)
	add_child(_replay_hold_timer)

	_build_frame_matte()
	_build_top_bar()
	_build_telemetry_pill()
	_build_bottom_action_bar()
	_build_more_popover()
	_build_record_popover()


func _build_frame_matte() -> void:
	_frame_matte_root = Control.new()
	_frame_matte_root.name = "FrameMatte"
	_frame_matte_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame_matte_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_matte_root.visible = false
	add_child(_frame_matte_root)

	var matte_color := Color(0.05, 0.08, 0.14, 0.62)
	_matte_top = _make_matte_rect(matte_color)
	_matte_bottom = _make_matte_rect(matte_color)
	_matte_left = _make_matte_rect(matte_color)
	_matte_right = _make_matte_rect(matte_color)

	_matte_border = ReferenceRect.new()
	_matte_border.editor_only = false
	_matte_border.border_color = Color(1.0, 1.0, 1.0, 0.65)
	_matte_border.border_width = 2.0
	_matte_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_matte_root.add_child(_matte_border)


func _make_matte_rect(col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_matte_root.add_child(r)
	return r


func _update_frame_matte() -> void:
	if _frame_matte_root == null:
		return
	if OS.has_feature("web") or _recording_framing == ViewportRecorderController.FRAMING_FILL:
		_frame_matte_root.visible = false
		return
	var sz: Vector2 = size
	if sz.x <= 2.0 or sz.y <= 2.0:
		_frame_matte_root.visible = false
		return
	var crop: Rect2i = ViewportRecorderController.compute_crop_rect(
		Vector2i(int(roundf(sz.x)), int(roundf(sz.y))),
		_recording_framing
	)
	var x0: float = float(crop.position.x)
	var y0: float = float(crop.position.y)
	var w: float = float(crop.size.x)
	var h: float = float(crop.size.y)

	_matte_top.position = Vector2(0.0, 0.0)
	_matte_top.size = Vector2(sz.x, maxf(0.0, y0))
	_matte_bottom.position = Vector2(0.0, y0 + h)
	_matte_bottom.size = Vector2(sz.x, maxf(0.0, sz.y - (y0 + h)))
	_matte_left.position = Vector2(0.0, y0)
	_matte_left.size = Vector2(maxf(0.0, x0), h)
	_matte_right.position = Vector2(x0 + w, y0)
	_matte_right.size = Vector2(maxf(0.0, sz.x - (x0 + w)), h)
	_matte_border.position = Vector2(x0, y0)
	_matte_border.size = Vector2(w, h)
	_frame_matte_root.visible = true


func _build_record_popover() -> void:
	_record_popover = RecordPopover.new()
	_record_popover.framing_selected.connect(func(f: String) -> void: record_framing_selected.emit(f))
	_record_popover.format_selected.connect(func(t: String) -> void: record_format_selected.emit(t))
	_record_popover.clean_mode_requested.connect(func() -> void: clean_mode_toggled.emit())
	add_child(_record_popover)
	_sync_record_popover()


func _build_top_bar() -> void:
	var top_row := HBoxContainer.new()
	top_row.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_row.offset_left = 24.0
	top_row.offset_right = -24.0
	top_row.offset_top = 18.0
	top_row.offset_bottom = 112.0
	top_row.add_theme_constant_override("separation", 12)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_row)

	_build_show_pill(top_row)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)

	_build_status_strip(top_row)


func _build_show_pill(parent_row: HBoxContainer) -> void:
	_show_pill = PanelContainer.new()
	_show_pill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_show_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_show_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ToyboxWidgets.ToyTooltip.attach(_show_pill, "Open Shows")
	_show_pill.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 18, 3, 5)
	)
	_show_pill.gui_input.connect(_on_show_pill_gui_input)
	_show_pill.mouse_entered.connect(_on_show_pill_hover.bind(true))
	_show_pill.mouse_exited.connect(_on_show_pill_hover.bind(false))
	parent_row.add_child(_show_pill)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_show_pill.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 12)
	margin.add_child(hbox)

	var info_col := VBoxContainer.new()
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_theme_constant_override("separation", 6)
	hbox.add_child(info_col)

	_title_label = Label.new()
	_title_label.text = "Playhouse Show"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eb_font := ToyboxTheme.get_font_extrabold()
	if eb_font != null:
		_title_label.add_theme_font_override("font", eb_font)
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	info_col.add_child(_title_label)

	var chips_row := HBoxContainer.new()
	chips_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips_row.add_theme_constant_override("separation", 8)
	info_col.add_child(chips_row)

	_stage_chip_lbl = _make_chip_badge(chips_row, "Over Sea", ToyboxTheme.BG_SKY)
	_cars_chip_lbl = _make_chip_badge(chips_row, "6 Cars", ToyboxTheme.BG_SKY)
	_time_chip_lbl = _make_chip_badge(chips_row, "Day", ToyboxTheme.BG_SKY)

	_paused_tag = PanelContainer.new()
	_paused_tag.visible = false
	_paused_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_paused_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paused_sb := ToyboxTheme.make_panel_style(ToyboxTheme.ACCENT_SUN, ToyboxTheme.BORDER_INK, 10, 2, 2)
	paused_sb.content_margin_left = 10.0
	paused_sb.content_margin_right = 10.0
	paused_sb.content_margin_top = 4.0
	paused_sb.content_margin_bottom = 4.0
	_paused_tag.add_theme_stylebox_override("panel", paused_sb)
	hbox.add_child(_paused_tag)

	var paused_lbl := Label.new()
	paused_lbl.text = "PAUSED"
	paused_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if eb_font != null:
		paused_lbl.add_theme_font_override("font", eb_font)
	paused_lbl.add_theme_font_size_override("font_size", 14)
	paused_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	_paused_tag.add_child(paused_lbl)

	_pinned_tag = PanelContainer.new()
	_pinned_tag.visible = false
	_pinned_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_pinned_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pinned_sb := ToyboxTheme.make_panel_style(ToyboxTheme.ACCENT_TANGERINE, ToyboxTheme.BORDER_INK, 10, 2, 2)
	pinned_sb.content_margin_left = 10.0
	pinned_sb.content_margin_right = 10.0
	pinned_sb.content_margin_top = 4.0
	pinned_sb.content_margin_bottom = 4.0
	_pinned_tag.add_theme_stylebox_override("panel", pinned_sb)
	hbox.add_child(_pinned_tag)

	var pinned_lbl := Label.new()
	pinned_lbl.text = "PINNED"
	pinned_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if eb_font != null:
		pinned_lbl.add_theme_font_override("font", eb_font)
	pinned_lbl.add_theme_font_size_override("font_size", 14)
	pinned_lbl.add_theme_color_override("font_color", Color.WHITE)
	_pinned_tag.add_child(pinned_lbl)

	_fav_btn = ToyboxWidgets.ToyButton.make("", ToyboxTheme.BG_SKY, "star", ToyboxTheme.INK_DARK, 40.0)
	_fav_btn.custom_minimum_size = Vector2(44.0, 40.0)
	_fav_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ToyboxWidgets.ToyTooltip.attach(_fav_btn, "Favorite Scene")
	_fav_btn.pressed.connect(func() -> void: favorite_toggled.emit())
	hbox.add_child(_fav_btn)


func _make_chip_badge(parent_box: HBoxContainer, initial_text: String, bg: Color) -> Label:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := ToyboxTheme.make_panel_style(bg, ToyboxTheme.INK_MUTED, 11, 2, 1)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	pill.add_theme_stylebox_override("panel", sb)
	parent_box.add_child(pill)

	var lbl := Label.new()
	lbl.text = initial_text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_font := ToyboxTheme.get_font_bold()
	if b_font != null:
		lbl.add_theme_font_override("font", b_font)
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	pill.add_child(lbl)
	return lbl


func _build_status_strip(parent_row: HBoxContainer) -> void:
	var strip := HBoxContainer.new()
	strip.custom_minimum_size = Vector2(0.0, 46.0)
	strip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	strip.add_theme_constant_override("separation", 8)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent_row.add_child(strip)

	_fps_badge = PanelContainer.new()
	_fps_badge.visible = false
	_fps_badge.size_flags_vertical = Control.SIZE_FILL
	_fps_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fps_sb := ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.ACCENT_MINT, 14, 3, 3)
	fps_sb.content_margin_left = 12.0
	fps_sb.content_margin_right = 12.0
	fps_sb.content_margin_top = 6.0
	fps_sb.content_margin_bottom = 6.0
	_fps_badge.add_theme_stylebox_override("panel", fps_sb)
	strip.add_child(_fps_badge)

	_fps_label = Label.new()
	_fps_label.text = "60 FPS"
	_fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_font := ToyboxTheme.get_font_bold()
	if b_font != null:
		_fps_label.add_theme_font_override("font", b_font)
	_fps_label.add_theme_font_size_override("font_size", 15)
	_fps_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	_fps_badge.add_child(_fps_label)

	_stream_btn = ToyboxWidgets.ToyButton.make("Stream Ready", ToyboxTheme.ACCENT_SKY, "wifi", Color.WHITE, 46.0)
	_stream_btn.visible = false
	_stream_btn.size_flags_vertical = Control.SIZE_FILL
	_stream_btn.add_theme_font_size_override("font_size", 15)
	_stream_btn.pressed.connect(func() -> void: stream_status_pressed.emit())
	strip.add_child(_stream_btn)

	_remote_btn = ToyboxWidgets.ToyButton.make("Remote • ------", ToyboxTheme.BG_CREAM, "tv", ToyboxTheme.INK_DARK, 46.0)
	_remote_btn.visible = false
	_remote_btn.size_flags_vertical = Control.SIZE_FILL
	_remote_btn.add_theme_font_size_override("font_size", 15)
	_remote_btn.pressed.connect(func() -> void: remote_status_pressed.emit())
	strip.add_child(_remote_btn)

	_record_split = HBoxContainer.new()
	_record_split.visible = _recording_supported
	_record_split.size_flags_vertical = Control.SIZE_FILL
	_record_split.add_theme_constant_override("separation", 2)
	_record_split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(_record_split)

	_record_btn = ToyboxWidgets.ToyButton.make("Rec", ToyboxTheme.BG_CREAM, "record", ToyboxTheme.ACCENT_RED, 46.0)
	_record_btn.size_flags_vertical = Control.SIZE_FILL
	_record_btn.add_theme_font_size_override("font_size", 15)
	ToyboxWidgets.ToyTooltip.attach(_record_btn, "Start Recording (J)")
	_record_btn.pressed.connect(func() -> void: record_toggle_pressed.emit())
	_record_split.add_child(_record_btn)

	_record_menu_btn = ToyboxWidgets.ToyButton.make("", ToyboxTheme.BG_CREAM, "chevron_down", ToyboxTheme.INK_DARK, 46.0)
	_record_menu_btn.custom_minimum_size = Vector2(38.0, 46.0)
	_record_menu_btn.size_flags_vertical = Control.SIZE_FILL
	ToyboxWidgets.ToyTooltip.attach(_record_menu_btn, "Capture & Framing Options")
	_record_menu_btn.pressed.connect(_on_record_menu_btn_pressed)
	_record_split.add_child(_record_menu_btn)

	_fullscreen_btn = ToyboxWidgets.ToyButton.make("", ToyboxTheme.BG_CREAM, "fullscreen", ToyboxTheme.INK_DARK, 46.0)
	_fullscreen_btn.custom_minimum_size = Vector2(46.0, 46.0)
	_fullscreen_btn.size_flags_vertical = Control.SIZE_FILL
	ToyboxWidgets.ToyTooltip.attach(_fullscreen_btn, "Toggle Fullscreen (F11)")
	_fullscreen_btn.pressed.connect(func() -> void: fullscreen_pressed.emit())
	strip.add_child(_fullscreen_btn)

	_settings_btn = ToyboxWidgets.ToyButton.make("", ToyboxTheme.BG_CREAM, "settings", ToyboxTheme.INK_DARK, 46.0)
	_settings_btn.custom_minimum_size = Vector2(46.0, 46.0)
	_settings_btn.size_flags_vertical = Control.SIZE_FILL
	ToyboxWidgets.ToyTooltip.attach(_settings_btn, "Settings")
	_settings_btn.pressed.connect(func() -> void: settings_pressed.emit())
	strip.add_child(_settings_btn)


func _build_telemetry_pill() -> void:
	_telemetry_pill = PanelContainer.new()
	_telemetry_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_telemetry_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_telemetry_pill.offset_top = 114.0
	_telemetry_pill.offset_bottom = 154.0
	_telemetry_pill.visible = false
	_telemetry_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.ACCENT_SKY, 16, 3, 4)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	_telemetry_pill.add_theme_stylebox_override("panel", sb)
	add_child(_telemetry_pill)

	_telemetry_label = Label.new()
	_telemetry_label.text = ""
	_telemetry_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_telemetry_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eb_font := ToyboxTheme.get_font_extrabold()
	if eb_font != null:
		_telemetry_label.add_theme_font_override("font", eb_font)
	_telemetry_label.add_theme_font_size_override("font_size", 18)
	_telemetry_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	_telemetry_pill.add_child(_telemetry_label)


func _build_bottom_action_bar() -> void:
	var bar_anchor := HBoxContainer.new()
	bar_anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar_anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar_anchor.offset_top = -78.0
	bar_anchor.offset_bottom = -12.0
	bar_anchor.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar_anchor)

	_bottom_bar = PanelContainer.new()
	_bottom_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bottom_bar.size_flags_vertical = Control.SIZE_FILL
	_bottom_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	var bar_sb := ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 20, 3, 5)
	bar_sb.content_margin_left = 12.0
	bar_sb.content_margin_right = 12.0
	bar_sb.content_margin_top = 8.0
	bar_sb.content_margin_bottom = 8.0
	_bottom_bar.add_theme_stylebox_override("panel", bar_sb)
	bar_anchor.add_child(_bottom_bar)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_bar.add_child(hbox)

	_btn_deck = _add_primary_button(hbox, "deck", "Shows", ToyboxTheme.ACCENT_SKY, "tv", Color.WHITE, Callable(self, &"_emit_deck"), 124.0)
	ToyboxWidgets.ToyTooltip.attach(_btn_deck, "Choose a Show or Mix Your Own")
	_btn_play_pause = _add_primary_button(hbox, "play_pause", "Pause", ToyboxTheme.ACCENT_SUN, "pause", ToyboxTheme.INK_DARK, Callable(self, &"_emit_pause_play"), 124.0)
	_btn_next = _add_primary_button(hbox, "next", "Next", ToyboxTheme.ACCENT_TANGERINE, "next", Color.WHITE, Callable(self, &"_emit_next"), 118.0)
	ToyboxWidgets.ToyTooltip.attach(_btn_next, "Next Race")
	_mute_btn = _add_primary_button(hbox, "mute", "Mute", ToyboxTheme.BG_SKY, "volume_on", ToyboxTheme.INK_DARK, Callable(self, &"_emit_mute"), 116.0)
	ToyboxWidgets.ToyTooltip.attach(_mute_btn, "Mute Audio")
	_btn_more = _add_primary_button(hbox, "more", "More", ToyboxTheme.BG_CREAM, "chevron_down", ToyboxTheme.INK_DARK, Callable(self, &"_on_more_btn_pressed"), 102.0)
	ToyboxWidgets.ToyTooltip.attach(_btn_more, "Camera, Replay, Speed & Controls")


func _add_primary_button(
	parent_box: HBoxContainer,
	id: String,
	label_text: String,
	fill: Color,
	icon_name: String,
	text_color: Color,
	handler: Callable,
	min_width: float
) -> ToyboxWidgets.ToyButton:
	var btn := ToyboxWidgets.ToyButton.make(label_text, fill, icon_name, text_color, 46.0)
	btn.custom_minimum_size = Vector2(min_width, 46.0)
	btn.focus_mode = Control.FOCUS_ALL
	var eb_font := ToyboxTheme.get_font_extrabold()
	if eb_font != null:
		btn.add_theme_font_override("font", eb_font)
	btn.add_theme_font_size_override("font_size", 17)
	btn.pressed.connect(handler)
	parent_box.add_child(btn)
	_action_buttons.append(btn)
	_action_buttons_by_id[id] = btn
	return btn


func _build_more_popover() -> void:
	_more_overlay = Control.new()
	_more_overlay.name = "MoreActionsPopover"
	_more_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_more_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_more_overlay.visible = false
	_more_overlay.gui_input.connect(_on_more_overlay_gui_input)
	add_child(_more_overlay)

	var anchor := HBoxContainer.new()
	anchor.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	anchor.grow_vertical = Control.GROW_DIRECTION_BEGIN
	anchor.offset_top = -310.0
	anchor.offset_bottom = -88.0
	anchor.alignment = BoxContainer.ALIGNMENT_CENTER
	anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_more_overlay.add_child(anchor)

	_more_panel = PanelContainer.new()
	_more_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_more_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	_more_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 20, 3, 6)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	_more_panel.add_theme_stylebox_override("panel", sb)
	anchor.add_child(_more_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_more_panel.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "MORE CONTROLS"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var eb_font := ToyboxTheme.get_font_extrabold()
	if eb_font != null:
		hdr.add_theme_font_override("font", eb_font)
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vbox.add_child(hdr)

	_more_grid = GridContainer.new()
	_more_grid.columns = 2
	_more_grid.add_theme_constant_override("h_separation", 10)
	_more_grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(_more_grid)

	_btn_camera = _add_more_button("camera", "Cam: Auto", ToyboxTheme.BG_SKY, "camera", ToyboxTheme.INK_DARK, Callable(self, &"_emit_camera"))
	_btn_shuffle = _add_more_button("shuffle", "Replay", ToyboxTheme.ACCENT_SKY, "shuffle", Color.WHITE, Callable(self, &"_emit_shuffle"))
	_action_buttons_by_id["replay"] = _btn_shuffle
	_btn_shuffle.button_down.connect(_on_replay_button_down)
	_btn_shuffle.button_up.connect(_on_replay_button_up)
	_btn_speed = _add_more_button("speed", "Speed: 1.0x", ToyboxTheme.BG_SKY, "sliders", ToyboxTheme.INK_DARK, Callable(self, &"_emit_speed"))
	_btn_drive = _add_more_button("drive", "Drive: Simple", ToyboxTheme.BG_SKY, "drive", ToyboxTheme.INK_DARK, Callable(self, &"_emit_drive"))
	_btn_prev = _add_more_button("prev", "Prev Race", ToyboxTheme.BG_SKY, "back", ToyboxTheme.INK_DARK, Callable(self, &"_emit_prev"))
	_btn_prev.visible = false
	ToyboxWidgets.ToyTooltip.attach(_btn_prev, "Return to Previous Race")
	_btn_siren = _add_more_button("siren", "Siren Pulse", ToyboxTheme.ACCENT_RED, "siren", Color.WHITE, Callable(self, &"_emit_siren"))
	_btn_siren.visible = false
	ToyboxWidgets.ToyTooltip.attach(_btn_siren, "Pulse Emergency Siren")
	_btn_studio = _add_more_button("studio", "Design Studio", ToyboxTheme.ACCENT_GRAPE, "studio", Color.WHITE, Callable(self, &"_emit_studio"))
	_btn_studio.visible = false


func _add_more_button(
	id: String,
	label_text: String,
	fill: Color,
	icon_name: String,
	text_color: Color,
	handler: Callable
) -> ToyboxWidgets.ToyButton:
	var btn := ToyboxWidgets.ToyButton.make(label_text, fill, icon_name, text_color, 44.0)
	btn.custom_minimum_size = Vector2(182.0, 44.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 15)
	btn.pressed.connect(handler)
	_more_grid.add_child(btn)
	_more_buttons.append(btn)
	_action_buttons_by_id[id] = btn
	return btn


func _wire_action_bar_focus() -> void:
	if not is_inside_tree():
		return
	var visible_btns: Array = []
	for btn in _action_buttons:
		if btn == null:
			continue
		if btn.visible:
			if not btn.is_inside_tree():
				return
			btn.focus_mode = Control.FOCUS_ALL
			visible_btns.append(btn)
		else:
			btn.focus_mode = Control.FOCUS_NONE
			btn.focus_neighbor_left = NodePath("")
			btn.focus_neighbor_right = NodePath("")
	if not visible_btns.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(visible_btns, true)


func _wire_more_menu_focus() -> void:
	if not is_inside_tree():
		return
	var visible_btns: Array = []
	for btn in _more_buttons:
		if btn == null:
			continue
		if btn.visible:
			if not btn.is_inside_tree():
				return
			btn.focus_mode = Control.FOCUS_ALL
			visible_btns.append(btn)
		else:
			btn.focus_mode = Control.FOCUS_NONE
			btn.focus_neighbor_left = NodePath("")
			btn.focus_neighbor_right = NodePath("")
			btn.focus_neighbor_top = NodePath("")
			btn.focus_neighbor_bottom = NodePath("")
	if not visible_btns.is_empty():
		ToyboxWidgets.FocusHelper.wire_grid(visible_btns, 2, true)


func _refresh_more_button_style() -> void:
	if _btn_more == null:
		return
	var is_open: bool = is_more_menu_open()
	_btn_more.accent_color = ToyboxTheme.ACCENT_SKY if is_open else ToyboxTheme.BG_CREAM
	_btn_more.text_color_override = Color.WHITE if is_open else ToyboxTheme.INK_DARK
	_btn_more._update_styles()


func _refresh_favorite_button() -> void:
	if _fav_btn == null:
		return
	_fav_btn.accent_color = ToyboxTheme.ACCENT_SUN if _is_favorite else ToyboxTheme.BG_SKY
	_fav_btn.text_color_override = ToyboxTheme.INK_DARK
	_fav_btn._update_styles()


func _refresh_mute_button() -> void:
	if _mute_btn == null:
		return
	if _is_muted:
		_mute_btn.text = "Muted"
		_mute_btn.accent_color = ToyboxTheme.ACCENT_RED
		_mute_btn.text_color_override = Color.WHITE
		_mute_btn.icon = ToyboxTheme.get_icon("volume_off")
		ToyboxWidgets.ToyTooltip.attach(_mute_btn, "Unmute Audio")
	else:
		_mute_btn.text = "Mute"
		_mute_btn.accent_color = ToyboxTheme.BG_SKY
		_mute_btn.text_color_override = ToyboxTheme.INK_DARK
		_mute_btn.icon = ToyboxTheme.get_icon("volume_on")
		ToyboxWidgets.ToyTooltip.attach(_mute_btn, "Mute Audio")
	_mute_btn._update_styles()


func _on_show_pill_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			deck_pressed.emit()
			if _show_pill != null:
				_show_pill.accept_event()


func _on_show_pill_hover(hovered: bool) -> void:
	if _show_pill == null:
		return
	var fill := ToyboxTheme.BG_SKY if hovered else ToyboxTheme.BG_CREAM
	_show_pill.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(fill, ToyboxTheme.BORDER_INK, 18, 3, 5)
	)


func _refresh_pause_button() -> void:
	if _btn_play_pause == null:
		return
	if _is_paused:
		_btn_play_pause.text = "Play"
		_btn_play_pause.accent_color = ToyboxTheme.ACCENT_MINT
		_btn_play_pause.text_color_override = Color.WHITE
		var play_tex := ToyboxTheme.get_icon("play")
		if play_tex != null:
			_btn_play_pause.icon = play_tex
	else:
		_btn_play_pause.text = "Pause"
		_btn_play_pause.accent_color = ToyboxTheme.ACCENT_SUN
		_btn_play_pause.text_color_override = ToyboxTheme.INK_DARK
		var pause_tex := ToyboxTheme.get_icon("pause")
		if pause_tex != null:
			_btn_play_pause.icon = pause_tex
	_btn_play_pause._update_styles()


func _refresh_prev_button() -> void:
	if _btn_prev == null:
		return
	_btn_prev.visible = _can_prev
	_btn_prev.disabled = not _can_prev
	_btn_prev._update_styles()
	if is_more_menu_open():
		_wire_more_menu_focus()


func _refresh_replay_button() -> void:
	if _btn_shuffle == null:
		return
	if _replay_pinned:
		_btn_shuffle.text = "Pinned"
		_btn_shuffle.accent_color = ToyboxTheme.ACCENT_SUN
		_btn_shuffle.text_color_override = ToyboxTheme.INK_DARK
		var lock_tex := ToyboxTheme.get_icon("lock")
		if lock_tex != null:
			_btn_shuffle.icon = lock_tex
		ToyboxWidgets.ToyTooltip.attach(
			_btn_shuffle,
			"Setup Pinned — Tap: Replay new track · Hold: Unpin"
		)
	else:
		_btn_shuffle.text = "Replay"
		_btn_shuffle.accent_color = ToyboxTheme.ACCENT_SKY
		_btn_shuffle.text_color_override = Color.WHITE
		var shuf_tex := ToyboxTheme.get_icon("shuffle")
		if shuf_tex != null:
			_btn_shuffle.icon = shuf_tex
		ToyboxWidgets.ToyTooltip.attach(
			_btn_shuffle,
			"Tap: Same setup, new track · Hold: Pin setup"
		)
	_btn_shuffle._update_styles()


func _refresh_camera_button(cam_mode: String) -> void:
	if _btn_camera == null:
		return
	var clean := cam_mode.strip_edges().to_lower()
	var short_lbl := str(CAMERA_SHORT_LABELS.get(clean, "Auto"))
	_btn_camera.text = "Cam: %s" % short_lbl


static func format_speed_label(sim_speed: float) -> String:
	var clamped := SceneCatalogLoader.clamp_sim_speed(sim_speed)
	if is_equal_approx(clamped, roundf(clamped)) or absf(clamped * 10.0 - roundf(clamped * 10.0)) < 0.01:
		return "%.1fx" % clamped
	return "%.2fx" % clamped


func _refresh_speed_button(sim_speed: float) -> void:
	if _btn_speed == null:
		return
	_btn_speed.text = "Speed: %s" % format_speed_label(sim_speed)


func _refresh_siren_visibility() -> void:
	if _btn_siren == null:
		return
	_btn_siren.visible = _has_emergency
	if is_more_menu_open():
		_wire_more_menu_focus()


func _resolve_stage_label(stage_id: String) -> String:
	var cat := SceneCatalogLoader.load_catalog()
	if cat != null and cat.has_stage(stage_id):
		var meta := cat.get_stage(stage_id)
		if meta != null and not meta.name.is_empty():
			return meta.name
	return stage_id.replace("-", " ").capitalize()


static func _format_room_code(code: String) -> String:
	var clean := RemoteReceiver.normalize_room_code(code)
	if clean.is_empty():
		return "------"
	if clean.length() <= 3:
		return clean
	return "%s-%s" % [clean.substr(0, 3), clean.substr(3)]


static func _format_timer_text(sec: float) -> String:
	var whole := maxi(0, int(ceilf(sec)))
	if whole >= 60:
		return "%d:%02d" % [whole / 60, whole % 60]
	return "%ds" % whole


func _emit_deck() -> void:
	close_more_menu()
	deck_pressed.emit()


func _emit_studio() -> void:
	close_more_menu()
	studio_pressed.emit()


func _emit_pause_play() -> void:
	pause_play_pressed.emit()


func _emit_mute() -> void:
	mute_toggled.emit()


func _emit_prev() -> void:
	close_more_menu()
	prev_pressed.emit()


func _emit_next() -> void:
	close_more_menu()
	next_pressed.emit()


func _on_more_btn_pressed() -> void:
	if is_more_menu_open():
		close_more_menu(true)
	else:
		open_more_menu()


func _on_more_overlay_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _more_panel != null and not _more_panel.get_global_rect().has_point(mb.global_position):
				if _more_overlay != null:
					_more_overlay.accept_event()
				close_more_menu(true)


func _on_replay_button_down() -> void:
	_replay_hold_fired = false
	if _replay_hold_timer != null and is_inside_tree():
		_replay_hold_timer.start(REPLAY_HOLD_PIN_SEC)


func _on_replay_button_up() -> void:
	if _replay_hold_timer != null:
		_replay_hold_timer.stop()


func _on_replay_hold_timeout() -> void:
	_replay_hold_fired = true
	replay_pin_toggled.emit()


func _emit_shuffle() -> void:
	if _replay_hold_fired:
		_replay_hold_fired = false
		return
	close_more_menu()
	replay_pressed.emit()
	shuffle_pressed.emit()


func _emit_camera() -> void:
	camera_cycle_pressed.emit()


func _emit_speed() -> void:
	speed_cycle_pressed.emit()


func _emit_drive() -> void:
	drive_toggle_pressed.emit()


func _on_record_menu_btn_pressed() -> void:
	if _record_popover == null:
		return
	if _record_popover.is_open():
		_record_popover.close()
	else:
		close_more_menu()
		_sync_record_popover()
		_record_popover.open()


func _refresh_record_buttons() -> void:
	if _record_btn == null:
		return
	if _recording_status == ViewportRecorderController.STATUS_RECORDING:
		_record_btn.text = _format_elapsed_clock(_recording_elapsed_sec)
		_record_btn.accent_color = ToyboxTheme.ACCENT_RED
		_record_btn.text_color_override = Color.WHITE
		_record_btn.icon = ToyboxTheme.get_icon("stop")
		_record_btn.disabled = false
		ToyboxWidgets.ToyTooltip.attach(_record_btn, "Stop Recording (J)")
	elif _recording_status == ViewportRecorderController.STATUS_FINALIZING:
		_record_btn.text = "Saving..."
		_record_btn.accent_color = ToyboxTheme.ACCENT_SUN
		_record_btn.text_color_override = ToyboxTheme.INK_DARK
		_record_btn.icon = ToyboxTheme.get_icon("stop")
		_record_btn.disabled = true
		ToyboxWidgets.ToyTooltip.attach(_record_btn, "Saving recording...")
	else:
		_record_btn.text = "Rec"
		_record_btn.accent_color = ToyboxTheme.BG_CREAM
		_record_btn.text_color_override = ToyboxTheme.ACCENT_RED
		_record_btn.icon = ToyboxTheme.get_icon("record")
		_record_btn.disabled = false
		ToyboxWidgets.ToyTooltip.attach(_record_btn, "Start Recording (J)")
	_record_btn._update_styles()


func _sync_record_popover() -> void:
	if _record_popover == null:
		return
	var busy: bool = (
		_recording_status == ViewportRecorderController.STATUS_RECORDING
		or _recording_status == ViewportRecorderController.STATUS_FINALIZING
	)
	_record_popover.sync_state(
		_recording_framing,
		_recording_format,
		_mp4_supported,
		_webm_supported,
		busy,
		_clean_mode,
		_recording_save_label
	)


static func _format_elapsed_clock(sec: float) -> String:
	var whole: int = maxi(0, int(floorf(sec)))
	return "%d:%02d" % [whole / 60, whole % 60]


func _emit_siren() -> void:
	siren_pulse_pressed.emit()
