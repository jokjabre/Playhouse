class_name DesignStudioDrawer extends Control
## Docked right-side (~480px) Bright Playful Toybox Design Studio drawer leaving
## the live 3D simulation clearly visible on the left. Hosts a single unified
## ScrollContainer containing StudioTuningLabPanel (collapsed by default),
## StudioTrackEventSection (collapsed), and StudioCameraExtrasSection (collapsed),
## plus the Seed Bar, Save/Save As/JSON/Publish footer, and 175ms debounced
## structural scene rebuilds.

signal closed()
signal toast_requested(msg: String)

const DRAWER_WIDTH: float = 480.0
const REBUILD_DEBOUNCE_SEC: float = 0.175

var _director: ShowDirector = null
var _library_store: UserLibraryStore = null
var _device_prefs: DevicePrefs = null
var _community_scenes: CommunityScenesClient = null
var _thumbnail_capturer: SceneThumbnailCapturer = null

var _rng: DeterministicRng = DeterministicRng.new(7331)
var _draft_scene: SceneTypes.SceneData = null
var _pending_structural_scene: SceneTypes.SceneData = null
var _applying_local_scene: bool = false
var _rebuild_timer: Timer = null

var _drawer_panel: PanelContainer = null
var _body_scroll: ScrollContainer = null
var _tuning_panel: StudioTuningLabPanel = null
var _track_event_section: StudioTrackEventSection = null
var _camera_extras_section: StudioCameraExtrasSection = null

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
		_thumbnail_capturer = ctx.get("thumbnail_capturer", null) as SceneThumbnailCapturer
	else:
		_director = director_or_ctx as ShowDirector
		_library_store = library_store
		_device_prefs = device_prefs
		_community_scenes = community_scenes
		_thumbnail_capturer = null

	_connect_director()
	if _tuning_panel != null:
		_tuning_panel.bind_runtime(_director)
	refresh()


func on_surface_opened(_opts: Dictionary = {}) -> void:
	visible = true
	refresh()
	focus_primary_button()


func on_surface_closed() -> void:
	_flush_all_pending_edits()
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
	if _tuning_panel != null:
		_tuning_panel.focus_primary_button()


func refresh() -> void:
	var catalog := _get_catalog()
	var active := _get_active_scene_copy(catalog)
	_draft_scene = active

	if _tuning_panel != null:
		_tuning_panel.refresh()
	if _track_event_section != null:
		_track_event_section.refresh(active, catalog)
	if _camera_extras_section != null:
		var d_cam := _director.drive_camera_mode if _director != null else DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
		_camera_extras_section.refresh(active, d_cam)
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
	root.add_child(_make_divider())

	_body_scroll = ScrollContainer.new()
	_body_scroll.name = "StudioBodyScroll"
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_body_scroll)

	var body_margin := MarginContainer.new()
	body_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_margin.add_theme_constant_override("margin_left", 2)
	body_margin.add_theme_constant_override("margin_right", 8)
	body_margin.add_theme_constant_override("margin_top", 2)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	_body_scroll.add_child(body_margin)

	var body_vbox := VBoxContainer.new()
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 10)
	body_margin.add_child(body_vbox)

	_mount_sections(body_vbox)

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

	var close_btn := ToyboxWidgets.ToyButton.make("", ToyboxTheme.ACCENT_RED, "close", Color.WHITE, 42.0)
	close_btn.custom_minimum_size = Vector2(44.0, 42.0)
	close_btn.pressed.connect(close)
	row.add_child(close_btn)
	return row


func _mount_sections(body_vbox: VBoxContainer) -> void:
	_tuning_panel = StudioTuningLabPanel.new()
	_tuning_panel.set_scroll_container(_body_scroll)
	_tuning_panel.toast_requested.connect(_relay_toast)
	body_vbox.add_child(_tuning_panel)

	_track_event_section = StudioTrackEventSection.new()
	_track_event_section.set_scroll_container(_body_scroll)
	_track_event_section.scene_edited.connect(_on_scene_edited)
	body_vbox.add_child(_track_event_section)

	_camera_extras_section = StudioCameraExtrasSection.new()
	_camera_extras_section.set_scroll_container(_body_scroll)
	_camera_extras_section.scene_edited.connect(_on_scene_edited)
	_camera_extras_section.drive_camera_changed.connect(_on_drive_camera_changed)
	body_vbox.add_child(_camera_extras_section)


func _build_seed_bar() -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "SeedBar"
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
	row.name = "SceneSaveBar"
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
# Scene Edit Application, Roll, & Debounce
# ---------------------------------------------------------------------------

func _on_scene_edited(next_scene: SceneTypes.SceneData, structural: bool) -> void:
	if next_scene == null:
		return
	_draft_scene = SceneLoader.clone_scene(next_scene)
	if structural:
		_pending_structural_scene = _draft_scene
		if _rebuild_timer != null and _rebuild_timer.is_inside_tree():
			_rebuild_timer.start(REBUILD_DEBOUNCE_SEC)
		return
	_apply_non_structural_scene(next_scene)


func _on_drive_camera_changed(drive_cam: String) -> void:
	if _director == null:
		return
	var applied_cam := _director.set_drive_camera_mode(drive_cam)
	if _device_prefs != null:
		_device_prefs.save_drive_camera_mode(applied_cam)


func _apply_non_structural_scene(next_scene: SceneTypes.SceneData) -> void:
	if _director == null or _director.active_scene == null:
		return
	var cur := _director.active_scene
	var prev_cam := cur.camera_mode
	var prev_siren := cur.siren_mode
	var prev_lights := cur.emergency_lights_enabled
	var track_cfg_changed := cur.track_config != next_scene.track_config

	cur.toy_box = next_scene.toy_box.duplicate(true) if next_scene.toy_box is Dictionary else next_scene.toy_box
	cur.overrides = next_scene.overrides.duplicate(true)
	cur.custom_camera = SceneTypes.CustomCameraRigData.new().from_dict(next_scene.custom_camera.to_dict())

	if track_cfg_changed:
		_director.set_track_config(next_scene.track_config.duplicate(true), false)
	if prev_cam != next_scene.camera_mode or (next_scene.camera_mode == "custom" and _director.use_drive_camera):
		_director.set_camera_mode(next_scene.camera_mode)
	if prev_siren != next_scene.siren_mode or prev_lights != next_scene.emergency_lights_enabled:
		_director.set_siren_mode(next_scene.siren_mode, next_scene.emergency_lights_enabled)


func _flush_all_pending_edits() -> void:
	if _tuning_panel != null:
		_tuning_panel.flush_pending_edits()
	_flush_pending_structural_rebuild()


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
	_flush_all_pending_edits()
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
	_flush_all_pending_edits()
	_director.reset_round(_director.current_seed)
	_refresh_seed_bar()
	_relay_toast("Replaying seed #%d" % _director.current_seed)


# ---------------------------------------------------------------------------
# Save / Export / Publish Handlers
# ---------------------------------------------------------------------------

func _on_save_pressed() -> void:
	_flush_all_pending_edits()
	if _library_store == null:
		_relay_toast("Library storage unavailable")
		return
	var scene := _get_active_scene_copy(_get_catalog())
	if _director != null and _director.mix_recipe != null:
		scene.locks = _director.mix_recipe.locks.duplicate(true)
	if scene.built_in or scene.id.is_empty():
		_on_save_as_pressed()
		return
	_save_scene_with_thumbnail(scene, "Saved \"%s\"")


func _on_save_as_pressed() -> void:
	if _save_as_row == null or _save_as_input == null:
		return
	var scene := _get_active_scene_copy(_get_catalog())
	_save_as_input.text = scene.name if not scene.built_in else "%s Custom" % scene.name
	_save_as_row.visible = true
	if is_inside_tree():
		_save_as_input.grab_focus()


func _on_confirm_save_as() -> void:
	_flush_all_pending_edits()
	if _library_store == null or _save_as_input == null:
		_relay_toast("Library storage unavailable")
		return
	var new_name := _save_as_input.text.strip_edges()
	if new_name.is_empty():
		_relay_toast("Enter a scene name first")
		return
	var scene := _get_active_scene_copy(_get_catalog())
	if _director != null and _director.mix_recipe != null:
		scene.locks = _director.mix_recipe.locks.duplicate(true)
	scene.id = ""
	scene.name = new_name.substr(0, 48)
	scene.built_in = false
	_save_as_row.visible = false
	_save_scene_with_thumbnail(scene, "Saved as \"%s\"")


func _save_scene_with_thumbnail(scene: SceneTypes.SceneData, toast_fmt: String) -> void:
	if _thumbnail_capturer != null and _thumbnail_capturer.can_capture():
		_thumbnail_capturer.capture_current_scene_thumbnail(func(image_data: String) -> void:
			_finalize_studio_save(scene, image_data, toast_fmt)
		)
		return
	_finalize_studio_save(scene, "", toast_fmt)


func _finalize_studio_save(scene: SceneTypes.SceneData, image_data: String, toast_fmt: String) -> void:
	if _library_store == null or scene == null:
		return
	if not image_data.is_empty():
		scene.thumbnail_hint["imageData"] = image_data
	var saved := _library_store.save_user_scene(scene)
	if saved == null:
		_relay_toast("Could not save scene")
		return
	if _director != null:
		_applying_local_scene = true
		_director.active_scene = saved
		_applying_local_scene = false
	_relay_toast(toast_fmt % saved.name)


func _on_export_json_pressed() -> void:
	_flush_all_pending_edits()
	var scene := _get_active_scene_copy(_get_catalog())
	var json_text := UserLibraryStore.export_scene_json(scene)
	if json_text.is_empty():
		_relay_toast("Nothing to export")
		return
	DisplayServer.clipboard_set(json_text)
	_relay_toast("Copied scene JSON to clipboard!")


func _on_publish_pressed() -> void:
	_flush_all_pending_edits()
	if _publish_modal == null:
		return
	_publish_modal.open_for_scene(_get_active_scene_copy(_get_catalog()), _community_scenes, _thumbnail_capturer)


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
	_director.drive_camera_mode_changed.connect(_on_director_drive_camera_changed)


func _disconnect_director() -> void:
	if _director == null:
		return
	if _director.scene_loaded.is_connected(_on_director_scene_loaded):
		_director.scene_loaded.disconnect(_on_director_scene_loaded)
	if _director.course_built.is_connected(_on_director_course_built):
		_director.course_built.disconnect(_on_director_course_built)
	if _director.drive_camera_mode_changed.is_connected(_on_director_drive_camera_changed):
		_director.drive_camera_mode_changed.disconnect(_on_director_drive_camera_changed)


func _on_director_scene_loaded(_scene: SceneTypes.SceneData) -> void:
	if _applying_local_scene or _pending_structural_scene != null:
		return
	if visible:
		refresh()


func _on_director_course_built(_course: SimTypes.TrackCourseData, _racers: Array) -> void:
	if visible:
		_refresh_seed_bar()


func _on_director_drive_camera_changed(_mode: String) -> void:
	if visible and _camera_extras_section != null:
		var d_cam := _director.drive_camera_mode if _director != null else DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
		_camera_extras_section.refresh(_get_active_scene_copy(_get_catalog()), d_cam)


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
