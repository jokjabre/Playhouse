class_name DeckTracksTab extends Control
## ToyboxDeck Tracks tab: Length / Width (meters) / Elevation bucket chips,
## instant Shuffle Track action, Track Type card grid, and responsive Track Styles
## ToyCard grid with Event + Track Type compatibility badges.

signal toast_requested(msg: String)

const MIN_CARD_WIDTH: float = 260.0
const MAX_COLUMNS: int = 3
var _hazard_specs: Array[Dictionary] = []

var _director: ShowDirector = null

var _length_chips: Dictionary = {}
var _width_chips: Dictionary = {}
var _elevation_chips: Dictionary = {}
var _hazard_chips: Dictionary = {}
var _random_param_chips: Dictionary = {}
var _hazard_note_label: Label = null
var _hazard_controls: Array[Control] = []
var _top_controls: Array[Control] = []
var _shuffle_btn: ToyboxWidgets.ToyButton = null

var _param_cards_grid: GridContainer = null
var _length_grid: GridContainer = null
var _width_grid: GridContainer = null
var _elevation_grid: GridContainer = null
var _hazard_grid: GridContainer = null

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
	_populate_hazard_chips()
	_rebuild_styles_grid()
	_update_grid_columns()


func focus_initial() -> void:
	_wire_focus_neighbors()
	if not _type_cards.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_type_cards)
		if _scroll != null:
			_scroll.call_deferred("set", "scroll_vertical", 0)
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
	panel.name = "TrackParamsBar"
	panel.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 16, 3, 4)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var outer_hbox := HBoxContainer.new()
	outer_hbox.add_theme_constant_override("separation", 12)
	margin.add_child(outer_hbox)

	_param_cards_grid = GridContainer.new()
	_param_cards_grid.columns = 4
	_param_cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_param_cards_grid.add_theme_constant_override("h_separation", 10)
	_param_cards_grid.add_theme_constant_override("v_separation", 10)
	outer_hbox.add_child(_param_cards_grid)

	_length_grid = _make_param_card("Length", ToyboxTheme.ACCENT_SKY, _param_cards_grid, false, 2, 1.0)
	_width_grid = _make_param_card("Width", ToyboxTheme.ACCENT_MINT, _param_cards_grid, false, 3, 1.45)
	_elevation_grid = _make_param_card("Elevation", ToyboxTheme.ACCENT_GRAPE, _param_cards_grid, false, 2, 1.0)
	_hazard_grid = _make_param_card("Hazards", ToyboxTheme.ACCENT_TANGERINE, _param_cards_grid, true, 2, 1.0)

	var right_center := CenterContainer.new()
	outer_hbox.add_child(right_center)

	_shuffle_btn = ToyboxWidgets.ToyButton.make(
		"New Track Seed",
		ToyboxTheme.ACCENT_TANGERINE,
		"shuffle",
		Color.WHITE,
		62.0
	)
	_shuffle_btn.custom_minimum_size = Vector2(188.0, 62.0)
	_shuffle_btn.add_theme_font_size_override("font_size", 17)
	ToyboxWidgets.ToyTooltip.attach(_shuffle_btn, "Keep current cars & setup, generate a new track layout")
	_shuffle_btn.pressed.connect(_on_shuffle_track)
	right_center.add_child(_shuffle_btn)

	_populate_bucket_chips()
	return panel


func _make_param_card(
	title_text: String,
	accent: Color,
	parent_grid: GridContainer,
	with_note_label: bool,
	grid_cols: int = 2,
	stretch_ratio: float = 1.0
) -> GridContainer:
	var card := PanelContainer.new()
	card.name = "ParamCard_%s" % title_text
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio = stretch_ratio
	card.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(Color.WHITE, Color(ToyboxTheme.BORDER_INK, 0.35), 12, 2, 2)
	)
	parent_grid.add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 12)
	pad.add_theme_constant_override("margin_right", 12)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 10)
	card.add_child(pad)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	pad.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 7)
	vbox.add_child(hdr)

	var dot := PanelContainer.new()
	dot.custom_minimum_size = Vector2(12.0, 12.0)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(accent, ToyboxTheme.BORDER_INK, 6, 1, 0))
	hdr.add_child(dot)

	var lbl := Label.new()
	lbl.text = title_text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	hdr.add_child(lbl)

	if with_note_label:
		_hazard_note_label = Label.new()
		_hazard_note_label.visible = false
		_hazard_note_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_hazard_note_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_hazard_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_hazard_note_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_hazard_note_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
		_hazard_note_label.add_theme_font_size_override("font_size", 13)
		_hazard_note_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
		hdr.add_child(_hazard_note_label)

	var grid := GridContainer.new()
	grid.columns = grid_cols
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(grid)
	return grid


func _make_compact_chip(label_text: String, fill: Color) -> ToyboxWidgets.ToyChip:
	var chip := ToyboxWidgets.ToyChip.make(label_text, fill)
	chip.custom_minimum_size = Vector2(0.0, 38.0)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.add_theme_font_size_override("font_size", 16)
	chip.clip_text = false
	return chip


func _populate_bucket_chips() -> void:
	_clear_container(_length_grid)
	_clear_container(_width_grid)
	_clear_container(_elevation_grid)
	_clear_container(_hazard_grid)
	_length_chips.clear()
	_width_chips.clear()
	_elevation_chips.clear()
	_hazard_chips.clear()
	_random_param_chips.clear()
	_hazard_controls.clear()
	_top_controls.clear()

	var catalog := _get_catalog()

	var len_rand := _make_compact_chip("Random", ToyboxTheme.ACCENT_TANGERINE)
	len_rand.pressed.connect(func() -> void:
		_on_unlock_dim(SurpriseMix.DIM_LENGTH, "Track Length")
	)
	_length_grid.add_child(len_rand)
	_random_param_chips[SurpriseMix.DIM_LENGTH] = len_rand
	_top_controls.append(len_rand)

	for lb in catalog.length_buckets:
		if lb == null:
			continue
		var chip := _make_compact_chip(lb.name, ToyboxTheme.ACCENT_SKY)
		var lb_ref := lb
		chip.pressed.connect(func() -> void:
			_on_select_length(lb_ref)
		)
		_length_grid.add_child(chip)
		_length_chips[lb.id] = chip
		_top_controls.append(chip)

	var wid_rand := _make_compact_chip("Random", ToyboxTheme.ACCENT_TANGERINE)
	wid_rand.pressed.connect(func() -> void:
		_on_unlock_dim(SurpriseMix.DIM_WIDTH, "Track Width")
	)
	_width_grid.add_child(wid_rand)
	_random_param_chips[SurpriseMix.DIM_WIDTH] = wid_rand
	_top_controls.append(wid_rand)

	for wb in catalog.width_buckets:
		if wb == null:
			continue
		var width_label := "%s %sm" % [wb.name, _format_meters_short(wb.default_meters)]
		var chip := _make_compact_chip(width_label, ToyboxTheme.ACCENT_MINT)
		var wb_ref := wb
		chip.pressed.connect(func() -> void:
			_on_select_width(wb_ref)
		)
		_width_grid.add_child(chip)
		_width_chips[wb.id] = chip
		_top_controls.append(chip)

	var elev_rand := _make_compact_chip("Random", ToyboxTheme.ACCENT_TANGERINE)
	elev_rand.pressed.connect(func() -> void:
		_on_unlock_dim(SurpriseMix.DIM_ELEVATION, "Elevation")
	)
	_elevation_grid.add_child(elev_rand)
	_random_param_chips[SurpriseMix.DIM_ELEVATION] = elev_rand
	_top_controls.append(elev_rand)

	for em in catalog.elevations:
		if em == null:
			continue
		var chip := _make_compact_chip(em.name, ToyboxTheme.ACCENT_GRAPE)
		var em_ref := em
		chip.pressed.connect(func() -> void:
			_on_select_elevation(em_ref)
		)
		_elevation_grid.add_child(chip)
		_elevation_chips[em.id] = chip
		_top_controls.append(chip)

	_populate_hazard_chips()
	if _shuffle_btn != null:
		_top_controls.append(_shuffle_btn)


func _populate_hazard_chips() -> void:
	_clear_container(_hazard_grid)
	_hazard_chips.clear()
	_hazard_controls.clear()
	_hazard_specs.clear()

	var haz_rand := _make_compact_chip("Random", ToyboxTheme.ACCENT_TANGERINE)
	haz_rand.pressed.connect(func() -> void:
		_on_unlock_dim(SurpriseMix.DIM_HAZARDS, "Hazards")
	)
	_hazard_grid.add_child(haz_rand)
	_random_param_chips[SurpriseMix.DIM_HAZARDS] = haz_rand
	_hazard_controls.append(haz_rand)
	_top_controls.append(haz_rand)

	_hazard_specs.append({"key": "narrowings", "label": "Narrowings", "color": "tangerine"})
	var catalog := _get_catalog()
	var active_type_meta: SceneCatalogLoader.TrackTypeMeta = catalog.get_track_type(_get_active_track_type_id()) if catalog != null else null
	if active_type_meta != null and active_type_meta.has_trait("supports-hazards"):
		for hid in active_type_meta.supported_hazards:
			var def := HazardRegistry.get_def(hid)
			if def == null:
				continue
			_hazard_specs.append({
				"key": hid,
				"label": def.get_display_label(),
				"color": def.get_chip_color(),
			})

	for spec in _hazard_specs:
		var key: String = str(spec["key"])
		var chip := _make_compact_chip(str(spec["label"]), _resolve_hazard_color(str(spec["color"])))
		chip.name = "HazardChip_%s" % key
		var spec_ref: Dictionary = spec
		chip.pressed.connect(func() -> void:
			_on_toggle_hazard(spec_ref)
		)
		_hazard_grid.add_child(chip)
		_hazard_chips[key] = chip
		_hazard_controls.append(chip)
		_top_controls.append(chip)

	_sync_hazard_chips()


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
	var type_locked: bool = _is_dim_locked(SurpriseMix.DIM_TRACK_TYPE)

	var cur_tt := catalog.get_track_type(active_type_id)
	var cur_tt_name: String = cur_tt.name if cur_tt != null else active_type_id.capitalize()
	var rand_tt_card := _build_random_track_card(
		"Random Track Type",
		"Rolls a compatible track type each race · Now: %s" % cur_tt_name,
		CardArtBadge.make_track_type(active_type_id, track_hex),
		not type_locked,
		Vector2(310.0, 224.0),
		118.0,
		func() -> void: _on_unlock_dim(SurpriseMix.DIM_TRACK_TYPE, "Track Type")
	)
	_types_grid.add_child(rand_tt_card)
	_type_cards.append(rand_tt_card)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_tt_card)

	for tt in catalog.track_types:
		if tt == null:
			continue
		var card := _build_track_type_card(tt, tt.id == active_type_id, type_locked, active_event_meta, track_hex, catalog)
		_types_grid.add_child(card)
		_type_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_grid(_type_cards, _types_grid.columns, false)


func _build_random_track_card(
	title_text: String,
	sub_text: String,
	art: Control,
	is_random_active: bool,
	card_min_size: Vector2,
	art_height: float,
	handler: Callable
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = card_min_size
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_random_active)
	card.title_label.text = title_text
	card.subtitle_label.text = sub_text
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0, art_height)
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

	card.pressed.connect(handler)
	return card


func _build_track_type_card(
	tt: SceneCatalogLoader.TrackTypeMeta,
	is_active: bool,
	type_locked: bool,
	active_event_meta: SceneCatalogLoader.EventMeta,
	track_hex: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(310.0, 224.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active and type_locked)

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
		if type_locked:
			pill_row.add_child(_make_pill("LOCKED", ToyboxTheme.ACCENT_MINT, Color.WHITE))
		else:
			pill_row.add_child(_make_pill("ROLLED", ToyboxTheme.ACCENT_SKY, Color.WHITE))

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
	var style_locked: bool = _is_dim_locked(SurpriseMix.DIM_TRACK_STYLE)

	var cur_st := catalog.get_track_style(active_style_id)
	var cur_st_name: String = cur_st.name if cur_st != null else active_style_id.capitalize()
	var rand_st_card := _build_random_track_card(
		"Random Track Style",
		"Rolls a fresh track layout each race · Now: %s" % cur_st_name,
		CardArtBadge.make_track(active_style_id, track_hex),
		not style_locked,
		Vector2(310.0, 268.0),
		145.0,
		func() -> void: _on_unlock_dim(SurpriseMix.DIM_TRACK_STYLE, "Track Style")
	)
	_styles_grid.add_child(rand_st_card)
	_style_cards.append(rand_st_card)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_st_card)

	for style in catalog.track_styles:
		if style == null:
			continue
		var card := _build_style_card(style, style.id == active_style_id, style_locked, active_event_meta, active_type_meta, track_hex, catalog)
		_styles_grid.add_child(card)
		_style_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_grid(_style_cards, _styles_grid.columns, false)


func _build_style_card(
	style: SceneCatalogLoader.TrackStyleMeta,
	is_active: bool,
	style_locked: bool,
	active_event_meta: SceneCatalogLoader.EventMeta,
	active_type_meta: SceneCatalogLoader.TrackTypeMeta,
	track_hex: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(310.0, 268.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active and style_locked)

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
		if style_locked:
			pill_row.add_child(_make_pill("LOCKED", ToyboxTheme.ACCENT_MINT, Color.WHITE))
		else:
			pill_row.add_child(_make_pill("ROLLED", ToyboxTheme.ACCENT_SKY, Color.WHITE))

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

func _on_unlock_dim(dim: String, label_text: String) -> void:
	if _director != null:
		_director.apply_mix_pick(dim, null, false)
	toast_requested.emit("%s: Random each race" % label_text)
	refresh()


func _on_select_length(lb: SceneCatalogLoader.LengthBucketMeta) -> void:
	if _director == null or lb == null:
		return
	_director.apply_mix_pick(SurpriseMix.DIM_LENGTH, lb.id, true)
	toast_requested.emit("Locked Track Length: %s (%dm)" % [lb.name, lb.default_meters])
	refresh()


func _on_select_width(wb: SceneCatalogLoader.WidthBucketMeta) -> void:
	if _director == null or wb == null:
		return
	_director.apply_mix_pick(SurpriseMix.DIM_WIDTH, wb.id, true)
	toast_requested.emit("Locked Track Width: %s (%sm)" % [wb.name, _format_meters_short(wb.default_meters)])
	refresh()


func _on_select_elevation(em: SceneCatalogLoader.ElevationMeta) -> void:
	if _director == null or em == null:
		return
	_director.apply_mix_pick(SurpriseMix.DIM_ELEVATION, em.id, true)
	toast_requested.emit("Locked Elevation: %s" % em.name)
	refresh()


func _on_select_track_type(tt: SceneCatalogLoader.TrackTypeMeta) -> void:
	if _director == null or tt == null:
		return
	_director.apply_mix_pick(SurpriseMix.DIM_TRACK_TYPE, tt.id, true)
	toast_requested.emit("Locked Track Type: %s" % tt.name)
	refresh()


func _on_select_track_style(style: SceneCatalogLoader.TrackStyleMeta) -> void:
	if _director == null or style == null:
		return
	_director.apply_mix_pick(SurpriseMix.DIM_TRACK_STYLE, style.id, true)
	toast_requested.emit("Locked Track Style: %s" % style.name)
	refresh()


func _on_toggle_hazard(spec: Dictionary) -> void:
	if _director == null or _director.active_scene == null:
		return
	var key: String = str(spec["key"])
	var catalog := _get_catalog()
	var active_type_meta := catalog.get_track_type(_get_active_track_type_id())
	if not is_hazard_allowed_for_track_type(key, active_type_meta):
		return
	if key == "narrowings":
		var cur_val: int = _get_hazard_value(key)
		var default_val: int = _get_hazard_default(key, catalog)
		var next_val: int = 0 if cur_val > 0 else default_val
		_director.apply_mix_pick(SurpriseMix.DIM_HAZARDS, {"narrowings": next_val}, true)
		toast_requested.emit("Locked %s: %s" % [str(spec["label"]), "On" if next_val > 0 else "Off"])
		refresh()
		return
	var ct := _director.active_scene.custom_track
	var cur_dis: PackedStringArray = ct.disabled_hazards.duplicate() if ct != null else PackedStringArray()
	var is_on: bool = ct != null and ct.hazards > 0 and not cur_dis.has(key)
	var next_arr: Array[String] = []
	var patch: Dictionary = {}
	if is_on:
		for s in cur_dis:
			next_arr.append(s)
		if not next_arr.has(key):
			next_arr.append(key)
		patch["disabledHazards"] = next_arr
	else:
		for s in cur_dis:
			if s != key:
				next_arr.append(s)
		patch["disabledHazards"] = next_arr
		if ct == null or ct.hazards <= 0:
			patch["hazards"] = _get_hazard_default("hazards", catalog)
	_director.apply_mix_pick(SurpriseMix.DIM_HAZARDS, patch, true)
	toast_requested.emit("Locked %s: %s" % [str(spec["label"]), "Off" if is_on else "On"])
	refresh()


func _on_shuffle_track() -> void:
	if _director == null:
		return
	_director.replay_round()
	toast_requested.emit("New track seed (same setup)!")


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
	var len_locked: bool = _is_dim_locked(SurpriseMix.DIM_LENGTH)
	var wid_locked: bool = _is_dim_locked(SurpriseMix.DIM_WIDTH)
	var elev_locked: bool = _is_dim_locked(SurpriseMix.DIM_ELEVATION)

	var len_rand := _random_param_chips.get(SurpriseMix.DIM_LENGTH, null) as ToyboxWidgets.ToyChip
	if len_rand != null:
		len_rand.set_active(not len_locked)
	var wid_rand := _random_param_chips.get(SurpriseMix.DIM_WIDTH, null) as ToyboxWidgets.ToyChip
	if wid_rand != null:
		wid_rand.set_active(not wid_locked)
	var elev_rand := _random_param_chips.get(SurpriseMix.DIM_ELEVATION, null) as ToyboxWidgets.ToyChip
	if elev_rand != null:
		elev_rand.set_active(not elev_locked)

	for id_key in _length_chips.keys():
		var chip := _length_chips[id_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(len_locked and str(id_key) == active_len)

	for id_key in _width_chips.keys():
		var chip := _width_chips[id_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(wid_locked and str(id_key) == active_wid)

	for id_key in _elevation_chips.keys():
		var chip := _elevation_chips[id_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(elev_locked and str(id_key) == active_elev)


func _sync_hazard_chips() -> void:
	var haz_locked: bool = _is_dim_locked(SurpriseMix.DIM_HAZARDS)
	var haz_rand := _random_param_chips.get(SurpriseMix.DIM_HAZARDS, null) as ToyboxWidgets.ToyChip
	if haz_rand != null:
		haz_rand.set_active(not haz_locked)

	var catalog := _get_catalog()
	var active_type_meta := catalog.get_track_type(_get_active_track_type_id())
	var blocked_count: int = 0
	var ct := _director.active_scene.custom_track if (_director != null and _director.active_scene != null) else null
	for spec in _hazard_specs:
		var key: String = str(spec["key"])
		var chip := _hazard_chips.get(key, null) as ToyboxWidgets.ToyChip
		if chip == null:
			continue
		var allowed: bool = is_hazard_allowed_for_track_type(key, active_type_meta)
		chip.disabled = not allowed
		chip.focus_mode = Control.FOCUS_ALL if allowed else Control.FOCUS_NONE
		if allowed:
			chip.tooltip_text = ""
			if key == "narrowings":
				chip.set_active(_get_hazard_value(key) > 0)
			else:
				chip.set_active(ct != null and ct.hazards > 0 and not ct.disabled_hazards.has(key))
		else:
			blocked_count += 1
			chip.tooltip_text = "Unavailable for %s" % (active_type_meta.name if active_type_meta != null else "this track type")
			chip.set_active(false)

	if _hazard_note_label != null:
		if blocked_count == _hazard_specs.size() and active_type_meta != null:
			_hazard_note_label.text = "(Unavailable for %s)" % active_type_meta.name
			_hazard_note_label.visible = true
		elif blocked_count > 0 and active_type_meta != null:
			_hazard_note_label.text = "(Some unavailable for %s)" % active_type_meta.name
			_hazard_note_label.visible = true
		else:
			_hazard_note_label.visible = false


func _is_dim_locked(dim: String) -> bool:
	return _director != null and _director.is_dim_locked(dim)


static func is_hazard_allowed_for_track_type(
	hazard_key: String,
	track_type: SceneCatalogLoader.TrackTypeMeta
) -> bool:
	if track_type == null:
		return true
	if hazard_key == "narrowings":
		return track_type.has_trait("supports-hazards")
	return track_type.has_trait("supports-hazards") and track_type.supports_hazard(hazard_key)


static func _resolve_hazard_color(color_name: String) -> Color:
	match color_name:
		"red":
			return ToyboxTheme.ACCENT_RED
		"grape":
			return ToyboxTheme.ACCENT_GRAPE
		"sky":
			return ToyboxTheme.ACCENT_SKY
		"mint":
			return ToyboxTheme.ACCENT_MINT
		"sun":
			return ToyboxTheme.ACCENT_SUN
		_:
			return ToyboxTheme.ACCENT_TANGERINE


func _get_hazard_value(key: String) -> int:
	if _director == null or _director.active_scene == null or _director.active_scene.custom_track == null:
		return 0
	var ct := _director.active_scene.custom_track
	match key:
		"narrowings":
			return ct.narrowings
		"hazards":
			return ct.hazards
		_:
			return 0


func _get_hazard_default(key: String, catalog: SceneCatalogLoader.SceneCatalogData) -> int:
	if catalog != null and catalog.defaults != null and catalog.defaults.track is Dictionary:
		return maxi(1, int(catalog.defaults.track.get(key, 4)))
	return 4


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
	if _param_cards_grid != null:
		var param_cols: int = 4 if avail_w >= 960.0 else 2
		if _param_cards_grid.columns != param_cols:
			_param_cards_grid.columns = param_cols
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
