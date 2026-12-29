class_name DeckWorldsTab extends Control
## ToyboxDeck Worlds tab: chunky 3-way Time of Day selector (Day / Sunset / Night)
## and Stage / Location cards with procedural CardArtBadge previews.

signal toast_requested(msg: String)

const MIN_CARD_WIDTH: float = 260.0
const MAX_COLUMNS: int = 3

const LIGHTING_OPTIONS: Array[Dictionary] = [
	{"id": "__random__", "label": "Random", "color": ToyboxTheme.ACCENT_SKY, "text_color": Color.WHITE},
	{"id": "day", "label": "Day", "color": ToyboxTheme.ACCENT_SUN, "text_color": ToyboxTheme.INK_DARK},
	{"id": "sunset", "label": "Sunset", "color": ToyboxTheme.ACCENT_TANGERINE, "text_color": Color.WHITE},
	{"id": "night", "label": "Night", "color": ToyboxTheme.ACCENT_GRAPE, "text_color": Color.WHITE},
]

var _director: ShowDirector = null

var _lighting_buttons: Dictionary = {}
var _lighting_row_controls: Array[Control] = []
var _scroll: ScrollContainer = null
var _stages_grid: GridContainer = null
var _stage_cards: Array[Control] = []


func _init() -> void:
	name = "DeckWorldsTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	resized.connect(_update_grid_columns)


func bind_runtime(director: ShowDirector) -> void:
	if _director != null:
		if _director.scene_loaded.is_connected(_on_director_changed):
			_director.scene_loaded.disconnect(_on_director_changed)
		if _director.lighting_changed.is_connected(_on_lighting_changed):
			_director.lighting_changed.disconnect(_on_lighting_changed)
		if _director.scene_combo_changed.is_connected(_on_combo_changed):
			_director.scene_combo_changed.disconnect(_on_combo_changed)
	_director = director
	if _director != null:
		_director.scene_loaded.connect(_on_director_changed)
		_director.lighting_changed.connect(_on_lighting_changed)
		_director.scene_combo_changed.connect(_on_combo_changed)
	refresh()


func refresh() -> void:
	_update_lighting_buttons()
	_rebuild_stages_grid()
	_update_grid_columns()


func focus_initial() -> void:
	if not _stage_cards.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_stage_cards)
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_lighting_row_controls)


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	root.add_child(_build_lighting_bar())

	var header := Label.new()
	header.text = "Stages & Worlds"
	header.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	header.add_theme_font_size_override("font_size", 24)
	header.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	root.add_child(header)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 14)
	_scroll.add_child(margin)

	_stages_grid = GridContainer.new()
	_stages_grid.columns = MAX_COLUMNS
	_stages_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stages_grid.add_theme_constant_override("h_separation", 20)
	_stages_grid.add_theme_constant_override("v_separation", 20)
	margin.add_child(_stages_grid)


func _build_lighting_bar() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 16, 3, 4)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)

	var lbl := Label.new()
	lbl.text = "Time of Day"
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 22)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	lbl.custom_minimum_size = Vector2(160, 0)
	row.add_child(lbl)

	_lighting_buttons.clear()
	_lighting_row_controls.clear()
	for opt in LIGHTING_OPTIONS:
		var mode_id: String = str(opt["id"])
		var label_text: String = str(opt["label"])
		var fill: Color = opt["color"]
		var txt_col: Color = opt["text_color"]
		var btn := ToyboxWidgets.ToyButton.make(label_text, fill, "", txt_col, 52.0)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 20)
		btn.pressed.connect(func() -> void:
			_on_select_lighting(mode_id, label_text)
		)
		row.add_child(btn)
		_lighting_buttons[mode_id] = btn
		_lighting_row_controls.append(btn)

	ToyboxWidgets.FocusHelper.wire_horizontal_row(_lighting_row_controls, true)
	return panel


# ---------------------------------------------------------------------------
# Grid Population
# ---------------------------------------------------------------------------

func _rebuild_stages_grid() -> void:
	for child in _stages_grid.get_children():
		_stages_grid.remove_child(child)
		child.queue_free()
	_stage_cards.clear()

	var catalog := _get_catalog()
	var active_stage_id: String = _get_active_stage_id()
	var active_lighting: String = _get_active_lighting()
	var stage_locked: bool = _is_dim_locked(SurpriseMix.DIM_STAGE)

	var rand_card := _build_random_stage_card(not stage_locked, active_stage_id, active_lighting, catalog)
	_stages_grid.add_child(rand_card)
	_stage_cards.append(rand_card)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_card)

	for st in catalog.stages:
		if st == null:
			continue
		var card := _build_stage_card(st, st.id == active_stage_id, stage_locked, active_lighting)
		_stages_grid.add_child(card)
		_stage_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	ToyboxWidgets.FocusHelper.wire_grid(_stage_cards, _stages_grid.columns, false)


func _build_random_stage_card(
	is_random_active: bool,
	active_stage_id: String,
	active_lighting: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(320.0, 270.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_random_active)

	var st_meta := catalog.get_stage(active_stage_id)
	var cur_name: String = st_meta.name if st_meta != null else active_stage_id.capitalize()
	card.title_label.text = "Random World"
	card.subtitle_label.text = "Rolls a fresh world each race · Now: %s" % cur_name
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var art := CardArtBadge.make_world(active_stage_id, active_lighting)
	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0, 150)
	art_box.add_child(art)

	var pill_margin := MarginContainer.new()
	pill_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pill_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_margin.add_theme_constant_override("margin_left", 10)
	pill_margin.add_theme_constant_override("margin_right", 10)
	pill_margin.add_theme_constant_override("margin_top", 10)
	art_box.add_child(pill_margin)

	var pill_row := HBoxContainer.new()
	pill_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_margin.add_child(pill_row)
	if is_random_active:
		pill_row.add_child(_make_pill("RANDOM", ToyboxTheme.ACCENT_TANGERINE, Color.WHITE))

	card.pressed.connect(_on_unlock_stage)
	return card


func _build_stage_card(
	st: SceneCatalogLoader.StageMeta,
	is_active: bool,
	stage_locked: bool,
	active_lighting: String
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(320.0, 270.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active and stage_locked)

	var tags_text: String = ", ".join(st.tags) if not st.tags.is_empty() else st.category.capitalize()
	card.title_label.text = st.name
	card.subtitle_label.text = "%s · %s" % [st.category.capitalize(), tags_text]
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var art := CardArtBadge.make_world(st.id, active_lighting)
	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0, 150)
	art_box.add_child(art)

	var pill_margin := MarginContainer.new()
	pill_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pill_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_margin.add_theme_constant_override("margin_left", 10)
	pill_margin.add_theme_constant_override("margin_right", 10)
	pill_margin.add_theme_constant_override("margin_top", 10)
	art_box.add_child(pill_margin)

	var pill_row := HBoxContainer.new()
	pill_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_margin.add_child(pill_row)

	if is_active:
		if stage_locked:
			pill_row.add_child(_make_pill("LOCKED", ToyboxTheme.ACCENT_MINT, Color.WHITE))
		else:
			pill_row.add_child(_make_pill("ROLLED", ToyboxTheme.ACCENT_SKY, Color.WHITE))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(spacer)

	pill_row.add_child(_make_pill(active_lighting.to_upper(), Color.WHITE, ToyboxTheme.INK_DARK))

	card.pressed.connect(func() -> void:
		_on_select_stage(st)
	)
	return card


# ---------------------------------------------------------------------------
# Actions & Updates
# ---------------------------------------------------------------------------

func _on_select_lighting(mode_id: String, label_text: String) -> void:
	if _director != null:
		if mode_id == "__random__":
			_director.apply_mix_pick(SurpriseMix.DIM_LIGHTING, null, false)
			toast_requested.emit("Time of Day: Random each race")
		else:
			_director.apply_mix_pick(SurpriseMix.DIM_LIGHTING, mode_id, true)
			toast_requested.emit("Locked Time of Day: %s" % label_text)
	refresh()


func _on_unlock_stage() -> void:
	if _director != null:
		_director.apply_mix_pick(SurpriseMix.DIM_STAGE, null, false)
	toast_requested.emit("World: Random each race")
	refresh()


func _on_select_stage(st: SceneCatalogLoader.StageMeta) -> void:
	if st == null:
		return
	var prev_event_id: String = _director.active_scene.event_id if (_director != null and _director.active_scene != null) else ""
	if _director != null:
		_director.apply_mix_pick(SurpriseMix.DIM_STAGE, st.id, true)
	var next_event_id: String = _director.active_scene.event_id if (_director != null and _director.active_scene != null) else prev_event_id
	if next_event_id != prev_event_id:
		var ev_meta := _get_catalog().get_event(next_event_id)
		var ev_name: String = ev_meta.name if ev_meta != null else next_event_id.capitalize()
		toast_requested.emit("Locked World: %s (Event: %s)" % [st.name, ev_name])
	else:
		toast_requested.emit("Locked World: %s" % st.name)
	refresh()


func _on_director_changed(_scene: SceneTypes.SceneData) -> void:
	if is_visible_in_tree():
		refresh()


func _on_lighting_changed(_mode: String) -> void:
	if is_visible_in_tree():
		refresh()


func _on_combo_changed(_stage_id: String, _event_id: String, _finale_id: String) -> void:
	if is_visible_in_tree():
		refresh()


func _update_lighting_buttons() -> void:
	var active_lighting: String = _get_active_lighting()
	var lighting_locked: bool = _is_dim_locked(SurpriseMix.DIM_LIGHTING)
	for opt in LIGHTING_OPTIONS:
		var mode_id: String = str(opt["id"])
		var btn := _lighting_buttons.get(mode_id, null) as ToyboxWidgets.ToyButton
		if btn == null:
			continue
		var is_active: bool = (not lighting_locked) if mode_id == "__random__" else (lighting_locked and mode_id == active_lighting)
		var base_col: Color = opt["color"]
		var fill: Color = base_col if is_active else Color.WHITE
		var txt_col: Color = opt["text_color"] if is_active else ToyboxTheme.INK_DARK
		var border: Color = ToyboxTheme.BORDER_INK if is_active else ToyboxTheme.INK_MUTED
		btn.add_theme_stylebox_override("normal", ToyboxTheme.make_button_style(fill, border, 16, 4 if is_active else 2))
		btn.add_theme_stylebox_override("hover", ToyboxTheme.make_button_style(fill.lightened(0.1), border, 16, 4))
		btn.add_theme_color_override("font_color", txt_col)
		btn.add_theme_color_override("font_hover_color", txt_col)
		btn.add_theme_color_override("font_focus_color", txt_col)


func _is_dim_locked(dim: String) -> bool:
	return _director != null and _director.is_dim_locked(dim)


func _update_grid_columns() -> void:
	if _stages_grid == null:
		return
	var avail_w: float = 0.0
	if _scroll != null and _scroll.size.x >= 600.0:
		avail_w = _scroll.size.x
	elif size.x >= 600.0:
		avail_w = size.x
	elif is_inside_tree():
		avail_w = get_viewport_rect().size.x - 96.0
	else:
		avail_w = 1600.0
	var cols: int = clampi(int(floor((avail_w + 20.0) / (MIN_CARD_WIDTH + 20.0))), 1, MAX_COLUMNS)
	if _stages_grid.columns != cols:
		_stages_grid.columns = cols
		if not _stage_cards.is_empty():
			ToyboxWidgets.FocusHelper.wire_grid(_stage_cards, cols, false)


func _make_pill(text: String, fill: Color, text_col: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(fill, ToyboxTheme.BORDER_INK, 10, 2, 1))
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	pill.add_child(margin)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", text_col)
	margin.add_child(lbl)
	return pill


func _get_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _get_active_stage_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.stage_id
	return SceneCatalogLoader.DEFAULT_STAGE_ID


func _get_active_lighting() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.lighting_mode
	return "day"
