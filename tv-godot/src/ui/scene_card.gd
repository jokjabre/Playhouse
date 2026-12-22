class_name SceneCard extends Button
## Large 10-foot visual-preview Scene card with auto-composed stage/lighting banner,
## topology & speed badges, fleet color chips with emergency lightbar accents,
## finale emblem, and bright D-pad focus border.

signal card_selected(scene: SceneTypes.SceneData)

const CARD_MIN_SIZE: Vector2 = Vector2(510.0, 276.0)

var scene: SceneTypes.SceneData = null
var card_index: int = 0
var is_active_scene: bool = false

var _active_pill: PanelContainer = null
var _normal_style: StyleBoxFlat = null
var _focus_style: StyleBoxFlat = null
var _active_normal_style: StyleBoxFlat = null


func _init(
	p_scene: SceneTypes.SceneData = null,
	p_index: int = 0,
	p_active: bool = false
) -> void:
	scene = p_scene
	card_index = p_index
	is_active_scene = p_active
	custom_minimum_size = CARD_MIN_SIZE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	flat = false
	_build_styles()
	_build_content()
	pressed.connect(_on_pressed)


func set_active_scene(active: bool) -> void:
	is_active_scene = active
	if _active_pill != null:
		_active_pill.visible = active
	_apply_card_styles()


func _build_styles() -> void:
	_normal_style = StyleBoxFlat.new()
	_normal_style.bg_color = Color(0.07, 0.11, 0.19, 0.94)
	_normal_style.border_color = Color(0.24, 0.32, 0.45, 0.85)
	_normal_style.set_border_width_all(2)
	_normal_style.set_corner_radius_all(18)

	_active_normal_style = StyleBoxFlat.new()
	_active_normal_style.bg_color = Color(0.08, 0.14, 0.24, 0.98)
	_active_normal_style.border_color = Color(0.16, 0.76, 0.54, 0.98)
	_active_normal_style.set_border_width_all(3)
	_active_normal_style.set_corner_radius_all(18)

	_focus_style = StyleBoxFlat.new()
	_focus_style.bg_color = Color(0.11, 0.17, 0.29, 1.0)
	_focus_style.border_color = Color(0.22, 0.78, 0.98, 1.0)
	_focus_style.set_border_width_all(5)
	_focus_style.set_corner_radius_all(18)
	_focus_style.shadow_color = Color(0.22, 0.78, 0.98, 0.55)
	_focus_style.shadow_size = 16
	_focus_style.shadow_offset = Vector2.ZERO

	_apply_card_styles()


func _apply_card_styles() -> void:
	var base_style := _active_normal_style if is_active_scene else _normal_style
	add_theme_stylebox_override("normal", base_style)
	add_theme_stylebox_override("hover", _focus_style)
	add_theme_stylebox_override("focus", _focus_style)
	add_theme_stylebox_override("pressed", _focus_style)


func _build_content() -> void:
	if scene == null:
		return

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 0)
	root_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_vbox)

	root_vbox.add_child(_build_swatch_banner())

	var body_margin := MarginContainer.new()
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 20)
	body_margin.add_theme_constant_override("margin_right", 20)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 16)
	body_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_vbox.add_child(body_margin)

	var body_vbox := VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 7)
	body_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_margin.add_child(body_vbox)

	var title_lbl := Label.new()
	title_lbl.text = scene.name
	title_lbl.add_theme_font_size_override("font_size", 26)
	title_lbl.add_theme_color_override("font_color", Color(0.97, 0.98, 1.0))
	title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.add_child(title_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = scene.description if not scene.description.is_empty() else "Ready to roll"
	desc_lbl.add_theme_font_size_override("font_size", 16)
	desc_lbl.add_theme_color_override("font_color", Color(0.76, 0.82, 0.90))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.max_lines_visible = 2
	desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.add_child(desc_lbl)

	var scene_lbl := Label.new()
	scene_lbl.text = _format_scene_summary(scene)
	scene_lbl.add_theme_font_size_override("font_size", 14)
	scene_lbl.add_theme_color_override("font_color", Color(0.56, 0.82, 0.96))
	scene_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	scene_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_vbox.add_child(scene_lbl)

	body_vbox.add_child(_build_badges_row())


static func _format_scene_summary(s: SceneTypes.SceneData) -> String:
	var catalog := SceneCatalogLoader.load_catalog()
	var stage_meta := catalog.get_stage(s.stage_id)
	var event_meta := catalog.get_event(s.event_id)
	var finale_meta := catalog.get_finale(s.finale_id)
	var stage_name: String = stage_meta.name if stage_meta != null else s.stage_id
	var event_name: String = event_meta.name if event_meta != null else s.event_id
	var finale_name: String = finale_meta.name if finale_meta != null else s.finale_id
	return "%s · %s · %s" % [stage_name, event_name, finale_name]


func _build_swatch_banner() -> Control:
	var banner := Control.new()
	banner.custom_minimum_size = Vector2(0.0, 98.0)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.clip_contents = true

	var colors := _resolve_banner_colors(scene)
	var strip := HBoxContainer.new()
	strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	strip.add_theme_constant_override("separation", 0)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(strip)

	var sky_rect := ColorRect.new()
	sky_rect.color = colors["sky"]
	sky_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sky_rect.size_flags_stretch_ratio = 2.0
	sky_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(sky_rect)

	var ocean_rect := ColorRect.new()
	ocean_rect.color = colors["ocean"]
	ocean_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ocean_rect.size_flags_stretch_ratio = 1.2
	ocean_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(ocean_rect)

	var track_rect := ColorRect.new()
	track_rect.color = colors["track"]
	track_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_rect.size_flags_stretch_ratio = 1.0
	track_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(track_rect)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.06, 0.12, 0.30)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(shade)

	var overlay_margin := MarginContainer.new()
	overlay_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay_margin.add_theme_constant_override("margin_left", 16)
	overlay_margin.add_theme_constant_override("margin_right", 16)
	overlay_margin.add_theme_constant_override("margin_top", 12)
	overlay_margin.add_theme_constant_override("margin_bottom", 12)
	overlay_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_child(overlay_margin)

	var overlay_vbox := VBoxContainer.new()
	overlay_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_margin.add_child(overlay_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_vbox.add_child(top_row)

	var lighting_badge := _make_pill(
		scene.lighting_mode.to_upper(),
		Color(0.05, 0.08, 0.14, 0.80),
		Color(0.98, 0.88, 0.45) if scene.lighting_mode == "sunset" else (
			Color(0.56, 0.82, 1.0) if scene.lighting_mode == "night" else Color(0.95, 0.98, 1.0)
		),
		13
	)
	top_row.add_child(lighting_badge)

	var topo_glyph := _resolve_topology_badge(scene.topology)
	top_row.add_child(_make_pill(
		topo_glyph,
		Color(0.05, 0.08, 0.14, 0.78),
		Color(0.76, 0.90, 1.0),
		13
	))

	if absf(scene.sim_speed - 1.0) > 0.06:
		var spd_text := "%.2fx %s" % [
			scene.sim_speed,
			"SLOW" if scene.sim_speed < 1.0 else "TURBO",
		]
		var spd_fg := Color(0.54, 0.90, 1.0) if scene.sim_speed < 1.0 else Color(1.0, 0.74, 0.36)
		top_row.add_child(_make_pill(
			spd_text,
			Color(0.05, 0.08, 0.14, 0.82),
			spd_fg,
			13
		))

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(spacer)

	_active_pill = _make_pill(
		"ON AIR",
		Color(0.08, 0.56, 0.36, 0.96),
		Color(0.96, 1.0, 0.97),
		13
	)
	_active_pill.visible = is_active_scene
	top_row.add_child(_active_pill)

	var bot_spacer := Control.new()
	bot_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bot_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_vbox.add_child(bot_spacer)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8)
	bottom_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_vbox.add_child(bottom_row)

	var chips_row := _build_fleet_chips_row()
	chips_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(chips_row)

	var finale_emblem := _resolve_finale_emblem(scene.finale_id)
	if not finale_emblem.is_empty():
		bottom_row.add_child(_make_pill(
			finale_emblem,
			Color(0.05, 0.08, 0.14, 0.80),
			Color(0.95, 0.92, 0.78),
			13
		))

	return banner


func _build_fleet_chips_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var chip_count: int = clampi(scene.car_count, 1, 6)
	var roster: Array[SimTypes.CarCustomizationData] = FleetPresets.resolve_fleet_roster(
		scene.fleet_id,
		chip_count,
		scene.custom_fleet_slots
	)
	for car in roster:
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(34.0, 20.0)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chip_style := StyleBoxFlat.new()
		chip_style.bg_color = Color.from_string(car.paint_hex, Color(0.2, 0.6, 0.95))
		chip_style.border_color = Color.from_string(car.accent_hex, Color.WHITE)
		chip_style.set_border_width_all(2)
		chip_style.set_corner_radius_all(6)
		chip.add_theme_stylebox_override("panel", chip_style)

		if car.emergency_gear != "none":
			var lightbar := HBoxContainer.new()
			lightbar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
			lightbar.offset_top = 2.0
			lightbar.offset_bottom = 6.0
			lightbar.offset_left = 4.0
			lightbar.offset_right = -4.0
			lightbar.add_theme_constant_override("separation", 2)
			lightbar.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var left_beacon := ColorRect.new()
			left_beacon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			left_beacon.color = Color(0.98, 0.22, 0.26) if car.emergency_gear != "hazard" else Color(1.0, 0.72, 0.12)
			left_beacon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lightbar.add_child(left_beacon)

			var right_beacon := ColorRect.new()
			right_beacon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			right_beacon.color = Color(0.20, 0.56, 1.0) if car.emergency_gear == "police" else (
				Color(0.96, 0.98, 1.0) if car.emergency_gear != "hazard" else Color(1.0, 0.72, 0.12)
			)
			right_beacon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lightbar.add_child(right_beacon)
			chip.add_child(lightbar)

		row.add_child(chip)

	if scene.car_count > 6:
		var more_lbl := Label.new()
		more_lbl.text = "+%d" % (scene.car_count - 6)
		more_lbl.add_theme_font_size_override("font_size", 14)
		more_lbl.add_theme_color_override("font_color", Color.WHITE)
		more_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(more_lbl)

	return row


func _build_badges_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var track_meta := TrackPresets.find_course_preset(scene.track_style_id)
	row.add_child(_make_pill(
		track_meta.name,
		Color(0.14, 0.21, 0.34, 0.95),
		Color(0.86, 0.92, 0.99),
		14
	))

	row.add_child(_make_pill(
		"%d Cars" % scene.car_count,
		Color(0.14, 0.21, 0.34, 0.95),
		Color(0.56, 0.85, 0.99),
		14
	))

	var has_sirens: bool = scene.siren_mode != "off" and FleetPresets.fleet_has_emergency_vehicles(
		scene.fleet_id,
		scene.custom_fleet_slots
	)
	var catalog := SceneCatalogLoader.load_catalog()
	var event_meta := catalog.get_event(scene.event_id)
	var mode_text: String = "Sirens" if has_sirens else (event_meta.name if event_meta != null else scene.event_id.capitalize())
	var mode_fg: Color = Color(0.99, 0.78, 0.32) if has_sirens else Color(0.75, 0.92, 0.78)
	row.add_child(_make_pill(
		mode_text,
		Color(0.14, 0.21, 0.34, 0.95),
		mode_fg,
		14
	))
	return row


static func _resolve_topology_badge(topology: String) -> String:
	if topology == "circuit":
		return "CIRCUIT"
	if topology == "endless":
		return "ENDLESS"
	return "SPRINT"


static func _resolve_finale_emblem(finale_id: String) -> String:
	var catalog := SceneCatalogLoader.load_catalog()
	var fin := catalog.get_finale(finale_id)
	if fin != null and not fin.name.is_empty():
		return fin.name
	if finale_id == SceneCatalogLoader.NONE_FINALE_ID:
		return "Endless"
	return finale_id.capitalize()


static func _make_pill(
	text: String,
	bg: Color,
	fg: Color,
	font_size: int
) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", fg)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(lbl)
	return panel


static func _resolve_banner_colors(s: SceneTypes.SceneData) -> Dictionary:
	var mode := s.lighting_mode
	var sky_hex := s.physics.visual_sky_color if s.physics != null else "#9CD0F5"
	var ocean_hex := s.physics.visual_ocean_color if s.physics != null else "#35AEE0"
	var track_hex := s.physics.visual_track_color if s.physics != null else "#E87A3E"

	var sky_col := Color.from_string(sky_hex, Color(0.61, 0.82, 0.96))
	var ocean_col := Color.from_string(ocean_hex, Color(0.21, 0.68, 0.88))
	var track_col := Color.from_string(track_hex, Color(0.91, 0.48, 0.24))

	if mode == "sunset":
		sky_col = sky_col.lerp(Color(0.96, 0.48, 0.25), 0.55)
		ocean_col = ocean_col.lerp(Color(0.75, 0.32, 0.24), 0.42)
	elif mode == "night":
		sky_col = sky_col.lerp(Color(0.05, 0.08, 0.20), 0.78)
		ocean_col = ocean_col.lerp(Color(0.03, 0.12, 0.26), 0.72)

	return {
		"sky": sky_col,
		"ocean": ocean_col,
		"track": track_col,
	}


func _on_pressed() -> void:
	if scene != null:
		card_selected.emit(scene)
