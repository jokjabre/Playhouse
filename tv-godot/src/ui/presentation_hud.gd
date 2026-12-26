class_name PresentationHud extends Control
## Phase 2+ removal candidate: legacy TV overlays (presentation_hud.gd, scene_picker_overlay.gd, qr_overlay.gd)
## may be replaced/removed when unified Godot Host UI lands in Phase 2.
## 4K-crisp 10-foot TV Presentation HUD:
## - Auto-hiding top-left preset badge
## - Compact top-right QR/room-code pill
## - Auto-hiding (5s idle) high-contrast bottom control bar: Pause/Play, Next, Presets, QR Pair

signal pause_play_requested()
signal next_requested()
signal scenes_requested()
signal qr_requested()
signal sound_pack_cycle_requested()
signal drive_mode_toggle_requested()
signal drive_camera_cycle_requested()
signal perf_toggle_requested()

const BAR_AUTO_HIDE_SEC: float = 5.0
const BADGE_AUTO_HIDE_SEC: float = 4.5
const EXIT_HINT_DURATION_SEC: float = 2.0

const BTN_PAUSE_PLAY: int = 0
const BTN_NEXT: int = 1
const BTN_SCENES: int = 2
const BTN_QR: int = 3
const BTN_SOUND: int = 4
const BTN_DRIVE: int = 5
const BTN_DRIVE_CAM: int = 6
const BTN_PERF: int = 7

var _is_paused: bool = false
var _drive_mode: String = DomainTypes.DEFAULT_DRIVE_MODE
var _drive_camera_mode: String = DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
var _perf_available: bool = true
var _controls_visible: bool = false
var _focused_btn_idx: int = BTN_PAUSE_PLAY
var _bar_idle_timer: float = 0.0
var _badge_timer: float = BADGE_AUTO_HIDE_SEC
var _exit_hint_timer: float = 0.0

var _preset_badge: PanelContainer = null
var _preset_title_lbl: Label = null
var _preset_meta_lbl: Label = null
var _paused_tag: PanelContainer = null

var _qr_pill: PanelContainer = null
var _qr_pill_style: StyleBoxFlat = null
var _qr_dot: PanelContainer = null
var _qr_dot_style: StyleBoxFlat = null
var _qr_code_lbl: Label = null
var _qr_update_tag: PanelContainer = null

var _exit_hint_pill: PanelContainer = null
var _event_hud_pill: PanelContainer = null
var _event_hud_lbl: Label = null

var _bar_panel: PanelContainer = null
var _buttons: Array[Button] = []
var _nav_handlers: Dictionary[String, Callable] = {}


func _init() -> void:
	name = "PresentationHud"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_layout()
	_nav_handlers = {
		"ui_up": Callable(self, &"_nav_reveal"),
		"ui_down": Callable(self, &"_nav_reveal"),
		"ui_left": Callable(self, &"_nav_left"),
		"ui_right": Callable(self, &"_nav_right"),
		"ui_accept": Callable(self, &"_nav_accept"),
		"tv_pause": Callable(self, &"_nav_tv_pause"),
		"tv_next": Callable(self, &"_nav_tv_next"),
		"tv_presets": Callable(self, &"_nav_tv_scenes"),
		"tv_qr": Callable(self, &"_nav_tv_qr"),
	}


func _process(delta: float) -> void:
	step_timers(delta)


func step_timers(dt: float) -> void:
	if dt <= 0.0:
		return

	if _controls_visible:
		_bar_idle_timer -= dt
		if _bar_idle_timer <= 0.0:
			hide_controls()

	if _is_paused or _controls_visible:
		_badge_timer = BADGE_AUTO_HIDE_SEC
	elif _badge_timer > 0.0:
		_badge_timer = maxf(0.0, _badge_timer - dt)

	if _exit_hint_timer > 0.0:
		_exit_hint_timer = maxf(0.0, _exit_hint_timer - dt)

	var blend: float = minf(1.0, dt * 10.0)
	var badge_target_a: float = 1.0 if (_is_paused or _controls_visible or _badge_timer > 0.0) else 0.0
	if _preset_badge != null:
		var cur_a: float = _preset_badge.modulate.a
		if absf(cur_a - badge_target_a) > 0.004:
			var next_a: float = lerpf(cur_a, badge_target_a, blend)
			if absf(next_a - badge_target_a) <= 0.004:
				next_a = badge_target_a
			_preset_badge.modulate.a = next_a
		var want_badge_vis: bool = _preset_badge.modulate.a > 0.01 or badge_target_a > 0.0
		if _preset_badge.visible != want_badge_vis:
			_preset_badge.visible = want_badge_vis

	if _bar_panel != null:
		var bar_target_a: float = 1.0 if _controls_visible else 0.0
		var cur_bar_a: float = _bar_panel.modulate.a
		if absf(cur_bar_a - bar_target_a) > 0.004:
			var next_bar_a: float = lerpf(cur_bar_a, bar_target_a, blend)
			if absf(next_bar_a - bar_target_a) <= 0.004:
				next_bar_a = bar_target_a
			_bar_panel.modulate.a = next_bar_a
		var want_bar_vis: bool = _controls_visible or _bar_panel.modulate.a > 0.01
		if _bar_panel.visible != want_bar_vis:
			_bar_panel.visible = want_bar_vis

	if _exit_hint_pill != null:
		var want_hint_vis: bool = _exit_hint_timer > 0.0
		if _exit_hint_pill.visible != want_hint_vis:
			_exit_hint_pill.visible = want_hint_vis


func set_show_info(scene: SceneTypes.SceneData, paused: bool) -> void:
	_is_paused = paused
	if scene != null and _preset_title_lbl != null and _preset_meta_lbl != null:
		_preset_title_lbl.text = scene.name
		var track_meta := TrackPresets.find_course_preset(scene.track_style_id)
		_preset_meta_lbl.text = "%s · %d Cars · %s" % [
			track_meta.name,
			scene.car_count,
			scene.lighting_mode.capitalize(),
		]
		set_sound_pack(scene.sound_pack)
	_badge_timer = BADGE_AUTO_HIDE_SEC
	if _preset_badge != null:
		_preset_badge.visible = true
		_preset_badge.modulate.a = 1.0
	set_paused(paused)


func set_sound_pack(pack_id: String) -> void:
	if _buttons.size() <= BTN_SOUND:
		return
	var catalog := SceneCatalogLoader.load_catalog()
	var pack := catalog.get_sound_pack(pack_id) if catalog != null else null
	var short_lbl: String = pack.short_label if (pack != null and not pack.short_label.is_empty()) else "Toy"
	_buttons[BTN_SOUND].text = "Sound: %s" % short_lbl


func set_drive_mode(mode: String) -> void:
	_drive_mode = mode
	var is_manual: bool = mode == "simple" or mode == "expert"
	if _buttons.size() > BTN_DRIVE:
		_buttons[BTN_DRIVE].text = "Drive: Manual" if is_manual else "Drive: Auto"
	_refresh_drive_camera_labels()


func set_drive_camera_mode(cam_mode: String) -> void:
	_drive_camera_mode = cam_mode
	_refresh_drive_camera_labels()


func _refresh_drive_camera_labels() -> void:
	var is_manual: bool = _drive_mode == "simple" or _drive_mode == "expert"
	var btn_label := "Cam: Close"
	if _drive_camera_mode == "chase-far":
		btn_label = "Cam: Far"
	elif _drive_camera_mode == "hood":
		btn_label = "Cam: Hood"
	if _buttons.size() > BTN_DRIVE_CAM:
		var cam_btn := _buttons[BTN_DRIVE_CAM]
		cam_btn.text = btn_label
		_set_bar_button_visible(BTN_DRIVE_CAM, is_manual)


func set_paused(paused: bool) -> void:
	_is_paused = paused
	if _paused_tag != null:
		_paused_tag.visible = paused
	if _buttons.size() > BTN_PAUSE_PLAY:
		_buttons[BTN_PAUSE_PLAY].text = "Play" if paused else "Pause"


func set_perf_available(available: bool) -> void:
	_perf_available = available
	_set_bar_button_visible(BTN_PERF, available)


func is_perf_available() -> bool:
	return _perf_available


func set_perf_enabled(enabled: bool) -> void:
	if _buttons.size() > BTN_PERF:
		_buttons[BTN_PERF].text = "Perf: On" if enabled else "Perf: Off"


func set_remote_info(room_code: String, status: String, phone_connected: bool = false) -> void:
	if _qr_code_lbl != null:
		_qr_code_lbl.text = "REMOTE  %s" % QrOverlay.format_room_code(room_code)
	if _qr_dot_style != null:
		var dot_col := Color(0.58, 0.64, 0.72)
		if phone_connected or status == RemoteReceiver.STATUS_CONNECTED:
			dot_col = Color(0.13, 0.77, 0.37)
		elif status == RemoteReceiver.STATUS_CONNECTING:
			dot_col = Color(0.98, 0.75, 0.14)
		elif status == RemoteReceiver.STATUS_OFFLINE:
			dot_col = Color(0.98, 0.44, 0.52)
		_qr_dot_style.bg_color = dot_col


func set_update_available(latest_version: String) -> void:
	var clean := UpdateChecker.format_version_label(latest_version)
	var has_update := not clean.is_empty()
	if _buttons.size() > BTN_QR:
		_buttons[BTN_QR].text = "QR · Update" if has_update else "QR Pair"
	if _qr_update_tag != null:
		_qr_update_tag.visible = has_update
	if _qr_pill_style != null:
		_qr_pill_style.border_color = (
			Color(0.20, 0.83, 0.60, 0.90)
			if has_update
			else Color(0.24, 0.34, 0.50, 0.48)
		)


func show_exit_hint() -> void:
	_exit_hint_timer = EXIT_HINT_DURATION_SEC
	if _exit_hint_pill != null:
		_exit_hint_pill.visible = true


func set_hud_telemetry(telemetry: Dictionary) -> void:
	if _event_hud_pill == null or _event_hud_lbl == null:
		return
	var raw_tags: Variant = telemetry.get("hud", [])
	var parts: PackedStringArray = PackedStringArray()
	if raw_tags is Array:
		if raw_tags.has("lap-counter"):
			var lap_total: int = int(telemetry.get("lapTotal", 0))
			if lap_total > 0:
				var lap_cur: int = clampi(int(telemetry.get("lapCurrent", 1)), 1, lap_total)
				parts.append("LAP %d/%d" % [lap_cur, lap_total])
		if raw_tags.has("countdown"):
			var sec: float = float(telemetry.get("countdownSec", 0.0))
			if sec > 0.0:
				parts.append("%ds" % int(ceilf(sec)))
		if raw_tags.has("score-feed"):
			var pts: float = float(telemetry.get("leaderScore", 0.0))
			if pts > 0.0:
				parts.append("%d PTS" % int(roundf(pts)))
		if raw_tags.has("group-status"):
			var total: int = int(telemetry.get("totalCount", 0))
			if total > 0:
				var alive: int = int(telemetry.get("aliveCount", total))
				parts.append("%d/%d LEFT" % [alive, total])
	if parts.is_empty():
		_event_hud_pill.visible = false
	else:
		_event_hud_lbl.text = "  ·  ".join(parts)
		_event_hud_pill.visible = true


func show_controls(focus_idx: int = -1) -> void:
	_controls_visible = true
	_bar_idle_timer = BAR_AUTO_HIDE_SEC
	_badge_timer = BADGE_AUTO_HIDE_SEC
	if _bar_panel != null:
		_bar_panel.visible = true
		_bar_panel.modulate.a = 1.0
		_bar_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	if _preset_badge != null:
		_preset_badge.visible = true
		_preset_badge.modulate.a = 1.0
	var target: int = _focused_btn_idx if focus_idx < 0 else focus_idx
	focus_button(target)


func hide_controls() -> void:
	_controls_visible = false
	_bar_idle_timer = 0.0
	if _bar_panel != null:
		_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _bar_panel != null and is_inside_tree():
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null and owner in _buttons:
			owner.release_focus()


func toggle_controls() -> void:
	if _controls_visible:
		hide_controls()
	else:
		show_controls(_focused_btn_idx)


func get_qr_pill() -> PanelContainer:
	return _qr_pill


func get_bar_button(idx: int) -> Button:
	if idx < 0 or idx >= _buttons.size():
		return null
	return _buttons[idx]


func is_point_over_top_controls(screen_pos: Vector2) -> bool:
	return _qr_pill != null and _qr_pill.visible and _qr_pill.get_global_rect().has_point(screen_pos)


func is_controls_visible() -> bool:
	return _controls_visible


func get_focused_button_index() -> int:
	return _focused_btn_idx


func focus_button(idx: int) -> int:
	if _buttons.is_empty():
		return 0
	var resolved: int = _resolve_visible_button_index(clampi(idx, 0, _buttons.size() - 1))
	if resolved < 0:
		return 0
	_focused_btn_idx = resolved
	if is_inside_tree():
		_buttons[_focused_btn_idx].grab_focus()
	return _focused_btn_idx


func handle_navigation_input(action: String) -> bool:
	var handler: Callable = _nav_handlers.get(action, Callable())
	if not handler.is_valid():
		return false
	return bool(handler.call())


func _nav_reveal() -> bool:
	if not _controls_visible:
		show_controls(_focused_btn_idx)
		return true
	_bar_idle_timer = BAR_AUTO_HIDE_SEC
	return true


func _nav_left() -> bool:
	if not _controls_visible:
		show_controls(_focused_btn_idx)
		return true
	_bar_idle_timer = BAR_AUTO_HIDE_SEC
	focus_button(_step_visible_button_index(_focused_btn_idx, -1))
	return true


func _nav_right() -> bool:
	if not _controls_visible:
		show_controls(_focused_btn_idx)
		return true
	_bar_idle_timer = BAR_AUTO_HIDE_SEC
	focus_button(_step_visible_button_index(_focused_btn_idx, 1))
	return true


func _nav_accept() -> bool:
	if not _controls_visible:
		show_controls(BTN_PAUSE_PLAY)
		return true
	_bar_idle_timer = BAR_AUTO_HIDE_SEC
	_activate_button(_focused_btn_idx)
	return true


func _nav_tv_pause() -> bool:
	show_controls(BTN_PAUSE_PLAY)
	pause_play_requested.emit()
	return true


func _nav_tv_next() -> bool:
	show_controls(BTN_NEXT)
	next_requested.emit()
	return true


func _nav_tv_scenes() -> bool:
	scenes_requested.emit()
	return true


func _nav_tv_qr() -> bool:
	qr_requested.emit()
	return true


func _activate_button(idx: int) -> void:
	if idx < 0 or idx >= _buttons.size() or not _buttons[idx].visible:
		return
	if idx == BTN_PAUSE_PLAY:
		pause_play_requested.emit()
	elif idx == BTN_NEXT:
		next_requested.emit()
	elif idx == BTN_SCENES:
		scenes_requested.emit()
	elif idx == BTN_QR:
		qr_requested.emit()
	elif idx == BTN_SOUND:
		sound_pack_cycle_requested.emit()
	elif idx == BTN_DRIVE:
		drive_mode_toggle_requested.emit()
	elif idx == BTN_DRIVE_CAM:
		drive_camera_cycle_requested.emit()
	elif idx == BTN_PERF:
		perf_toggle_requested.emit()


func _build_layout() -> void:
	_build_top_left_badge()
	_build_top_right_qr_pill()
	_build_event_hud_pill()
	_build_exit_hint_pill()
	_build_bottom_control_bar()


func _build_top_left_badge() -> void:
	_preset_badge = PanelContainer.new()
	_preset_badge.position = Vector2(44.0, 38.0)
	_preset_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.15, 0.78)
	style.border_color = Color(0.24, 0.34, 0.50, 0.55)
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 14
	style.content_margin_bottom = 14
	_preset_badge.add_theme_stylebox_override("panel", style)
	add_child(_preset_badge)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 16)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_preset_badge.add_child(hbox)

	var text_col := VBoxContainer.new()
	text_col.add_theme_constant_override("separation", 2)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(text_col)

	_preset_title_lbl = Label.new()
	_preset_title_lbl.text = "Rainbow Ocean Splash"
	_preset_title_lbl.add_theme_font_size_override("font_size", 26)
	_preset_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	text_col.add_child(_preset_title_lbl)

	_preset_meta_lbl = Label.new()
	_preset_meta_lbl.text = "Anything Goes · 6 Cars · Day"
	_preset_meta_lbl.add_theme_font_size_override("font_size", 17)
	_preset_meta_lbl.add_theme_color_override("font_color", Color(0.75, 0.83, 0.92))
	text_col.add_child(_preset_meta_lbl)

	_paused_tag = PanelContainer.new()
	_paused_tag.visible = false
	_paused_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paused_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var p_style := StyleBoxFlat.new()
	p_style.bg_color = Color(0.96, 0.62, 0.04, 0.95)
	p_style.set_corner_radius_all(8)
	p_style.content_margin_left = 12
	p_style.content_margin_right = 12
	p_style.content_margin_top = 5
	p_style.content_margin_bottom = 5
	_paused_tag.add_theme_stylebox_override("panel", p_style)
	hbox.add_child(_paused_tag)

	var p_lbl := Label.new()
	p_lbl.text = "PAUSED"
	p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p_lbl.add_theme_font_size_override("font_size", 16)
	p_lbl.add_theme_color_override("font_color", Color(0.06, 0.08, 0.12))
	_paused_tag.add_child(p_lbl)


func _build_top_right_qr_pill() -> void:
	_qr_pill = PanelContainer.new()
	_qr_pill.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_qr_pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_qr_pill.offset_left = -280.0
	_qr_pill.offset_top = 36.0
	_qr_pill.offset_right = -44.0
	_qr_pill.offset_bottom = 90.0
	_qr_pill.mouse_filter = Control.MOUSE_FILTER_STOP
	_qr_pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_qr_pill.gui_input.connect(_on_qr_pill_gui_input)

	_qr_pill_style = StyleBoxFlat.new()
	_qr_pill_style.bg_color = Color(0.05, 0.08, 0.15, 0.78)
	_qr_pill_style.border_color = Color(0.24, 0.34, 0.50, 0.48)
	_qr_pill_style.set_border_width_all(2)
	_qr_pill_style.set_corner_radius_all(14)
	_qr_pill_style.content_margin_left = 18
	_qr_pill_style.content_margin_right = 18
	_qr_pill_style.content_margin_top = 12
	_qr_pill_style.content_margin_bottom = 12
	_qr_pill.add_theme_stylebox_override("panel", _qr_pill_style)
	add_child(_qr_pill)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qr_pill.add_child(hbox)

	_qr_dot = PanelContainer.new()
	_qr_dot.custom_minimum_size = Vector2(12.0, 12.0)
	_qr_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_qr_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qr_dot_style = StyleBoxFlat.new()
	_qr_dot_style.bg_color = Color(0.58, 0.64, 0.72)
	_qr_dot_style.set_corner_radius_all(6)
	_qr_dot.add_theme_stylebox_override("panel", _qr_dot_style)
	hbox.add_child(_qr_dot)

	_qr_code_lbl = Label.new()
	_qr_code_lbl.text = "REMOTE  ------"
	_qr_code_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qr_code_lbl.add_theme_font_size_override("font_size", 18)
	_qr_code_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0))
	hbox.add_child(_qr_code_lbl)

	_qr_update_tag = PanelContainer.new()
	_qr_update_tag.visible = false
	_qr_update_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_qr_update_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var upd_sb := StyleBoxFlat.new()
	upd_sb.bg_color = Color(0.08, 0.56, 0.40, 1.0)
	upd_sb.set_corner_radius_all(7)
	upd_sb.content_margin_left = 8
	upd_sb.content_margin_right = 8
	upd_sb.content_margin_top = 2
	upd_sb.content_margin_bottom = 2
	_qr_update_tag.add_theme_stylebox_override("panel", upd_sb)
	hbox.add_child(_qr_update_tag)

	var upd_lbl := Label.new()
	upd_lbl.text = "UPDATE"
	upd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	upd_lbl.add_theme_font_size_override("font_size", 13)
	upd_lbl.add_theme_color_override("font_color", Color(0.96, 1.0, 0.98))
	_qr_update_tag.add_child(upd_lbl)


func _build_exit_hint_pill() -> void:
	_exit_hint_pill = PanelContainer.new()
	_exit_hint_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_exit_hint_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_exit_hint_pill.offset_top = 40.0
	_exit_hint_pill.offset_bottom = 86.0
	_exit_hint_pill.visible = false
	_exit_hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.12, 0.20, 0.92)
	sb.border_color = Color(0.98, 0.80, 0.08, 0.9)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	_exit_hint_pill.add_theme_stylebox_override("panel", sb)
	add_child(_exit_hint_pill)

	var lbl := Label.new()
	lbl.text = "Press Back again to exit"
	lbl.add_theme_font_size_override("font_size", 20)
	lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.80))
	_exit_hint_pill.add_child(lbl)


func _build_event_hud_pill() -> void:
	_event_hud_pill = PanelContainer.new()
	_event_hud_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_event_hud_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_event_hud_pill.offset_top = 40.0
	_event_hud_pill.offset_bottom = 86.0
	_event_hud_pill.visible = false
	_event_hud_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.08, 0.15, 0.78)
	sb.border_color = Color(0.24, 0.34, 0.50, 0.55)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	_event_hud_pill.add_theme_stylebox_override("panel", sb)
	add_child(_event_hud_pill)

	_event_hud_lbl = Label.new()
	_event_hud_lbl.text = ""
	_event_hud_lbl.add_theme_font_size_override("font_size", 20)
	_event_hud_lbl.add_theme_color_override("font_color", Color(0.98, 0.80, 0.08))
	_event_hud_pill.add_child(_event_hud_lbl)


func _build_bottom_control_bar() -> void:
	_bar_panel = PanelContainer.new()
	_bar_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar_panel.offset_top = -152.0
	_bar_panel.offset_bottom = -44.0
	_bar_panel.visible = false
	_bar_panel.modulate.a = 0.0
	_bar_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_panel.gui_input.connect(_on_bar_panel_gui_input)

	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color(0.04, 0.07, 0.13, 0.90)
	bar_style.border_color = Color(0.24, 0.35, 0.52, 0.80)
	bar_style.set_border_width_all(2)
	bar_style.set_corner_radius_all(22)
	bar_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	bar_style.shadow_size = 22
	bar_style.content_margin_left = 24
	bar_style.content_margin_right = 24
	bar_style.content_margin_top = 18
	bar_style.content_margin_bottom = 18
	_bar_panel.add_theme_stylebox_override("panel", bar_style)
	add_child(_bar_panel)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_panel.add_child(hbox)

	var labels: Array[String] = [
		"Pause",
		"Next Scene",
		"Scenes",
		"QR Pair",
		"Sound: Toy",
		"Drive: Manual",
		"Cam: Close",
		"Perf: Off",
	]
	for i in range(labels.size()):
		var btn := _make_bar_button(labels[i], i)
		hbox.add_child(btn)
		_buttons.append(btn)

	set_perf_available(_perf_available)
	set_drive_mode(_drive_mode)
	set_drive_camera_mode(_drive_camera_mode)
	_wire_bar_focus()


func _make_bar_button(label_text: String, idx: int) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(158.0, 64.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.15, 0.25, 0.95)
	normal.border_color = Color(0.26, 0.36, 0.52, 0.85)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(14)

	var focused := StyleBoxFlat.new()
	focused.bg_color = Color(0.14, 0.27, 0.45, 1.0)
	focused.border_color = Color(0.22, 0.78, 0.98, 1.0)
	focused.set_border_width_all(4)
	focused.set_corner_radius_all(14)
	focused.shadow_color = Color(0.22, 0.78, 0.98, 0.5)
	focused.shadow_size = 12

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", focused)
	btn.add_theme_stylebox_override("focus", focused)
	btn.add_theme_stylebox_override("pressed", focused)
	btn.pressed.connect(func() -> void:
		_focused_btn_idx = idx
		_bar_idle_timer = BAR_AUTO_HIDE_SEC
		_activate_button(idx)
	)
	btn.focus_entered.connect(func() -> void:
		_focused_btn_idx = idx
		_bar_idle_timer = BAR_AUTO_HIDE_SEC
	)
	return btn


func _set_bar_button_visible(idx: int, is_vis: bool) -> void:
	if idx < 0 or idx >= _buttons.size():
		return
	var btn := _buttons[idx]
	btn.visible = is_vis
	btn.focus_mode = Control.FOCUS_ALL if is_vis else Control.FOCUS_NONE
	_wire_bar_focus()
	if not is_vis and _focused_btn_idx == idx:
		var next_idx := _resolve_visible_button_index(idx)
		if next_idx >= 0:
			_focused_btn_idx = next_idx
			if _controls_visible and is_inside_tree():
				_buttons[_focused_btn_idx].grab_focus()


func _get_visible_button_indices() -> PackedInt32Array:
	var visible_indices := PackedInt32Array()
	for i in range(_buttons.size()):
		if _buttons[i].visible:
			visible_indices.append(i)
	return visible_indices


func _resolve_visible_button_index(preferred_idx: int) -> int:
	if _buttons.is_empty():
		return -1
	if preferred_idx >= 0 and preferred_idx < _buttons.size() and _buttons[preferred_idx].visible:
		return preferred_idx
	for i in range(preferred_idx - 1, -1, -1):
		if _buttons[i].visible:
			return i
	for i in range(preferred_idx + 1, _buttons.size()):
		if _buttons[i].visible:
			return i
	return -1


func _step_visible_button_index(from_idx: int, dir: int) -> int:
	var step: int = -1 if dir < 0 else 1
	var cur: int = from_idx + step
	while cur >= 0 and cur < _buttons.size():
		if _buttons[cur].visible:
			return cur
		cur += step
	return _resolve_visible_button_index(from_idx)


func _wire_bar_focus() -> void:
	var visible_indices := _get_visible_button_indices()
	for i in range(_buttons.size()):
		var btn := _buttons[i]
		if not btn.visible:
			btn.focus_neighbor_left = NodePath("")
			btn.focus_neighbor_right = NodePath("")
	var vis_count: int = visible_indices.size()
	if vis_count <= 0:
		return
	for pos in range(vis_count):
		var btn_idx: int = visible_indices[pos]
		var btn := _buttons[btn_idx]
		if not btn.is_inside_tree():
			continue
		var prev_idx: int = visible_indices[(pos - 1 + vis_count) % vis_count]
		var next_idx: int = visible_indices[(pos + 1) % vis_count]
		btn.focus_neighbor_left = _buttons[prev_idx].get_path()
		btn.focus_neighbor_right = _buttons[next_idx].get_path()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_bar_focus()


static func is_primary_pointer_press(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	return false


func _on_qr_pill_gui_input(event: InputEvent) -> void:
	if is_primary_pointer_press(event):
		qr_requested.emit()
		accept_event()


func _on_bar_panel_gui_input(event: InputEvent) -> void:
	if is_primary_pointer_press(event) and _controls_visible:
		_bar_idle_timer = BAR_AUTO_HIDE_SEC
		accept_event()
