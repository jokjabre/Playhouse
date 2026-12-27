class_name StudioTuningLabPanel extends Control
## Advanced Tuning Lab (Settings-gated 5th tab of DesignStudioDrawer).
## Exposes raw physics calibration, PBR/lighting calibration, live pack nudges,
## and Reset Tuning to Profile, dispatching all control edits through one
## canonical 120ms debounced ShowDirector.set_physics_config(patch) path.

signal toast_requested(msg: String)

const DEBOUNCE_SEC: float = 0.12

const PHYSICS_CALIBRATION_ITEMS: Array[Dictionary] = [
	{
		"kind": "slider",
		"key": "gravity",
		"label": "Gravity",
		"hint": "Downhill pull & jump fall speed",
		"min": 6.0,
		"max": 32.0,
		"step": 0.5,
		"default": 19.0,
		"fmt": "gravity",
	},
	{
		"kind": "slider",
		"key": "carWeight",
		"label": "Car Weight",
		"hint": "Die-cast mass & inertia",
		"min": 0.5,
		"max": 2.0,
		"step": 0.05,
		"default": 1.35,
		"fmt": "times2",
	},
	{
		"kind": "slider",
		"key": "rollingResistance",
		"label": "Rolling Friction",
		"hint": "Axle & wheel drag on plastic track",
		"min": 0.1,
		"max": 2.5,
		"step": 0.05,
		"default": 0.8,
		"fmt": "times2",
	},
	{
		"kind": "slider",
		"key": "airDrag",
		"label": "Momentum / Air Drag",
		"hint": "High-speed aerodynamic resistance",
		"min": 0.1,
		"max": 2.5,
		"step": 0.05,
		"default": 0.85,
		"fmt": "times2",
	},
	{
		"kind": "slider",
		"key": "downforce",
		"label": "Aero Downforce",
		"hint": "Speed-based track push-down",
		"min": 0.0,
		"max": 2.5,
		"step": 0.05,
		"default": 0.5,
		"fmt": "times2",
	},
	{
		"kind": "slider",
		"key": "crestGrip",
		"label": "Crest Adhesion",
		"hint": "0 = pure real-life zero glue",
		"min": 0.0,
		"max": 25.0,
		"step": 0.5,
		"default": 24.0,
		"fmt": "float1",
	},
	{
		"kind": "slider",
		"key": "lateralDamping",
		"label": "Lateral Damping",
		"hint": "Sideways slide calming force",
		"min": 0.2,
		"max": 3.0,
		"step": 0.05,
		"default": 2.0,
		"fmt": "float2",
	},
	{
		"kind": "slider",
		"key": "sideSlideScale",
		"label": "Angled Track Sliding",
		"hint": "0% = zero sideways slide, 100% = real-life",
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
		"default": 0.0,
		"fmt": "side_slide",
	},
	{
		"kind": "slider",
		"key": "edgeAvoidance",
		"label": "Edge & Open-Lane Steer",
		"hint": "Gently steers off outer edges into free lanes",
		"min": 0.0,
		"max": 1.5,
		"step": 0.05,
		"default": 0.75,
		"fmt": "off_or_times2",
	},
	{
		"kind": "slider",
		"key": "bounceRestitution",
		"label": "Landing Bounce",
		"hint": "Elastic rebound off deck & rails",
		"min": 0.05,
		"max": 0.85,
		"step": 0.02,
		"default": 0.09,
		"fmt": "pct",
	},
	{
		"kind": "slider",
		"key": "angularDamping",
		"label": "Rotation Damping",
		"hint": "Pitch, roll & tumble stabilization",
		"min": 0.1,
		"max": 2.5,
		"step": 0.05,
		"default": 1.6,
		"fmt": "float2",
	},
	{
		"kind": "slider",
		"key": "flipPrevention",
		"label": "Flip Prevention",
		"hint": "0% = off, higher % = faster leveling onto wheels",
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
		"default": 0.5,
		"fmt": "flip_prev",
	},
	{
		"kind": "slider",
		"key": "railHeight",
		"label": "Side Rail Height",
		"hint": "Orange wall height on track",
		"min": 0.25,
		"max": 1.0,
		"step": 0.02,
		"default": 0.87,
		"fmt": "float2",
	},
	{
		"kind": "slider",
		"key": "railVaultThreshold",
		"label": "Rail Vault Threshold",
		"hint": "Sideways hit needed to jump rail",
		"min": 5.0,
		"max": 25.0,
		"step": 0.5,
		"default": 12.5,
		"fmt": "float1",
	},
	{
		"kind": "toggle",
		"key": "preventFallOffTrack",
		"label": "Safe Guardrails",
		"hint": "Keep cars from vaulting off the track",
		"default": true,
	},
	{
		"kind": "slider",
		"key": "rubberBanding",
		"label": "Rubber-Banding",
		"hint": "0% = none at all, 100% = cars stay clustered",
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
		"default": 0.9,
		"fmt": "rubber_band",
	},
	{
		"kind": "slider",
		"key": "minCarSpeed",
		"label": "Minimum Car Speed",
		"hint": "Triggers catch-up burst below this speed",
		"min": 0.0,
		"max": 18.0,
		"step": 0.5,
		"default": 12.5,
		"fmt": "min_speed",
	},
	{
		"kind": "slider",
		"key": "trackLanes",
		"label": "Track Width",
		"hint": "Number of track lanes (1–10)",
		"min": 1.0,
		"max": 10.0,
		"step": 1.0,
		"default": 7.0,
		"fmt": "lanes",
		"is_int": true,
	},
	{
		"kind": "toggle",
		"key": "clearTrack",
		"label": "Clear Plastic Track",
		"hint": "Translucent see-through plastic track deck",
		"default": true,
	},
]

const VISUAL_CALIBRATION_ITEMS: Array[Dictionary] = [
	{
		"kind": "slider",
		"key": "visualExposure",
		"label": "Brightness",
		"hint": "Overall scene brightness & tone exposure",
		"min": 0.7,
		"max": 1.8,
		"step": 0.02,
		"default": 1.0,
		"fmt": "pct",
	},
	{
		"kind": "slider",
		"key": "visualSunIntensity",
		"label": "Sunlight",
		"hint": "Direct key sun strength across cars and track",
		"min": 0.6,
		"max": 3.2,
		"step": 0.05,
		"default": 1.55,
		"fmt": "times2",
	},
	{
		"kind": "slider",
		"key": "visualAmbientIntensity",
		"label": "Sky & Shadow Fill",
		"hint": "Lifts shadows and brightens shaded sides of cars",
		"min": 0.5,
		"max": 2.2,
		"step": 0.05,
		"default": 1.5,
		"fmt": "times2",
	},
	{
		"kind": "slider",
		"key": "visualReflection",
		"label": "Reflections",
		"hint": "Environment sheen on car paint, track, and ocean",
		"min": 0.0,
		"max": 1.5,
		"step": 0.05,
		"default": 0.4,
		"fmt": "off_or_pct",
	},
	{
		"kind": "slider",
		"key": "visualCarMetalness",
		"label": "Car Paint Metallic",
		"hint": "Low = bright enamel toy colors, high = chrome/spectraflame",
		"min": 0.0,
		"max": 0.85,
		"step": 0.02,
		"default": 0.14,
		"fmt": "metalness",
	},
	{
		"kind": "slider",
		"key": "visualCarRoughness",
		"label": "Car Matte / Gloss",
		"hint": "Lower = sharper highlights, higher = soft satin/matte",
		"min": 0.12,
		"max": 0.85,
		"step": 0.02,
		"default": 0.38,
		"fmt": "roughness",
	},
	{
		"kind": "slider",
		"key": "visualCarClearcoat",
		"label": "Clearcoat Sheen",
		"hint": "Top lacquer reflection layer on die-cast bodies",
		"min": 0.0,
		"max": 1.0,
		"step": 0.05,
		"default": 0.18,
		"fmt": "off_or_pct",
	},
	{
		"kind": "slider",
		"key": "visualTrackOpacity",
		"label": "Clear Track Opacity",
		"hint": "See-through tint density when Clear Plastic Track is on",
		"min": 0.15,
		"max": 0.85,
		"step": 0.02,
		"default": 0.42,
		"fmt": "pct",
	},
	{
		"kind": "slider",
		"key": "visualBloom",
		"label": "Glow / Bloom",
		"hint": "Soft highlight halo around bright sunlit accents",
		"min": 0.0,
		"max": 0.6,
		"step": 0.02,
		"default": 0.0,
		"fmt": "bloom",
	},
]

const NUDGE_SPECS: Array[Dictionary] = [
	{"kind": "drop", "label": "Drop", "color": ToyboxTheme.ACCENT_SKY},
	{"kind": "rail-kick", "label": "Rail Kick", "color": ToyboxTheme.ACCENT_TANGERINE},
	{"kind": "speed-pulse", "label": "Speed Pulse", "color": ToyboxTheme.ACCENT_MINT},
]

var _director: ShowDirector = null
var _syncing: bool = false
var _debounce_timer: Timer = null
var _pending_patch: Dictionary = {}

var _scroll: ScrollContainer = null
var _slider_entries: Dictionary = {} # key -> {row, spec}
var _toggle_entries: Dictionary = {} # key -> {row, spec}
var _nudge_buttons: Array[Control] = []
var _reset_btn: ToyboxWidgets.ToyButton = null
var _section_headers: Array[Button] = []
var _primary_focus: Control = null

var _formatters: Dictionary = {}
var _control_builders: Dictionary = {}


func _init() -> void:
	name = "StudioTuningLabPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_init_dispatch_maps()
	_build_ui()


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_focus()
	elif what == NOTIFICATION_VISIBILITY_CHANGED:
		if not is_visible_in_tree():
			_flush_pending_patch()


func bind_runtime(director: ShowDirector) -> void:
	_director = director
	refresh()


func refresh() -> void:
	_pending_patch.clear()
	if _debounce_timer != null:
		_debounce_timer.stop()

	var phys_dict := _get_current_physics_dict()
	_syncing = true
	for key in _slider_entries.keys():
		var entry: Dictionary = _slider_entries[key]
		var row := entry.get("row", null) as ToyboxWidgets.ToySliderRow
		var spec: Dictionary = entry.get("spec", {})
		if row == null:
			continue
		var val := float(phys_dict.get(key, spec.get("default", 0.0)))
		row.set_value_silent(val)
		row.val_label.text = _format_value(str(spec.get("fmt", "float2")), val)

	for key in _toggle_entries.keys():
		var entry: Dictionary = _toggle_entries[key]
		var row := entry.get("row", null) as ToyboxWidgets.ToyToggleRow
		var spec: Dictionary = entry.get("spec", {})
		if row == null:
			continue
		var pressed := bool(phys_dict.get(key, spec.get("default", true)))
		row.set_pressed_silent(pressed)
	_syncing = false


func focus_primary_button() -> void:
	if not is_inside_tree():
		return
	if _primary_focus != null and _primary_focus.visible:
		_primary_focus.grab_focus()


# ---------------------------------------------------------------------------
# UI Construction
# ---------------------------------------------------------------------------

func _init_dispatch_maps() -> void:
	_formatters = {
		"gravity": Callable(self, &"_fmt_gravity"),
		"times2": Callable(self, &"_fmt_times2"),
		"float1": Callable(self, &"_fmt_float1"),
		"float2": Callable(self, &"_fmt_float2"),
		"pct": Callable(self, &"_fmt_pct"),
		"off_or_pct": Callable(self, &"_fmt_off_or_pct"),
		"off_or_times2": Callable(self, &"_fmt_off_or_times2"),
		"side_slide": Callable(self, &"_fmt_side_slide"),
		"flip_prev": Callable(self, &"_fmt_flip_prev"),
		"rubber_band": Callable(self, &"_fmt_rubber_band"),
		"min_speed": Callable(self, &"_fmt_min_speed"),
		"lanes": Callable(self, &"_fmt_lanes"),
		"metalness": Callable(self, &"_fmt_metalness"),
		"roughness": Callable(self, &"_fmt_roughness"),
		"bloom": Callable(self, &"_fmt_bloom"),
	}
	_control_builders = {
		"slider": Callable(self, &"_add_slider_item"),
		"toggle": Callable(self, &"_add_toggle_item"),
	}


func _build_ui() -> void:
	_debounce_timer = Timer.new()
	_debounce_timer.one_shot = true
	_debounce_timer.wait_time = DEBOUNCE_SEC
	_debounce_timer.timeout.connect(_flush_pending_patch)
	add_child(_debounce_timer)

	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)

	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 12)
	_scroll.add_child(margin)

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	root.add_child(_build_banner())

	var phys_sec := _build_collapsible_section(
		"Physics Calibration",
		ToyboxTheme.ACCENT_SKY,
		true
	)
	root.add_child(phys_sec["panel"])
	_populate_items(phys_sec["body"], PHYSICS_CALIBRATION_ITEMS)

	var vis_sec := _build_collapsible_section(
		"Visual & Lighting Calibration",
		ToyboxTheme.ACCENT_GRAPE,
		true
	)
	root.add_child(vis_sec["panel"])
	_populate_items(vis_sec["body"], VISUAL_CALIBRATION_ITEMS)

	var nudge_sec := _build_collapsible_section(
		"Live Pack Nudge & Reset",
		ToyboxTheme.ACCENT_TANGERINE,
		true
	)
	root.add_child(nudge_sec["panel"])
	_populate_nudge_and_reset(nudge_sec["body"])

	if not _section_headers.is_empty():
		_primary_focus = _section_headers[0]
	_wire_focus()


func _build_banner() -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(Color("#FFF5DB"), ToyboxTheme.ACCENT_GRAPE, 14, 2, 2)
	)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	box.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	var tex := ToyboxTheme.get_icon("sliders")
	if tex != null:
		var icon := TextureRect.new()
		icon.texture = tex
		icon.custom_minimum_size = Vector2(22.0, 22.0)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.modulate = ToyboxTheme.ACCENT_GRAPE
		row.add_child(icon)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.add_theme_constant_override("separation", 2)
	row.add_child(text_col)

	var title := Label.new()
	title.text = "Advanced Tuning Lab"
	title.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	text_col.add_child(title)

	var desc := Label.new()
	desc.text = "Raw physics & shader calibration. Edits apply live with 120ms debounce."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_override("font", ToyboxTheme.get_font_semibold())
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	text_col.add_child(desc)
	return box


func _build_collapsible_section(title: String, accent: Color, expanded: bool) -> Dictionary:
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
	hdr_btn.text = _format_section_header(title, expanded)
	hdr_btn.pressed.connect(func() -> void:
		var next_expanded := not bool(state["expanded"])
		state["expanded"] = next_expanded
		body.visible = next_expanded
		hdr_btn.text = _format_section_header(title, next_expanded)
		_wire_focus()
	)

	_section_headers.append(hdr_btn)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, hdr_btn)

	return {"panel": panel, "header": hdr_btn, "body": body}


func _populate_items(body: VBoxContainer, items: Array[Dictionary]) -> void:
	for spec in items:
		var kind := str(spec.get("kind", "slider"))
		var builder: Callable = _control_builders.get(kind, Callable())
		if builder.is_valid():
			builder.call(body, spec)


func _add_slider_item(parent: VBoxContainer, spec: Dictionary) -> void:
	var key := str(spec["key"])
	var min_v := float(spec["min"])
	var max_v := float(spec["max"])
	var step_v := float(spec["step"])
	var def_v := float(spec["default"])
	var fmt := str(spec.get("fmt", "float2"))
	var is_int := bool(spec.get("is_int", false))
	var hint := str(spec.get("hint", ""))

	var row := ToyboxWidgets.ToySliderRow.new(str(spec["label"]), min_v, max_v, step_v, def_v)
	row.custom_minimum_size = Vector2(0.0, 38.0)
	row.add_theme_constant_override("separation", 5)
	row.title_label.custom_minimum_size = Vector2(138.0, 0.0)
	row.title_label.add_theme_font_size_override("font_size", 13)
	row.title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ToyboxWidgets.ToyTooltip.attach(row.title_label, hint)
	row.btn_minus.custom_minimum_size = Vector2(26.0, 28.0)
	row.btn_plus.custom_minimum_size = Vector2(26.0, 28.0)
	ToyboxWidgets.ToyTooltip.attach(row.slider, hint)
	row.val_label.custom_minimum_size = Vector2(88.0, 0.0)
	row.val_label.add_theme_font_size_override("font_size", 12)
	row.val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.val_label.text = _format_value(fmt, def_v)

	row.value_changed.connect(func(raw_v: float) -> void:
		var snapped := snappedf(raw_v, step_v)
		row.val_label.text = _format_value(fmt, snapped)
		if _syncing:
			return
		var payload: Variant = int(round(snapped)) if is_int else snapped
		_queue_tuning_patch(key, payload)
	)

	parent.add_child(row)
	_slider_entries[key] = {"row": row, "spec": spec}
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, row.slider)


func _add_toggle_item(parent: VBoxContainer, spec: Dictionary) -> void:
	var key := str(spec["key"])
	var def_v := bool(spec.get("default", true))
	var hint := str(spec.get("hint", ""))

	var row := ToyboxWidgets.ToyToggleRow.new(str(spec["label"]), def_v)
	row.custom_minimum_size = Vector2(0.0, 40.0)
	row.title_label.add_theme_font_size_override("font_size", 13)
	ToyboxWidgets.ToyTooltip.attach(row.title_label, hint)
	ToyboxWidgets.ToyTooltip.attach(row.check_btn, hint)
	row.toggled.connect(func(pressed: bool) -> void:
		if _syncing:
			return
		_queue_tuning_patch(key, pressed)
	)

	parent.add_child(row)
	_toggle_entries[key] = {"row": row, "spec": spec}
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, row.check_btn)


func _populate_nudge_and_reset(body: VBoxContainer) -> void:
	var nudge_row := HBoxContainer.new()
	nudge_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nudge_row.add_theme_constant_override("separation", 6)
	body.add_child(nudge_row)

	_nudge_buttons.clear()
	for spec in NUDGE_SPECS:
		var kind := str(spec["kind"])
		var label_text := str(spec["label"])
		var btn := ToyboxWidgets.ToyButton.make(
			label_text,
			spec["color"],
			"",
			Color.WHITE,
			42.0
		)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(func() -> void:
			_on_nudge_pressed(kind, label_text)
		)
		nudge_row.add_child(btn)
		_nudge_buttons.append(btn)
		if _scroll != null:
			ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, btn)

	_reset_btn = ToyboxWidgets.ToyButton.make(
		"Reset Tuning to Profile",
		ToyboxTheme.ACCENT_RED,
		"",
		Color.WHITE,
		44.0
	)
	_reset_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reset_btn.add_theme_font_size_override("font_size", 14)
	_reset_btn.pressed.connect(_on_reset_tuning_to_profile)
	body.add_child(_reset_btn)
	if _scroll != null:
		ToyboxWidgets.FocusHelper.ensure_visible_on_focus(_scroll, _reset_btn)


# ---------------------------------------------------------------------------
# Debounced Dispatch, Nudges, & Reset
# ---------------------------------------------------------------------------

func _queue_tuning_patch(key: String, value: Variant) -> void:
	_pending_patch[key] = value
	if _debounce_timer != null:
		_debounce_timer.start(DEBOUNCE_SEC)


func _flush_pending_patch() -> void:
	if _debounce_timer != null:
		_debounce_timer.stop()
	if _pending_patch.is_empty():
		return
	var patch := _pending_patch.duplicate(true)
	_pending_patch.clear()
	if _director == null or _director.active_scene == null:
		return

	var ov_phys: Dictionary = {}
	if _director.active_scene.overrides.has("physics") and _director.active_scene.overrides["physics"] is Dictionary:
		ov_phys = (_director.active_scene.overrides["physics"] as Dictionary).duplicate(true)
	for k in patch.keys():
		ov_phys[k] = patch[k]
	_director.active_scene.overrides["physics"] = ov_phys
	_director.set_physics_config(patch)


func _on_nudge_pressed(kind: String, label_text: String) -> void:
	if _director == null:
		toast_requested.emit("Director unavailable")
		return
	if _director.nudge_pack(kind):
		toast_requested.emit("Pack nudge: %s!" % label_text)
		return
	toast_requested.emit("No active racers to nudge")


func _on_reset_tuning_to_profile() -> void:
	_pending_patch.clear()
	if _debounce_timer != null:
		_debounce_timer.stop()
	if _director == null or _director.active_scene == null:
		toast_requested.emit("Director unavailable")
		return

	var catalog := _director.scene_catalog if _director.scene_catalog != null else SceneCatalogLoader.load_catalog()
	var next := SceneLoader.clone_scene(_director.active_scene)
	_strip_tuning_overrides(next)
	var resolved := SceneLoader.resolve_scene(next, catalog)

	if resolved.overrides.is_empty():
		_director.active_scene.overrides.clear()
	else:
		_director.active_scene.overrides = resolved.overrides.duplicate(true)

	_director.set_physics_config(resolved.physics.to_dict())
	refresh()
	toast_requested.emit("Reset tuning to profile defaults")


func _strip_tuning_overrides(scene: SceneTypes.SceneData) -> void:
	if scene == null or not scene.overrides.has("physics"):
		return
	var phys_v: Variant = scene.overrides["physics"]
	if not (phys_v is Dictionary):
		return
	var d := (phys_v as Dictionary).duplicate(true)
	for spec in PHYSICS_CALIBRATION_ITEMS:
		d.erase(str(spec["key"]))
	for spec in VISUAL_CALIBRATION_ITEMS:
		d.erase(str(spec["key"]))
	if d.is_empty():
		scene.overrides.erase("physics")
	else:
		scene.overrides["physics"] = d


func _get_current_physics_dict() -> Dictionary:
	if _director != null and _director.active_scene != null and _director.active_scene.physics != null:
		return _director.active_scene.physics.to_dict()
	return PhysicsConfig.get_default_config().to_dict()


func _wire_focus() -> void:
	if not is_inside_tree():
		return
	var visible_nudges: Array[Control] = []
	for ctrl in _nudge_buttons:
		if ctrl != null and ctrl.is_visible_in_tree():
			visible_nudges.append(ctrl)
	if not visible_nudges.is_empty():
		ToyboxWidgets.FocusHelper.wire_horizontal_row(visible_nudges, false)


static func _format_section_header(title: String, expanded: bool) -> String:
	return "%s  %s" % ["▼" if expanded else "▶", title]


# ---------------------------------------------------------------------------
# Value Formatters (matching src/ui/controls/physicsLab/sliderDefs.ts)
# ---------------------------------------------------------------------------

func _format_value(fmt_id: String, v: float) -> String:
	var fn: Callable = _formatters.get(fmt_id, Callable())
	if fn.is_valid():
		return str(fn.call(v))
	return "%.2f" % v


func _fmt_gravity(v: float) -> String:
	return "%.1f m/s²" % v


func _fmt_times2(v: float) -> String:
	return "%.2f×" % v


func _fmt_float1(v: float) -> String:
	return "%.1f" % v


func _fmt_float2(v: float) -> String:
	return "%.2f" % v


func _fmt_pct(v: float) -> String:
	return "%d%%" % roundi(v * 100.0)


func _fmt_off_or_pct(v: float) -> String:
	if v <= 0.01:
		return "Off"
	return "%d%%" % roundi(v * 100.0)


func _fmt_off_or_times2(v: float) -> String:
	if v <= 0.01:
		return "Off"
	return "%.2f×" % v


func _fmt_side_slide(v: float) -> String:
	if v <= 0.01:
		return "None"
	if v >= 0.99:
		return "Real-Life"
	return "%d%%" % roundi(v * 100.0)


func _fmt_flip_prev(v: float) -> String:
	if v <= 0.01:
		return "Off (0%)"
	if v >= 0.99:
		return "Max Speed (100%)"
	return "%d%%" % roundi(v * 100.0)


func _fmt_rubber_band(v: float) -> String:
	if v <= 0.01:
		return "Off (0%)"
	if v >= 0.99:
		return "Clustered (100%)"
	return "%d%%" % roundi(v * 100.0)


func _fmt_min_speed(v: float) -> String:
	if v <= 0.1:
		return "Off"
	return "%d km/h" % roundi(CarSpec.speed_to_scale_kmh(v))


func _fmt_lanes(v: float) -> String:
	var n := roundi(v)
	return "%d %s" % [n, "lane" if n == 1 else "lanes"]


func _fmt_metalness(v: float) -> String:
	if v <= 0.02:
		return "Enamel (0%)"
	return "%d%%" % roundi(v * 100.0)


func _fmt_roughness(v: float) -> String:
	var pct := roundi(v * 100.0)
	if v < 0.28:
		return "Gloss (%d%%)" % pct
	if v > 0.52:
		return "Matte (%d%%)" % pct
	return "Satin (%d%%)" % pct


func _fmt_bloom(v: float) -> String:
	if v <= 0.005:
		return "Off"
	return "%d%%" % roundi(v * 100.0)
