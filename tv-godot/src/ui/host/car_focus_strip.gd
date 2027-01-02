class_name CarFocusStrip extends PanelContainer
## Compact left-edge 10-foot TV D-pad Car Focus list.
## Clicking/activating a car locks Broadcast Director focus on that car; clicking it
## again unlocks back to Auto Story. Clicking another car switches focus immediately.
## Reuses row nodes (zero per-frame allocations / node churn).

signal racer_selected(racer_id: String)
signal close_requested()


class RowSlot extends RefCounted:
	var btn: Button = null
	var swatch: ColorRect = null
	var label: Label = null
	var racer_id: String = ""


var _rows_box: VBoxContainer = null
var _header_lbl: Label = null
var _slots: Array[RowSlot] = []
var _focused_id: String = ""


func _init() -> void:
	name = "CarFocusStrip"
	visible = false
	custom_minimum_size = Vector2(248.0, 0.0)
	var style := ToyboxTheme.make_panel_style(Color(0.08, 0.12, 0.20, 0.88), ToyboxTheme.ACCENT_SKY, 16, 2, 3)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	_header_lbl = Label.new()
	_header_lbl.text = "Follow Car (D-Pad)"
	_header_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	_header_lbl.add_theme_font_size_override("font_size", 15)
	_header_lbl.add_theme_color_override("font_color", Color(0.75, 0.92, 1.0))
	root.add_child(_header_lbl)

	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 4)
	root.add_child(_rows_box)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		close_requested.emit()
		var vp := get_viewport()
		if vp != null:
			vp.set_input_as_handled()


func focus_first_row() -> void:
	if not visible or _slots.is_empty():
		return
	for slot in _slots:
		if slot.btn != null and slot.btn.visible and slot.btn.is_inside_tree():
			slot.btn.grab_focus()
			return


func update_racers(sorted_racers: Array, locked_racer_id: String) -> void:
	_focused_id = locked_racer_id
	var count: int = mini(sorted_racers.size(), 12)
	while _slots.size() < count:
		_slots.append(_create_row_slot(_slots.size()))

	for i in range(_slots.size()):
		var slot: RowSlot = _slots[i]
		if i >= count:
			slot.btn.visible = false
			slot.racer_id = ""
			continue
		var r := sorted_racers[i] as StartingGrid.GridRacerState
		if r == null:
			slot.btn.visible = false
			slot.racer_id = ""
			continue
		slot.btn.visible = true
		slot.racer_id = r.id
		var display_name: String = (
			r.customization.name
			if (r.customization != null and not r.customization.name.is_empty())
			else r.name
		)
		if display_name.is_empty():
			display_name = "Car %d" % (i + 1)
		var tag: String = ""
		if r.role_id == "pursuer" or r.role_id == "cop":
			tag = " [COP]"
		elif r.eliminated:
			tag = " [OUT]"
		elif r.off_track or r.respawn_phase == 2:
			tag = " [OFF]"
		elif r.finished:
			tag = " [FIN]"
		var is_locked: bool = (not _focused_id.is_empty() and r.id == _focused_id)
		slot.label.text = "P%d %s%s" % [i + 1, display_name.left(14), tag]
		slot.label.add_theme_color_override("font_color", Color(0.50, 0.96, 1.0) if is_locked else Color.WHITE)
		slot.swatch.color = Color.html(r.customization.paint_hex) if (r.customization != null and Color.html_is_valid(r.customization.paint_hex)) else Color(0.95, 0.55, 0.25)
		slot.btn.button_pressed = is_locked

	_wire_vertical_focus()


func _create_row_slot(idx: int) -> RowSlot:
	var slot := RowSlot.new()
	var btn := Button.new()
	btn.name = "FocusRow_%d" % idx
	btn.toggle_mode = true
	btn.custom_minimum_size = Vector2(224.0, 36.0)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.focus_mode = Control.FOCUS_ALL
	var row_h := HBoxContainer.new()
	row_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row_h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row_h.offset_left = 8.0
	row_h.offset_right = -8.0
	row_h.add_theme_constant_override("separation", 8)
	row_h.alignment = BoxContainer.ALIGNMENT_BEGIN
	btn.add_child(row_h)

	var sw := ColorRect.new()
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw.custom_minimum_size = Vector2(14.0, 14.0)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row_h.add_child(sw)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row_h.add_child(lbl)

	btn.pressed.connect(func() -> void:
		if not slot.racer_id.is_empty():
			racer_selected.emit(slot.racer_id)
	)
	_rows_box.add_child(btn)
	slot.btn = btn
	slot.swatch = sw
	slot.label = lbl
	return slot


func _wire_vertical_focus() -> void:
	if not is_inside_tree():
		return
	var active: Array[Button] = []
	for s in _slots:
		if s.btn != null and s.btn.visible and s.btn.is_inside_tree():
			active.append(s.btn)
	var n: int = active.size()
	for i in range(n):
		var prev_b: Button = active[(i - 1 + n) % n]
		var next_b: Button = active[(i + 1) % n]
		active[i].focus_neighbor_top = prev_b.get_path()
		active[i].focus_neighbor_bottom = next_b.get_path()
