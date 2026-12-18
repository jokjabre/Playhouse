class_name NativeDriveInput extends RefCounted
## Native Android TV / phone touch, D-pad, keyboard, and gamepad steering coordinator.
## Pre-allocates touch slots so per-frame updates incur zero heap allocations.

const MAX_TOUCH_FINGERS: int = 8
const TOUCH_HUD_TAP_MAX_MS: int = 240
const TOUCH_HUD_TOP_BAND_RATIO: float = 0.16
const TOUCH_HUD_TAP_MAX_DRAG_PX: float = 18.0

var _touch_finger_ids: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1, -1, -1, -1, -1])
var _touch_finger_dirs: PackedInt32Array = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0])
var _touch_tap_index: int = -1
var _touch_tap_down_ms: int = 0
var _touch_tap_down_pos: Vector2 = Vector2.ZERO
var _touch_tap_moved: bool = false


func handle_screen_touch(
	st: InputEventScreenTouch,
	director: ShowDirector,
	hud: PresentationHud,
	sound_engine: SoundEngine,
	viewport_size: Vector2,
	viewport: Viewport,
	embedded_mode: bool,
	overlay_open: bool
) -> void:
	if sound_engine != null and st.pressed:
		sound_engine.unlock()

	if st.pressed and hud != null and hud.is_point_over_top_controls(st.position):
		return

	var hud_visible: bool = hud != null and hud.is_controls_visible()
	var manual_active: bool = director != null and not director.is_paused and director.is_manual_driving()

	if hud_visible:
		if st.pressed:
			clear_all(director, embedded_mode)
			hud.hide_controls()
			if viewport != null:
				viewport.set_input_as_handled()
		else:
			_clear_touch_steer_finger(st.index)
		return

	if not manual_active:
		if st.pressed and st.index == 0 and hud != null:
			hud.toggle_controls()
			if viewport != null:
				viewport.set_input_as_handled()
		return

	if st.pressed:
		var dir: int = -1 if st.position.x < viewport_size.x * 0.5 else 1
		_set_touch_steer_finger(st.index, dir)
		update_drive_input(director, hud, embedded_mode, overlay_open)
		if _touch_tap_index == -1:
			_touch_tap_index = st.index
			_touch_tap_down_ms = Time.get_ticks_msec()
			_touch_tap_down_pos = st.position
			_touch_tap_moved = false
	else:
		_clear_touch_steer_finger(st.index)
		update_drive_input(director, hud, embedded_mode, overlay_open)
		if st.index == _touch_tap_index:
			var elapsed_ms: int = Time.get_ticks_msec() - _touch_tap_down_ms
			var in_top_band: bool = (
				_touch_tap_down_pos.y <= viewport_size.y * TOUCH_HUD_TOP_BAND_RATIO
				and st.position.y <= viewport_size.y * TOUCH_HUD_TOP_BAND_RATIO
			)
			if not _touch_tap_moved and elapsed_ms <= TOUCH_HUD_TAP_MAX_MS and in_top_band and hud != null:
				clear_all(director, embedded_mode)
				hud.show_controls(PresentationHud.BTN_PAUSE_PLAY)
			_touch_tap_index = -1

	if viewport != null:
		viewport.set_input_as_handled()


func handle_screen_drag(
	sd: InputEventScreenDrag,
	director: ShowDirector,
	hud: PresentationHud,
	viewport_size: Vector2,
	viewport: Viewport,
	embedded_mode: bool,
	overlay_open: bool
) -> void:
	if director == null or director.is_paused or not director.is_manual_driving():
		return
	if hud != null and hud.is_controls_visible():
		return
	var dir: int = -1 if sd.position.x < viewport_size.x * 0.5 else 1
	_set_touch_steer_finger(sd.index, dir)
	if sd.index == _touch_tap_index and sd.position.distance_to(_touch_tap_down_pos) > TOUCH_HUD_TAP_MAX_DRAG_PX:
		_touch_tap_moved = true
	update_drive_input(director, hud, embedded_mode, overlay_open)
	if viewport != null:
		viewport.set_input_as_handled()


func clear_all(director: ShowDirector, embedded_mode: bool) -> void:
	for i in range(MAX_TOUCH_FINGERS):
		_touch_finger_ids[i] = -1
		_touch_finger_dirs[i] = 0
	_touch_tap_index = -1
	_touch_tap_moved = false
	if director != null and not embedded_mode:
		director.clear_manual_input()


func update_drive_input(
	director: ShowDirector,
	hud: PresentationHud,
	embedded_mode: bool,
	overlay_open: bool
) -> void:
	if embedded_mode or director == null:
		return
	if (
		overlay_open
		or director.is_paused
		or not director.is_manual_driving()
		or (hud != null and hud.is_controls_visible())
	):
		director.clear_manual_input()
		return
	var steer: float = clampf(_compute_touch_steer() + _compute_tv_remote_steer(), -1.0, 1.0)
	director.set_manual_input(steer, 0.0, false, 0.0)


func _set_touch_steer_finger(finger_id: int, dir: int) -> void:
	var free_idx: int = -1
	for i in range(MAX_TOUCH_FINGERS):
		if _touch_finger_ids[i] == finger_id:
			_touch_finger_dirs[i] = dir
			return
		if free_idx == -1 and _touch_finger_ids[i] == -1:
			free_idx = i
	if free_idx != -1:
		_touch_finger_ids[free_idx] = finger_id
		_touch_finger_dirs[free_idx] = dir


func _clear_touch_steer_finger(finger_id: int) -> void:
	for i in range(MAX_TOUCH_FINGERS):
		if _touch_finger_ids[i] == finger_id:
			_touch_finger_ids[i] = -1
			_touch_finger_dirs[i] = 0
			return


func _compute_touch_steer() -> float:
	var sum_dir: int = 0
	for i in range(MAX_TOUCH_FINGERS):
		if _touch_finger_ids[i] != -1:
			sum_dir += _touch_finger_dirs[i]
	return clampf(float(sum_dir), -1.0, 1.0)


func _compute_tv_remote_steer() -> float:
	var steer: float = 0.0
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		steer -= 1.0
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		steer += 1.0
	var joy_x: float = Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(joy_x) > 0.25:
		steer += joy_x
	return clampf(steer, -1.0, 1.0)
