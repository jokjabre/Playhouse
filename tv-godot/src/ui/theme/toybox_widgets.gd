class_name ToyboxWidgets extends RefCounted

class ToyButton extends Button:
	var accent_color: Color = ToyboxTheme.ACCENT_SKY
	var text_color_override: Color = Color.WHITE
	var icon_name: String = ""
	var pressed_accent: Color = Color.WHITE
	
	static func make(label_text: String, fill: Color = ToyboxTheme.ACCENT_SKY, p_icon_name: String = "", text_color: Color = Color.WHITE, min_h: float = 48.0) -> ToyButton:
		var btn := ToyButton.new()
		btn.text = label_text
		btn.accent_color = fill
		btn.text_color_override = text_color
		btn.icon_name = p_icon_name
		btn.custom_minimum_size = Vector2(0, min_h)
		btn.flat = false
		btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		
		if p_icon_name != "":
			var tex = ToyboxTheme.get_icon(p_icon_name)
			if tex != null:
				btn.icon = tex
				btn.expand_icon = true
		
		btn._update_styles()
		btn.pressed.connect(btn._on_pressed_effect)
		return btn
	
	func _update_styles() -> void:
		var icon_only: bool = text.is_empty() and icon != null
		var normal_sb := ToyboxTheme.make_button_style(accent_color)
		var hover_sb := ToyboxTheme.make_button_style(accent_color.lightened(0.1))
		var pressed_sb := ToyboxTheme.make_button_style(accent_color.darkened(0.15), ToyboxTheme.BORDER_INK, 16, 1, true)
		if icon_only:
			icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			var pad: float = 8.0 if (custom_minimum_size.y > 0.0 and custom_minimum_size.y <= 36.0) else 10.0
			for sb in [normal_sb, hover_sb, pressed_sb]:
				sb.content_margin_left = pad
				sb.content_margin_right = pad
				sb.content_margin_top = pad
				sb.content_margin_bottom = pad
		add_theme_stylebox_override("normal", normal_sb)
		add_theme_stylebox_override("hover", hover_sb)
		add_theme_stylebox_override("pressed", pressed_sb)
		add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style())
		add_theme_color_override("font_color", text_color_override)
		add_theme_color_override("font_hover_color", text_color_override)
		add_theme_color_override("font_pressed_color", text_color_override)
		add_theme_color_override("font_focus_color", text_color_override)
		add_theme_color_override("icon_normal_color", text_color_override)
		add_theme_color_override("icon_hover_color", text_color_override)
		add_theme_color_override("icon_pressed_color", text_color_override)
		add_theme_color_override("icon_focus_color", text_color_override)
	
	func _on_pressed_effect() -> void:
		pass


class ToyCard extends Button:
	var art_container: Control
	var title_label: Label
	var subtitle_label: Label
	var badge_label: Label
	var is_selected: bool = false
	var bg_panel: PanelContainer
	
	func _init() -> void:
		flat = true
		custom_minimum_size = Vector2(220, 260)
		
		bg_panel = PanelContainer.new()
		bg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_panel.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, ToyboxTheme.BORDER_INK, 18, 3, 5))
		bg_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(bg_panel)
		
		var vbox := VBoxContainer.new()
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.add_theme_constant_override("separation", 8)
		vbox.offset_left = 12
		vbox.offset_right = -12
		vbox.offset_top = 12
		vbox.offset_bottom = -12
		add_child(vbox)
		
		art_container = Control.new()
		art_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_container.custom_minimum_size = Vector2(0, 130)
		vbox.add_child(art_container)
		
		title_label = Label.new()
		title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_label.add_theme_font_override("font", ToyboxTheme.get_font_bold())
		title_label.add_theme_font_size_override("font_size", 20)
		title_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
		vbox.add_child(title_label)
		
		subtitle_label = Label.new()
		subtitle_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		subtitle_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
		subtitle_label.add_theme_font_size_override("font_size", 14)
		subtitle_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
		vbox.add_child(subtitle_label)
		
		add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(18))
		focus_entered.connect(_on_focus)
		focus_exited.connect(_on_unfocus)
		mouse_entered.connect(_on_hover_enter)
		mouse_exited.connect(_on_unfocus)
	
	func get_art_container() -> Control:
		return art_container
	
	func set_selected(selected: bool) -> void:
		is_selected = selected
		_refresh_card_panel()
	
	func _on_focus() -> void:
		var bg := ToyboxTheme.BG_SKY.lerp(Color(1.0, 0.985, 0.90), 0.35)
		bg_panel.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(bg, ToyboxTheme.FOCUS_GOLD, 18, 5, 8))
	
	func _on_hover_enter() -> void:
		if has_focus():
			return
		bg_panel.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(ToyboxTheme.BG_SKY, ToyboxTheme.ACCENT_SKY, 18, 4, 7))
	
	func _on_unfocus() -> void:
		if has_focus():
			_on_focus()
			return
		_refresh_card_panel()
	
	func _refresh_card_panel() -> void:
		var border := ToyboxTheme.ACCENT_SKY if is_selected else ToyboxTheme.BORDER_INK
		var width := 4 if is_selected else 3
		var fill := ToyboxTheme.BG_SKY if is_selected else ToyboxTheme.BG_CREAM
		bg_panel.add_theme_stylebox_override("panel", ToyboxTheme.make_panel_style(fill, border, 18, width, 5))


class ToyChip extends Button:
	var active_color: Color = ToyboxTheme.ACCENT_SKY
	var is_active: bool = false
	
	static func make(label_text: String, fill: Color = ToyboxTheme.ACCENT_SKY) -> ToyChip:
		var chip := ToyChip.new()
		chip.text = label_text
		chip.active_color = fill
		chip.toggle_mode = true
		chip.custom_minimum_size = Vector2(90, 40)
		chip._update_style()
		chip.toggled.connect(func(_b): chip._update_style())
		return chip
	
	func set_active(active: bool) -> void:
		button_pressed = active
		_update_style()
	
	func _update_style() -> void:
		var fill = active_color if button_pressed else Color.WHITE
		var border = ToyboxTheme.BORDER_INK if button_pressed else ToyboxTheme.INK_MUTED
		var text_col = Color.WHITE if button_pressed else ToyboxTheme.INK_DARK
		var dis_fill := Color("#E6EAF0")
		var dis_border := Color(ToyboxTheme.INK_MUTED, 0.45)
		var dis_text := Color(ToyboxTheme.INK_MUTED, 0.65)
		
		add_theme_stylebox_override("normal", ToyboxTheme.make_button_style(fill, border, 20, 2))
		add_theme_stylebox_override("hover", ToyboxTheme.make_button_style(fill.lightened(0.1), border, 20, 3))
		add_theme_stylebox_override("pressed", ToyboxTheme.make_button_style(fill, border, 20, 1, true))
		add_theme_stylebox_override("disabled", ToyboxTheme.make_panel_style(dis_fill, dis_border, 20, 2, 0))
		add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(20))
		add_theme_color_override("font_color", text_col)
		add_theme_color_override("font_hover_color", text_col)
		add_theme_color_override("font_pressed_color", text_col)
		add_theme_color_override("font_focus_color", text_col)
		add_theme_color_override("font_disabled_color", dis_text)


class ToySliderRow extends VBoxContainer:
	signal value_changed(val: float)
	
	var title_label: Label
	var val_label: Label
	var slider: HSlider
	var btn_minus: Button
	var btn_plus: Button
	
	func _init(label_text: String, min_v: float, max_v: float, step_v: float, current_v: float) -> void:
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 3)
		
		var header_row := HBoxContainer.new()
		header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header_row.add_theme_constant_override("separation", 8)
		add_child(header_row)
		
		title_label = Label.new()
		title_label.text = label_text
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
		title_label.add_theme_font_size_override("font_size", 13)
		title_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
		header_row.add_child(title_label)
		
		val_label = Label.new()
		val_label.text = str(current_v)
		val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val_label.size_flags_horizontal = Control.SIZE_SHRINK_END
		val_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		val_label.add_theme_font_override("font", ToyboxTheme.get_font_bold())
		val_label.add_theme_font_size_override("font_size", 13)
		val_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
		header_row.add_child(val_label)
		
		var control_row := HBoxContainer.new()
		control_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		control_row.custom_minimum_size = Vector2(0.0, 32.0)
		control_row.add_theme_constant_override("separation", 8)
		add_child(control_row)
		
		btn_minus = _make_step_button("-", func() -> void: slider.value -= step_v)
		control_row.add_child(btn_minus)
		
		slider = HSlider.new()
		slider.min_value = min_v
		slider.max_value = max_v
		slider.step = step_v
		slider.value = current_v
		slider.custom_minimum_size = Vector2(0.0, 30.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_slider_changed)
		control_row.add_child(slider)
		
		btn_plus = _make_step_button("+", func() -> void: slider.value += step_v)
		control_row.add_child(btn_plus)
	
	static func _make_step_button(glyph: String, on_press: Callable) -> Button:
		var btn := Button.new()
		btn.text = glyph
		btn.custom_minimum_size = Vector2(32.0, 30.0)
		btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		btn.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
		btn.add_theme_font_size_override("font_size", 18)
		btn.add_theme_stylebox_override("normal", _make_step_style(ToyboxTheme.INK_MUTED, false))
		btn.add_theme_stylebox_override("hover", _make_step_style(ToyboxTheme.INK_MUTED.lightened(0.14), false))
		btn.add_theme_stylebox_override("pressed", _make_step_style(ToyboxTheme.INK_MUTED, true))
		btn.add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(8))
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_color_override("font_pressed_color", Color.WHITE)
		btn.add_theme_color_override("font_focus_color", Color.WHITE)
		btn.pressed.connect(on_press)
		return btn
	
	static func _make_step_style(fill: Color, pressed: bool) -> StyleBoxFlat:
		var sb := ToyboxTheme.make_button_style(fill, ToyboxTheme.BORDER_INK, 8, 2, pressed)
		sb.set_border_width_all(2)
		sb.content_margin_left = 0.0
		sb.content_margin_right = 0.0
		sb.content_margin_top = 0.0
		sb.content_margin_bottom = 0.0
		return sb
	
	func set_value_silent(val: float) -> void:
		slider.set_block_signals(true)
		slider.value = val
		slider.set_block_signals(false)
		val_label.text = str(val)
	
	func _on_slider_changed(val: float) -> void:
		val_label.text = str(val)
		value_changed.emit(val)


class ToyToggleRow extends HBoxContainer:
	signal toggled(pressed: bool)
	
	var title_label: Label
	var check_btn: Button
	
	func _init(label_text: String, initial_pressed: bool = false) -> void:
		add_theme_constant_override("separation", 12)
		custom_minimum_size = Vector2(0, 50)
		
		title_label = Label.new()
		title_label.text = label_text
		title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
		title_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
		add_child(title_label)
		
		check_btn = Button.new()
		check_btn.toggle_mode = true
		check_btn.button_pressed = initial_pressed
		check_btn.custom_minimum_size = Vector2(96.0, 42.0)
		check_btn.focus_mode = Control.FOCUS_ALL
		check_btn.expand_icon = true
		check_btn.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
		check_btn.add_theme_font_size_override("font_size", 15)
		_sync_toggle_style(initial_pressed)
		check_btn.toggled.connect(func(b: bool) -> void:
			_sync_toggle_style(b)
			toggled.emit(b)
		)
		add_child(check_btn)
	
	func set_pressed_silent(val: bool) -> void:
		check_btn.set_block_signals(true)
		check_btn.button_pressed = val
		check_btn.set_block_signals(false)
		_sync_toggle_style(val)
	
	func _sync_toggle_style(active: bool) -> void:
		var fill: Color = ToyboxTheme.ACCENT_MINT if active else Color("#CBD5E1")
		var border: Color = ToyboxTheme.BORDER_INK if active else ToyboxTheme.INK_MUTED
		var text_col: Color = Color.WHITE if active else ToyboxTheme.INK_DARK
		check_btn.text = "ON" if active else "OFF"
		check_btn.icon = ToyboxTheme.get_icon("check") if active else null
		check_btn.add_theme_stylebox_override("normal", ToyboxTheme.make_button_style(fill, border, 21, 2))
		check_btn.add_theme_stylebox_override("hover", ToyboxTheme.make_button_style(fill.lightened(0.08), border, 21, 3))
		check_btn.add_theme_stylebox_override("pressed", ToyboxTheme.make_button_style(fill.darkened(0.08), border, 21, 1, true))
		check_btn.add_theme_stylebox_override("focus", ToyboxTheme.make_focus_style(21))
		check_btn.add_theme_color_override("font_color", text_col)
		check_btn.add_theme_color_override("font_hover_color", text_col)
		check_btn.add_theme_color_override("font_pressed_color", text_col)
		check_btn.add_theme_color_override("font_focus_color", text_col)
		check_btn.add_theme_color_override("icon_normal_color", text_col)
		check_btn.add_theme_color_override("icon_hover_color", text_col)
		check_btn.add_theme_color_override("icon_pressed_color", text_col)
		check_btn.add_theme_color_override("icon_focus_color", text_col)


class ToyToast extends PanelContainer:
	var _tween: Tween = null

	static func show_toast(parent_node: Node, text: String, accent: Color = ToyboxTheme.ACCENT_MINT, duration_sec: float = 2.4) -> void:
		if parent_node == null or not parent_node.is_inside_tree():
			return
		# Replace any existing toast so pills never stack or overlap.
		for child in parent_node.get_children():
			if child is ToyToast:
				var old_toast := child as ToyToast
				if old_toast._tween != null:
					old_toast._tween.kill()
					old_toast._tween = null
				parent_node.remove_child(child)
				child.queue_free()

		var toast := ToyToast.new()
		toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := ToyboxTheme.make_panel_style(ToyboxTheme.BG_CREAM, accent, 18, 3, 4)
		sb.content_margin_left = 20.0
		sb.content_margin_right = 20.0
		sb.content_margin_top = 10.0
		sb.content_margin_bottom = 10.0
		toast.add_theme_stylebox_override("panel", sb)

		var lbl := Label.new()
		lbl.text = text
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
		toast.add_child(lbl)

		toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
		toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
		toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		toast.offset_top = 16.0
		toast.offset_left = 0.0
		toast.offset_right = 0.0

		parent_node.add_child(toast)

		var tw := toast.create_tween()
		toast._tween = tw
		tw.tween_interval(duration_sec)
		tw.tween_property(toast, "modulate:a", 0.0, 0.35)
		tw.tween_callback(toast.queue_free)


class ToyTooltip extends PanelContainer:
	## Pure Control tooltip overlay avoiding Godot 4.4 embedded PopupPanel subwindows
	## (which trigger 'root:<Window>' tree_exited disconnect errors in Web release builds).
	const SHOW_DELAY_SEC: float = 0.4

	static var _host_layer: Control = null
	static var _instance: ToyTooltip = null

	var _label: Label = null
	var _timer: Timer = null
	var _target: Control = null

	static func set_host_layer(layer: Control) -> void:
		if is_instance_valid(_instance) and _instance.get_parent() != layer:
			var parent := _instance.get_parent()
			if parent != null:
				parent.remove_child(_instance)
			_instance.queue_free()
			_instance = null
		_host_layer = layer

	static func attach(ctrl: Control, tip: String) -> void:
		if ctrl == null:
			return
		ctrl.tooltip_text = ""
		ctrl.set_meta(&"toy_tooltip", tip)
		if is_instance_valid(_instance) and _instance._target == ctrl and _instance.visible:
			if tip.strip_edges().is_empty():
				_instance.hide_tooltip()
			else:
				_instance._label.text = tip
				_instance._reposition_for_target()
		if not ctrl.has_meta(&"_toy_tooltip_wired"):
			ctrl.set_meta(&"_toy_tooltip_wired", true)
			ctrl.mouse_entered.connect(Callable(ToyTooltip, &"_on_target_mouse_entered").bind(ctrl))
			ctrl.mouse_exited.connect(Callable(ToyTooltip, &"_on_target_mouse_exited").bind(ctrl))
			ctrl.hidden.connect(Callable(ToyTooltip, &"_on_target_mouse_exited").bind(ctrl))
			ctrl.tree_exiting.connect(Callable(ToyTooltip, &"_on_target_mouse_exited").bind(ctrl))
			if ctrl is BaseButton:
				(ctrl as BaseButton).pressed.connect(Callable(ToyTooltip, &"_on_target_mouse_exited").bind(ctrl))

	static func hide_active() -> void:
		if is_instance_valid(_instance):
			_instance.hide_tooltip()

	static func _on_target_mouse_entered(ctrl: Control) -> void:
		if not is_instance_valid(ctrl) or not is_instance_valid(_host_layer) or not _host_layer.is_inside_tree():
			return
		var tip := str(ctrl.get_meta(&"toy_tooltip", "")).strip_edges()
		if tip.is_empty():
			return
		if not is_instance_valid(_instance):
			_instance = ToyTooltip.new()
			_host_layer.add_child(_instance)
		_instance.schedule_for(ctrl, tip)

	static func _on_target_mouse_exited(ctrl: Control) -> void:
		if is_instance_valid(_instance) and _instance._target == ctrl:
			_instance.hide_tooltip()

	func _init() -> void:
		name = "ToyTooltip"
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 200
		var sb := ToyboxTheme.make_panel_style(ToyboxTheme.INK_DARK, ToyboxTheme.BORDER_INK, 10, 2, 3)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		add_theme_stylebox_override("panel", sb)

		_label = Label.new()
		_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb_font := ToyboxTheme.get_font_semibold()
		if sb_font != null:
			_label.add_theme_font_override("font", sb_font)
		_label.add_theme_font_size_override("font_size", 13)
		_label.add_theme_color_override("font_color", Color.WHITE)
		add_child(_label)

		_timer = Timer.new()
		_timer.one_shot = true
		_timer.wait_time = SHOW_DELAY_SEC
		_timer.timeout.connect(_on_delay_timeout)
		add_child(_timer)

	func schedule_for(ctrl: Control, tip: String) -> void:
		_target = ctrl
		_label.text = tip
		visible = false
		if _timer != null and is_inside_tree() and _timer.is_inside_tree():
			_timer.start(SHOW_DELAY_SEC)

	func hide_tooltip() -> void:
		_target = null
		visible = false
		if _timer != null:
			_timer.stop()

	func _on_delay_timeout() -> void:
		if not is_instance_valid(_target) or not _target.is_inside_tree() or not _target.is_visible_in_tree():
			hide_tooltip()
			return
		var tip := str(_target.get_meta(&"toy_tooltip", "")).strip_edges()
		if tip.is_empty():
			hide_tooltip()
			return
		_label.text = tip
		visible = true
		_reposition_for_target()

	func _reposition_for_target() -> void:
		if not is_instance_valid(_target) or not is_inside_tree():
			return
		reset_size()
		var target_rect := _target.get_global_rect()
		var vp := get_viewport()
		var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1920.0, 1080.0)
		var tip_sz := get_combined_minimum_size()
		if tip_sz.x <= 0.0 or tip_sz.y <= 0.0:
			tip_sz = size
		var x := target_rect.position.x + (target_rect.size.x - tip_sz.x) * 0.5
		x = clampf(x, 8.0, maxf(8.0, vp_size.x - tip_sz.x - 8.0))
		var y := target_rect.end.y + 8.0
		if y + tip_sz.y > vp_size.y - 8.0:
			y = maxf(8.0, target_rect.position.y - tip_sz.y - 8.0)
		global_position = Vector2(x, y)


class FocusHelper extends RefCounted:
	static func wire_horizontal_row(controls: Array, wrap: bool = true) -> void:
		var n = controls.size()
		for i in range(n):
			var curr: Control = controls[i]
			if curr == null or not curr.is_inside_tree():
				continue
			if i > 0 and controls[i - 1] != null and controls[i - 1].is_inside_tree():
				curr.focus_neighbor_left = controls[i - 1].get_path()
			elif wrap and n > 0 and controls[n - 1] != null and controls[n - 1].is_inside_tree():
				curr.focus_neighbor_left = controls[n - 1].get_path()
				
			if i < n - 1 and controls[i + 1] != null and controls[i + 1].is_inside_tree():
				curr.focus_neighbor_right = controls[i + 1].get_path()
			elif wrap and n > 0 and controls[0] != null and controls[0].is_inside_tree():
				curr.focus_neighbor_right = controls[0].get_path()

	static func wire_grid(controls: Array, columns: int, wrap_h: bool = false) -> void:
		var n = controls.size()
		if columns <= 0:
			return
		for i in range(n):
			var curr: Control = controls[i]
			if curr == null or not curr.is_inside_tree():
				continue
			var r = i / columns
			var c = i % columns
			
			# Left / Right
			if c > 0 and controls[i - 1] != null and controls[i - 1].is_inside_tree():
				curr.focus_neighbor_left = controls[i - 1].get_path()
			elif wrap_h and (r * columns + (columns - 1)) < n and controls[r * columns + (columns - 1)] != null and controls[r * columns + (columns - 1)].is_inside_tree():
				curr.focus_neighbor_left = controls[r * columns + (columns - 1)].get_path()
				
			if c < columns - 1 and (i + 1) < n and controls[i + 1] != null and controls[i + 1].is_inside_tree():
				curr.focus_neighbor_right = controls[i + 1].get_path()
			elif wrap_h and controls[r * columns] != null and controls[r * columns].is_inside_tree():
				curr.focus_neighbor_right = controls[r * columns].get_path()
				
			# Up / Down
			if r > 0 and (i - columns) >= 0 and controls[i - columns] != null and controls[i - columns].is_inside_tree():
				curr.focus_neighbor_top = controls[i - columns].get_path()
			if (i + columns) < n and controls[i + columns] != null and controls[i + columns].is_inside_tree():
				curr.focus_neighbor_bottom = controls[i + columns].get_path()

	static func ensure_visible_on_focus(scroll: ScrollContainer, ctrl: Control) -> void:
		if scroll == null or ctrl == null:
			return
		ctrl.focus_entered.connect(func():
			if is_instance_valid(scroll) and is_instance_valid(ctrl):
				scroll.ensure_control_visible.call_deferred(ctrl)
		)

	static func grab_first_focus(controls: Array) -> void:
		for c in controls:
			if c is Control and c.visible:
				c.grab_focus()
				return
