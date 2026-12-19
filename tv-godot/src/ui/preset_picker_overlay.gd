class_name PresetPickerOverlay extends Control
## Full-screen 10-foot TV Preset Picker overlay with 3-column visual PresetCard grid,
## explicit D-pad focus neighbor wiring, and immediate load-on-select behavior.

signal preset_chosen(preset: PresetTypes.ShowPresetData)
signal mix_combo_requested()
signal closed()

const GRID_COLUMNS: int = 3

var _cards: Array[PresetCard] = []
var _grid: GridContainer = null
var _scroll: ScrollContainer = null
var _mix_btn: Button = null
var _close_btn: Button = null
var _focused_index: int = 0
var _is_open: bool = false


func _init() -> void:
	name = "PresetPickerOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_layout()


func open(presets: Array[PresetTypes.ShowPresetData], active_preset_id: String = "") -> void:
	set_presets(presets, active_preset_id)
	_is_open = true
	visible = true

	var target_idx: int = 0
	for i in range(_cards.size()):
		if _cards[i].preset != null and _cards[i].preset.id == active_preset_id:
			target_idx = i
			break
	focus_card(target_idx)


func close() -> void:
	if not _is_open and not visible:
		return
	_is_open = false
	visible = false
	closed.emit()


func is_open() -> bool:
	return _is_open


func get_card_count() -> int:
	return _cards.size()


func get_focused_index() -> int:
	return _focused_index


func set_presets(presets: Array[PresetTypes.ShowPresetData], active_preset_id: String = "") -> void:
	for card in _cards:
		if is_instance_valid(card):
			card.queue_free()
	_cards.clear()

	for i in range(presets.size()):
		var p := presets[i]
		if p == null:
			continue
		var card := PresetCard.new(p, _cards.size(), p.id == active_preset_id)
		card.card_selected.connect(_on_card_selected)
		card.focus_entered.connect(_on_card_focus_entered.bind(_cards.size()))
		_grid.add_child(card)
		_cards.append(card)

	_wire_focus_neighbors()
	_focused_index = 0 if not _cards.is_empty() else -1


func focus_card(index: int) -> int:
	if _cards.is_empty():
		_focused_index = -1
		if is_inside_tree() and _close_btn != null:
			_close_btn.grab_focus()
		return -1

	_focused_index = clampi(index, 0, _cards.size() - 1)
	var card := _cards[_focused_index]
	if is_inside_tree() and card != null:
		card.grab_focus()
	return _focused_index


func move_focus(delta_col: int, delta_row: int) -> int:
	if _cards.is_empty():
		return -1
	if _focused_index < 0:
		return focus_card(0)

	var count: int = _cards.size()
	@warning_ignore("integer_division")
	var row: int = _focused_index / GRID_COLUMNS
	var col: int = _focused_index % GRID_COLUMNS
	@warning_ignore("integer_division")
	var max_row: int = (count - 1) / GRID_COLUMNS

	var next_row: int = clampi(row + delta_row, 0, max_row)
	var next_col: int = clampi(col + delta_col, 0, GRID_COLUMNS - 1)
	var next_idx: int = mini(next_row * GRID_COLUMNS + next_col, count - 1)
	return focus_card(next_idx)


func activate_focused() -> PresetTypes.ShowPresetData:
	if _focused_index < 0 or _focused_index >= _cards.size():
		return null
	var card := _cards[_focused_index]
	if card == null or card.preset == null:
		return null
	_on_card_selected(card.preset)
	return card.preset


func handle_navigation_input(action: String) -> bool:
	if not _is_open:
		return false
	if action == "ui_cancel":
		close()
		return true
	if action == "ui_left":
		move_focus(-1, 0)
		return true
	if action == "ui_right":
		move_focus(1, 0)
		return true
	if action == "ui_up":
		move_focus(0, -1)
		return true
	if action == "ui_down":
		move_focus(0, 1)
		return true
	if action == "ui_accept":
		activate_focused()
		return true
	return false


func _build_layout() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.04, 0.08, 0.86)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 96)
	outer_margin.add_theme_constant_override("margin_right", 96)
	outer_margin.add_theme_constant_override("margin_top", 56)
	outer_margin.add_theme_constant_override("margin_bottom", 56)
	add_child(outer_margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 26)
	outer_margin.add_child(main_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	main_vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 4)
	header.add_child(title_box)

	var title_lbl := Label.new()
	title_lbl.text = "Show Presets"
	title_lbl.add_theme_font_size_override("font_size", 42)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	title_box.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "Tap or D-pad to browse · Select to launch immediately · Back to return"
	sub_lbl.add_theme_font_size_override("font_size", 20)
	sub_lbl.add_theme_color_override("font_color", Color(0.64, 0.74, 0.86))
	title_box.add_child(sub_lbl)

	_mix_btn = _build_mix_button()
	header.add_child(_mix_btn)

	_close_btn = _build_close_button()
	header.add_child(_close_btn)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_vbox.add_child(_scroll)

	_grid = GridContainer.new()
	_grid.columns = GRID_COLUMNS
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 24)
	_scroll.add_child(_grid)


func _build_mix_button() -> Button:
	var btn := Button.new()
	btn.text = "Mix Scene Combo"
	btn.custom_minimum_size = Vector2(250.0, 60.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.92))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.58, 0.22, 0.06, 0.94)
	normal.border_color = Color(1.0, 0.45, 0.16, 0.95)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(14)

	var focused := StyleBoxFlat.new()
	focused.bg_color = Color(0.76, 0.30, 0.08, 0.98)
	focused.border_color = Color(0.22, 0.78, 0.98, 1.0)
	focused.set_border_width_all(4)
	focused.set_corner_radius_all(14)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", focused)
	btn.add_theme_stylebox_override("focus", focused)
	btn.add_theme_stylebox_override("pressed", focused)
	btn.pressed.connect(_on_mix_pressed)
	return btn


func _build_close_button() -> Button:
	var btn := Button.new()
	btn.text = "Close (Back)"
	btn.custom_minimum_size = Vector2(210.0, 60.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.11, 0.16, 0.27, 0.94)
	normal.border_color = Color(0.28, 0.38, 0.54, 0.9)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(14)

	var focused := StyleBoxFlat.new()
	focused.bg_color = Color(0.16, 0.24, 0.39, 0.98)
	focused.border_color = Color(0.22, 0.78, 0.98, 1.0)
	focused.set_border_width_all(4)
	focused.set_corner_radius_all(14)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", focused)
	btn.add_theme_stylebox_override("focus", focused)
	btn.add_theme_stylebox_override("pressed", focused)
	btn.pressed.connect(close)
	return btn


func _wire_focus_neighbors() -> void:
	var n: int = _cards.size()
	if _mix_btn != null and _close_btn != null and _mix_btn.is_inside_tree() and _close_btn.is_inside_tree():
		_mix_btn.focus_neighbor_right = _close_btn.get_path()
		_close_btn.focus_neighbor_left = _mix_btn.get_path()
	if n == 0:
		if _mix_btn != null:
			_mix_btn.focus_neighbor_bottom = NodePath("")
		if _close_btn != null:
			_close_btn.focus_neighbor_bottom = NodePath("")
		return

	var mix_path := _mix_btn.get_path() if (_mix_btn != null and _mix_btn.is_inside_tree()) else NodePath("")
	var close_path := _close_btn.get_path() if (_close_btn != null and _close_btn.is_inside_tree()) else NodePath("")
	for i in range(n):
		var card := _cards[i]
		@warning_ignore("integer_division")
		var row: int = i / GRID_COLUMNS
		var col: int = i % GRID_COLUMNS

		var left_idx: int = i - 1 if col > 0 else i
		var right_idx: int = i + 1 if (col < GRID_COLUMNS - 1 and i + 1 < n) else i
		var down_idx: int = mini(i + GRID_COLUMNS, n - 1) if (row + 1) * GRID_COLUMNS < n else i
		var up_idx: int = i - GRID_COLUMNS if row > 0 else -1

		if card.is_inside_tree():
			card.focus_neighbor_left = _cards[left_idx].get_path()
			card.focus_neighbor_right = _cards[right_idx].get_path()
			card.focus_neighbor_bottom = _cards[down_idx].get_path()
			if up_idx >= 0:
				card.focus_neighbor_top = _cards[up_idx].get_path()
			elif not mix_path.is_empty() and col < GRID_COLUMNS - 1:
				card.focus_neighbor_top = mix_path
			elif not close_path.is_empty():
				card.focus_neighbor_top = close_path

	var first_path := _cards[0].get_path() if _cards[0].is_inside_tree() else NodePath("")
	if _mix_btn != null and _mix_btn.is_inside_tree():
		_mix_btn.focus_neighbor_bottom = first_path
	if _close_btn != null and _close_btn.is_inside_tree():
		_close_btn.focus_neighbor_bottom = first_path


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_focus_neighbors()


func _on_card_focus_entered(idx: int) -> void:
	_focused_index = idx


func _on_card_selected(preset: PresetTypes.ShowPresetData) -> void:
	close()
	preset_chosen.emit(preset)


func _on_mix_pressed() -> void:
	close()
	mix_combo_requested.emit()
