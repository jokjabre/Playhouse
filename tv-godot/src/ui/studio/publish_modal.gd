class_name PublishModal extends Control
## Reusable Bright Playful Toybox modal for publishing either a Community Scene
## or a Community Car Pack to Firestore via CommunityScenesClient / CommunityPacksClient.

signal published(kind: String, result: Variant)
signal closed()

const MODE_SCENE: String = "scene"
const MODE_PACK: String = "pack"
const MAX_SCENE_DESC: int = 140
const MAX_PACK_DESC: int = 240
const MAX_SCENE_TAGS: int = 6
const MAX_PACK_TAGS: int = 8

var _mode: String = MODE_SCENE
var _scene: SceneTypes.SceneData = null
var _pack_dict: Dictionary = {}
var _community_scenes: CommunityScenesClient = null
var _community_packs: CommunityPacksClient = null
var _thumbnail_capturer: SceneThumbnailCapturer = null
var _submitting: bool = false

var _heading_label: Label = null
var _subheading_label: Label = null
var _title_edit: LineEdit = null
var _author_edit: LineEdit = null
var _desc_edit: TextEdit = null
var _tags_edit: LineEdit = null
var _error_label: Label = null
var _status_label: Label = null
var _publish_btn: ToyboxWidgets.ToyButton = null
var _cancel_btn: ToyboxWidgets.ToyButton = null


func _init() -> void:
	name = "PublishModal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	ToyboxTheme.apply_to_control(self)
	_build_ui()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func open_for_scene(
	scene: SceneTypes.SceneData,
	community_scenes: CommunityScenesClient,
	thumbnail_capturer: SceneThumbnailCapturer = null
) -> void:
	_mode = MODE_SCENE
	_scene = SceneLoader.clone_scene(scene) if scene != null else SceneLoader.get_default_factory_scene()
	_pack_dict = {}
	_community_scenes = community_scenes
	_community_packs = null
	_thumbnail_capturer = thumbnail_capturer
	_submitting = false

	_heading_label.text = "Publish Community Scene"
	_subheading_label.text = "Share your stage, rules, track, and look with other Playhouse hosts."
	_title_edit.text = _scene.name
	_desc_edit.text = _scene.description
	_tags_edit.text = ", ".join(_scene.tags)
	_error_label.text = ""
	_status_label.text = _build_offline_notice(_is_client_configured(community_scenes))
	_set_submitting_state(false)
	visible = true
	if is_inside_tree() and _title_edit != null:
		_title_edit.grab_focus()


func open_for_pack(pack_dict: Dictionary, community_packs: CommunityPacksClient) -> void:
	_mode = MODE_PACK
	_scene = null
	_pack_dict = pack_dict.duplicate(true)
	_community_scenes = null
	_community_packs = community_packs
	_submitting = false

	_heading_label.text = "Publish Community Car Pack"
	_subheading_label.text = "Share your custom cars, paints, wheels, and roles."
	_title_edit.text = str(_pack_dict.get("name", _pack_dict.get("title", "")))
	_desc_edit.text = str(_pack_dict.get("description", ""))
	_tags_edit.text = _format_tags(_pack_dict.get("tags", []))
	_error_label.text = ""
	_status_label.text = _build_offline_notice(_is_client_configured(community_packs))
	_set_submitting_state(false)
	visible = true
	if is_inside_tree() and _title_edit != null:
		_title_edit.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	_submitting = false
	closed.emit()


func handle_back() -> bool:
	if not visible:
		return false
	close()
	return true


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = ToyboxTheme.OVERLAY_SCRIM
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(scrim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(560.0, 0.0)
	card.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 24, 4, 10)
	)
	center.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	_heading_label = Label.new()
	_heading_label.text = "Publish"
	_heading_label.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	_heading_label.add_theme_font_size_override("font_size", 26)
	_heading_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	vbox.add_child(_heading_label)

	_subheading_label = Label.new()
	_subheading_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subheading_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_subheading_label.add_theme_font_size_override("font_size", 15)
	_subheading_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vbox.add_child(_subheading_label)

	_status_label = Label.new()
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", ToyboxTheme.ACCENT_TANGERINE)
	vbox.add_child(_status_label)

	vbox.add_child(_make_field_label("Title (2–48 chars)"))
	_title_edit = _make_line_edit("Give your creation a catchy title", 48)
	vbox.add_child(_title_edit)

	vbox.add_child(_make_field_label("Author Name (1–24 chars)"))
	_author_edit = _make_line_edit("Your name or handle", 24)
	vbox.add_child(_author_edit)

	vbox.add_child(_make_field_label("Description (optional)"))
	_desc_edit = TextEdit.new()
	_desc_edit.custom_minimum_size = Vector2(0.0, 92.0)
	_desc_edit.placeholder_text = "Describe what makes it fun to race!"
	_desc_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_desc_edit.add_theme_stylebox_override("normal", ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.BORDER_INK, 14, 2, 2))
	_desc_edit.add_theme_stylebox_override("focus", ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.ACCENT_SKY, 14, 3, 4))
	_desc_edit.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	_desc_edit.add_theme_color_override("caret_color", ToyboxTheme.INK_DARK)
	vbox.add_child(_desc_edit)

	vbox.add_child(_make_field_label("Tags (comma-separated)"))
	_tags_edit = _make_line_edit("stunts, water, sunset, police", 140)
	vbox.add_child(_tags_edit)

	_error_label = Label.new()
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.custom_minimum_size = Vector2(0.0, 22.0)
	_error_label.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	_error_label.add_theme_font_size_override("font_size", 15)
	_error_label.add_theme_color_override("font_color", ToyboxTheme.ACCENT_RED)
	vbox.add_child(_error_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_row)

	_cancel_btn = ToyboxWidgets.ToyButton.make("Cancel", ToyboxTheme.INK_MUTED, "close", Color.WHITE, 50.0)
	_cancel_btn.custom_minimum_size = Vector2(130.0, 50.0)
	_cancel_btn.pressed.connect(close)
	btn_row.add_child(_cancel_btn)

	_publish_btn = ToyboxWidgets.ToyButton.make("Publish", ToyboxTheme.ACCENT_MINT, "upload", Color.WHITE, 50.0)
	_publish_btn.custom_minimum_size = Vector2(160.0, 50.0)
	_publish_btn.pressed.connect(_on_submit_pressed)
	btn_row.add_child(_publish_btn)


func _make_field_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	return lbl


func _make_line_edit(placeholder: String, max_len: int) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.max_length = max_len
	edit.custom_minimum_size = Vector2(0.0, 44.0)
	return edit


# ---------------------------------------------------------------------------
# Validation & Submit
# ---------------------------------------------------------------------------

func _on_submit_pressed() -> void:
	if _submitting:
		return

	var title := _title_edit.text.strip_edges()
	if title.length() < 2 or title.length() > 48:
		_show_error("Title must be between 2 and 48 characters.")
		return

	var author_name := _author_edit.text.strip_edges()
	if author_name.length() < 1 or author_name.length() > 24:
		_show_error("Author name must be between 1 and 24 characters.")
		return

	var max_desc := MAX_SCENE_DESC if _mode == MODE_SCENE else MAX_PACK_DESC
	var max_tags := MAX_SCENE_TAGS if _mode == MODE_SCENE else MAX_PACK_TAGS
	var description := _desc_edit.text.strip_edges().substr(0, max_desc)
	var tags := _parse_tags(_tags_edit.text, max_tags)

	if _mode == MODE_SCENE:
		_submit_scene(title, author_name, description, tags)
	else:
		_submit_pack(title, author_name, description, tags)


func _submit_scene(title: String, author_name: String, description: String, tags: Array[String]) -> void:
	if not _is_client_configured(_community_scenes):
		_show_error("Cloud community is offline or not configured on this device.")
		return
	if _scene == null:
		_show_error("No active scene is available to publish.")
		return

	_error_label.text = ""
	_set_submitting_state(true)
	var existing_img := str(_scene.thumbnail_hint.get("imageData", "")).strip_edges()
	if existing_img.is_empty() and _thumbnail_capturer != null and _thumbnail_capturer.can_capture():
		_thumbnail_capturer.capture_current_scene_thumbnail(func(image_data: String) -> void:
			if not image_data.is_empty() and _scene != null:
				_scene.thumbnail_hint["imageData"] = image_data
			_dispatch_publish_scene(title, author_name, description, tags)
		)
		return
	_dispatch_publish_scene(title, author_name, description, tags)


func _dispatch_publish_scene(title: String, author_name: String, description: String, tags: Array[String]) -> void:
	if _scene == null or _community_scenes == null:
		_set_submitting_state(false)
		return
	var payload := {
		"title": title,
		"authorName": author_name,
		"description": description,
		"tags": tags,
		"scene": _scene,
	}
	_community_scenes.publish_scene(payload, func(ok: bool, result: Variant, err: String) -> void:
		_set_submitting_state(false)
		if not ok:
			_show_error(err if not err.is_empty() else "Could not publish scene right now.")
			return
		published.emit(MODE_SCENE, result)
		close()
	)


func _submit_pack(title: String, author_name: String, description: String, tags: Array[String]) -> void:
	if not _is_client_configured(_community_packs):
		_show_error("Cloud community is offline or not configured on this device.")
		return
	var slots_v: Variant = _pack_dict.get("slots", [])
	if not (slots_v is Array) or (slots_v as Array).is_empty():
		_show_error("Car pack must contain at least one valid car slot.")
		return

	_error_label.text = ""
	_set_submitting_state(true)
	var payload := {
		"title": title,
		"authorName": author_name,
		"description": description,
		"tags": tags,
		"slots": (slots_v as Array).duplicate(true),
	}
	_community_packs.publish_pack(payload, func(ok: bool, record: Dictionary, err: String) -> void:
		_set_submitting_state(false)
		if not ok:
			_show_error(err if not err.is_empty() else "Could not publish car pack right now.")
			return
		published.emit(MODE_PACK, record)
		close()
	)


func _set_submitting_state(busy: bool) -> void:
	_submitting = busy
	if _publish_btn != null:
		_publish_btn.disabled = busy
		_publish_btn.text = "Publishing..." if busy else "Publish"
	if _cancel_btn != null:
		_cancel_btn.disabled = busy


func _show_error(message: String) -> void:
	if _error_label != null:
		_error_label.text = message


static func _is_client_configured(community_client: Variant) -> bool:
	if community_client == null:
		return false
	var rest: Variant = community_client.get("client")
	return rest is FirebaseRestClient and (rest as FirebaseRestClient).is_configured()


static func _build_offline_notice(configured: bool) -> String:
	if configured:
		return ""
	return "Offline mode: Community cloud is not configured on this device."


static func _parse_tags(raw: String, max_count: int) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for part in raw.split(","):
		var clean := part.strip_edges().to_lower().substr(0, 24)
		if clean.is_empty() or seen.has(clean):
			continue
		seen[clean] = true
		out.append(clean)
		if out.size() >= max_count:
			break
	return out


static func _format_tags(raw_tags: Variant) -> String:
	if not (raw_tags is Array):
		return ""
	var parts := PackedStringArray()
	for t in raw_tags as Array:
		var clean := str(t).strip_edges()
		if not clean.is_empty():
			parts.append(clean)
	return ", ".join(parts)
