class_name StudioCameraPanel extends Control
## Design Studio pillar 4 panel: Camera Mode chips, full Custom Camera Axes
## (anchor, motion, side, height, back, fov, orbitSpeed, lookAhead),
## Drive Mode chips, and Drive Camera Mode chips.

signal scene_edited(next_scene: SceneTypes.SceneData, structural: bool)
signal drive_changed(drive_mode: String, drive_cam: String)

const CAMERA_LABELS: Dictionary = {
	"auto": "Auto",
	"tv": "TV",
	"chase": "Chase",
	"front": "Front",
	"flyby": "Flyby",
	"hood": "Hood",
	"custom": "Custom",
}

const ANCHOR_LABELS: Dictionary = {
	"pack": "Pack",
	"lead-car": "Lead Car",
	"player-car": "Player",
	"track-side": "Track Side",
}

const MOTION_LABELS: Dictionary = {
	"follow": "Follow",
	"orbit": "Orbit",
	"pass-by": "Pass By",
}

const DRIVE_CAM_LABELS: Dictionary = {
	"chase-close": "Close",
	"chase-far": "Far",
	"hood": "Hood",
}

const CAMERA_SLIDERS: Array[Dictionary] = [
	{"key": "side", "label": "Side Offset", "min": -18.0, "max": 18.0, "step": 0.5, "fmt": "%.1f"},
	{"key": "height", "label": "Height", "min": 1.5, "max": 24.0, "step": 0.5, "fmt": "%.1f"},
	{"key": "back", "label": "Distance", "min": -16.0, "max": 24.0, "step": 0.5, "fmt": "%.1f"},
	{"key": "fov", "label": "FOV", "min": 28.0, "max": 78.0, "step": 1.0, "fmt": "%.0f°"},
	{"key": "orbitSpeed", "label": "Orbit Speed", "min": -2.0, "max": 2.0, "step": 0.05, "fmt": "%.2f"},
	{"key": "lookAhead", "label": "Look Ahead", "min": 0.0, "max": 18.0, "step": 0.5, "fmt": "%.1f"},
]

var _scene: SceneTypes.SceneData = null
var _drive_mode: String = DomainTypes.DEFAULT_DRIVE_MODE
var _drive_cam: String = DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
var _manual_supported: bool = true
var _syncing: bool = false

var _mode_chips: Dictionary = {}
var _anchor_chips: Dictionary = {}
var _motion_chips: Dictionary = {}
var _axis_sliders: Dictionary = {}
var _drive_mode_chips: Dictionary = {}
var _drive_cam_chips: Dictionary = {}
var _drive_hint_label: Label = null
var _first_focus: Control = null


func _init() -> void:
	name = "StudioCameraPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()


func refresh(
	scene: SceneTypes.SceneData,
	drive_mode: String = DomainTypes.DEFAULT_DRIVE_MODE,
	drive_cam: String = DomainTypes.DEFAULT_DRIVE_CAMERA_MODE,
	manual_drive_supported: bool = true
) -> void:
	_syncing = true
	_scene = SceneLoader.clone_scene(scene) if scene != null else SceneLoader.get_default_factory_scene()
	_drive_mode = drive_mode if drive_mode in DomainTypes.DRIVE_MODES else DomainTypes.DEFAULT_DRIVE_MODE
	_drive_cam = drive_cam if drive_cam in DomainTypes.DRIVE_CAMERA_MODES else DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
	_manual_supported = manual_drive_supported
	_sync_all()
	_syncing = false


func get_primary_focus_control() -> Control:
	return _first_focus


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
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
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	# Camera Mode
	vbox.add_child(_make_section_label("Camera Mode"))
	var mode_flow := _make_flow()
	for mode_id in DomainTypes.CAMERA_MODES:
		var lbl := str(CAMERA_LABELS.get(mode_id, mode_id.capitalize()))
		var chip := ToyboxWidgets.ToyChip.make(lbl, ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(82.0, 40.0)
		chip.add_theme_font_size_override("font_size", 14)
		var mid := mode_id
		chip.pressed.connect(func() -> void:
			_on_select_camera_mode(mid)
		)
		mode_flow.add_child(chip)
		_mode_chips[mid] = chip
		if _first_focus == null:
			_first_focus = chip
	vbox.add_child(mode_flow)

	# Custom Camera Axes
	var rig_hdr := HBoxContainer.new()
	rig_hdr.add_theme_constant_override("separation", 8)
	var rig_lbl := _make_section_label("Custom Camera Axes")
	rig_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rig_hdr.add_child(rig_lbl)
	var reset_btn := ToyboxWidgets.ToyButton.make("Reset Rig", ToyboxTheme.INK_MUTED, "", Color.WHITE, 34.0)
	reset_btn.custom_minimum_size = Vector2(92.0, 34.0)
	reset_btn.add_theme_font_size_override("font_size", 13)
	reset_btn.pressed.connect(_on_reset_custom_camera)
	rig_hdr.add_child(reset_btn)
	vbox.add_child(rig_hdr)

	vbox.add_child(_make_sub_label("Anchor"))
	var anchor_flow := _make_flow()
	for anchor_id in SceneLoader.VALID_CAMERA_ANCHORS:
		var lbl := str(ANCHOR_LABELS.get(anchor_id, anchor_id.capitalize()))
		var chip := ToyboxWidgets.ToyChip.make(lbl, ToyboxTheme.ACCENT_MINT)
		chip.custom_minimum_size = Vector2(92.0, 36.0)
		chip.add_theme_font_size_override("font_size", 13)
		var aid := anchor_id
		chip.pressed.connect(func() -> void:
			_on_custom_camera_edited("anchor", aid)
		)
		anchor_flow.add_child(chip)
		_anchor_chips[aid] = chip
	vbox.add_child(anchor_flow)

	vbox.add_child(_make_sub_label("Motion"))
	var motion_flow := _make_flow()
	for motion_id in SceneLoader.VALID_CAMERA_MOTIONS:
		var lbl := str(MOTION_LABELS.get(motion_id, motion_id.capitalize()))
		var chip := ToyboxWidgets.ToyChip.make(lbl, ToyboxTheme.ACCENT_GRAPE)
		chip.custom_minimum_size = Vector2(92.0, 36.0)
		chip.add_theme_font_size_override("font_size", 13)
		var m_id := motion_id
		chip.pressed.connect(func() -> void:
			_on_custom_camera_edited("motion", m_id)
		)
		motion_flow.add_child(chip)
		_motion_chips[m_id] = chip
	vbox.add_child(motion_flow)

	for spec in CAMERA_SLIDERS:
		var key := str(spec["key"])
		var min_v := float(spec["min"])
		var max_v := float(spec["max"])
		var step_v := float(spec["step"])
		var fmt := str(spec["fmt"])
		var row := _make_compact_slider(str(spec["label"]), min_v, max_v, step_v, min_v, fmt)
		row.value_changed.connect(func(v: float) -> void:
			_on_custom_camera_edited(key, snappedf(v, step_v))
		)
		vbox.add_child(row)
		_axis_sliders[key] = {"row": row, "fmt": fmt}

	# Drive Mode
	vbox.add_child(_make_section_label("Drive Mode"))
	var drive_flow := _make_flow()
	for dm in DomainTypes.DRIVE_MODES:
		var chip := ToyboxWidgets.ToyChip.make(dm.capitalize(), ToyboxTheme.ACCENT_MINT)
		chip.custom_minimum_size = Vector2(98.0, 40.0)
		chip.add_theme_font_size_override("font_size", 14)
		var d_id := dm
		chip.pressed.connect(func() -> void:
			_on_select_drive_mode(d_id)
		)
		drive_flow.add_child(chip)
		_drive_mode_chips[d_id] = chip
	vbox.add_child(drive_flow)

	_drive_hint_label = _make_sub_label("")
	_drive_hint_label.visible = false
	vbox.add_child(_drive_hint_label)

	# Drive Camera Mode
	vbox.add_child(_make_section_label("Drive Camera"))
	var dcam_flow := _make_flow()
	for dcam in DomainTypes.DRIVE_CAMERA_MODES:
		var lbl := str(DRIVE_CAM_LABELS.get(dcam, dcam.capitalize()))
		var chip := ToyboxWidgets.ToyChip.make(lbl, ToyboxTheme.ACCENT_TANGERINE)
		chip.custom_minimum_size = Vector2(98.0, 40.0)
		chip.add_theme_font_size_override("font_size", 14)
		var dc_id := dcam
		chip.pressed.connect(func() -> void:
			_on_select_drive_cam(dc_id)
		)
		dcam_flow.add_child(chip)
		_drive_cam_chips[dc_id] = chip
	vbox.add_child(dcam_flow)


func _make_compact_slider(
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	current_v: float,
	fmt: String
) -> ToyboxWidgets.ToySliderRow:
	var row := ToyboxWidgets.ToySliderRow.new(label_text, min_v, max_v, step_v, current_v)
	row.custom_minimum_size = Vector2(0.0, 38.0)
	row.add_theme_constant_override("separation", 6)
	row.title_label.custom_minimum_size = Vector2(118.0, 0.0)
	row.title_label.add_theme_font_size_override("font_size", 14)
	row.btn_minus.custom_minimum_size = Vector2(28.0, 30.0)
	row.btn_plus.custom_minimum_size = Vector2(28.0, 30.0)
	row.val_label.custom_minimum_size = Vector2(54.0, 0.0)
	row.val_label.add_theme_font_size_override("font_size", 14)
	row.val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.val_label.text = fmt % current_v
	row.value_changed.connect(func(v: float) -> void:
		row.val_label.text = fmt % v
	)
	return row


func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	return lbl


func _make_sub_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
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

func _sync_all() -> void:
	var active_cam := _scene.camera_mode if _scene != null else "auto"
	_sync_chip_map(_mode_chips, active_cam)

	if _scene != null and _scene.custom_camera != null:
		var cc := _scene.custom_camera.to_dict()
		_sync_chip_map(_anchor_chips, str(cc.get("anchor", "pack")))
		_sync_chip_map(_motion_chips, str(cc.get("motion", "follow")))
		for spec in CAMERA_SLIDERS:
			var key := str(spec["key"])
			var entry: Dictionary = _axis_sliders.get(key, {})
			var row := entry.get("row", null) as ToyboxWidgets.ToySliderRow
			if row != null:
				var fmt := str(entry.get("fmt", "%.1f"))
				var val := float(cc.get(key, spec["min"]))
				row.set_value_silent(val)
				row.val_label.text = fmt % val

	_sync_chip_map(_drive_mode_chips, _drive_mode)
	for mode_key in _drive_mode_chips.keys():
		var chip := _drive_mode_chips[mode_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.disabled = (not _manual_supported and str(mode_key) != "auto")
	if _drive_hint_label != null:
		_drive_hint_label.visible = not _manual_supported
		_drive_hint_label.text = "Manual driving is disabled in this event."

	_sync_chip_map(_drive_cam_chips, _drive_cam)


static func _sync_chip_map(chips: Dictionary, active_id: String) -> void:
	for k in chips.keys():
		var chip := chips[k] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(k) == active_id)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_select_camera_mode(mode_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"cameraMode": mode_id})
	_scene = next
	_syncing = true
	_sync_chip_map(_mode_chips, mode_id)
	_syncing = false
	scene_edited.emit(next, false)


func _on_custom_camera_edited(key: String, value: Variant) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	var cc_dict := next.custom_camera.to_dict()
	cc_dict[key] = value
	next.overrides["customCamera"] = cc_dict
	next = SceneLoader.update_scene_toy_box(next, {"cameraMode": "custom"})
	_scene = next
	_syncing = true
	_sync_chip_map(_mode_chips, "custom")
	if key == "anchor":
		_sync_chip_map(_anchor_chips, str(value))
	elif key == "motion":
		_sync_chip_map(_motion_chips, str(value))
	_syncing = false
	scene_edited.emit(next, false)


func _on_reset_custom_camera() -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	next.overrides.erase("customCamera")
	next = SceneLoader.resolve_scene(next)
	_scene = next
	_syncing = true
	_sync_all()
	_syncing = false
	scene_edited.emit(next, false)


func _on_select_drive_mode(mode_id: String) -> void:
	if _syncing:
		return
	if not _manual_supported and mode_id != "auto":
		return
	_drive_mode = mode_id
	_syncing = true
	_sync_chip_map(_drive_mode_chips, _drive_mode)
	_syncing = false
	drive_changed.emit(_drive_mode, _drive_cam)


func _on_select_drive_cam(dcam_id: String) -> void:
	if _syncing:
		return
	_drive_cam = dcam_id
	_syncing = true
	_sync_chip_map(_drive_cam_chips, _drive_cam)
	_syncing = false
	drive_changed.emit(_drive_mode, _drive_cam)
