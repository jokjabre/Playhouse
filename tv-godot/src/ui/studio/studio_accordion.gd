class_name StudioAccordion extends RefCounted
## Shared collapsible accordion & compact slider builders for DesignStudioDrawer
## sections so all power-user controls share one Bright Playful Toybox style
## with zero nested ScrollContainers.


static func make_section(
	title: String,
	accent: Color,
	expanded: bool,
	scroll: ScrollContainer = null,
	on_toggled: Callable = Callable()
) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.BORDER_INK, 14, 2, 3)
	)

	var outer := MarginContainer.new()
	outer.add_theme_constant_override("margin_left", 10)
	outer.add_theme_constant_override("margin_right", 10)
	outer.add_theme_constant_override("margin_top", 8)
	outer.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(outer)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 8)
	outer.add_child(vbox)

	var hdr_btn := Button.new()
	hdr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_btn.custom_minimum_size = Vector2(0.0, 38.0)
	hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	hdr_btn.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	hdr_btn.add_theme_font_size_override("font_size", 15)
	hdr_btn.add_theme_stylebox_override("normal", ToyboxTheme.make_button_style(accent, ToyboxTheme.BORDER_INK, 12, 2))
	hdr_btn.add_theme_stylebox_override("hover", ToyboxTheme.make_button_style(accent.lightened(0.08), ToyboxTheme.BORDER_INK, 12, 2))
	hdr_btn.add_theme_stylebox_override("pressed", ToyboxTheme.make_button_style(accent, ToyboxTheme.BORDER_INK, 12, 1, true))
	hdr_btn.add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(12))
	hdr_btn.add_theme_color_override("font_color", Color.WHITE)
	hdr_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	hdr_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	hdr_btn.add_theme_color_override("font_focus_color", Color.WHITE)
	vbox.add_child(hdr_btn)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	body.visible = expanded
	vbox.add_child(body)

	var state := {"expanded": expanded}
	hdr_btn.text = format_header(title, expanded)
	hdr_btn.pressed.connect(func() -> void:
		var next_expanded: bool = not bool(state["expanded"])
		state["expanded"] = next_expanded
		body.visible = next_expanded
		hdr_btn.text = format_header(title, next_expanded)
		if on_toggled.is_valid():
			on_toggled.call(next_expanded)
	)

	if scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, hdr_btn)

	return {"panel": panel, "header": hdr_btn, "body": body}


static func format_header(title: String, expanded: bool) -> String:
	return "%s  %s" % ["▼" if expanded else "▶", title]


static func make_compact_slider(
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	current_v: float,
	fmt: String,
	title_width: float = 122.0,
	val_width: float = 56.0,
	row_height: float = 38.0
) -> ToyboxWidgets.ToySliderRow:
	var row := ToyboxWidgets.ToySliderRow.new(label_text, min_v, max_v, step_v, current_v)
	row.custom_minimum_size = Vector2(0.0, row_height)
	row.add_theme_constant_override("separation", 6)
	row.title_label.custom_minimum_size = Vector2(title_width, 0.0)
	row.title_label.add_theme_font_size_override("font_size", 14)
	row.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.btn_minus.custom_minimum_size = Vector2(28.0, 30.0)
	row.btn_plus.custom_minimum_size = Vector2(28.0, 30.0)
	row.val_label.custom_minimum_size = Vector2(val_width, 0.0)
	row.val_label.add_theme_font_size_override("font_size", 13)
	row.val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.val_label.text = fmt % current_v
	row.value_changed.connect(func(v: float) -> void:
		row.val_label.text = fmt % v
	)
	return row


static func make_sub_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	return lbl


static func make_flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	return flow


static func clear_container(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
