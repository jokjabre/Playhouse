class_name DeckTracksTab extends Control
## ToyboxDeck Tracks tab: Length / Width (meters) / Elevation bucket chips,
## instant Shuffle Track action, Track Type card grid, and responsive Track Styles
## ToyCard grid with Event + Track Type compatibility badges.

signal toast_requested(msg: String)

const MIN_CARD_WIDTH: float = 260.0
const MAX_COLUMNS: int = 3

var _director: ShowDirector = null

var _length_chips: Dictionary = {}
var _width_chips: Dictionary = {}
var _elevation_chips: Dictionary = {}
var _top_controls: Array[Control] = []
var _shuffle_btn: ToyboxWidgets.ToyButton = null

var _length_row: HFlowContainer = null
var _width_row: HFlowContainer = null
var _elevation_row: HFlowContainer = null

var _scroll: ScrollContainer = null
var _types_grid: GridContainer = null
var _styles_grid: GridContainer = null
var _type_cards: Array[Control] = []
var _style_cards: Array[Control] = []


func _init() -> void:
	name = "DeckTracksTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	resized.connect(_update_grid_columns)


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_focus_neighbors()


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
	_sync_bucket_chips()
	_rebuild_types_grid()
	_rebuild_styles_grid()
	_update_grid_columns()


func focus_initial() -> void:
	_wire_focus_neighbors()
	if not _type_cards.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_type_cards)
		return
	if not _style_cards.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_style_cards)
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_top_controls)


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 16)
	add_child(root)

	root.add_child(_build_top_bar())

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

	var content_vbox := VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(content_vbox)

	var type_header := Label.new()
	type_header.text = "Track Type"
	type_header.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	type_header.add_theme_font_size_override("font_size", 24)
	type_header.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	content_vbox.add_child(type_header)

	_types_grid = GridContainer.new()
	_types_grid.columns = MAX_COLUMNS
	_types_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_types_grid.add_theme_constant_override("h_separation", 20)
	_types_grid.add_theme_constant_override("v_separation", 16)
	content_vbox.add_child(_types_grid)

	var header := Label.new()
	header.text = "Track Styles"
	header.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	header.add_theme_font_size_override("font_size", 24)
	header.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	content_vbox.add_child(header)

	_styles_grid = GridContainer.new()
	_styles_grid.columns = MAX_COLUMNS
	_styles_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_styles_grid.add_theme_constant_override("h_separation", 20)
	_styles_grid.add_theme_constant_override("v_separation", 20)
	content_vbox.add_child(_styles_grid)


func _build_top_bar() -> PanelContainer:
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

	var outer_hbox := HBoxContainer.new()
	outer_hbox.add_theme_constant_override("separation", 18)
	margin.add_child(outer_hbox)

	var buckets_vbox := VBoxContainer.new()
	buckets_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buckets_vbox.add_theme_constant_override("separation", 10)
	outer_hbox.add_child(buckets_vbox)

	_length_row = _make_bucket_row("Length", buckets_vbox)
	_width_row = _make_bucket_row("Width", buckets_vbox)
	_elevation_row = _make_bucket_row("Elevation", buckets_vbox)

	var right_center := CenterContainer.new()
	outer_hbox.add_child(right_center)

	_shuffle_btn = ToyboxWidgets.ToyButton.make(
		"Shuffle Track",
		ToyboxTheme.ACCENT_TANGERINE,
		"shuffle",
		Color.WHITE,
		58.0
	)
	_shuffle_btn.custom_minimum_size = Vector2(210.0, 58.0)
	_shuffle_btn.add_theme_font_size_override("font_size", 20)
	_shuffle_btn.pressed.connect(_on_shuffle_track)
	right_center.add_child(_shuffle_btn)

	_populate_bucket_chips()
	return panel


func _make_bucket_row(label_text: String, parent_vbox: VBoxContainer) -> HFlowContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent_vbox.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(100.0, 0.0)
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	row.add_child(lbl)

	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 6)
	row.add_child(flow)
	return flow


func _populate_bucket_chips() -> void:
	_clear_container(_length_row)
	_clear_container(_width_row)
	_clear_container(_elevation_row)
	_length_chips.clear()
	_width_chips.clear()
	_elevation_chips.clear()
	_top_controls.clear()

	var catalog := _get_catalog()

	for lb in catalog.length_buckets:
		if lb == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(lb.name, ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(102.0, 42.0)
		var lb_ref := lb
		chip.pressed.connect(func() -> void:
			_on_select_length(lb_ref)
		)
		_length_row.add_child(chip)
		_length_chips[lb.id] = chip
		_top_controls.append(chip)

	for wb in catalog.width_buckets:
		if wb == null:
			continue
		var width_label := "%s %sm" % [wb.name, _format_meters_short(wb.default_meters)]
		var chip := ToyboxWidgets.ToyChip.make(width_label, ToyboxTheme.ACCENT_MINT)
		chip.custom_minimum_size = Vector2(126.0, 42.0)
		var wb_ref := wb
		chip.pressed.connect(func() -> void:
			_on_select_width(wb_ref)
		)
		_width_row.add_child(chip)
		_width_chips[wb.id] = chip
		_top_controls.append(chip)

	for em in catalog.elevations:
		if em == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(em.name, ToyboxTheme.ACCENT_GRAPE)
		chip.custom_minimum_size = Vector2(108.0, 42.0)
		var em_ref := em
		chip.pressed.connect(func() -> void:
			_on_select_elevation(em_ref)
		)
		_elevation_row.add_child(chip)
		_elevation_chips[em.id] = chip
		_top_controls.append(chip)

	if _shuffle_btn != null:
		_top_controls.append(_shuffle_btn)


# ---------------------------------------------------------------------------
# Grid Population
# ---------------------------------------------------------------------------

func _rebuild_types_grid() -> void:
	_clear_container(_types_grid)
	_type_cards.clear()

	var catalog := _get_catalog()
	var active_type_id: String = _get_active_track_type_id()
	var active_event_meta := catalog.get_event(_get_active_event_id())
	var track_hex: String = _get_active_track_hex()

	for tt in catalog.track_types:
		if tt == null:
			continue
		var card := _build_track_type_card(tt, tt.id == active_type_id, active_event_meta, track_hex, catalog)
		_types_grid.add_child(card)
		_type_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_grid(_type_cards, _types_grid.columns, false)


func _build_track_type_card(
	tt: SceneCatalogLoader.TrackTypeMeta,
	is_active: bool,
	active_event_meta: SceneCatalogLoader.EventMeta,
	track_hex: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(310.0, 224.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active)

	var is_allowed: bool = EnvelopeResolver.is_track_type_allowed(tt, active_event_meta, catalog)
	var event_name: String = active_event_meta.name if active_event_meta != null else "Event"

	card.title_label.text = tt.name
	if is_allowed:
		card.subtitle_label.text = tt.subtitle if not tt.subtitle.is_empty() else "Track material & profile"
	else:
		card.subtitle_label.text = "Adapted for %s · %s" % [event_name, tt.subtitle]
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var art_hex: String = str(tt.default_track_config.get("trackColor", track_hex))
	var art := CardArtBadge.make_track_type(tt.id, art_hex)
	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0, 118)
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
		pill_row.add_child(_make_pill("ACTIVE", ToyboxTheme.ACCENT_MINT, Color.WHITE))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(spacer)

	if is_allowed:
		var badge_text: String = tt.badge.to_upper() if not tt.badge.is_empty() else tt.cross_section.to_upper()
		pill_row.add_child(_make_pill(badge_text, Color.WHITE, ToyboxTheme.INK_DARK))
	else:
		pill_row.add_child(_make_pill("ADAPTED (%s)" % event_name.to_upper(), ToyboxTheme.ACCENT_TANGERINE, Color.WHITE))

	card.pressed.connect(func() -> void:
		_on_select_track_type(tt)
	)
	return card


func _rebuild_styles_grid() -> void:
	_clear_container(_styles_grid)
	_style_cards.clear()

	var catalog := _get_catalog()
	var active_style_id: String = _get_active_track_style_id()
	var active_event_meta := catalog.get_event(_get_active_event_id())
	var active_type_meta := catalog.get_track_type(_get_active_track_type_id())
	var track_hex: String = _get_active_track_hex()

	for style in catalog.track_styles:
		if style == null:
			continue
		var card := _build_style_card(style, style.id == active_style_id, active_event_meta, active_type_meta, track_hex, catalog)
		_styles_grid.add_child(card)
		_style_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_grid(_style_cards, _styles_grid.columns, false)


func _build_style_card(
	style: SceneCatalogLoader.TrackStyleMeta,
	is_active: bool,
	active_event_meta: SceneCatalogLoader.EventMeta,
	active_type_meta: SceneCatalogLoader.TrackTypeMeta,
	track_hex: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(310.0, 268.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active)

	var event_allowed: bool = EnvelopeResolver.is_track_style_allowed(style.id, active_event_meta, catalog)
	var type_allowed: bool = EnvelopeResolver.is_track_style_allowed_for_track(style.id, active_type_meta, catalog)
	var is_allowed: bool = event_allowed and type_allowed
	var blocker_name: String = ""
	if not event_allowed:
		blocker_name = active_event_meta.name if active_event_meta != null else "Event"
	elif not type_allowed:
		blocker_name = active_type_meta.name if active_type_meta != null else "Track Type"

	card.title_label.text = style.name
	if is_allowed:
		card.subtitle_label.text = style.subtitle if not style.subtitle.is_empty() else "Track style"
	else:
		card.subtitle_label.text = "Coerced for %s · %s" % [blocker_name, style.subtitle]
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var art := CardArtBadge.make_track(style.id, track_hex)
	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0, 145)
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
		pill_row.add_child(_make_pill("ACTIVE", ToyboxTheme.ACCENT_MINT, Color.WHITE))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(spacer)

	if is_allowed:
		var badge_text: String = style.badge.to_upper() if not style.badge.is_empty() else "COMPATIBLE"
		pill_row.add_child(_make_pill(badge_text, Color.WHITE, ToyboxTheme.INK_DARK))
	else:
		pill_row.add_child(_make_pill("ADAPTED (%s)" % blocker_name.to_upper(), ToyboxTheme.ACCENT_TANGERINE, Color.WHITE))

	card.pressed.connect(func() -> void:
		_on_select_track_style(style)
	)
	return card


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func _on_select_length(lb: SceneCatalogLoader.LengthBucketMeta) -> void:
	if _director == null or _director.active_scene == null or lb == null:
		return
	var catalog := _get_catalog()
	var next := SceneLoader.clone_scene(_director.active_scene)
	_erase_override_key(next, "track", "lengthMeters")
	var updated := SceneLoader.update_scene_track(next, {"length": lb.id}, catalog)
	_director.load_scene(updated)
	toast_requested.emit("Track Length: %s (%dm)" % [lb.name, lb.default_meters])
	refresh()


func _on_select_width(wb: SceneCatalogLoader.WidthBucketMeta) -> void:
	if _director == null or _director.active_scene == null or wb == null:
		return
	var catalog := _get_catalog()
	var next := SceneLoader.clone_scene(_director.active_scene)
	_erase_override_key(next, "track", "widthMeters")
	var updated := SceneLoader.update_scene_track(next, {"width": wb.id}, catalog)
	_director.load_scene(updated)
	toast_requested.emit("Track Width: %s (%sm)" % [wb.name, _format_meters_short(wb.default_meters)])
	refresh()


func _on_select_elevation(em: SceneCatalogLoader.ElevationMeta) -> void:
	if _director == null or _director.active_scene == null or em == null:
		return
	var catalog := _get_catalog()
	var next := SceneLoader.clone_scene(_director.active_scene)
	_erase_override_key(next, "track", "elevationProfile")
	var updated := SceneLoader.update_scene_track(next, {"elevation": em.id}, catalog)
	_director.load_scene(updated)
	toast_requested.emit("Elevation: %s" % em.name)
	refresh()


func _on_select_track_type(tt: SceneCatalogLoader.TrackTypeMeta) -> void:
	if _director == null or _director.active_scene == null or tt == null:
		return
	var catalog := _get_catalog()
	var updated := SceneLoader.update_scene_track(
		_director.active_scene,
		{
			"id": tt.id,
			"trackConfig": tt.default_track_config.duplicate(true),
		},
		catalog
	)
	_director.load_scene(updated)
	toast_requested.emit("Track Type: %s" % tt.name)
	refresh()


func _on_select_track_style(style: SceneCatalogLoader.TrackStyleMeta) -> void:
	if _director == null or _director.active_scene == null or style == null:
		return
	var catalog := _get_catalog()
	var updated := SceneLoader.update_scene_track(
		_director.active_scene,
		{"style": style.id},
		catalog
	)
	_director.load_scene(updated)
	toast_requested.emit("Track Style: %s" % style.name)
	refresh()


func _on_shuffle_track() -> void:
	if _director == null:
		return
	_director.shuffle_track()
	toast_requested.emit("Shuffled track!")


func _on_director_changed(_scene: SceneTypes.SceneData) -> void:
	if is_visible_in_tree():
		refresh()


func _on_combo_changed(_stage_id: String, _event_id: String, _finale_id: String) -> void:
	if is_visible_in_tree():
		refresh()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _sync_bucket_chips() -> void:
	var active_len: String = _get_active_length_id()
	var active_wid: String = _get_active_width_id()
	var active_elev: String = _get_active_elevation_id()

	for id_key in _length_chips.keys():
		var chip := _length_chips[id_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(id_key) == active_len)

	for id_key in _width_chips.keys():
		var chip := _width_chips[id_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(id_key) == active_wid)

	for id_key in _elevation_chips.keys():
		var chip := _elevation_chips[id_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(id_key) == active_elev)


func _update_grid_columns() -> void:
	if _styles_grid == null:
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
	if _types_grid != null and _types_grid.columns != cols:
		_types_grid.columns = cols
		if is_inside_tree() and not _type_cards.is_empty():
			ToyboxWidgets.FocusHelper.wire_grid(_type_cards, cols, false)
	if _styles_grid.columns != cols:
		_styles_grid.columns = cols
		if is_inside_tree() and not _style_cards.is_empty():
			ToyboxWidgets.FocusHelper.wire_grid(_style_cards, cols, false)


func _wire_focus_neighbors() -> void:
	if not is_inside_tree():
		return
	if _types_grid != null and not _type_cards.is_empty():
		ToyboxWidgets.FocusHelper.wire_grid(_type_cards, _types_grid.columns, false)
	if _styles_grid != null and not _style_cards.is_empty():
		ToyboxWidgets.FocusHelper.wire_grid(_style_cards, _styles_grid.columns, false)


static func _erase_override_key(scene: SceneTypes.SceneData, group_key: String, sub_key: String) -> void:
	if scene == null or not scene.overrides.has(group_key):
		return
	var group_v: Variant = scene.overrides[group_key]
	if not (group_v is Dictionary):
		return
	var d := (group_v as Dictionary).duplicate(true)
	d.erase(sub_key)
	if d.is_empty():
		scene.overrides.erase(group_key)
	else:
		scene.overrides[group_key] = d


static func _clear_container(container: Container) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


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
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", text_col)
	margin.add_child(lbl)
	return pill


func _get_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _get_active_length_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.length_bucket_id
	return "medium"


func _get_active_width_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.width_bucket_id
	return "wide"


func _get_active_elevation_id() -> String:
	if _director != null and _director.active_scene != null:
		var raw_prof: String = _director.active_scene.custom_track.elevation_profile
		if raw_prof != "any" and not raw_prof.is_empty():
			return raw_prof
		return _director.active_scene.elevation
	return "downhill"


func _get_active_track_type_id() -> String:
	if _director != null and _director.active_scene != null and not _director.active_scene.track_type_id.is_empty():
		return _director.active_scene.track_type_id
	return SceneCatalogLoader.DEFAULT_TRACK_TYPE_ID


func _get_active_track_style_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.track_style_id
	return "mixed"


func _get_active_event_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.event_id
	return SceneCatalogLoader.DEFAULT_EVENT_ID


func _get_active_track_hex() -> String:
	if _director != null and _director.active_scene != null:
		var tc: Dictionary = _director.active_scene.track_config
		if tc.has("trackColor") and tc["trackColor"] is String:
			var s := str(tc["trackColor"]).strip_edges()
			if not s.is_empty():
				return s
	return "#E87A3E"


static func _format_meters_short(val: float) -> String:
	if is_equal_approx(val, roundf(val)):
		return "%d" % int(roundf(val))
	return "%.1f" % val
