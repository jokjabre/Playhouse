class_name SettingsDisplayTab extends Control
## Display settings tab for SettingsModalOverlay: Quality Tier, FPS Cap,
## Pin FPS Badge, BuildFeatures-gated Perf Profiler Overlay, and Hardware Readout.

signal prefs_changed()
signal toast_requested(msg: String)

const QUALITY_OPTIONS: Array[Dictionary] = [
	{"id": "auto", "label": "Auto"},
	{"id": "ultra", "label": "Ultra GPU"},
	{"id": "high", "label": "High"},
	{"id": "medium", "label": "Medium"},
	{"id": "tv-low", "label": "TV Low"},
]

const FPS_CAP_OPTIONS: Array[Dictionary] = [
	{"cap": 30, "label": "30 FPS"},
	{"cap": 60, "label": "60 FPS"},
	{"cap": 0, "label": "Uncapped"},
]

var _director: ShowDirector = null
var _device_prefs: DevicePrefs = null
var _perf_scaler: TvPerfScaler = null
var _perf_profiler: PerfProfilerOverlay = null
var _build_features: BuildFeatures = null

var _quality_chips: Dictionary = {}
var _quality_row_controls: Array[Control] = []
var _fps_chips: Dictionary = {}
var _fps_row_controls: Array[Control] = []

var _pin_fps_row: ToyboxWidgets.ToyToggleRow = null
var _perf_profiler_row: ToyboxWidgets.ToyToggleRow = null

var _gpu_value_lbl: Label = null
var _res_value_lbl: Label = null
var _tier_value_lbl: Label = null


func _init() -> void:
	name = "SettingsDisplayTab"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	ToyboxTheme.apply_to_control(self)
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_READY:
		wire_focus()


func bind_runtime(ctx: Dictionary) -> void:
	_director = ctx.get("director", null) as ShowDirector
	_device_prefs = ctx.get("device_prefs", null) as DevicePrefs
	_perf_scaler = ctx.get("perf_scaler", null) as TvPerfScaler
	_perf_profiler = ctx.get("perf_profiler", null) as PerfProfilerOverlay
	_build_features = ctx.get("build_features", null) as BuildFeatures
	refresh()


func refresh() -> void:
	_sync_quality_chips()
	_sync_fps_chips()
	_sync_toggles()
	_sync_readout_card()
	wire_focus()


func get_primary_focus_control() -> Control:
	if not _quality_row_controls.is_empty():
		return _quality_row_controls[0]
	return _pin_fps_row.check_btn if _pin_fps_row != null else null


func wire_focus() -> void:
	if not is_inside_tree():
		return
	ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_in_tree(_quality_row_controls), true)
	ToyboxWidgets.FocusHelper.wire_horizontal_row(_filter_in_tree(_fps_row_controls), true)
	_link_vertical_rows()


static func _filter_in_tree(controls: Array[Control]) -> Array[Control]:
	var out: Array[Control] = []
	for c in controls:
		if c != null and c.is_inside_tree():
			out.append(c)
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

	# Quality Tier Section
	var quality_card := _make_section_card("Quality Tier", "Controls 3D resolution scale, anti-aliasing, shadows, and vehicle budgets.")
	vbox.add_child(quality_card)
	var quality_box := quality_card.get_child(0) as VBoxContainer

	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 10)
	quality_box.add_child(q_row)
	for opt in QUALITY_OPTIONS:
		var mode_id: String = str(opt["id"])
		var label_text: String = str(opt["label"])
		var chip := ToyboxWidgets.ToyChip.make(label_text, ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(118.0, 44.0)
		chip.pressed.connect(Callable(self, &"_on_quality_chip_pressed").bind(mode_id))
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, chip)
		q_row.add_child(chip)
		_quality_chips[mode_id] = chip
		_quality_row_controls.append(chip)

	# FPS Cap Section
	var fps_card := _make_section_card("Frame Rate & HUD Counters", "Cap refresh rate to save battery/thermals or pin a live FPS readout.")
	vbox.add_child(fps_card)
	var fps_box := fps_card.get_child(0) as VBoxContainer

	var f_row := HBoxContainer.new()
	f_row.add_theme_constant_override("separation", 10)
	fps_box.add_child(f_row)
	for opt in FPS_CAP_OPTIONS:
		var cap_val: int = int(opt["cap"])
		var label_text: String = str(opt["label"])
		var chip := ToyboxWidgets.ToyChip.make(label_text, ToyboxTheme.ACCENT_MINT)
		chip.custom_minimum_size = Vector2(124.0, 44.0)
		chip.pressed.connect(Callable(self, &"_on_fps_chip_pressed").bind(cap_val))
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, chip)
		f_row.add_child(chip)
		_fps_chips[cap_val] = chip
		_fps_row_controls.append(chip)

	_pin_fps_row = ToyboxWidgets.ToyToggleRow.new("Pin FPS Badge on HUD", false)
	_pin_fps_row.toggled.connect(_on_pin_fps_toggled)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _pin_fps_row.check_btn)
	fps_box.add_child(_pin_fps_row)

	_perf_profiler_row = ToyboxWidgets.ToyToggleRow.new("Perf Profiler Overlay (Dev)", false)
	_perf_profiler_row.toggled.connect(_on_perf_profiler_toggled)
	ToyboxWidgets.FocusHelper.ensure_visible_on_focus(scroll, _perf_profiler_row.check_btn)
	fps_box.add_child(_perf_profiler_row)

	# Hardware Readout Card
	var info_card := _make_section_card("Device & Active Render Profile", "Live renderer diagnostics for this TV or desktop host.")
	vbox.add_child(info_card)
	var info_box := info_card.get_child(0) as VBoxContainer

	_gpu_value_lbl = _add_readout_row(info_box, "GPU / Renderer")
	_res_value_lbl = _add_readout_row(info_box, "Active Resolution")
	_tier_value_lbl = _add_readout_row(info_box, "Active Quality Tier")


func _make_section_card(title: String, subtitle: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(Color.WHITE, ToyboxTheme.BORDER_INK, 16, 2, 3)
	)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var margin_style := card.get_theme_stylebox("panel") as StyleBoxFlat
	if margin_style != null:
		margin_style.content_margin_left = 18.0
		margin_style.content_margin_right = 18.0
		margin_style.content_margin_top = 14.0
		margin_style.content_margin_bottom = 14.0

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


func _add_readout_row(parent_box: VBoxContainer, key_text: String) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent_box.add_child(row)

	var k_lbl := Label.new()
	k_lbl.text = key_text
	k_lbl.custom_minimum_size = Vector2(200.0, 0.0)
	k_lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	k_lbl.add_theme_font_size_override("font_size", 15)
	k_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	row.add_child(k_lbl)

	var v_lbl := Label.new()
	v_lbl.text = "--"
	v_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v_lbl.add_theme_font_override("font", ToyboxTheme.get_font_bold())
	v_lbl.add_theme_font_size_override("font_size", 15)
	v_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	v_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(v_lbl)
	return v_lbl


func _sync_quality_chips() -> void:
	var active_mode: String = _resolve_active_quality_mode()
	for mode_id in _quality_chips.keys():
		var chip := _quality_chips[mode_id] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(mode_id) == active_mode)


func _sync_fps_chips() -> void:
	var active_cap: int = _resolve_active_fps_cap()
	for cap_val in _fps_chips.keys():
		var chip := _fps_chips[cap_val] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(int(cap_val) == active_cap)


func _sync_toggles() -> void:
	if _pin_fps_row != null:
		var pin_val: bool = _device_prefs.get_pin_fps(false) if _device_prefs != null else false
		_pin_fps_row.set_pressed_silent(pin_val)

	if _perf_profiler_row != null:
		var allowed_by_build: bool = _is_perf_profiler_allowed()
		_perf_profiler_row.visible = allowed_by_build
		var can_toggle: bool = allowed_by_build and _perf_profiler != null
		_perf_profiler_row.check_btn.disabled = not can_toggle
		var enabled: bool = can_toggle and _perf_profiler.is_profiler_enabled()
		_perf_profiler_row.set_pressed_silent(enabled)


func _sync_readout_card() -> void:
	if _gpu_value_lbl != null:
		_gpu_value_lbl.text = _read_gpu_renderer_summary()
	if _res_value_lbl != null:
		_res_value_lbl.text = _read_resolution_summary()
	if _tier_value_lbl != null:
		_tier_value_lbl.text = _read_tier_summary()


func _resolve_active_quality_mode() -> String:
	if _device_prefs != null:
		var saved: String = _device_prefs.get_quality_mode("")
		if not saved.is_empty():
			return saved
	if _perf_scaler != null:
		var scaler_mode: String = _perf_scaler.get_quality_mode()
		if not scaler_mode.is_empty():
			return scaler_mode
	if _director != null and not _director.quality_mode.is_empty():
		return _director.quality_mode
	return "auto"


func _resolve_active_fps_cap() -> int:
	if _device_prefs != null:
		return _device_prefs.get_fps_cap(60)
	if _perf_scaler != null:
		return _perf_scaler.get_fps_cap()
	return 60


func _is_perf_profiler_allowed() -> bool:
	if _build_features != null:
		return _build_features.is_enabled(BuildFeatures.PERF_PROFILER)
	return BuildFeatures.from_runtime().is_enabled(BuildFeatures.PERF_PROFILER)


func _read_gpu_renderer_summary() -> String:
	if DisplayServer.get_name() == "headless":
		return "Headless (No GPU Surface)"
	var method: String = RenderingServer.get_current_rendering_method().strip_edges()
	if method.is_empty():
		method = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "mobile"))
	var adapter: String = RenderingServer.get_video_adapter_name().strip_edges()
	if adapter.is_empty():
		adapter = "Unknown GPU"
	return "%s · %s" % [adapter, method]


func _read_resolution_summary() -> String:
	var vp_size: Vector2 = _get_viewport_size_safe()
	var w: int = int(roundf(vp_size.x))
	var h: int = int(roundf(vp_size.y))
	if _perf_scaler == null:
		return "%dx%d" % [w, h]
	var eff_scale: float = _perf_scaler.get_effective_viewport_scale(vp_size)
	var ren_w: int = int(roundf(vp_size.x * eff_scale))
	var ren_h: int = int(roundf(vp_size.y * eff_scale))
	return "%dx%d UI · %dx%d 3D (%.2fx)" % [w, h, ren_w, ren_h, eff_scale]


func _read_tier_summary() -> String:
	var mode_str: String = _resolve_active_quality_mode()
	if _perf_scaler == null:
		return mode_str.capitalize()
	var profile: RenderQualityProfile = _perf_scaler.get_quality_profile()
	if profile == null:
		return mode_str.capitalize()
	var shadows_lbl: String = "Shadows On" if profile.shadows_enabled else "Shadows Off"
	return "%s (mode: %s · %d cars · %s)" % [
		profile.tier_name,
		mode_str,
		profile.max_active_cars,
		shadows_lbl,
	]


func _get_viewport_size_safe() -> Vector2:
	if DisplayServer.get_name() != "headless":
		var win_sz: Vector2i = DisplayServer.window_get_size()
		if win_sz.x > 1 and win_sz.y > 1:
			return Vector2(float(win_sz.x), float(win_sz.y))
	var vp := get_viewport() if is_inside_tree() else null
	if vp != null:
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x > 1.0 and sz.y > 1.0:
			return sz
	return Vector2(1920.0, 1080.0)


func _on_quality_chip_pressed(mode_id: String) -> void:
	if _device_prefs != null:
		if mode_id == "auto":
			_device_prefs.clear_quality_mode()
		else:
			_device_prefs.save_quality_mode(mode_id)
	if _perf_scaler != null:
		_perf_scaler.set_quality_mode(mode_id)
	if _director != null:
		_director.set_quality_mode(mode_id)
	refresh()
	prefs_changed.emit()
	toast_requested.emit("Quality tier: %s" % _find_quality_label(mode_id))


func _on_fps_chip_pressed(cap_val: int) -> void:
	var normalized: int = TvPerfScaler.normalize_fps_cap(cap_val)
	if _device_prefs != null:
		_device_prefs.set_fps_cap(normalized)
	if _perf_scaler != null:
		_perf_scaler.set_fps_cap(normalized)
	elif DisplayServer.get_name() != "headless":
		Engine.max_fps = normalized
	refresh()
	prefs_changed.emit()
	var msg: String = "FPS cap: Uncapped" if normalized == 0 else "FPS cap: %d FPS" % normalized
	toast_requested.emit(msg)


func _on_pin_fps_toggled(pressed: bool) -> void:
	if _device_prefs != null:
		_device_prefs.set_pin_fps(pressed)
	prefs_changed.emit()
	toast_requested.emit("FPS badge pinned" if pressed else "FPS badge hidden")


func _on_perf_profiler_toggled(pressed: bool) -> void:
	if not _is_perf_profiler_allowed() or _perf_profiler == null:
		_sync_toggles()
		return
	if pressed:
		if _perf_scaler != null:
			var vp_size: Vector2 = _get_viewport_size_safe()
			var profile: RenderQualityProfile = _perf_scaler.get_quality_profile()
			var eff_scale: float = _perf_scaler.get_effective_viewport_scale(vp_size)
			var fps_cap: int = _perf_scaler.get_fps_cap()
			var phys_hz: float = _director.get_physics_hz() if _director != null else 120.0
			_perf_profiler.sync_runtime_state(
				_resolve_active_quality_mode(),
				profile,
				eff_scale,
				vp_size,
				"",
				phys_hz,
				fps_cap
			)
		_perf_profiler.open_profiler(false)
		toast_requested.emit("Perf profiler enabled")
	else:
		_perf_profiler.disable_profiler(true)
		toast_requested.emit("Perf profiler disabled")


func _find_quality_label(mode_id: String) -> String:
	for opt in QUALITY_OPTIONS:
		if str(opt["id"]) == mode_id:
			return str(opt["label"])
	return mode_id


func _link_vertical_rows() -> void:
	if not is_inside_tree():
		return
	var first_fps: Control = _fps_row_controls[0] if not _fps_row_controls.is_empty() else null
	if first_fps != null and not first_fps.is_inside_tree():
		first_fps = null
	for q_ctrl in _quality_row_controls:
		if q_ctrl != null and q_ctrl.is_inside_tree() and first_fps != null:
			q_ctrl.focus_neighbor_bottom = first_fps.get_path()
	var first_q: Control = _quality_row_controls[0] if not _quality_row_controls.is_empty() else null
	if first_q != null and not first_q.is_inside_tree():
		first_q = null
	var pin_btn: Control = _pin_fps_row.check_btn if _pin_fps_row != null else null
	if pin_btn != null and not pin_btn.is_inside_tree():
		pin_btn = null
	for f_ctrl in _fps_row_controls:
		if f_ctrl == null or not f_ctrl.is_inside_tree():
			continue
		if first_q != null:
			f_ctrl.focus_neighbor_top = first_q.get_path()
		if pin_btn != null:
			f_ctrl.focus_neighbor_bottom = pin_btn.get_path()
	if pin_btn != null and first_fps != null:
		pin_btn.focus_neighbor_top = first_fps.get_path()
	if _perf_profiler_row != null and _perf_profiler_row.visible and pin_btn != null:
		var prof_btn: Control = _perf_profiler_row.check_btn
		if prof_btn != null and prof_btn.is_inside_tree():
			pin_btn.focus_neighbor_bottom = prof_btn.get_path()
			prof_btn.focus_neighbor_top = pin_btn.get_path()
