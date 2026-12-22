class_name ScenePickerOverlay extends Control
## Full-screen 10-foot TV Visual Scene Picker overlay with vibe/tag filters,
## 3-column visual SceneCard grid, explicit D-pad focus neighbor wiring,
## and immediate load-on-select behavior.

signal scene_chosen(scene: SceneTypes.SceneData)
signal mix_combo_requested()
signal closed()

const GRID_COLUMNS: int = 3
const BASE_FILTERS: Array[Dictionary] = [
	{"id": "all", "label": "All"},
	{"id": "fast", "label": "Fast"},
	{"id": "stunts", "label": "Stunts"},
	{"id": "chaos", "label": "Chaos"},
	{"id": "chill", "label": "Chill"},
	{"id": "siren", "label": "Siren"},
	{"id": "night", "label": "Night"},
]

var _all_scenes: Array[SceneTypes.SceneData] = []
var _active_scene_id: String = ""
var _active_filter_id: String = "all"

var _cards: Array[SceneCard] = []
var _filter_buttons: Array[Button] = []
var _filter_ids: Array[String] = []
var _filter_row: HBoxContainer = null
var _grid: GridContainer = null
var _scroll: ScrollContainer = null
var _empty_lbl: Label = null
var _mix_btn: Button = null
var _close_btn: Button = null
var _focused_index: int = 0
var _is_open: bool = false


func _init() -> void:
	name = "ScenePickerOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_layout()


func open(scenes: Array[SceneTypes.SceneData], active_scene_id: String = "") -> void:
	_active_filter_id = "all"
	set_scenes(scenes, active_scene_id)
	_is_open = true
	visible = true

	var target_idx: int = 0
	for i in range(_cards.size()):
		if _cards[i].scene != null and _cards[i].scene.id == active_scene_id:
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


func get_active_filter() -> String:
	return _active_filter_id


func set_scenes(scenes: Array[SceneTypes.SceneData], active_scene_id: String = "") -> void:
	_all_scenes.clear()
	for s in scenes:
		if s != null:
			_all_scenes.append(s)
	_active_scene_id = active_scene_id
	_rebuild_filter_chips()
	_rebuild_cards_grid()


func set_filter(filter_id: String) -> void:
	var clean := filter_id.strip_edges().to_lower()
	if clean.is_empty():
		clean = "all"
	if _active_filter_id == clean:
		return
	_active_filter_id = clean
	_refresh_filter_styles()
	_rebuild_cards_grid()
	if not _cards.is_empty():
		focus_card(0)


func focus_card(index: int) -> int:
	if _cards.is_empty():
		_focused_index = -1
		if is_inside_tree() and not _filter_buttons.is_empty():
			_filter_buttons[0].grab_focus()
		elif is_inside_tree() and _close_btn != null:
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


func activate_focused() -> SceneTypes.SceneData:
	if _focused_index < 0 or _focused_index >= _cards.size():
		return null
	var card := _cards[_focused_index]
	if card == null or card.scene == null:
		return null
	_on_card_selected(card.scene)
	return card.scene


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


static func scene_matches_filter(s: SceneTypes.SceneData, filter_id: String) -> bool:
	if s == null:
		return false
	if filter_id == "all" or filter_id.is_empty():
		return true
	if filter_id == "custom":
		return not s.built_in
	if filter_id == "night":
		return s.lighting_mode == "night" or _has_tag_ci(s.tags, "night")
	if filter_id == "siren":
		if _has_tag_ci(s.tags, "siren"):
			return true
		return s.siren_mode != "off" and FleetPresets.fleet_has_emergency_vehicles(
			s.fleet_id,
			s.custom_fleet_slots
		)
	return _has_tag_ci(s.tags, filter_id)


static func _has_tag_ci(tags: Array[String], needle: String) -> bool:
	var target := needle.to_lower()
	for t in tags:
		if t.to_lower() == target:
			return true
	return false


func _build_layout() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.03, 0.05, 0.10, 0.96)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 96)
	outer_margin.add_theme_constant_override("margin_right", 96)
	outer_margin.add_theme_constant_override("margin_top", 48)
	outer_margin.add_theme_constant_override("margin_bottom", 48)
	add_child(outer_margin)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 20)
	outer_margin.add_child(main_vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 20)
	main_vbox.add_child(header)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 4)
	header.add_child(title_box)

	var title_lbl := Label.new()
	title_lbl.text = "Scenes"
	title_lbl.add_theme_font_size_override("font_size", 42)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	title_box.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "Tap or D-pad to browse · Select to launch · Back to return"
	sub_lbl.add_theme_font_size_override("font_size", 19)
	sub_lbl.add_theme_color_override("font_color", Color(0.64, 0.74, 0.86))
	title_box.add_child(sub_lbl)

	_mix_btn = _build_mix_button()
	header.add_child(_mix_btn)

	_close_btn = _build_close_button()
	header.add_child(_close_btn)

	_filter_row = HBoxContainer.new()
	_filter_row.add_theme_constant_override("separation", 12)
	main_vbox.add_child(_filter_row)

	_empty_lbl = Label.new()
	_empty_lbl.text = "No scenes match this filter."
	_empty_lbl.visible = false
	_empty_lbl.add_theme_font_size_override("font_size", 24)
	_empty_lbl.add_theme_color_override("font_color", Color(0.68, 0.76, 0.88))
	main_vbox.add_child(_empty_lbl)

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


func _rebuild_filter_chips() -> void:
	for btn in _filter_buttons:
		if is_instance_valid(btn):
			btn.queue_free()
	_filter_buttons.clear()
	_filter_ids.clear()

	var has_custom := false
	for s in _all_scenes:
		if s != null and not s.built_in:
			has_custom = true
			break

	var filters: Array[Dictionary] = BASE_FILTERS.duplicate()
	if has_custom:
		filters.append({"id": "custom", "label": "Custom"})

	for entry in filters:
		var fid := str(entry["id"])
		var label := str(entry["label"])
		var chip := _make_filter_chip(fid, label)
		_filter_row.add_child(chip)
		_filter_buttons.append(chip)
		_filter_ids.append(fid)

	_refresh_filter_styles()


func _make_filter_chip(filter_id: String, label: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.custom_minimum_size = Vector2(118.0, 48.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 19)
	btn.pressed.connect(func() -> void:
		set_filter(filter_id)
	)
	return btn


func _refresh_filter_styles() -> void:
	for i in range(_filter_buttons.size()):
		var btn := _filter_buttons[i]
		var is_selected: bool = i < _filter_ids.size() and _filter_ids[i] == _active_filter_id

		var normal := StyleBoxFlat.new()
		normal.bg_color = Color(0.14, 0.42, 0.62, 0.96) if is_selected else Color(0.09, 0.14, 0.23, 0.92)
		normal.border_color = Color(0.32, 0.82, 1.0, 0.96) if is_selected else Color(0.24, 0.34, 0.50, 0.78)
		normal.set_border_width_all(2)
		normal.set_corner_radius_all(12)

		var focused := StyleBoxFlat.new()
		focused.bg_color = Color(0.18, 0.50, 0.74, 1.0) if is_selected else Color(0.14, 0.24, 0.38, 1.0)
		focused.border_color = Color(0.22, 0.78, 0.98, 1.0)
		focused.set_border_width_all(4)
		focused.set_corner_radius_all(12)

		btn.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0) if is_selected else Color(0.78, 0.85, 0.94))
		btn.add_theme_stylebox_override("normal", normal)
		btn.add_theme_stylebox_override("hover", focused)
		btn.add_theme_stylebox_override("focus", focused)
		btn.add_theme_stylebox_override("pressed", focused)


func _rebuild_cards_grid() -> void:
	for card in _cards:
		if is_instance_valid(card):
			card.queue_free()
	_cards.clear()

	for s in _all_scenes:
		if not scene_matches_filter(s, _active_filter_id):
			continue
		var card := SceneCard.new(s, _cards.size(), s.id == _active_scene_id)
		card.card_selected.connect(_on_card_selected)
		card.focus_entered.connect(_on_card_focus_entered.bind(_cards.size()))
		_grid.add_child(card)
		_cards.append(card)

	if _empty_lbl != null:
		_empty_lbl.visible = _cards.is_empty()

	_wire_focus_neighbors()
	_focused_index = 0 if not _cards.is_empty() else -1


func _build_mix_button() -> Button:
	var btn := Button.new()
	btn.text = "Surprise Mix"
	btn.custom_minimum_size = Vector2(230.0, 58.0)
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
	btn.custom_minimum_size = Vector2(210.0, 58.0)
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
	var fn: int = _filter_buttons.size()
	var mix_path := _mix_btn.get_path() if (_mix_btn != null and _mix_btn.is_inside_tree()) else NodePath("")
	var close_path := _close_btn.get_path() if (_close_btn != null and _close_btn.is_inside_tree()) else NodePath("")
	var first_card_path := _cards[0].get_path() if (n > 0 and _cards[0].is_inside_tree()) else NodePath("")
	var first_filter_path := _filter_buttons[0].get_path() if (fn > 0 and _filter_buttons[0].is_inside_tree()) else NodePath("")

	if _mix_btn != null and _close_btn != null and _mix_btn.is_inside_tree() and _close_btn.is_inside_tree():
		_mix_btn.focus_neighbor_right = close_path
		_close_btn.focus_neighbor_left = mix_path
		_mix_btn.focus_neighbor_bottom = first_filter_path if not first_filter_path.is_empty() else first_card_path
		_close_btn.focus_neighbor_bottom = first_filter_path if not first_filter_path.is_empty() else first_card_path

	for fi in range(fn):
		var fbtn := _filter_buttons[fi]
		if not fbtn.is_inside_tree():
			continue
		fbtn.focus_neighbor_left = _filter_buttons[maxi(0, fi - 1)].get_path()
		fbtn.focus_neighbor_right = _filter_buttons[mini(fn - 1, fi + 1)].get_path()
		fbtn.focus_neighbor_top = mix_path if (fi < fn - 1 and not mix_path.is_empty()) else close_path
		fbtn.focus_neighbor_bottom = first_card_path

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
			elif not first_filter_path.is_empty():
				card.focus_neighbor_top = first_filter_path
			elif not mix_path.is_empty() and col < GRID_COLUMNS - 1:
				card.focus_neighbor_top = mix_path
			elif not close_path.is_empty():
				card.focus_neighbor_top = close_path


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_focus_neighbors()


func _on_card_focus_entered(idx: int) -> void:
	_focused_index = idx


func _on_card_selected(scene: SceneTypes.SceneData) -> void:
	close()
	scene_chosen.emit(scene)


func _on_mix_pressed() -> void:
	close()
	mix_combo_requested.emit()
