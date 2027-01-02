class_name SettingsInterfaceTab extends Control
## Interface settings tab for SettingsModalOverlay:
## - Auto-Hide Play HUD (Clean TV View)
## - Auto-Variety (syncs DevicePrefs + ShowDirector.set_auto_variety)
## - Touch Drive Controls ("auto" / "on" / "off")
## - Enable Design Studio (with parent/power-user banner; emits design_studio_enabled_changed)

signal prefs_changed()
signal design_studio_enabled_changed(enabled: bool)
signal toast_requested(msg: String)

const TOUCH_DRIVE_OPTIONS: Array[Dictionary] = [
	{"id": "auto", "label": "Auto"},
	{"id": "on", "label": "Always On"},
	{"id": "off", "label": "Off"},
]

const RESPAWN_STYLE_OPTIONS: Array[Dictionary] = [
	{"id": "drone", "label": "Rescue Drone"},
	{"id": "hex-beam", "label": "Hex Beam"},
]

var _director: ShowDirector = null
var _sound_engine: SoundEngine = null
var _device_prefs: DevicePrefs = null

var _auto_hide_row: ToyboxWidgets.ToyToggleRow = null
var _auto_variety_row: ToyboxWidgets.ToyToggleRow = null
var _mute_audio_row: ToyboxWidgets.ToyToggleRow = null
var _respawn_chips: Dictionary = {}
var _respawn_row_controls: Array[Control] = []
var _touch_chips: Dictionary = {}
var _touch_row_controls: Array[Control] = []
var _design_studio_row: ToyboxWidgets.ToyToggleRow = null


func _init() -> void:
	name = "SettingsInterfaceTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	ToyboxTheme.apply_to_control(self)
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		wire_focus()


func bind_runtime(ctx: Dictionary) -> void:
	_director = ctx.get("director", null) as ShowDirector
	_sound_engine = ctx.get("sound_engine", null) as SoundEngine
	_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
	refresh()


func refresh() -> void:
	if _auto_hide_row != null:
		var hide_val: bool = _device_prefs.get_auto_hide_hud(true) if _device_prefs != null else true
		_auto_hide_row.set_pressed_silent(hide_val)

	if _auto_variety_row != null:
		var dir_variety: bool = (
			_director.active_scene.auto_variety
			if _director != null and _director.active_scene != null
			else false
		)
		var variety_val: bool = (
			_device_prefs.get_auto_variety(dir_variety)
			if _device_prefs != null
			else dir_variety
		)
		_auto_variety_row.set_pressed_silent(variety_val)

	if _mute_audio_row != null:
		var muted_val: bool = (
			_sound_engine.is_muted()
			if _sound_engine != null
			else (_device_prefs.get_audio_muted(false) if _device_prefs != null else false)
		)
		_mute_audio_row.set_pressed_silent(muted_val)

	var r_style: String = (
		_device_prefs.get_respawn_style(DomainTypes.DEFAULT_RESPAWN_STYLE)
		if _device_prefs != null
		else (_director.respawn_style if _director != null else DomainTypes.DEFAULT_RESPAWN_STYLE)
	)
	for sid in _respawn_chips.keys():
		var rchip := _respawn_chips[sid] as ToyboxWidgets.ToyChip
		if rchip != null:
			rchip.set_active(str(sid) == r_style)

	var touch_mode: String = (
		_device_prefs.get_touch_drive_mode("auto")
		if _device_prefs != null
		else "auto"
	)
	for mode_id in _touch_chips.keys():
		var chip := _touch_chips[mode_id] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(mode_id) == touch_mode)

	if _design_studio_row != null:
		var enabled: bool = (
			_device_prefs.get_design_studio_enabled(false)
			if _device_prefs != null
			else false
		)
		_design_studio_row.set_pressed_silent(enabled)

	wire_focus()


func get_primary_focus_control() -> Control:
	return _auto_hide_row.check_btn if _auto_hide_row != null else null


func wire_focus() -> void:
	if not is_inside_tree():
		return
	ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_in_tree(_respawn_row_controls), true)
	ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_in_tree(_touch_row_controls), true)
	_link_vertical_focus()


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

	# 1. TV Playback & HUD
	var hud_card := _make_section_card(
		"TV Playback & Clean View",
		Color.WHITE,
		"Keep the screen pure for big-screen watching and automatic variety."
	)
	vbox.add_child(hud_card)
	var hud_box := hud_card.get_child(0) as VBoxContainer

	_auto_hide_row = ToyboxWidgets.ToyToggleRow.new("Auto-Hide Play HUD (Clean TV View)", true)
	_auto_hide_row.toggled.connect(_on_auto_hide_toggled)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _auto_hide_row.check_btn)
	hud_box.add_child(_auto_hide_row)

	_auto_variety_row = ToyboxWidgets.ToyToggleRow.new("Auto-Roll Between Rounds (Mix Unlocked Options)", true)
	_auto_variety_row.toggled.connect(_on_auto_variety_toggled)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _auto_variety_row.check_btn)
	hud_box.add_child(_auto_variety_row)

	_mute_audio_row = ToyboxWidgets.ToyToggleRow.new("Mute Audio", false)
	_mute_audio_row.toggled.connect(_on_mute_audio_toggled)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _mute_audio_row.check_btn)
	hud_box.add_child(_mute_audio_row)

	# 1b. Respawn Effect
	var respawn_card := _make_section_card(
		"Respawn Effect",
		Color.WHITE,
		"Choose how cars return to the track after falling off."
	)
	vbox.add_child(respawn_card)
	var respawn_box := respawn_card.get_child(0) as VBoxContainer

	var respawn_row := HBoxContainer.new()
	respawn_row.add_theme_constant_override("separation", 10)
	respawn_box.add_child(respawn_row)
	for opt in RESPAWN_STYLE_OPTIONS:
		var r_id: String = str(opt["id"])
		var r_lbl: String = str(opt["label"])
		var r_chip := ToyboxWidgets.ToyChip.make(r_lbl, ToyboxTheme.ACCENT_MINT)
		r_chip.custom_minimum_size = Vector2(168.0, 44.0)
		r_chip.pressed.connect(Callable(self, &"_on_respawn_chip_pressed").bind(r_id))
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, r_chip)
		respawn_row.add_child(r_chip)
		_respawn_chips[r_id] = r_chip
		_respawn_row_controls.append(r_chip)

	# 2. Touch Drive Controls
	var touch_card := _make_section_card(
		"Touch Drive Controls",
		Color.WHITE,
		"Show on-screen Steer, Gas, Brake, and Air-Pitch pedals during manual driving."
	)
	vbox.add_child(touch_card)
	var touch_box := touch_card.get_child(0) as VBoxContainer

	var chip_row := HBoxContainer.new()
	chip_row.add_theme_constant_override("separation", 10)
	touch_box.add_child(chip_row)
	for opt in TOUCH_DRIVE_OPTIONS:
		var mode_id: String = str(opt["id"])
		var label_text: String = str(opt["label"])
		var chip := ToyboxWidgets.ToyChip.make(label_text, ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(138.0, 44.0)
		chip.pressed.connect(Callable(self, &"_on_touch_chip_pressed").bind(mode_id))
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, chip)
		chip_row.add_child(chip)
		_touch_chips[mode_id] = chip
		_touch_row_controls.append(chip)

	# 3. Parent / Power-User Design Studio Toggle
	var lab_card := _make_section_card(
		"Parent & Power-User Controls",
		ToyboxTheme.BG_SKY,
		"Keep the UI simple for kids by default, or enable Design Studio for raw tuning."
	)
	vbox.add_child(lab_card)
	var lab_box := lab_card.get_child(0) as VBoxContainer

	var banner := PanelContainer.new()
	var banner_style := ToyboxTheme.make_panel_style(Color(1.0, 0.96, 0.84, 1.0), ToyboxTheme.ACCENT_TANGERINE, 12, 2, 2)
	banner_style.content_margin_left = 14.0
	banner_style.content_margin_right = 14.0
	banner_style.content_margin_top = 10.0
	banner_style.content_margin_bottom = 10.0
	banner.add_theme_stylebox_override("panel", banner_style)
	lab_box.add_child(banner)

	var banner_lbl := Label.new()
	banner_lbl.text = "Power-User Mode: Enabling Design Studio adds the Design Studio button to the bottom bar and Customize in Studio on scene cards for physics, lighting, track, camera, and rule tuning."
	banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner_lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	banner_lbl.add_theme_font_size_override("font_size", 14)
	banner_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	banner.add_child(banner_lbl)

	_design_studio_row = ToyboxWidgets.ToyToggleRow.new("Enable Design Studio", false)
	_design_studio_row.toggled.connect(_on_design_studio_toggled)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _design_studio_row.check_btn)
	lab_box.add_child(_design_studio_row)


func _make_section_card(title: String, bg_col: Color, subtitle: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := ToyboxTheme.make_panel_style(bg_col, ToyboxTheme.BORDER_INK, 16, 2, 3)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	card.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var title_lbl := Label.new()
	title_lbl.text = title
	title_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	box.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = subtitle
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	box.add_child(sub_lbl)
	return card


func _on_auto_hide_toggled(enabled: bool) -> void:
	if _device_prefs != null:
		_device_prefs.set_auto_hide_hud(enabled)
	prefs_changed.emit()
	toast_requested.emit("Clean TV View: Auto-hide HUD on" if enabled else "HUD will stay visible")


func _on_auto_variety_toggled(enabled: bool) -> void:
	if _device_prefs != null:
		_device_prefs.set_auto_variety(enabled)
	if _director != null:
		_director.set_auto_variety(enabled)
	prefs_changed.emit()
	toast_requested.emit(
		"Auto-Roll enabled: unlocked options mix each round"
		if enabled
		else "Auto-Roll disabled: rounds repeat same setup"
	)


func _on_mute_audio_toggled(enabled: bool) -> void:
	if _device_prefs != null:
		_device_prefs.set_audio_muted(enabled)
	if _sound_engine != null:
		_sound_engine.set_muted(enabled)
	prefs_changed.emit()
	toast_requested.emit("Audio muted" if enabled else "Audio unmuted")


func _on_respawn_chip_pressed(style_id: String) -> void:
	if _device_prefs != null:
		_device_prefs.save_respawn_style(style_id)
	if _director != null:
		_director.set_respawn_style(style_id)
	refresh()
	prefs_changed.emit()
	toast_requested.emit("Respawn effect: %s" % ("Hex Beam" if style_id == "hex-beam" else "Rescue Drone"))


func _on_touch_chip_pressed(mode_id: String) -> void:
	if _device_prefs != null:
		_device_prefs.set_touch_drive_mode(mode_id)
	refresh()
	prefs_changed.emit()
	var label_map: Dictionary = {"auto": "Auto", "on": "Always On", "off": "Off"}
	toast_requested.emit("Touch drive controls: %s" % str(label_map.get(mode_id, mode_id)))


func _on_design_studio_toggled(enabled: bool) -> void:
	if _device_prefs != null:
		_device_prefs.set_design_studio_enabled(enabled)
	design_studio_enabled_changed.emit(enabled)
	prefs_changed.emit()
	toast_requested.emit(
		"Design Studio enabled in bottom bar & scene cards"
		if enabled
		else "Design Studio hidden"
	)


func _link_vertical_focus() -> void:
	if not is_inside_tree():
		return
	var hide_btn: Control = _auto_hide_row.check_btn if _auto_hide_row != null else null
	if hide_btn != null and not hide_btn.is_inside_tree():
		hide_btn = null
	var var_btn: Control = _auto_variety_row.check_btn if _auto_variety_row != null else null
	if var_btn != null and not var_btn.is_inside_tree():
		var_btn = null
	var mute_btn: Control = _mute_audio_row.check_btn if _mute_audio_row != null else null
	if mute_btn != null and not mute_btn.is_inside_tree():
		mute_btn = null
	var first_respawn: Control = _respawn_row_controls[0] if not _respawn_row_controls.is_empty() else null
	if first_respawn != null and not first_respawn.is_inside_tree():
		first_respawn = null
	var first_touch: Control = _touch_row_controls[0] if not _touch_row_controls.is_empty() else null
	if first_touch != null and not first_touch.is_inside_tree():
		first_touch = null
	var lab_btn: Control = _design_studio_row.check_btn if _design_studio_row != null else null
	if lab_btn != null and not lab_btn.is_inside_tree():
		lab_btn = null

	if hide_btn != null and var_btn != null:
		hide_btn.focus_neighbor_bottom = var_btn.get_path()
		var_btn.focus_neighbor_top = hide_btn.get_path()
	if var_btn != null and mute_btn != null:
		var_btn.focus_neighbor_bottom = mute_btn.get_path()
		mute_btn.focus_neighbor_top = var_btn.get_path()
	if mute_btn != null and first_respawn != null:
		mute_btn.focus_neighbor_bottom = first_respawn.get_path()
	elif mute_btn != null and first_touch != null:
		mute_btn.focus_neighbor_bottom = first_touch.get_path()
	for rchip in _respawn_row_controls:
		if rchip == null or not rchip.is_inside_tree():
			continue
		if mute_btn != null:
			rchip.focus_neighbor_top = mute_btn.get_path()
		if first_touch != null:
			rchip.focus_neighbor_bottom = first_touch.get_path()
	for chip in _touch_row_controls:
		if chip == null or not chip.is_inside_tree():
			continue
		if first_respawn != null:
			chip.focus_neighbor_top = first_respawn.get_path()
		elif mute_btn != null:
			chip.focus_neighbor_top = mute_btn.get_path()
		elif var_btn != null:
			chip.focus_neighbor_top = var_btn.get_path()
		if lab_btn != null:
			chip.focus_neighbor_bottom = lab_btn.get_path()
	if lab_btn != null and first_touch != null:
		lab_btn.focus_neighbor_top = first_touch.get_path()
