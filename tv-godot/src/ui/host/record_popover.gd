class_name RecordPopover extends Control
## Floating Toybox capture & framing popover anchored beneath the PlayHud Record pill.

signal framing_selected(framing: String)
signal format_selected(format: String)
signal clean_mode_requested()
signal closed()

const FRAMING_OPTIONS: Array[Dictionary] = [
	{"id": ViewportRecorderController.FRAMING_FILL, "label": "Fill"},
	{"id": ViewportRecorderController.FRAMING_16_9, "label": "16:9"},
	{"id": ViewportRecorderController.FRAMING_9_16, "label": "9:16"},
]

const FORMAT_OPTIONS: Array[Dictionary] = [
	{"id": ViewportRecorderController.FORMAT_MP4, "label": "MP4"},
	{"id": ViewportRecorderController.FORMAT_WEBM, "label": "WebM"},
]

var _panel: PanelContainer = null
var _framing_chips: Dictionary = {}
var _format_chips: Dictionary = {}
var _clean_btn: ToyboxWidgets.ToyButton = null
var _footer_label: Label = null

var _framing: String = ViewportRecorderController.FRAMING_FILL
var _format: String = ViewportRecorderController.FORMAT_MP4
var _mp4_ok: bool = true
var _webm_ok: bool = true
var _busy: bool = false
var _clean_mode: bool = false
var _save_label: String = "Downloads"


func _init() -> void:
	name = "RecordPopover"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	ToyboxTheme.apply_to_control(self)
	_build_layout()


func open() -> void:
	visible = true
	_refresh_controls()


func close() -> void:
	if not visible:
		return
	visible = false
	ToyboxWidgets.ToyTooltip.hide_active()
	closed.emit()


func is_open() -> bool:
	return visible


func sync_state(
	framing: String,
	fmt: String,
	mp4_ok: bool,
	webm_ok: bool,
	busy: bool,
	clean_mode: bool,
	save_label: String
) -> void:
	_framing = framing
	_format = fmt
	_mp4_ok = mp4_ok
	_webm_ok = webm_ok
	_busy = busy
	_clean_mode = clean_mode
	_save_label = save_label if not save_label.is_empty() else "Downloads"
	_refresh_controls()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if _panel != null and not _panel.get_global_rect().has_point(mb.global_position):
				accept_event()
				close()


func _build_layout() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_right = -24.0
	_panel.offset_top = 74.0
	_panel.custom_minimum_size = Vector2(276.0, 0.0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 18, 3, 6)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", sb)
	add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_panel.add_child(vbox)

	# Viewport Framing section
	var framing_col := VBoxContainer.new()
	framing_col.add_theme_constant_override("separation", 6)
	vbox.add_child(framing_col)
	framing_col.add_child(_make_section_label("VIEWPORT FRAMING"))

	var framing_row := HBoxContainer.new()
	framing_row.add_theme_constant_override("separation", 6)
	framing_col.add_child(framing_row)
	for opt in FRAMING_OPTIONS:
		var fid: String = str(opt["id"])
		var chip := ToyboxWidgets.ToyChip.make(str(opt["label"]), ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(0.0, 38.0)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", 14)
		chip.pressed.connect(Callable(self, &"_on_framing_pressed").bind(fid))
		framing_row.add_child(chip)
		_framing_chips[fid] = chip

	# File Type section
	var format_col := VBoxContainer.new()
	format_col.add_theme_constant_override("separation", 6)
	vbox.add_child(format_col)
	format_col.add_child(_make_section_label("FILE TYPE"))

	var format_row := HBoxContainer.new()
	format_row.add_theme_constant_override("separation", 6)
	format_col.add_child(format_row)
	for opt in FORMAT_OPTIONS:
		var tid: String = str(opt["id"])
		var chip := ToyboxWidgets.ToyChip.make(str(opt["label"]), ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(0.0, 38.0)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_font_size_override("font_size", 14)
		chip.pressed.connect(Callable(self, &"_on_format_pressed").bind(tid))
		format_row.add_child(chip)
		_format_chips[tid] = chip

	# Clean Mode button
	_clean_btn = ToyboxWidgets.ToyButton.make("Clean Mode (H)", ToyboxTheme.BG_SKY, "eye_off", ToyboxTheme.INK_DARK, 42.0)
	_clean_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clean_btn.add_theme_font_size_override("font_size", 14)
	_clean_btn.pressed.connect(Callable(self, &"_on_clean_pressed"))
	vbox.add_child(_clean_btn)

	# Footer hint
	_footer_label = Label.new()
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var sb_font := ToyboxTheme.get_font_semibold()
	if sb_font != null:
		_footer_label.add_theme_font_override("font", sb_font)
	_footer_label.add_theme_font_size_override("font_size", 12)
	_footer_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vbox.add_child(_footer_label)


func _make_section_label(text_val: String) -> Label:
	var lbl := Label.new()
	lbl.text = text_val
	var b_font := ToyboxTheme.get_font_extrabold()
	if b_font != null:
		lbl.add_theme_font_override("font", b_font)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	return lbl


func _refresh_controls() -> void:
	for fid in _framing_chips.keys():
		var chip := _framing_chips[fid] as ToyboxWidgets.ToyChip
		if chip == null:
			continue
		chip.set_active(str(fid) == _framing)
		chip.disabled = _busy
		if _busy:
			ToyboxWidgets.ToyTooltip.attach(chip, "Stop recording to change framing")
		else:
			ToyboxWidgets.ToyTooltip.attach(chip, "Frame %s" % chip.text)

	for tid in _format_chips.keys():
		var chip := _format_chips[tid] as ToyboxWidgets.ToyChip
		if chip == null:
			continue
		var supported: bool = _webm_ok if str(tid) == ViewportRecorderController.FORMAT_WEBM else _mp4_ok
		chip.set_active(str(tid) == _format)
		chip.disabled = _busy or not supported
		if not supported:
			ToyboxWidgets.ToyTooltip.attach(chip, "%s not supported here" % chip.text)
		elif _busy:
			ToyboxWidgets.ToyTooltip.attach(chip, "Stop recording to change format")
		else:
			ToyboxWidgets.ToyTooltip.attach(chip, "Record as %s" % chip.text)

	if _clean_btn != null:
		_clean_btn.accent_color = ToyboxTheme.ACCENT_SUN if _clean_mode else ToyboxTheme.BG_SKY
		_clean_btn.text_color_override = ToyboxTheme.INK_DARK
		_clean_btn._update_styles()

	if _footer_label != null:
		_footer_label.text = "Saves to %s  •  J: Rec  H: Clean" % _save_label


func _on_framing_pressed(fid: String) -> void:
	if _busy:
		return
	framing_selected.emit(fid)


func _on_format_pressed(tid: String) -> void:
	if _busy:
		return
	format_selected.emit(tid)


func _on_clean_pressed() -> void:
	close()
	clean_mode_requested.emit()
