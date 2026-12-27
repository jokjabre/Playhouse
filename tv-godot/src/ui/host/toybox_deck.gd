class_name ToyboxDeck extends Control
## Full-height playful Toybox Deck overlay mounting all 6 Simple Mode tabs:
## Scenes, Events, Worlds, Car Packs, Tracks, and Look & Feel.

signal closed()
signal open_studio_requested()
signal open_garage_requested(pack_id: String)
signal surprise_mix_requested()
signal toast_requested(msg: String)

const TAB_SPECS: Array[Dictionary] = [
	{"id": "scenes", "label": "Scenes", "color": ToyboxTheme.ACCENT_SKY, "text_color": Color.WHITE},
	{"id": "events", "label": "Events", "color": ToyboxTheme.ACCENT_RED, "text_color": Color.WHITE},
	{"id": "worlds", "label": "Worlds", "color": ToyboxTheme.ACCENT_MINT, "text_color": Color.WHITE},
	{"id": "packs", "label": "Car Packs", "color": ToyboxTheme.ACCENT_SUN, "text_color": ToyboxTheme.INK_DARK},
	{"id": "tracks", "label": "Tracks", "color": ToyboxTheme.ACCENT_TANGERINE, "text_color": Color.WHITE},
	{"id": "look", "label": "Look & Feel", "color": ToyboxTheme.ACCENT_GRAPE, "text_color": Color.WHITE},
]

const EXTRA_SLOT_IDS: Array[String] = ["packs", "tracks", "look"]

var _director: ShowDirector = null
var _library_store: UserLibraryStore = null
var _community_scenes: CommunityScenesClient = null
var _community_packs: CommunityPacksClient = null
var _device_prefs: DevicePrefs = null

var _active_tab_id: String = "scenes"

var _tab_buttons: Dictionary = {}
var _header_controls: Array[Control] = []
var _tab_slots: Dictionary = {}
var _extra_panels: Dictionary = {}

var _scenes_tab: DeckScenesTab = null
var _events_tab: DeckEventsTab = null
var _worlds_tab: DeckWorldsTab = null
var _packs_tab: DeckPacksTab = null
var _tracks_tab: DeckTracksTab = null
var _look_tab: DeckLookTab = null
var _surprise_btn: ToyboxWidgets.ToyButton = null
var _close_btn: ToyboxWidgets.ToyButton = null


func _init() -> void:
	name = "ToyboxDeck"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	ToyboxTheme.apply_to_control(self)
	_build_ui()
	open_tab("scenes")


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func bind_runtime(
	director_or_ctx: Variant,
	library_store: UserLibraryStore = null,
	community_scenes: CommunityScenesClient = null,
	community_packs: CommunityPacksClient = null,
	device_prefs: DevicePrefs = null
) -> void:
	if director_or_ctx is Dictionary:
		var ctx := director_or_ctx as Dictionary
		_director = ctx.get("director", null) as ShowDirector
		_library_store = ctx.get("library_store", null) as UserLibraryStore
		_community_scenes = ctx.get("community_scenes", null) as CommunityScenesClient
		_community_packs = ctx.get("community_packs", null) as CommunityPacksClient
		_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
	else:
		_director = director_or_ctx as ShowDirector
		_library_store = library_store
		_community_scenes = community_scenes
		_community_packs = community_packs
		_device_prefs = device_prefs

	if _scenes_tab != null:
		var studio_enabled: bool = (
			_device_prefs.get_design_studio_enabled(false)
			if _device_prefs != null
			else false
		)
		_scenes_tab.set_studio_enabled(studio_enabled)
		_scenes_tab.bind_runtime(_director, _library_store, _community_scenes)
	if _events_tab != null:
		_events_tab.bind_runtime(_director)
	if _worlds_tab != null:
		_worlds_tab.bind_runtime(_director)

	for tab_id in _extra_panels.keys():
		var panel := _extra_panels[tab_id] as Control
		if panel != null:
			_bind_extra_panel(str(tab_id), panel)


func set_design_studio_enabled(enabled: bool) -> void:
	if _scenes_tab != null:
		_scenes_tab.set_studio_enabled(enabled)


func on_surface_opened(opts: Dictionary = {}) -> void:
	var target_tab: String = str(opts.get("tab", _active_tab_id))
	open_tab(target_tab)
	call_deferred(&"refresh_active_tab")


func on_surface_closed() -> void:
	visible = false


func focus_primary_button() -> void:
	focus_initial()


func mount_extra_tab(tab_id: String, panel: Control) -> void:
	if not (tab_id in EXTRA_SLOT_IDS) or panel == null:
		return
	var slot := _tab_slots.get(tab_id, null) as Control
	if slot == null:
		return

	for child in slot.get_children():
		slot.remove_child(child)
		child.queue_free()

	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slot.add_child(panel)
	_extra_panels[tab_id] = panel

	_connect_panel_signals(panel)
	if _director != null:
		_bind_extra_panel(tab_id, panel)
	if _active_tab_id == tab_id and panel.has_method("refresh"):
		panel.call("refresh")


func open_tab(tab_id: String) -> void:
	var target: String = tab_id if _tab_slots.has(tab_id) else "scenes"
	_active_tab_id = target
	visible = true

	for id_key in _tab_slots.keys():
		var slot := _tab_slots[id_key] as Control
		if slot != null:
			slot.visible = (str(id_key) == target)

	_refresh_tab_buttons()
	refresh_active_tab()
	focus_initial()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func get_active_tab() -> String:
	return _active_tab_id


func refresh_active_tab() -> void:
	var tab_refresh_map: Dictionary = {
		"scenes": Callable(self, &"_refresh_scenes_tab"),
		"events": Callable(self, &"_refresh_events_tab"),
		"worlds": Callable(self, &"_refresh_worlds_tab"),
	}
	var fn: Callable = tab_refresh_map.get(_active_tab_id, Callable())
	if fn.is_valid():
		fn.call()
		return

	var extra := _extra_panels.get(_active_tab_id, null) as Control
	if extra != null and extra.has_method("refresh"):
		extra.call("refresh")


func focus_initial() -> void:
	if not is_inside_tree():
		return
	var focus_map: Dictionary = {
		"scenes": Callable(self, &"_focus_scenes_tab"),
		"events": Callable(self, &"_focus_events_tab"),
		"worlds": Callable(self, &"_focus_worlds_tab"),
	}
	var fn: Callable = focus_map.get(_active_tab_id, Callable())
	if fn.is_valid():
		fn.call()
		return

	var extra := _extra_panels.get(_active_tab_id, null) as Control
	if extra != null and extra.has_method("focus_initial"):
		extra.call("focus_initial")
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_header_controls)


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = ToyboxTheme.OVERLAY_SCRIM
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 44)
	outer_margin.add_theme_constant_override("margin_right", 44)
	outer_margin.add_theme_constant_override("margin_top", 28)
	outer_margin.add_theme_constant_override("margin_bottom", 28)
	add_child(outer_margin)

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 26, 4, 10)
	)
	outer_margin.add_child(frame)

	var inner_margin := MarginContainer.new()
	inner_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner_margin.add_theme_constant_override("margin_left", 24)
	inner_margin.add_theme_constant_override("margin_right", 24)
	inner_margin.add_theme_constant_override("margin_top", 20)
	inner_margin.add_theme_constant_override("margin_bottom", 20)
	frame.add_child(inner_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 18)
	inner_margin.add_child(root_vbox)

	root_vbox.add_child(_build_header_bar())

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 3)
	divider.color = Color(ToyboxTheme.BORDER_INK, 0.14)
	root_vbox.add_child(divider)

	var body_stack := Control.new()
	body_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(body_stack)

	_mount_builtin_tabs(body_stack)
	_mount_extra_slots(body_stack)


func _build_header_bar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)

	_tab_buttons.clear()
	_header_controls.clear()

	for spec in TAB_SPECS:
		var tab_id: String = str(spec["id"])
		var label_text: String = str(spec["label"])
		var fill: Color = spec["color"]
		var txt_col: Color = spec["text_color"]
		var btn := ToyboxWidgets.ToyButton.make(label_text, fill, "", txt_col, 54.0)
		btn.add_theme_font_size_override("font_size", 19)
		btn.custom_minimum_size = Vector2(138.0, 54.0)
		btn.pressed.connect(func() -> void:
			open_tab(tab_id)
		)
		row.add_child(btn)
		_tab_buttons[tab_id] = btn
		_header_controls.append(btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_surprise_btn = ToyboxWidgets.ToyButton.make(
		"Surprise Mix!",
		ToyboxTheme.ACCENT_TANGERINE,
		"dice",
		Color.WHITE,
		56.0
	)
	_surprise_btn.custom_minimum_size = Vector2(210.0, 56.0)
	_surprise_btn.add_theme_font_size_override("font_size", 20)
	_surprise_btn.pressed.connect(func() -> void:
		surprise_mix_requested.emit()
	)
	row.add_child(_surprise_btn)
	_header_controls.append(_surprise_btn)

	_close_btn = ToyboxWidgets.ToyButton.make(
		"Close",
		ToyboxTheme.ACCENT_RED,
		"close",
		Color.WHITE,
		56.0
	)
	_close_btn.custom_minimum_size = Vector2(126.0, 56.0)
	_close_btn.add_theme_font_size_override("font_size", 19)
	_close_btn.pressed.connect(close)
	row.add_child(_close_btn)
	_header_controls.append(_close_btn)

	ToyboxWidgets.FocusHelper.wire_horizontal_row(_header_controls, true)
	return row


func _mount_builtin_tabs(body_stack: Control) -> void:
	_scenes_tab = DeckScenesTab.new()
	_scenes_tab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scenes_tab.open_studio_requested.connect(func() -> void:
		open_studio_requested.emit()
	)
	_scenes_tab.toast_requested.connect(_relay_toast)
	body_stack.add_child(_scenes_tab)
	_tab_slots["scenes"] = _scenes_tab

	_events_tab = DeckEventsTab.new()
	_events_tab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_events_tab.toast_requested.connect(_relay_toast)
	body_stack.add_child(_events_tab)
	_tab_slots["events"] = _events_tab

	_worlds_tab = DeckWorldsTab.new()
	_worlds_tab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_worlds_tab.toast_requested.connect(_relay_toast)
	body_stack.add_child(_worlds_tab)
	_tab_slots["worlds"] = _worlds_tab


func _mount_extra_slots(body_stack: Control) -> void:
	for tab_id in EXTRA_SLOT_IDS:
		var slot := Control.new()
		slot.name = "Slot_%s" % tab_id
		slot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
		slot.visible = false
		body_stack.add_child(slot)
		_tab_slots[tab_id] = slot

	_packs_tab = DeckPacksTab.new()
	mount_extra_tab("packs", _packs_tab)

	_tracks_tab = DeckTracksTab.new()
	mount_extra_tab("tracks", _tracks_tab)

	_look_tab = DeckLookTab.new()
	mount_extra_tab("look", _look_tab)


# ---------------------------------------------------------------------------
# Internal Helpers
# ---------------------------------------------------------------------------

func _refresh_tab_buttons() -> void:
	for spec in TAB_SPECS:
		var tab_id: String = str(spec["id"])
		var btn := _tab_buttons.get(tab_id, null) as ToyboxWidgets.ToyButton
		if btn == null:
			continue
		var is_active: bool = (tab_id == _active_tab_id)
		var base_col: Color = spec["color"]
		var fill: Color = base_col if is_active else Color.WHITE
		var txt_col: Color = spec["text_color"] if is_active else ToyboxTheme.INK_DARK
		var border: Color = ToyboxTheme.BORDER_INK if is_active else ToyboxTheme.INK_MUTED
		var shadow_y: int = 5 if is_active else 2
		btn.add_theme_stylebox_override("normal", ToyboxTheme.make_button_style(fill, border, 16, shadow_y))
		btn.add_theme_stylebox_override("hover", ToyboxTheme.make_button_style(fill.lightened(0.1), border, 16, shadow_y))
		btn.add_theme_color_override("font_color", txt_col)
		btn.add_theme_color_override("font_hover_color", txt_col)
		btn.add_theme_color_override("font_focus_color", txt_col)


func _connect_panel_signals(panel: Control) -> void:
	if panel.has_signal(&"toast_requested") and not panel.is_connected(&"toast_requested", _relay_toast):
		panel.connect(&"toast_requested", _relay_toast)
	if panel.has_signal(&"open_garage_requested") and not panel.is_connected(&"open_garage_requested", _relay_open_garage):
		panel.connect(&"open_garage_requested", _relay_open_garage)
	if panel.has_signal(&"open_studio_requested") and not panel.is_connected(&"open_studio_requested", _relay_open_studio):
		panel.connect(&"open_studio_requested", _relay_open_studio)


func _bind_extra_panel(tab_id: String, panel: Control) -> void:
	if not panel.has_method(&"bind_runtime"):
		return
	if tab_id == "packs":
		panel.call(&"bind_runtime", _director, _library_store, _community_packs)
		return
	panel.call(&"bind_runtime", _director)


func _refresh_scenes_tab() -> void:
	if _scenes_tab != null:
		_scenes_tab.refresh()


func _refresh_events_tab() -> void:
	if _events_tab != null:
		_events_tab.refresh()


func _refresh_worlds_tab() -> void:
	if _worlds_tab != null:
		_worlds_tab.refresh()


func _focus_scenes_tab() -> void:
	if _scenes_tab != null:
		_scenes_tab.focus_initial()


func _focus_events_tab() -> void:
	if _events_tab != null:
		_events_tab.focus_initial()


func _focus_worlds_tab() -> void:
	if _worlds_tab != null:
		_worlds_tab.focus_initial()


func _relay_toast(msg: String) -> void:
	toast_requested.emit(msg)


func _relay_open_garage(pack_id: String) -> void:
	open_garage_requested.emit(pack_id)


func _relay_open_studio() -> void:
	open_studio_requested.emit()
