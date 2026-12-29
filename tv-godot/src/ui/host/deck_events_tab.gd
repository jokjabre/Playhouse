class_name DeckEventsTab extends Control
## ToyboxDeck Events tab: Event Types grid + Finales grid with stage/event
## native vs adaptive compatibility badges and live set_scene_combo switching.

signal toast_requested(msg: String)

const MIN_CARD_WIDTH: float = 260.0
const MAX_COLUMNS: int = 4

const EVENT_COLORS: Dictionary = {
	"race": ToyboxTheme.ACCENT_SKY,
	"show": ToyboxTheme.ACCENT_SUN,
	"circuit": ToyboxTheme.ACCENT_MINT,
	"endless": ToyboxTheme.ACCENT_GRAPE,
	"pursuit": ToyboxTheme.ACCENT_RED,
	"derby": ToyboxTheme.ACCENT_TANGERINE,
}

var _director: ShowDirector = null

var _scroll: ScrollContainer = null
var _events_grid: GridContainer = null
var _finales_grid: GridContainer = null
var _event_cards: Array[Control] = []
var _finale_cards: Array[Control] = []


func _init() -> void:
	name = "DeckEventsTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	resized.connect(_update_grid_columns)


func bind_runtime(director: ShowDirector) -> void:
	if _director != null:
		if _director.scene_loaded.is_connected(_on_director_changed):
			_director.scene_loaded.disconnect(_on_director_changed)
		if _director.scene_combo_changed.is_connected(_on_combo_changed):
			_director.scene_combo_changed.disconnect(_on_combo_changed)
	_director = director
	if _director != null:
		_director.scene_loaded.connect(_on_director_changed)
		_director.scene_combo_changed.connect(_on_combo_changed)
	refresh()


func refresh() -> void:
	_rebuild_events_grid()
	_rebuild_finales_grid()
	_update_grid_columns()


func focus_initial() -> void:
	if not _event_cards.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_event_cards)
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_finale_cards)


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 18)
	_scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	vbox.add_child(_make_section_header("Event Types", "Pick the competition rules and track topology"))

	_events_grid = GridContainer.new()
	_events_grid.columns = MAX_COLUMNS
	_events_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_events_grid.add_theme_constant_override("h_separation", 18)
	_events_grid.add_theme_constant_override("v_separation", 18)
	vbox.add_child(_events_grid)

	vbox.add_child(_make_section_header("Finales", "Pick the finish-line stunt or showcase"))

	_finales_grid = GridContainer.new()
	_finales_grid.columns = MAX_COLUMNS
	_finales_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finales_grid.add_theme_constant_override("h_separation", 18)
	_finales_grid.add_theme_constant_override("v_separation", 18)
	vbox.add_child(_finales_grid)


func _make_section_header(title_text: String, sub_text: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	box.add_child(title)

	var sub := Label.new()
	sub.text = sub_text
	sub.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	box.add_child(sub)
	return box


# ---------------------------------------------------------------------------
# Grid Population
# ---------------------------------------------------------------------------

func _rebuild_events_grid() -> void:
	_clear_grid(_events_grid)
	_event_cards.clear()

	var catalog := _get_catalog()
	var active_event_id: String = _get_active_event_id()
	var event_locked: bool = _is_dim_locked(SurpriseMix.DIM_EVENT)

	var rand_card := _build_random_card(
		"Random Event",
		"Rolls a fresh event each race · Now: %s" % _resolve_event_name(active_event_id, catalog),
		active_event_id,
		not event_locked,
		Callable(self, &"_on_unlock_event")
	)
	_events_grid.add_child(rand_card)
	_event_cards.append(rand_card)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_card)

	for ev in catalog.events:
		if ev == null:
			continue
		var card := _build_event_card(ev, ev.id == active_event_id, event_locked, catalog)
		_events_grid.add_child(card)
		_event_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	ToyboxWidgets.FocusHelper.wire_grid(_event_cards, _events_grid.columns, false)


func _rebuild_finales_grid() -> void:
	_clear_grid(_finales_grid)
	_finale_cards.clear()

	var catalog := _get_catalog()
	var active_stage_id: String = _get_active_stage_id()
	var active_event_id: String = _get_active_event_id()
	var active_finale_id: String = _get_active_finale_id()
	var active_event_meta := catalog.get_event(active_event_id)
	var finale_locked: bool = _is_dim_locked(SurpriseMix.DIM_FINALE)

	var rand_card := _build_random_card(
		"Random Finale",
		"Rolls a matching finale each race · Now: %s" % _resolve_finale_name(active_finale_id, catalog),
		active_finale_id,
		not finale_locked,
		Callable(self, &"_on_unlock_finale")
	)
	_finales_grid.add_child(rand_card)
	_finale_cards.append(rand_card)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_card)

	for fin in catalog.finales:
		if fin == null:
			continue
		var card := _build_finale_card(fin, fin.id == active_finale_id, finale_locked, active_stage_id, active_event_meta, catalog)
		_finales_grid.add_child(card)
		_finale_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	ToyboxWidgets.FocusHelper.wire_grid(_finale_cards, _finales_grid.columns, false)


func _build_random_card(
	title_text: String,
	sub_text: String,
	art_id: String,
	is_random_active: bool,
	handler: Callable
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 250.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_random_active)
	card.title_label.text = title_text
	card.subtitle_label.text = sub_text
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var art := CardArtBadge.make_event(art_id, ToyboxTheme.ACCENT_TANGERINE)
	var art_box := card.get_art_container()
	art_box.add_child(art)

	var pill_row := _attach_badge_row(art_box)
	if is_random_active:
		pill_row.add_child(_make_badge_pill("RANDOM", ToyboxTheme.ACCENT_TANGERINE, Color.WHITE))
	card.pressed.connect(handler)
	return card


func _build_event_card(
	ev: SceneCatalogLoader.EventMeta,
	is_active: bool,
	event_locked: bool,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 250.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active and event_locked)

	var topo_meta := catalog.get_topology(ev.topology)
	var topo_name: String = topo_meta.name if topo_meta != null else ev.topology.capitalize()
	var drive_hint: String = "Manual Drive" if ev.supports_manual_drive else "Spectate"

	card.title_label.text = ev.name
	card.subtitle_label.text = "%s · %s" % [topo_name, drive_hint]

	var col: Color = EVENT_COLORS.get(ev.id, ToyboxTheme.ACCENT_SKY)
	var art := CardArtBadge.make_event(ev.id, col)
	var art_box := card.get_art_container()
	art_box.add_child(art)

	var pill_row := _attach_badge_row(art_box)
	if is_active:
		if event_locked:
			pill_row.add_child(_make_badge_pill("LOCKED", ToyboxTheme.ACCENT_MINT, Color.WHITE))
		else:
			pill_row.add_child(_make_badge_pill("ROLLED", ToyboxTheme.ACCENT_SKY, Color.WHITE))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(spacer)
	pill_row.add_child(_make_badge_pill(topo_name.to_upper(), Color.WHITE, ToyboxTheme.INK_DARK))

	card.pressed.connect(func() -> void:
		_on_select_event(ev)
	)
	return card


func _build_finale_card(
	fin: SceneCatalogLoader.FinaleMeta,
	is_active: bool,
	finale_locked: bool,
	active_stage_id: String,
	active_event_meta: SceneCatalogLoader.EventMeta,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 250.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active and finale_locked)

	var is_allowed: bool = EnvelopeResolver.is_finale_allowed(fin, active_event_meta)
	var binding: String = catalog.resolve_finale_binding(active_stage_id, fin.id)
	var compat: Dictionary = _describe_finale_compat(fin, is_allowed, binding, active_event_meta)

	card.title_label.text = fin.name
	card.subtitle_label.text = str(compat["subtitle"])

	var badge_col: Color = compat["color"]
	var art := CardArtBadge.make_event(fin.id, badge_col)
	var art_box := card.get_art_container()
	art_box.add_child(art)

	var pill_row := _attach_badge_row(art_box)
	if is_active:
		if finale_locked:
			pill_row.add_child(_make_badge_pill("LOCKED", ToyboxTheme.ACCENT_MINT, Color.WHITE))
		else:
			pill_row.add_child(_make_badge_pill("ROLLED", ToyboxTheme.ACCENT_SKY, Color.WHITE))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(spacer)
	pill_row.add_child(_make_badge_pill(str(compat["badge"]), badge_col, compat["text_color"]))

	card.pressed.connect(func() -> void:
		_on_select_finale(fin)
	)
	return card


func _describe_finale_compat(
	fin: SceneCatalogLoader.FinaleMeta,
	is_allowed: bool,
	binding: String,
	active_event_meta: SceneCatalogLoader.EventMeta
) -> Dictionary:
	if fin.id == SceneCatalogLoader.NONE_FINALE_ID:
		return {
			"badge": "NO FINALE",
			"subtitle": "Skip finish-line rig",
			"color": ToyboxTheme.INK_MUTED,
			"text_color": Color.WHITE,
		}
	if not is_allowed:
		var ev_name: String = active_event_meta.name if active_event_meta != null else "Event"
		return {
			"badge": "ADAPTED (%s)" % ev_name.to_upper(),
			"subtitle": "Not used with %s" % ev_name,
			"color": ToyboxTheme.ACCENT_TANGERINE,
			"text_color": Color.WHITE,
		}
	if binding == SceneCatalogLoader.BINDING_NATIVE:
		return {
			"badge": "NATIVE MATCH",
			"subtitle": "Natural stage fit · %s" % fin.tier.capitalize(),
			"color": ToyboxTheme.ACCENT_MINT,
			"text_color": Color.WHITE,
		}
	if binding == SceneCatalogLoader.BINDING_ADAPTIVE:
		return {
			"badge": "ADAPTIVE RIG",
			"subtitle": "Uses %s rig" % fin.adaptive_rig_id,
			"color": ToyboxTheme.ACCENT_SUN,
			"text_color": ToyboxTheme.INK_DARK,
		}
	return {
		"badge": "COMPATIBLE",
		"subtitle": "%s finale" % fin.tier.capitalize(),
		"color": ToyboxTheme.ACCENT_SKY,
		"text_color": Color.WHITE,
	}


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func _on_unlock_event() -> void:
	if _director != null:
		_director.apply_mix_pick(SurpriseMix.DIM_EVENT, null, false)
	toast_requested.emit("Event: Random each race")
	refresh()


func _on_unlock_finale() -> void:
	if _director != null:
		_director.apply_mix_pick(SurpriseMix.DIM_FINALE, null, false)
	toast_requested.emit("Finale: Random each race")
	refresh()


func _on_select_event(ev: SceneCatalogLoader.EventMeta) -> void:
	if ev == null:
		return
	if _director != null:
		_director.apply_mix_pick(SurpriseMix.DIM_EVENT, ev.id, true)
	toast_requested.emit("Locked Event: %s" % ev.name)
	refresh()


func _on_select_finale(fin: SceneCatalogLoader.FinaleMeta) -> void:
	if fin == null:
		return
	if _director != null:
		_director.apply_mix_pick(SurpriseMix.DIM_FINALE, fin.id, true)
	toast_requested.emit("Locked Finale: %s" % fin.name)
	refresh()


func _on_director_changed(_scene: SceneTypes.SceneData) -> void:
	if is_visible_in_tree():
		refresh()


func _on_combo_changed(_stage_id: String, _event_id: String, _finale_id: String) -> void:
	if is_visible_in_tree():
		refresh()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _attach_badge_row(art_box: Control) -> HBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	art_box.add_child(margin)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	margin.add_child(row)
	return row


func _make_badge_pill(text: String, fill: Color, text_col: Color) -> PanelContainer:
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
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", text_col)
	margin.add_child(lbl)
	return pill


func _update_grid_columns() -> void:
	var avail_w: float = 0.0
	if _scroll != null and _scroll.size.x >= 600.0:
		avail_w = _scroll.size.x
	elif size.x >= 600.0:
		avail_w = size.x
	elif is_inside_tree():
		avail_w = get_viewport_rect().size.x - 96.0
	else:
		avail_w = 1600.0
	var cols: int = clampi(int(floor((avail_w + 18.0) / (MIN_CARD_WIDTH + 18.0))), 1, MAX_COLUMNS)
	if _events_grid != null and _events_grid.columns != cols:
		_events_grid.columns = cols
		ToyboxWidgets.FocusHelper.wire_grid(_event_cards, cols, false)
	if _finales_grid != null and _finales_grid.columns != cols:
		_finales_grid.columns = cols
		ToyboxWidgets.FocusHelper.wire_grid(_finale_cards, cols, false)


static func _clear_grid(grid: GridContainer) -> void:
	if grid == null:
		return
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()


func _get_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _get_active_stage_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.stage_id
	return SceneCatalogLoader.DEFAULT_STAGE_ID


func _get_active_event_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.event_id
	return SceneCatalogLoader.DEFAULT_EVENT_ID


func _get_active_finale_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.finale_id
	return SceneCatalogLoader.DEFAULT_FINALE_ID


func _is_dim_locked(dim: String) -> bool:
	return _director != null and _director.is_dim_locked(dim)


static func _resolve_event_name(event_id: String, catalog: SceneCatalogLoader.SceneCatalogData) -> String:
	var ev := catalog.get_event(event_id) if catalog != null else null
	return ev.name if ev != null else event_id.capitalize()


static func _resolve_finale_name(finale_id: String, catalog: SceneCatalogLoader.SceneCatalogData) -> String:
	var fin := catalog.get_finale(finale_id) if catalog != null else null
	return fin.name if fin != null else finale_id.capitalize()
