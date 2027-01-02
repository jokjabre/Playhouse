class_name LabOverlay extends Control
## Dev-only interactive Sandbox Lab overlay auto-generated from LabSession knob descriptors.
## Layout:
## - Left panel (always visible): live telemetry, Fixture picker, World settings, and
##   run actions (Copy Seed, Copy Repro, Rec, Save Log, Exit).
## - Right panel (collapsible): fixture-specific knob groups only (group != "World").
## - Bottom-center bar: playback transport, speed presets, Reset/Reroll, and camera presets.

signal param_changed(key: String, value: Variant)
signal play_pause_toggled()
signal step_tick_requested(ticks: int)
signal time_scale_selected(scale: float)
signal reset_requested()
signal reroll_seed_requested()
signal camera_mode_selected(cam_mode: String)
signal debug_toggled(enabled: bool)
signal copy_seed_requested()
signal copy_repro_requested()
signal copy_web_url_requested()
signal copy_json_requested()
signal save_file_requested()
signal save_preset_requested()
signal load_saved_preset_requested(preset_name: String)
signal delete_saved_preset_requested(preset_name: String)
signal import_preset_requested()
signal record_toggled()
signal save_log_requested()
signal exit_requested()
signal reset_tuning_requested()
signal fixture_selected(fixture_id: String)

const SPEED_OPTIONS: Array[float] = [0.1, 0.25, 0.5, 1.0, 2.0]
const CAMERA_OPTIONS: Array[String] = ["host-auto", "host-diorama", "host-top", "host-chase", "host-onboard", "orbit", "side", "top"]
const CAMERA_LABELS: Dictionary = {
	"host-auto": "Host TV",
	"host-diorama": "Diorama",
	"host-top": "Host Top",
	"host-chase": "Chase",
	"host-onboard": "Onboard",
	"orbit": "Orbit",
	"side": "Side",
	"top": "Free Top",
}
const LEFT_GROUP_NAME: String = "World"
var _debug_btn: Button = null

# Left shared panel
var _left_panel: PanelContainer = null
var _hud_title_lbl: Label = null
var _hud_lines_lbl: Label = null
var _hud_cam_lbl: Label = null
var _hud_seed_lbl: Label = null
var _scenario_opt: OptionButton = null
var _world_scroll: ScrollContainer = null
var _world_body: VBoxContainer = null
var _copy_seed_btn: Button = null
var _copy_btn: Button = null
var _copy_web_btn: Button = null
var _rec_btn: Button = null
var _log_btn: Button = null

# Right fixture-specific panel
var _drawer_panel: PanelContainer = null
var _drawer_scroll: ScrollContainer = null
var _drawer_body: VBoxContainer = null
var _drawer_toggle_btn: Button = null
var _preset_opt: OptionButton = null
var _preset_del_btn: Button = null
var _save_file_btn: Button = null
var _copy_json_btn: Button = null
var _save_preset_btn: Button = null
var _import_preset_btn: Button = null
var _drawer_open: bool = true

# Bottom transport bar
var _transport_panel: PanelContainer = null
var _play_btn: Button = null
var _speed_btns: Dictionary = {}
var _cam_btns: Dictionary = {}

var _knob_controls: Dictionary = {}
var _knob_rows: Dictionary = {}
var _group_expanded: Dictionary = {}
var _suppress_signals: bool = false
var _active_speed: float = 1.0
var _active_cam: String = "host-auto"


var _ui_built: bool = false


func _init() -> void:
	name = "LabOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	if not _ui_built:
		_ui_built = true
		_build_ui()


func _make_card_style(bg: Color = Color(0.06, 0.08, 0.12, 0.86), radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = Color(0.28, 0.44, 0.62, 0.72)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _build_ui() -> void:
	_build_left_panel()
	_build_right_panel()
	_build_transport_bar()


func _build_left_panel() -> void:
	_left_panel = PanelContainer.new()
	_left_panel.anchor_left = 0.0
	_left_panel.anchor_right = 0.0
	_left_panel.anchor_top = 0.0
	_left_panel.anchor_bottom = 1.0
	_left_panel.offset_left = 18
	_left_panel.offset_right = 350
	_left_panel.offset_top = 18
	_left_panel.offset_bottom = -82
	_left_panel.add_theme_stylebox_override("panel", _make_card_style())
	add_child(_left_panel)

	var left_v := VBoxContainer.new()
	left_v.add_theme_constant_override("separation", 6)
	_left_panel.add_child(left_v)

	# Compact live telemetry header
	var hud_v := VBoxContainer.new()
	hud_v.add_theme_constant_override("separation", 3)
	left_v.add_child(hud_v)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	hud_v.add_child(title_row)

	_hud_title_lbl = Label.new()
	_hud_title_lbl.text = "Scenario Lab"
	_hud_title_lbl.add_theme_font_size_override("font_size", 15)
	_hud_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36))
	_hud_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(_hud_title_lbl)

	_hud_seed_lbl = Label.new()
	_hud_seed_lbl.text = "seed 42"
	_hud_seed_lbl.add_theme_font_size_override("font_size", 12)
	_hud_seed_lbl.add_theme_color_override("font_color", Color(0.68, 0.82, 0.96))
	title_row.add_child(_hud_seed_lbl)

	_hud_lines_lbl = Label.new()
	_hud_lines_lbl.text = ""
	_hud_lines_lbl.add_theme_font_size_override("font_size", 12)
	_hud_lines_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 0.99))
	hud_v.add_child(_hud_lines_lbl)

	_hud_cam_lbl = Label.new()
	_hud_cam_lbl.text = "Cam: Midpoint  (R-Click car • M-Drag • Wheel)"
	_hud_cam_lbl.add_theme_font_size_override("font_size", 11)
	_hud_cam_lbl.add_theme_color_override("font_color", Color(0.62, 0.80, 0.96))
	hud_v.add_child(_hud_cam_lbl)

	left_v.add_child(HSeparator.new())

	# Fixture selector (always on left)
	var scen_row := HBoxContainer.new()
	scen_row.add_theme_constant_override("separation", 6)
	left_v.add_child(scen_row)
	var scen_lbl := Label.new()
	scen_lbl.text = "Fixture"
	scen_lbl.custom_minimum_size = Vector2(56, 0)
	scen_lbl.add_theme_font_size_override("font_size", 12)
	scen_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.96))
	scen_row.add_child(scen_lbl)

	_scenario_opt = OptionButton.new()
	_scenario_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var entries := LabPresets.list_fixtures()
	for i in range(entries.size()):
		var entry: Dictionary = entries[i]
		_scenario_opt.add_item(str(entry.get("title", entry.get("id", ""))))
		_scenario_opt.set_item_metadata(i, str(entry.get("id", "")))
	_scenario_opt.item_selected.connect(_on_scenario_item_selected)
	scen_row.add_child(_scenario_opt)

	# World settings scroll area (always on left)
	_world_scroll = ScrollContainer.new()
	_world_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_world_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_v.add_child(_world_scroll)

	_world_body = VBoxContainer.new()
	_world_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_body.add_theme_constant_override("separation", 5)
	_world_scroll.add_child(_world_body)

	left_v.add_child(HSeparator.new())

	# Run options / actions (always pinned at bottom of left panel)
	var copy_row := HBoxContainer.new()
	copy_row.add_theme_constant_override("separation", 6)
	left_v.add_child(copy_row)

	_copy_seed_btn = _make_btn("Copy Seed", Callable(self, &"_emit_copy_seed"))
	_copy_seed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_seed_btn.tooltip_text = "Copy the current numeric seed to clipboard"
	copy_row.add_child(_copy_seed_btn)

	_copy_btn = _make_btn("Copy Repro", Callable(self, &"_emit_copy"))
	_copy_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_btn.tooltip_text = "Copy headless CLI command to reproduce this exact run"
	copy_row.add_child(_copy_btn)

	_copy_web_btn = _make_btn("Copy URL", Callable(self, &"_emit_copy_web_url"))
	_copy_web_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_web_btn.tooltip_text = "Copy Web URL to open this exact run in a browser"
	copy_row.add_child(_copy_web_btn)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	left_v.add_child(act_row)

	_rec_btn = _make_btn("Rec", Callable(self, &"_emit_record"))
	_rec_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rec_btn.tooltip_text = "Start/Stop video recording of the Lab viewport"
	act_row.add_child(_rec_btn)

	_log_btn = _make_btn("Save Log", Callable(self, &"_emit_save_log"))
	_log_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_btn.tooltip_text = "Download/save rolling repro JSON log (last 60s + events + CLI)"
	act_row.add_child(_log_btn)

	var exit_btn := _make_btn("Exit", Callable(self, &"_emit_exit"))
	exit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_btn.tooltip_text = "Leave Scenario Lab"
	act_row.add_child(exit_btn)


func _build_right_panel() -> void:
	_drawer_toggle_btn = Button.new()
	_drawer_toggle_btn.text = "Hide Knobs"
	_drawer_toggle_btn.anchor_left = 1.0
	_drawer_toggle_btn.anchor_right = 1.0
	_drawer_toggle_btn.offset_left = -124
	_drawer_toggle_btn.offset_right = -18
	_drawer_toggle_btn.offset_top = 18
	_drawer_toggle_btn.offset_bottom = 48
	_drawer_toggle_btn.pressed.connect(_on_toggle_drawer)
	add_child(_drawer_toggle_btn)

	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 1.0
	_drawer_panel.anchor_right = 1.0
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_bottom = 1.0
	_drawer_panel.offset_left = -324
	_drawer_panel.offset_right = -18
	_drawer_panel.offset_top = 56
	_drawer_panel.offset_bottom = -82
	_drawer_panel.add_theme_stylebox_override("panel", _make_card_style())
	add_child(_drawer_panel)

	var drawer_v := VBoxContainer.new()
	drawer_v.add_theme_constant_override("separation", 6)
	_drawer_panel.add_child(drawer_v)

	var hdr_lbl := Label.new()
	hdr_lbl.text = "Fixture Knobs"
	hdr_lbl.add_theme_font_size_override("font_size", 13)
	hdr_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36))
	drawer_v.add_child(hdr_lbl)

	var saved_row := HBoxContainer.new()
	saved_row.add_theme_constant_override("separation", 4)
	drawer_v.add_child(saved_row)

	_preset_opt = OptionButton.new()
	_preset_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_opt.tooltip_text = "Load a saved preset for this fixture"
	_preset_opt.item_selected.connect(_on_saved_preset_selected)
	saved_row.add_child(_preset_opt)

	_preset_del_btn = _make_btn("✕", Callable(self, &"_emit_delete_preset"))
	_preset_del_btn.custom_minimum_size = Vector2(28, 0)
	_preset_del_btn.tooltip_text = "Delete selected saved preset"
	_preset_del_btn.disabled = true
	saved_row.add_child(_preset_del_btn)

	_drawer_scroll = ScrollContainer.new()
	_drawer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drawer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	drawer_v.add_child(_drawer_scroll)

	_drawer_body = VBoxContainer.new()
	_drawer_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drawer_body.add_theme_constant_override("separation", 5)
	_drawer_scroll.add_child(_drawer_body)

	drawer_v.add_child(HSeparator.new())
	var row_top := HBoxContainer.new()
	row_top.add_theme_constant_override("separation", 6)
	drawer_v.add_child(row_top)

	_import_preset_btn = _make_btn("Import", Callable(self, &"_emit_import_preset"))
	_import_preset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_import_preset_btn.tooltip_text = "Load a saved JSON file or repro log"
	row_top.add_child(_import_preset_btn)

	_copy_json_btn = _make_btn("Copy JSON", Callable(self, &"_emit_copy_json"))
	_copy_json_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_json_btn.tooltip_text = "Copy current fixture settings and overrides as JSON"
	row_top.add_child(_copy_json_btn)

	var row_bottom := HBoxContainer.new()
	row_bottom.add_theme_constant_override("separation", 6)
	drawer_v.add_child(row_bottom)

	_save_file_btn = _make_btn("Save File", Callable(self, &"_emit_save_file"))
	_save_file_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_file_btn.tooltip_text = "Export current fixture settings as a .json file"
	row_bottom.add_child(_save_file_btn)

	_save_preset_btn = _make_btn("Save Preset", Callable(self, &"_emit_save_preset"))
	_save_preset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_preset_btn.tooltip_text = "Save current settings as a named preset inside the Lab"
	row_bottom.add_child(_save_preset_btn)

	var reset_tune_btn := _make_btn("Reset Tuning", Callable(self, &"_emit_reset_tuning"))
	reset_tune_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_tune_btn.tooltip_text = "Reset all live Wheel3D physics overrides to baseline defaults"
	drawer_v.add_child(reset_tune_btn)


func _build_transport_bar() -> void:
	_transport_panel = PanelContainer.new()
	_transport_panel.anchor_left = 0.5
	_transport_panel.anchor_right = 0.5
	_transport_panel.anchor_top = 1.0
	_transport_panel.anchor_bottom = 1.0
	_transport_panel.offset_left = -520
	_transport_panel.offset_right = 520
	_transport_panel.offset_top = -66
	_transport_panel.offset_bottom = -16
	_transport_panel.add_theme_stylebox_override("panel", _make_card_style(Color(0.06, 0.08, 0.12, 0.90), 12))
	add_child(_transport_panel)

	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 5)
	_transport_panel.add_child(bar)

	_play_btn = _make_btn("Pause", Callable(self, &"_emit_play_pause"))
	bar.add_child(_play_btn)
	bar.add_child(_make_btn("Step 1", Callable(self, &"_emit_step_1")))
	bar.add_child(_make_btn("Step 10", Callable(self, &"_emit_step_10")))

	bar.add_child(VSeparator.new())
	for sp in SPEED_OPTIONS:
		var lbl := (str(sp) + "x") if sp < 1.0 else "%dx" % int(sp)
		var btn := Button.new()
		btn.text = lbl
		btn.toggle_mode = true
		btn.button_pressed = is_equal_approx(sp, _active_speed)
		btn.pressed.connect(Callable(self, &"_on_speed_btn").bind(sp))
		bar.add_child(btn)
		_speed_btns[sp] = btn

	bar.add_child(VSeparator.new())
	bar.add_child(_make_btn("Reset", Callable(self, &"_emit_reset")))
	bar.add_child(_make_btn("Reroll", Callable(self, &"_emit_reroll")))

	bar.add_child(VSeparator.new())
	for cm in CAMERA_OPTIONS:
		var cbtn := Button.new()
		cbtn.text = str(CAMERA_LABELS.get(cm, cm.capitalize()))
		cbtn.toggle_mode = true
		cbtn.button_pressed = (cm == _active_cam)
		cbtn.pressed.connect(Callable(self, &"_on_cam_btn").bind(cm))
		bar.add_child(cbtn)
		_cam_btns[cm] = cbtn

	bar.add_child(VSeparator.new())
	_debug_btn = Button.new()
	_debug_btn.text = "Debug"
	_debug_btn.toggle_mode = true
	_debug_btn.tooltip_text = "Toggle 3D track validator and camera station debug gizmos"
	_debug_btn.toggled.connect(Callable(self, &"_on_debug_toggled"))
	bar.add_child(_debug_btn)


func _make_btn(label: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.pressed.connect(cb)
	return btn


func bind_lab_state(
	title: String,
	fixtures: Array[Dictionary],
	active_fixture_id: String,
	knobs: Array[Dictionary],
	values: Dictionary,
	seed_val: int,
	active_cam: String = "host-auto"
) -> void:
	if _drawer_body == null or _world_body == null:
		return
	for ch in _world_body.get_children():
		ch.queue_free()
	for ch in _drawer_body.get_children():
		ch.queue_free()
	_knob_controls.clear()
	_knob_rows.clear()

	_hud_title_lbl.text = title
	_hud_seed_lbl.text = "seed %d" % seed_val
	set_active_camera(active_cam)

	_suppress_signals = true
	if _scenario_opt != null:
		_scenario_opt.clear()
		var sel_idx: int = 0
		for i in range(fixtures.size()):
			var entry: Dictionary = fixtures[i]
			var fid: String = str(entry.get("id", ""))
			_scenario_opt.add_item(str(entry.get("title", fid)))
			_scenario_opt.set_item_metadata(i, fid)
			if fid == active_fixture_id:
				sel_idx = i
		_scenario_opt.select(sel_idx)

	var group_bodies: Dictionary = {}
	var right_group_count: int = 0
	for knob in knobs:
		var group: String = str(knob.get("group", "General"))
		var target_container: VBoxContainer = _world_body if group == LEFT_GROUP_NAME else _drawer_body
		var grp_body: VBoxContainer = group_bodies.get(group, null) as VBoxContainer
		if grp_body == null:
			grp_body = _create_collapsible_group(group, target_container)
			group_bodies[group] = grp_body
			if target_container == _drawer_body:
				right_group_count += 1
		_add_knob_control(knob, values, grp_body)

	if right_group_count == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = "No extra knobs for this fixture."
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.65, 0.74, 0.86))
		_drawer_body.add_child(empty_lbl)

	_suppress_signals = false


func _create_collapsible_group(group: String, container: VBoxContainer) -> VBoxContainer:
	var is_open: bool = bool(_group_expanded.get(group, true))
	_group_expanded[group] = is_open

	var section := VBoxContainer.new()
	section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.add_theme_constant_override("separation", 4)
	container.add_child(section)

	var hdr_btn := Button.new()
	hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hdr_btn.flat = true
	hdr_btn.text = ("%s  %s" % ["▾" if is_open else "▸", group.to_upper()])
	hdr_btn.add_theme_font_size_override("font_size", 11)
	hdr_btn.add_theme_color_override("font_color", Color(0.56, 0.80, 0.99))
	hdr_btn.add_theme_color_override("font_hover_color", Color(0.98, 0.84, 0.36))
	section.add_child(hdr_btn)

	section.add_child(HSeparator.new())

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 5)
	body.visible = is_open
	section.add_child(body)

	hdr_btn.pressed.connect(Callable(self, &"_on_toggle_group").bind(group, hdr_btn, body))
	return body


func _on_toggle_group(group: String, hdr_btn: Button, body: VBoxContainer) -> void:
	var next_open: bool = not bool(_group_expanded.get(group, true))
	_group_expanded[group] = next_open
	if body != null:
		body.visible = next_open
	if hdr_btn != null:
		hdr_btn.text = ("%s  %s" % ["▾" if next_open else "▸", group.to_upper()])


func _add_knob_control(knob: Dictionary, params: Dictionary, parent: VBoxContainer) -> void:
	var key: String = str(knob.get("key", ""))
	var label: String = str(knob.get("label", key))
	var kind: String = str(knob.get("kind", "float"))
	var mode_tag: String = " [R]" if str(knob.get("mode", "live")) == "rebuild" else ""
	var val: Variant = params.get(key, knob.get("default"))

	if kind == "bool":
		var chk := CheckBox.new()
		chk.text = label + mode_tag
		chk.button_pressed = bool(val)
		chk.add_theme_font_size_override("font_size", 12)
		chk.toggled.connect(Callable(self, &"_on_bool_knob").bind(key))
		var inline_with: String = str(knob.get("inline_with", ""))
		var target_row: HBoxContainer = _knob_rows.get(inline_with, null) as HBoxContainer
		if target_row != null:
			chk.text = label
			chk.tooltip_text = label + mode_tag
			target_row.add_child(chk)
		else:
			parent.add_child(chk)
		_knob_controls[key] = chk
		return

	if kind == "enum":
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var lbl := Label.new()
		lbl.text = label + mode_tag
		lbl.custom_minimum_size = Vector2(92, 0)
		lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(lbl)
		var opt := OptionButton.new()
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var options: Array = knob.get("options", [])
		var option_labels: Array = knob.get("option_labels", [])
		var sel_idx: int = 0
		for i in range(options.size()):
			var s_opt: String = str(options[i])
			var s_lbl: String = str(option_labels[i]) if i < option_labels.size() else s_opt
			opt.add_item(s_lbl)
			opt.set_item_metadata(i, s_opt)
			if s_opt == str(val):
				sel_idx = i
		opt.select(sel_idx)
		opt.item_selected.connect(Callable(self, &"_on_enum_knob").bind(key, opt))
		row.add_child(opt)
		parent.add_child(row)
		_knob_controls[key] = opt
		_knob_rows[key] = row
		return

	# Float / int slider with numeric readout
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 1)
	var header := HBoxContainer.new()
	var name_lbl := Label.new()
	name_lbl.text = label + mode_tag
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 12)
	header.add_child(name_lbl)

	var val_lbl := Label.new()
	val_lbl.text = "%.2f" % float(val)
	val_lbl.add_theme_font_size_override("font_size", 12)
	val_lbl.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36))
	header.add_child(val_lbl)
	vbox.add_child(header)

	var slider := HSlider.new()
	slider.min_value = float(knob.get("min", 0.0))
	slider.max_value = float(knob.get("max", 2.0))
	slider.step = float(knob.get("step", 0.05))
	slider.value = float(val)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(Callable(self, &"_on_float_knob").bind(key, val_lbl, kind == "int"))
	vbox.add_child(slider)
	parent.add_child(vbox)
	_knob_controls[key] = slider


func update_telemetry(hud: Dictionary, seed_val: int, paused: bool, cam_target: String = "Midpoint") -> void:
	if _hud_title_lbl != null:
		_hud_title_lbl.text = str(hud.get("title", "Scenario Lab"))
	if _hud_seed_lbl != null:
		_hud_seed_lbl.text = "seed %d" % seed_val
	if _hud_lines_lbl != null:
		var lines: Array = hud.get("lines", [])
		var joined := ""
		for i in range(lines.size()):
			if i > 0:
				joined += "\n"
			joined += str(lines[i])
		_hud_lines_lbl.text = joined
	if _hud_cam_lbl != null:
		_hud_cam_lbl.text = "Cam: %s  (R-Click car • M-Drag • Wheel)" % cam_target
	if _play_btn != null:
		_play_btn.text = "Play" if paused else "Pause"


func _schedule_btn_reset(btn: Button, delay_sec: float, reset_cb: Callable) -> void:
	if btn == null or not is_inside_tree() or not btn.is_inside_tree():
		return
	var tw := create_tween()
	if tw == null:
		return
	tw.tween_interval(delay_sec)
	tw.tween_callback(reset_cb)


func flash_copy_seed_confirmed() -> void:
	if _copy_seed_btn != null:
		_copy_seed_btn.text = "Copied!"
		_schedule_btn_reset(_copy_seed_btn, 1.2, Callable(self, &"_reset_copy_seed_btn_text"))


func _reset_copy_seed_btn_text() -> void:
	if _copy_seed_btn != null:
		_copy_seed_btn.text = "Copy Seed"


func flash_copy_confirmed() -> void:
	if _copy_btn != null:
		_copy_btn.text = "Copied!"
		_schedule_btn_reset(_copy_btn, 1.2, Callable(self, &"_reset_copy_btn_text"))


func _reset_copy_btn_text() -> void:
	if _copy_btn != null:
		_copy_btn.text = "Copy Repro"


func flash_copy_web_confirmed() -> void:
	if _copy_web_btn != null:
		_copy_web_btn.text = "Copied!"
		_schedule_btn_reset(_copy_web_btn, 1.2, Callable(self, &"_reset_copy_web_btn_text"))


func _reset_copy_web_btn_text() -> void:
	if _copy_web_btn != null:
		_copy_web_btn.text = "Copy URL"


func flash_copy_json_confirmed() -> void:
	if _copy_json_btn != null:
		_copy_json_btn.text = "Copied!"
		_schedule_btn_reset(_copy_json_btn, 1.2, Callable(self, &"_reset_copy_json_btn_text"))


func _reset_copy_json_btn_text() -> void:
	if _copy_json_btn != null:
		_copy_json_btn.text = "Copy JSON"


func set_saved_presets(presets: Array[Dictionary], selected_meta: String = "") -> void:
	if _preset_opt == null:
		return
	var prev_suppress := _suppress_signals
	_suppress_signals = true
	_preset_opt.clear()
	_preset_opt.add_item("(Presets)")
	_preset_opt.set_item_metadata(0, "")
	var sel_idx: int = 0
	var sel_is_builtin: bool = false
	for i in range(presets.size()):
		var entry := presets[i]
		var pname: String = str(entry.get("name", ""))
		if pname.is_empty():
			continue
		var meta_key: String = str(entry.get("meta", pname))
		var is_builtin: bool = bool(entry.get("builtin", meta_key.begins_with("builtin:")))
		var idx := _preset_opt.item_count
		_preset_opt.add_item(pname)
		_preset_opt.set_item_metadata(idx, meta_key)
		if not selected_meta.is_empty() and meta_key.to_lower() == selected_meta.to_lower():
			sel_idx = idx
			sel_is_builtin = is_builtin
	_preset_opt.select(sel_idx)
	_preset_opt.disabled = presets.is_empty()
	if _preset_del_btn != null:
		_preset_del_btn.disabled = (sel_idx == 0 or sel_is_builtin)
	_suppress_signals = prev_suppress


func flash_save_file_status(label_text: String = "Saved!") -> void:
	if _save_file_btn != null:
		_save_file_btn.text = label_text
		_schedule_btn_reset(_save_file_btn, 1.5, Callable(self, &"_reset_save_file_btn_text"))


func _reset_save_file_btn_text() -> void:
	if _save_file_btn != null:
		_save_file_btn.text = "Save File"


func flash_save_preset_status(label_text: String = "Saved!") -> void:
	if _save_preset_btn != null:
		_save_preset_btn.text = label_text
		_schedule_btn_reset(_save_preset_btn, 1.5, Callable(self, &"_reset_save_preset_btn_text"))


func _reset_save_preset_btn_text() -> void:
	if _save_preset_btn != null:
		_save_preset_btn.text = "Save Preset"


func flash_import_preset_status(label_text: String = "Loaded!") -> void:
	if _import_preset_btn != null:
		_import_preset_btn.text = label_text
		_schedule_btn_reset(_import_preset_btn, 1.5, Callable(self, &"_reset_import_preset_btn_text"))


func _reset_import_preset_btn_text() -> void:
	if _import_preset_btn != null:
		_import_preset_btn.text = "Import"


func flash_log_saved(label_text: String = "Saved!") -> void:
	if _log_btn != null:
		_log_btn.text = label_text
		_schedule_btn_reset(_log_btn, 1.5, Callable(self, &"_reset_log_btn_text"))


func _reset_log_btn_text() -> void:
	if _log_btn != null:
		_log_btn.text = "Save Log"


func set_recording_state(status: String, elapsed_sec: float = 0.0, supported: bool = true) -> void:
	if _rec_btn == null:
		return
	_rec_btn.disabled = not supported
	if not supported:
		_rec_btn.text = "No Rec"
		_rec_btn.modulate = Color(0.7, 0.7, 0.7, 0.7)
		return
	if status == ViewportRecorderController.STATUS_RECORDING:
		_rec_btn.text = "Stop %ds" % int(elapsed_sec)
		_rec_btn.modulate = Color(1.0, 0.45, 0.45, 1.0)
	elif status == ViewportRecorderController.STATUS_FINALIZING:
		_rec_btn.text = "Saving..."
		_rec_btn.modulate = Color(1.0, 0.85, 0.45, 1.0)
	else:
		_rec_btn.text = "Rec"
		_rec_btn.modulate = Color(1.0, 1.0, 1.0, 1.0)


func flash_rec_message(msg: String) -> void:
	if _rec_btn == null:
		return
	_rec_btn.text = msg
	_schedule_btn_reset(_rec_btn, 1.6, Callable(self, &"_reset_rec_btn_text"))


func _reset_rec_btn_text() -> void:
	if _rec_btn != null:
		_rec_btn.text = "Rec"
		_rec_btn.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _on_toggle_drawer() -> void:
	_drawer_open = not _drawer_open
	if _drawer_panel != null:
		_drawer_panel.visible = _drawer_open
	if _drawer_toggle_btn != null:
		_drawer_toggle_btn.text = "Hide Knobs" if _drawer_open else "Show Knobs"


func _on_scenario_item_selected(index: int) -> void:
	if _suppress_signals or _scenario_opt == null:
		return
	var sid: String = str(_scenario_opt.get_item_metadata(index))
	if sid.is_empty():
		sid = _scenario_opt.get_item_text(index)
	fixture_selected.emit(sid)


func _on_bool_knob(pressed: bool, key: String) -> void:
	if _suppress_signals:
		return
	param_changed.emit(key, pressed)


func _on_enum_knob(index: int, key: String, opt: OptionButton) -> void:
	if _suppress_signals or opt == null:
		return
	var meta_val: Variant = opt.get_item_metadata(index)
	var emit_val: String = str(meta_val) if meta_val != null else opt.get_item_text(index)
	param_changed.emit(key, emit_val)


func _on_float_knob(val: float, key: String, val_lbl: Label, as_int: bool) -> void:
	if val_lbl != null:
		val_lbl.text = str(int(round(val))) if as_int else ("%.2f" % val)
	if _suppress_signals:
		return
	param_changed.emit(key, int(round(val)) if as_int else val)


func _on_speed_btn(sp: float) -> void:
	_active_speed = sp
	for k in _speed_btns.keys():
		(_speed_btns[k] as Button).button_pressed = is_equal_approx(float(k), sp)
	time_scale_selected.emit(sp)


func set_active_camera(cm: String) -> void:
	_active_cam = cm
	for k in _cam_btns.keys():
		(_cam_btns[k] as Button).button_pressed = (str(k) == cm)


func _on_cam_btn(cm: String) -> void:
	set_active_camera(cm)
	camera_mode_selected.emit(cm)


func _on_debug_toggled(pressed: bool) -> void:
	debug_toggled.emit(pressed)


func _emit_play_pause() -> void:
	play_pause_toggled.emit()


func _emit_step_1() -> void:
	step_tick_requested.emit(1)


func _emit_step_10() -> void:
	step_tick_requested.emit(10)


func _emit_reset() -> void:
	reset_requested.emit()


func _emit_reroll() -> void:
	reroll_seed_requested.emit()


func _emit_copy_seed() -> void:
	copy_seed_requested.emit()


func _emit_copy() -> void:
	copy_repro_requested.emit()


func _emit_copy_web_url() -> void:
	copy_web_url_requested.emit()


func _emit_copy_json() -> void:
	copy_json_requested.emit()


func _on_saved_preset_selected(index: int) -> void:
	if _preset_opt == null:
		return
	var pkey: String = str(_preset_opt.get_item_metadata(index))
	if _preset_del_btn != null:
		_preset_del_btn.disabled = pkey.is_empty() or pkey.begins_with("builtin:")
	if _suppress_signals or pkey.is_empty():
		return
	load_saved_preset_requested.emit(pkey)


func _emit_delete_preset() -> void:
	if _preset_opt == null:
		return
	var idx := _preset_opt.selected
	if idx <= 0:
		return
	var pkey: String = str(_preset_opt.get_item_metadata(idx))
	if not pkey.is_empty() and not pkey.begins_with("builtin:"):
		delete_saved_preset_requested.emit(pkey)


func _emit_save_file() -> void:
	save_file_requested.emit()


func _emit_save_preset() -> void:
	save_preset_requested.emit()


func _emit_import_preset() -> void:
	import_preset_requested.emit()


func _emit_record() -> void:
	record_toggled.emit()


func _emit_save_log() -> void:
	save_log_requested.emit()


func _emit_exit() -> void:
	exit_requested.emit()


func _emit_reset_tuning() -> void:
	reset_tuning_requested.emit()
