class_name StudioStagePanel extends Control
## Design Studio pillar 1 panel: Stage selector, Time of Day 3-way selector,
## Look Theme selector, and debounced custom Track/Ocean/Sky color pickers.

signal scene_edited(next_scene: SceneTypes.SceneData, structural: bool)
signal visual_edited(phys_overrides: Dictionary)

const LIGHTING_SPECS: Array[Dictionary] = [
	{"id": "day", "label": "Day", "color": ToyboxTheme.ACCENT_SKY},
	{"id": "sunset", "label": "Sunset", "color": ToyboxTheme.ACCENT_TANGERINE},
	{"id": "night", "label": "Night", "color": ToyboxTheme.ACCENT_GRAPE},
]

const COLOR_DEBOUNCE_SEC: float = 0.12

var _scene: SceneTypes.SceneData = null
var _catalog: SceneCatalogLoader.SceneCatalogData = null
var _syncing: bool = false

var _stage_flow: HFlowContainer = null
var _lighting_flow: HFlowContainer = null
var _look_flow: HFlowContainer = null
var _stage_chips: Dictionary = {}
var _lighting_chips: Dictionary = {}
var _look_chips: Dictionary = {}

var _track_picker: ColorPickerButton = null
var _ocean_picker: ColorPickerButton = null
var _sky_picker: ColorPickerButton = null
var _reset_colors_btn: ToyboxWidgets.ToyButton = null
var _color_timer: Timer = null
var _pending_colors: Dictionary = {}
var _first_focus: Control = null


func _init() -> void:
	name = "StudioStagePanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()


func refresh(scene: SceneTypes.SceneData, catalog: SceneCatalogLoader.SceneCatalogData) -> void:
	_syncing = true
	_catalog = catalog if catalog != null else SceneCatalogLoader.load_catalog()
	_scene = SceneLoader.clone_scene(scene) if scene != null else SceneLoader.get_default_factory_scene(_catalog)
	_rebuild_stage_chips()
	_sync_lighting_chips()
	_rebuild_look_chips()
	_sync_color_pickers()
	_syncing = false


func get_primary_focus_control() -> Control:
	return _first_focus


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_color_timer = Timer.new()
	_color_timer.one_shot = true
	_color_timer.wait_time = COLOR_DEBOUNCE_SEC
	_color_timer.timeout.connect(_flush_pending_colors)
	add_child(_color_timer)

	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	vbox.add_child(_make_section_label("Stage"))
	_stage_flow = _make_flow()
	vbox.add_child(_stage_flow)

	vbox.add_child(_make_section_label("Time of Day"))
	_lighting_flow = _make_flow()
	for spec in LIGHTING_SPECS:
		var mode_id: String = str(spec["id"])
		var chip := ToyboxWidgets.ToyChip.make(str(spec["label"]), spec["color"])
		chip.custom_minimum_size = Vector2(110.0, 42.0)
		chip.pressed.connect(func() -> void:
			_on_select_lighting(mode_id)
		)
		_lighting_flow.add_child(chip)
		_lighting_chips[mode_id] = chip
	vbox.add_child(_lighting_flow)

	vbox.add_child(_make_section_label("Look Theme"))
	_look_flow = _make_flow()
	vbox.add_child(_look_flow)

	vbox.add_child(_make_section_label("Custom Colors"))
	var colors_box := VBoxContainer.new()
	colors_box.add_theme_constant_override("separation", 8)
	vbox.add_child(colors_box)

	_track_picker = _add_color_row(colors_box, "Track Color", "visualTrackColor")
	_ocean_picker = _add_color_row(colors_box, "Ocean Color", "visualOceanColor")
	_sky_picker = _add_color_row(colors_box, "Sky Color", "visualSkyColor")

	_reset_colors_btn = ToyboxWidgets.ToyButton.make(
		"Reset Colors to Theme",
		ToyboxTheme.INK_MUTED,
		"",
		Color.WHITE,
		42.0
	)
	_reset_colors_btn.add_theme_font_size_override("font_size", 15)
	_reset_colors_btn.pressed.connect(_on_reset_colors_to_theme)
	colors_box.add_child(_reset_colors_btn)


func _add_color_row(parent: VBoxContainer, label_text: String, phys_key: String) -> ColorPickerButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	row.add_child(lbl)

	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(120.0, 38.0)
	picker.edit_alpha = false
	picker.color_changed.connect(func(col: Color) -> void:
		_on_color_changed(phys_key, col)
	)
	row.add_child(picker)
	return picker


func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	return lbl


func _make_flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	return flow


# ---------------------------------------------------------------------------
# Sync
# ---------------------------------------------------------------------------

func _rebuild_stage_chips() -> void:
	_clear_container(_stage_flow)
	_stage_chips.clear()
	_first_focus = null
	var active_stage_id := _scene.stage_id if _scene != null else SceneCatalogLoader.DEFAULT_STAGE_ID
	for st in _catalog.stages:
		if st == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(st.name, ToyboxTheme.ACCENT_MINT)
		chip.custom_minimum_size = Vector2(120.0, 42.0)
		chip.set_active(st.id == active_stage_id)
		var sid := st.id
		chip.pressed.connect(func() -> void:
			_on_select_stage(sid)
		)
		_stage_flow.add_child(chip)
		_stage_chips[sid] = chip
		if _first_focus == null:
			_first_focus = chip


func _sync_lighting_chips() -> void:
	var active_lighting := _scene.lighting_mode if _scene != null else "day"
	for mode_key in _lighting_chips.keys():
		var chip := _lighting_chips[mode_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(mode_key) == active_lighting)


func _rebuild_look_chips() -> void:
	_clear_container(_look_flow)
	_look_chips.clear()
	var active_look_id := _scene.look_theme_id if _scene != null else "bright-toybox"
	for lt in _catalog.look_themes:
		if lt == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(lt.name, ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(124.0, 40.0)
		chip.add_theme_font_size_override("font_size", 14)
		chip.set_active(lt.id == active_look_id)
		var lid := lt.id
		chip.pressed.connect(func() -> void:
			_on_select_look_theme(lid)
		)
		_look_flow.add_child(chip)
		_look_chips[lid] = chip


func _sync_color_pickers() -> void:
	if _scene == null or _scene.physics == null:
		return
	if _track_picker != null:
		_track_picker.color = _safe_color(_scene.physics.visual_track_color, "#E87A3E")
	if _ocean_picker != null:
		_ocean_picker.color = _safe_color(_scene.physics.visual_ocean_color, "#35AEE0")
	if _sky_picker != null:
		_sky_picker.color = _safe_color(_scene.physics.visual_sky_color, "#9CD0F5")


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_select_stage(stage_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	next.stage_id = stage_id
	next = SceneLoader.resolve_scene(next, _catalog)
	_scene = next
	_rebuild_stage_chips()
	scene_edited.emit(next, true)


func _on_select_lighting(lighting_mode: String) -> void:
	if _syncing or _scene == null:
		return
	_pending_colors.clear()
	if _color_timer != null:
		_color_timer.stop()
	var next := SceneLoader.apply_lighting_mode_theme(_scene, lighting_mode, _catalog)
	_scene = next
	_syncing = true
	_sync_lighting_chips()
	_rebuild_look_chips()
	_sync_color_pickers()
	_syncing = false
	scene_edited.emit(next, false)


func _on_select_look_theme(look_id: String) -> void:
	if _syncing or _scene == null:
		return
	var lt := _catalog.get_look_theme(look_id)
	if lt == null:
		return
	_pending_colors.clear()
	if _color_timer != null:
		_color_timer.stop()
	var next := SceneLoader.clone_scene(_scene)
	_erase_physics_keys(next, SceneLoader.LOOK_THEME_VISUAL_KEYS)
	next.lighting_mode = lt.lighting_mode
	next = SceneLoader.update_scene_toy_box(next, {"lookThemeId": lt.id}, _catalog)
	_scene = next
	_syncing = true
	_sync_lighting_chips()
	_rebuild_look_chips()
	_sync_color_pickers()
	_syncing = false
	scene_edited.emit(next, false)


func _on_color_changed(phys_key: String, col: Color) -> void:
	if _syncing or _scene == null:
		return
	var hex := "#%s" % col.to_html(false).to_upper()
	_pending_colors[phys_key] = hex
	if _color_timer != null:
		_color_timer.start(COLOR_DEBOUNCE_SEC)


func _flush_pending_colors() -> void:
	if _scene == null or _pending_colors.is_empty():
		return
	var patch := _pending_colors.duplicate(true)
	_pending_colors.clear()

	var ov_phys: Dictionary = {}
	if _scene.overrides.has("physics") and _scene.overrides["physics"] is Dictionary:
		ov_phys = (_scene.overrides["physics"] as Dictionary).duplicate(true)
	for k in patch.keys():
		ov_phys[k] = patch[k]
	_scene.overrides["physics"] = ov_phys
	_scene = SceneLoader.resolve_scene(_scene, _catalog)
	visual_edited.emit(patch)


func _on_reset_colors_to_theme() -> void:
	if _syncing or _scene == null:
		return
	_pending_colors.clear()
	if _color_timer != null:
		_color_timer.stop()
	var next := SceneLoader.clone_scene(_scene)
	_erase_physics_keys(next, ["visualTrackColor", "visualOceanColor", "visualSkyColor"])
	next = SceneLoader.resolve_scene(next, _catalog)
	_scene = next
	_syncing = true
	_sync_color_pickers()
	_syncing = false
	scene_edited.emit(next, false)
	visual_edited.emit({
		"visualTrackColor": next.physics.visual_track_color,
		"visualOceanColor": next.physics.visual_ocean_color,
		"visualSkyColor": next.physics.visual_sky_color,
	})


static func _erase_physics_keys(scene: SceneTypes.SceneData, keys: Array[String]) -> void:
	if scene == null or not scene.overrides.has("physics"):
		return
	var phys_v: Variant = scene.overrides["physics"]
	if not (phys_v is Dictionary):
		return
	var d := (phys_v as Dictionary).duplicate(true)
	for k in keys:
		d.erase(k)
	if d.is_empty():
		scene.overrides.erase("physics")
	else:
		scene.overrides["physics"] = d


static func _safe_color(hex: String, fallback: String) -> Color:
	if Color.html_is_valid(hex):
		return Color.html(hex)
	return Color.html(fallback)


static func _clear_container(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
