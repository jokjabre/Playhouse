class_name DeckScenesTab extends Control
## ToyboxDeck Scenes tab: vibe filter chips, community search/sort/refresh bar,
## responsive 4-column ToyCard grid with procedural CardArtBadge, favorite/delete/like
## controls, Customize in Studio action, and immediate load-on-select.

signal scene_selected(scene: SceneTypes.SceneData)
signal open_studio_requested()
signal toast_requested(msg: String)

const FILTERS: Array[Dictionary] = [
	{"id": "all", "label": "All", "color": ToyboxTheme.ACCENT_SKY},
	{"id": "my_scenes", "label": "My Scenes", "color": ToyboxTheme.ACCENT_MINT},
	{"id": "favorites", "label": "Favorites", "color": ToyboxTheme.ACCENT_SUN},
	{"id": "police", "label": "Police", "color": ToyboxTheme.ACCENT_RED},
	{"id": "stunts", "label": "Stunts", "color": ToyboxTheme.ACCENT_TANGERINE},
	{"id": "water", "label": "Water", "color": ToyboxTheme.ACCENT_SKY},
	{"id": "night", "label": "Night", "color": ToyboxTheme.ACCENT_GRAPE},
	{"id": "chill", "label": "Chill", "color": ToyboxTheme.ACCENT_MINT},
	{"id": "community", "label": "Community", "color": ToyboxTheme.ACCENT_TANGERINE},
]

const MIN_CARD_WIDTH: float = 260.0
const MAX_COLUMNS: int = 4

var _director: ShowDirector = null
var _library_store: UserLibraryStore = null
var _community_scenes: CommunityScenesClient = null

var _active_filter_id: String = "all"
var _studio_enabled: bool = false
var _community_sort_by: String = "newest"
var _community_search: String = ""
var _community_records: Array[Dictionary] = []
var _community_loaded: bool = false
var _community_loading: bool = false
var _community_from_cache: bool = false

var _filter_chips: Dictionary = {}
var _filter_chip_list: Array[Control] = []
var _community_bar: PanelContainer = null
var _search_edit: LineEdit = null
var _sort_btn: ToyboxWidgets.ToyButton = null
var _refresh_btn: ToyboxWidgets.ToyButton = null
var _status_label: Label = null
var _scroll: ScrollContainer = null
var _grid: GridContainer = null
var _empty_label: Label = null
var _card_controls: Array[Control] = []
var _filter_predicates: Dictionary = {}


func _init() -> void:
	name = "DeckScenesTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_filter_predicates = {
		"police": Callable(self, &"_matches_police"),
		"stunts": Callable(self, &"_matches_stunts"),
		"water": Callable(self, &"_matches_water"),
		"night": Callable(self, &"_matches_night"),
		"chill": Callable(self, &"_matches_chill"),
	}
	_build_ui()
	resized.connect(_update_grid_columns)


func bind_runtime(
	director: ShowDirector,
	library_store: UserLibraryStore = null,
	community_scenes: CommunityScenesClient = null
) -> void:
	if _director != null and _director.scene_loaded.is_connected(_on_director_scene_loaded):
		_director.scene_loaded.disconnect(_on_director_scene_loaded)
	_director = director
	_library_store = library_store
	_community_scenes = community_scenes
	if _director != null:
		_director.scene_loaded.connect(_on_director_scene_loaded)
	refresh()


func refresh() -> void:
	_update_chip_states()
	_update_community_bar_visibility()
	if _active_filter_id == "community" and not _community_loaded and not _community_loading:
		_fetch_community_scenes()
	_rebuild_grid()


func focus_initial() -> void:
	if not _card_controls.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_card_controls)
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_filter_chip_list)


func set_studio_enabled(enabled: bool) -> void:
	if _studio_enabled == enabled:
		return
	_studio_enabled = enabled
	_rebuild_grid()


func set_filter(filter_id: String) -> void:
	if _active_filter_id == filter_id:
		return
	_active_filter_id = filter_id
	_update_chip_states()
	_update_community_bar_visibility()
	if _active_filter_id == "community" and not _community_loaded and not _community_loading:
		_fetch_community_scenes()
	_rebuild_grid()


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	root.add_child(_build_filter_bar())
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


func _build_filter_bar() -> Control:
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 8)

	_filter_chips.clear()
	_filter_chip_list.clear()
	for spec in FILTERS:
		var fid: String = str(spec["id"])
		var label_text: String = str(spec["label"])
		var col: Color = spec["color"]
		var chip := ToyboxWidgets.ToyChip.make(label_text, col)
		chip.pressed.connect(func() -> void:
			set_filter(fid)
		)
		flow.add_child(chip)
		_filter_chips[fid] = chip
		_filter_chip_list.append(chip)

	ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_chip_list, true)
	return flow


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
	_search_edit.placeholder_text = "Search community scenes by title, author, stage..."
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.custom_minimum_size = Vector2(260, 44)
	_search_edit.text_changed.connect(_on_search_changed)
	row.add_child(_search_edit)

	_sort_btn = ToyboxWidgets.ToyButton.make("Sort: Newest", ToyboxTheme.ACCENT_SKY, "sliders", Color.WHITE, 44.0)
	_sort_btn.pressed.connect(_on_toggle_sort)
	row.add_child(_sort_btn)

	_refresh_btn = ToyboxWidgets.ToyButton.make("Refresh", ToyboxTheme.ACCENT_MINT, "globe", Color.WHITE, 44.0)
	_refresh_btn.pressed.connect(_fetch_community_scenes)
	row.add_child(_refresh_btn)

	_status_label = Label.new()
	_status_label.text = "Ready"
	_status_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	row.add_child(_status_label)

	return bar


# ---------------------------------------------------------------------------
# Data Collection & Filtering
# ---------------------------------------------------------------------------

func _collect_entries() -> Array[Dictionary]:
	if _active_filter_id == "community":
		return _collect_community_entries()

	var catalog := _get_scene_catalog()
	var pool: Array[Dictionary] = []
	var seen_ids: Dictionary = {}

	# 1. My Scenes first
	if _library_store != null:
		for usc in _library_store.list_user_scenes():
			if usc != null and not seen_ids.has(usc.id):
				seen_ids[usc.id] = true
				pool.append({"scene": usc, "is_user": true, "community_record": {}})

	# 2. Built-ins (and cached favorites when on favorites filter)
	if _active_filter_id != "my_scenes":
		var builtins: Array[SceneTypes.SceneData] = _get_builtin_scenes()
		for sc in builtins:
			if sc != null and not seen_ids.has(sc.id):
				seen_ids[sc.id] = true
				pool.append({"scene": sc, "is_user": false, "community_record": {}})

	if _active_filter_id == "favorites" and _community_scenes != null:
		for rec in _community_records:
			var sc := _resolve_community_scene(rec, catalog)
			if sc != null and not seen_ids.has(sc.id):
				seen_ids[sc.id] = true
				pool.append({"scene": sc, "is_user": false, "community_record": rec})

	var filtered: Array[Dictionary] = []
	for entry in pool:
		var sc := entry["scene"] as SceneTypes.SceneData
		if _matches_active_filter(sc, bool(entry["is_user"])):
			filtered.append(entry)

	# Unified ordering: My Scenes -> Starred Favorites -> Rest (preserving relative order per tier)
	var tier_my: Array[Dictionary] = []
	var tier_fav: Array[Dictionary] = []
	var tier_rest: Array[Dictionary] = []
	for entry in filtered:
		var sc := entry["scene"] as SceneTypes.SceneData
		if bool(entry["is_user"]):
			tier_my.append(entry)
		elif _library_store != null and sc != null and _library_store.is_favorite(sc.id):
			tier_fav.append(entry)
		else:
			tier_rest.append(entry)

	var ordered: Array[Dictionary] = []
	ordered.append_array(tier_my)
	ordered.append_array(tier_fav)
	ordered.append_array(tier_rest)
	return ordered


func _collect_community_entries() -> Array[Dictionary]:
	var opts := {
		"search": _community_search,
		"sortBy": _community_sort_by,
		"limit": CommunityScenesClient.MAX_CACHED_SCENES,
	}
	var filtered_recs := CommunityScenesClient.filter_scenes(_community_records, opts)
	var catalog := _get_scene_catalog()
	var out: Array[Dictionary] = []
	for rec in filtered_recs:
		var sc := _resolve_community_scene(rec, catalog)
		if sc != null:
			out.append({"scene": sc, "is_user": false, "community_record": rec})
	return out


func _matches_active_filter(sc: SceneTypes.SceneData, is_user: bool) -> bool:
	if sc == null:
		return false
	if _active_filter_id == "all":
		return true
	if _active_filter_id == "my_scenes":
		return is_user
	if _active_filter_id == "favorites":
		return _library_store != null and _library_store.is_favorite(sc.id)
	var pred: Callable = _filter_predicates.get(_active_filter_id, Callable())
	if pred.is_valid():
		return bool(pred.call(sc))
	return true


func _matches_police(sc: SceneTypes.SceneData) -> bool:
	if sc.event_id == "pursuit":
		return true
	if sc.fleet_id.contains("police") or sc.fleet_id.contains("emergency"):
		return true
	return _has_any_tag(sc, ["police", "pursuit", "emergency", "siren", "rescue"])


func _matches_stunts(sc: SceneTypes.SceneData) -> bool:
	if sc.track_style_id == "stunts" or sc.track_style_id == "hill-jumps":
		return true
	return _has_any_tag(sc, ["stunts", "hill-jumps", "jumps"])


func _matches_water(sc: SceneTypes.SceneData) -> bool:
	if sc.finale_id == "water-splash" or sc.stage_id == "over-sea":
		return _has_any_tag(sc, ["water", "water-splash", "open-water"]) or sc.finale_id == "water-splash"
	return _has_any_tag(sc, ["water", "water-splash", "open-water"])


func _matches_night(sc: SceneTypes.SceneData) -> bool:
	return sc.lighting_mode == "night" or _has_any_tag(sc, ["night", "night-glow"])


func _matches_chill(sc: SceneTypes.SceneData) -> bool:
	if sc.event_id == "endless" or sc.sim_speed < 0.9:
		return true
	return _has_any_tag(sc, ["chill", "toddler", "slow"])


static func _has_any_tag(sc: SceneTypes.SceneData, targets: Array[String]) -> bool:
	for t in sc.tags:
		if t.to_lower() in targets:
			return true
	return false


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
	var active_id: String = _director.active_scene.id if (_director != null and _director.active_scene != null) else ""
	var catalog := _get_scene_catalog()

	for entry in entries:
		var sc := entry["scene"] as SceneTypes.SceneData
		var is_user := bool(entry["is_user"])
		var rec := entry["community_record"] as Dictionary
		var card := _build_scene_card(sc, is_user, rec, active_id, catalog)
		_grid.add_child(card)
		_card_controls.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	ToyboxWidgets.FocusHelper.wire_grid(_card_controls, _grid.columns, false)


func _build_scene_card(
	sc: SceneTypes.SceneData,
	is_user: bool,
	community_rec: Dictionary,
	active_id: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(240.0, 294.0 if _studio_enabled else 250.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var is_active: bool = not active_id.is_empty() and sc.id == active_id
	card.set_selected(is_active)

	var stage_meta := catalog.get_stage(sc.stage_id)
	var event_meta := catalog.get_event(sc.event_id)
	var stage_name: String = stage_meta.name if stage_meta != null else sc.stage_id
	var event_name: String = event_meta.name if event_meta != null else sc.event_id

	card.title_label.text = sc.name
	card.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var sub_text: String = "%s · %s · %d cars" % [stage_name, event_name, sc.car_count]
	if not sc.locks.is_empty():
		sub_text = SurpriseMix.format_lock_summary(sc, catalog)
	if not community_rec.is_empty():
		var author: String = str(community_rec.get("authorName", "Community"))
		sub_text = "%s · by %s" % [sub_text, author]
	card.subtitle_label.text = sub_text
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	# Procedural art badge
	var art := CardArtBadge.make_world(
		sc.stage_id,
		sc.lighting_mode,
		sc.visuals.sky_color,
		sc.visuals.surface_color,
		str(sc.track_config.get("trackColor", "#E87A3E"))
	)
	var art_box := card.get_art_container()
	art_box.add_child(art)

	# Top overlay bar inside art container: active pill + star / delete / like buttons
	var overlay_margin := MarginContainer.new()
	overlay_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_margin.add_theme_constant_override("margin_left", 8)
	overlay_margin.add_theme_constant_override("margin_right", 8)
	overlay_margin.add_theme_constant_override("margin_top", 8)
	overlay_margin.add_theme_constant_override("margin_bottom", 8)
	art_box.add_child(overlay_margin)

	var top_overlay := HBoxContainer.new()
	top_overlay.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_overlay.add_theme_constant_override("separation", 6)
	overlay_margin.add_child(top_overlay)

	if is_active:
		top_overlay.add_child(_make_status_pill("ACTIVE", ToyboxTheme.ACCENT_MINT))
	elif is_user:
		top_overlay.add_child(_make_status_pill("MY SCENE", ToyboxTheme.ACCENT_SKY))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_overlay.add_child(spacer)

	if not community_rec.is_empty():
		var rec_id: String = str(community_rec.get("id", ""))
		var likes: int = int(community_rec.get("likes", 0))
		var already_liked: bool = _community_scenes != null and _community_scenes.is_liked(rec_id)
		var like_col: Color = ToyboxTheme.ACCENT_RED if already_liked else Color.WHITE
		var like_txt_col: Color = Color.WHITE if already_liked else ToyboxTheme.INK_DARK
		var like_btn := ToyboxWidgets.ToyButton.make("♥ %d" % likes, like_col, "", like_txt_col, 34.0)
		like_btn.custom_minimum_size = Vector2(68.0, 34.0)
		like_btn.disabled = already_liked
		like_btn.pressed.connect(func() -> void:
			_on_like_community_scene(rec_id)
		)
		top_overlay.add_child(like_btn)

	if _library_store != null:
		var is_fav: bool = _library_store.is_favorite(sc.id)
		var fav_fill: Color = ToyboxTheme.ACCENT_SUN if is_fav else Color.WHITE
		var fav_btn := ToyboxWidgets.ToyButton.make("", fav_fill, "star", ToyboxTheme.INK_DARK, 34.0)
		fav_btn.custom_minimum_size = Vector2(38.0, 34.0)
		ToyboxWidgets.ToyTooltip.attach(fav_btn, "Toggle favorite")
		fav_btn.pressed.connect(func() -> void:
			_on_toggle_favorite(sc)
		)
		top_overlay.add_child(fav_btn)

	if is_user and _library_store != null:
		var del_btn := ToyboxWidgets.ToyButton.make("", ToyboxTheme.ACCENT_RED, "trash", Color.WHITE, 34.0)
		del_btn.custom_minimum_size = Vector2(38.0, 34.0)
		ToyboxWidgets.ToyTooltip.attach(del_btn, "Delete scene")
		del_btn.pressed.connect(func() -> void:
			_on_delete_user_scene(sc)
		)
		top_overlay.add_child(del_btn)

	# Bottom chunky "Customize in Studio" button (only when Design Studio is enabled)
	var card_vbox := art_box.get_parent() as VBoxContainer
	if _studio_enabled and card_vbox != null:
		var studio_btn := ToyboxWidgets.ToyButton.make(
			"Customize in Studio",
			ToyboxTheme.ACCENT_GRAPE,
			"studio",
			Color.WHITE,
			38.0
		)
		studio_btn.add_theme_font_size_override("font_size", 15)
		studio_btn.pressed.connect(func() -> void:
			_on_customize_in_studio(sc)
		)
		card_vbox.add_child(studio_btn)

	card.pressed.connect(func() -> void:
		_on_select_scene(sc)
	)
	return card


func _make_status_pill(text: String, fill: Color) -> PanelContainer:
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
	lbl.add_theme_color_override("font_color", Color.WHITE)
	margin.add_child(lbl)
	return pill


# ---------------------------------------------------------------------------
# Actions & Community Sync
# ---------------------------------------------------------------------------

func _on_select_scene(sc: SceneTypes.SceneData) -> void:
	if sc == null:
		return
	if _director != null:
		_director.apply_mix_scene_template(sc)
	scene_selected.emit(sc)
	toast_requested.emit("Loaded: %s" % sc.name)
	_rebuild_grid()


func _on_customize_in_studio(sc: SceneTypes.SceneData) -> void:
	if sc != null and _director != null:
		var active_id: String = _director.active_scene.id if _director.active_scene != null else ""
		if active_id != sc.id:
			_director.load_scene(sc)
			scene_selected.emit(sc)
	open_studio_requested.emit()


func _on_toggle_favorite(sc: SceneTypes.SceneData) -> void:
	if _library_store == null or sc == null:
		return
	var is_now_fav: bool = _library_store.toggle_favorite(sc.id)
	toast_requested.emit("Added to Favorites" if is_now_fav else "Removed from Favorites")
	_rebuild_grid()


func _on_delete_user_scene(sc: SceneTypes.SceneData) -> void:
	if _library_store == null or sc == null:
		return
	if _library_store.delete_user_scene(sc.id):
		toast_requested.emit("Deleted: %s" % sc.name)
		_rebuild_grid()


func _on_like_community_scene(record_id: String) -> void:
	if _community_scenes == null or record_id.is_empty():
		return
	_community_scenes.like_scene(record_id, func(ok: bool) -> void:
		if not is_inside_tree():
			return
		if ok:
			for i in range(_community_records.size()):
				if str(_community_records[i].get("id", "")) == record_id:
					_community_records[i]["likes"] = int(_community_records[i].get("likes", 0)) + 1
					break
			toast_requested.emit("Liked community scene!")
			_rebuild_grid()
		else:
			toast_requested.emit("Could not like scene right now")
	)


func _on_search_changed(new_text: String) -> void:
	_community_search = new_text.strip_edges()
	_rebuild_grid()


func _on_toggle_sort() -> void:
	_community_sort_by = "likes" if _community_sort_by == "newest" else "newest"
	if _sort_btn != null:
		_sort_btn.text = "Sort: Top Liked" if _community_sort_by == "likes" else "Sort: Newest"
	if _community_scenes != null:
		_fetch_community_scenes()
	else:
		_rebuild_grid()


func _fetch_community_scenes() -> void:
	if _community_scenes == null:
		_community_records.clear()
		_community_loaded = true
		_community_from_cache = true
		_update_status_label()
		_rebuild_grid()
		return

	_community_loading = true
	_update_status_label()
	_community_scenes.list_scenes(
		{"sortBy": _community_sort_by, "limit": CommunityScenesClient.MAX_CACHED_SCENES},
		func(items: Array[Dictionary], from_cache: bool) -> void:
			_community_loading = false
			_community_loaded = true
			_community_records = items
			_community_from_cache = from_cache
			if not is_inside_tree():
				return
			_update_status_label()
			if _active_filter_id == "community" or _active_filter_id == "favorites":
				_rebuild_grid()
	)


func _on_director_scene_loaded(_scene: SceneTypes.SceneData) -> void:
	if is_visible_in_tree():
		_rebuild_grid()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _update_chip_states() -> void:
	for fid in _filter_chips.keys():
		var chip := _filter_chips[fid] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(fid == _active_filter_id)


func _update_community_bar_visibility() -> void:
	if _community_bar != null:
		_community_bar.visible = (_active_filter_id == "community")
		_update_status_label()


func _update_status_label() -> void:
	if _status_label == null:
		return
	if _community_scenes == null:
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
		if not _card_controls.is_empty():
			ToyboxWidgets.FocusHelper.wire_grid(_card_controls, cols, false)


func _resolve_empty_message() -> String:
	var my_scenes_msg: String = "No saved scenes yet. Lock any combo in Pick & Play and tap 'Save Mix' above!"
	var msgs: Dictionary = {
		"all": my_scenes_msg,
		"my_scenes": my_scenes_msg,
		"favorites": "No favorite scenes yet. Tap the star on any scene card!",
		"community": "No community scenes match right now." if _community_scenes != null else "Community cloud client is not connected.",
	}
	return str(msgs.get(_active_filter_id, "No scenes match this filter."))


func _get_scene_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _get_builtin_scenes() -> Array[SceneTypes.SceneData]:
	if _director != null and _director.builtin_catalog != null:
		return _director.builtin_catalog.builtin_scenes
	return SceneLoader.load_builtin_scenes()


func _resolve_community_scene(
	rec: Dictionary,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> SceneTypes.SceneData:
	var raw_scene: Variant = rec.get("scene", null)
	if raw_scene is SceneTypes.SceneData:
		return raw_scene as SceneTypes.SceneData
	if raw_scene is Dictionary:
		return SceneLoader.from_dict_sanitized(raw_scene as Dictionary, null, catalog)
	return null
