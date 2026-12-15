class_name QrOverlay extends Control
## 10-foot TV QR Pairing Overlay displaying a crisp nearest-neighbor QR code,
## large formatted room code (e.g. K7M-9P2), and live phone connection status.

signal closed()

var _is_open: bool = false
var _room_code: String = "K7M9P2"
var _qr_url: String = ""
var _remote_status: String = RemoteReceiver.STATUS_UNCONFIGURED
var _phone_connected: bool = false

var _qr_texture_rect: TextureRect = null
var _code_label: Label = null
var _url_label: Label = null
var _status_dot: PanelContainer = null
var _status_label: Label = null
var _close_btn: Button = null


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


func open(
	room_code: String,
	qr_url: String,
	status: String = RemoteReceiver.STATUS_UNCONFIGURED,
	phone_connected: bool = false
) -> void:
	update_remote_status(room_code, qr_url, status, phone_connected)
	_is_open = true
	visible = true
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
	if action == "ui_cancel" or action == "ui_accept" or action == "tv_qr":
		close()
		return true
	return false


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
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(1140.0, 560.0)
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
	eyebrow.text = "PLAYHOUSE TV REMOTE"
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

	_close_btn = Button.new()
	_close_btn.text = "Done (Back)"
	_close_btn.custom_minimum_size = Vector2(220.0, 58.0)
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
	info_vbox.add_child(_close_btn)
