class_name StudioEventPanel extends Control
## Design Studio pillar 2 panel: Event Type picker, dynamic Event Rule controls
## derived from EventMeta.tunables / default_rule_config, Finale picker with
## stage/event compatibility badges, and dynamic Finale Config controls.

signal scene_edited(next_scene: SceneTypes.SceneData, structural: bool)

var _scene: SceneTypes.SceneData = null
var _catalog: SceneCatalogLoader.SceneCatalogData = null
var _syncing: bool = false

var _event_flow: HFlowContainer = null
var _event_rules_box: VBoxContainer = null
var _finale_flow: HFlowContainer = null
var _finale_compat_label: Label = null
var _finale_config_box: VBoxContainer = null
var _first_focus: Control = null
var _tunable_builders: Dictionary = {}


func _init() -> void:
	name = "StudioEventPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tunable_builders = {
		"int": Callable(self, &"_add_int_tunable"),
		"float": Callable(self, &"_add_float_tunable"),
		"bool": Callable(self, &"_add_bool_tunable"),
		"enum": Callable(self, &"_add_enum_tunable"),
		"select": Callable(self, &"_add_enum_tunable"),
	}
	_build_ui()


func refresh(scene: SceneTypes.SceneData, catalog: SceneCatalogLoader.SceneCatalogData) -> void:
	_syncing = true
	_catalog = catalog if catalog != null else SceneCatalogLoader.load_catalog()
	_scene = SceneLoader.clone_scene(scene) if scene != null else SceneLoader.get_default_factory_scene(_catalog)
	_rebuild_event_chips()
	_rebuild_event_rules()
	_rebuild_finale_chips()
	_rebuild_finale_config()
	_syncing = false


func get_primary_focus_control() -> Control:
	return _first_focus


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 12)
	scroll.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	vbox.add_child(_make_section_label("Event Type"))
	_event_flow = _make_flow()
	vbox.add_child(_event_flow)

	vbox.add_child(_make_section_label("Event Rules"))
	_event_rules_box = VBoxContainer.new()
	_event_rules_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_event_rules_box)

	vbox.add_child(_make_section_label("Finale"))
	_finale_flow = _make_flow()
	vbox.add_child(_finale_flow)

	_finale_compat_label = Label.new()
	_finale_compat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_finale_compat_label.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	_finale_compat_label.add_theme_font_size_override("font_size", 13)
	_finale_compat_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	vbox.add_child(_finale_compat_label)

	vbox.add_child(_make_section_label("Finale Config"))
	_finale_config_box = VBoxContainer.new()
	_finale_config_box.add_theme_constant_override("separation", 8)
	vbox.add_child(_finale_config_box)


func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	return lbl


func _make_muted_hint(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	return lbl


func _make_flow() -> HFlowContainer:
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	return flow


# ---------------------------------------------------------------------------
# Builders
# ---------------------------------------------------------------------------

func _rebuild_event_chips() -> void:
	_clear_container(_event_flow)
	_first_focus = null
	var active_id := _scene.event_id if _scene != null else SceneCatalogLoader.DEFAULT_EVENT_ID
	for ev in _catalog.events:
		if ev == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(ev.name, ToyboxTheme.ACCENT_RED)
		chip.custom_minimum_size = Vector2(118.0, 42.0)
		chip.add_theme_font_size_override("font_size", 14)
		chip.set_active(ev.id == active_id)
		var eid := ev.id
		chip.pressed.connect(func() -> void:
			_on_select_event(eid)
		)
		_event_flow.add_child(chip)
		if _first_focus == null:
			_first_focus = chip


func _rebuild_event_rules() -> void:
	_clear_container(_event_rules_box)
	if _scene == null:
		return
	var ev_meta := _catalog.get_event(_scene.event_id)
	if ev_meta == null:
		_event_rules_box.add_child(_make_muted_hint("No configurable event rules."))
		return

	var seen_keys: Dictionary = {}
	var count := 0
	for raw_t in ev_meta.tunables:
		if not (raw_t is Dictionary):
			continue
		var t := raw_t as Dictionary
		var key := str(t.get("key", "")).strip_edges()
		if key.is_empty():
			continue
		seen_keys[key] = true
		var t_type := str(t.get("type", "float")).strip_edges().to_lower()
		var builder: Callable = _tunable_builders.get(t_type, Callable())
		if builder.is_valid():
			builder.call(_event_rules_box, key, t, _scene.rule_config, true)
			count += 1

	for cfg_key in ev_meta.default_rule_config.keys():
		var ks := str(cfg_key)
		if seen_keys.has(ks):
			continue
		_add_inferred_config_control(_event_rules_box, ks, ev_meta.default_rule_config[cfg_key], _scene.rule_config, true)
		count += 1

	if count == 0:
		_event_rules_box.add_child(_make_muted_hint("Uses standard event rules (no extra knobs)."))


func _rebuild_finale_chips() -> void:
	_clear_container(_finale_flow)
	if _scene == null:
		return
	var ev_meta := _catalog.get_event(_scene.event_id)
	var active_finale := _scene.finale_id
	var active_badge := ""

	for fin in _catalog.finales:
		if fin == null:
			continue
		var compat := _describe_finale_compat(fin, ev_meta)
		var label_text := "%s [%s]" % [fin.name, str(compat["short"])]
		var chip := ToyboxWidgets.ToyChip.make(label_text, compat["color"])
		chip.custom_minimum_size = Vector2(138.0, 42.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.set_active(fin.id == active_finale)
		if fin.id == active_finale:
			active_badge = str(compat["detail"])
		var fid := fin.id
		chip.pressed.connect(func() -> void:
			_on_select_finale(fid)
		)
		_finale_flow.add_child(chip)

	if _finale_compat_label != null:
		_finale_compat_label.text = active_badge


func _rebuild_finale_config() -> void:
	_clear_container(_finale_config_box)
	if _scene == null:
		return
	var fin_meta := _catalog.get_finale(_scene.finale_id)
	if fin_meta == null or fin_meta.default_finale_config.is_empty():
		_finale_config_box.add_child(_make_muted_hint("Using default finale setup."))
		return
	for cfg_key in fin_meta.default_finale_config.keys():
		var ks := str(cfg_key)
		_add_inferred_config_control(_finale_config_box, ks, fin_meta.default_finale_config[cfg_key], _scene.finale_config, false)


func _add_inferred_config_control(
	parent: VBoxContainer,
	key: String,
	default_val: Variant,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var pretty := _prettify_key(key)
	var spec := {"key": key, "label": pretty, "default": default_val}
	if default_val is bool:
		_add_bool_tunable(parent, key, spec, active_cfg, is_rule_cfg)
	elif default_val is int:
		spec["min"] = 0
		spec["max"] = maxi(10, int(default_val) * 4)
		_add_int_tunable(parent, key, spec, active_cfg, is_rule_cfg)
	elif default_val is float:
		var fv := float(default_val)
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
	var min_v := int(spec.get("min", 1))
	var max_v := maxi(min_v, int(spec.get("max", 10)))
	var cur_v := clampi(int(round(float(active_cfg.get(key, spec.get("default", min_v))))), min_v, max_v)
	var label_text := str(spec.get("label", _prettify_key(key)))
	var row := _make_compact_slider(label_text, float(min_v), float(max_v), 1.0, float(cur_v), "%d")
	row.value_changed.connect(func(v: float) -> void:
		_on_config_edited(key, int(round(v)), is_rule_cfg)
	)
	parent.add_child(row)


func _add_float_tunable(
	parent: VBoxContainer,
	key: String,
	spec: Dictionary,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var min_v := float(spec.get("min", 0.0))
	var max_v := maxf(min_v + 0.1, float(spec.get("max", 10.0)))
	var step_v := maxf(0.05, float(spec.get("step", 0.1)))
	var cur_v := clampf(float(active_cfg.get(key, spec.get("default", min_v))), min_v, max_v)
	var label_text := str(spec.get("label", _prettify_key(key)))
	var row := _make_compact_slider(label_text, min_v, max_v, step_v, cur_v, "%.1f")
	row.value_changed.connect(func(v: float) -> void:
		_on_config_edited(key, snappedf(v, step_v), is_rule_cfg)
	)
	parent.add_child(row)


func _add_bool_tunable(
	parent: VBoxContainer,
	key: String,
	spec: Dictionary,
	active_cfg: Dictionary,
	is_rule_cfg: bool
) -> void:
	var label_text := str(spec.get("label", _prettify_key(key)))
	var cur_v := bool(active_cfg.get(key, spec.get("default", false)))
	var row := ToyboxWidgets.ToyToggleRow.new(label_text, cur_v)
	row.custom_minimum_size = Vector2(0.0, 42.0)
	row.title_label.add_theme_font_size_override("font_size", 15)
	row.toggled.connect(func(enabled: bool) -> void:
		_on_config_edited(key, enabled, is_rule_cfg)
	)
	parent.add_child(row)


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
	var lbl := _make_muted_hint(str(spec.get("label", _prettify_key(key))))
	parent.add_child(lbl)
	var flow := _make_flow()
	var cur_v := str(active_cfg.get(key, spec.get("default", "")))
	for opt in raw_opts as Array:
		var opt_id := str(opt)
		var chip := ToyboxWidgets.ToyChip.make(_prettify_key(opt_id), ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(88.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.set_active(opt_id == cur_v)
		chip.pressed.connect(func() -> void:
			_on_config_edited(key, opt_id, is_rule_cfg)
			_rebuild_event_rules()
		)
		flow.add_child(chip)
	parent.add_child(flow)


func _make_compact_slider(
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	current_v: float,
	fmt: String
) -> ToyboxWidgets.ToySliderRow:
	var row := ToyboxWidgets.ToySliderRow.new(label_text, min_v, max_v, step_v, current_v)
	row.custom_minimum_size = Vector2(0.0, 42.0)
	row.add_theme_constant_override("separation", 6)
	row.title_label.custom_minimum_size = Vector2(126.0, 0.0)
	row.title_label.add_theme_font_size_override("font_size", 14)
	row.btn_minus.custom_minimum_size = Vector2(30.0, 32.0)
	row.btn_plus.custom_minimum_size = Vector2(30.0, 32.0)
	row.val_label.custom_minimum_size = Vector2(48.0, 0.0)
	row.val_label.add_theme_font_size_override("font_size", 14)
	row.val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.val_label.text = fmt % current_v
	row.value_changed.connect(func(v: float) -> void:
		row.val_label.text = fmt % v
	)
	return row


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_select_event(event_id: String) -> void:
	if _syncing or _scene == null:
		return
	var ev := _catalog.get_event(event_id)
	if ev == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	next.event_id = ev.id
	next.rule_config = ev.default_rule_config.duplicate(true)
	next = SceneLoader.resolve_scene(next, _catalog)
	_scene = next
	_syncing = true
	_rebuild_event_chips()
	_rebuild_event_rules()
	_rebuild_finale_chips()
	_rebuild_finale_config()
	_syncing = false
	scene_edited.emit(next, true)


func _on_select_finale(finale_id: String) -> void:
	if _syncing or _scene == null:
		return
	var fin := _catalog.get_finale(finale_id)
	if fin == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	next.finale_id = fin.id
	next.finale_config = fin.default_finale_config.duplicate(true)
	next = SceneLoader.resolve_scene(next, _catalog)
	_scene = next
	_syncing = true
	_rebuild_finale_chips()
	_rebuild_finale_config()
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


func _describe_finale_compat(
	fin: SceneCatalogLoader.FinaleMeta,
	ev_meta: SceneCatalogLoader.EventMeta
) -> Dictionary:
	if fin.id == SceneCatalogLoader.NONE_FINALE_ID:
		return {
			"short": "None",
			"detail": "No finish-line finale rig.",
			"color": ToyboxTheme.INK_MUTED,
		}
	if not EnvelopeResolver.is_finale_allowed(fin, ev_meta):
		var ev_name := ev_meta.name if ev_meta != null else "this event"
		return {
			"short": "Adapted",
			"detail": "Adapted by %s envelope rules." % ev_name,
			"color": ToyboxTheme.ACCENT_TANGERINE,
		}
	var binding := _catalog.resolve_finale_binding(_scene.stage_id, fin.id)
	if binding == SceneCatalogLoader.BINDING_NATIVE:
		return {
			"short": "Native",
			"detail": "Native match for %s · %s tier." % [_scene.stage_id, fin.tier.capitalize()],
			"color": ToyboxTheme.ACCENT_MINT,
		}
	if binding == SceneCatalogLoader.BINDING_ADAPTIVE:
		return {
			"short": "Adaptive",
			"detail": "Uses adaptive rig: %s." % fin.adaptive_rig_id,
			"color": ToyboxTheme.ACCENT_SUN,
		}
	return {
		"short": "OK",
		"detail": "%s finale." % fin.tier.capitalize(),
		"color": ToyboxTheme.ACCENT_SKY,
	}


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


static func _clear_container(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
