class_name QrOverlay extends Control
## 10-foot TV QR Pairing Overlay displaying a crisp nearest-neighbor QR code,
## large formatted room code (e.g. K7M-9P2), and live phone connection status.

signal closed()
signal update_download_requested(url: String)

const FOCUS_CLOSE: int = 0
const FOCUS_UPDATE: int = 1

var _is_open: bool = false
var _room_code: String = "K7M9P2"
var _qr_url: String = ""
var _remote_status: String = RemoteReceiver.STATUS_UNCONFIGURED
var _phone_connected: bool = false
var _focused_action: int = FOCUS_CLOSE

var _qr_texture_rect: TextureRect = null
var _code_label: Label = null
var _url_label: Label = null
var _status_dot: PanelContainer = null
var _status_label: Label = null
var _update_banner: PanelContainer = null
var _update_banner_label: Label = null
var _version_label: Label = null
var _close_btn: Button = null
var _update_btn: Button = null
var _app_version: String = ""
var _update_available: bool = false
var _update_latest_version: String = ""
var _update_target_abi: String = ""
var _update_download_url: String = ""


func _init() -> void:
	name = "QrOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_layout()


static func format_room_code(code: String) -> String:
	var clean := RemoteReceiver.normalize_room_code(code)
	if clean.length() <= 3:
		return clean if not clean.is_empty() else "------"
	return "%s-%s" % [clean.substr(0, 3), clean.substr(3)]


static func format_version_label(raw_version: String) -> String:
	return UpdateChecker.format_version_label(raw_version)


static func resolve_app_version() -> String:
	return UpdateChecker.resolve_current_version()


func open(
	room_code: String,
	qr_url: String,
	status: String = RemoteReceiver.STATUS_UNCONFIGURED,
	phone_connected: bool = false
) -> void:
	update_remote_status(room_code, qr_url, status, phone_connected)
	_is_open = true
	visible = true
	_focused_action = FOCUS_CLOSE
	if is_inside_tree() and _close_btn != null:
		_close_btn.grab_focus()


func close() -> void:
	if not _is_open and not visible:
		return
	_is_open = false
	visible = false
	closed.emit()


func is_open() -> bool:
	return _is_open


func get_formatted_room_code() -> String:
	return format_room_code(_room_code)


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func set_app_version(raw_version: String) -> void:
	_app_version = format_version_label(raw_version)
	_refresh_version_ui()


func set_update_info(info: UpdateChecker.UpdateInfo) -> void:
	if info == null or not info.available:
		_update_available = false
		_update_latest_version = ""
		_update_target_abi = ""
		_update_download_url = ""
		_focused_action = FOCUS_CLOSE
	else:
		_update_available = true
		_update_latest_version = format_version_label(info.latest_version)
		_update_target_abi = info.target_abi
		_update_download_url = info.download_url.strip_edges()
		if _update_download_url.is_empty():
			_update_download_url = UpdateChecker.resolve_default_download_url(info.channel, info.target_abi)
	_refresh_version_ui()


func is_update_available() -> bool:
	return _update_available


func get_focused_action() -> int:
	return _focused_action


func get_version_text() -> String:
	return _version_label.text if _version_label != null else _app_version


func update_remote_status(
	room_code: String,
	qr_url: String,
	status: String,
	phone_connected: bool = false
) -> void:
	var normalized := RemoteReceiver.normalize_room_code(room_code)
	if not normalized.is_empty():
		_room_code = normalized
	var next_url := qr_url.strip_edges()
	if next_url.is_empty():
		next_url = "%s?remote=%s" % [FirebaseRestClient.DEFAULT_QR_BASE_URL, _room_code]

	var url_changed := next_url != _qr_url
	_qr_url = next_url
	_remote_status = status
	_phone_connected = phone_connected

	if _code_label != null:
		_code_label.text = format_room_code(_room_code)
	if _url_label != null:
		_url_label.text = _qr_url
	if url_changed and _qr_texture_rect != null:
		_qr_texture_rect.texture = QrMatrix.create_texture(_qr_url, 3, 10)

	_refresh_status_badge()


func handle_navigation_input(action: String) -> bool:
	if not _is_open:
		return false
	if action == "ui_cancel" or action == "tv_qr":
		close()
		return true
	if _update_available and (action == "ui_left" or action == "ui_right"):
		_focused_action = FOCUS_UPDATE if _focused_action == FOCUS_CLOSE else FOCUS_CLOSE
		_sync_button_focus()
		return true
	if action == "ui_accept":
		if _update_available and _focused_action == FOCUS_UPDATE:
			_trigger_update_download()
		else:
			close()
		return true
	return false


func _trigger_update_download() -> void:
	if not _update_available or _update_download_url.is_empty():
		return
	update_download_requested.emit(_update_download_url)


func _sync_button_focus() -> void:
	if not is_inside_tree():
		return
	if _update_available and _focused_action == FOCUS_UPDATE and _update_btn != null:
		_update_btn.grab_focus()
	elif _close_btn != null:
		_close_btn.grab_focus()


func _refresh_version_ui() -> void:
	var running_abi := UpdateChecker.detect_device_abi()
	var running_abi_label := UpdateChecker.format_abi_label(running_abi)
	if _update_banner != null:
		_update_banner.visible = _update_available
	if _update_banner_label != null and _update_available:
		var target_abi := _update_target_abi if not _update_target_abi.is_empty() else running_abi
		var target_abi_label := UpdateChecker.format_abi_label(target_abi)
		var apk_file := _update_download_url.get_file()
		var details: Array[String] = []
		if not target_abi_label.is_empty():
			details.append(target_abi_label)
		if not apk_file.is_empty():
			details.append(apk_file)
		var detail_suffix := (" (%s)" % " · ".join(details)) if not details.is_empty() else ""
		_update_banner_label.text = "Update available: %s%s — select Download to install" % [_update_latest_version, detail_suffix]
	if _update_btn != null:
		_update_btn.visible = _update_available
		if _update_available:
			_update_btn.text = "Download %s" % _update_latest_version
	if _version_label != null:
		var ver_text := ""
		if _update_available and not _app_version.is_empty():
			ver_text = "%s → %s" % [_app_version, _update_latest_version]
		elif not _app_version.is_empty():
			ver_text = _app_version
		if not running_abi_label.is_empty():
			ver_text = ("%s · %s" % [ver_text, running_abi_label]) if not ver_text.is_empty() else running_abi_label
		_version_label.text = ver_text
		_version_label.visible = not ver_text.is_empty()
	_wire_footer_focus()


func _refresh_status_badge() -> void:
	if _status_label == null or _status_dot == null:
		return

	var dot_color := Color(0.58, 0.64, 0.72)
	var text := "Local Mode (No Remote Configured)"
	var fg_color := Color(0.76, 0.82, 0.90)

	if _phone_connected:
		dot_color = Color(0.13, 0.77, 0.37)
		text = "Phone Connected"
		fg_color = Color(0.53, 0.94, 0.67)
	elif _remote_status == RemoteReceiver.STATUS_CONNECTED:
		dot_color = Color(0.20, 0.83, 0.60)
		text = "Room Live · Ready for Phone"
		fg_color = Color(0.65, 0.95, 0.82)
	elif _remote_status == RemoteReceiver.STATUS_CONNECTING:
		dot_color = Color(0.98, 0.75, 0.14)
		text = "Connecting Room..."
		fg_color = Color(0.99, 0.88, 0.54)
	elif _remote_status == RemoteReceiver.STATUS_OFFLINE:
		dot_color = Color(0.98, 0.44, 0.52)
		text = "Offline · Retrying Connection"
		fg_color = Color(0.99, 0.68, 0.72)

	var sb := StyleBoxFlat.new()
	sb.bg_color = dot_color
	sb.set_corner_radius_all(8)
	_status_dot.add_theme_stylebox_override("panel", sb)
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", fg_color)


func _build_layout() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.08, 0.88)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(_on_backdrop_gui_input)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1140.0, 560.0)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.06, 0.09, 0.16, 0.97)
	card_style.border_color = Color(0.22, 0.74, 0.97, 0.90)
	card_style.set_border_width_all(3)
	card_style.set_corner_radius_all(28)
	card_style.shadow_color = Color(0.0, 0.0, 0.0, 0.65)
	card_style.shadow_size = 28
	card_style.content_margin_left = 52
	card_style.content_margin_right = 52
	card_style.content_margin_top = 48
	card_style.content_margin_bottom = 48
	card.add_theme_stylebox_override("panel", card_style)
	center.add_child(card)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 52)
	card.add_child(hbox)

	var qr_frame := PanelContainer.new()
	qr_frame.custom_minimum_size = Vector2(420.0, 420.0)
	qr_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color.WHITE
	frame_style.set_corner_radius_all(20)
	frame_style.content_margin_left = 18
	frame_style.content_margin_right = 18
	frame_style.content_margin_top = 18
	frame_style.content_margin_bottom = 18
	qr_frame.add_theme_stylebox_override("panel", frame_style)
	hbox.add_child(qr_frame)

	_qr_texture_rect = TextureRect.new()
	_qr_texture_rect.custom_minimum_size = Vector2(384.0, 384.0)
	_qr_texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_qr_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_qr_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	qr_frame.add_child(_qr_texture_rect)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info_vbox.add_theme_constant_override("separation", 18)
	hbox.add_child(info_vbox)

	var eyebrow := Label.new()
	eyebrow.text = (
		"PLAYHOUSE DEV · TV REMOTE"
		if UpdateChecker.resolve_release_channel() == UpdateChecker.CHANNEL_DEV
		else "PLAYHOUSE TV REMOTE"
	)
	eyebrow.add_theme_font_size_override("font_size", 18)
	eyebrow.add_theme_color_override("font_color", Color(0.22, 0.78, 0.98))
	info_vbox.add_child(eyebrow)

	var headline := Label.new()
	headline.text = "Scan to Control Show"
	headline.add_theme_font_size_override("font_size", 42)
	headline.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	info_vbox.add_child(headline)

	var hint := Label.new()
	hint.text = "Scan with your phone camera to switch shows, lights, sirens, and camera angles, or enter this room code:"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 21)
	hint.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
	info_vbox.add_child(hint)

	var code_box := PanelContainer.new()
	var code_style := StyleBoxFlat.new()
	code_style.bg_color = Color(0.11, 0.16, 0.27, 1.0)
	code_style.border_color = Color(0.27, 0.36, 0.50, 1.0)
	code_style.set_border_width_all(2)
	code_style.set_corner_radius_all(16)
	code_style.content_margin_left = 28
	code_style.content_margin_right = 28
	code_style.content_margin_top = 14
	code_style.content_margin_bottom = 14
	code_box.add_theme_stylebox_override("panel", code_style)
	info_vbox.add_child(code_box)

	_code_label = Label.new()
	_code_label.text = "K7M-9P2"
	_code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_label.add_theme_font_size_override("font_size", 60)
	_code_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.08))
	code_box.add_child(_code_label)

	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 12)
	info_vbox.add_child(status_row)

	_status_dot = PanelContainer.new()
	_status_dot.custom_minimum_size = Vector2(16.0, 16.0)
	_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_row.add_child(_status_dot)

	_status_label = Label.new()
	_status_label.text = "Phone Connected"
	_status_label.add_theme_font_size_override("font_size", 22)
	status_row.add_child(_status_label)

	_url_label = Label.new()
	_url_label.text = ""
	_url_label.add_theme_font_size_override("font_size", 15)
	_url_label.add_theme_color_override("font_color", Color(0.45, 0.54, 0.66))
	_url_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_vbox.add_child(_url_label)

	_update_banner = PanelContainer.new()
	_update_banner.visible = false
	var update_style := StyleBoxFlat.new()
	update_style.bg_color = Color(0.06, 0.22, 0.18, 0.92)
	update_style.border_color = Color(0.20, 0.83, 0.60, 0.85)
	update_style.set_border_width_all(2)
	update_style.set_corner_radius_all(12)
	update_style.content_margin_left = 18
	update_style.content_margin_right = 18
	update_style.content_margin_top = 10
	update_style.content_margin_bottom = 10
	_update_banner.add_theme_stylebox_override("panel", update_style)
	info_vbox.add_child(_update_banner)

	_update_banner_label = Label.new()
	_update_banner_label.text = ""
	_update_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_banner_label.add_theme_font_size_override("font_size", 18)
	_update_banner_label.add_theme_color_override("font_color", Color(0.65, 0.97, 0.82))
	_update_banner.add_child(_update_banner_label)

	var footer_row := HBoxContainer.new()
	footer_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_theme_constant_override("separation", 16)
	info_vbox.add_child(footer_row)

	_close_btn = Button.new()
	_close_btn.text = "Done (Back)"
	_close_btn.custom_minimum_size = Vector2(210.0, 58.0)
	_close_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close_btn.focus_mode = Control.FOCUS_ALL
	_close_btn.add_theme_font_size_override("font_size", 22)
	_close_btn.add_theme_color_override("font_color", Color(0.97, 0.99, 1.0))

	var btn_focus := StyleBoxFlat.new()
	btn_focus.bg_color = Color(0.14, 0.25, 0.42, 1.0)
	btn_focus.border_color = Color(0.22, 0.78, 0.98, 1.0)
	btn_focus.set_border_width_all(4)
	btn_focus.set_corner_radius_all(14)

	var btn_normal := StyleBoxFlat.new()
	btn_normal.bg_color = Color(0.11, 0.17, 0.29, 1.0)
	btn_normal.border_color = Color(0.26, 0.36, 0.52, 1.0)
	btn_normal.set_border_width_all(2)
	btn_normal.set_corner_radius_all(14)

	_close_btn.add_theme_stylebox_override("normal", btn_normal)
	_close_btn.add_theme_stylebox_override("hover", btn_focus)
	_close_btn.add_theme_stylebox_override("focus", btn_focus)
	_close_btn.add_theme_stylebox_override("pressed", btn_focus)
	_close_btn.pressed.connect(close)
	_close_btn.focus_entered.connect(func() -> void: _focused_action = FOCUS_CLOSE)
	footer_row.add_child(_close_btn)

	_update_btn = Button.new()
	_update_btn.text = "Download Update"
	_update_btn.visible = false
	_update_btn.custom_minimum_size = Vector2(230.0, 58.0)
	_update_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_update_btn.focus_mode = Control.FOCUS_ALL
	_update_btn.add_theme_font_size_override("font_size", 21)
	_update_btn.add_theme_color_override("font_color", Color(0.97, 0.99, 1.0))

	var upd_normal := StyleBoxFlat.new()
	upd_normal.bg_color = Color(0.06, 0.42, 0.31, 1.0)
	upd_normal.border_color = Color(0.20, 0.83, 0.60, 0.90)
	upd_normal.set_border_width_all(2)
	upd_normal.set_corner_radius_all(14)

	var upd_focus := StyleBoxFlat.new()
	upd_focus.bg_color = Color(0.08, 0.56, 0.40, 1.0)
	upd_focus.border_color = Color(0.65, 0.97, 0.82, 1.0)
	upd_focus.set_border_width_all(4)
	upd_focus.set_corner_radius_all(14)

	_update_btn.add_theme_stylebox_override("normal", upd_normal)
	_update_btn.add_theme_stylebox_override("hover", upd_focus)
	_update_btn.add_theme_stylebox_override("focus", upd_focus)
	_update_btn.add_theme_stylebox_override("pressed", upd_focus)
	_update_btn.pressed.connect(_trigger_update_download)
	_update_btn.focus_entered.connect(func() -> void: _focused_action = FOCUS_UPDATE)
	footer_row.add_child(_update_btn)

	_version_label = Label.new()
	_version_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_version_label.size_flags_vertical = Control.SIZE_SHRINK_END
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_version_label.add_theme_font_size_override("font_size", 16)
	_version_label.add_theme_color_override("font_color", Color(0.50, 0.59, 0.72))
	footer_row.add_child(_version_label)

	set_app_version(resolve_app_version())


func _wire_footer_focus() -> void:
	if _close_btn == null or _update_btn == null:
		return
	if not _close_btn.is_inside_tree() or not _update_btn.is_inside_tree():
		return
	if _update_available:
		_close_btn.focus_neighbor_right = _update_btn.get_path()
		_update_btn.focus_neighbor_left = _close_btn.get_path()
	else:
		_close_btn.focus_neighbor_right = NodePath("")
		_update_btn.focus_neighbor_left = NodePath("")


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_footer_focus()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if _is_open and PresentationHud.is_primary_pointer_press(event):
		close()
		accept_event()
