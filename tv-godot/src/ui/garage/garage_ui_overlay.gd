class_name GarageUiOverlay extends Control
## Fullscreen Bright Playful Toybox 3D Garage showroom overlay.
## Root uses MOUSE_FILTER_IGNORE; a dedicated left-side turntable hit area
## captures mouse/touch drag orbit and wheel zoom while mounting Top Bar,
## GarageRosterStrip (bottom), GarageEditorPanel (right), and PublishModal.

signal closed()
signal toast_requested(msg: String)

const TOP_BAR_HEIGHT: float = 64.0
const ORBIT_YAW_SENSITIVITY: float = 0.009
const ORBIT_PITCH_SENSITIVITY: float = 0.007
const MIN_PITCH: float = 0.14
const MAX_PITCH: float = 1.35
const MIN_ZOOM: float = 2.2
const MAX_ZOOM: float = 6.8
const ZOOM_STEP: float = 0.35
const DEFAULT_BIAS_X: float = 0.24
const DEFAULT_BIAS_Y: float = 0.08

var _host_shell: HostUiShell = null
var _director: ShowDirector = null
var _library_store: UserLibraryStore = null
var _community_packs: CommunityPacksClient = null

var _draft_slots: Array[Dictionary] = []
var _pack_id: String = ""
var _pack_name: String = "Custom Pack"
var _is_dirty: bool = false
var _active_slot_index: int = 0
var _view_state: Dictionary = {}

var _is_open: bool = false
var _entering_garage: bool = false
var _closing: bool = false
var _dragging_orbit: bool = false
var _active_touch_index: int = -1
var _suppress_top_bar: bool = false

var _turntable_hit: Control = null
var _pack_name_edit: LineEdit = null
var _dirty_badge: PanelContainer = null
var _dirty_label: Label = null
var _dirty_dot: ColorRect = null
var _save_btn: ToyboxWidgets.ToyButton = null
var _save_as_btn: ToyboxWidgets.ToyButton = null
var _publish_btn: ToyboxWidgets.ToyButton = null
var _cancel_btn: ToyboxWidgets.ToyButton = null
var _done_btn: ToyboxWidgets.ToyButton = null
var _save_as_row: PanelContainer = null
var _save_as_input: LineEdit = null
var _zoom_out_btn: ToyboxWidgets.ToyButton = null
var _zoom_in_btn: ToyboxWidgets.ToyButton = null
var _roster_strip: GarageRosterStrip = null
var _editor_panel: GarageEditorPanel = null
var _publish_modal: PublishModal = null


func _init() -> void:
	name = "GarageUiOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_view_state = _make_default_view_state("day")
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


# ---------------------------------------------------------------------------
# HostUiShell Hooks
# ---------------------------------------------------------------------------

func set_host_shell(shell: HostUiShell) -> void:
	_host_shell = shell


func bind_runtime(
	director_or_ctx: Variant,
	library_store: UserLibraryStore = null,
	community_packs: CommunityPacksClient = null
) -> void:
	if director_or_ctx is Dictionary:
		var ctx := director_or_ctx as Dictionary
		_director = ctx.get("director", null) as ShowDirector
		_library_store = ctx.get("library_store", null) as UserLibraryStore
		_community_packs = ctx.get("community_packs", null) as CommunityPacksClient
		return
	_director = director_or_ctx as ShowDirector
	_library_store = library_store
	_community_packs = community_packs


func on_surface_opened(opts: Dictionary = {}) -> void:
	if _closing:
		return
	var from_director: bool = bool(opts.get("from_director", false)) and _director != null and _director.in_garage
	var catalog := _get_catalog()
	_load_initial_pack(opts, catalog)
	_active_slot_index = clampi(int(opts.get("slot_index", 0)), 0, maxi(0, _draft_slots.size() - 1))

	var initial_lighting := "day"
	if _director != null and _director.active_scene != null and _director.active_scene.lighting_mode == "night":
		initial_lighting = "night"
	_view_state = _make_default_view_state(initial_lighting)
	if from_director and opts.get("view_state", null) is Dictionary:
		var ext_view := opts["view_state"] as Dictionary
		for k in ext_view.keys():
			_view_state[k] = ext_view[k]

	_is_open = true
	visible = true
	if _save_as_row != null:
		_save_as_row.visible = false
	if _publish_modal != null and _publish_modal.visible:
		_publish_modal.close()

	_sync_all_views(catalog)
	if not from_director:
		_enter_director_garage()
	focus_primary_button()


func on_surface_closed() -> void:
	if _closing:
		return
	_closing = true
	_is_open = false
	_dragging_orbit = false
	_active_touch_index = -1

	if _publish_modal != null and _publish_modal.visible:
		_publish_modal.close()
	if _save_as_row != null:
		_save_as_row.visible = false
	visible = false

	if _director != null and _director.in_garage and not _entering_garage:
		_director.exit_garage()
	_closing = false


func close() -> void:
	if not visible and not _is_open:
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
	if _done_btn != null and _done_btn.visible:
		_done_btn.grab_focus()


func get_draft_slots() -> Array[Dictionary]:
	return _duplicate_slots(_draft_slots)


func get_active_slot_index() -> int:
	return _active_slot_index


func is_dirty() -> bool:
	return _is_dirty


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	# Transparent turntable hit area covering open left viewport.
	_turntable_hit = Control.new()
	_turntable_hit.name = "TurntableHitArea"
	_turntable_hit.anchor_left = 0.0
	_turntable_hit.anchor_right = 1.0
	_turntable_hit.anchor_top = 0.0
	_turntable_hit.anchor_bottom = 1.0
	_turntable_hit.offset_left = 0.0
	_turntable_hit.offset_top = TOP_BAR_HEIGHT + 20.0
	_turntable_hit.offset_right = -(GarageEditorPanel.PANEL_WIDTH + 24.0)
	_turntable_hit.offset_bottom = -(GarageRosterStrip.STRIP_HEIGHT + 20.0)
	_turntable_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	_turntable_hit.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_turntable_hit.gui_input.connect(_on_turntable_gui_input)
	add_child(_turntable_hit)

	add_child(_build_orbit_controls())
	add_child(_build_top_bar())
	_save_as_row = _build_save_as_bar()
	_save_as_row.visible = false
	add_child(_save_as_row)

	_editor_panel = GarageEditorPanel.new()
	_editor_panel.anchor_left = 1.0
	_editor_panel.anchor_right = 1.0
	_editor_panel.anchor_top = 0.0
	_editor_panel.anchor_bottom = 1.0
	_editor_panel.offset_left = -(GarageEditorPanel.PANEL_WIDTH + 16.0)
	_editor_panel.offset_right = -16.0
	_editor_panel.offset_top = TOP_BAR_HEIGHT + 22.0
	_editor_panel.offset_bottom = -(GarageRosterStrip.STRIP_HEIGHT + 24.0)
	_editor_panel.slot_edited.connect(_on_editor_slot_edited)
	_editor_panel.view_edited.connect(_on_editor_view_edited)
	_editor_panel.siren_test_requested.connect(_on_siren_test_requested)
	add_child(_editor_panel)

	_roster_strip = GarageRosterStrip.new()
	_roster_strip.anchor_left = 0.0
	_roster_strip.anchor_right = 1.0
	_roster_strip.anchor_top = 1.0
	_roster_strip.anchor_bottom = 1.0
	_roster_strip.offset_left = 16.0
	_roster_strip.offset_right = -16.0
	_roster_strip.offset_top = -(GarageRosterStrip.STRIP_HEIGHT + 12.0)
	_roster_strip.offset_bottom = -12.0
	_roster_strip.slot_selected.connect(_on_slot_selected)
	_roster_strip.add_requested.connect(_on_add_slot_requested)
	_roster_strip.duplicate_requested.connect(_on_duplicate_slot_requested)
	_roster_strip.delete_requested.connect(_on_delete_slot_requested)
	add_child(_roster_strip)

	_publish_modal = PublishModal.new()
	_publish_modal.published.connect(_on_pack_published)
	add_child(_publish_modal)


func _build_top_bar() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.name = "GarageTopBar"
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.anchor_top = 0.0
	bar.anchor_bottom = 0.0
	bar.offset_left = 16.0
	bar.offset_right = -16.0
	bar.offset_top = 12.0
	bar.offset_bottom = 12.0 + TOP_BAR_HEIGHT
	bar.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 20, 3, 5)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	bar.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(row)

	var title_icon := TextureRect.new()
	title_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_icon.custom_minimum_size = Vector2(26.0, 26.0)
	title_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	title_icon.modulate = ToyboxTheme.ACCENT_TANGERINE
	var garage_tex := ToyboxTheme.get_icon("garage")
	if garage_tex != null:
		title_icon.texture = garage_tex
	row.add_child(title_icon)

	_pack_name_edit = LineEdit.new()
	_pack_name_edit.placeholder_text = "Name this car pack..."
	_pack_name_edit.max_length = 48
	_pack_name_edit.custom_minimum_size = Vector2(210.0, 42.0)
	_pack_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pack_name_edit.text_changed.connect(_on_pack_name_changed)
	row.add_child(_pack_name_edit)

	_dirty_badge = _build_dirty_badge()
	row.add_child(_dirty_badge)

	_save_btn = ToyboxWidgets.ToyButton.make("Save", ToyboxTheme.ACCENT_SKY, "", Color.WHITE, 42.0)
	_save_btn.custom_minimum_size = Vector2(88.0, 42.0)
	_save_btn.add_theme_font_size_override("font_size", 14)
	_save_btn.pressed.connect(_on_save_pressed)
	row.add_child(_save_btn)

	_save_as_btn = ToyboxWidgets.ToyButton.make("Save As", ToyboxTheme.ACCENT_SUN, "", ToyboxTheme.INK_DARK, 42.0)
	_save_as_btn.custom_minimum_size = Vector2(100.0, 42.0)
	_save_as_btn.add_theme_font_size_override("font_size", 14)
	_save_as_btn.pressed.connect(_on_save_as_pressed)
	row.add_child(_save_as_btn)

	_publish_btn = ToyboxWidgets.ToyButton.make("Publish Pack", ToyboxTheme.ACCENT_GRAPE, "upload", Color.WHITE, 42.0)
	_publish_btn.custom_minimum_size = Vector2(142.0, 42.0)
	_publish_btn.add_theme_font_size_override("font_size", 14)
	_publish_btn.pressed.connect(_on_publish_pressed)
	row.add_child(_publish_btn)

	_cancel_btn = ToyboxWidgets.ToyButton.make("Cancel", ToyboxTheme.INK_MUTED, "close", Color.WHITE, 42.0)
	_cancel_btn.custom_minimum_size = Vector2(106.0, 42.0)
	_cancel_btn.add_theme_font_size_override("font_size", 14)
	_cancel_btn.pressed.connect(_on_cancel_pressed)
	row.add_child(_cancel_btn)

	_done_btn = ToyboxWidgets.ToyButton.make("Done & Race!", ToyboxTheme.ACCENT_MINT, "play", Color.WHITE, 46.0)
	_done_btn.custom_minimum_size = Vector2(166.0, 46.0)
	_done_btn.add_theme_font_size_override("font_size", 16)
	_done_btn.pressed.connect(_on_done_and_race_pressed)
	row.add_child(_done_btn)

	return bar


func _build_dirty_badge() -> PanelContainer:
	var badge := PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(Color(ToyboxTheme.ACCENT_SUN, 0.25), ToyboxTheme.ACCENT_TANGERINE, 12, 2, 0)
	)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 8)
	pad.add_theme_constant_override("margin_right", 8)
	pad.add_theme_constant_override("margin_top", 4)
	pad.add_theme_constant_override("margin_bottom", 4)
	badge.add_child(pad)

	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	pad.add_child(inner)

	_dirty_dot = ColorRect.new()
	_dirty_dot.custom_minimum_size = Vector2(8.0, 8.0)
	_dirty_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dirty_dot.color = ToyboxTheme.ACCENT_TANGERINE
	inner.add_child(_dirty_dot)

	_dirty_label = Label.new()
	_dirty_label.text = "Unsaved"
	_dirty_label.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	_dirty_label.add_theme_font_size_override("font_size", 11)
	_dirty_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	inner.add_child(_dirty_label)
	return badge


func _build_save_as_bar() -> PanelContainer:
	var box := PanelContainer.new()
	box.name = "SaveAsBar"
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	box.anchor_left = 0.0
	box.anchor_right = 0.0
	box.anchor_top = 0.0
	box.anchor_bottom = 0.0
	box.offset_left = 16.0
	box.offset_right = 468.0
	box.offset_top = TOP_BAR_HEIGHT + 22.0
	box.offset_bottom = TOP_BAR_HEIGHT + 78.0
	box.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 16, 3, 4)
	)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	box.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	_save_as_input = LineEdit.new()
	_save_as_input.placeholder_text = "New pack name..."
	_save_as_input.max_length = 48
	_save_as_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_as_input.custom_minimum_size = Vector2(0.0, 38.0)
	_save_as_input.text_submitted.connect(func(_t: String) -> void:
		_on_confirm_save_as()
	)
	row.add_child(_save_as_input)

	var confirm_btn := ToyboxWidgets.ToyButton.make("Save", ToyboxTheme.ACCENT_MINT, "check", Color.WHITE, 38.0)
	confirm_btn.custom_minimum_size = Vector2(88.0, 38.0)
	confirm_btn.add_theme_font_size_override("font_size", 14)
	confirm_btn.pressed.connect(_on_confirm_save_as)
	row.add_child(confirm_btn)

	var dismiss_btn := ToyboxWidgets.ToyButton.make("", ToyboxTheme.INK_MUTED, "close", Color.WHITE, 38.0)
	dismiss_btn.custom_minimum_size = Vector2(40.0, 38.0)
	dismiss_btn.pressed.connect(func() -> void:
		_save_as_row.visible = false
	)
	row.add_child(dismiss_btn)
	return box


func _build_orbit_controls() -> Control:
	var holder := HBoxContainer.new()
	holder.name = "TurntableControls"
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_left = 0.0
	holder.anchor_right = 0.0
	holder.anchor_top = 1.0
	holder.anchor_bottom = 1.0
	holder.offset_left = 20.0
	holder.offset_right = 310.0
	holder.offset_top = -(GarageRosterStrip.STRIP_HEIGHT + 66.0)
	holder.offset_bottom = -(GarageRosterStrip.STRIP_HEIGHT + 22.0)
	holder.add_theme_constant_override("separation", 8)

	_zoom_out_btn = ToyboxWidgets.ToyButton.make("-", ToyboxTheme.BG_CREAM, "", ToyboxTheme.INK_DARK, 40.0)
	_zoom_out_btn.custom_minimum_size = Vector2(42.0, 40.0)
	ToyboxWidgets.ToyTooltip.attach(_zoom_out_btn, "Zoom out")
	_zoom_out_btn.pressed.connect(func() -> void:
		_adjust_zoom(ZOOM_STEP)
	)
	holder.add_child(_zoom_out_btn)

	_zoom_in_btn = ToyboxWidgets.ToyButton.make("+", ToyboxTheme.BG_CREAM, "", ToyboxTheme.INK_DARK, 40.0)
	_zoom_in_btn.custom_minimum_size = Vector2(42.0, 40.0)
	ToyboxWidgets.ToyTooltip.attach(_zoom_in_btn, "Zoom in")
	_zoom_in_btn.pressed.connect(func() -> void:
		_adjust_zoom(-ZOOM_STEP)
	)
	holder.add_child(_zoom_in_btn)

	var hint_pill := PanelContainer.new()
	hint_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_pill.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(Color(ToyboxTheme.BG_CREAM, 0.88), ToyboxTheme.BORDER_INK, 12, 2, 2)
	)
	var pad := MarginContainer.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", 10)
	pad.add_theme_constant_override("margin_right", 10)
	pad.add_theme_constant_override("margin_top", 5)
	pad.add_theme_constant_override("margin_bottom", 5)
	hint_pill.add_child(pad)

	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = "Drag to orbit • Scroll to zoom"
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	pad.add_child(lbl)
	holder.add_child(hint_pill)

	return holder


# ---------------------------------------------------------------------------
# Initial Pack Resolution & Director Sync
# ---------------------------------------------------------------------------

func _load_initial_pack(opts: Dictionary, catalog: SceneCatalogLoader.SceneCatalogData) -> void:
	_draft_slots.clear()
	_pack_id = ""
	_pack_name = "Custom Pack"
	_is_dirty = false

	var requested_pack_id := str(opts.get("pack_id", "")).strip_edges()
	if not requested_pack_id.is_empty() and _library_store != null:
		var saved_pack := _library_store.get_car_pack(requested_pack_id)
		var saved_slots := UserLibraryStore.sanitize_car_pack_slots(saved_pack.get("slots", []), catalog)
		if not saved_slots.is_empty():
			_draft_slots = saved_slots
			_pack_id = str(saved_pack.get("id", requested_pack_id))
			_pack_name = str(saved_pack.get("name", "Custom Pack"))
			return

	var opt_slots := UserLibraryStore.sanitize_car_pack_slots(opts.get("slots", []), catalog)
	if not opt_slots.is_empty():
		_draft_slots = opt_slots
		_pack_name = str(opts.get("pack_name", "Custom Pack")).strip_edges()
		if _pack_name.is_empty():
			_pack_name = "Custom Pack"
		return

	if _director != null and _director.active_scene != null:
		var scene := _director.active_scene
		if scene.fleet_id == "custom" and not scene.custom_fleet_slots.is_empty():
			var active_dicts: Array = []
			for sl in scene.custom_fleet_slots:
				if sl != null:
					active_dicts.append(sl.to_dict())
			var sanitized := UserLibraryStore.sanitize_car_pack_slots(active_dicts, catalog)
			if not sanitized.is_empty():
				_draft_slots = sanitized
				_pack_name = "%s Pack" % scene.name if not scene.name.is_empty() else "Custom Pack"
				return

		var fleet_meta := FleetPresets.get_fleet_preset(scene.fleet_id)
		var roster := FleetPresets.resolve_fleet_roster(scene.fleet_id, scene.car_count, scene.custom_fleet_slots)
		var expanded: Array = []
		for car in roster:
			if car != null:
				expanded.append(car.to_dict())
		var sanitized_roster := UserLibraryStore.sanitize_car_pack_slots(expanded, catalog)
		if not sanitized_roster.is_empty():
			_draft_slots = sanitized_roster
			_pack_name = fleet_meta.name if (fleet_meta != null and not fleet_meta.name.is_empty()) else "Custom Pack"
			return

	var fallback_ch := catalog.get_chassis("twin-mill") if catalog != null else null
	var fallback_slot := fallback_ch.default_slot.duplicate(true) if (fallback_ch != null and not fallback_ch.default_slot.is_empty()) else {
		"name": "Blaze Twin",
		"chassis": "twin-mill",
		"paintHex": "#D91E36",
		"accentHex": "#FFFFFF",
		"livery": "flames",
		"wheels": "redline",
		"emergencyGear": "none",
	}
	_draft_slots = UserLibraryStore.sanitize_car_pack_slots([fallback_slot], catalog)


func _enter_director_garage() -> void:
	if _director == null or _draft_slots.is_empty():
		return
	var active_slot := _draft_slots[_active_slot_index]
	_entering_garage = true
	_director.enter_garage(active_slot, _view_state)
	_entering_garage = false


func _sync_all_views(catalog: SceneCatalogLoader.SceneCatalogData) -> void:
	_sync_top_bar()
	if _roster_strip != null:
		_roster_strip.set_slots(_draft_slots, _active_slot_index, catalog)
	if _editor_panel != null and not _draft_slots.is_empty():
		_editor_panel.set_slot(_draft_slots[_active_slot_index], _active_slot_index, catalog)
		_editor_panel.set_view_state(_view_state)


func _sync_top_bar() -> void:
	_suppress_top_bar = true
	if _pack_name_edit != null and _pack_name_edit.text != _pack_name:
		_pack_name_edit.text = _pack_name
	_suppress_top_bar = false

	var is_draft := _pack_id.is_empty()
	if _dirty_badge != null:
		_dirty_badge.visible = _is_dirty or is_draft
	if _dirty_label != null:
		_dirty_label.text = "Unsaved" if _is_dirty else "Draft"
	if _dirty_dot != null:
		_dirty_dot.color = ToyboxTheme.ACCENT_TANGERINE if _is_dirty else ToyboxTheme.ACCENT_SKY
	if _save_btn != null:
		var highlight := _is_dirty or is_draft
		_save_btn.accent_color = ToyboxTheme.ACCENT_MINT if highlight else ToyboxTheme.ACCENT_SKY
		_save_btn._update_styles()


# ---------------------------------------------------------------------------
# Turntable Orbit & Zoom Input
# ---------------------------------------------------------------------------

func _on_turntable_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging_orbit = mb.pressed
			if mb.pressed:
				_turntable_hit.accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_adjust_zoom(-ZOOM_STEP)
			_turntable_hit.accept_event()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_adjust_zoom(ZOOM_STEP)
			_turntable_hit.accept_event()
		return

	if event is InputEventMouseMotion and _dragging_orbit:
		var mm := event as InputEventMouseMotion
		_apply_orbit_delta(mm.relative)
		_turntable_hit.accept_event()
		return

	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and _active_touch_index == -1:
			_active_touch_index = st.index
			_turntable_hit.accept_event()
		elif not st.pressed and st.index == _active_touch_index:
			_active_touch_index = -1
			_turntable_hit.accept_event()
		return

	if event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _active_touch_index or _active_touch_index == -1:
			_active_touch_index = sd.index
			_apply_orbit_delta(sd.relative)
			_turntable_hit.accept_event()


func _apply_orbit_delta(rel: Vector2) -> void:
	var next_yaw := wrapf(float(_view_state.get("orbitYaw", 0.62)) - rel.x * ORBIT_YAW_SENSITIVITY, -TAU, TAU)
	var next_pitch := clampf(float(_view_state.get("orbitPitch", 0.30)) + rel.y * ORBIT_PITCH_SENSITIVITY, MIN_PITCH, MAX_PITCH)
	var patch := {
		"orbitYaw": next_yaw,
		"orbitPitch": next_pitch,
		"autoSpin": false,
	}
	_apply_view_patch(patch, true)


func _adjust_zoom(delta: float) -> void:
	var next_dist := clampf(float(_view_state.get("zoomDist", 3.55)) + delta, MIN_ZOOM, MAX_ZOOM)
	_apply_view_patch({"zoomDist": next_dist}, false)


func _apply_view_patch(patch: Dictionary, sync_editor: bool) -> void:
	if patch.is_empty():
		return
	var merged := patch.duplicate(true)
	if merged.has("cameraPreset"):
		var preset_angles := CameraModes.get_garage_preset_angles(str(merged["cameraPreset"]))
		merged["orbitYaw"] = float(preset_angles["yaw"])
		merged["orbitPitch"] = float(preset_angles["pitch"])
		merged["zoomDist"] = float(preset_angles["distance"])
	for k in merged.keys():
		_view_state[k] = merged[k]
	if _director != null and _director.in_garage:
		_director.set_garage_view(merged)
	if sync_editor and _editor_panel != null:
		_editor_panel.set_view_state(_view_state)


# ---------------------------------------------------------------------------
# Slot Editing & Roster Operations
# ---------------------------------------------------------------------------

func _on_editor_slot_edited(slot_dict: Dictionary) -> void:
	if _active_slot_index < 0 or _active_slot_index >= _draft_slots.size():
		return
	var catalog := _get_catalog()
	var is_driver := bool(slot_dict.get("isDriver", slot_dict.get("is_driver", false)))
	var next_slot := slot_dict.duplicate(true)
	if is_driver:
		for i in range(_draft_slots.size()):
			if i != _active_slot_index:
				_draft_slots[i].erase("isDriver")
				_draft_slots[i].erase("is_driver")
	_draft_slots[_active_slot_index] = next_slot
	_is_dirty = true

	_sync_top_bar()
	if _roster_strip != null:
		_roster_strip.set_slots(_draft_slots, _active_slot_index, catalog)
	if _director != null and _director.in_garage:
		_director.update_garage_car(next_slot)


func _on_editor_view_edited(view_patch: Dictionary) -> void:
	_apply_view_patch(view_patch, false)


func _on_siren_test_requested() -> void:
	if _director == null or _active_slot_index < 0 or _active_slot_index >= _draft_slots.size():
		return
	var gear := str(_draft_slots[_active_slot_index].get("emergencyGear", "none"))
	var ok := _director.pulse_garage_siren(gear)
	if not ok:
		_emit_toast("Pick Emergency Gear with a siren to test!")


func _on_slot_selected(index: int, transition_dir: String) -> void:
	if _draft_slots.is_empty():
		return
	var next_idx := clampi(index, 0, _draft_slots.size() - 1)
	if next_idx == _active_slot_index:
		return
	_active_slot_index = next_idx
	var clean_dir := transition_dir if (transition_dir == "prev" or transition_dir == "next") else "none"
	var next_nonce := int(_view_state.get("transitionNonce", 0)) + 1
	_view_state["transitionDir"] = clean_dir
	_view_state["transitionNonce"] = next_nonce

	var catalog := _get_catalog()
	if _roster_strip != null:
		_roster_strip.set_slots(_draft_slots, _active_slot_index, catalog)
	if _editor_panel != null:
		_editor_panel.set_slot(_draft_slots[_active_slot_index], _active_slot_index, catalog)

	if _director != null and _director.in_garage:
		_director.set_garage_view({
			"transitionDir": clean_dir,
			"transitionNonce": next_nonce,
		})
		_director.update_garage_car(_draft_slots[_active_slot_index])


func _on_add_slot_requested() -> void:
	if _draft_slots.size() >= UserLibraryStore.MAX_CAR_PACK_SLOTS:
		_emit_toast("Pack limit reached (%d cars)" % UserLibraryStore.MAX_CAR_PACK_SLOTS)
		return
	var catalog := _get_catalog()
	var new_slot := _build_next_default_slot(catalog)
	_draft_slots.append(new_slot)
	_active_slot_index = _draft_slots.size() - 1
	_is_dirty = true
	_emit_slot_switch_with_refresh(catalog, "next")


func _on_duplicate_slot_requested() -> void:
	if _draft_slots.size() >= UserLibraryStore.MAX_CAR_PACK_SLOTS or _draft_slots.is_empty():
		_emit_toast("Pack limit reached (%d cars)" % UserLibraryStore.MAX_CAR_PACK_SLOTS)
		return
	var clone := _draft_slots[_active_slot_index].duplicate(true)
	clone.erase("isDriver")
	clone.erase("is_driver")
	_draft_slots.insert(_active_slot_index + 1, clone)
	_active_slot_index += 1
	_is_dirty = true
	_emit_slot_switch_with_refresh(_get_catalog(), "next")


func _on_delete_slot_requested() -> void:
	if _draft_slots.size() <= 1:
		_emit_toast("A pack needs at least 1 car")
		return
	_draft_slots.remove_at(_active_slot_index)
	_active_slot_index = clampi(_active_slot_index, 0, _draft_slots.size() - 1)
	_is_dirty = true
	_emit_slot_switch_with_refresh(_get_catalog(), "prev")


func _emit_slot_switch_with_refresh(catalog: SceneCatalogLoader.SceneCatalogData, transition_dir: String) -> void:
	var next_nonce := int(_view_state.get("transitionNonce", 0)) + 1
	_view_state["transitionDir"] = transition_dir
	_view_state["transitionNonce"] = next_nonce
	_sync_all_views(catalog)
	if _director != null and _director.in_garage:
		_director.set_garage_view({
			"transitionDir": transition_dir,
			"transitionNonce": next_nonce,
		})
		_director.update_garage_car(_draft_slots[_active_slot_index])


func _build_next_default_slot(catalog: SceneCatalogLoader.SceneCatalogData) -> Dictionary:
	if catalog == null or catalog.chassis.is_empty():
		return {
			"name": "Custom Car",
			"chassis": "twin-mill",
			"paintHex": "#0E72ED",
			"accentHex": "#FFFFFF",
			"livery": "clean",
			"wheels": "chrome-5spoke",
			"emergencyGear": "none",
		}
	var ch := catalog.chassis[_draft_slots.size() % catalog.chassis.size()]
	var slot := ch.default_slot.duplicate(true)
	slot["chassis"] = ch.id
	slot.erase("isDriver")
	slot.erase("is_driver")
	return slot


# ---------------------------------------------------------------------------
# Top Bar Actions
# ---------------------------------------------------------------------------

func _on_pack_name_changed(new_text: String) -> void:
	if _suppress_top_bar:
		return
	_pack_name = new_text
	_is_dirty = true
	_sync_top_bar()


func _on_save_pressed() -> void:
	if _library_store == null:
		_emit_toast("Library storage unavailable")
		return
	var saved := _library_store.save_car_pack({
		"id": _pack_id,
		"name": _resolve_pack_name(),
		"slots": _duplicate_slots(_draft_slots),
	})
	if saved.is_empty():
		_emit_toast("Could not save car pack")
		return
	_pack_id = str(saved.get("id", ""))
	_pack_name = str(saved.get("name", _resolve_pack_name()))
	_is_dirty = false
	_sync_top_bar()
	_emit_toast("Saved \"%s\"" % _pack_name)


func _on_save_as_pressed() -> void:
	if _save_as_row == null or _save_as_input == null:
		return
	_save_as_input.text = _resolve_pack_name()
	_save_as_row.visible = true
	if is_inside_tree():
		_save_as_input.grab_focus()


func _on_confirm_save_as() -> void:
	if _library_store == null or _save_as_input == null:
		_emit_toast("Library storage unavailable")
		return
	var new_name := _save_as_input.text.strip_edges()
	if new_name.is_empty():
		_emit_toast("Enter a pack name first")
		return
	var saved := _library_store.save_car_pack({
		"id": "",
		"name": new_name.substr(0, 48),
		"slots": _duplicate_slots(_draft_slots),
	})
	if saved.is_empty():
		_emit_toast("Could not save car pack")
		return
	_pack_id = str(saved.get("id", ""))
	_pack_name = str(saved.get("name", new_name))
	_is_dirty = false
	_save_as_row.visible = false
	_sync_top_bar()
	_emit_toast("Saved as \"%s\"" % _pack_name)


func _on_publish_pressed() -> void:
	if _publish_modal == null:
		return
	var pack_dict := {
		"id": _pack_id,
		"name": _resolve_pack_name(),
		"slots": _duplicate_slots(_draft_slots),
	}
	_publish_modal.open_for_pack(pack_dict, _community_packs)


func _on_pack_published(_kind: String, _result: Variant) -> void:
	_emit_toast("Published pack to Community!")


func _on_cancel_pressed() -> void:
	close()


func _on_done_and_race_pressed() -> void:
	_apply_draft_to_active_scene()
	if _host_shell != null:
		_closing = true
		if _director != null and _director.in_garage:
			_director.exit_garage()
		_closing = false
		_host_shell.open_surface(HostUiShell.SURFACE_PLAY)
	else:
		close()
	_emit_toast("Pack ready — let's race!")


func _apply_draft_to_active_scene() -> void:
	if _director == null or _director.active_scene == null:
		return
	var catalog := _get_catalog()
	var sanitized_slots := UserLibraryStore.sanitize_car_pack_slots(_draft_slots, catalog)
	if sanitized_slots.is_empty():
		return
	var max_cars := _director.get_max_active_cars()
	var target_count := clampi(sanitized_slots.size(), 1, max_cars)
	var next := SceneLoader.clone_scene(_director.active_scene)
	next.overrides.erase("customFleetSlots")
	var updated := SceneLoader.update_scene_toy_box(
		next,
		{
			"fleetId": "custom",
			"customFleetSlots": sanitized_slots,
			"carCount": target_count,
		},
		catalog
	)
	_director.load_scene(updated)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _resolve_pack_name() -> String:
	var clean := _pack_name.strip_edges()
	return clean if not clean.is_empty() else "Custom Pack"


func _get_catalog() -> SceneCatalogLoader.SceneCatalogData:
	if _director != null and _director.scene_catalog != null:
		return _director.scene_catalog
	return SceneCatalogLoader.load_catalog()


func _emit_toast(msg: String) -> void:
	toast_requested.emit(msg)


static func _make_default_view_state(lighting_mode: String) -> Dictionary:
	var angles := CameraModes.get_garage_preset_angles("three-quarter")
	return {
		"lightingMode": "night" if lighting_mode == "night" else "day",
		"cameraPreset": "three-quarter",
		"autoSpin": true,
		"lightsActive": true,
		"orbitYaw": float(angles["yaw"]),
		"orbitPitch": float(angles["pitch"]),
		"zoomDist": float(angles["distance"]),
		"viewportBiasX": DEFAULT_BIAS_X,
		"viewportBiasY": DEFAULT_BIAS_Y,
		"transitionDir": "none",
		"transitionNonce": 0,
	}


static func _duplicate_slots(slots: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in slots:
		out.append(s.duplicate(true))
	return out
