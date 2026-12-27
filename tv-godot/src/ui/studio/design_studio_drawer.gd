class_name DesignStudioDrawer extends Control
## Docked right-side (~480px) Bright Playful Toybox Design Studio drawer leaving
## the live 3D simulation clearly visible on the left. Hosts the 4 Pillar tabs
## (Stage, Event, Toy Box, Camera), Roll/Lock per-pillar actions, conditional
## 5th Tuning Lab tab, Seed Bar, Scene Save/Export/Publish Bar, and debounced
## structural scene rebuilds (175ms).

signal closed()
signal open_garage_requested()
signal toast_requested(msg: String)

const DRAWER_WIDTH: float = 480.0
const REBUILD_DEBOUNCE_SEC: float = 0.175

const TAB_STAGE: String = "stage"
const TAB_EVENT: String = "event"
const TAB_TOYBOX: String = "toybox"
const TAB_CAMERA: String = "camera"
const TAB_TUNING: String = "tuning"

const TAB_SPECS: Array[Dictionary] = [
	{"id": "stage", "label": "Stage", "color": ToyboxTheme.ACCENT_MINT},
	{"id": "event", "label": "Event", "color": ToyboxTheme.ACCENT_RED},
	{"id": "toybox", "label": "Toy Box", "color": ToyboxTheme.ACCENT_TANGERINE},
	{"id": "camera", "label": "Camera", "color": ToyboxTheme.ACCENT_SKY},
	{"id": "tuning", "label": "Tuning Lab", "color": ToyboxTheme.ACCENT_GRAPE},
]

var _director: ShowDirector = null
var _library_store: UserLibraryStore = null
var _device_prefs: DevicePrefs = null
var _community_scenes: CommunityScenesClient = null

var _rng: DeterministicRng = DeterministicRng.new(7331)
var _active_tab: String = TAB_STAGE
var _advanced_tuning_unlocked: bool = false
var _locked_pillars: Dictionary = {
	SurpriseMix.PILLAR_STAGE: false,
	SurpriseMix.PILLAR_EVENT: false,
	SurpriseMix.PILLAR_TOYBOX: false,
	SurpriseMix.PILLAR_CAMERA: false,
}

var _draft_scene: SceneTypes.SceneData = null
var _pending_structural_scene: SceneTypes.SceneData = null
var _applying_local_scene: bool = false
var _rebuild_timer: Timer = null

var _drawer_panel: PanelContainer = null
var _tab_buttons: Dictionary = {}
var _tab_row_controls: Array[Control] = []
var _pillar_bar: HBoxContainer = null
var _roll_pillar_btn: ToyboxWidgets.ToyButton = null
var _lock_pillar_chip: ToyboxWidgets.ToyChip = null

var _stage_panel: StudioStagePanel = null
var _event_panel: StudioEventPanel = null
var _toybox_panel: StudioToyboxPanel = null
var _camera_panel: StudioCameraPanel = null
var _tuning_slot: Control = null
var _tuning_panel: Control = null

var _seed_label: Label = null
var _seed_lock_chip: ToyboxWidgets.ToyChip = null
var _seed_input: LineEdit = null
var _save_as_row: HBoxContainer = null
var _save_as_input: LineEdit = null
var _publish_modal: PublishModal = null


func _init() -> void:
	name = "DesignStudioDrawer"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	ToyboxTheme.apply_to_control(self)
	_build_ui()
	_select_tab(TAB_STAGE)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		if handle_back():
			var vp := get_viewport()
			if vp != null:
				vp.set_input_as_handled()


func bind_runtime(
	director_or_ctx: Variant,
	library_store: UserLibraryStore = null,
	device_prefs: DevicePrefs = null,
	community_scenes: CommunityScenesClient = null
) -> void:
	_disconnect_director()
	if director_or_ctx is Dictionary:
		var ctx := director_or_ctx as Dictionary
		_director = ctx.get("director", null) as ShowDirector
		_library_store = ctx.get("library_store", null) as UserLibraryStore
		_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
		_community_scenes = ctx.get("community_scenes", null) as CommunityScenesClient
	else:
		_director = director_or_ctx as ShowDirector
		_library_store = library_store
		_device_prefs = device_prefs
		_community_scenes = community_scenes

	_connect_director()
	if _device_prefs != null:
		set_advanced_tuning_unlocked(_device_prefs.get_advanced_tuning_unlocked(false))
	if _tuning_panel != null and _tuning_panel.has_method(&"bind_runtime"):
		_tuning_panel.call(&"bind_runtime", _director)
	refresh()


func mount_tuning_lab(panel: Control) -> void:
	if _tuning_slot == null or panel == null:
		return
	for child in _tuning_slot.get_children():
		_tuning_slot.remove_child(child)
		child.queue_free()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tuning_slot.add_child(panel)
	_tuning_panel = panel
	if _tuning_panel.has_signal(&"toast_requested") and not _tuning_panel.is_connected(&"toast_requested", _relay_toast):
		_tuning_panel.connect(&"toast_requested", _relay_toast)
	if _director != null and _tuning_panel.has_method(&"bind_runtime"):
		_tuning_panel.call(&"bind_runtime", _director)
	if _active_tab == TAB_TUNING and _tuning_panel.has_method(&"refresh"):
		_tuning_panel.call(&"refresh")


func set_advanced_tuning_unlocked(unlocked: bool) -> void:
	_advanced_tuning_unlocked = unlocked
	var tuning_btn := _tab_buttons.get(TAB_TUNING, null) as Control
	if tuning_btn != null:
		tuning_btn.visible = unlocked
	if not unlocked and _active_tab == TAB_TUNING:
		_select_tab(TAB_STAGE)
	_wire_tab_focus()


func on_surface_opened(opts: Dictionary = {}) -> void:
	visible = true
	if _device_prefs != null:
		set_advanced_tuning_unlocked(_device_prefs.get_advanced_tuning_unlocked(false))
	var requested_tab := str(opts.get("tab", _active_tab))
	if requested_tab == TAB_TUNING and not _advanced_tuning_unlocked:
		requested_tab = TAB_STAGE
	_select_tab(requested_tab)
	refresh()
	focus_primary_button()


func on_surface_closed() -> void:
	_flush_pending_structural_rebuild()
	if _publish_modal != null and _publish_modal.visible:
		_publish_modal.close()
	if _save_as_row != null:
		_save_as_row.visible = false
	visible = false


func close() -> void:
	if not visible:
		return
	on_surface_closed()
	closed.emit()


func handle_back() -> bool:
	if _publish_modal != null and _publish_modal.visible:
		_publish_modal.close()
		return true
	if _save_as_row != null and _save_as_row.visible:
		_save_as_row.visible = false
		return true
	if visible:
		close()
		return true
	return false


func focus_primary_button() -> void:
	if not is_inside_tree():
		return
	if _active_tab == TAB_TUNING and _tuning_panel != null and _tuning_panel.has_method(&"focus_primary_button"):
		_tuning_panel.call(&"focus_primary_button")
		return
	var target: Control = null
	var focus_getters: Dictionary = {
		TAB_STAGE: Callable(_stage_panel, &"get_primary_focus_control"),
		TAB_EVENT: Callable(_event_panel, &"get_primary_focus_control"),
		TAB_TOYBOX: Callable(_toybox_panel, &"get_primary_focus_control"),
		TAB_CAMERA: Callable(_camera_panel, &"get_primary_focus_control"),
	}
	var getter: Callable = focus_getters.get(_active_tab, Callable())
	if getter.is_valid():
		target = getter.call() as Control
	if target != null and target.visible:
		target.grab_focus()
		return
	ToyboxWidgets.FocusHelper.grab_first_focus(_tab_row_controls)


func refresh() -> void:
	var catalog := _get_catalog()
	var active := _get_active_scene_copy(catalog)
	_draft_scene = active

	if _stage_panel != null:
		_stage_panel.refresh(active, catalog)
	if _event_panel != null:
		_event_panel.refresh(active, catalog)
	if _toybox_panel != null:
		var max_cars := _director.get_max_active_cars() if _director != null else 16
		_toybox_panel.refresh(active, catalog, max_cars)
	if _camera_panel != null:
		var d_mode := _director.drive_mode if _director != null else DomainTypes.DEFAULT_DRIVE_MODE
		var d_cam := _director.drive_camera_mode if _director != null else DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
		var manual_ok := _director.is_manual_drive_supported() if _director != null else true
		_camera_panel.refresh(active, d_mode, d_cam, manual_ok)
	if _tuning_panel != null and _tuning_panel.has_method(&"refresh"):
		_tuning_panel.call(&"refresh")

	_refresh_pillar_sub_bar()
	_refresh_seed_bar()


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_rebuild_timer = Timer.new()
	_rebuild_timer.one_shot = true
	_rebuild_timer.wait_time = REBUILD_DEBOUNCE_SEC
	_rebuild_timer.timeout.connect(_flush_pending_structural_rebuild)
	add_child(_rebuild_timer)

	_drawer_panel = PanelContainer.new()
	_drawer_panel.name = "DrawerPanel"
	_drawer_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_drawer_panel.anchor_left = 1.0
	_drawer_panel.anchor_right = 1.0
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_bottom = 1.0
	_drawer_panel.offset_left = -(DRAWER_WIDTH + 16.0)
	_drawer_panel.offset_right = -16.0
	_drawer_panel.offset_top = 16.0
	_drawer_panel.offset_bottom = -16.0
	_drawer_panel.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 22, 4, 8)
	)
	add_child(_drawer_panel)

	var inner := MarginContainer.new()
	inner.add_theme_constant_override("margin_left", 14)
	inner.add_theme_constant_override("margin_right", 14)
	inner.add_theme_constant_override("margin_top", 14)
	inner.add_theme_constant_override("margin_bottom", 14)
	_drawer_panel.add_child(inner)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 10)
	inner.add_child(root)

	root.add_child(_build_header())
	root.add_child(_build_tab_bar())
	_pillar_bar = _build_pillar_sub_bar()
	root.add_child(_pillar_bar)
	root.add_child(_make_divider())

	var body_stack := Control.new()
	body_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body_stack)
	_mount_pillar_panels(body_stack)

	root.add_child(_make_divider())
	root.add_child(_build_seed_bar())
	_save_as_row = _build_save_as_row()
	_save_as_row.visible = false
	root.add_child(_save_as_row)
	root.add_child(_build_scene_save_bar())

	_publish_modal = PublishModal.new()
	_publish_modal.published.connect(_on_scene_published)
	add_child(_publish_modal)


func _build_header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var title := Label.new()
	title.text = "Design Studio"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	row.add_child(title)

	var roll_all_btn := ToyboxWidgets.ToyButton.make("Roll All", ToyboxTheme.ACCENT_TANGERINE, "dice", Color.WHITE, 42.0)
	roll_all_btn.add_theme_font_size_override("font_size", 14)
	roll_all_btn.pressed.connect(_on_roll_all_unlocked)
	row.add_child(roll_all_btn)

	var close_btn := ToyboxWidgets.ToyButton.make("", ToyboxTheme.ACCENT_RED, "close", Color.WHITE, 42.0)
	close_btn.custom_minimum_size = Vector2(44.0, 42.0)
	close_btn.pressed.connect(close)
	row.add_child(close_btn)
	return row


func _build_tab_bar() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	_tab_buttons.clear()
	_tab_row_controls.clear()

	for spec in TAB_SPECS:
		var tid := str(spec["id"])
		var chip := ToyboxWidgets.ToyChip.make(str(spec["label"]), spec["color"])
		chip.custom_minimum_size = Vector2(82.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		if tid == TAB_TUNING:
			chip.visible = _advanced_tuning_unlocked
		chip.pressed.connect(func() -> void:
			_select_tab(tid)
		)
		flow.add_child(chip)
		_tab_buttons[tid] = chip
		_tab_row_controls.append(chip)

	_wire_tab_focus()
	return flow


func _build_pillar_sub_bar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	_roll_pillar_btn = ToyboxWidgets.ToyButton.make("Roll Pillar", ToyboxTheme.ACCENT_SKY, "dice", Color.WHITE, 38.0)
	_roll_pillar_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roll_pillar_btn.add_theme_font_size_override("font_size", 14)
	_roll_pillar_btn.pressed.connect(_on_roll_active_pillar)
	row.add_child(_roll_pillar_btn)

	_lock_pillar_chip = ToyboxWidgets.ToyChip.make("Unlocked", ToyboxTheme.ACCENT_SUN)
	_lock_pillar_chip.custom_minimum_size = Vector2(138.0, 38.0)
	_lock_pillar_chip.add_theme_font_size_override("font_size", 14)
	_lock_pillar_chip.pressed.connect(_on_toggle_active_pillar_lock)
	row.add_child(_lock_pillar_chip)
	return row


func _mount_pillar_panels(body_stack: Control) -> void:
	_stage_panel = StudioStagePanel.new()
	_stage_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_stage_panel.scene_edited.connect(_on_scene_edited)
	_stage_panel.visual_edited.connect(_on_visual_edited)
	body_stack.add_child(_stage_panel)

	_event_panel = StudioEventPanel.new()
	_event_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_event_panel.scene_edited.connect(_on_scene_edited)
	body_stack.add_child(_event_panel)

	_toybox_panel = StudioToyboxPanel.new()
	_toybox_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_toybox_panel.scene_edited.connect(_on_scene_edited)
	_toybox_panel.open_garage_requested.connect(func() -> void:
		open_garage_requested.emit()
	)
	body_stack.add_child(_toybox_panel)

	_camera_panel = StudioCameraPanel.new()
	_camera_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_camera_panel.scene_edited.connect(_on_scene_edited)
	_camera_panel.drive_changed.connect(_on_drive_changed)
	body_stack.add_child(_camera_panel)

	_tuning_slot = Control.new()
	_tuning_slot.name = "TuningLabSlot"
	_tuning_slot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tuning_slot.visible = false
	body_stack.add_child(_tuning_slot)
	mount_tuning_lab(StudioTuningLabPanel.new())


func _build_seed_bar() -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 14, 2, 2)
	)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	box.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	_seed_label = Label.new()
	_seed_label.text = "Seed #0"
	_seed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_label.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	_seed_label.add_theme_font_size_override("font_size", 14)
	_seed_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	top_row.add_child(_seed_label)

	_seed_lock_chip = ToyboxWidgets.ToyChip.make("Lock Seed", ToyboxTheme.ACCENT_SUN)
	_seed_lock_chip.custom_minimum_size = Vector2(106.0, 34.0)
	_seed_lock_chip.add_theme_font_size_override("font_size", 13)
	_seed_lock_chip.pressed.connect(_on_toggle_seed_lock)
	top_row.add_child(_seed_lock_chip)

	var replay_btn := ToyboxWidgets.ToyButton.make("Replay", ToyboxTheme.ACCENT_SKY, "shuffle", Color.WHITE, 34.0)
	replay_btn.custom_minimum_size = Vector2(96.0, 34.0)
	replay_btn.add_theme_font_size_override("font_size", 13)
	replay_btn.pressed.connect(_on_replay_seed)
	top_row.add_child(replay_btn)
	vbox.add_child(top_row)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 8)
	_seed_input = LineEdit.new()
	_seed_input.placeholder_text = "Custom seed..."
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seed_input.custom_minimum_size = Vector2(0.0, 34.0)
	_seed_input.text_submitted.connect(func(_t: String) -> void:
		_on_apply_custom_seed()
	)
	input_row.add_child(_seed_input)

	var apply_btn := ToyboxWidgets.ToyButton.make("Apply", ToyboxTheme.ACCENT_MINT, "check", Color.WHITE, 34.0)
	apply_btn.custom_minimum_size = Vector2(88.0, 34.0)
	apply_btn.add_theme_font_size_override("font_size", 13)
	apply_btn.pressed.connect(_on_apply_custom_seed)
	input_row.add_child(apply_btn)
	vbox.add_child(input_row)
	return box


func _build_save_as_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	_save_as_input = LineEdit.new()
	_save_as_input.placeholder_text = "New scene name..."
	_save_as_input.max_length = 48
	_save_as_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_as_input.custom_minimum_size = Vector2(0.0, 38.0)
	_save_as_input.text_submitted.connect(func(_t: String) -> void:
		_on_confirm_save_as()
	)
	row.add_child(_save_as_input)

	var confirm_btn := ToyboxWidgets.ToyButton.make("Save", ToyboxTheme.ACCENT_MINT, "check", Color.WHITE, 38.0)
	confirm_btn.custom_minimum_size = Vector2(78.0, 38.0)
	confirm_btn.add_theme_font_size_override("font_size", 13)
	confirm_btn.pressed.connect(_on_confirm_save_as)
	row.add_child(confirm_btn)

	var cancel_btn := ToyboxWidgets.ToyButton.make("", ToyboxTheme.INK_MUTED, "close", Color.WHITE, 38.0)
	cancel_btn.custom_minimum_size = Vector2(40.0, 38.0)
	cancel_btn.pressed.connect(func() -> void:
		_save_as_row.visible = false
	)
	row.add_child(cancel_btn)
	return row


func _build_scene_save_bar() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)

	var save_btn := ToyboxWidgets.ToyButton.make("Save", ToyboxTheme.ACCENT_MINT, "", Color.WHITE, 42.0)
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.add_theme_font_size_override("font_size", 14)
	save_btn.pressed.connect(_on_save_pressed)
	row.add_child(save_btn)

	var save_as_btn := ToyboxWidgets.ToyButton.make("Save As", ToyboxTheme.ACCENT_SKY, "", Color.WHITE, 42.0)
	save_as_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_as_btn.add_theme_font_size_override("font_size", 14)
	save_as_btn.pressed.connect(_on_save_as_pressed)
	row.add_child(save_as_btn)

	var export_btn := ToyboxWidgets.ToyButton.make("JSON", ToyboxTheme.ACCENT_SUN, "download", ToyboxTheme.INK_DARK, 42.0)
	export_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	export_btn.add_theme_font_size_override("font_size", 14)
	export_btn.pressed.connect(_on_export_json_pressed)
	row.add_child(export_btn)

	var publish_btn := ToyboxWidgets.ToyButton.make("Publish", ToyboxTheme.ACCENT_GRAPE, "upload", Color.WHITE, 42.0)
	publish_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	publish_btn.add_theme_font_size_override("font_size", 14)
	publish_btn.pressed.connect(_on_publish_pressed)
	row.add_child(publish_btn)
	return row


func _make_divider() -> ColorRect:
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.color = Color(ToyboxTheme.BORDER_INK, 0.14)
	return div


# ---------------------------------------------------------------------------
# Tab / Lock / Roll Handling
# ---------------------------------------------------------------------------

func _select_tab(tab_id: String) -> void:
	var target := tab_id if _tab_buttons.has(tab_id) else TAB_STAGE
	if target == TAB_TUNING and not _advanced_tuning_unlocked:
		target = TAB_STAGE
	_active_tab = target

	for tid in _tab_buttons.keys():
		var chip := _tab_buttons[tid] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(tid) == target)

	if _stage_panel != null:
		_stage_panel.visible = (target == TAB_STAGE)
	if _event_panel != null:
		_event_panel.visible = (target == TAB_EVENT)
	if _toybox_panel != null:
		_toybox_panel.visible = (target == TAB_TOYBOX)
	if _camera_panel != null:
		_camera_panel.visible = (target == TAB_CAMERA)
	if _tuning_slot != null:
		_tuning_slot.visible = (target == TAB_TUNING)
		if target == TAB_TUNING and _tuning_panel != null and _tuning_panel.has_method(&"refresh"):
			_tuning_panel.call(&"refresh")

	if _pillar_bar != null:
		_pillar_bar.visible = (target != TAB_TUNING)
	_refresh_pillar_sub_bar()


func _refresh_pillar_sub_bar() -> void:
	if _active_tab == TAB_TUNING or _lock_pillar_chip == null:
		return
	var locked := bool(_locked_pillars.get(_active_tab, false))
	_lock_pillar_chip.set_active(locked)
	_lock_pillar_chip.text = "Locked" if locked else "Unlocked"
	var icon_tex := ToyboxTheme.get_icon("lock" if locked else "unlock")
	if icon_tex != null:
		_lock_pillar_chip.icon = icon_tex
		_lock_pillar_chip.expand_icon = true
	if _roll_pillar_btn != null:
		_roll_pillar_btn.disabled = locked
		_roll_pillar_btn.text = "Roll %s" % _active_tab.capitalize()


func _on_toggle_active_pillar_lock() -> void:
	if _active_tab == TAB_TUNING:
		return
	var next_locked := not bool(_locked_pillars.get(_active_tab, false))
	_locked_pillars[_active_tab] = next_locked
	_refresh_pillar_sub_bar()


func _on_roll_active_pillar() -> void:
	if _active_tab == TAB_TUNING or bool(_locked_pillars.get(_active_tab, false)):
		return
	var catalog := _get_catalog()
	var base := _get_active_scene_copy(catalog)
	var rolled := SurpriseMix.roll_pillar(base, _active_tab, _rng, catalog)
	_commit_scene_immediately(rolled)
	_relay_toast("Rolled %s pillar!" % _active_tab.capitalize())


func _on_roll_all_unlocked() -> void:
	var catalog := _get_catalog()
	var base := _get_active_scene_copy(catalog)
	var rolled := SurpriseMix.apply_surprise_mix(base, _locked_pillars, _rng, catalog)
	_commit_scene_immediately(rolled)
	_relay_toast("Rolled all unlocked pillars!")


# ---------------------------------------------------------------------------
# Scene Edit Application & Debounce
# ---------------------------------------------------------------------------

func _on_scene_edited(next_scene: SceneTypes.SceneData, structural: bool) -> void:
	if next_scene == null:
		return
	_draft_scene = SceneLoader.clone_scene(next_scene)
	if structural:
		_pending_structural_scene = _draft_scene
		if _rebuild_timer != null:
			_rebuild_timer.start(REBUILD_DEBOUNCE_SEC)
		return
	_apply_non_structural_scene(next_scene)


func _on_visual_edited(phys_overrides: Dictionary) -> void:
	if _director == null or phys_overrides.is_empty():
		return
	if _draft_scene != null:
		var ov_phys: Dictionary = {}
		if _draft_scene.overrides.has("physics") and _draft_scene.overrides["physics"] is Dictionary:
			ov_phys = (_draft_scene.overrides["physics"] as Dictionary).duplicate(true)
		for k in phys_overrides.keys():
			ov_phys[k] = phys_overrides[k]
		_draft_scene.overrides["physics"] = ov_phys
		_draft_scene = SceneLoader.resolve_scene(_draft_scene, _get_catalog())
	if _director.active_scene != null:
		var dir_phys: Dictionary = {}
		if _director.active_scene.overrides.has("physics") and _director.active_scene.overrides["physics"] is Dictionary:
			dir_phys = (_director.active_scene.overrides["physics"] as Dictionary).duplicate(true)
		for k in phys_overrides.keys():
			dir_phys[k] = phys_overrides[k]
		_director.active_scene.overrides["physics"] = dir_phys
	_director.set_physics_config(phys_overrides)


func _on_drive_changed(drive_mode: String, drive_cam: String) -> void:
	if _director == null:
		return
	var mode_diff := drive_mode != _director.drive_mode
	var cam_diff := drive_cam != _director.drive_camera_mode
	if mode_diff:
		var applied_mode := _director.set_drive_mode(drive_mode)
		if _device_prefs != null:
			_device_prefs.save_drive_mode(applied_mode)
	if cam_diff or not mode_diff:
		var applied_cam := _director.set_drive_camera_mode(drive_cam)
		if _device_prefs != null:
			_device_prefs.save_drive_camera_mode(applied_cam)


func _apply_non_structural_scene(next_scene: SceneTypes.SceneData) -> void:
	if _director == null or _director.active_scene == null:
		return
	var cur := _director.active_scene
	var prev_lighting := cur.lighting_mode
	var prev_cam := cur.camera_mode
	var prev_sound := cur.sound_pack
	var prev_siren := cur.siren_mode
	var prev_lights := cur.emergency_lights_enabled
	var prev_speed := cur.sim_speed

	cur.toy_box = next_scene.toy_box.duplicate(true) if next_scene.toy_box is Dictionary else next_scene.toy_box
	cur.overrides = next_scene.overrides.duplicate(true)
	cur.look_theme_id = next_scene.look_theme_id
	cur.physics_profile_id = next_scene.physics_profile_id
	cur.custom_camera = SceneTypes.CustomCameraRigData.new().from_dict(next_scene.custom_camera.to_dict())

	_director.set_physics_config(next_scene.physics.to_dict())
	if prev_lighting != next_scene.lighting_mode:
		_director.lighting_changed.emit(next_scene.lighting_mode)
	if prev_cam != next_scene.camera_mode or (_active_tab == TAB_CAMERA and _director.use_drive_camera):
		_director.set_camera_mode(next_scene.camera_mode)
	if prev_sound != next_scene.sound_pack:
		_director.set_sound_pack(next_scene.sound_pack)
	if prev_siren != next_scene.siren_mode or prev_lights != next_scene.emergency_lights_enabled:
		_director.set_siren_mode(next_scene.siren_mode, next_scene.emergency_lights_enabled)
	if not is_equal_approx(prev_speed, next_scene.sim_speed):
		_director.set_sim_speed(next_scene.sim_speed)


func _flush_pending_structural_rebuild() -> void:
	if _rebuild_timer != null:
		_rebuild_timer.stop()
	if _pending_structural_scene == null:
		return
	var to_apply := _pending_structural_scene
	_pending_structural_scene = null
	_commit_scene_immediately(to_apply)


func _commit_scene_immediately(scene: SceneTypes.SceneData) -> void:
	if _rebuild_timer != null:
		_rebuild_timer.stop()
	_pending_structural_scene = null
	_draft_scene = SceneLoader.clone_scene(scene)
	if _director == null:
		refresh()
		return
	_applying_local_scene = true
	_director.load_scene(_draft_scene)
	_applying_local_scene = false
	refresh()


# ---------------------------------------------------------------------------
# Seed Bar Handlers
# ---------------------------------------------------------------------------

func _refresh_seed_bar() -> void:
	var seed_val := _director.current_seed if _director != null else 0
	var active := _draft_scene if _draft_scene != null else (_director.active_scene if _director != null else null)
	var locked := (active != null and active.locked_seed != null)
	if _seed_label != null:
		_seed_label.text = "Seed #%d%s" % [seed_val, " (Locked)" if locked else ""]
	if _seed_lock_chip != null:
		_seed_lock_chip.set_active(locked)
		_seed_lock_chip.text = "Seed Locked" if locked else "Lock Seed"


func _on_toggle_seed_lock() -> void:
	if _director == null or _director.active_scene == null:
		return
	var active := _director.active_scene
	if active.locked_seed != null:
		active.locked_seed = null
		active.overrides.erase("lockedSeed")
		_relay_toast("Seed unlocked")
	else:
		active.locked_seed = _director.current_seed
		active.overrides["lockedSeed"] = _director.current_seed
		_relay_toast("Seed #%d locked" % _director.current_seed)
	if _draft_scene != null:
		_draft_scene.locked_seed = active.locked_seed
		if active.locked_seed == null:
			_draft_scene.overrides.erase("lockedSeed")
		else:
			_draft_scene.overrides["lockedSeed"] = active.locked_seed
	_refresh_seed_bar()


func _on_apply_custom_seed() -> void:
	if _director == null or _seed_input == null:
		return
	var raw := _seed_input.text.strip_edges()
	if raw.is_empty() or not raw.is_valid_int():
		_relay_toast("Enter a valid numeric seed")
		return
	var parsed := clampi(raw.to_int(), 1, 0x7FFFFFFF)
	_flush_pending_structural_rebuild()
	if _director.active_scene != null:
		_director.active_scene.locked_seed = parsed
		_director.active_scene.overrides["lockedSeed"] = parsed
	_director.reset_round(parsed)
	_seed_input.text = str(parsed)
	_refresh_seed_bar()
	_relay_toast("Applied seed #%d" % parsed)


func _on_replay_seed() -> void:
	if _director == null:
		return
	_flush_pending_structural_rebuild()
	_director.reset_round(_director.current_seed)
	_refresh_seed_bar()
	_relay_toast("Replaying seed #%d" % _director.current_seed)


# ---------------------------------------------------------------------------
# Save / Export / Publish Handlers
# ---------------------------------------------------------------------------

func _on_save_pressed() -> void:
	_flush_pending_structural_rebuild()
	if _library_store == null:
		_relay_toast("Library storage unavailable")
		return
	var scene := _get_active_scene_copy(_get_catalog())
	if scene.built_in or scene.id.is_empty():
		_on_save_as_pressed()
		return
	var saved := _library_store.save_user_scene(scene)
	if saved == null:
		_relay_toast("Could not save scene")
		return
	if _director != null:
		_applying_local_scene = true
		_director.active_scene = saved
		_applying_local_scene = false
	_relay_toast("Saved \"%s\"" % saved.name)


func _on_save_as_pressed() -> void:
	if _save_as_row == null or _save_as_input == null:
		return
	var scene := _get_active_scene_copy(_get_catalog())
	_save_as_input.text = scene.name if not scene.built_in else "%s Custom" % scene.name
	_save_as_row.visible = true
	if is_inside_tree():
		_save_as_input.grab_focus()


func _on_confirm_save_as() -> void:
	_flush_pending_structural_rebuild()
	if _library_store == null or _save_as_input == null:
		_relay_toast("Library storage unavailable")
		return
	var new_name := _save_as_input.text.strip_edges()
	if new_name.is_empty():
		_relay_toast("Enter a scene name first")
		return
	var scene := _get_active_scene_copy(_get_catalog())
	scene.id = ""
	scene.name = new_name.substr(0, 48)
	scene.built_in = false
	var saved := _library_store.save_user_scene(scene)
	if saved == null:
		_relay_toast("Could not save scene")
		return
	_save_as_row.visible = false
	if _director != null:
		_applying_local_scene = true
		_director.active_scene = saved
		_applying_local_scene = false
	_relay_toast("Saved as \"%s\"" % saved.name)


func _on_export_json_pressed() -> void:
	_flush_pending_structural_rebuild()
	var scene := _get_active_scene_copy(_get_catalog())
	var json_text := UserLibraryStore.export_scene_json(scene)
	if json_text.is_empty():
		_relay_toast("Nothing to export")
		return
	DisplayServer.clipboard_set(json_text)
	_relay_toast("Copied scene JSON to clipboard!")


func _on_publish_pressed() -> void:
	_flush_pending_structural_rebuild()
	if _publish_modal == null:
		return
	_publish_modal.open_for_scene(_get_active_scene_copy(_get_catalog()), _community_scenes)


func _on_scene_published(_kind: String, _result: Variant) -> void:
	_relay_toast("Published to Community!")


# ---------------------------------------------------------------------------
# Runtime Signal Wiring & Helpers
# ---------------------------------------------------------------------------

func _connect_director() -> void:
	if _director == null:
		return
	_director.scene_loaded.connect(_on_director_scene_loaded)
	_director.course_built.connect(_on_director_course_built)
	_director.drive_mode_changed.connect(_on_director_drive_changed)
	_director.drive_camera_mode_changed.connect(_on_director_drive_changed)


func _disconnect_director() -> void:
	if _director == null:
		return
	if _director.scene_loaded.is_connected(_on_director_scene_loaded):
		_director.scene_loaded.disconnect(_on_director_scene_loaded)
	if _director.course_built.is_connected(_on_director_course_built):
		_director.course_built.disconnect(_on_director_course_built)
	if _director.drive_mode_changed.is_connected(_on_director_drive_changed):
		_director.drive_mode_changed.disconnect(_on_director_drive_changed)
	if _director.drive_camera_mode_changed.is_connected(_on_director_drive_changed):
		_director.drive_camera_mode_changed.disconnect(_on_director_drive_changed)


func _on_director_scene_loaded(_scene: SceneTypes.SceneData) -> void:
	if _applying_local_scene or _pending_structural_scene != null:
		return
	if visible:
		refresh()


func _on_director_course_built(_course: SimTypes.TrackCourseData, _racers: Array) -> void:
	if visible:
		_refresh_seed_bar()


func _on_director_drive_changed(_mode: String) -> void:
	if visible and _camera_panel != null:
		var d_mode := _director.drive_mode if _director != null else DomainTypes.DEFAULT_DRIVE_MODE
		var d_cam := _director.drive_camera_mode if _director != null else DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
		var manual_ok := _director.is_manual_drive_supported() if _director != null else true
		_camera_panel.refresh(_get_active_scene_copy(_get_catalog()), d_mode, d_cam, manual_ok)


func _wire_tab_focus() -> void:
	if not is_inside_tree():
		return
	var visible_tabs: Array[Control] = []
	for ctrl in _tab_row_controls:
		if ctrl != null and ctrl.visible:
			visible_tabs.append(ctrl)
	if not visible_tabs.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(visible_tabs, true)


func _get_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _get_active_scene_copy(catalog: SceneCatalogLoader.SceneCatalogData) -> SceneTypes.SceneData:
	if _draft_scene != null and _pending_structural_scene != null:
		return SceneLoader.clone_scene(_draft_scene)
	if _director != null and _director.active_scene != null:
		return SceneLoader.clone_scene(_director.active_scene)
	return SceneLoader.get_default_factory_scene(catalog)


func _relay_toast(msg: String) -> void:
	toast_requested.emit(msg)
