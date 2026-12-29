class_name DeckLookTab extends Control
## ToyboxDeck Look & Feel tab: Look Themes (CardArtBadge.make_look swatches),
## Physics Profiles (chunky colored ToyCards), and dynamic Sound Packs (ToyChip pills).

signal toast_requested(msg: String)

const MIN_CARD_WIDTH: float = 260.0
const MAX_COLUMNS: int = 4

const PHYSICS_COLORS: Dictionary = {
	"classic": ToyboxTheme.ACCENT_SKY,
	"big-air": ToyboxTheme.ACCENT_SUN,
	"glued-rails": ToyboxTheme.ACCENT_MINT,
	"bouncy-chaos": ToyboxTheme.ACCENT_TANGERINE,
	"free-physics": ToyboxTheme.ACCENT_RED,
}

const SOUND_PALETTE: Array[Color] = [
	ToyboxTheme.ACCENT_GRAPE,
	ToyboxTheme.ACCENT_SKY,
	ToyboxTheme.ACCENT_MINT,
	ToyboxTheme.ACCENT_TANGERINE,
]

var _director: ShowDirector = null

var _scroll: ScrollContainer = null
var _look_grid: GridContainer = null
var _physics_grid: GridContainer = null
var _sound_flow: HFlowContainer = null
var _sound_desc_label: Label = null

var _look_cards: Array[Control] = []
var _physics_cards: Array[Control] = []
var _sound_chips: Array[Control] = []


func _init() -> void:
	name = "DeckLookTab"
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
		if _director.lighting_changed.is_connected(_on_lighting_changed):
			_director.lighting_changed.disconnect(_on_lighting_changed)
		if _director.sound_pack_changed.is_connected(_on_sound_pack_changed):
			_director.sound_pack_changed.disconnect(_on_sound_pack_changed)
	_director = director
	if _director != null:
		_director.scene_loaded.connect(_on_director_changed)
		_director.lighting_changed.connect(_on_lighting_changed)
		_director.sound_pack_changed.connect(_on_sound_pack_changed)
	refresh()


func refresh() -> void:
	_rebuild_look_grid()
	_rebuild_physics_grid()
	_rebuild_sound_packs()
	_update_grid_columns()


func focus_initial() -> void:
	_wire_focus_neighbors()
	if not _look_cards.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_look_cards)
		return
	if not _physics_cards.is_empty():
		ToyboxWidgets.FocusHelper.grab_first_focus(_physics_cards)
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_sound_chips)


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
	margin.add_theme_constant_override("margin_bottom", 20)
	_scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 20)
	margin.add_child(vbox)

	vbox.add_child(_make_section_header("Look Themes", "Swap sky, track tint, lighting mood, and reflections"))
	_look_grid = _make_card_grid()
	vbox.add_child(_look_grid)

	vbox.add_child(_make_section_header("Physics Profiles", "Tune gravity, grip, bounce, and rail feel"))
	_physics_grid = _make_card_grid()
	vbox.add_child(_physics_grid)

	vbox.add_child(_make_section_header("Sound Packs", "Switch track clacks, engines, and siren banks live"))
	_sound_flow = HFlowContainer.new()
	_sound_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sound_flow.add_theme_constant_override("h_separation", 14)
	_sound_flow.add_theme_constant_override("v_separation", 12)
	vbox.add_child(_sound_flow)

	_sound_desc_label = Label.new()
	_sound_desc_label.text = ""
	_sound_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sound_desc_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_sound_desc_label.add_theme_font_size_override("font_size", 16)
	_sound_desc_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vbox.add_child(_sound_desc_label)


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


func _make_card_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = MAX_COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	return grid


# ---------------------------------------------------------------------------
# Section Builders
# ---------------------------------------------------------------------------

func _rebuild_look_grid() -> void:
	_clear_container(_look_grid)
	_look_cards.clear()

	var catalog := _get_catalog()
	var active_look_id: String = _get_active_look_theme_id()
	var look_locked: bool = _is_dim_locked(SurpriseMix.DIM_LOOK_THEME)

	var cur_lt := catalog.get_look_theme(active_look_id)
	var cur_name: String = cur_lt.name if cur_lt != null else active_look_id.capitalize()
	var rand_card := _build_random_look_card(not look_locked, cur_name, cur_lt)
	_look_grid.add_child(rand_card)
	_look_cards.append(rand_card)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_card)

	for lt in catalog.look_themes:
		if lt == null:
			continue
		var card := _build_look_card(lt, lt.id == active_look_id, look_locked)
		_look_grid.add_child(card)
		_look_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_grid(_look_cards, _look_grid.columns, false)


func _build_random_look_card(
	is_random_active: bool,
	cur_name: String,
	cur_lt: SceneCatalogLoader.LookThemeMeta
) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 244.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_random_active)
	card.title_label.text = "Random Look"
	card.subtitle_label.text = "Rolls a fresh theme each race · Now: %s" % cur_name
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var sky_hex: String = str(cur_lt.values.get("skyColor", "#9CD0F5")) if cur_lt != null else "#9CD0F5"
	var track_hex: String = str(cur_lt.track_visual_hints.get("trackColor", "#E87A3E")) if cur_lt != null else "#E87A3E"
	var surface_hex: String = str(cur_lt.values.get("surfaceColor", "#35AEE0")) if cur_lt != null else "#35AEE0"
	var art := CardArtBadge.make_look(sky_hex, track_hex, surface_hex)
	var art_box := card.get_art_container()
	art_box.add_child(art)

	var pill_row := _attach_badge_row(art_box)
	if is_random_active:
		pill_row.add_child(_make_pill("RANDOM", ToyboxTheme.ACCENT_TANGERINE, Color.WHITE))
	card.pressed.connect(func() -> void:
		_on_unlock_dim(SurpriseMix.DIM_LOOK_THEME, "Look Theme")
	)
	return card


func _build_look_card(lt: SceneCatalogLoader.LookThemeMeta, is_active: bool, look_locked: bool) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 244.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active and look_locked)

	var is_clear: bool = bool(lt.track_visual_hints.get("clearTrack", false))
	var track_style_txt: String = "Clear Plastic" if is_clear else "Glossy Solid"
	card.title_label.text = lt.name
	card.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.subtitle_label.text = "%s · %s" % [lt.lighting_mode.capitalize(), track_style_txt]

	var sky_hex: String = str(lt.values.get("skyColor", "#9CD0F5"))
	var track_hex: String = str(lt.track_visual_hints.get("trackColor", "#E87A3E"))
	var surface_hex: String = str(lt.values.get("surfaceColor", "#35AEE0"))
	var art := CardArtBadge.make_look(sky_hex, track_hex, surface_hex)
	var art_box := card.get_art_container()
	art_box.add_child(art)

	var pill_row := _attach_badge_row(art_box)
	if is_active:
		if look_locked:
			pill_row.add_child(_make_pill("LOCKED", ToyboxTheme.ACCENT_MINT, Color.WHITE))
		else:
			pill_row.add_child(_make_pill("ROLLED", ToyboxTheme.ACCENT_SKY, Color.WHITE))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(spacer)
	pill_row.add_child(_make_pill(lt.lighting_mode.to_upper(), Color.WHITE, ToyboxTheme.INK_DARK))

	card.pressed.connect(func() -> void:
		_on_select_look_theme(lt)
	)
	return card


func _rebuild_physics_grid() -> void:
	_clear_container(_physics_grid)
	_physics_cards.clear()

	var catalog := _get_catalog()
	var active_phys_id: String = _get_active_physics_profile_id()
	var phys_locked: bool = _is_dim_locked(SurpriseMix.DIM_PHYSICS_PROFILE)

	var cur_pp := catalog.get_physics_profile(active_phys_id)
	var cur_pp_name: String = cur_pp.name if cur_pp != null else active_phys_id.capitalize()
	var rand_pp_card := _build_random_physics_card(not phys_locked, cur_pp_name)
	_physics_grid.add_child(rand_pp_card)
	_physics_cards.append(rand_pp_card)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_pp_card)

	for pp in catalog.physics_profiles:
		if pp == null:
			continue
		var card := _build_physics_card(pp, pp.id == active_phys_id, phys_locked)
		_physics_grid.add_child(card)
		_physics_cards.append(card)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, card)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_grid(_physics_cards, _physics_grid.columns, false)


func _build_random_physics_card(is_random_active: bool, cur_name: String) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 232.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_random_active)
	card.title_label.text = "Random Physics"
	card.subtitle_label.text = "Rolls gravity & grip each race · Now: %s" % cur_name
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0, 108)
	var swatch := PanelContainer.new()
	swatch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.ACCENT_TANGERINE, ToyboxTheme.BORDER_INK, 12, 3, 2)
	)
	art_box.add_child(swatch)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	swatch.add_child(vbox)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.text = "SURPRISE PHYSICS"
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(lbl)

	var pill_row := _attach_badge_row(art_box)
	if is_random_active:
		pill_row.add_child(_make_pill("RANDOM", ToyboxTheme.ACCENT_SUN, ToyboxTheme.INK_DARK))
	card.pressed.connect(func() -> void:
		_on_unlock_dim(SurpriseMix.DIM_PHYSICS_PROFILE, "Physics")
	)
	return card


func _build_physics_card(pp: SceneCatalogLoader.PhysicsProfileMeta, is_active: bool, phys_locked: bool) -> ToyboxWidgets.ToyCard:
	var card := ToyboxWidgets.ToyCard.new()
	card.custom_minimum_size = Vector2(280.0, 232.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.set_selected(is_active and phys_locked)

	card.title_label.text = pp.name
	card.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.subtitle_label.text = pp.description if not pp.description.is_empty() else "Physics preset"
	card.subtitle_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

	var accent_col: Color = PHYSICS_COLORS.get(pp.id, ToyboxTheme.ACCENT_SKY)
	var art_box := card.get_art_container()
	art_box.custom_minimum_size = Vector2(0, 108)

	var swatch := PanelContainer.new()
	swatch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(accent_col, ToyboxTheme.BORDER_INK, 12, 3, 2)
	)
	art_box.add_child(swatch)

	var swatch_vbox := VBoxContainer.new()
	swatch_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swatch_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	swatch.add_child(swatch_vbox)

	var text_col: Color = ToyboxTheme.INK_DARK if accent_col == ToyboxTheme.ACCENT_SUN else Color.WHITE
	var hero_lbl := Label.new()
	hero_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hero_lbl.text = _format_physics_highlight(pp)
	hero_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	hero_lbl.add_theme_font_size_override("font_size", 18)
	hero_lbl.add_theme_color_override("font_color", text_col)
	swatch_vbox.add_child(hero_lbl)

	var pill_row := _attach_badge_row(art_box)
	if is_active:
		if phys_locked:
			pill_row.add_child(_make_pill("LOCKED", ToyboxTheme.ACCENT_MINT, Color.WHITE))
		else:
			pill_row.add_child(_make_pill("ROLLED", ToyboxTheme.ACCENT_SKY, Color.WHITE))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(spacer)
	var tag_label: String = pp.tags[0].to_upper() if not pp.tags.is_empty() else "PHYSICS"
	pill_row.add_child(_make_pill(tag_label, Color.WHITE, ToyboxTheme.INK_DARK))

	card.pressed.connect(func() -> void:
		_on_select_physics_profile(pp)
	)
	return card


func _rebuild_sound_packs() -> void:
	_clear_container(_sound_flow)
	_sound_chips.clear()

	var catalog := _get_catalog()
	var active_sound_id: String = _get_active_sound_pack_id()
	var sound_locked: bool = _is_dim_locked(SurpriseMix.DIM_SOUND_PACK)
	var active_desc: String = ""

	var rand_chip := ToyboxWidgets.ToyChip.make("Random Sound", ToyboxTheme.ACCENT_TANGERINE)
	rand_chip.custom_minimum_size = Vector2(210.0, 56.0)
	rand_chip.add_theme_font_size_override("font_size", 18)
	rand_chip.set_active(not sound_locked)
	rand_chip.pressed.connect(func() -> void:
		_on_unlock_dim(SurpriseMix.DIM_SOUND_PACK, "Sound Pack")
	)
	_sound_flow.add_child(rand_chip)
	_sound_chips.append(rand_chip)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, rand_chip)

	for i in range(catalog.sound_packs.size()):
		var sp := catalog.sound_packs[i]
		if sp == null:
			continue
		var is_active: bool = (sp.id == active_sound_id)
		if is_active:
			active_desc = sp.description

		var col: Color = SOUND_PALETTE[i % SOUND_PALETTE.size()]
		var chip := ToyboxWidgets.ToyChip.make(sp.name, col)
		chip.custom_minimum_size = Vector2(230.0, 56.0)
		chip.add_theme_font_size_override("font_size", 18)
		chip.set_active(sound_locked and is_active)
		var sp_ref := sp
		chip.pressed.connect(func() -> void:
			_on_select_sound_pack(sp_ref)
		)
		_sound_flow.add_child(chip)
		_sound_chips.append(chip)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, chip)

	if is_inside_tree():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(_sound_chips, true)
	if _sound_desc_label != null:
		if not sound_locked:
			_sound_desc_label.text = "Random Sound Pack each race · Currently: %s" % active_desc
		else:
			_sound_desc_label.text = active_desc


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func _on_unlock_dim(dim: String, label_text: String) -> void:
	if _director != null:
		_director.apply_mix_pick(dim, null, false)
	toast_requested.emit("%s: Random each race" % label_text)
	refresh()


func _on_select_look_theme(lt: SceneCatalogLoader.LookThemeMeta) -> void:
	if _director == null or lt == null:
		return
	_director.apply_mix_pick(SurpriseMix.DIM_LOOK_THEME, lt.id, true)
	toast_requested.emit("Locked Look Theme: %s" % lt.name)
	refresh()


func _on_select_physics_profile(pp: SceneCatalogLoader.PhysicsProfileMeta) -> void:
	if _director == null or pp == null:
		return
	_director.apply_mix_pick(SurpriseMix.DIM_PHYSICS_PROFILE, pp.id, true)
	toast_requested.emit("Locked Physics: %s" % pp.name)
	refresh()


func _on_select_sound_pack(sp: SceneCatalogLoader.SoundPackMeta) -> void:
	if sp == null:
		return
	if _director != null:
		_director.apply_mix_pick(SurpriseMix.DIM_SOUND_PACK, sp.id, true)
	toast_requested.emit("Locked Sound Pack: %s" % sp.name)
	refresh()


func _is_dim_locked(dim: String) -> bool:
	return _director != null and _director.is_dim_locked(dim)


func _on_director_changed(_scene: SceneTypes.SceneData) -> void:
	if is_visible_in_tree():
		refresh()


func _on_lighting_changed(_mode: String) -> void:
	if is_visible_in_tree():
		refresh()


func _on_sound_pack_changed(_pack_id: String) -> void:
	if is_visible_in_tree():
		_rebuild_sound_packs()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

static func _format_physics_highlight(pp: SceneCatalogLoader.PhysicsProfileMeta) -> String:
	if pp == null or pp.values.is_empty():
		return "BALANCED TOY"
	var grav: float = float(pp.values.get("gravity", 19.0))
	var bounce: float = float(pp.values.get("bounceRestitution", 0.09))
	return "GRAV %.1f · BOUNCE %.2f" % [grav, bounce]


static func _collect_physics_tuning_keys(catalog: SceneCatalogLoader.SceneCatalogData) -> Array[String]:
	var keys: Array[String] = []
	for k in catalog.defaults.physics.keys():
		var ks: String = str(k)
		if not (ks in keys):
			keys.append(ks)
	for prof in catalog.physics_profiles:
		if prof == null:
			continue
		for k in prof.values.keys():
			var ks: String = str(k)
			if not (ks in keys):
				keys.append(ks)
	return keys


static func _erase_override_keys(scene: SceneTypes.SceneData, group_key: String, keys: Array[String]) -> void:
	if scene == null or not scene.overrides.has(group_key):
		return
	var group_v: Variant = scene.overrides[group_key]
	if not (group_v is Dictionary):
		return
	var d := (group_v as Dictionary).duplicate(true)
	for k in keys:
		d.erase(k)
	if d.is_empty():
		scene.overrides.erase(group_key)
	else:
		scene.overrides[group_key] = d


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
	if _look_grid != null and _look_grid.columns != cols:
		_look_grid.columns = cols
		if is_inside_tree():
			ToyboxWidgets.FocusHelper.wire_grid(_look_cards, cols, false)
	if _physics_grid != null and _physics_grid.columns != cols:
		_physics_grid.columns = cols
		if is_inside_tree():
			ToyboxWidgets.FocusHelper.wire_grid(_physics_cards, cols, false)


func _wire_focus_neighbors() -> void:
	if not is_inside_tree():
		return
	if _look_grid != null and not _look_cards.is_empty():
		ToyboxWidgets.FocusHelper.wire_grid(_look_cards, _look_grid.columns, false)
	if _physics_grid != null and not _physics_cards.is_empty():
		ToyboxWidgets.FocusHelper.wire_grid(_physics_cards, _physics_grid.columns, false)
	if not _sound_chips.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(_sound_chips, true)


static func _clear_container(container: Container) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _get_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _get_active_look_theme_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.look_theme_id
	return "bright-toybox"


func _get_active_physics_profile_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.physics_profile_id
	return "classic"


func _get_active_sound_pack_id() -> String:
	if _director != null and _director.active_scene != null:
		return _director.active_scene.sound_pack
	return "plastic-toy"
