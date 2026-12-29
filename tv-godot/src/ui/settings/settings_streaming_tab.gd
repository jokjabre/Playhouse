class_name SettingsStreamingTab extends Control
## Streaming & Pairing settings tab for SettingsModalOverlay:
## - Native Host GPU Streaming (shown only when StreamHostController.is_extension_available())
## - Phone Remote Pairing (room code badge, procedural QrMatrix _draw() widget, status, regenerate/copy)
## - UpdateChecker status & download action (hidden on Web)

signal prefs_changed()
signal toast_requested(msg: String)

const STREAM_PRESETS: Array[Dictionary] = [
	{"id": "1080p60", "label": "1080p60"},
	{"id": "720p60", "label": "720p60"},
	{"id": "auto", "label": "Auto"},
]

const STATS_POLL_INTERVAL_SEC: float = 0.5


class QrDrawControl extends Control:
	var _matrix: Array = []
	var _quiet_zone: int = 3
	var _last_text: String = ""
	var _dark_color: Color = ToyboxTheme.INK_DARK
	var _light_color: Color = Color.WHITE

	func _init(p_size: Vector2 = Vector2(156.0, 156.0)) -> void:
		custom_minimum_size = p_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_qr_text(text: String) -> void:
		var clean: String = text.strip_edges()
		if clean == _last_text and not _matrix.is_empty():
			return
		_last_text = clean
		if clean.is_empty():
			_matrix = []
		else:
			_matrix = QrMatrix.encode(clean)
		queue_redraw()

	func _draw() -> void:
		var side: float = minf(size.x, size.y)
		if side <= 4.0:
			return
		var origin: Vector2 = (size - Vector2(side, side)) * 0.5
		draw_rect(Rect2(origin, Vector2(side, side)), _light_color)
		var n: int = _matrix.size()
		if n <= 0:
			return
		var total_modules: int = n + _quiet_zone * 2
		var mod_px: float = side / float(total_modules)
		for r in range(n):
			var row_arr: Array = _matrix[r]
			var py: float = origin.y + float(r + _quiet_zone) * mod_px
			for c in range(n):
				if bool(row_arr[c]):
					var px: float = origin.x + float(c + _quiet_zone) * mod_px
					draw_rect(Rect2(px, py, ceilf(mod_px), ceilf(mod_px)), _dark_color)


var _director: ShowDirector = null
var _device_prefs: DevicePrefs = null
var _remote_receiver: RemoteReceiver = null
var _update_checker: Variant = null
var _stream_host_ctrl: StreamHostController = null

var _stats_timer: float = 0.0
var _checking_updates: bool = false
var _user_triggered_update_check: bool = false

var _stream_section: PanelContainer = null
var _stream_toggle_btn: ToyboxWidgets.ToyButton = null
var _preset_chips: Dictionary = {}
var _preset_row_controls: Array[Control] = []
var _stream_endpoint_lbl: Label = null
var _stream_encoder_lbl: Label = null
var _stream_viewer_lbl: Label = null
var _stream_metrics_lbl: Label = null
var _stream_url_lbl: Label = null
var _stream_qr: QrDrawControl = null

var _remote_code_lbl: Label = null
var _remote_status_dot: PanelContainer = null
var _remote_status_lbl: Label = null
var _remote_url_lbl: Label = null
var _remote_qr: QrDrawControl = null
var _regen_code_btn: ToyboxWidgets.ToyButton = null
var _copy_url_btn: ToyboxWidgets.ToyButton = null

var _update_row: PanelContainer = null
var _update_lbl: Label = null
var _update_action_btn: ToyboxWidgets.ToyButton = null


func _init() -> void:
	name = "SettingsStreamingTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	ToyboxTheme.apply_to_control(self)
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		wire_focus()


func _process(delta: float) -> void:
	if not visible or _stream_host_ctrl == null or not StreamHostController.is_extension_available():
		return
	if not _stream_host_ctrl.is_host_running():
		return
	_stats_timer += maxf(0.0, delta)
	if _stats_timer >= STATS_POLL_INTERVAL_SEC:
		_stats_timer = fmod(_stats_timer, STATS_POLL_INTERVAL_SEC)
		_refresh_stream_section()


func bind_runtime(ctx: Dictionary) -> void:
	_disconnect_runtime_signals()
	_director = ctx.get("director", null) as ShowDirector
	_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
	_remote_receiver = ctx.get("remote_receiver", null) as RemoteReceiver
	_update_checker = ctx.get("update_checker", null)
	_stream_host_ctrl = ctx.get("stream_host_ctrl", null) as StreamHostController
	_connect_runtime_signals()
	refresh()


func refresh() -> void:
	_refresh_stream_section()
	_refresh_remote_section()
	_refresh_update_section()
	wire_focus()


func get_primary_focus_control() -> Control:
	if _stream_section != null and _stream_section.visible and _stream_toggle_btn != null:
		return _stream_toggle_btn
	return _regen_code_btn if _regen_code_btn != null else _copy_url_btn


func wire_focus() -> void:
	if not is_inside_tree():
		return
	var preset_in_tree := _filter_in_tree(_preset_row_controls)
	if not preset_in_tree.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(preset_in_tree, true)
	var pairing_btns: Array[Control] = [_regen_code_btn, _copy_url_btn]
	if _update_row != null and _update_row.visible and _update_action_btn != null:
		pairing_btns.append(_update_action_btn)
	var pairing_in_tree := _filter_in_tree(pairing_btns)
	if not pairing_in_tree.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(pairing_in_tree, true)


static func _filter_in_tree(controls: Array[Control]) -> Array[Control]:
	var out: Array[Control] = []
	for c in controls:
		if c != null and c.is_inside_tree():
			out.append(c)
	return out


func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var scroll_margin := MarginContainer.new()
	scroll_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_margin.add_theme_constant_override("margin_left", 4)
	scroll_margin.add_theme_constant_override("margin_right", 12)
	scroll_margin.add_theme_constant_override("margin_top", 8)
	scroll_margin.add_theme_constant_override("margin_bottom", 18)
	scroll.add_child(scroll_margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 16)
	scroll_margin.add_child(vbox)

	# 1. Native Host GPU Streaming (hidden unless GDExtension available)
	_stream_section = _make_card("Native Host GPU Streaming", ToyboxTheme.BG_SKY)
	vbox.add_child(_stream_section)
	var stream_box := _stream_section.get_child(0) as VBoxContainer

	var stream_top := HBoxContainer.new()
	stream_top.add_theme_constant_override("separation", 14)
	stream_box.add_child(stream_top)

	_stream_toggle_btn = ToyboxWidgets.ToyButton.make("Start Stream", ToyboxTheme.ACCENT_MINT, "wifi", Color.WHITE, 46.0)
	_stream_toggle_btn.custom_minimum_size = Vector2(180.0, 46.0)
	_stream_toggle_btn.pressed.connect(_on_stream_toggle_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _stream_toggle_btn)
	stream_top.add_child(_stream_toggle_btn)

	for opt in STREAM_PRESETS:
		var preset_id: String = str(opt["id"])
		var label_text: String = str(opt["label"])
		var chip := ToyboxWidgets.ToyChip.make(label_text, ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(104.0, 44.0)
		chip.pressed.connect(Callable(self, &"_on_stream_preset_pressed").bind(preset_id))
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, chip)
		stream_top.add_child(chip)
		_preset_chips[preset_id] = chip
		_preset_row_controls.append(chip)

	var stream_body := HBoxContainer.new()
	stream_body.add_theme_constant_override("separation", 16)
	stream_box.add_child(stream_body)

	var stream_stats_col := VBoxContainer.new()
	stream_stats_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stream_stats_col.add_theme_constant_override("separation", 6)
	stream_body.add_child(stream_stats_col)

	_stream_endpoint_lbl = _make_info_label("LAN Endpoint: --", 15, ToyboxTheme.INK_DARK, true)
	stream_stats_col.add_child(_stream_endpoint_lbl)
	_stream_encoder_lbl = _make_info_label("Encoder: --", 15, ToyboxTheme.INK_DARK, true)
	stream_stats_col.add_child(_stream_encoder_lbl)
	_stream_viewer_lbl = _make_info_label("Viewer: Waiting", 15, ToyboxTheme.INK_MUTED, true)
	stream_stats_col.add_child(_stream_viewer_lbl)
	_stream_metrics_lbl = _make_info_label("FPS: --  ·  Bitrate: --  ·  RTT: --  ·  Dropped: 0", 14, ToyboxTheme.INK_MUTED, false)
	stream_stats_col.add_child(_stream_metrics_lbl)
	_stream_url_lbl = _make_info_label("Receiver URL: --", 13, ToyboxTheme.INK_MUTED, false)
	_stream_url_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stream_stats_col.add_child(_stream_url_lbl)

	var stream_qr_wrap := _make_qr_frame(140.0)
	_stream_qr = QrDrawControl.new(Vector2(124.0, 124.0))
	stream_qr_wrap.add_child(_stream_qr)
	stream_body.add_child(stream_qr_wrap)

	# 2. Phone Remote Pairing (always shown)
	var remote_card := _make_card("Phone Remote Pairing", Color.WHITE)
	vbox.add_child(remote_card)
	var remote_box := remote_card.get_child(0) as VBoxContainer

	var remote_body := HBoxContainer.new()
	remote_body.add_theme_constant_override("separation", 20)
	remote_box.add_child(remote_body)

	var remote_qr_wrap := _make_qr_frame(176.0)
	_remote_qr = QrDrawControl.new(Vector2(156.0, 156.0))
	remote_qr_wrap.add_child(_remote_qr)
	remote_body.add_child(remote_qr_wrap)

	var remote_info := VBoxContainer.new()
	remote_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remote_info.add_theme_constant_override("separation", 10)
	remote_body.add_child(remote_info)

	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 14)
	remote_info.add_child(badge_row)

	var code_pill := PanelContainer.new()
	code_pill.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.ACCENT_SUN, ToyboxTheme.BORDER_INK, 14, 3, 4)
	)
	var code_style := code_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if code_style != null:
		code_style.content_margin_left = 18.0
		code_style.content_margin_right = 18.0
		code_style.content_margin_top = 8.0
		code_style.content_margin_bottom = 8.0
	badge_row.add_child(code_pill)

	_remote_code_lbl = Label.new()
	_remote_code_lbl.text = "------"
	_remote_code_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	_remote_code_lbl.add_theme_font_size_override("font_size", 30)
	_remote_code_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	code_pill.add_child(_remote_code_lbl)

	var status_pill := HBoxContainer.new()
	status_pill.add_theme_constant_override("separation", 8)
	status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_row.add_child(status_pill)

	_remote_status_dot = PanelContainer.new()
	_remote_status_dot.custom_minimum_size = Vector2(14.0, 14.0)
	_remote_status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_pill.add_child(_remote_status_dot)

	_remote_status_lbl = _make_info_label("Phone Remote unavailable offline", 16, ToyboxTheme.INK_DARK, true)
	status_pill.add_child(_remote_status_lbl)

	_remote_url_lbl = _make_info_label("", 13, ToyboxTheme.INK_MUTED, false)
	_remote_url_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	remote_info.add_child(_remote_url_lbl)

	var remote_actions := HBoxContainer.new()
	remote_actions.add_theme_constant_override("separation", 10)
	remote_info.add_child(remote_actions)

	_regen_code_btn = ToyboxWidgets.ToyButton.make("Regenerate Code", ToyboxTheme.ACCENT_TANGERINE, "shuffle", Color.WHITE, 44.0)
	_regen_code_btn.custom_minimum_size = Vector2(180.0, 44.0)
	_regen_code_btn.pressed.connect(_on_regenerate_code_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _regen_code_btn)
	remote_actions.add_child(_regen_code_btn)

	_copy_url_btn = ToyboxWidgets.ToyButton.make("Copy Pairing URL", ToyboxTheme.ACCENT_SKY, "globe", Color.WHITE, 44.0)
	_copy_url_btn.custom_minimum_size = Vector2(180.0, 44.0)
	_copy_url_btn.pressed.connect(_on_copy_url_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _copy_url_btn)
	remote_actions.add_child(_copy_url_btn)

	# 3. App Updates Badge (hidden on Web)
	_update_row = PanelContainer.new()
	_update_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_row.visible = not OS.has_feature("web")
	var upd_style := ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 14, 2, 3)
	upd_style.content_margin_left = 18.0
	upd_style.content_margin_right = 18.0
	upd_style.content_margin_top = 12.0
	upd_style.content_margin_bottom = 12.0
	_update_row.add_theme_stylebox_override("panel", upd_style)
	vbox.add_child(_update_row)

	var upd_hbox := HBoxContainer.new()
	upd_hbox.add_theme_constant_override("separation", 12)
	_update_row.add_child(upd_hbox)

	_update_lbl = _make_info_label("App Version", 15, ToyboxTheme.INK_DARK, true)
	_update_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	upd_hbox.add_child(_update_lbl)

	_update_action_btn = ToyboxWidgets.ToyButton.make("Check Updates", ToyboxTheme.ACCENT_GRAPE, "download", Color.WHITE, 42.0)
	_update_action_btn.custom_minimum_size = Vector2(176.0, 42.0)
	_update_action_btn.pressed.connect(_on_update_action_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _update_action_btn)
	upd_hbox.add_child(_update_action_btn)


func _make_card(title: String, bg_col: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := ToyboxTheme.make_panel_style(bg_col, ToyboxTheme.BORDER_INK, 16, 2, 3)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	card.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var title_lbl := Label.new()
	title_lbl.text = title
	title_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	box.add_child(title_lbl)
	return card


func _make_qr_frame(side: float) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(side, side)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.BORDER_INK, 14, 2, 3)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	frame.add_theme_stylebox_override("panel", style)
	return frame


func _make_info_label(text: String, font_size: int, color: Color, bold: bool) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold() if bold else ToyboxTheme.get_font_semibold())
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _refresh_stream_section() -> void:
	if _stream_section == null:
		return
	var ext_avail: bool = StreamHostController.is_extension_available()
	_stream_section.visible = ext_avail
	if not ext_avail:
		return

	var active_preset: String = _resolve_stream_preset()
	for preset_id in _preset_chips.keys():
		var chip := _preset_chips[preset_id] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(preset_id) == active_preset)

	var running: bool = _stream_host_ctrl != null and _stream_host_ctrl.is_host_running()
	if _stream_toggle_btn != null:
		_stream_toggle_btn.text = "Stop Stream" if running else "Start Stream"
		_stream_toggle_btn.accent_color = ToyboxTheme.ACCENT_RED if running else ToyboxTheme.ACCENT_MINT
		_stream_toggle_btn._update_styles()
		_stream_toggle_btn.disabled = _stream_host_ctrl == null

	var lan_ip: String = _stream_host_ctrl.get_lan_ip() if _stream_host_ctrl != null else _detect_lan_ip()
	var http_port: int = _resolve_stream_http_port()
	var watch_code: String = _stream_host_ctrl.get_watch_code() if _stream_host_ctrl != null else ""
	if watch_code.is_empty() and _remote_receiver != null and _remote_receiver.client != null and _remote_receiver.client.is_configured():
		watch_code = _remote_receiver.room_code.strip_edges()
	var receiver_url: String = _stream_host_ctrl.get_receiver_url() if _stream_host_ctrl != null else ""
	if receiver_url.is_empty() and _remote_receiver != null and _remote_receiver.client != null and _remote_receiver.client.is_configured():
		receiver_url = _remote_receiver.get_watch_url()
	if receiver_url.is_empty():
		receiver_url = "http://%s:%d/?watch=%s:%d" % [lan_ip, http_port, lan_ip, http_port]
	if _stream_endpoint_lbl != null:
		if not watch_code.is_empty():
			_stream_endpoint_lbl.text = "Watch Code: %s  ·  LAN: %s:%d (%s)" % [
				RemoteReceiver.format_room_code(watch_code),
				lan_ip,
				http_port,
				"Live" if running else "Stopped",
			]
		else:
			_stream_endpoint_lbl.text = "LAN Endpoint: %s:%d (%s)" % [lan_ip, http_port, "Live" if running else "Stopped"]
	if _stream_url_lbl != null:
		_stream_url_lbl.text = "Receiver URL: %s" % receiver_url
	if _stream_qr != null:
		_stream_qr.set_qr_text(receiver_url)

	var stats: Dictionary = _stream_host_ctrl.get_stats() if running and _stream_host_ctrl != null else {}
	var enc_name: String = str(stats.get("encoderName", "")).strip_edges()
	if enc_name.is_empty():
		enc_name = "Waiting..." if running else "Inactive"
	if _stream_encoder_lbl != null:
		_stream_encoder_lbl.text = "Encoder: %s" % enc_name

	var viewer_connected: bool = bool(stats.get("connected", false))
	var viewer_ip: String = str(stats.get("viewerIp", "")).strip_edges()
	if _stream_viewer_lbl != null:
		if not running:
			_stream_viewer_lbl.text = "Viewer: Stream host stopped"
			_stream_viewer_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
		elif viewer_connected:
			var suffix: String = " (%s)" % viewer_ip if not viewer_ip.is_empty() else ""
			_stream_viewer_lbl.text = "Viewer: Connected%s" % suffix
			_stream_viewer_lbl.add_theme_color_override("font_color", ToyboxTheme.ACCENT_MINT.darkened(0.2))
		else:
			_stream_viewer_lbl.text = "Viewer: Ready · Waiting for Receiver"
			_stream_viewer_lbl.add_theme_color_override("font_color", ToyboxTheme.ACCENT_SKY.darkened(0.15))

	if _stream_metrics_lbl != null:
		if running:
			var fps_val: int = int(stats.get("fps", 0))
			var bitrate_kbps: int = int(stats.get("bitrateKbps", 0))
			var rtt_ms: int = int(stats.get("rttMs", -1))
			var dropped: int = int(stats.get("droppedFrames", 0))
			var rtt_str: String = "%d ms" % rtt_ms if rtt_ms >= 0 else "--"
			var br_str: String = "%.1f Mbps" % (float(bitrate_kbps) / 1000.0) if bitrate_kbps >= 1000 else "%d kbps" % bitrate_kbps
			_stream_metrics_lbl.text = "FPS: %d  ·  Bitrate: %s  ·  RTT: %s  ·  Dropped: %d" % [fps_val, br_str, rtt_str, dropped]
		else:
			_stream_metrics_lbl.text = "FPS: --  ·  Bitrate: --  ·  RTT: --  ·  Dropped: 0"


func _refresh_remote_section() -> void:
	var code: String = _remote_receiver.room_code if _remote_receiver != null else ""
	var qr_url: String = _remote_receiver.get_qr_url() if _remote_receiver != null else ""
	if qr_url.is_empty() and not code.is_empty():
		qr_url = "%s?remote=%s" % [FirebaseRestClient.DEFAULT_QR_BASE_URL, code.uri_encode()]

	if _remote_code_lbl != null:
		_remote_code_lbl.text = RemoteReceiver.format_room_code(code)
	if _remote_url_lbl != null:
		_remote_url_lbl.text = qr_url if not qr_url.is_empty() else "Connect online to pair a phone remote"
	if _remote_qr != null:
		_remote_qr.set_qr_text(qr_url)

	var dot_color: Color = ToyboxTheme.INK_MUTED
	var status_text: String = "Phone Remote unavailable offline"
	if _remote_receiver != null:
		if _remote_receiver.is_client_active():
			dot_color = ToyboxTheme.ACCENT_MINT
			status_text = "Phone Connected"
		elif _remote_receiver.status == RemoteReceiver.STATUS_CONNECTED:
			dot_color = ToyboxTheme.ACCENT_MINT
			status_text = "Ready for Phone Remote"
		elif _remote_receiver.status == RemoteReceiver.STATUS_CONNECTING:
			dot_color = ToyboxTheme.ACCENT_SUN
			status_text = "Connecting Phone Remote..."
		elif _remote_receiver.status == RemoteReceiver.STATUS_OFFLINE:
			dot_color = ToyboxTheme.ACCENT_SUN
			status_text = "Phone Remote offline · Retrying"

	if _remote_status_dot != null:
		var dot_sb := StyleBoxFlat.new()
		dot_sb.bg_color = dot_color
		dot_sb.set_corner_radius_all(7)
		_remote_status_dot.add_theme_stylebox_override("panel", dot_sb)
	if _remote_status_lbl != null:
		_remote_status_lbl.text = status_text

	if _copy_url_btn != null:
		_copy_url_btn.disabled = qr_url.is_empty()


func _refresh_update_section() -> void:
	if _update_row == null:
		return
	var is_web: bool = OS.has_feature("web")
	_update_row.visible = not is_web
	if is_web:
		return

	var cur_ver: String = UpdateChecker.resolve_current_version()
	var abi_lbl: String = UpdateChecker.format_abi_label(UpdateChecker.detect_device_abi())
	var ver_tag: String = cur_ver if not cur_ver.is_empty() else "Dev Build"
	if not abi_lbl.is_empty():
		ver_tag = "%s (%s)" % [ver_tag, abi_lbl]

	var info: UpdateChecker.UpdateInfo = null
	if _update_checker != null:
		var raw_info: Variant = _update_checker.get("last_info")
		if raw_info is UpdateChecker.UpdateInfo:
			info = raw_info as UpdateChecker.UpdateInfo

	if info != null and info.available:
		var next_ver: String = UpdateChecker.format_version_label(info.latest_version)
		_update_lbl.text = "Update Available: %s → %s" % [ver_tag, next_ver]
		_update_action_btn.text = "Download %s" % next_ver
		_update_action_btn.accent_color = ToyboxTheme.ACCENT_MINT
		_update_action_btn._update_styles()
		_update_action_btn.disabled = false
		return

	if _checking_updates:
		_update_lbl.text = "App Version: %s · Checking for updates..." % ver_tag
		_update_action_btn.text = "Checking..."
		_update_action_btn.disabled = true
		return

	if _user_triggered_update_check and info != null and info.checked and info.error_message.is_empty():
		_update_lbl.text = "App Version: %s · Up to date" % ver_tag
	elif _user_triggered_update_check and info != null and not info.error_message.is_empty():
		_update_lbl.text = "App Version: %s · Offline — try again later" % ver_tag
	else:
		_update_lbl.text = "App Version: %s" % ver_tag

	_update_action_btn.text = "Check Updates"
	_update_action_btn.accent_color = ToyboxTheme.ACCENT_GRAPE
	_update_action_btn._update_styles()
	_update_action_btn.disabled = _update_checker == null


func _resolve_stream_preset() -> String:
	if _device_prefs != null:
		return _device_prefs.get_stream_preset("1080p60")
	if _stream_host_ctrl != null:
		var raw_p: String = _stream_host_ctrl.get_active_preset().strip_edges().to_lower()
		if not raw_p.is_empty():
			return raw_p
	return "1080p60"


func _resolve_stream_http_port() -> int:
	if _stream_host_ctrl != null:
		var p: int = _stream_host_ctrl.get_http_port()
		if p > 0:
			return p
	return StreamHostController.DEFAULT_HTTP_PORT


func _detect_lan_ip() -> String:
	var fallback_172: String = ""
	for raw_addr in IP.get_local_addresses():
		var addr: String = str(raw_addr).strip_edges()
		if addr.contains(":") or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10."):
			return addr
		if addr.begins_with("172.") and fallback_172.is_empty():
			fallback_172 = addr
	return fallback_172 if not fallback_172.is_empty() else "127.0.0.1"


func _on_stream_toggle_pressed() -> void:
	if _stream_host_ctrl == null or not StreamHostController.is_extension_available():
		return
	if _stream_host_ctrl.is_host_running():
		_stream_host_ctrl.stop_host()
		toast_requested.emit("Native streaming stopped")
	else:
		var cfg: Dictionary = StreamHostController.parse_host_config_from_args()
		cfg["preset"] = _resolve_stream_preset()
		var ok: bool = _stream_host_ctrl.start_host(cfg)
		toast_requested.emit("Native streaming started" if ok else "Could not start streaming host")
	_refresh_stream_section()


func _on_stream_preset_pressed(preset_id: String) -> void:
	if _device_prefs != null:
		_device_prefs.set_stream_preset(preset_id)
	if _stream_host_ctrl != null:
		_stream_host_ctrl.set_preset(preset_id)
	_refresh_stream_section()
	prefs_changed.emit()
	toast_requested.emit("Stream preset: %s" % preset_id)


func _on_regenerate_code_pressed() -> void:
	if _remote_receiver == null:
		return
	var next_state := SceneTypes.RemoteRoomStateData.new()
	if _director != null and _director.active_scene != null:
		next_state.scene_id = _director.active_scene.id
		next_state.scene_name = _director.active_scene.name
		next_state.stage_id = _director.active_scene.stage_id
		next_state.event_id = _director.active_scene.event_id
		next_state.finale_id = _director.active_scene.finale_id
		next_state.paused = _director.is_paused
	next_state.room_code = ""
	_remote_receiver.start(next_state)
	_refresh_remote_section()
	_refresh_stream_section()
	toast_requested.emit("New room code: %s" % RemoteReceiver.format_room_code(_remote_receiver.room_code))


func _on_copy_url_pressed() -> void:
	if _remote_receiver == null:
		return
	var url: String = _remote_receiver.get_qr_url()
	if url.is_empty():
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(url)
	toast_requested.emit("Pairing URL copied to clipboard")


func _on_update_action_pressed() -> void:
	if _update_checker == null:
		return
	var raw_info: Variant = _update_checker.get("last_info")
	if raw_info is UpdateChecker.UpdateInfo:
		var info := raw_info as UpdateChecker.UpdateInfo
		if info.available and not info.download_url.strip_edges().is_empty():
			var dl_url: String = info.download_url.strip_edges()
			if dl_url.begins_with("https://") and DisplayServer.get_name() != "headless":
				OS.shell_open(dl_url)
			toast_requested.emit("Opening update download...")
			return
	if _checking_updates:
		return
	_user_triggered_update_check = true
	_checking_updates = true
	_refresh_update_section()
	if _update_checker.has_method(&"check_for_updates"):
		_update_checker.call(&"check_for_updates", Callable(self, &"_on_update_check_done"))
	else:
		_checking_updates = false
		_refresh_update_section()


func _on_update_check_done(_info: UpdateChecker.UpdateInfo) -> void:
	_checking_updates = false
	_refresh_update_section()


func _connect_runtime_signals() -> void:
	if _remote_receiver != null:
		var cb := Callable(self, &"_on_remote_status_changed")
		if not _remote_receiver.status_changed.is_connected(cb):
			_remote_receiver.status_changed.connect(cb)
	if _stream_host_ctrl != null:
		var scb := Callable(self, &"_on_stream_status_changed")
		if not _stream_host_ctrl.status_changed.is_connected(scb):
			_stream_host_ctrl.status_changed.connect(scb)


func _disconnect_runtime_signals() -> void:
	if _remote_receiver != null:
		var cb := Callable(self, &"_on_remote_status_changed")
		if _remote_receiver.status_changed.is_connected(cb):
			_remote_receiver.status_changed.disconnect(cb)
	if _stream_host_ctrl != null:
		var scb := Callable(self, &"_on_stream_status_changed")
		if _stream_host_ctrl.status_changed.is_connected(scb):
			_stream_host_ctrl.status_changed.disconnect(scb)


func _on_remote_status_changed(_status: String, _room_code: String) -> void:
	_refresh_remote_section()
	_refresh_stream_section()


func _on_stream_status_changed(_text: String) -> void:
	_refresh_stream_section()
