class_name SettingsModalOverlay extends Control
## Centered Bright Playful Toybox Settings modal overlay (~960x680) hosting
## Display, Streaming & Pairing, Interface, and Library tabs.
## Implements HostUiShell surface hooks and D-pad/gamepad focus wiring.

signal closed()
signal prefs_changed()
signal design_studio_enabled_changed(enabled: bool)
signal toast_requested(msg: String)

const TAB_DISPLAY: String = "display"
const TAB_STREAMING: String = "streaming"
const TAB_INTERFACE: String = "interface"
const TAB_LIBRARY: String = "library"

const TAB_SPECS: Array[Dictionary] = [
	{"id": "display", "label": "Display", "color": ToyboxTheme.ACCENT_SKY, "text_color": Color.WHITE},
	{"id": "streaming", "label": "Streaming & Pairing", "color": ToyboxTheme.ACCENT_MINT, "text_color": Color.WHITE},
	{"id": "interface", "label": "Interface", "color": ToyboxTheme.ACCENT_TANGERINE, "text_color": Color.WHITE},
	{"id": "library", "label": "Library", "color": ToyboxTheme.ACCENT_GRAPE, "text_color": Color.WHITE},
]

const MODAL_SIZE: Vector2 = Vector2(1020.0, 820.0)

var _host_shell: HostUiShell = null
var _runtime_ctx: Dictionary = {}
var _active_tab_id: String = TAB_DISPLAY

var _card: PanelContainer = null
var _tab_buttons: Dictionary = {}
var _header_controls: Array[Control] = []
var _close_btn: ToyboxWidgets.ToyButton = null
var _tab_container: Control = null

var _display_tab: SettingsDisplayTab = null
var _streaming_tab: SettingsStreamingTab = null
var _interface_tab: SettingsInterfaceTab = null
var _library_tab: SettingsLibraryTab = null
var _tabs_by_id: Dictionary = {}


func _init() -> void:
	name = "SettingsModalOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	ToyboxTheme.apply_to_control(self)
	_build_ui()
	open_tab(TAB_DISPLAY)


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		_wire_header_focus()
		_sync_modal_size()
		resized.connect(_sync_modal_size)


func _sync_modal_size() -> void:
	if _card == null or not is_inside_tree():
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	_card.custom_minimum_size = Vector2(
		minf(MODAL_SIZE.x, maxf(640.0, vp.x - 64.0)),
		minf(MODAL_SIZE.y, maxf(520.0, vp.y - 64.0))
	)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		if handle_back():
			var vp := get_viewport()
			if vp != null:
				vp.set_input_as_handled()


func set_host_shell(shell: HostUiShell) -> void:
	_host_shell = shell


func bind_runtime(ctx: Dictionary) -> void:
	_runtime_ctx = ctx.duplicate()
	for tab_key in _tabs_by_id.keys():
		var tab := _tabs_by_id[tab_key] as Control
		if tab != null and tab.has_method(&"bind_runtime"):
			tab.call(&"bind_runtime", _runtime_ctx)


func on_surface_opened(opts: Dictionary = {}) -> void:
	visible = true
	var requested_tab: String = _normalize_tab_id(str(opts.get("tab", TAB_DISPLAY)))
	open_tab(requested_tab)
	refresh()
	focus_primary_button()


func on_surface_closed() -> void:
	if _library_tab != null:
		_library_tab.cancel_reset_confirmation()
	visible = false


func close() -> void:
	if not visible:
		return
	on_surface_closed()
	closed.emit()


func handle_back() -> bool:
	if not visible:
		return false
	if _active_tab_id == TAB_LIBRARY and _library_tab != null and _library_tab.is_confirming_reset():
		_library_tab.cancel_reset_confirmation()
		focus_primary_button()
		return true
	close()
	return true


func refresh() -> void:
	for tab_key in _tabs_by_id.keys():
		var tab := _tabs_by_id[tab_key] as Control
		if tab != null and tab.has_method(&"refresh"):
			tab.call(&"refresh")
	_wire_header_focus()


func open_tab(tab_id: String) -> void:
	var resolved: String = _normalize_tab_id(tab_id)
	_active_tab_id = resolved
	for key in _tabs_by_id.keys():
		var tab := _tabs_by_id[key] as Control
		if tab != null:
			tab.visible = (str(key) == resolved)
	_update_tab_button_styles()
	var active_tab := _tabs_by_id.get(resolved, null) as Control
	if active_tab != null:
		for child in active_tab.get_children():
			if child is ScrollContainer:
				(child as ScrollContainer).scroll_vertical = 0
		if active_tab.has_method(&"refresh"):
			active_tab.call(&"refresh")


func get_active_tab_id() -> String:
	return _active_tab_id


func focus_primary_button() -> void:
	if not is_inside_tree():
		return
	var active_tab := _tabs_by_id.get(_active_tab_id, null) as Control
	if active_tab != null and active_tab.has_method(&"get_primary_focus_control"):
		var target := active_tab.call(&"get_primary_focus_control") as Control
		if target != null and target.visible and target.is_inside_tree():
			target.grab_focus()
			return
	var active_btn := _tab_buttons.get(_active_tab_id, null) as Control
	if active_btn != null and active_btn.visible and active_btn.is_inside_tree():
		active_btn.grab_focus()
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_header_controls)


func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = ToyboxTheme.OVERLAY_SCRIM
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.gui_input.connect(_on_scrim_gui_input)
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = MODAL_SIZE
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var card_style := ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 24, 4, 12)
	card_style.content_margin_left = 26.0
	card_style.content_margin_right = 26.0
	card_style.content_margin_top = 22.0
	card_style.content_margin_bottom = 22.0
	_card.add_theme_stylebox_override("panel", card_style)
	center.add_child(_card)

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 16)
	_card.add_child(root_vbox)

	# Header Row
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root_vbox.add_child(header)

	var title_box := HBoxContainer.new()
	title_box.add_theme_constant_override("separation", 10)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	var icon_tex: Texture2D = ToyboxTheme.get_icon("settings")
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(28.0, 28.0)
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.modulate = ToyboxTheme.INK_DARK
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_box.add_child(icon_rect)

	var title_lbl := Label.new()
	title_lbl.text = "Settings & Devices"
	title_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title_lbl.add_theme_font_size_override("font_size", 26)
	title_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.add_child(title_lbl)

	_close_btn = ToyboxWidgets.ToyButton.make("Close", ToyboxTheme.ACCENT_RED, "close", Color.WHITE, 46.0)
	_close_btn.custom_minimum_size = Vector2(126.0, 46.0)
	_close_btn.pressed.connect(close)
	header.add_child(_close_btn)

	# Category Tabs Row
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	root_vbox.add_child(tab_row)

	for spec in TAB_SPECS:
		var tab_id: String = str(spec["id"])
		var label_text: String = str(spec["label"])
		var accent: Color = spec["color"] as Color
		var txt_col: Color = spec["text_color"] as Color
		var btn := ToyboxWidgets.ToyButton.make(label_text, accent, "", txt_col, 48.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(Callable(self, &"_on_tab_button_pressed").bind(tab_id))
		tab_row.add_child(btn)
		_tab_buttons[tab_id] = btn
		_header_controls.append(btn)

	_header_controls.append(_close_btn)

	# Tab Content Host
	_tab_container = Control.new()
	_tab_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(_tab_container)

	_display_tab = SettingsDisplayTab.new()
	_display_tab.prefs_changed.connect(_on_child_prefs_changed)
	_display_tab.toast_requested.connect(_on_child_toast_requested)
	_add_tab(TAB_DISPLAY, _display_tab)

	_streaming_tab = SettingsStreamingTab.new()
	_streaming_tab.prefs_changed.connect(_on_child_prefs_changed)
	_streaming_tab.toast_requested.connect(_on_child_toast_requested)
	_add_tab(TAB_STREAMING, _streaming_tab)

	_interface_tab = SettingsInterfaceTab.new()
	_interface_tab.prefs_changed.connect(_on_child_prefs_changed)
	_interface_tab.design_studio_enabled_changed.connect(_on_child_design_studio_enabled_changed)
	_interface_tab.toast_requested.connect(_on_child_toast_requested)
	_add_tab(TAB_INTERFACE, _interface_tab)

	_library_tab = SettingsLibraryTab.new()
	_library_tab.library_changed.connect(_on_library_changed)
	_library_tab.prefs_changed.connect(_on_library_prefs_changed)
	_library_tab.toast_requested.connect(_on_child_toast_requested)
	_add_tab(TAB_LIBRARY, _library_tab)


func _add_tab(tab_id: String, panel: Control) -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.visible = false
	_tab_container.add_child(panel)
	_tabs_by_id[tab_id] = panel


func _update_tab_button_styles() -> void:
	for spec in TAB_SPECS:
		var tab_id: String = str(spec["id"])
		var btn := _tab_buttons.get(tab_id, null) as ToyboxWidgets.ToyButton
		if btn == null:
			continue
		var is_active: bool = tab_id == _active_tab_id
		var fill: Color = spec["color"] as Color if is_active else Color.WHITE
		var text_col: Color = spec["text_color"] as Color if is_active else ToyboxTheme.INK_DARK
		btn.accent_color = fill
		btn.text_color_override = text_col
		btn._update_styles()


func _wire_header_focus() -> void:
	if not is_inside_tree():
		return
	var in_tree: Array[Control] = []
	for c in _header_controls:
		if c != null and c.is_inside_tree():
			in_tree.append(c)
	if not in_tree.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(in_tree, true)


func _normalize_tab_id(raw_id: String) -> String:
	var clean: String = raw_id.strip_edges().to_lower()
	if clean == "stream" or clean == "streaming":
		return TAB_STREAMING
	if _tabs_by_id.has(clean):
		return clean
	return TAB_DISPLAY


func _on_tab_button_pressed(tab_id: String) -> void:
	open_tab(tab_id)


func _on_scrim_gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if _is_primary_pointer_press(event):
		close()
		accept_event()


static func _is_primary_pointer_press(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		return mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if event is InputEventScreenTouch:
		return (event as InputEventScreenTouch).pressed
	return false


func _on_child_prefs_changed() -> void:
	prefs_changed.emit()
	if _host_shell != null:
		_host_shell.notify_prefs_changed()


func _on_child_design_studio_enabled_changed(enabled: bool) -> void:
	design_studio_enabled_changed.emit(enabled)
	if _host_shell != null:
		_host_shell.notify_design_studio_enabled_changed(enabled)


func _on_library_changed() -> void:
	if _host_shell != null:
		_host_shell.refresh_hud()


func _on_library_prefs_changed() -> void:
	if _display_tab != null:
		_display_tab.refresh()
	if _interface_tab != null:
		_interface_tab.refresh()
	_on_child_prefs_changed()


func _on_child_toast_requested(msg: String) -> void:
	toast_requested.emit(msg)
	if _host_shell != null:
		_host_shell.show_toast(msg)
	elif is_inside_tree():
		ToyboxWidgets.ToyToast.show_toast(self, msg)
