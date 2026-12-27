class_name StudioCameraExtrasSection extends VBoxContainer
## Collapsed-by-default Design Studio sections for Custom Camera & Drive Camera,
## Sirens & Emergency Lights, and Pillar Locks & Roll.

signal scene_edited(next_scene: SceneTypes.SceneData, structural: bool)
signal drive_camera_changed(drive_cam: String)
signal roll_unlocked_requested(locked_pillars: Dictionary)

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

const PILLAR_SPECS: Array[Dictionary] = [
	{"id": SurpriseMix.PILLAR_STAGE, "label": "Stage", "color": ToyboxTheme.ACCENT_MINT},
	{"id": SurpriseMix.PILLAR_TRACK, "label": "Track", "color": ToyboxTheme.ACCENT_GRAPE},
	{"id": SurpriseMix.PILLAR_EVENT, "label": "Event", "color": ToyboxTheme.ACCENT_RED},
	{"id": SurpriseMix.PILLAR_TOYBOX, "label": "Toy Box", "color": ToyboxTheme.ACCENT_TANGERINE},
	{"id": SurpriseMix.PILLAR_CAMERA, "label": "Camera", "color": ToyboxTheme.ACCENT_SKY},
]

var _scene: SceneTypes.SceneData = null
var _drive_cam: String = DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
var _scroll: ScrollContainer = null
var _syncing: bool = false

var _locked_pillars: Dictionary = {
	SurpriseMix.PILLAR_STAGE: false,
	SurpriseMix.PILLAR_TRACK: false,
	SurpriseMix.PILLAR_EVENT: false,
	SurpriseMix.PILLAR_TOYBOX: false,
	SurpriseMix.PILLAR_CAMERA: false,
}

var _anchor_chips: Dictionary = {}
var _motion_chips: Dictionary = {}
var _axis_sliders: Dictionary = {}
var _drive_cam_chips: Dictionary = {}
var _siren_chips: Dictionary = {}
var _lights_toggle: ToyboxWidgets.ToyToggleRow = null
var _lock_chips: Dictionary = {}
var _roll_btn: ToyboxWidgets.ToyButton = null
var _focus_targets: Array[Control] = []


func _init() -> void:
	name = "StudioCameraExtrasSection"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_build_ui()


func set_scroll_container(scroll: ScrollContainer) -> void:
	_scroll = scroll
	if _scroll == null:
		return
	for ctrl in _focus_targets:
		if ctrl != null:
			ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, ctrl)


func refresh(
	scene: SceneTypes.SceneData,
	drive_cam: String = DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
) -> void:
	_syncing = true
	_scene = SceneLoader.clone_scene(scene) if scene != null else SceneLoader.get_default_factory_scene()
	_drive_cam = drive_cam if drive_cam in DomainTypes.DRIVE_CAMERA_MODES else DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
	_sync_all()
	_syncing = false


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var cam_sec := StudioAccordion.make_section(
		"Custom Camera & Drive Camera",
		ToyboxTheme.ACCENT_SKY,
		false,
		_scroll
	)
	_register_focus(cam_sec["header"] as Control)
	add_child(cam_sec["panel"])
	_populate_camera_body(cam_sec["body"] as VBoxContainer)

	var siren_sec := StudioAccordion.make_section(
		"Sirens & Emergency Lights",
		ToyboxTheme.ACCENT_RED,
		false,
		_scroll
	)
	_register_focus(siren_sec["header"] as Control)
	add_child(siren_sec["panel"])
	_populate_siren_body(siren_sec["body"] as VBoxContainer)

	var lock_sec := StudioAccordion.make_section(
		"Pillar Locks & Roll",
		ToyboxTheme.ACCENT_SUN,
		false,
		_scroll
	)
	_register_focus(lock_sec["header"] as Control)
	add_child(lock_sec["panel"])
	_populate_locks_body(lock_sec["body"] as VBoxContainer)


func _populate_camera_body(body: VBoxContainer) -> void:
	var rig_hdr := HBoxContainer.new()
	rig_hdr.add_theme_constant_override("separation", 8)
	var rig_hint := StudioAccordion.make_sub_label("Editing switches Camera Mode to Custom.")
	rig_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rig_hdr.add_child(rig_hint)

	var reset_btn := ToyboxWidgets.ToyButton.make("Reset Rig", ToyboxTheme.INK_MUTED, "", Color.WHITE, 34.0)
	reset_btn.custom_minimum_size = Vector2(92.0, 34.0)
	reset_btn.add_theme_font_size_override("font_size", 13)
	reset_btn.pressed.connect(_on_reset_custom_camera)
	rig_hdr.add_child(reset_btn)
	_register_focus(reset_btn)
	body.add_child(rig_hdr)

	body.add_child(StudioAccordion.make_sub_label("Anchor"))
	var anchor_flow := StudioAccordion.make_flow()
	for anchor_id in SceneLoader.VALID_CAMERA_ANCHORS:
		var lbl: String = str(ANCHOR_LABELS.get(anchor_id, anchor_id.capitalize()))
		var chip := ToyboxWidgets.ToyChip.make(lbl, ToyboxTheme.ACCENT_MINT)
		chip.custom_minimum_size = Vector2(92.0, 36.0)
		chip.add_theme_font_size_override("font_size", 13)
		var aid: String = anchor_id
		chip.pressed.connect(func() -> void:
			_on_custom_camera_edited("anchor", aid)
		)
		anchor_flow.add_child(chip)
		_anchor_chips[aid] = chip
		_register_focus(chip)
	body.add_child(anchor_flow)

	body.add_child(StudioAccordion.make_sub_label("Motion"))
	var motion_flow := StudioAccordion.make_flow()
	for motion_id in SceneLoader.VALID_CAMERA_MOTIONS:
		var lbl: String = str(MOTION_LABELS.get(motion_id, motion_id.capitalize()))
		var chip := ToyboxWidgets.ToyChip.make(lbl, ToyboxTheme.ACCENT_GRAPE)
		chip.custom_minimum_size = Vector2(92.0, 36.0)
		chip.add_theme_font_size_override("font_size", 13)
		var m_id: String = motion_id
		chip.pressed.connect(func() -> void:
			_on_custom_camera_edited("motion", m_id)
		)
		motion_flow.add_child(chip)
		_motion_chips[m_id] = chip
		_register_focus(chip)
	body.add_child(motion_flow)

	for spec in CAMERA_SLIDERS:
		var key: String = str(spec["key"])
		var min_v: float = float(spec["min"])
		var max_v: float = float(spec["max"])
		var step_v: float = float(spec["step"])
		var fmt: String = str(spec["fmt"])
		var row := StudioAccordion.make_compact_slider(str(spec["label"]), min_v, max_v, step_v, min_v, fmt, 118.0, 54.0, 38.0)
		row.value_changed.connect(func(v: float) -> void:
			_on_custom_camera_edited(key, snappedf(v, step_v))
		)
		body.add_child(row)
		_axis_sliders[key] = {"row": row, "fmt": fmt}
		_register_focus(row.slider)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.color = Color(ToyboxTheme.BORDER_INK, 0.14)
	body.add_child(div)

	body.add_child(StudioAccordion.make_sub_label("Drive Camera"))
	var dcam_flow := StudioAccordion.make_flow()
	for dcam in DomainTypes.DRIVE_CAMERA_MODES:
		var lbl: String = str(DRIVE_CAM_LABELS.get(dcam, dcam.capitalize()))
		var chip := ToyboxWidgets.ToyChip.make(lbl, ToyboxTheme.ACCENT_TANGERINE)
		chip.custom_minimum_size = Vector2(96.0, 38.0)
		chip.add_theme_font_size_override("font_size", 14)
		var dc_id: String = dcam
		chip.pressed.connect(func() -> void:
			_on_select_drive_cam(dc_id)
		)
		dcam_flow.add_child(chip)
		_drive_cam_chips[dc_id] = chip
		_register_focus(chip)
	body.add_child(dcam_flow)


func _populate_siren_body(body: VBoxContainer) -> void:
	body.add_child(StudioAccordion.make_sub_label("Siren Mode"))
	var siren_flow := StudioAccordion.make_flow()
	for mode_id in DomainTypes.SIREN_MODES:
		var chip := ToyboxWidgets.ToyChip.make(mode_id.capitalize(), ToyboxTheme.ACCENT_RED)
		chip.custom_minimum_size = Vector2(96.0, 38.0)
		chip.add_theme_font_size_override("font_size", 14)
		var mid: String = mode_id
		chip.pressed.connect(func() -> void:
			_on_select_siren_mode(mid)
		)
		siren_flow.add_child(chip)
		_siren_chips[mid] = chip
		_register_focus(chip)
	body.add_child(siren_flow)

	_lights_toggle = ToyboxWidgets.ToyToggleRow.new("Emergency Lights", true)
	_lights_toggle.custom_minimum_size = Vector2(0.0, 42.0)
	_lights_toggle.title_label.add_theme_font_size_override("font_size", 14)
	_lights_toggle.toggled.connect(_on_toggle_emergency_lights)
	body.add_child(_lights_toggle)
	_register_focus(_lights_toggle.check_btn)


func _populate_locks_body(body: VBoxContainer) -> void:
	body.add_child(StudioAccordion.make_sub_label("Lock pillars to keep them when rolling unlocked ones."))
	var lock_flow := StudioAccordion.make_flow()
	for spec in PILLAR_SPECS:
		var pid: String = str(spec["id"])
		var chip := ToyboxWidgets.ToyChip.make(str(spec["label"]), spec["color"])
		chip.custom_minimum_size = Vector2(96.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.pressed.connect(func() -> void:
			_on_toggle_pillar_lock(pid)
		)
		lock_flow.add_child(chip)
		_lock_chips[pid] = chip
		_register_focus(chip)
	body.add_child(lock_flow)

	_roll_btn = ToyboxWidgets.ToyButton.make("Roll Unlocked", ToyboxTheme.ACCENT_TANGERINE, "dice", Color.WHITE, 42.0)
	_roll_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roll_btn.add_theme_font_size_override("font_size", 14)
	_roll_btn.pressed.connect(_on_roll_unlocked_pressed)
	body.add_child(_roll_btn)
	_register_focus(_roll_btn)
	_sync_lock_controls()


# ---------------------------------------------------------------------------
# Sync
# ---------------------------------------------------------------------------

func _sync_all() -> void:
	if _scene != null and _scene.custom_camera != null:
		var cc: Dictionary = _scene.custom_camera.to_dict()
		_sync_chip_map(_anchor_chips, str(cc.get("anchor", "pack")))
		_sync_chip_map(_motion_chips, str(cc.get("motion", "follow")))
		for spec in CAMERA_SLIDERS:
			var key: String = str(spec["key"])
			var entry: Dictionary = _axis_sliders.get(key, {})
			var row := entry.get("row", null) as ToyboxWidgets.ToySliderRow
			if row != null:
				var fmt: String = str(entry.get("fmt", "%.1f"))
				var val: float = float(cc.get(key, spec["min"]))
				row.set_value_silent(val)
				row.val_label.text = fmt % val

	_sync_chip_map(_drive_cam_chips, _drive_cam)

	var active_siren: String = _scene.siren_mode if _scene != null else "smart"
	_sync_chip_map(_siren_chips, active_siren)
	if _lights_toggle != null:
		_lights_toggle.set_pressed_silent(_scene.emergency_lights_enabled if _scene != null else true)

	_sync_lock_controls()


func _sync_lock_controls() -> void:
	var any_unlocked: bool = false
	for spec in PILLAR_SPECS:
		var pid: String = str(spec["id"])
		var locked: bool = bool(_locked_pillars.get(pid, false))
		if not locked:
			any_unlocked = true
		var chip := _lock_chips.get(pid, null) as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(locked)
			var icon_tex := ToyboxTheme.get_icon("lock" if locked else "unlock")
			if icon_tex != null:
				chip.icon = icon_tex
				chip.expand_icon = true
	if _roll_btn != null:
		_roll_btn.disabled = not any_unlocked


static func _sync_chip_map(chips: Dictionary, active_id: String) -> void:
	for k in chips.keys():
		var chip := chips[k] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(k) == active_id)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_custom_camera_edited(key: String, value: Variant) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	var cc_dict: Dictionary = next.custom_camera.to_dict()
	cc_dict[key] = value
	next.overrides["customCamera"] = cc_dict
	next = SceneLoader.update_scene_toy_box(next, {"cameraMode": "custom"})
	_scene = next
	_syncing = true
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


func _on_select_drive_cam(dcam_id: String) -> void:
	if _syncing:
		return
	_drive_cam = dcam_id
	_syncing = true
	_sync_chip_map(_drive_cam_chips, _drive_cam)
	_syncing = false
	drive_camera_changed.emit(_drive_cam)


func _on_select_siren_mode(mode_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"sirenMode": mode_id})
	_scene = next
	_syncing = true
	_sync_chip_map(_siren_chips, mode_id)
	_syncing = false
	scene_edited.emit(next, false)


func _on_toggle_emergency_lights(enabled: bool) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"emergencyLightsEnabled": enabled})
	_scene = next
	scene_edited.emit(next, false)


func _on_toggle_pillar_lock(pillar_id: String) -> void:
	_locked_pillars[pillar_id] = not bool(_locked_pillars.get(pillar_id, false))
	_sync_lock_controls()


func _on_roll_unlocked_pressed() -> void:
	roll_unlocked_requested.emit(_locked_pillars.duplicate())


func _register_focus(ctrl: Control) -> void:
	if ctrl == null:
		return
	_focus_targets.append(ctrl)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, ctrl)
