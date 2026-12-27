class_name StudioTrackEventSection extends VBoxContainer
## Collapsed-by-default Design Studio sections for Custom Track Pieces
## and Event Rules & Finale Config. Emits scene_edited(next, true) so the
## drawer debounces structural rebuilds.

signal scene_edited(next_scene: SceneTypes.SceneData, structural: bool)

const TRACK_PIECE_SLIDERS: Array[Dictionary] = [
	{"key": "slopes", "label": "Slopes"},
	{"key": "straights", "label": "Straights"},
	{"key": "hills", "label": "Hills"},
	{"key": "jumps", "label": "Jumps"},
	{"key": "loops", "label": "Loops"},
	{"key": "turns", "label": "Turns"},
	{"key": "helixes", "label": "Helixes"},
	{"key": "narrowings", "label": "Narrowings"},
	{"key": "holes", "label": "Holes"},
	{"key": "brokenTrack", "label": "Broken Track"},
]

var _scene: SceneTypes.SceneData = null
var _catalog: SceneCatalogLoader.SceneCatalogData = null
var _scroll: ScrollContainer = null
var _syncing: bool = false

var _piece_sliders: Dictionary = {}
var _length_slider: ToyboxWidgets.ToySliderRow = null
var _elev_flow: HFlowContainer = null
var _event_rules_box: VBoxContainer = null
var _finale_config_box: VBoxContainer = null
var _tunable_builders: Dictionary = {}
var _static_focus_targets: Array[Control] = []


func _init() -> void:
	name = "StudioTrackEventSection"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_tunable_builders = {
		"int": Callable(self, &"_add_int_tunable"),
		"float": Callable(self, &"_add_float_tunable"),
		"bool": Callable(self, &"_add_bool_tunable"),
		"enum": Callable(self, &"_add_enum_tunable"),
		"select": Callable(self, &"_add_enum_tunable"),
	}
	_build_ui()


func set_scroll_container(scroll: ScrollContainer) -> void:
	_scroll = scroll
	if _scroll == null:
		return
	for ctrl in _static_focus_targets:
		if ctrl != null:
			ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, ctrl)
	_attach_scroll_recursive(_elev_flow)
	_attach_scroll_recursive(_event_rules_box)
	_attach_scroll_recursive(_finale_config_box)


func refresh(scene: SceneTypes.SceneData, catalog: SceneCatalogLoader.SceneCatalogData) -> void:
	_syncing = true
	_catalog = catalog if catalog != null else SceneCatalogLoader.load_catalog()
	_scene = SceneLoader.clone_scene(scene) if scene != null else SceneLoader.get_default_factory_scene(_catalog)
	_sync_custom_track_controls()
	_rebuild_elev_chips()
	_rebuild_event_rules()
	_rebuild_finale_config()
	_syncing = false


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var track_sec := StudioAccordion.make_section(
		"Custom Track Pieces",
		ToyboxTheme.ACCENT_TANGERINE,
		false,
		_scroll
	)
	_register_static_focus(track_sec["header"] as Control)
	add_child(track_sec["panel"])
	_populate_custom_track_body(track_sec["body"] as VBoxContainer)

	var rules_sec := StudioAccordion.make_section(
		"Event Rules & Finale Config",
		ToyboxTheme.ACCENT_RED,
		false,
		_scroll
	)
	_register_static_focus(rules_sec["header"] as Control)
	add_child(rules_sec["panel"])
	_populate_rules_body(rules_sec["body"] as VBoxContainer)


func _populate_custom_track_body(body: VBoxContainer) -> void:
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var hint := StudioAccordion.make_sub_label("Adjusting pieces switches Track Style to Custom.")
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hint)

	var reset_btn := ToyboxWidgets.ToyButton.make("Reset", ToyboxTheme.INK_MUTED, "", Color.WHITE, 34.0)
	reset_btn.custom_minimum_size = Vector2(72.0, 34.0)
	reset_btn.add_theme_font_size_override("font_size", 13)
	reset_btn.pressed.connect(_on_reset_custom_track)
	hdr.add_child(reset_btn)
	_register_static_focus(reset_btn)
	body.add_child(hdr)

	for spec in TRACK_PIECE_SLIDERS:
		var key: String = str(spec["key"])
		var row := StudioAccordion.make_compact_slider(str(spec["label"]), 0.0, 10.0, 1.0, 4.0, "%d", 118.0, 54.0, 38.0)
		row.value_changed.connect(func(v: float) -> void:
			_on_custom_track_edited(key, int(round(v)))
		)
		body.add_child(row)
		_piece_sliders[key] = row
		_register_static_focus(row.slider)

	_length_slider = StudioAccordion.make_compact_slider("Length", 100.0, 1000.0, 10.0, 340.0, "%dm", 118.0, 54.0, 38.0)
	_length_slider.value_changed.connect(func(v: float) -> void:
		_on_custom_track_edited("lengthMeters", int(round(v)))
	)
	body.add_child(_length_slider)
	_register_static_focus(_length_slider.slider)

	body.add_child(StudioAccordion.make_sub_label("Elevation Profile"))
	_elev_flow = StudioAccordion.make_flow()
	body.add_child(_elev_flow)


func _populate_rules_body(body: VBoxContainer) -> void:
	body.add_child(StudioAccordion.make_sub_label("Event Rules"))
	_event_rules_box = VBoxContainer.new()
	_event_rules_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_event_rules_box.add_theme_constant_override("separation", 6)
	body.add_child(_event_rules_box)

	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 2.0)
	div.color = Color(ToyboxTheme.BORDER_INK, 0.14)
	body.add_child(div)

	body.add_child(StudioAccordion.make_sub_label("Finale Config"))
	_finale_config_box = VBoxContainer.new()
	_finale_config_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_finale_config_box.add_theme_constant_override("separation", 6)
	body.add_child(_finale_config_box)


# ---------------------------------------------------------------------------
# Sync / Dynamic Builders
# ---------------------------------------------------------------------------

func _sync_custom_track_controls() -> void:
	if _scene == null or _scene.custom_track == null:
		return
	var ct: Dictionary = _scene.custom_track.to_dict()
	for spec in TRACK_PIECE_SLIDERS:
		var key: String = str(spec["key"])
		var row := _piece_sliders.get(key, null) as ToyboxWidgets.ToySliderRow
		if row != null:
			var val: float = float(ct.get(key, 4))
			row.set_value_silent(val)
			row.val_label.text = "%d" % int(round(val))
	if _length_slider != null:
		var len_v: float = float(_scene.custom_track.length_meters)
		_length_slider.set_value_silent(len_v)
		_length_slider.val_label.text = "%dm" % int(round(len_v))


func _rebuild_elev_chips() -> void:
	StudioAccordion.clear_container(_elev_flow)
	var active_elev: String = _scene.custom_track.elevation_profile if (_scene != null and _scene.custom_track != null) else "any"
	_elev_flow.add_child(_make_elev_chip("any", "Any", active_elev == "any"))
	for em in _catalog.elevations:
		if em == null:
			continue
		_elev_flow.add_child(_make_elev_chip(em.id, em.name, active_elev == em.id))


func _make_elev_chip(elev_id: String, label_text: String, active: bool) -> ToyboxWidgets.ToyChip:
	var chip := ToyboxWidgets.ToyChip.make(label_text, ToyboxTheme.ACCENT_GRAPE)
	chip.custom_minimum_size = Vector2(86.0, 36.0)
	chip.add_theme_font_size_override("font_size", 13)
	chip.set_active(active)
	chip.pressed.connect(func() -> void:
		_on_custom_track_edited("elevationProfile", elev_id)
	)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, chip)
	return chip


func _rebuild_event_rules() -> void:
	StudioAccordion.clear_container(_event_rules_box)
	if _scene == null:
		return
	var ev_meta := _catalog.get_event(_scene.event_id)
	if ev_meta == null:
		_event_rules_box.add_child(StudioAccordion.make_sub_label("No configurable event rules."))
		return

	var seen_keys: Dictionary = {}
	var count: int = 0
	for raw_t in ev_meta.tunables:
		if not (raw_t is Dictionary):
			continue
		var t := raw_t as Dictionary
		var key: String = str(t.get("key", "")).strip_edges()
		if key.is_empty():
			continue
		seen_keys[key] = true
		var t_type: String = str(t.get("type", "float")).strip_edges().to_lower()
		var builder: Callable = _tunable_builders.get(t_type, Callable())
		if builder.is_valid():
			builder.call(_event_rules_box, key, t, _scene.rule_config, true)
			count += 1

	for cfg_key in ev_meta.default_rule_config.keys():
		var ks: String = str(cfg_key)
		if seen_keys.has(ks):
			continue
		_add_inferred_config_control(_event_rules_box, ks, ev_meta.default_rule_config[cfg_key], _scene.rule_config, true)
		count += 1

	if count == 0:
		_event_rules_box.add_child(StudioAccordion.make_sub_label("Uses standard event rules (no extra knobs)."))


func _rebuild_finale_config() -> void:
	StudioAccordion.clear_container(_finale_config_box)
	if _scene == null:
		return
	var fin_meta := _catalog.get_finale(_scene.finale_id)
	if fin_meta == null or fin_meta.default_finale_config.is_empty():
		_finale_config_box.add_child(StudioAccordion.make_sub_label("Using default finale setup."))
		return
	for cfg_key in fin_meta.default_finale_config.keys():
		var ks: String = str(cfg_key)
		_add_inferred_config_control(_finale_config_box, ks, fin_meta.default_finale_config[cfg_key], _scene.finale_config, false)


func _add_inferred_config_control(
	parent: VBoxContainer,
	key: String,
	default_val: Variant,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var spec := {"key": key, "label": _prettify_key(key), "default": default_val}
	if default_val is bool:
		_add_bool_tunable(parent, key, spec, active_cfg, is_rule_cfg)
	elif default_val is int:
		spec["min"] = 0
		spec["max"] = maxi(10, int(default_val) * 4)
		_add_int_tunable(parent, key, spec, active_cfg, is_rule_cfg)
	elif default_val is float:
		var fv: float = float(default_val)
		spec["min"] = 0.0
		spec["max"] = maxf(10.0, fv * 4.0)
		spec["step"] = 0.1
		_add_float_tunable(parent, key, spec, active_cfg, is_rule_cfg)


func _add_int_tunable(
	parent: VBoxContainer,
	key: String,
	spec: Dictionary,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var min_v: int = int(spec.get("min", 1))
	var max_v: int = maxi(min_v, int(spec.get("max", 10)))
	var cur_v: int = clampi(int(round(float(active_cfg.get(key, spec.get("default", min_v))))), min_v, max_v)
	var row := StudioAccordion.make_compact_slider(str(spec.get("label", _prettify_key(key))), float(min_v), float(max_v), 1.0, float(cur_v), "%d", 126.0, 48.0, 40.0)
	row.value_changed.connect(func(v: float) -> void:
		_on_config_edited(key, int(round(v)), is_rule_cfg)
	)
	parent.add_child(row)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, row.slider)


func _add_float_tunable(
	parent: VBoxContainer,
	key: String,
	spec: Dictionary,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var min_v: float = float(spec.get("min", 0.0))
	var max_v: float = maxf(min_v + 0.1, float(spec.get("max", 10.0)))
	var step_v: float = maxf(0.05, float(spec.get("step", 0.1)))
	var cur_v: float = clampf(float(active_cfg.get(key, spec.get("default", min_v))), min_v, max_v)
	var row := StudioAccordion.make_compact_slider(str(spec.get("label", _prettify_key(key))), min_v, max_v, step_v, cur_v, "%.1f", 126.0, 48.0, 40.0)
	row.value_changed.connect(func(v: float) -> void:
		_on_config_edited(key, snappedf(v, step_v), is_rule_cfg)
	)
	parent.add_child(row)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, row.slider)


func _add_bool_tunable(
	parent: VBoxContainer,
	key: String,
	spec: Dictionary,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var label_text: String = str(spec.get("label", _prettify_key(key)))
	var cur_v: bool = bool(active_cfg.get(key, spec.get("default", false)))
	var row := ToyboxWidgets.ToyToggleRow.new(label_text, cur_v)
	row.custom_minimum_size = Vector2(0.0, 40.0)
	row.title_label.add_theme_font_size_override("font_size", 14)
	row.toggled.connect(func(enabled: bool) -> void:
		_on_config_edited(key, enabled, is_rule_cfg)
	)
	parent.add_child(row)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, row.check_btn)


func _add_enum_tunable(
	parent: VBoxContainer,
	key: String,
	spec: Dictionary,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var raw_opts: Variant = spec.get("options", [])
	if not (raw_opts is Array) or (raw_opts as Array).is_empty():
		return
	parent.add_child(StudioAccordion.make_sub_label(str(spec.get("label", _prettify_key(key)))))
	var flow := StudioAccordion.make_flow()
	var cur_v: String = str(active_cfg.get(key, spec.get("default", "")))
	for opt in raw_opts as Array:
		var opt_id: String = str(opt)
		var chip := ToyboxWidgets.ToyChip.make(_prettify_key(opt_id), ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(88.0, 36.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.set_active(opt_id == cur_v)
		chip.pressed.connect(func() -> void:
			_on_config_edited(key, opt_id, is_rule_cfg)
			if is_rule_cfg:
				_rebuild_event_rules()
			else:
				_rebuild_finale_config()
		)
		flow.add_child(chip)
		if _scroll != null:
			ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, chip)
	parent.add_child(flow)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_custom_track_edited(key: String, value: Variant) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	var ov_ct: Dictionary = next.custom_track.to_dict()
	ov_ct[key] = value
	next.overrides["customTrack"] = ov_ct
	var patch := {"trackStyleId": "custom"}
	if key == "elevationProfile":
		patch["elevation"] = str(value)
	next = SceneLoader.update_scene_toy_box(next, patch, _catalog)
	_scene = next
	if key == "elevationProfile":
		_syncing = true
		_rebuild_elev_chips()
		_syncing = false
	scene_edited.emit(next, true)


func _on_reset_custom_track() -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	next.overrides.erase("customTrack")
	next = SceneLoader.resolve_scene(next, _catalog)
	_scene = next
	_syncing = true
	_sync_custom_track_controls()
	_rebuild_elev_chips()
	_syncing = false
	scene_edited.emit(next, true)


func _on_config_edited(key: String, value: Variant, is_rule_cfg: bool) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	if is_rule_cfg:
		next.rule_config[key] = value
	else:
		next.finale_config[key] = value
	next = SceneLoader.resolve_scene(next, _catalog)
	_scene = next
	scene_edited.emit(next, true)


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _register_static_focus(ctrl: Control) -> void:
	if ctrl == null:
		return
	_static_focus_targets.append(ctrl)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, ctrl)


func _attach_scroll_recursive(node: Node) -> void:
	if node == null or _scroll == null:
		return
	if node is Control and (node as Control).focus_mode != Control.FOCUS_NONE:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, node as Control)
	for child in node.get_children():
		_attach_scroll_recursive(child)


static func _prettify_key(raw: String) -> String:
	if raw.is_empty():
		return ""
	var out := ""
	for i in range(raw.length()):
		var ch := raw[i]
		if ch == "_" or ch == "-":
			out += " "
			continue
		if i > 0 and ch == ch.to_upper() and ch != ch.to_lower() and raw[i - 1] != " ":
			out += " "
		out += ch
	return out.capitalize()
