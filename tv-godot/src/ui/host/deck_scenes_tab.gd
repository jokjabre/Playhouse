class_name DeckScenesTab extends Control
## ToyboxDeck Scenes tab: dynamic vibe filter chips (hiding empty filters),
## community search/sort/refresh bar, bold 10-foot-readable picture cards with
## Stage + Lighting + Fleet palette art, mood/finale pill, and instant launch.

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
	{"id": "chill", "label": "Calm", "color": ToyboxTheme.ACCENT_MINT},
	{"id": "community", "label": "Community", "color": ToyboxTheme.ACCENT_TANGERINE},
]

const MIN_CARD_WIDTH: float = 300.0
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
	_update_filter_chip_visibility()
	_update_chip_states()
	_update_community_bar_visibility()
	if _active_filter_id == "community" and not _community_loaded and not _community_loading:
		_fetch_community_scenes()
	_rebuild_grid()


func focus_initial() -> void:
	if not _card_controls.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_card_controls)
		if _scroll != null:
			_scroll.call_deferred("set", "scroll_vertical", 0)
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
	_grid.add_theme_constant_override("h_separation", 20)
	_grid.add_theme_constant_override("v_separation", 20)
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
		chip.custom_minimum_size = Vector2(88.0, 44.0)
		chip.add_theme_font_size_override("font_size", 17)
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

func _collect_local_pool(include_community_cached: bool = false) -> Array[Dictionary]:
	var catalog := _get_scene_catalog()
	var pool: Array[Dictionary] = []
	var seen_ids: Dictionary = {}

	if _library_store != null:
		for usc in _library_store.list_user_scenes():
			if usc != null and not seen_ids.has(usc.id):
				seen_ids[usc.id] = true
				pool.append({"scene": usc, "is_user": true, "community_record": {}})

	var builtins: Array[SceneTypes.SceneData] = _get_builtin_scenes()
	for sc in builtins:
		if sc != null and not seen_ids.has(sc.id):
			seen_ids[sc.id] = true
			pool.append({"scene": sc, "is_user": false, "community_record": {}})

	if include_community_cached and _community_scenes != null:
		for rec in _community_records:
			var sc := _resolve_community_scene(rec, catalog)
			if sc != null and not seen_ids.has(sc.id):
				seen_ids[sc.id] = true
				pool.append({"scene": sc, "is_user": false, "community_record": rec})

	return pool


func _collect_entries() -> Array[Dictionary]:
	if _active_filter_id == "community":
		return _collect_community_entries()

	var pool := _collect_local_pool(_active_filter_id == "favorites")
	var filtered: Array[Dictionary] = []
	for entry in pool:
		var sc := entry["scene"] as SceneTypes.SceneData
		var is_user := bool(entry["is_user"])
		if _active_filter_id == "my_scenes" and not is_user:
			continue
		if _matches_filter(_active_filter_id, sc, is_user):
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


func _count_matches_for_filter(filter_id: String, pool: Array[Dictionary]) -> int:
	if filter_id == "all":
		return pool.size()
	if filter_id == "community":
		if not _community_records.is_empty():
			return _community_records.size()
		var online_ready: bool = (
			_community_scenes != null
			and _community_scenes.client != null
			and _community_scenes.client.is_configured()
		)
		return 1 if (online_ready and not _community_loaded) else 0

	var count: int = 0
	for entry in pool:
		var sc := entry["scene"] as SceneTypes.SceneData
		if _matches_filter(filter_id, sc, bool(entry["is_user"])):
			count += 1
	return count


func _update_filter_chip_visibility() -> void:
	var pool := _collect_local_pool(true)
	var visible_chips: Array[Control] = []

	for spec in FILTERS:
		var fid: String = str(spec["id"])
		var chip := _filter_chips.get(fid, null) as ToyboxWidgets.ToyChip
		if chip == null:
			continue
		var has_matches: bool = (fid == "all") or (_count_matches_for_filter(fid, pool) > 0)
		chip.visible = has_matches
		if has_matches:
			visible_chips.append(chip)

	var active_chip := _filter_chips.get(_active_filter_id, null) as ToyboxWidgets.ToyChip
	if active_chip == null or not active_chip.visible:
		_active_filter_id = "all"

	if not visible_chips.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(visible_chips, true)


func _matches_filter(filter_id: String, sc: SceneTypes.SceneData, is_user: bool) -> bool:
	if sc == null:
		return false
	if filter_id == "all":
		return true
	if filter_id == "my_scenes":
		return is_user
	if filter_id == "favorites":
		return _library_store != null and _library_store.is_favorite(sc.id)
	var pred: Callable = _filter_predicates.get(filter_id, Callable())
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
	if sc.finale_id == "water-splash":
		return true
	return _has_any_tag(sc, ["water", "water-splash", "open-water"])


func _matches_night(sc: SceneTypes.SceneData) -> bool:
	return sc.lighting_mode == "night" or _has_any_tag(sc, ["night", "night-glow"])


func _matches_chill(sc: SceneTypes.SceneData) -> bool:
	# Calm / Chill must never surface noisy siren packs
	if sc.siren_mode != "off":
		return false
	if sc.event_id == "endless" or sc.sim_speed < 0.9:
		return true
	return _has_any_tag(sc, ["chill", "calm", "toddler", "slow"])


static func _has_any_tag(sc: SceneTypes.SceneData, targets: Array[String]) -> bool:
	for t in sc.tags:
		if t.to_lower() in targets:
			return true
	return false


# ---------------------------------------------------------------------------
# Grid & Picture Card Building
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
	if _scroll != null:
		_scroll.scroll_vertical = 0


func _build_scene_card(
	sc: SceneTypes.SceneData,
	is_user: bool,
	community_rec: Dictionary,
	active_id: String,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 320.0 if _studio_enabled else 274.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var is_active: bool = not active_id.is_empty() and sc.id == active_id
	card.set_selected(is_active)

	var stage_meta := catalog.get_stage(sc.stage_id)
	var stage_name: String = stage_meta.name if stage_meta != null else sc.stage_id
	var lighting_label: String = sc.lighting_mode.capitalize()

	card.title_label.text = sc.name
	card.title_label.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	card.title_label.add_theme_font_size_override("font_size", 22)
	card.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var sub_text: String = "%s · %s · %d cars" % [stage_name, lighting_label, sc.car_count]
	if not sc.locks.is_empty():
		sub_text = SurpriseMix.format_lock_summary(sc, catalog)
	if not community_rec.is_empty():
		var author: String = str(community_rec.get("authorName", "Community"))
		sub_text = "%s · by %s" % [sub_text, author]
	card.subtitle_label.text = sub_text
	card.subtitle_label.add_theme_font_size_override("font_size", 15)
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	# Prominent picture-card art: real Fusion Horizon 3D render with procedural fallback
	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0.0, 174.0)
	var thumb_tex: Texture2D = SceneThumbnailCache.resolve_texture(sc)
	var art: CardArtBadge = null
	if thumb_tex != null:
		art = CardArtBadge.make_scene_photo(thumb_tex)
	else:
		var palette := _resolve_scene_fleet_palette(sc)
		var show_beacon: bool = (
			sc.emergency_lights_enabled
			and FleetPresets.fleet_has_emergency_vehicles(sc.fleet_id, sc.custom_fleet_slots)
		)
		art = CardArtBadge.make_scene(
			sc.stage_id,
			sc.lighting_mode,
			sc.visuals.sky_color,
			sc.visuals.surface_color,
			str(sc.track_config.get("trackColor", "#E87A3E")),
			palette["paints"],
			palette["accents"],
			sc.track_style_id,
			show_beacon
		)
	art_box.add_child(art)

	# Overlay stack inside art container: top status/actions + bottom-left mood/finale pill
	var overlay_margin := MarginContainer.new()
	overlay_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_margin.add_theme_constant_override("margin_left", 10)
	overlay_margin.add_theme_constant_override("margin_right", 10)
	overlay_margin.add_theme_constant_override("margin_top", 10)
	overlay_margin.add_theme_constant_override("margin_bottom", 10)
	art_box.add_child(overlay_margin)

	var overlay_vbox := VBoxContainer.new()
	overlay_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay_margin.add_child(overlay_vbox)

	var top_overlay := HBoxContainer.new()
	top_overlay.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_overlay.add_theme_constant_override("separation", 6)
	overlay_vbox.add_child(top_overlay)

	if is_active:
		top_overlay.add_child(_make_status_pill("PLAYING", ToyboxTheme.ACCENT_MINT))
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

	var v_spacer := Control.new()
	v_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_vbox.add_child(v_spacer)

	var mood_info := _resolve_mood_pill(sc, catalog)
	var bottom_overlay := HBoxContainer.new()
	bottom_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_overlay.size_flags_vertical = Control.SIZE_SHRINK_END
	bottom_overlay.add_child(_make_status_pill(str(mood_info["label"]), mood_info["color"]))
	overlay_vbox.add_child(bottom_overlay)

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


func _resolve_scene_fleet_palette(sc: SceneTypes.SceneData) -> Dictionary:
	var paints := PackedStringArray()
	var accents := PackedStringArray()
	var sample_count: int = clampi(sc.car_count, 2, 3)
	var roster := FleetPresets.resolve_fleet_roster(sc.fleet_id, sample_count, sc.custom_fleet_slots)
	for car in roster:
		if car == null:
			continue
		paints.append(car.paint_hex)
		accents.append(car.accent_hex)
	return {"paints": paints, "accents": accents}


func _resolve_mood_pill(sc: SceneTypes.SceneData, catalog: SceneCatalogLoader.SceneCatalogData) -> Dictionary:
	var hint_label := str(sc.thumbnail_hint.get("badgeLabel", "")).strip_edges()
	var hint_hex := str(sc.thumbnail_hint.get("accentHex", "")).strip_edges()
	var accent_col: Color = Color.from_string(hint_hex, ToyboxTheme.INK_DARK) if not hint_hex.is_empty() else ToyboxTheme.INK_DARK
	if not hint_label.is_empty():
		return {"label": hint_label.to_upper(), "color": accent_col}

	var finale_meta := catalog.get_finale(sc.finale_id)
	if finale_meta != null and sc.finale_id != SceneCatalogLoader.NONE_FINALE_ID:
		return {"label": finale_meta.name.to_upper(), "color": ToyboxTheme.ACCENT_TANGERINE}
	var event_meta := catalog.get_event(sc.event_id)
	if event_meta != null:
		return {"label": event_meta.name.to_upper(), "color": ToyboxTheme.ACCENT_SKY}
	return {"label": "RACE", "color": ToyboxTheme.ACCENT_SKY}


func _make_status_pill(text: String, fill: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(fill, ToyboxTheme.BORDER_INK, 10, 2, 1))
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	pill.add_child(margin)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 13)
	var lum: float = fill.get_luminance()
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK if lum > 0.65 else Color.WHITE)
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
		_director.resume()
	scene_selected.emit(sc)
	toast_requested.emit("Now Playing: %s" % sc.name)
	_rebuild_grid()


func _on_customize_in_studio(sc: SceneTypes.SceneData) -> void:
	if sc != null and _director != null:
		var active_id: String = _director.active_scene.id if _director.active_scene != null else ""
		if active_id != sc.id:
			_director.load_scene(sc)
	open_studio_requested.emit()


func _on_toggle_favorite(sc: SceneTypes.SceneData) -> void:
	if _library_store == null or sc == null:
		return
	var is_now_fav: bool = _library_store.toggle_favorite(sc.id)
	toast_requested.emit("Added to Favorites" if is_now_fav else "Removed from Favorites")
	refresh()


func _on_delete_user_scene(sc: SceneTypes.SceneData) -> void:
	if _library_store == null or sc == null:
		return
	if _library_store.delete_user_scene(sc.id):
		toast_requested.emit("Deleted: %s" % sc.name)
		refresh()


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
		_update_filter_chip_visibility()
		_update_chip_states()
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
			_update_filter_chip_visibility()
			_update_chip_states()
			_update_status_label()
			_update_community_bar_visibility()
			if _active_filter_id == "community" or _active_filter_id == "favorites" or _active_filter_id == "all":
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
		_status_label.text = "Offline"
	elif _community_loading:
		_status_label.text = "Loading..."
	elif _community_from_cache:
		_status_label.text = "Saved offline (%d)" % _community_records.size()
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
	var cols: int = clampi(int(floor((avail_w + 20.0) / (MIN_CARD_WIDTH + 20.0))), 1, MAX_COLUMNS)
	if _grid.columns != cols:
		_grid.columns = cols
		if not _card_controls.is_empty():
			ToyboxWidgets.FocusHelper.wire_grid(_card_controls, cols, false)


func _resolve_empty_message() -> String:
	var my_scenes_msg: String = "No saved scenes yet. Pick any combo in Mix Your Own and save it!"
	var msgs: Dictionary = {
		"all": my_scenes_msg,
		"my_scenes": my_scenes_msg,
		"favorites": "No favorite scenes yet. Tap the star on any scene card!",
		"community": "No community scenes available right now.",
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
