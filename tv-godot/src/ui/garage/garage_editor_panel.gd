class_name GarageEditorPanel extends Control
## Right-side Bright Playful Toybox garage drawer (~430px logical width) leaving
## the 3D turntable car clearly visible on the left. Provides 3 tabs:
## 1) Body & Paint, 2) Wheels & Gear (with showroom view controls), 3) AI Role.

signal slot_edited(slot_dict: Dictionary)
signal view_edited(view_patch: Dictionary)
signal siren_test_requested()

const PANEL_WIDTH: float = 430.0
const TAB_BODY: String = "body"
const TAB_GEAR: String = "gear"
const TAB_ROLE: String = "role"

const TAB_SPECS: Array[Dictionary] = [
	{"id": "body", "label": "Body & Paint", "color": ToyboxTheme.ACCENT_TANGERINE},
	{"id": "gear", "label": "Wheels & Gear", "color": ToyboxTheme.ACCENT_SKY},
	{"id": "role", "label": "AI Role", "color": ToyboxTheme.ACCENT_GRAPE},
]

const CAMERA_PRESET_SPECS: Array[Dictionary] = [
	{"id": "three-quarter", "label": "3/4"},
	{"id": "side", "label": "Side"},
	{"id": "top", "label": "Top"},
	{"id": "rear", "label": "Rear"},
]

var _catalog: SceneCatalogLoader.SceneCatalogData = null
var _slot: Dictionary = {}
var _slot_index: int = 0
var _view_state: Dictionary = {}
var _active_tab: String = TAB_BODY
var _suppress_events: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _slot_num_label: Label = null
var _name_edit: LineEdit = null
var _driver_chip: ToyboxWidgets.ToyChip = null
var _roll_look_btn: ToyboxWidgets.ToyButton = null

var _tab_chips: Dictionary = {}
var _tab_row_controls: Array[Control] = []
var _body_scroll: ScrollContainer = null
var _gear_scroll: ScrollContainer = null
var _role_scroll: ScrollContainer = null

# Body & Paint controls
var _racer_grid: GridContainer = null
var _specialty_grid: GridContainer = null
var _chassis_buttons: Dictionary = {}
var _chassis_focus_list: Array[Control] = []
var _paint_swatches_row: HFlowContainer = null
var _paint_swatch_btns: Dictionary = {}
var _paint_picker: ColorPickerButton = null
var _accent_swatches_row: HFlowContainer = null
var _accent_swatch_btns: Dictionary = {}
var _accent_picker: ColorPickerButton = null
var _livery_flow: HFlowContainer = null
var _livery_chips: Dictionary = {}

# Wheels & Gear + Showroom View controls
var _wheels_grid: GridContainer = null
var _wheel_chips: Dictionary = {}
var _wheel_size_grid: GridContainer = null
var _wheel_size_chips: Dictionary = {}
var _gear_flow: HFlowContainer = null
var _gear_chips: Dictionary = {}
var _test_siren_btn: ToyboxWidgets.ToyButton = null
var _day_chip: ToyboxWidgets.ToyChip = null
var _night_chip: ToyboxWidgets.ToyChip = null
var _lights_toggle: ToyboxWidgets.ToyToggleRow = null
var _spin_toggle: ToyboxWidgets.ToyToggleRow = null
var _cam_preset_chips: Dictionary = {}

# AI Role controls
var _role_list: VBoxContainer = null
var _role_buttons: Dictionary = {}

# Per-attribute Lock / Random Each Race chips keyed by randomFields name
var _field_lock_chips: Dictionary = {}


func _init() -> void:
	name = "GarageEditorPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_rng.randomize()
	_catalog = SceneCatalogLoader.load_catalog()
	ToyboxTheme.apply_to_control(self)
	_build_ui()
	_populate_catalog_controls()
	select_tab(TAB_BODY)


func set_slot(
	slot_dict: Dictionary,
	slot_index: int,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> void:
	if catalog != null and catalog != _catalog:
		_catalog = catalog
		_populate_catalog_controls()
	elif _catalog == null:
		_catalog = SceneCatalogLoader.load_catalog()
		_populate_catalog_controls()

	_slot = slot_dict.duplicate(true)
	_slot_index = maxi(0, slot_index)
	_refresh_slot_ui()


func set_view_state(view_state: Dictionary) -> void:
	_view_state = view_state.duplicate(true)
	_refresh_view_ui()


func select_tab(tab_id: String) -> void:
	var target := tab_id if _tab_chips.has(tab_id) else TAB_BODY
	_active_tab = target
	for tid in _tab_chips.keys():
		var chip := _tab_chips[tid] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(tid) == target)

	if _body_scroll != null:
		_body_scroll.visible = (target == TAB_BODY)
	if _gear_scroll != null:
		_gear_scroll.visible = (target == TAB_GEAR)
	if _role_scroll != null:
		_role_scroll.visible = (target == TAB_ROLE)
	_wire_focus()


func get_primary_focus_control() -> Control:
	if _roll_look_btn != null and _roll_look_btn.visible:
		return _roll_look_btn
	if not _tab_row_controls.is_empty():
		return _tab_row_controls[0]
	return _name_edit


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 22, 3, 6)
	)
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	root.add_child(_build_header())
	root.add_child(_build_tab_bar())
	root.add_child(_make_divider())

	var tab_stack := Control.new()
	tab_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(tab_stack)

	_body_scroll = _make_tab_scroll()
	tab_stack.add_child(_body_scroll)
	_build_body_tab(_body_scroll)

	_gear_scroll = _make_tab_scroll()
	tab_stack.add_child(_gear_scroll)
	_build_gear_tab(_gear_scroll)

	_role_scroll = _make_tab_scroll()
	tab_stack.add_child(_role_scroll)
	_build_role_tab(_role_scroll)


func _build_header() -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	box.add_child(name_row)

	_slot_num_label = Label.new()
	_slot_num_label.text = "#1"
	_slot_num_label.custom_minimum_size = Vector2(30.0, 0.0)
	_slot_num_label.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	_slot_num_label.add_theme_font_size_override("font_size", 18)
	_slot_num_label.add_theme_color_override("font_color", ToyboxTheme.ACCENT_TANGERINE)
	name_row.add_child(_slot_num_label)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Car name"
	_name_edit.max_length = 32
	_name_edit.custom_minimum_size = Vector2(0.0, 40.0)
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(_on_name_changed)
	name_row.add_child(_name_edit)

	_driver_chip = ToyboxWidgets.ToyChip.make("Driver", ToyboxTheme.ACCENT_SUN)
	_driver_chip.custom_minimum_size = Vector2(88.0, 40.0)
	_driver_chip.add_theme_font_size_override("font_size", 13)
	var star_tex := ToyboxTheme.get_icon("star")
	if star_tex != null:
		_driver_chip.icon = star_tex
		_driver_chip.expand_icon = true
	_driver_chip.toggled.connect(_on_driver_toggled)
	name_row.add_child(_driver_chip)

	var roll_row := HBoxContainer.new()
	roll_row.add_theme_constant_override("separation", 8)
	box.add_child(roll_row)

	var hint_lbl := Label.new()
	hint_lbl.text = "Saved directly to this car slot"
	hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	hint_lbl.add_theme_font_size_override("font_size", 13)
	hint_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	roll_row.add_child(hint_lbl)

	_roll_look_btn = ToyboxWidgets.ToyButton.make("Roll Unlocked", ToyboxTheme.ACCENT_TANGERINE, "dice", Color.WHITE, 38.0)
	_roll_look_btn.custom_minimum_size = Vector2(150.0, 38.0)
	_roll_look_btn.add_theme_font_size_override("font_size", 14)
	_roll_look_btn.pressed.connect(_on_roll_look_pressed)
	roll_row.add_child(_roll_look_btn)

	return box


func _build_tab_bar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_tab_chips.clear()
	_tab_row_controls.clear()

	for spec in TAB_SPECS:
		var tid := str(spec["id"])
		var chip := ToyboxWidgets.ToyChip.make(str(spec["label"]), spec["color"])
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0.0, 40.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.pressed.connect(func() -> void:
			select_tab(tid)
		)
		row.add_child(chip)
		_tab_chips[tid] = chip
		_tab_row_controls.append(chip)

	return row


func _make_tab_scroll() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	return sc


func _build_body_tab(scroll: ScrollContainer) -> void:
	var vbox := _make_tab_vbox()
	scroll.add_child(vbox)

	vbox.add_child(_make_lockable_section_header("Chassis · Racers", "chassis"))
	_racer_grid = GridContainer.new()
	_racer_grid.columns = 3
	_racer_grid.add_theme_constant_override("h_separation", 6)
	_racer_grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(_racer_grid)

	vbox.add_child(_make_section_label("Specialty"))
	_specialty_grid = GridContainer.new()
	_specialty_grid.columns = 3
	_specialty_grid.add_theme_constant_override("h_separation", 6)
	_specialty_grid.add_theme_constant_override("v_separation", 6)
	vbox.add_child(_specialty_grid)

	vbox.add_child(_make_lockable_section_header("Body Paint", "paint"))
	_paint_swatches_row = _make_flow()
	vbox.add_child(_paint_swatches_row)

	var paint_custom_row := HBoxContainer.new()
	paint_custom_row.add_theme_constant_override("separation", 8)
	paint_custom_row.add_child(_make_sub_label("Custom Paint"))
	_paint_picker = ColorPickerButton.new()
	_paint_picker.edit_alpha = false
	_paint_picker.custom_minimum_size = Vector2(96.0, 34.0)
	_paint_picker.color_changed.connect(_on_paint_picker_changed)
	paint_custom_row.add_child(_paint_picker)
	vbox.add_child(paint_custom_row)

	vbox.add_child(_make_lockable_section_header("Accent & Trim", "accent"))
	_accent_swatches_row = _make_flow()
	vbox.add_child(_accent_swatches_row)

	var accent_custom_row := HBoxContainer.new()
	accent_custom_row.add_theme_constant_override("separation", 8)
	accent_custom_row.add_child(_make_sub_label("Custom Accent"))
	_accent_picker = ColorPickerButton.new()
	_accent_picker.edit_alpha = false
	_accent_picker.custom_minimum_size = Vector2(96.0, 34.0)
	_accent_picker.color_changed.connect(_on_accent_picker_changed)
	accent_custom_row.add_child(_accent_picker)
	vbox.add_child(accent_custom_row)

	vbox.add_child(_make_lockable_section_header("Body Livery", "livery"))
	_livery_flow = _make_flow()
	vbox.add_child(_livery_flow)


func _build_gear_tab(scroll: ScrollContainer) -> void:
	var vbox := _make_tab_vbox()
	scroll.add_child(vbox)

	vbox.add_child(_make_lockable_section_header("Wheels", "wheels"))
	_wheels_grid = GridContainer.new()
	_wheels_grid.columns = 2
	_wheels_grid.add_theme_constant_override("h_separation", 8)
	_wheels_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(_wheels_grid)

	vbox.add_child(_make_lockable_section_header("Wheel Size", "wheelSize"))
	_wheel_size_grid = GridContainer.new()
	_wheel_size_grid.columns = 2
	_wheel_size_grid.add_theme_constant_override("h_separation", 8)
	_wheel_size_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(_wheel_size_grid)

	vbox.add_child(_make_lockable_section_header("Emergency Gear", "emergencyGear"))
	_gear_flow = _make_flow()
	vbox.add_child(_gear_flow)

	_test_siren_btn = ToyboxWidgets.ToyButton.make("Test Siren!", ToyboxTheme.ACCENT_RED, "siren", Color.WHITE, 46.0)
	_test_siren_btn.add_theme_stylebox_override("disabled", _make_disabled_style(16))
	_test_siren_btn.add_theme_color_override("font_disabled_color", ToyboxTheme.INK_MUTED)
	_test_siren_btn.add_theme_color_override("icon_disabled_color", ToyboxTheme.INK_MUTED)
	_test_siren_btn.pressed.connect(func() -> void:
		siren_test_requested.emit()
	)
	vbox.add_child(_test_siren_btn)

	vbox.add_child(_make_divider())
	vbox.add_child(_make_section_label("Showroom Lighting"))
	var light_row := HBoxContainer.new()
	light_row.add_theme_constant_override("separation", 8)
	_day_chip = ToyboxWidgets.ToyChip.make("Day", ToyboxTheme.ACCENT_SUN)
	_day_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_day_chip.pressed.connect(func() -> void:
		_emit_view_patch({"lightingMode": "day"})
	)
	light_row.add_child(_day_chip)

	_night_chip = ToyboxWidgets.ToyChip.make("Night", ToyboxTheme.ACCENT_GRAPE)
	_night_chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_night_chip.pressed.connect(func() -> void:
		_emit_view_patch({"lightingMode": "night"})
	)
	light_row.add_child(_night_chip)
	vbox.add_child(light_row)

	_lights_toggle = ToyboxWidgets.ToyToggleRow.new("Lights On", true)
	_lights_toggle.custom_minimum_size = Vector2(0.0, 42.0)
	_lights_toggle.title_label.add_theme_font_size_override("font_size", 15)
	_lights_toggle.toggled.connect(func(on: bool) -> void:
		_emit_view_patch({"lightsActive": on})
	)
	vbox.add_child(_lights_toggle)

	_spin_toggle = ToyboxWidgets.ToyToggleRow.new("Auto-Spin", true)
	_spin_toggle.custom_minimum_size = Vector2(0.0, 42.0)
	_spin_toggle.title_label.add_theme_font_size_override("font_size", 15)
	_spin_toggle.toggled.connect(func(on: bool) -> void:
		_emit_view_patch({"autoSpin": on})
	)
	vbox.add_child(_spin_toggle)

	vbox.add_child(_make_section_label("Camera Preset"))
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 6)
	_cam_preset_chips.clear()
	for spec in CAMERA_PRESET_SPECS:
		var cid := str(spec["id"])
		var chip := ToyboxWidgets.ToyChip.make(str(spec["label"]), ToyboxTheme.ACCENT_SKY)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.pressed.connect(func() -> void:
			_emit_view_patch({"cameraPreset": cid})
		)
		cam_row.add_child(chip)
		_cam_preset_chips[cid] = chip
	vbox.add_child(cam_row)


func _build_role_tab(scroll: ScrollContainer) -> void:
	var vbox := _make_tab_vbox()
	scroll.add_child(vbox)

	vbox.add_child(_make_lockable_section_header("Preferred AI Role", "preferredRole"))
	var note := Label.new()
	note.text = "Pick how this car drives under AI control, or leave on Auto to follow event rules."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vbox.add_child(note)

	_role_list = VBoxContainer.new()
	_role_list.add_theme_constant_override("separation", 8)
	vbox.add_child(_role_list)


# ---------------------------------------------------------------------------
# Catalog Population
# ---------------------------------------------------------------------------

func _populate_catalog_controls() -> void:
	if _catalog == null:
		return
	_populate_chassis_grids()
	_populate_palette_swatches(_paint_swatches_row, _paint_swatch_btns, _catalog.car_options.paint_palette, true)
	_populate_palette_swatches(_accent_swatches_row, _accent_swatch_btns, _catalog.car_options.accent_palette, false)
	_populate_livery_chips()
	_populate_wheel_chips()
	_populate_wheel_size_chips()
	_populate_emergency_gear_chips()
	_populate_role_cards()
	_wire_focus()


func _populate_chassis_grids() -> void:
	_clear_children(_racer_grid)
	_clear_children(_specialty_grid)
	_chassis_buttons.clear()
	_chassis_focus_list.clear()

	for ch in _catalog.chassis:
		if ch == null:
			continue
		var is_racer := ch.category == "racer" or ("racer" in ch.tags)
		var target_grid := _racer_grid if is_racer else _specialty_grid
		var btn := _make_chassis_button(ch)
		target_grid.add_child(btn)
		_chassis_buttons[ch.id] = btn
		_chassis_focus_list.append(btn)


func _make_chassis_button(ch: SceneCatalogLoader.ChassisMeta) -> Button:
	var btn := Button.new()
	btn.flat = true
	btn.toggle_mode = true
	btn.custom_minimum_size = Vector2(0.0, 52.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(12))

	var card := PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.BORDER_INK, 12, 2, 2))
	btn.add_child(card)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 6)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	card.add_child(margin)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 1)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vb)

	var title := Label.new()
	title.name = "Title"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.text = ch.short_label if not ch.short_label.is_empty() else ch.name
	title.clip_text = true
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	vb.add_child(title)

	var sub := Label.new()
	sub.name = "Sub"
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.text = ch.note
	sub.clip_text = true
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	sub.add_theme_font_size_override("font_size", 10)
	sub.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vb.add_child(sub)

	var ch_id := ch.id
	btn.pressed.connect(func() -> void:
		_on_chassis_selected(ch_id)
	)
	return btn


func _populate_palette_swatches(
	container: HFlowContainer,
	store: Dictionary,
	palette: Array[Dictionary],
	is_paint: bool
) -> void:
	_clear_children(container)
	store.clear()

	for sw in palette:
		var hex := str(sw.get("hex", "#FFFFFF")).to_upper()
		var sw_name := str(sw.get("name", hex))
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(38.0, 38.0)
		ToyboxWidgets.ToyTooltip.attach(btn, sw_name)
		btn.add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(10))
		btn.add_theme_stylebox_override("normal", _make_swatch_style(Color.from_string(hex, Color.WHITE), false))
		btn.add_theme_stylebox_override("hover", _make_swatch_style(Color.from_string(hex, Color.WHITE), true))
		btn.add_theme_stylebox_override("pressed", _make_swatch_style(Color.from_string(hex, Color.WHITE), true))
		var picked_hex := hex
		btn.pressed.connect(func() -> void:
			if is_paint:
				_update_slot_field("paintHex", picked_hex)
			else:
				_update_slot_field("accentHex", picked_hex)
		)
		container.add_child(btn)
		store[hex] = btn


func _populate_livery_chips() -> void:
	_clear_children(_livery_flow)
	_livery_chips.clear()
	for lv in _catalog.car_options.liveries:
		if lv == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(lv.label, ToyboxTheme.ACCENT_TANGERINE)
		chip.custom_minimum_size = Vector2(78.0, 36.0)
		chip.add_theme_font_size_override("font_size", 13)
		var lv_id := lv.id
		chip.pressed.connect(func() -> void:
			_update_slot_field("livery", lv_id)
		)
		_livery_flow.add_child(chip)
		_livery_chips[lv_id] = chip


func _populate_wheel_chips() -> void:
	_clear_children(_wheels_grid)
	_wheel_chips.clear()
	for wh in _catalog.car_options.wheels:
		if wh == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(wh.label, ToyboxTheme.ACCENT_SKY)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0.0, 42.0)
		chip.add_theme_font_size_override("font_size", 14)
		var wh_id := wh.id
		chip.pressed.connect(func() -> void:
			_update_slot_field("wheels", wh_id)
		)
		_wheels_grid.add_child(chip)
		_wheel_chips[wh_id] = chip


func _populate_wheel_size_chips() -> void:
	_clear_children(_wheel_size_grid)
	_wheel_size_chips.clear()
	for ws in _catalog.car_options.wheel_sizes:
		if ws == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(ws.label, ToyboxTheme.ACCENT_SKY)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size = Vector2(0.0, 40.0)
		chip.add_theme_font_size_override("font_size", 14)
		var ws_id := ws.id
		chip.pressed.connect(func() -> void:
			_on_wheel_size_selected(ws_id)
		)
		_wheel_size_grid.add_child(chip)
		_wheel_size_chips[ws_id] = chip


func _populate_emergency_gear_chips() -> void:
	_clear_children(_gear_flow)
	_gear_chips.clear()
	for eg in _catalog.car_options.emergency_gear:
		if eg == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(eg.label, ToyboxTheme.ACCENT_RED)
		chip.custom_minimum_size = Vector2(88.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		var eg_id := eg.id
		chip.pressed.connect(func() -> void:
			_update_slot_field("emergencyGear", eg_id)
		)
		_gear_flow.add_child(chip)
		_gear_chips[eg_id] = chip


func _populate_role_cards() -> void:
	_clear_children(_role_list)
	_role_buttons.clear()
	for role in _catalog.ai_roles:
		if role == null:
			continue
		var card_btn := _make_role_card_button(role)
		_role_list.add_child(card_btn)
		_role_buttons[role.id] = card_btn


func _make_role_card_button(role: SceneCatalogLoader.AiRoleMeta) -> Button:
	var btn := Button.new()
	btn.flat = true
	btn.toggle_mode = true
	btn.custom_minimum_size = Vector2(0.0, 62.0)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(14))

	var card := PanelContainer.new()
	card.name = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.BORDER_INK, 14, 2, 2))
	btn.add_child(card)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	row.add_child(vb)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 6)
	vb.add_child(title_row)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = role.label
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	title_row.add_child(lbl)

	if role.id == "auto":
		var badge := Label.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.text = "DEFAULT"
		badge.add_theme_font_override("font", ToyboxTheme.get_font_bold())
		badge.add_theme_font_size_override("font_size", 10)
		badge.add_theme_color_override("font_color", ToyboxTheme.ACCENT_GRAPE)
		title_row.add_child(badge)

	var desc := Label.new()
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc.text = role.description
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vb.add_child(desc)

	var indicator := Label.new()
	indicator.name = "CheckMark"
	indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	indicator.text = "✓"
	indicator.visible = false
	indicator.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	indicator.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	indicator.add_theme_font_size_override("font_size", 18)
	indicator.add_theme_color_override("font_color", ToyboxTheme.ACCENT_GRAPE)
	row.add_child(indicator)

	var role_id := role.id
	btn.pressed.connect(func() -> void:
		_on_role_selected(role_id)
	)
	return btn


# ---------------------------------------------------------------------------
# UI Sync
# ---------------------------------------------------------------------------

func _refresh_slot_ui() -> void:
	_suppress_events = true

	var ch_id := str(_slot.get("chassis", "twin-mill"))
	var ch_meta := _catalog.get_chassis(ch_id) if _catalog != null else null
	var ch_name := ch_meta.name if ch_meta != null else ch_id
	var cur_name := str(_slot.get("name", ""))
	var paint_hex := str(_slot.get("paintHex", _slot.get("paint_hex", "#0E72ED"))).to_upper()
	var accent_hex := str(_slot.get("accentHex", _slot.get("accent_hex", "#FFFFFF"))).to_upper()
	var livery_id := str(_slot.get("livery", "clean"))
	var wheels_id := str(_slot.get("wheels", "chrome-5spoke"))
	var wheel_size_id := _catalog.resolve_wheel_size_id(str(_slot.get("wheelSize", _slot.get("wheel_size", "stock")))) if _catalog != null else "stock"
	var gear_id := str(_slot.get("emergencyGear", _slot.get("emergency_gear", "none")))
	var role_id := _catalog.resolve_ai_role_id(str(_slot.get("preferredRole", _slot.get("preferred_role", "auto")))) if _catalog != null else "auto"
	var is_driver := bool(_slot.get("isDriver", _slot.get("is_driver", false)))

	if _slot_num_label != null:
		_slot_num_label.text = "#%d" % (_slot_index + 1)
	if _name_edit != null:
		_name_edit.placeholder_text = ch_name
		if _name_edit.text != cur_name:
			_name_edit.text = cur_name
	if _driver_chip != null:
		_driver_chip.set_active(is_driver)

	for id_key in _chassis_buttons.keys():
		var btn := _chassis_buttons[id_key] as Button
		_style_chassis_button(btn, str(id_key) == ch_id)

	_sync_swatch_selection(_paint_swatch_btns, paint_hex)
	_sync_swatch_selection(_accent_swatch_btns, accent_hex)

	if _paint_picker != null:
		var pc := Color.from_string(paint_hex, ToyboxTheme.ACCENT_SKY)
		if not _paint_picker.color.is_equal_approx(pc):
			_paint_picker.color = pc
	if _accent_picker != null:
		var ac := Color.from_string(accent_hex, Color.WHITE)
		if not _accent_picker.color.is_equal_approx(ac):
			_accent_picker.color = ac

	_sync_chip_map(_livery_chips, livery_id)
	_sync_chip_map(_wheel_chips, wheels_id)
	_sync_chip_map(_wheel_size_chips, wheel_size_id)
	_sync_chip_map(_gear_chips, gear_id)

	if _test_siren_btn != null:
		var gear_meta := _catalog.get_emergency_gear(gear_id) if (_catalog != null and _catalog.has_emergency_gear(gear_id)) else null
		var has_siren := gear_meta != null and not gear_meta.siren_kind.is_empty() and gear_meta.siren_kind != "none"
		_test_siren_btn.disabled = not has_siren

	for rid in _role_buttons.keys():
		var rbtn := _role_buttons[rid] as Button
		_style_role_card(rbtn, str(rid) == role_id)

	_refresh_field_lock_chips()

	_suppress_events = false


func _refresh_view_ui() -> void:
	_suppress_events = true

	var lighting := str(_view_state.get("lightingMode", "day"))
	var auto_spin := bool(_view_state.get("autoSpin", true))
	var lights_on := bool(_view_state.get("lightsActive", true))
	var cam_preset := str(_view_state.get("cameraPreset", "three-quarter"))

	if _day_chip != null:
		_day_chip.set_active(lighting != "night")
	if _night_chip != null:
		_night_chip.set_active(lighting == "night")
	if _lights_toggle != null:
		_lights_toggle.set_pressed_silent(lights_on)
	if _spin_toggle != null:
		_spin_toggle.set_pressed_silent(auto_spin)
	_sync_chip_map(_cam_preset_chips, cam_preset)

	_suppress_events = false


func _style_chassis_button(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.set_pressed_no_signal(active)
	var card := btn.get_node_or_null("Card") as PanelContainer
	if card != null:
		var bg := ToyboxTheme.ACCENT_TANGERINE if active else Color.WHITE
		var border := ToyboxTheme.BORDER_INK if active else Color(ToyboxTheme.BORDER_INK, 0.55)
		card.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(bg, border, 12, 3 if active else 2, 3 if active else 2))
		var title := card.find_child("Title", true, false) as Label
		var sub := card.find_child("Sub", true, false) as Label
		if title != null:
			title.add_theme_color_override("font_color", Color.WHITE if active else ToyboxTheme.INK_DARK)
		if sub != null:
			sub.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.88) if active else ToyboxTheme.INK_MUTED)


func _style_role_card(btn: Button, active: bool) -> void:
	if btn == null:
		return
	btn.set_pressed_no_signal(active)
	var card := btn.get_node_or_null("Card") as PanelContainer
	if card != null:
		var bg := ToyboxTheme.BG_SKY if active else Color.WHITE
		var border := ToyboxTheme.ACCENT_GRAPE if active else ToyboxTheme.BORDER_INK
		card.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(bg, border, 14, 3 if active else 2, 4 if active else 2))
		var check := card.find_child("CheckMark", true, false) as Label
		if check != null:
			check.visible = active


func _sync_swatch_selection(map: Dictionary, selected_hex: String) -> void:
	var target := selected_hex.to_upper()
	for hex_key in map.keys():
		var btn := map[hex_key] as Button
		if btn == null:
			continue
		var active := str(hex_key).to_upper() == target
		btn.add_theme_stylebox_override("normal", _make_swatch_style(Color.from_string(str(hex_key), Color.WHITE), active))


func _sync_chip_map(map: Dictionary, active_id: String) -> void:
	for k in map.keys():
		var chip := map[k] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(k) == active_id)


# ---------------------------------------------------------------------------
# Event Handlers
# ---------------------------------------------------------------------------

func _on_name_changed(new_text: String) -> void:
	if _suppress_events:
		return
	_slot["name"] = new_text
	slot_edited.emit(_slot.duplicate(true))


func _on_driver_toggled(is_on: bool) -> void:
	if _suppress_events:
		return
	_slot["isDriver"] = is_on
	slot_edited.emit(_slot.duplicate(true))


func _on_chassis_selected(ch_id: String) -> void:
	if _suppress_events:
		return
	_slot["chassis"] = ch_id
	_set_field_random_in_slot("chassis", false)
	if _catalog != null and _catalog.has_chassis(ch_id):
		var meta := _catalog.get_chassis(ch_id)
		var def_gear := str(meta.default_slot.get("emergencyGear", "none"))
		var cur_gear := str(_slot.get("emergencyGear", _slot.get("emergency_gear", "none")))
		if def_gear != "none" and cur_gear == "none":
			_slot["emergencyGear"] = def_gear
	_refresh_slot_ui()
	slot_edited.emit(_slot.duplicate(true))


func _on_paint_picker_changed(color: Color) -> void:
	if _suppress_events:
		return
	_update_slot_field("paintHex", _color_to_hex(color))


func _on_accent_picker_changed(color: Color) -> void:
	if _suppress_events:
		return
	_update_slot_field("accentHex", _color_to_hex(color))


func _on_wheel_size_selected(ws_id: String) -> void:
	if _suppress_events:
		return
	if ws_id == "stock":
		_slot.erase("wheelSize")
		_slot.erase("wheel_size")
	else:
		_slot["wheelSize"] = ws_id
		_slot.erase("wheel_size")
	_set_field_random_in_slot("wheelSize", false)
	_refresh_slot_ui()
	slot_edited.emit(_slot.duplicate(true))


func _on_role_selected(role_id: String) -> void:
	if _suppress_events:
		return
	if role_id == "auto":
		_slot.erase("preferredRole")
		_slot.erase("preferred_role")
	else:
		_slot["preferredRole"] = role_id
	_set_field_random_in_slot("preferredRole", false)
	_refresh_slot_ui()
	slot_edited.emit(_slot.duplicate(true))


func _on_roll_look_pressed() -> void:
	if _catalog == null or _catalog.chassis.is_empty():
		return
	var rand_fields := _get_random_fields_from_slot()
	var roll_all := rand_fields.is_empty()

	var ch: SceneCatalogLoader.ChassisMeta = _catalog.get_chassis(str(_slot.get("chassis", "twin-mill")))
	if roll_all or ("chassis" in rand_fields):
		ch = _catalog.chassis[_rng.randi_range(0, _catalog.chassis.size() - 1)]
		_slot["chassis"] = ch.id
	if ch == null:
		ch = _catalog.chassis[0]

	var is_emergency := "emergency" in ch.tags
	if roll_all or ("paint" in rand_fields):
		_slot["paintHex"] = _pick_palette_hex(_catalog.car_options.paint_palette, str(ch.default_slot.get("paintHex", "#0E72ED")))
	if roll_all or ("accent" in rand_fields):
		_slot["accentHex"] = _pick_palette_hex(_catalog.car_options.accent_palette, str(ch.default_slot.get("accentHex", "#FFFFFF")))
	if roll_all or ("livery" in rand_fields):
		var livery_id := str(ch.default_slot.get("livery", "clean"))
		if not is_emergency and not _catalog.car_options.liveries.is_empty():
			livery_id = _catalog.car_options.liveries[_rng.randi_range(0, _catalog.car_options.liveries.size() - 1)].id
		_slot["livery"] = livery_id
	if roll_all or ("wheels" in rand_fields):
		var wheel_id := str(ch.default_slot.get("wheels", "chrome-5spoke"))
		if not _catalog.car_options.wheels.is_empty():
			wheel_id = _catalog.car_options.wheels[_rng.randi_range(0, _catalog.car_options.wheels.size() - 1)].id
		_slot["wheels"] = wheel_id
	if roll_all or ("wheelSize" in rand_fields):
		var wheel_size_id := _catalog.resolve_wheel_size_id(str(ch.default_slot.get("wheelSize", "stock")))
		if not roll_all and not _catalog.car_options.wheel_sizes.is_empty():
			wheel_size_id = _catalog.car_options.wheel_sizes[_rng.randi_range(0, _catalog.car_options.wheel_sizes.size() - 1)].id
		if wheel_size_id == "stock":
			_slot.erase("wheelSize")
			_slot.erase("wheel_size")
		else:
			_slot["wheelSize"] = wheel_size_id
			_slot.erase("wheel_size")
	if roll_all or ("emergencyGear" in rand_fields):
		var gear_id := str(ch.default_slot.get("emergencyGear", "none")) if is_emergency else "none"
		if not roll_all and not _catalog.car_options.emergency_gear.is_empty():
			gear_id = _catalog.car_options.emergency_gear[_rng.randi_range(0, _catalog.car_options.emergency_gear.size() - 1)].id
		_slot["emergencyGear"] = gear_id
	if not roll_all and ("preferredRole" in rand_fields):
		var role_pool: Array[String] = []
		for r in _catalog.ai_roles:
			if r != null and r.id != "auto":
				role_pool.append(r.id)
		if not role_pool.is_empty():
			_slot["preferredRole"] = role_pool[_rng.randi_range(0, role_pool.size() - 1)]

	if (roll_all or ("chassis" in rand_fields)) and str(_slot.get("name", "")).strip_edges().is_empty():
		var def_name := str(ch.default_slot.get("name", ch.name)).strip_edges()
		if not def_name.is_empty():
			_slot["name"] = def_name
	_refresh_slot_ui()
	slot_edited.emit(_slot.duplicate(true))


func _update_slot_field(key: String, value: Variant) -> void:
	if _suppress_events:
		return
	_slot[key] = value
	var rf_key := _slot_key_to_random_field(key)
	if not rf_key.is_empty():
		_set_field_random_in_slot(rf_key, false)
	_refresh_slot_ui()
	slot_edited.emit(_slot.duplicate(true))


func _make_lockable_section_header(title_text: String, field_name: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	var lbl := _make_section_label(title_text)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var chip := ToyboxWidgets.ToyChip.make("Locked", ToyboxTheme.ACCENT_GRAPE)
	chip.custom_minimum_size = Vector2(118.0, 26.0)
	chip.add_theme_font_size_override("font_size", 11)
	var fname := field_name
	chip.pressed.connect(func() -> void:
		_on_field_random_toggled(fname)
	)
	ToyboxWidgets.ToyTooltip.attach(chip, "Toggle whether this trait stays locked or rolls fresh each race")
	row.add_child(chip)
	_field_lock_chips[fname] = chip
	return row


func _on_field_random_toggled(field_name: String) -> void:
	if _suppress_events:
		return
	var cur_rand := field_name in _get_random_fields_from_slot()
	_set_field_random_in_slot(field_name, not cur_rand)
	_refresh_slot_ui()
	slot_edited.emit(_slot.duplicate(true))


func _refresh_field_lock_chips() -> void:
	var rand_fields := _get_random_fields_from_slot()
	for fname in _field_lock_chips.keys():
		var chip := _field_lock_chips[fname] as ToyboxWidgets.ToyChip
		if chip == null:
			continue
		var is_rand := str(fname) in rand_fields
		chip.set_active(is_rand)
		chip.text = "Random Race" if is_rand else "Locked"
	if _roll_look_btn != null:
		_roll_look_btn.text = "Roll Unlocked" if not rand_fields.is_empty() else "Roll All"


func _get_random_fields_from_slot() -> Array[String]:
	var out: Array[String] = []
	var raw: Variant = _slot.get("randomFields", _slot.get("random_fields", []))
	if raw is Array or raw is PackedStringArray:
		for item in raw:
			var s := str(item).strip_edges()
			if s in SceneTypes.CustomFleetSlotData.VALID_RANDOM_FIELDS and not (s in out):
				out.append(s)
	return out


func _set_field_random_in_slot(field_name: String, is_rand: bool) -> void:
	var cur := _get_random_fields_from_slot()
	var idx := cur.find(field_name)
	if is_rand and idx < 0:
		cur.append(field_name)
	elif not is_rand and idx >= 0:
		cur.remove_at(idx)
	_slot.erase("random_fields")
	if cur.is_empty():
		_slot.erase("randomFields")
	else:
		_slot["randomFields"] = cur


static func _slot_key_to_random_field(key: String) -> String:
	match key:
		"chassis":
			return "chassis"
		"paintHex", "paint_hex":
			return "paint"
		"accentHex", "accent_hex":
			return "accent"
		"livery":
			return "livery"
		"wheels":
			return "wheels"
		"wheelSize", "wheel_size":
			return "wheelSize"
		"emergencyGear", "emergency_gear":
			return "emergencyGear"
		"preferredRole", "preferred_role":
			return "preferredRole"
	return ""


func _emit_view_patch(patch: Dictionary) -> void:
	if _suppress_events:
		return
	for k in patch.keys():
		_view_state[k] = patch[k]
	_refresh_view_ui()
	view_edited.emit(patch.duplicate(true))


# ---------------------------------------------------------------------------
# Focus & Helpers
# ---------------------------------------------------------------------------

func _wire_focus() -> void:
	if not is_inside_tree():
		return
	if not _tab_row_controls.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(_tab_row_controls, true)
	if not _chassis_focus_list.is_empty():
		ToyboxWidgets.FocusHelper.wire_grid(_chassis_focus_list, 3, false)
	var cam_list: Array[Control] = []
	for spec in CAMERA_PRESET_SPECS:
		var cid := str(spec["id"])
		var chip := _cam_preset_chips.get(cid, null) as Control
		if chip != null:
			cam_list.append(chip)
	if not cam_list.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(cam_list, false)


func _pick_palette_hex(palette: Array[Dictionary], fallback: String) -> String:
	if palette.is_empty():
		return fallback
	var entry := palette[_rng.randi_range(0, palette.size() - 1)]
	return str(entry.get("hex", fallback)).to_upper()


static func _color_to_hex(color: Color) -> String:
	return "#%s" % color.to_html(false).to_upper()


static func _make_tab_vbox() -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	return vb


static func _make_flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	return flow


static func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text.to_upper()
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	return lbl


static func _make_sub_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	return lbl


static func _make_divider() -> ColorRect:
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.color = Color(ToyboxTheme.BORDER_INK, 0.14)
	return div


static func _make_swatch_style(color: Color, active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = ToyboxTheme.FOCUS_GOLD if active else ToyboxTheme.BORDER_INK
	sb.set_border_width_all(4 if active else 2)
	sb.set_corner_radius_all(10)
	sb.shadow_color = Color(ToyboxTheme.BORDER_INK, 0.25)
	sb.shadow_size = 4 if active else 2
	sb.shadow_offset = Vector2(0, 2)
	return sb


static func _make_disabled_style(radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(ToyboxTheme.INK_MUTED, 0.22)
	sb.border_color = Color(ToyboxTheme.BORDER_INK, 0.30)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	return sb


static func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
