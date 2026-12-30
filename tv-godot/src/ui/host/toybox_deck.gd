class_name ToyboxDeck extends Control
## Full-height playful Toybox Deck overlay mounting all 6 Simple Mode tabs:
## Scenes, Events, Worlds, Car Packs, Tracks, and Look & Feel,
## plus the Live Mix Strip showing active locks, Roll Unlocked, Pin Setup,
## Unlock All, and Save Mix.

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
var _thumbnail_capturer: SceneThumbnailCapturer = null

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

var _mix_strip: PanelContainer = null
var _scenes_mix_cue: HBoxContainer = null
var _mix_chips_flow: HFlowContainer = null
var _surprise_btn: ToyboxWidgets.ToyButton = null
var _pin_setup_btn: ToyboxWidgets.ToyButton = null
var _unlock_all_btn: ToyboxWidgets.ToyButton = null
var _save_mix_btn: ToyboxWidgets.ToyButton = null
var _save_mix_row: HBoxContainer = null
var _save_mix_input: LineEdit = null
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
		if _save_mix_row != null and _save_mix_row.visible:
			_save_mix_row.visible = false
			return
		close()


func bind_runtime(
	director_or_ctx: Variant,
	library_store: UserLibraryStore = null,
	community_scenes: CommunityScenesClient = null,
	community_packs: CommunityPacksClient = null,
	device_prefs: DevicePrefs = null
) -> void:
	_disconnect_director_signals()
	if director_or_ctx is Dictionary:
		var ctx := director_or_ctx as Dictionary
		_director = ctx.get("director", null) as ShowDirector
		_library_store = ctx.get("library_store", null) as UserLibraryStore
		_community_scenes = ctx.get("community_scenes", null) as CommunityScenesClient
		_community_packs = ctx.get("community_packs", null) as CommunityPacksClient
		_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
		_thumbnail_capturer = ctx.get("thumbnail_capturer", null) as SceneThumbnailCapturer
	else:
		_director = director_or_ctx as ShowDirector
		_library_store = library_store
		_community_scenes = community_scenes
		_community_packs = community_packs
		_device_prefs = device_prefs
		_thumbnail_capturer = null

	_connect_director_signals()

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

	_refresh_mix_strip()


func set_design_studio_enabled(enabled: bool) -> void:
	if _scenes_tab != null:
		_scenes_tab.set_studio_enabled(enabled)


func on_surface_opened(opts: Dictionary = {}) -> void:
	var target_tab: String = str(opts.get("tab", _active_tab_id))
	open_tab(target_tab)
	call_deferred(&"_deferred_post_open_refresh")


func _deferred_post_open_refresh() -> void:
	if not visible:
		return
	refresh_active_tab()
	focus_initial()


func on_surface_closed() -> void:
	if _save_mix_row != null:
		_save_mix_row.visible = false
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
	_refresh_mix_strip()
	refresh_active_tab()
	focus_initial()


func close() -> void:
	if not visible:
		return
	if _save_mix_row != null:
		_save_mix_row.visible = false
	visible = false
	closed.emit()


func get_active_tab() -> String:
	return _active_tab_id


func refresh_active_tab() -> void:
	_refresh_mix_strip()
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
	outer_margin.add_theme_constant_override("margin_top", 24)
	outer_margin.add_theme_constant_override("margin_bottom", 24)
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
	inner_margin.add_theme_constant_override("margin_top", 18)
	inner_margin.add_theme_constant_override("margin_bottom", 18)
	frame.add_child(inner_margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 12)
	inner_margin.add_child(root_vbox)

	root_vbox.add_child(_build_header_bar())
	root_vbox.add_child(_build_scenes_mix_cue())
	root_vbox.add_child(_build_live_mix_strip())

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
		var btn := ToyboxWidgets.ToyButton.make(label_text, fill, "", txt_col, 52.0)
		btn.add_theme_font_size_override("font_size", 19)
		btn.custom_minimum_size = Vector2(138.0, 52.0)
		btn.pressed.connect(func() -> void:
			open_tab(tab_id)
		)
		row.add_child(btn)
		_tab_buttons[tab_id] = btn
		_header_controls.append(btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	_close_btn = ToyboxWidgets.ToyButton.make(
		"Close",
		ToyboxTheme.ACCENT_RED,
		"close",
		Color.WHITE,
		52.0
	)
	_close_btn.custom_minimum_size = Vector2(126.0, 52.0)
	_close_btn.add_theme_font_size_override("font_size", 19)
	_close_btn.pressed.connect(close)
	row.add_child(_close_btn)
	_header_controls.append(_close_btn)

	ToyboxWidgets.FocusHelper.wire_horizontal_row(_header_controls, true)
	return row


func _build_scenes_mix_cue() -> HBoxContainer:
	_scenes_mix_cue = HBoxContainer.new()
	_scenes_mix_cue.name = "ScenesMixCue"
	_scenes_mix_cue.add_theme_constant_override("separation", 12)

	var cue_lbl := Label.new()
	cue_lbl.text = "Pick a ready-made show to start right away"
	cue_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cue_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cue_lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	cue_lbl.add_theme_font_size_override("font_size", 16)
	cue_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	_scenes_mix_cue.add_child(cue_lbl)

	var mix_cue_btn := ToyboxWidgets.ToyButton.make(
		"Mix Your Own →",
		Color.WHITE,
		"",
		ToyboxTheme.INK_DARK,
		38.0
	)
	mix_cue_btn.custom_minimum_size = Vector2(170.0, 38.0)
	mix_cue_btn.add_theme_font_size_override("font_size", 15)
	mix_cue_btn.pressed.connect(func() -> void:
		open_tab("events")
	)
	_scenes_mix_cue.add_child(mix_cue_btn)
	return _scenes_mix_cue


func _build_live_mix_strip() -> PanelContainer:
	_mix_strip = PanelContainer.new()
	_mix_strip.name = "LiveMixStrip"
	_mix_strip.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 16, 2, 3)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_mix_strip.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 10)
	vbox.add_child(main_row)

	var strip_title := Label.new()
	strip_title.text = "Live Mix"
	strip_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip_title.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	strip_title.add_theme_font_size_override("font_size", 17)
	strip_title.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	main_row.add_child(strip_title)

	_mix_chips_flow = HFlowContainer.new()
	_mix_chips_flow.name = "MixLocksFlow"
	_mix_chips_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mix_chips_flow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mix_chips_flow.add_theme_constant_override("h_separation", 6)
	_mix_chips_flow.add_theme_constant_override("v_separation", 6)
	main_row.add_child(_mix_chips_flow)

	var actions := HBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_theme_constant_override("separation", 8)
	main_row.add_child(actions)

	_surprise_btn = ToyboxWidgets.ToyButton.make(
		"Roll Unlocked",
		ToyboxTheme.ACCENT_TANGERINE,
		"dice",
		Color.WHITE,
		42.0
	)
	_surprise_btn.custom_minimum_size = Vector2(166.0, 42.0)
	_surprise_btn.add_theme_font_size_override("font_size", 15)
	ToyboxWidgets.ToyTooltip.attach(_surprise_btn, "Keep locked options and roll everything else")
	_surprise_btn.pressed.connect(_on_roll_unlocked_pressed)
	actions.add_child(_surprise_btn)

	_pin_setup_btn = ToyboxWidgets.ToyButton.make(
		"Pin Setup",
		Color.WHITE,
		"lock",
		ToyboxTheme.INK_DARK,
		42.0
	)
	_pin_setup_btn.custom_minimum_size = Vector2(132.0, 42.0)
	_pin_setup_btn.add_theme_font_size_override("font_size", 15)
	ToyboxWidgets.ToyTooltip.attach(_pin_setup_btn, "Keep replaying this exact rolled combo on fresh tracks")
	_pin_setup_btn.pressed.connect(_on_pin_setup_pressed)
	actions.add_child(_pin_setup_btn)

	_unlock_all_btn = ToyboxWidgets.ToyButton.make(
		"Unlock All",
		Color.WHITE,
		"unlock",
		ToyboxTheme.INK_DARK,
		42.0
	)
	_unlock_all_btn.custom_minimum_size = Vector2(132.0, 42.0)
	_unlock_all_btn.add_theme_font_size_override("font_size", 15)
	ToyboxWidgets.ToyTooltip.attach(_unlock_all_btn, "Clear all locks back to Everything Random")
	_unlock_all_btn.pressed.connect(_on_unlock_all_pressed)
	actions.add_child(_unlock_all_btn)

	_save_mix_btn = ToyboxWidgets.ToyButton.make(
		"Save Mix",
		ToyboxTheme.ACCENT_MINT,
		"plus",
		Color.WHITE,
		42.0
	)
	_save_mix_btn.custom_minimum_size = Vector2(128.0, 42.0)
	_save_mix_btn.add_theme_font_size_override("font_size", 15)
	ToyboxWidgets.ToyTooltip.attach(_save_mix_btn, "Save current locks & setup to My Scenes")
	_save_mix_btn.pressed.connect(_on_save_mix_toggle)
	actions.add_child(_save_mix_btn)

	_save_mix_row = HBoxContainer.new()
	_save_mix_row.visible = false
	_save_mix_row.add_theme_constant_override("separation", 8)
	vbox.add_child(_save_mix_row)

	_save_mix_input = LineEdit.new()
	_save_mix_input.placeholder_text = "Name this Mix (saves locked options + random slots)..."
	_save_mix_input.max_length = 48
	_save_mix_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_mix_input.custom_minimum_size = Vector2(260.0, 38.0)
	_save_mix_input.text_submitted.connect(func(_t: String) -> void:
		_on_confirm_save_mix()
	)
	_save_mix_row.add_child(_save_mix_input)

	var confirm_btn := ToyboxWidgets.ToyButton.make("Save", ToyboxTheme.ACCENT_MINT, "check", Color.WHITE, 38.0)
	confirm_btn.custom_minimum_size = Vector2(96.0, 38.0)
	confirm_btn.add_theme_font_size_override("font_size", 14)
	confirm_btn.pressed.connect(_on_confirm_save_mix)
	_save_mix_row.add_child(confirm_btn)

	var cancel_btn := ToyboxWidgets.ToyButton.make("Cancel", ToyboxTheme.INK_MUTED, "", Color.WHITE, 38.0)
	cancel_btn.custom_minimum_size = Vector2(88.0, 38.0)
	cancel_btn.add_theme_font_size_override("font_size", 14)
	cancel_btn.pressed.connect(func() -> void:
		_save_mix_row.visible = false
	)
	_save_mix_row.add_child(cancel_btn)

	_refresh_mix_strip()
	return _mix_strip


func _refresh_mix_strip() -> void:
	var on_scenes_tab: bool = (_active_tab_id == "scenes")
	if _scenes_mix_cue != null:
		_scenes_mix_cue.visible = on_scenes_tab
	if _mix_strip != null:
		_mix_strip.visible = not on_scenes_tab
	if on_scenes_tab and _save_mix_row != null:
		_save_mix_row.visible = false
	if _mix_chips_flow == null:
		return
	for child in _mix_chips_flow.get_children():
		_mix_chips_flow.remove_child(child)
		child.queue_free()

	var catalog := _director.scene_catalog if (_director != null and _director.scene_catalog != null) else SceneCatalogLoader.load_catalog()
	var locked_dims: PackedStringArray = _director.get_locked_dims() if _director != null else PackedStringArray()
	var pinned: bool = _director.replay_pinned if _director != null else false
	var recipe: SceneTypes.SceneData = _director.mix_recipe if _director != null else null
	var active: SceneTypes.SceneData = _director.active_scene if _director != null else recipe

	if pinned:
		var pin_pill := _make_strip_badge("PINNED COMBO", ToyboxTheme.ACCENT_SUN, ToyboxTheme.INK_DARK)
		_mix_chips_flow.add_child(pin_pill)

	if locked_dims.is_empty():
		var msg := "Everything Random (tap any option below to lock it)" if not pinned else "Replaying current rolled setup each round"
		_mix_chips_flow.add_child(_make_strip_badge(msg, Color.WHITE, ToyboxTheme.INK_MUTED))
	else:
		for dim in locked_dims:
			var dim_label: String = str(SurpriseMix.DIM_LABELS.get(dim, dim))
			var val_label: String = SurpriseMix.format_dim_value(active if active != null else recipe, dim, catalog)
			var chip := ToyboxWidgets.ToyChip.make("%s: %s  ×" % [dim_label, val_label], ToyboxTheme.ACCENT_SKY)
			chip.set_active(true)
			chip.custom_minimum_size = Vector2(0.0, 34.0)
			chip.add_theme_font_size_override("font_size", 13)
			var lock_tex := ToyboxTheme.get_icon("lock")
			if lock_tex != null:
				chip.icon = lock_tex
				chip.expand_icon = true
			ToyboxWidgets.ToyTooltip.attach(chip, "Click to unlock %s (returns to Random)" % dim_label)
			var d := dim
			chip.pressed.connect(func() -> void:
				_on_unlock_single_dim(d, dim_label)
			)
			_mix_chips_flow.add_child(chip)

	if _pin_setup_btn != null:
		_pin_setup_btn.text = "Pinned" if pinned else "Pin Setup"
		_pin_setup_btn.accent_color = ToyboxTheme.ACCENT_SUN if pinned else Color.WHITE
		_pin_setup_btn.text_color_override = ToyboxTheme.INK_DARK
		_pin_setup_btn._update_styles()

	if _unlock_all_btn != null:
		_unlock_all_btn.disabled = locked_dims.is_empty() and not pinned
		_unlock_all_btn._update_styles()

	if _save_mix_btn != null:
		_save_mix_btn.visible = _library_store != null


func _make_strip_badge(text: String, fill: Color, text_col: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := ToyboxTheme.make_panel_style(fill, Color(ToyboxTheme.BORDER_INK, 0.35), 10, 2, 1)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	pill.add_theme_stylebox_override("panel", sb)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", text_col)
	pill.add_child(lbl)
	return pill


func _mount_builtin_tabs(body_stack: Control) -> void:
	_scenes_tab = DeckScenesTab.new()
	_scenes_tab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scenes_tab.scene_selected.connect(_on_scene_selected_from_deck)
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
# Live Mix Strip Actions
# ---------------------------------------------------------------------------

func _on_roll_unlocked_pressed() -> void:
	if _director != null:
		_director.next_round()
		_director.resume()
		toast_requested.emit("Rolled unlocked options!")
		refresh_active_tab()
		return
	surprise_mix_requested.emit()


func _on_pin_setup_pressed() -> void:
	if _director == null:
		return
	var pinned := _director.toggle_replay_pinned()
	toast_requested.emit(
		"Setup Pinned — rounds replay this matchup"
		if pinned
		else "Setup Unpinned — unlocked options will roll"
	)
	_refresh_mix_strip()


func _on_unlock_all_pressed() -> void:
	if _director == null:
		return
	_director.unlock_all_mix()
	toast_requested.emit("All options unlocked (Everything Random)")
	refresh_active_tab()


func _on_unlock_single_dim(dim: String, dim_label: String) -> void:
	if _director == null:
		return
	_director.set_dim_locked(dim, false)
	toast_requested.emit("Unlocked %s (now Random)" % dim_label)
	refresh_active_tab()


func _on_save_mix_toggle() -> void:
	if _save_mix_row == null or _save_mix_input == null:
		return
	_save_mix_row.visible = not _save_mix_row.visible
	if _save_mix_row.visible:
		var default_name := "My Mix"
		if _director != null and _director.active_scene != null and not _director.active_scene.name.is_empty():
			if _director.active_scene.name != "Live Mix":
				default_name = _director.active_scene.name
		_save_mix_input.text = default_name
		if is_inside_tree():
			_save_mix_input.grab_focus()
			_save_mix_input.select_all()


func _on_confirm_save_mix() -> void:
	if _director == null or _library_store == null or _save_mix_input == null:
		return
	var custom_name := _save_mix_input.text.strip_edges()
	if custom_name.is_empty():
		toast_requested.emit("Enter a name for your mix")
		return
	var to_save := _director.export_mix_recipe_for_save(custom_name)
	_save_mix_row.visible = false
	if _thumbnail_capturer != null and _thumbnail_capturer.can_capture():
		_thumbnail_capturer.capture_current_scene_thumbnail(func(image_data: String) -> void:
			_finalize_save_mix(to_save, image_data)
		)
		return
	_finalize_save_mix(to_save, "")


func _finalize_save_mix(to_save: SceneTypes.SceneData, image_data: String) -> void:
	if _library_store == null or to_save == null:
		return
	if not image_data.is_empty():
		to_save.thumbnail_hint["imageData"] = image_data
	var saved := _library_store.save_user_scene(to_save)
	if saved == null:
		toast_requested.emit("Could not save mix")
		return
	toast_requested.emit("Saved \"%s\" to My Scenes!" % saved.name)
	if _scenes_tab != null:
		_scenes_tab.refresh()


# ---------------------------------------------------------------------------
# Internal Helpers
# ---------------------------------------------------------------------------

func _connect_director_signals() -> void:
	if _director == null:
		return
	if not _director.mix_state_changed.is_connected(_on_director_mix_changed):
		_director.mix_state_changed.connect(_on_director_mix_changed)
	if not _director.replay_pin_changed.is_connected(_on_director_pin_changed):
		_director.replay_pin_changed.connect(_on_director_pin_changed)
	if not _director.scene_loaded.is_connected(_on_director_scene_loaded):
		_director.scene_loaded.connect(_on_director_scene_loaded)


func _disconnect_director_signals() -> void:
	if _director == null:
		return
	if _director.mix_state_changed.is_connected(_on_director_mix_changed):
		_director.mix_state_changed.disconnect(_on_director_mix_changed)
	if _director.replay_pin_changed.is_connected(_on_director_pin_changed):
		_director.replay_pin_changed.disconnect(_on_director_pin_changed)
	if _director.scene_loaded.is_connected(_on_director_scene_loaded):
		_director.scene_loaded.disconnect(_on_director_scene_loaded)


func _on_director_mix_changed() -> void:
	if visible:
		refresh_active_tab()


func _on_director_pin_changed(_pinned: bool) -> void:
	if visible:
		_refresh_mix_strip()


func _on_director_scene_loaded(_scene: SceneTypes.SceneData) -> void:
	if visible:
		_refresh_mix_strip()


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


func _on_scene_selected_from_deck(_scene: SceneTypes.SceneData) -> void:
	close()
