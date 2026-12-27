class_name DeckPacksTab extends Control
## ToyboxDeck Car Packs tab: Built-in / My Packs / Community filter chips,
## chunky Car Count stepper, "Customize in 3D Garage" CTA, community search/sort bar,
## and responsive ToyCard grid with procedural CardArtBadge car silhouettes.

signal open_garage_requested(pack_id: String)
signal toast_requested(msg: String)

const FILTERS: Array[Dictionary] = [
	{"id": "builtin", "label": "Built-in", "color": ToyboxTheme.ACCENT_SUN},
	{"id": "my_packs", "label": "My Packs", "color": ToyboxTheme.ACCENT_MINT},
	{"id": "community", "label": "Community", "color": ToyboxTheme.ACCENT_TANGERINE},
]

const MIN_CARD_WIDTH: float = 260.0
const MAX_COLUMNS: int = 4
const FALLBACK_MAX_CARS: int = 16

var _director: ShowDirector = null
var _library_store: UserLibraryStore = null
var _community_packs: CommunityPacksClient = null

var _active_filter_id: String = "builtin"
var _active_saved_pack_id: String = ""
var _community_sort_by: String = "newest"
var _community_search: String = ""
var _community_records: Array[Dictionary] = []
var _community_loaded: bool = false
var _community_loading: bool = false
var _community_from_cache: bool = false

var _filter_chips: Dictionary = {}
var _filter_chip_list: Array[Control] = []
var _car_size_chips: Dictionary = {}
var _car_size_chip_list: Array[Control] = []
var _top_controls: Array[Control] = []
var _car_minus_btn: ToyboxWidgets.ToyButton = null
var _car_count_label: Label = null
var _car_plus_btn: ToyboxWidgets.ToyButton = null
var _garage_cta_btn: ToyboxWidgets.ToyButton = null
var _community_bar: PanelContainer = null
var _search_edit: LineEdit = null
var _sort_btn: ToyboxWidgets.ToyButton = null
var _refresh_btn: ToyboxWidgets.ToyButton = null
var _status_label: Label = null
var _scroll: ScrollContainer = null
var _grid: GridContainer = null
var _empty_label: Label = null
var _card_controls: Array[Control] = []
var _grid_builders: Dictionary = {}


func _init() -> void:
	name = "DeckPacksTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_grid_builders = {
		"builtin": Callable(self, &"_collect_builtin_entries"),
		"my_packs": Callable(self, &"_collect_my_pack_entries"),
		"community": Callable(self, &"_collect_community_entries"),
	}
	_build_ui()
	resized.connect(_update_grid_columns)


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_focus_neighbors()


func bind_runtime(
	director: ShowDirector,
	library_store: UserLibraryStore = null,
	community_packs: CommunityPacksClient = null
) -> void:
	if _director != null and _director.scene_loaded.is_connected(_on_director_scene_loaded):
		_director.scene_loaded.disconnect(_on_director_scene_loaded)
	_director = director
	_library_store = library_store
	_community_packs = community_packs
	if _director != null:
		_director.scene_loaded.connect(_on_director_scene_loaded)
	refresh()


func refresh() -> void:
	_update_chip_states()
	_update_car_size_chips()
	_update_car_count_stepper()
	_update_community_bar_visibility()
	if _active_filter_id == "community" and not _community_loaded and not _community_loading:
		_fetch_community_packs()
	_rebuild_grid()


func focus_initial() -> void:
	_wire_focus_neighbors()
	if not _card_controls.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_card_controls)
		return
	if _garage_cta_btn != null and _garage_cta_btn.visible:
		_garage_cta_btn.grab_focus()
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_filter_chip_list)


func set_filter(filter_id: String) -> void:
	if _active_filter_id == filter_id:
		return
	_active_filter_id = filter_id
	_update_chip_states()
	_update_community_bar_visibility()
	if _active_filter_id == "community" and not _community_loaded and not _community_loading:
		_fetch_community_packs()
	_rebuild_grid()


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	root.add_child(_build_top_bar())
	_community_bar = _build_community_toolbar()
	_community_bar.visible = false
	root.add_child(_community_bar)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)

	var scroll_margin := MarginContainer.new()
	scroll_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_margin.add_theme_constant_override("margin_left", 6)
	scroll_margin.add_theme_constant_override("margin_right", 10)
	scroll_margin.add_theme_constant_override("margin_top", 6)
	scroll_margin.add_theme_constant_override("margin_bottom", 12)
	_scroll.add_child(scroll_margin)

	var content_vbox := VBoxContainer.new()
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.add_theme_constant_override("separation", 14)
	scroll_margin.add_child(content_vbox)

	_grid = GridContainer.new()
	_grid.columns = MAX_COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 18)
	content_vbox.add_child(_grid)

	_empty_label = Label.new()
	_empty_label.visible = false
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.custom_minimum_size = Vector2(0, 120)
	_empty_label.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	_empty_label.add_theme_font_size_override("font_size", 22)
	_empty_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	content_vbox.add_child(_empty_label)


func _build_top_bar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 16, 3, 4)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	bar.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	margin.add_child(row)

	var chips_row := HBoxContainer.new()
	chips_row.add_theme_constant_override("separation", 10)
	row.add_child(chips_row)

	_filter_chips.clear()
	_filter_chip_list.clear()
	for spec in FILTERS:
		var fid: String = str(spec["id"])
		var label_text: String = str(spec["label"])
		var col: Color = spec["color"]
		var chip := ToyboxWidgets.ToyChip.make(label_text, col)
		chip.custom_minimum_size = Vector2(120.0, 48.0)
		chip.add_theme_font_size_override("font_size", 17)
		chip.pressed.connect(func() -> void:
			set_filter(fid)
		)
		chips_row.add_child(chip)
		_filter_chips[fid] = chip
		_filter_chip_list.append(chip)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)

	row.add_child(_build_car_size_chips())
	row.add_child(_build_car_count_stepper())

	_garage_cta_btn = ToyboxWidgets.ToyButton.make(
		"Customize in 3D Garage",
		ToyboxTheme.ACCENT_GRAPE,
		"garage",
		Color.WHITE,
		50.0
	)
	_garage_cta_btn.custom_minimum_size = Vector2(260.0, 50.0)
	_garage_cta_btn.add_theme_font_size_override("font_size", 18)
	_garage_cta_btn.pressed.connect(_on_open_garage_cta)
	row.add_child(_garage_cta_btn)

	_top_controls.clear()
	for c in _filter_chip_list:
		_top_controls.append(c)
	for c in _car_size_chip_list:
		_top_controls.append(c)
	_top_controls.append(_car_minus_btn)
	_top_controls.append(_car_plus_btn)
	_top_controls.append(_garage_cta_btn)
	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(_top_controls, true)

	return bar


func _build_car_size_chips() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)

	var title := Label.new()
	title.text = "Size"
	title.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	box.add_child(title)

	_car_size_chips.clear()
	_car_size_chip_list.clear()
	var catalog := _get_catalog()
	for cs in catalog.car_size_buckets:
		if cs == null:
			continue
		var label_m := "%.2fm" % cs.width_meters if absf(cs.width_meters - snappedf(cs.width_meters, 0.1)) > 0.01 else "%.1fm" % cs.width_meters
		var chip := ToyboxWidgets.ToyChip.make("%s %s" % [cs.name, label_m], ToyboxTheme.ACCENT_MINT)
		chip.custom_minimum_size = Vector2(96.0, 44.0)
		chip.add_theme_font_size_override("font_size", 13)
		var cs_ref := cs
		chip.pressed.connect(func() -> void:
			_on_select_car_size(cs_ref)
		)
		box.add_child(chip)
		_car_size_chips[cs.id] = chip
		_car_size_chip_list.append(chip)
	return box


func _build_car_count_stepper() -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "Cars"
	title.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	box.add_child(title)

	_car_minus_btn = ToyboxWidgets.ToyButton.make("-", ToyboxTheme.ACCENT_SKY, "", Color.WHITE, 46.0)
	_car_minus_btn.custom_minimum_size = Vector2(48.0, 46.0)
	_car_minus_btn.add_theme_font_size_override("font_size", 22)
	_car_minus_btn.pressed.connect(func() -> void:
		_on_step_car_count(-1)
	)
	box.add_child(_car_minus_btn)

	var pill := PanelContainer.new()
	pill.custom_minimum_size = Vector2(68.0, 46.0)
	pill.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.BORDER_INK, 14, 3, 2)
	)
	box.add_child(pill)

	_car_count_label = Label.new()
	_car_count_label.text = "6"
	_car_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_car_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_car_count_label.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	_car_count_label.add_theme_font_size_override("font_size", 20)
	_car_count_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	pill.add_child(_car_count_label)

	_car_plus_btn = ToyboxWidgets.ToyButton.make("+", ToyboxTheme.ACCENT_SKY, "", Color.WHITE, 46.0)
	_car_plus_btn.custom_minimum_size = Vector2(48.0, 46.0)
	_car_plus_btn.add_theme_font_size_override("font_size", 22)
	_car_plus_btn.pressed.connect(func() -> void:
		_on_step_car_count(1)
	)
	box.add_child(_car_plus_btn)

	return box


func _build_community_toolbar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 14, 2, 2)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	bar.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search community packs by title, author, chassis..."
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(260, 44)
	_search_edit.text_changed.connect(_on_search_changed)
	row.add_child(_search_edit)

	_sort_btn = ToyboxWidgets.ToyButton.make("Sort: Newest", ToyboxTheme.ACCENT_SKY, "sliders", Color.WHITE, 44.0)
	_sort_btn.pressed.connect(_on_toggle_sort)
	row.add_child(_sort_btn)

	_refresh_btn = ToyboxWidgets.ToyButton.make("Refresh", ToyboxTheme.ACCENT_MINT, "globe", Color.WHITE, 44.0)
	_refresh_btn.pressed.connect(_fetch_community_packs)
	row.add_child(_refresh_btn)

	_status_label = Label.new()
	_status_label.text = "Ready"
	_status_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	row.add_child(_status_label)

	return bar


# ---------------------------------------------------------------------------
# Data Collection
# ---------------------------------------------------------------------------

func _collect_entries() -> Array[Dictionary]:
	var builder: Callable = _grid_builders.get(_active_filter_id, _grid_builders["builtin"])
	if builder.is_valid():
		return builder.call() as Array[Dictionary]
	return []


func _collect_builtin_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for preset in FleetPresets.get_fleet_presets():
		if preset == null:
			continue
		var colors: Dictionary = _extract_colors_from_cars(preset.cars)
		out.append({
			"kind": "builtin",
			"id": preset.id,
			"name": preset.name,
			"subtitle": preset.subtitle,
			"has_sirens": preset.has_sirens,
			"car_count": preset.cars.size(),
			"paint_hexes": colors["paints"],
			"accent_hexes": colors["accents"],
			"preset": preset,
		})
	return out


func _collect_my_pack_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _library_store == null:
		return out
	for pack in _library_store.list_car_packs():
		var slots: Array = pack.get("slots", []) if pack.get("slots", []) is Array else []
		var colors: Dictionary = _extract_colors_from_slots(slots)
		out.append({
			"kind": "my_packs",
			"id": str(pack.get("id", "")),
			"name": str(pack.get("name", "Custom Pack")),
			"subtitle": "%d custom slots" % slots.size(),
			"slots": slots,
			"paint_hexes": colors["paints"],
			"accent_hexes": colors["accents"],
			"pack": pack,
		})
	return out


func _collect_community_entries() -> Array[Dictionary]:
	var opts := {
		"search": _community_search,
		"sortBy": _community_sort_by,
		"limit": CommunityPacksClient.MAX_CACHED_PACKS,
	}
	var filtered := CommunityPacksClient.filter_packs(_community_records, opts)
	var out: Array[Dictionary] = []
	for rec in filtered:
		var slots: Array = rec.get("slots", []) if rec.get("slots", []) is Array else []
		var colors: Dictionary = _extract_colors_from_slots(slots)
		var author: String = str(rec.get("authorName", "Anonymous"))
		out.append({
			"kind": "community",
			"id": str(rec.get("id", "")),
			"name": str(rec.get("title", "Untitled Pack")),
			"subtitle": "%d slots · by %s" % [slots.size(), author],
			"slots": slots,
			"likes": int(rec.get("likes", 0)),
			"paint_hexes": colors["paints"],
			"accent_hexes": colors["accents"],
			"record": rec,
		})
	return out


# ---------------------------------------------------------------------------
# Grid & Card Building
# ---------------------------------------------------------------------------

func _rebuild_grid() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_card_controls.clear()

	_update_grid_columns()

	var entries := _collect_entries()
	if entries.is_empty():
		_empty_label.text = _resolve_empty_message()
		_empty_label.visible = true
		return

	_empty_label.visible = false
	for entry in entries:
		var card := _build_pack_card(entry)
		_grid.add_child(card)
		_card_controls.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_grid(_card_controls, _grid.columns, false)


func _build_pack_card(entry: Dictionary) -> ToyboxWidgets.ToyCard:
	var kind: String = str(entry.get("kind", "builtin"))
	var pack_id: String = str(entry.get("id", ""))
	var is_active: bool = _is_entry_active(entry)

	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(300.0, 294.0 if kind == "my_packs" else 258.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active)

	card.title_label.text = str(entry.get("name", "Car Pack"))
	card.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var sub: String = str(entry.get("subtitle", ""))
	if kind == "builtin" and sub.is_empty():
		sub = "%d cars" % int(entry.get("car_count", 4))
	card.subtitle_label.text = sub
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var paints: PackedStringArray = entry.get("paint_hexes", PackedStringArray())
	var accents: PackedStringArray = entry.get("accent_hexes", PackedStringArray())
	var art := CardArtBadge.make_pack(paints, accents)
	var art_box := card.get_art_container()
	art_box.add_child(art)

	var overlay_margin := MarginContainer.new()
	overlay_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_margin.add_theme_constant_override("margin_left", 8)
	overlay_margin.add_theme_constant_override("margin_right", 8)
	overlay_margin.add_theme_constant_override("margin_top", 8)
	art_box.add_child(overlay_margin)

	var top_overlay := HBoxContainer.new()
	top_overlay.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_overlay.add_theme_constant_override("separation", 6)
	overlay_margin.add_child(top_overlay)

	if is_active:
		top_overlay.add_child(_make_pill("ACTIVE", ToyboxTheme.ACCENT_MINT, Color.WHITE))
	elif kind == "builtin" and bool(entry.get("has_sirens", false)):
		top_overlay.add_child(_make_pill("SIRENS", ToyboxTheme.ACCENT_RED, Color.WHITE))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_overlay.add_child(spacer)

	if kind == "my_packs" and _library_store != null:
		var del_btn := ToyboxWidgets.ToyButton.make("", ToyboxTheme.ACCENT_RED, "trash", Color.WHITE, 34.0)
		del_btn.custom_minimum_size = Vector2(38.0, 34.0)
		ToyboxWidgets.ToyTooltip.attach(del_btn, "Delete saved pack")
		del_btn.pressed.connect(func() -> void:
			_on_delete_saved_pack(pack_id, str(entry.get("name", "Pack")))
		)
		top_overlay.add_child(del_btn)
	elif kind == "community":
		var likes: int = int(entry.get("likes", 0))
		var already_liked: bool = _community_packs != null and _community_packs.is_liked(pack_id)
		var like_col: Color = ToyboxTheme.ACCENT_RED if already_liked else Color.WHITE
		var like_txt_col: Color = Color.WHITE if already_liked else ToyboxTheme.INK_DARK
		var like_btn := ToyboxWidgets.ToyButton.make("♥ %d" % likes, like_col, "", like_txt_col, 34.0)
		like_btn.custom_minimum_size = Vector2(68.0, 34.0)
		like_btn.disabled = already_liked
		like_btn.pressed.connect(func() -> void:
			_on_like_community_pack(pack_id)
		)
		top_overlay.add_child(like_btn)

		if _library_store != null:
			var rec: Dictionary = entry.get("record", {})
			var save_btn := ToyboxWidgets.ToyButton.make("Save", ToyboxTheme.ACCENT_SKY, "download", Color.WHITE, 34.0)
			save_btn.custom_minimum_size = Vector2(88.0, 34.0)
			save_btn.add_theme_font_size_override("font_size", 14)
			ToyboxWidgets.ToyTooltip.attach(save_btn, "Save copy to My Packs")
			save_btn.pressed.connect(func() -> void:
				_on_save_community_copy(rec)
			)
			top_overlay.add_child(save_btn)

	if kind == "my_packs":
		var card_vbox := art_box.get_parent() as VBoxContainer
		if card_vbox != null:
			var edit_btn := ToyboxWidgets.ToyButton.make(
				"Edit in Garage",
				ToyboxTheme.ACCENT_GRAPE,
				"garage",
				Color.WHITE,
				38.0
			)
			edit_btn.add_theme_font_size_override("font_size", 15)
			edit_btn.pressed.connect(func() -> void:
				open_garage_requested.emit(pack_id)
			)
			card_vbox.add_child(edit_btn)

	card.pressed.connect(func() -> void:
		_on_select_entry(entry)
	)
	return card


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func _on_select_entry(entry: Dictionary) -> void:
	var kind: String = str(entry.get("kind", "builtin"))
	if kind == "builtin":
		_apply_builtin_pack(str(entry.get("id", "")), str(entry.get("name", "Pack")))
		return
	var slots: Array = entry.get("slots", []) if entry.get("slots", []) is Array else []
	var pack_id: String = str(entry.get("id", "")) if kind == "my_packs" else ""
	_apply_custom_slots(slots, str(entry.get("name", "Custom Pack")), pack_id)


func _apply_builtin_pack(fleet_id: String, pack_name: String) -> void:
	if _director == null or _director.active_scene == null or fleet_id.is_empty():
		return
	var catalog := _get_catalog()
	var next := SceneLoader.clone_scene(_director.active_scene)
	next.overrides.erase("customFleetSlots")
	var updated := SceneLoader.update_scene_toy_box(
		next,
		{
			"fleetId": fleet_id,
			"customFleetSlots": [],
		},
		catalog
	)
	_active_saved_pack_id = ""
	_director.load_scene(updated)
	toast_requested.emit("Car Pack: %s" % pack_name)
	refresh()


func _apply_custom_slots(slots: Array, pack_name: String, saved_pack_id: String = "") -> void:
	if _director == null or _director.active_scene == null or slots.is_empty():
		return
	var catalog := _get_catalog()
	var max_cars: int = _get_max_cars()
	var target_count: int = clampi(slots.size(), 1, max_cars)
	var sanitized_slots := UserLibraryStore.sanitize_car_pack_slots(slots, catalog)
	if sanitized_slots.is_empty():
		toast_requested.emit("Pack has no valid car slots")
		return

	var next := SceneLoader.clone_scene(_director.active_scene)
	next.overrides.erase("customFleetSlots")
	var updated := SceneLoader.update_scene_toy_box(
		next,
		{
			"fleetId": "custom",
			"customFleetSlots": sanitized_slots,
			"carCount": target_count,
		},
		catalog
	)
	_active_saved_pack_id = saved_pack_id
	_director.load_scene(updated)
	toast_requested.emit("Car Pack: %s (%d cars)" % [pack_name, target_count])
	refresh()


func _on_select_car_size(cs: SceneCatalogLoader.CarSizeBucketMeta) -> void:
	if _director == null or _director.active_scene == null or cs == null:
		return
	var catalog := _get_catalog()
	var next := SceneLoader.clone_scene(_director.active_scene)
	next.overrides.erase("carWidthMeters")
	var updated := SceneLoader.update_scene_toy_box(next, {"carSize": cs.id}, catalog)
	_director.load_scene(updated)
	toast_requested.emit("Car Size: %s (%.2fm)" % [cs.name, cs.width_meters])
	refresh()


func _on_step_car_count(delta: int) -> void:
	if _director == null or _director.active_scene == null:
		return
	var max_cars: int = _get_max_cars()
	var cur: int = _director.active_scene.car_count
	var next_count: int = clampi(cur + delta, 1, max_cars)
	if next_count == cur:
		return
	var catalog := _get_catalog()
	var updated := SceneLoader.update_scene_toy_box(
		_director.active_scene,
		{"carCount": next_count},
		catalog
	)
	_director.load_scene(updated)
	toast_requested.emit("Car Count: %d" % next_count)
	refresh()


func _on_open_garage_cta() -> void:
	open_garage_requested.emit(_resolve_active_pack_id())


func _on_delete_saved_pack(pack_id: String, pack_name: String) -> void:
	if _library_store == null or pack_id.is_empty():
		return
	if _library_store.delete_car_pack(pack_id):
		if _active_saved_pack_id == pack_id:
			_active_saved_pack_id = ""
		toast_requested.emit("Deleted: %s" % pack_name)
		_rebuild_grid()


func _on_save_community_copy(rec: Dictionary) -> void:
	if _library_store == null or rec.is_empty():
		return
	var title: String = str(rec.get("title", "Community Pack"))
	var payload: Dictionary = {
		"name": title,
		"description": str(rec.get("description", "")),
		"tags": rec.get("tags", []),
		"slots": rec.get("slots", []),
	}
	var saved: Dictionary = _library_store.save_car_pack(payload)
	if saved.is_empty():
		toast_requested.emit("Could not save car pack")
		return
	toast_requested.emit("Saved copy to My Packs: %s" % str(saved.get("name", title)))


func _on_like_community_pack(record_id: String) -> void:
	if _community_packs == null or record_id.is_empty():
		return
	_community_packs.like_pack(record_id, func(ok: bool) -> void:
		if not is_inside_tree():
			return
		if ok:
			for i in range(_community_records.size()):
				if str(_community_records[i].get("id", "")) == record_id:
					_community_records[i]["likes"] = int(_community_records[i].get("likes", 0)) + 1
					break
			toast_requested.emit("Liked community pack!")
			_rebuild_grid()
		else:
			toast_requested.emit("Could not like pack right now")
	)


func _on_search_changed(new_text: String) -> void:
	_community_search = new_text.strip_edges()
	_rebuild_grid()


func _on_toggle_sort() -> void:
	_community_sort_by = "likes" if _community_sort_by == "newest" else "newest"
	if _sort_btn != null:
		_sort_btn.text = "Sort: Top Liked" if _community_sort_by == "likes" else "Sort: Newest"
	if _community_packs != null:
		_fetch_community_packs()
	else:
		_rebuild_grid()


func _fetch_community_packs() -> void:
	if _community_packs == null:
		_community_records.clear()
		_community_loaded = true
		_community_from_cache = true
		_update_status_label()
		_rebuild_grid()
		return

	_community_loading = true
	_update_status_label()
	_community_packs.list_packs(
		{"sortBy": _community_sort_by, "limit": CommunityPacksClient.MAX_CACHED_PACKS},
		func(items: Array[Dictionary], from_cache: bool) -> void:
			_community_loading = false
			_community_loaded = true
			_community_records = items
			_community_from_cache = from_cache
			if not is_inside_tree():
				return
			_update_status_label()
			if _active_filter_id == "community":
				_rebuild_grid()
	)


func _on_director_scene_loaded(_scene: SceneTypes.SceneData) -> void:
	if is_visible_in_tree():
		refresh()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _is_entry_active(entry: Dictionary) -> bool:
	if _director == null or _director.active_scene == null:
		return false
	var sc := _director.active_scene
	var kind: String = str(entry.get("kind", "builtin"))
	var entry_id: String = str(entry.get("id", ""))
	if kind == "builtin":
		return sc.fleet_id == entry_id
	if sc.fleet_id != "custom":
		return false
	if kind == "my_packs" and not _active_saved_pack_id.is_empty():
		return _active_saved_pack_id == entry_id
	var slots: Array = entry.get("slots", []) if entry.get("slots", []) is Array else []
	return _slots_match_active(slots, sc.custom_fleet_slots)


static func _slots_match_active(raw_slots: Array, active_slots: Array[SceneTypes.CustomFleetSlotData]) -> bool:
	if raw_slots.is_empty() or raw_slots.size() != active_slots.size():
		return false
	for i in range(raw_slots.size()):
		if not (raw_slots[i] is Dictionary):
			return false
		var d: Dictionary = raw_slots[i] as Dictionary
		var active: SceneTypes.CustomFleetSlotData = active_slots[i]
		if active == null:
			return false
		var d_ch: String = str(d.get("chassis", ""))
		var d_paint: String = str(d.get("paintHex", d.get("paint_hex", ""))).to_upper()
		if d_ch != active.chassis or d_paint != active.paint_hex.to_upper():
			return false
	return true


func _resolve_active_pack_id() -> String:
	if _director == null or _director.active_scene == null:
		return ""
	var sc := _director.active_scene
	if sc.fleet_id == "custom" and not _active_saved_pack_id.is_empty():
		return _active_saved_pack_id
	return sc.fleet_id


func _get_max_cars() -> int:
	if _director != null:
		return maxi(1, _director.get_max_active_cars())
	return FALLBACK_MAX_CARS


func _get_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _update_chip_states() -> void:
	for fid in _filter_chips.keys():
		var chip := _filter_chips[fid] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(fid == _active_filter_id)


func _update_car_size_chips() -> void:
	var active_size: String = _director.active_scene.car_size_bucket_id if (_director != null and _director.active_scene != null) else "classic"
	for sid in _car_size_chips.keys():
		var chip := _car_size_chips[sid] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(sid) == active_size)


func _update_car_count_stepper() -> void:
	var max_cars: int = _get_max_cars()
	var cur_cars: int = _director.active_scene.car_count if (_director != null and _director.active_scene != null) else 6
	if _car_count_label != null:
		_car_count_label.text = str(cur_cars)
	if _car_minus_btn != null:
		_car_minus_btn.disabled = (cur_cars <= 1)
	if _car_plus_btn != null:
		_car_plus_btn.disabled = (cur_cars >= max_cars)


func _update_community_bar_visibility() -> void:
	if _community_bar != null:
		_community_bar.visible = (_active_filter_id == "community")
		_update_status_label()


func _update_status_label() -> void:
	if _status_label == null:
		return
	if _community_packs == null:
		_status_label.text = "Cloud unavailable"
	elif _community_loading:
		_status_label.text = "Loading..."
	elif _community_from_cache:
		_status_label.text = "Offline cache (%d)" % _community_records.size()
	else:
		_status_label.text = "Online (%d)" % _community_records.size()


func _update_grid_columns() -> void:
	if _grid == null:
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
	var cols: int = clampi(int(floor((avail_w + 18.0) / (MIN_CARD_WIDTH + 18.0))), 1, MAX_COLUMNS)
	if _grid.columns != cols:
		_grid.columns = cols
		if is_inside_tree() and not _card_controls.is_empty():
			ToyboxWidgets.FocusHelper.wire_grid(_card_controls, cols, false)


func _wire_focus_neighbors() -> void:
	if not is_inside_tree():
		return
	if not _top_controls.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(_top_controls, true)
	if _grid != null and not _card_controls.is_empty():
		ToyboxWidgets.FocusHelper.wire_grid(_card_controls, _grid.columns, false)


func _resolve_empty_message() -> String:
	var msgs: Dictionary = {
		"my_packs": "No saved car packs yet. Tap 'Customize in 3D Garage' to build your own!",
		"community": "No community car packs match right now." if _community_packs != null else "Community packs cloud client is not connected.",
	}
	return str(msgs.get(_active_filter_id, "No car packs available."))


static func _extract_colors_from_cars(cars: Array[SimTypes.CarCustomizationData]) -> Dictionary:
	var paints := PackedStringArray()
	var accents := PackedStringArray()
	var limit: int = mini(cars.size(), 4)
	for i in range(limit):
		var c: SimTypes.CarCustomizationData = cars[i]
		if c == null:
			continue
		paints.append(c.paint_hex)
		accents.append(c.accent_hex)
	return {"paints": paints, "accents": accents}


static func _extract_colors_from_slots(slots: Array) -> Dictionary:
	var paints := PackedStringArray()
	var accents := PackedStringArray()
	var limit: int = mini(slots.size(), 4)
	for i in range(limit):
		var item: Variant = slots[i]
		if item is Dictionary:
			var d: Dictionary = item as Dictionary
			paints.append(str(d.get("paintHex", d.get("paint_hex", "#FF4D5E"))))
			accents.append(str(d.get("accentHex", d.get("accent_hex", "#FFFFFF"))))
		elif item is SceneTypes.CustomFleetSlotData:
			var s: SceneTypes.CustomFleetSlotData = item as SceneTypes.CustomFleetSlotData
			paints.append(s.paint_hex)
			accents.append(s.accent_hex)
	return {"paints": paints, "accents": accents}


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
