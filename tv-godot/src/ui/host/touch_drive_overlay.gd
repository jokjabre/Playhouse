class_name TouchDriveOverlay extends Control
## Floating Bright Toybox touch-drive controls for manual drive modes.
## Left side: Left / Right steer. Right side: Gas, Brake, and Air-Pitch (Nose Up / Nose Down).

signal input_changed(steer: float, throttle: float, brake: bool, air_pitch: float)

var _left_down: bool = false
var _right_down: bool = false
var _gas_down: bool = false
var _brake_down: bool = false
var _pitch_up_down: bool = false
var _pitch_down_down: bool = false

var _last_steer: float = 0.0
var _last_throttle: float = 0.0
var _last_brake: bool = false
var _last_air_pitch: float = 0.0

var _btn_left: ToyboxWidgets.ToyButton = null
var _btn_right: ToyboxWidgets.ToyButton = null
var _btn_gas: ToyboxWidgets.ToyButton = null
var _btn_brake: ToyboxWidgets.ToyButton = null
var _btn_nose_up: ToyboxWidgets.ToyButton = null
var _btn_nose_down: ToyboxWidgets.ToyButton = null


func _init() -> void:
	name = "TouchDriveOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ToyboxTheme.apply_to_control(self)
	_build_layout()
	visibility_changed.connect(_on_visibility_changed)


static func should_show(drive_mode: String, touch_drive_pref: String) -> bool:
	var clean_drive := drive_mode.strip_edges().to_lower()
	if clean_drive.is_empty() or clean_drive == "auto":
		return false
	var clean_pref := touch_drive_pref.strip_edges().to_lower()
	if clean_pref == "on":
		return true
	if clean_pref == "auto":
		return DisplayServer.is_touchscreen_available()
	return false


func reset_inputs() -> void:
	_left_down = false
	_right_down = false
	_gas_down = false
	_brake_down = false
	_pitch_up_down = false
	_pitch_down_down = false
	_emit_if_changed()


func get_left_button() -> ToyboxWidgets.ToyButton:
	return _btn_left


func get_right_button() -> ToyboxWidgets.ToyButton:
	return _btn_right


func get_gas_button() -> ToyboxWidgets.ToyButton:
	return _btn_gas


func get_brake_button() -> ToyboxWidgets.ToyButton:
	return _btn_brake


func get_nose_up_button() -> ToyboxWidgets.ToyButton:
	return _btn_nose_up


func get_nose_down_button() -> ToyboxWidgets.ToyButton:
	return _btn_nose_down


func _build_layout() -> void:
	var steer_row := HBoxContainer.new()
	steer_row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	steer_row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	steer_row.offset_left = 26.0
	steer_row.offset_bottom = -110.0
	steer_row.offset_top = -206.0
	steer_row.add_theme_constant_override("separation", 12)
	steer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(steer_row)

	_btn_left = _make_pedal_button("Left", ToyboxTheme.ACCENT_SKY, Vector2(108.0, 88.0), Color.WHITE)
	_btn_left.button_down.connect(func() -> void: _set_flag(&"_left_down", true))
	_btn_left.button_up.connect(func() -> void: _set_flag(&"_left_down", false))
	steer_row.add_child(_btn_left)

	_btn_right = _make_pedal_button("Right", ToyboxTheme.ACCENT_SKY, Vector2(108.0, 88.0), Color.WHITE)
	_btn_right.button_down.connect(func() -> void: _set_flag(&"_right_down", true))
	_btn_right.button_up.connect(func() -> void: _set_flag(&"_right_down", false))
	steer_row.add_child(_btn_right)

	var right_cluster := HBoxContainer.new()
	right_cluster.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_cluster.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right_cluster.grow_vertical = Control.GROW_DIRECTION_BEGIN
	right_cluster.offset_right = -26.0
	right_cluster.offset_bottom = -110.0
	right_cluster.offset_top = -206.0
	right_cluster.add_theme_constant_override("separation", 12)
	right_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right_cluster)

	var pitch_col := VBoxContainer.new()
	pitch_col.add_theme_constant_override("separation", 8)
	pitch_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_cluster.add_child(pitch_col)

	_btn_nose_up = _make_pedal_button("Nose Up", ToyboxTheme.ACCENT_GRAPE, Vector2(118.0, 40.0), Color.WHITE)
	_btn_nose_up.button_down.connect(func() -> void: _set_flag(&"_pitch_up_down", true))
	_btn_nose_up.button_up.connect(func() -> void: _set_flag(&"_pitch_up_down", false))
	pitch_col.add_child(_btn_nose_up)

	_btn_nose_down = _make_pedal_button("Nose Down", ToyboxTheme.ACCENT_GRAPE, Vector2(118.0, 40.0), Color.WHITE)
	_btn_nose_down.button_down.connect(func() -> void: _set_flag(&"_pitch_down_down", true))
	_btn_nose_down.button_up.connect(func() -> void: _set_flag(&"_pitch_down_down", false))
	pitch_col.add_child(_btn_nose_down)

	_btn_brake = _make_pedal_button("Brake", ToyboxTheme.ACCENT_RED, Vector2(104.0, 88.0), Color.WHITE)
	_btn_brake.button_down.connect(func() -> void: _set_flag(&"_brake_down", true))
	_btn_brake.button_up.connect(func() -> void: _set_flag(&"_brake_down", false))
	right_cluster.add_child(_btn_brake)

	_btn_gas = _make_pedal_button("Gas", ToyboxTheme.ACCENT_MINT, Vector2(116.0, 88.0), Color.WHITE)
	_btn_gas.button_down.connect(func() -> void: _set_flag(&"_gas_down", true))
	_btn_gas.button_up.connect(func() -> void: _set_flag(&"_gas_down", false))
	right_cluster.add_child(_btn_gas)


func _make_pedal_button(
	label_text: String,
	fill: Color,
	min_sz: Vector2,
	text_color: Color
) -> ToyboxWidgets.ToyButton:
	var btn := ToyboxWidgets.ToyButton.make(label_text, fill, "", text_color, min_sz.y)
	btn.custom_minimum_size = min_sz
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	btn.add_theme_font_size_override("font_size", 16)
	return btn


func _set_flag(prop: StringName, pressed: bool) -> void:
	set(prop, pressed)
	_emit_if_changed()


func _emit_if_changed() -> void:
	var steer: float = (-1.0 if _left_down else 0.0) + (1.0 if _right_down else 0.0)
	var throttle: float = 1.0 if _gas_down else 0.0
	var brake: bool = _brake_down
	var air_pitch: float = (1.0 if _pitch_up_down else 0.0) + (-1.0 if _pitch_down_down else 0.0)
	if (
		steer == _last_steer
		and throttle == _last_throttle
		and brake == _last_brake
		and air_pitch == _last_air_pitch
	):
		return
	_last_steer = steer
	_last_throttle = throttle
	_last_brake = brake
	_last_air_pitch = air_pitch
	input_changed.emit(steer, throttle, brake, air_pitch)


func _on_visibility_changed() -> void:
	if not visible:
		reset_inputs()
