class_name SettingsLibraryTab extends Control
## Library & Storage settings tab for SettingsModalOverlay:
## - JSON Import / Export for Active Scene & Saved Car Packs
## - Clear Community Cache (community_scenes & community_packs)
## - Reset to Factory Defaults with 2-step inline confirmation

signal library_changed()
signal prefs_changed()
signal toast_requested(msg: String)

var _director: ShowDirector = null
var _library_store: UserLibraryStore = null
var _device_prefs: DevicePrefs = null
var _community_scenes: Variant = null
var _community_packs: Variant = null
var _perf_scaler: TvPerfScaler = null

var _export_scene_btn: ToyboxWidgets.ToyButton = null
var _export_packs_btn: ToyboxWidgets.ToyButton = null
var _json_input: TextEdit = null
var _import_scene_btn: ToyboxWidgets.ToyButton = null
var _import_pack_btn: ToyboxWidgets.ToyButton = null
var _validation_lbl: Label = null

var _clear_cache_btn: ToyboxWidgets.ToyButton = null
var _reset_start_btn: ToyboxWidgets.ToyButton = null
var _reset_confirm_box: HBoxContainer = null
var _reset_confirm_btn: ToyboxWidgets.ToyButton = null
var _reset_cancel_btn: ToyboxWidgets.ToyButton = null
var _confirming_reset: bool = false


func _init() -> void:
	name = "SettingsLibraryTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	ToyboxTheme.apply_to_control(self)
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		wire_focus()


func bind_runtime(ctx: Dictionary) -> void:
	_director = ctx.get("director", null) as ShowDirector
	_library_store = ctx.get("library_store", null) as UserLibraryStore
	_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
	_community_scenes = ctx.get("community_scenes", null)
	_community_packs = ctx.get("community_packs", null)
	_perf_scaler = ctx.get("perf_scaler", null) as TvPerfScaler
	refresh()


func refresh() -> void:
	cancel_reset_confirmation()
	if _export_packs_btn != null:
		var pack_count: int = _library_store.list_car_packs().size() if _library_store != null else 0
		_export_packs_btn.text = (
			"Export Saved Packs (%d)" % pack_count
			if pack_count > 0
			else "Export Saved Packs (0)"
		)
	wire_focus()


func is_confirming_reset() -> bool:
	return _confirming_reset


func cancel_reset_confirmation() -> void:
	_confirming_reset = false
	if _reset_start_btn != null:
		_reset_start_btn.visible = true
	if _reset_confirm_box != null:
		_reset_confirm_box.visible = false
	wire_focus()


func get_primary_focus_control() -> Control:
	return _export_scene_btn


func wire_focus() -> void:
	if not is_inside_tree():
		return
	ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_in_tree([_export_scene_btn, _export_packs_btn]), true)
	ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_in_tree([_import_scene_btn, _import_pack_btn]), true)
	if _confirming_reset:
		ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_in_tree([_reset_confirm_btn, _reset_cancel_btn]), true)


static func _filter_in_tree(controls: Array) -> Array[Control]:
	var out: Array[Control] = []
	for c in controls:
		if c is Control and (c as Control).is_inside_tree():
			out.append(c as Control)
	return out


func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var scroll_margin := MarginContainer.new()
	scroll_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_margin.add_theme_constant_override("margin_left", 4)
	scroll_margin.add_theme_constant_override("margin_right", 12)
	scroll_margin.add_theme_constant_override("margin_top", 8)
	scroll_margin.add_theme_constant_override("margin_bottom", 18)
	scroll.add_child(scroll_margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 16)
	scroll_margin.add_child(vbox)

	# 1. JSON Import / Export
	var io_card := _make_card("JSON Import / Export", Color.WHITE, "Back up or share scenes and custom car packs as JSON.")
	vbox.add_child(io_card)
	var io_box := io_card.get_child(0) as VBoxContainer

	var export_row := HBoxContainer.new()
	export_row.add_theme_constant_override("separation", 12)
	io_box.add_child(export_row)

	_export_scene_btn = ToyboxWidgets.ToyButton.make("Export Active Scene", ToyboxTheme.ACCENT_SKY, "upload", Color.WHITE, 44.0)
	_export_scene_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_export_scene_btn.pressed.connect(_on_export_scene_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _export_scene_btn)
	export_row.add_child(_export_scene_btn)

	_export_packs_btn = ToyboxWidgets.ToyButton.make("Export Saved Packs", ToyboxTheme.ACCENT_MINT, "upload", Color.WHITE, 44.0)
	_export_packs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_export_packs_btn.pressed.connect(_on_export_packs_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _export_packs_btn)
	export_row.add_child(_export_packs_btn)

	_json_input = TextEdit.new()
	_json_input.custom_minimum_size = Vector2(0.0, 118.0)
	_json_input.placeholder_text = "Paste a Playhouse Scene JSON or Car Pack JSON here..."
	_json_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_json_input.add_theme_stylebox_override("normal", ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 12, 2, 2))
	_json_input.add_theme_stylebox_override("focus", ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.ACCENT_SKY, 12, 3, 4))
	_json_input.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	_json_input.add_theme_color_override("caret_color", ToyboxTheme.INK_DARK)
	_json_input.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_json_input.add_theme_font_size_override("font_size", 14)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _json_input)
	io_box.add_child(_json_input)

	var import_row := HBoxContainer.new()
	import_row.add_theme_constant_override("separation", 12)
	io_box.add_child(import_row)

	_import_scene_btn = ToyboxWidgets.ToyButton.make("Import Scene", ToyboxTheme.ACCENT_TANGERINE, "download", Color.WHITE, 44.0)
	_import_scene_btn.custom_minimum_size = Vector2(180.0, 44.0)
	_import_scene_btn.pressed.connect(_on_import_scene_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _import_scene_btn)
	import_row.add_child(_import_scene_btn)

	_import_pack_btn = ToyboxWidgets.ToyButton.make("Import Pack", ToyboxTheme.ACCENT_GRAPE, "download", Color.WHITE, 44.0)
	_import_pack_btn.custom_minimum_size = Vector2(180.0, 44.0)
	_import_pack_btn.pressed.connect(_on_import_pack_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _import_pack_btn)
	import_row.add_child(_import_pack_btn)

	_validation_lbl = Label.new()
	_validation_lbl.text = ""
	_validation_lbl.visible = false
	_validation_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_validation_lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	_validation_lbl.add_theme_font_size_override("font_size", 14)
	io_box.add_child(_validation_lbl)

	# 2. Cache & Reset
	var reset_card := _make_card("Community Cache & Factory Reset", Color.WHITE, "Clear cached community browsing items or restore factory defaults.")
	vbox.add_child(reset_card)
	var reset_box := reset_card.get_child(0) as VBoxContainer

	var cache_row := HBoxContainer.new()
	cache_row.add_theme_constant_override("separation", 12)
	reset_box.add_child(cache_row)

	_clear_cache_btn = ToyboxWidgets.ToyButton.make("Clear Community Cache", ToyboxTheme.ACCENT_SKY, "trash", Color.WHITE, 44.0)
	_clear_cache_btn.custom_minimum_size = Vector2(240.0, 44.0)
	_clear_cache_btn.pressed.connect(_on_clear_cache_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _clear_cache_btn)
	cache_row.add_child(_clear_cache_btn)

	_reset_start_btn = ToyboxWidgets.ToyButton.make("Reset to Factory Defaults", ToyboxTheme.ACCENT_RED, "trash", Color.WHITE, 44.0)
	_reset_start_btn.custom_minimum_size = Vector2(250.0, 44.0)
	_reset_start_btn.pressed.connect(_on_reset_start_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _reset_start_btn)
	cache_row.add_child(_reset_start_btn)

	_reset_confirm_box = HBoxContainer.new()
	_reset_confirm_box.visible = false
	_reset_confirm_box.add_theme_constant_override("separation", 12)
	reset_box.add_child(_reset_confirm_box)

	var warn_lbl := Label.new()
	warn_lbl.text = "Delete all saved scenes, packs, favorites, and device prefs?"
	warn_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	warn_lbl.add_theme_font_size_override("font_size", 14)
	warn_lbl.add_theme_color_override("font_color", ToyboxTheme.ACCENT_RED.darkened(0.15))
	_reset_confirm_box.add_child(warn_lbl)

	_reset_confirm_btn = ToyboxWidgets.ToyButton.make("Confirm Reset", ToyboxTheme.ACCENT_RED, "check", Color.WHITE, 44.0)
	_reset_confirm_btn.custom_minimum_size = Vector2(160.0, 44.0)
	_reset_confirm_btn.pressed.connect(_on_reset_confirm_pressed)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _reset_confirm_btn)
	_reset_confirm_box.add_child(_reset_confirm_btn)

	_reset_cancel_btn = ToyboxWidgets.ToyButton.make("Cancel", ToyboxTheme.INK_MUTED, "close", Color.WHITE, 44.0)
	_reset_cancel_btn.custom_minimum_size = Vector2(120.0, 44.0)
	_reset_cancel_btn.pressed.connect(cancel_reset_confirmation)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _reset_cancel_btn)
	_reset_confirm_box.add_child(_reset_cancel_btn)


func _make_card(title: String, bg_col: Color, subtitle: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := ToyboxTheme.make_panel_style(bg_col, ToyboxTheme.BORDER_INK, 16, 2, 3)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	card.add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var title_lbl := Label.new()
	title_lbl.text = title
	title_lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	box.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = subtitle
	sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub_lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	box.add_child(sub_lbl)
	return card


func _set_validation_feedback(msg: String, is_ok: bool) -> void:
	if _validation_lbl == null:
		return
	_validation_lbl.visible = not msg.is_empty()
	_validation_lbl.text = msg
	_validation_lbl.add_theme_color_override(
		"font_color",
		ToyboxTheme.ACCENT_MINT.darkened(0.2) if is_ok else ToyboxTheme.ACCENT_RED
	)


func _copy_to_clipboard(text: String) -> void:
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(text)


func _on_export_scene_pressed() -> void:
	var scene: SceneTypes.SceneData = (
		_director.active_scene
		if _director != null and _director.active_scene != null
		else SceneLoader.get_default_factory_scene()
	)
	var json_str: String = UserLibraryStore.export_scene_json(scene)
	if json_str.is_empty():
		_set_validation_feedback("Could not serialize active scene.", false)
		return
	_copy_to_clipboard(json_str)
	_set_validation_feedback("Copied active scene '%s' to clipboard." % scene.name, true)
	toast_requested.emit("Active scene JSON copied to clipboard")


func _on_export_packs_pressed() -> void:
	if _library_store == null:
		_set_validation_feedback("Library store unavailable.", false)
		return
	var packs: Array[Dictionary] = _library_store.list_car_packs()
	if packs.is_empty():
		_set_validation_feedback("No saved custom car packs to export yet.", false)
		toast_requested.emit("No saved custom car packs to export")
		return

	var json_out: String = ""
	if packs.size() == 1:
		json_out = UserLibraryStore.export_pack_json(packs[0])
	else:
		var exported_list: Array[Dictionary] = []
		for p in packs:
			var single_str: String = UserLibraryStore.export_pack_json(p)
			if single_str.is_empty():
				continue
			var parsed: Variant = JSON.parse_string(single_str)
			if parsed is Dictionary:
				exported_list.append(parsed as Dictionary)
		json_out = JSON.stringify({"packs": exported_list}, "\t")

	if json_out.is_empty():
		_set_validation_feedback("Could not serialize saved car packs.", false)
		return
	_copy_to_clipboard(json_out)
	_set_validation_feedback("Copied %d saved car pack(s) to clipboard." % packs.size(), true)
	toast_requested.emit("Saved car packs copied to clipboard")


func _on_import_scene_pressed() -> void:
	var raw_text: String = _json_input.text if _json_input != null else ""
	var res: Dictionary = UserLibraryStore.import_scene_json(raw_text)
	if not bool(res.get("ok", false)):
		var err: String = str(res.get("error", "Invalid scene JSON"))
		_set_validation_feedback(err, false)
		toast_requested.emit(err)
		return

	var imported_scene: SceneTypes.SceneData = res.get("scene", null) as SceneTypes.SceneData
	if imported_scene == null:
		_set_validation_feedback("Scene import failed validation.", false)
		return

	var final_scene: SceneTypes.SceneData = imported_scene
	if _library_store != null:
		var saved: SceneTypes.SceneData = _library_store.save_user_scene(imported_scene)
		if saved != null:
			final_scene = saved
	if _director != null:
		_director.load_scene(final_scene)
		_director.resume()

	if _json_input != null:
		_json_input.text = ""
	var ok_msg: String = "Imported scene '%s'!" % final_scene.name
	_set_validation_feedback(ok_msg, true)
	library_changed.emit()
	toast_requested.emit(ok_msg)


func _on_import_pack_pressed() -> void:
	var raw_text: String = _json_input.text if _json_input != null else ""
	var res: Dictionary = UserLibraryStore.import_pack_json(raw_text)
	if bool(res.get("ok", false)):
		var pack: Dictionary = res.get("pack", {}) as Dictionary
		_save_imported_packs([pack])
		return

	var multi_packs: Array[Dictionary] = _try_parse_pack_collection(raw_text)
	if not multi_packs.is_empty():
		_save_imported_packs(multi_packs)
		return

	var err: String = str(res.get("error", "Invalid car pack JSON"))
	_set_validation_feedback(err, false)
	toast_requested.emit(err)


func _try_parse_pack_collection(raw_text: String) -> Array[Dictionary]:
	var clean: String = raw_text.strip_edges()
	if clean.is_empty():
		return []
	var parsed: Variant = JSON.parse_string(clean)
	var items: Array = []
	if parsed is Array:
		items = parsed as Array
	elif parsed is Dictionary and (parsed as Dictionary).get("packs", null) is Array:
		items = (parsed as Dictionary)["packs"] as Array
	else:
		return []

	var valid: Array[Dictionary] = []
	for item in items:
		if not (item is Dictionary):
			continue
		var single_res: Dictionary = UserLibraryStore.import_pack_json(JSON.stringify(item))
		if bool(single_res.get("ok", false)):
			var p: Dictionary = single_res.get("pack", {}) as Dictionary
			if not p.is_empty():
				valid.append(p)
	return valid


func _save_imported_packs(packs: Array[Dictionary]) -> void:
	var count: int = 0
	var last_name: String = "Car Pack"
	for p in packs:
		if _library_store != null:
			var saved: Dictionary = _library_store.save_car_pack(p)
			if not saved.is_empty():
				count += 1
				last_name = str(saved.get("name", last_name))
		else:
			count += 1
			last_name = str(p.get("name", last_name))
	if count <= 0:
		_set_validation_feedback("Could not save imported car pack.", false)
		return
	if _json_input != null:
		_json_input.text = ""
	var ok_msg: String = (
		"Imported car pack '%s'!" % last_name
		if count == 1
		else "Imported %d car packs!" % count
	)
	_set_validation_feedback(ok_msg, true)
	refresh()
	library_changed.emit()
	toast_requested.emit(ok_msg)


func _on_clear_cache_pressed() -> void:
	var cleared_any: bool = false
	if _community_scenes != null and _community_scenes.has_method(&"clear_cache"):
		_community_scenes.call(&"clear_cache")
		cleared_any = true
	if _community_packs != null and _community_packs.has_method(&"clear_cache"):
		_community_packs.call(&"clear_cache")
		cleared_any = true
	_set_validation_feedback(
		"Cleared local community scenes & packs cache." if cleared_any else "Community cache cleared.",
		true
	)
	library_changed.emit()
	toast_requested.emit("Community cache cleared")


func _on_reset_start_pressed() -> void:
	_confirming_reset = true
	if _reset_start_btn != null:
		_reset_start_btn.visible = false
	if _reset_confirm_box != null:
		_reset_confirm_box.visible = true
	wire_focus()
	if is_inside_tree() and _reset_cancel_btn != null:
		_reset_cancel_btn.grab_focus()


func _on_reset_confirm_pressed() -> void:
	if _library_store != null:
		_library_store.reset_all()
	if _device_prefs != null:
		_device_prefs.clear()
	if _perf_scaler != null:
		_perf_scaler.set_quality_mode("auto")
		_perf_scaler.set_fps_cap(60)
	if _director != null:
		_director.set_auto_variety(false)
		_director.set_quality_mode("auto")
		var factory: SceneTypes.SceneData = SceneLoader.load_factory_scene()
		_director.load_scene(factory)
		_director.resume()
	cancel_reset_confirmation()
	refresh()
	_set_validation_feedback("Restored factory defaults.", true)
	library_changed.emit()
	prefs_changed.emit()
	toast_requested.emit("Reset to factory defaults")
