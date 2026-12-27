class_name GarageRosterStrip extends Control
## Bottom horizontal strip displaying up to 16 car pack slots in the 3D Garage
## with paint/accent swatch badges, Driver star indicator, active highlight,
## Prev/Next cycling, and Add / Duplicate / Delete slot controls.

signal slot_selected(index: int, transition_dir: String)
signal add_requested()
signal duplicate_requested()
signal delete_requested()

const STRIP_HEIGHT: float = 98.0
const SLOT_MIN_WIDTH: float = 104.0

var _slots: Array[Dictionary] = []
var _active_index: int = 0
var _catalog: SceneCatalogLoader.SceneCatalogData = null

var _scroll: ScrollContainer = null
var _slots_row: HBoxContainer = null
var _prev_btn: ToyboxWidgets.ToyButton = null
var _next_btn: ToyboxWidgets.ToyButton = null
var _add_btn: ToyboxWidgets.ToyButton = null
var _duplicate_btn: ToyboxWidgets.ToyButton = null
var _delete_btn: ToyboxWidgets.ToyButton = null
var _slot_buttons: Array[Button] = []


func _init() -> void:
	name = "GarageRosterStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, STRIP_HEIGHT)
	ToyboxTheme.apply_to_control(self)
	_build_ui()


func set_slots(
	slots: Array[Dictionary],
	active_index: int,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> void:
	_slots.clear()
	for entry in slots:
		if entry is Dictionary:
			_slots.append((entry as Dictionary).duplicate(true))
	if catalog != null:
		_catalog = catalog
	elif _catalog == null:
		_catalog = SceneCatalogLoader.load_catalog()

	_active_index = clampi(active_index, 0, maxi(0, _slots.size() - 1))
	_rebuild_slot_buttons()
	_sync_action_buttons()
	_wire_focus()
	_scroll_active_into_view()


func get_slot_count() -> int:
	return _slots.size()


func get_primary_focus_control() -> Control:
	if _active_index >= 0 and _active_index < _slot_buttons.size():
		return _slot_buttons[_active_index]
	if not _slot_buttons.is_empty():
		return _slot_buttons[0]
	return _add_btn


func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.name = "RosterPanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 20, 3, 5)
	)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(row)

	_prev_btn = _make_icon_step_button("<", "Previous car")
	_prev_btn.pressed.connect(_on_prev_pressed)
	row.add_child(_prev_btn)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(_scroll)

	_slots_row = HBoxContainer.new()
	_slots_row.add_theme_constant_override("separation", 8)
	_slots_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_slots_row)

	_next_btn = _make_icon_step_button(">", "Next car")
	_next_btn.pressed.connect(_on_next_pressed)
	row.add_child(_next_btn)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(2.0, 48.0)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.color = Color(ToyboxTheme.BORDER_INK, 0.16)
	row.add_child(divider)

	_add_btn = _make_action_button("+", ToyboxTheme.ACCENT_MINT, "", Color.WHITE, 48.0, 52.0)
	ToyboxWidgets.ToyTooltip.attach(_add_btn, "Add a car (max %d)" % UserLibraryStore.MAX_CAR_PACK_SLOTS)
	_add_btn.add_theme_font_size_override("font_size", 22)
	_add_btn.pressed.connect(func() -> void:
		add_requested.emit()
	)
	row.add_child(_add_btn)

	_duplicate_btn = _make_action_button("Dup", ToyboxTheme.ACCENT_SKY, "", Color.WHITE, 48.0, 66.0)
	ToyboxWidgets.ToyTooltip.attach(_duplicate_btn, "Duplicate selected car")
	_duplicate_btn.add_theme_font_size_override("font_size", 14)
	_duplicate_btn.pressed.connect(func() -> void:
		duplicate_requested.emit()
	)
	row.add_child(_duplicate_btn)

	_delete_btn = _make_action_button("", ToyboxTheme.ACCENT_RED, "trash", Color.WHITE, 48.0, 52.0)
	ToyboxWidgets.ToyTooltip.attach(_delete_btn, "Delete selected car")
	_delete_btn.pressed.connect(func() -> void:
		delete_requested.emit()
	)
	row.add_child(_delete_btn)


func _make_icon_step_button(label_text: String, tip: String) -> ToyboxWidgets.ToyButton:
	var btn := _make_action_button(label_text, ToyboxTheme.BG_SKY, "", ToyboxTheme.INK_DARK, 48.0, 44.0)
	ToyboxWidgets.ToyTooltip.attach(btn, tip)
	btn.add_theme_font_size_override("font_size", 20)
	return btn


func _make_action_button(
	label_text: String,
	fill: Color,
	icon_name: String,
	text_col: Color,
	min_h: float,
	min_w: float
) -> ToyboxWidgets.ToyButton:
	var btn := ToyboxWidgets.ToyButton.make(label_text, fill, icon_name, text_col, min_h)
	btn.custom_minimum_size = Vector2(min_w, min_h)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_stylebox_override("disabled", _make_disabled_style(16))
	btn.add_theme_color_override("font_disabled_color", ToyboxTheme.INK_MUTED)
	btn.add_theme_color_override("icon_disabled_color", ToyboxTheme.INK_MUTED)
	return btn


func _rebuild_slot_buttons() -> void:
	for child in _slots_row.get_children():
		_slots_row.remove_child(child)
		child.queue_free()
	_slot_buttons.clear()

	for i in range(_slots.size()):
		var btn := _create_slot_button(_slots[i], i, i == _active_index)
		_slots_row.add_child(btn)
		_slot_buttons.append(btn)


func _create_slot_button(slot: Dictionary, idx: int, is_active: bool) -> Button:
	var btn := Button.new()
	btn.flat = true
	btn.toggle_mode = true
	btn.button_pressed = is_active
	btn.custom_minimum_size = Vector2(SLOT_MIN_WIDTH, 72.0)
	btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	btn.add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(14))

	var bg_col := ToyboxTheme.BG_SKY if is_active else Color.WHITE
	var border_col := ToyboxTheme.ACCENT_TANGERINE if is_active else ToyboxTheme.BORDER_INK
	var border_w := 4 if is_active else 2
	var shadow_y := 4 if is_active else 2

	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(bg_col, border_col, 14, border_w, shadow_y)
	)
	btn.add_child(card)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 4)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)

	# Top row: #index, optional Driver star badge, paint swatch with accent stripe
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 5)
	vbox.add_child(top_row)

	var idx_lbl := Label.new()
	idx_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	idx_lbl.text = "#%d" % (idx + 1)
	idx_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	idx_lbl.add_theme_font_size_override("font_size", 12)
	idx_lbl.add_theme_color_override("font_color", ToyboxTheme.ACCENT_TANGERINE if is_active else ToyboxTheme.INK_MUTED)
	top_row.add_child(idx_lbl)

	var swatch := _build_swatch_badge(slot)
	swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(swatch)

	if bool(slot.get("isDriver", slot.get("is_driver", false))):
		var star_badge := _build_driver_star_badge()
		top_row.add_child(star_badge)

	# Bottom row: car name or chassis short label
	var name_lbl := Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = _resolve_slot_label(slot)
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.custom_minimum_size = Vector2(SLOT_MIN_WIDTH - 20.0, 0.0)
	name_lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	name_lbl.add_theme_font_size_override("font_size", 13)
	name_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	vbox.add_child(name_lbl)

	var slot_idx := idx
	btn.pressed.connect(func() -> void:
		_emit_slot_picked(slot_idx)
	)
	return btn


func _build_swatch_badge(slot: Dictionary) -> Control:
	var paint_hex := str(slot.get("paintHex", slot.get("paint_hex", "#0E72ED")))
	var accent_hex := str(slot.get("accentHex", slot.get("accent_hex", "#FFFFFF")))
	var paint_col := Color.from_string(paint_hex, ToyboxTheme.ACCENT_SKY)
	var accent_col := Color.from_string(accent_hex, Color.WHITE)

	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = Vector2(36.0, 18.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = paint_col
	sb.border_color = ToyboxTheme.BORDER_INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 2.0
	sb.content_margin_right = 2.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	frame.add_theme_stylebox_override("panel", sb)

	var stripe_clip := Control.new()
	stripe_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe_clip.clip_contents = true
	frame.add_child(stripe_clip)

	var stripe := ColorRect.new()
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.color = accent_col
	stripe.anchor_left = 0.0
	stripe.anchor_right = 1.0
	stripe.anchor_top = 0.62
	stripe.anchor_bottom = 1.0
	stripe.offset_left = 0.0
	stripe.offset_right = 0.0
	stripe.offset_top = 0.0
	stripe.offset_bottom = 0.0
	stripe_clip.add_child(stripe)

	return frame


func _build_driver_star_badge() -> Control:
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ToyboxWidgets.ToyTooltip.attach(badge, "Pinned Driver")
	var sb := StyleBoxFlat.new()
	sb.bg_color = ToyboxTheme.ACCENT_SUN
	sb.border_color = ToyboxTheme.BORDER_INK
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 3.0
	sb.content_margin_right = 3.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	badge.add_theme_stylebox_override("panel", sb)

	var tex := ToyboxTheme.get_icon("star")
	if tex != null:
		var icon := TextureRect.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.texture = tex
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(12.0, 12.0)
		icon.modulate = ToyboxTheme.INK_DARK
		badge.add_child(icon)
	else:
		var star_lbl := Label.new()
		star_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star_lbl.text = "★"
		star_lbl.add_theme_font_size_override("font_size", 10)
		star_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
		badge.add_child(star_lbl)
	return badge


func _resolve_slot_label(slot: Dictionary) -> String:
	var custom_name := str(slot.get("name", "")).strip_edges()
	if not custom_name.is_empty():
		return custom_name
	var ch_id := str(slot.get("chassis", "twin-mill"))
	if _catalog != null:
		var meta := _catalog.get_chassis(ch_id)
		if meta != null and not meta.short_label.is_empty():
			return meta.short_label
	return ch_id


func _sync_action_buttons() -> void:
	var count := _slots.size()
	var can_add := count < UserLibraryStore.MAX_CAR_PACK_SLOTS
	var can_step := count > 1
	var can_delete := count > 1

	if _prev_btn != null:
		_prev_btn.disabled = not can_step
	if _next_btn != null:
		_next_btn.disabled = not can_step
	if _add_btn != null:
		_add_btn.disabled = not can_add
	if _duplicate_btn != null:
		_duplicate_btn.disabled = not can_add
	if _delete_btn != null:
		_delete_btn.disabled = not can_delete


func _on_prev_pressed() -> void:
	if _slots.size() <= 1:
		return
	var next_idx := (_active_index - 1 + _slots.size()) % _slots.size()
	slot_selected.emit(next_idx, "prev")


func _on_next_pressed() -> void:
	if _slots.size() <= 1:
		return
	var next_idx := (_active_index + 1) % _slots.size()
	slot_selected.emit(next_idx, "next")


func _emit_slot_picked(target_idx: int) -> void:
	if target_idx < 0 or target_idx >= _slots.size():
		return
	var dir := "none"
	if target_idx < _active_index:
		dir = "prev"
	elif target_idx > _active_index:
		dir = "next"
	slot_selected.emit(target_idx, dir)


func _wire_focus() -> void:
	if not is_inside_tree():
		return
	var controls: Array[Control] = []
	if _prev_btn != null:
		controls.append(_prev_btn)
	for btn in _slot_buttons:
		controls.append(btn)
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, btn)
	if _next_btn != null:
		controls.append(_next_btn)
	if _add_btn != null:
		controls.append(_add_btn)
	if _duplicate_btn != null:
		controls.append(_duplicate_btn)
	if _delete_btn != null:
		controls.append(_delete_btn)
	ToyboxWidgets.FocusHelper.wire_horizontal_row(controls, true)


func _scroll_active_into_view() -> void:
	if not is_inside_tree() or _scroll == null:
		return
	if _active_index >= 0 and _active_index < _slot_buttons.size():
		_scroll.ensure_control_visible(_slot_buttons[_active_index])


static func _make_disabled_style(radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(ToyboxTheme.INK_MUTED, 0.22)
	sb.border_color = Color(ToyboxTheme.BORDER_INK, 0.30)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb
