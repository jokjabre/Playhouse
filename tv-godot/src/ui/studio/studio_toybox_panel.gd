class_name StudioToyboxPanel extends Control
## Design Studio pillar 3 panel: Track Style picker, full Custom Track piece sliders,
## Car Pack picker + 3D Garage launch, Car Count stepper, Physics Profile picker,
## Playback Speed chips, Sound Pack chips, Siren mode & Emergency Lights toggle.

signal scene_edited(next_scene: SceneTypes.SceneData, structural: bool)
signal open_garage_requested()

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

const PLAYBACK_SPEEDS: Array[float] = [0.25, 0.5, 1.0, 1.5, 2.0]

var _scene: SceneTypes.SceneData = null
var _catalog: SceneCatalogLoader.SceneCatalogData = null
var _max_cars: int = 16
var _syncing: bool = false

var _style_flow: HFlowContainer = null
var _piece_sliders: Dictionary = {}
var _length_slider: ToyboxWidgets.ToySliderRow = null
var _elev_flow: HFlowContainer = null
var _fleet_flow: HFlowContainer = null
var _car_count_label: Label = null
var _car_minus_btn: ToyboxWidgets.ToyButton = null
var _car_plus_btn: ToyboxWidgets.ToyButton = null
var _profile_flow: HFlowContainer = null
var _speed_flow: HFlowContainer = null
var _speed_chips: Dictionary = {}
var _sound_flow: HFlowContainer = null
var _siren_flow: HFlowContainer = null
var _siren_chips: Dictionary = {}
var _lights_toggle: ToyboxWidgets.ToyToggleRow = null
var _first_focus: Control = null


func _init() -> void:
	name = "StudioToyboxPanel"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()


func refresh(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData,
	max_cars: int = 16
) -> void:
	_syncing = true
	_catalog = catalog if catalog != null else SceneCatalogLoader.load_catalog()
	_max_cars = clampi(max_cars, 1, 16)
	_scene = SceneLoader.clone_scene(scene) if scene != null else SceneLoader.get_default_factory_scene(_catalog)
	_rebuild_style_chips()
	_sync_custom_track_controls()
	_rebuild_elev_chips()
	_rebuild_fleet_chips()
	_sync_car_count_stepper()
	_rebuild_profile_chips()
	_sync_speed_chips()
	_rebuild_sound_chips()
	_sync_siren_controls()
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
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	# Track Style
	vbox.add_child(_make_section_label("Track Style"))
	_style_flow = _make_flow()
	vbox.add_child(_style_flow)

	# Custom Track Pieces
	var track_hdr := HBoxContainer.new()
	track_hdr.add_theme_constant_override("separation", 8)
	var track_lbl := _make_section_label("Custom Track Pieces")
	track_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_hdr.add_child(track_lbl)
	var reset_track_btn := ToyboxWidgets.ToyButton.make("Reset", ToyboxTheme.INK_MUTED, "", Color.WHITE, 34.0)
	reset_track_btn.custom_minimum_size = Vector2(72.0, 34.0)
	reset_track_btn.add_theme_font_size_override("font_size", 13)
	reset_track_btn.pressed.connect(_on_reset_custom_track)
	track_hdr.add_child(reset_track_btn)
	vbox.add_child(track_hdr)

	for spec in TRACK_PIECE_SLIDERS:
		var key := str(spec["key"])
		var row := _make_compact_slider(str(spec["label"]), 0.0, 10.0, 1.0, 4.0, "%d")
		row.value_changed.connect(func(v: float) -> void:
			_on_custom_track_edited(key, int(round(v)))
		)
		vbox.add_child(row)
		_piece_sliders[key] = row

	_length_slider = _make_compact_slider("Length", 100.0, 1000.0, 10.0, 340.0, "%dm")
	_length_slider.value_changed.connect(func(v: float) -> void:
		_on_custom_track_edited("lengthMeters", int(round(v)))
	)
	vbox.add_child(_length_slider)

	vbox.add_child(_make_sub_label("Elevation Profile"))
	_elev_flow = _make_flow()
	vbox.add_child(_elev_flow)

	# Car Pack + Garage CTA
	var fleet_hdr := HBoxContainer.new()
	fleet_hdr.add_theme_constant_override("separation", 8)
	var fleet_lbl := _make_section_label("Car Pack")
	fleet_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fleet_hdr.add_child(fleet_lbl)
	var garage_btn := ToyboxWidgets.ToyButton.make("Open 3D Garage", ToyboxTheme.ACCENT_SUN, "garage", ToyboxTheme.INK_DARK, 38.0)
	garage_btn.add_theme_font_size_override("font_size", 14)
	garage_btn.pressed.connect(func() -> void:
		open_garage_requested.emit()
	)
	fleet_hdr.add_child(garage_btn)
	vbox.add_child(fleet_hdr)

	_fleet_flow = _make_flow()
	vbox.add_child(_fleet_flow)

	# Car Count Stepper
	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 10)
	var count_lbl := _make_sub_label("Car Count")
	count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_row.add_child(count_lbl)

	_car_minus_btn = ToyboxWidgets.ToyButton.make("-", ToyboxTheme.INK_MUTED, "", Color.WHITE, 38.0)
	_car_minus_btn.custom_minimum_size = Vector2(44.0, 38.0)
	_car_minus_btn.pressed.connect(func() -> void:
		_on_step_car_count(-1)
	)
	count_row.add_child(_car_minus_btn)

	_car_count_label = Label.new()
	_car_count_label.custom_minimum_size = Vector2(64.0, 0.0)
	_car_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_car_count_label.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	_car_count_label.add_theme_font_size_override("font_size", 18)
	_car_count_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	count_row.add_child(_car_count_label)

	_car_plus_btn = ToyboxWidgets.ToyButton.make("+", ToyboxTheme.ACCENT_MINT, "", Color.WHITE, 38.0)
	_car_plus_btn.custom_minimum_size = Vector2(44.0, 38.0)
	_car_plus_btn.pressed.connect(func() -> void:
		_on_step_car_count(1)
	)
	count_row.add_child(_car_plus_btn)
	vbox.add_child(count_row)

	# Physics Profile
	vbox.add_child(_make_section_label("Physics Profile"))
	_profile_flow = _make_flow()
	vbox.add_child(_profile_flow)

	# Playback Speed
	vbox.add_child(_make_section_label("Playback Speed"))
	_speed_flow = _make_flow()
	for spd in PLAYBACK_SPEEDS:
		var chip := ToyboxWidgets.ToyChip.make("%s×" % _format_speed(spd), ToyboxTheme.ACCENT_TANGERINE)
		chip.custom_minimum_size = Vector2(70.0, 38.0)
		chip.add_theme_font_size_override("font_size", 14)
		var s_val := spd
		chip.pressed.connect(func() -> void:
			_on_select_speed(s_val)
		)
		_speed_flow.add_child(chip)
		_speed_chips[_format_speed(spd)] = chip
	vbox.add_child(_speed_flow)

	# Sound Pack
	vbox.add_child(_make_section_label("Sound Pack"))
	_sound_flow = _make_flow()
	vbox.add_child(_sound_flow)

	# Sirens & Emergency Lights
	vbox.add_child(_make_section_label("Sirens & Emergency Lights"))
	_siren_flow = _make_flow()
	for mode_id in DomainTypes.SIREN_MODES:
		var chip := ToyboxWidgets.ToyChip.make(mode_id.capitalize(), ToyboxTheme.ACCENT_RED)
		chip.custom_minimum_size = Vector2(96.0, 38.0)
		chip.add_theme_font_size_override("font_size", 14)
		var mid := mode_id
		chip.pressed.connect(func() -> void:
			_on_select_siren_mode(mid)
		)
		_siren_flow.add_child(chip)
		_siren_chips[mid] = chip
	vbox.add_child(_siren_flow)

	_lights_toggle = ToyboxWidgets.ToyToggleRow.new("Emergency Lights", true)
	_lights_toggle.custom_minimum_size = Vector2(0.0, 42.0)
	_lights_toggle.title_label.add_theme_font_size_override("font_size", 15)
	_lights_toggle.toggled.connect(_on_toggle_emergency_lights)
	vbox.add_child(_lights_toggle)


func _make_compact_slider(
	label_text: String,
	min_v: float,
	max_v: float,
	step_v: float,
	current_v: float,
	fmt: String
) -> ToyboxWidgets.ToySliderRow:
	var row := ToyboxWidgets.ToySliderRow.new(label_text, min_v, max_v, step_v, current_v)
	row.custom_minimum_size = Vector2(0.0, 38.0)
	row.add_theme_constant_override("separation", 6)
	row.title_label.custom_minimum_size = Vector2(118.0, 0.0)
	row.title_label.add_theme_font_size_override("font_size", 14)
	row.btn_minus.custom_minimum_size = Vector2(28.0, 30.0)
	row.btn_plus.custom_minimum_size = Vector2(28.0, 30.0)
	row.val_label.custom_minimum_size = Vector2(54.0, 0.0)
	row.val_label.add_theme_font_size_override("font_size", 14)
	row.val_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.val_label.text = fmt % current_v
	row.value_changed.connect(func(v: float) -> void:
		row.val_label.text = fmt % v
	)
	return row


func _make_section_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_override("font", ToyboxTheme.get_font_extrabold())
	lbl.add_theme_font_size_override("font_size", 16)
	lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	return lbl


func _make_sub_label(text: String) -> Label:
	var lbl := Label.new()
	lbl.text = text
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
# Sync / Rebuild
# ---------------------------------------------------------------------------

func _rebuild_style_chips() -> void:
	_clear_container(_style_flow)
	_first_focus = null
	var active_style := _scene.track_style_id if _scene != null else "mixed"
	for st in _catalog.track_styles:
		if st == null:
			continue
		var chip := _make_style_chip(st.id, st.name, st.id == active_style)
		_style_flow.add_child(chip)
		if _first_focus == null:
			_first_focus = chip
	_style_flow.add_child(_make_style_chip("custom", "Custom", active_style == "custom"))


func _make_style_chip(style_id: String, label_text: String, active: bool) -> ToyboxWidgets.ToyChip:
	var chip := ToyboxWidgets.ToyChip.make(label_text, ToyboxTheme.ACCENT_TANGERINE)
	chip.custom_minimum_size = Vector2(96.0, 38.0)
	chip.add_theme_font_size_override("font_size", 14)
	chip.set_active(active)
	chip.pressed.connect(func() -> void:
		_on_select_track_style(style_id)
	)
	return chip


func _sync_custom_track_controls() -> void:
	if _scene == null or _scene.custom_track == null:
		return
	var ct := _scene.custom_track.to_dict()
	for spec in TRACK_PIECE_SLIDERS:
		var key := str(spec["key"])
		var row := _piece_sliders.get(key, null) as ToyboxWidgets.ToySliderRow
		if row != null:
			var val := float(ct.get(key, 4))
			row.set_value_silent(val)
			row.val_label.text = "%d" % int(round(val))
	if _length_slider != null:
		var len_v := float(_scene.custom_track.length_meters)
		_length_slider.set_value_silent(len_v)
		_length_slider.val_label.text = "%dm" % int(round(len_v))


func _rebuild_elev_chips() -> void:
	_clear_container(_elev_flow)
	var active_elev := _scene.custom_track.elevation_profile if (_scene != null and _scene.custom_track != null) else "any"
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
	return chip


func _rebuild_fleet_chips() -> void:
	_clear_container(_fleet_flow)
	var active_fleet := _scene.fleet_id if _scene != null else "rainbow"
	for fl in _catalog.fleets:
		if fl == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(fl.name, ToyboxTheme.ACCENT_SUN)
		chip.custom_minimum_size = Vector2(114.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.set_active(fl.id == active_fleet)
		var fid := fl.id
		chip.pressed.connect(func() -> void:
			_on_select_fleet(fid)
		)
		_fleet_flow.add_child(chip)

	if _scene != null and not _scene.custom_fleet_slots.is_empty():
		var custom_chip := ToyboxWidgets.ToyChip.make("Custom Pack", ToyboxTheme.ACCENT_SUN)
		custom_chip.custom_minimum_size = Vector2(114.0, 38.0)
		custom_chip.add_theme_font_size_override("font_size", 13)
		custom_chip.set_active(active_fleet == "custom")
		custom_chip.pressed.connect(func() -> void:
			_on_select_fleet("custom")
		)
		_fleet_flow.add_child(custom_chip)


func _sync_car_count_stepper() -> void:
	var count := clampi(_scene.car_count if _scene != null else 6, 1, _max_cars)
	if _car_count_label != null:
		_car_count_label.text = "%d / %d" % [count, _max_cars]
	if _car_minus_btn != null:
		_car_minus_btn.disabled = (count <= 1)
	if _car_plus_btn != null:
		_car_plus_btn.disabled = (count >= _max_cars)


func _rebuild_profile_chips() -> void:
	_clear_container(_profile_flow)
	var active_prof := _scene.physics_profile_id if _scene != null else "classic"
	for pp in _catalog.physics_profiles:
		if pp == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(pp.name, ToyboxTheme.ACCENT_SKY)
		chip.custom_minimum_size = Vector2(114.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.set_active(pp.id == active_prof)
		var pid := pp.id
		chip.pressed.connect(func() -> void:
			_on_select_physics_profile(pid)
		)
		_profile_flow.add_child(chip)


func _sync_speed_chips() -> void:
	var cur := _scene.sim_speed if _scene != null else 1.0
	for spd in PLAYBACK_SPEEDS:
		var chip := _speed_chips.get(_format_speed(spd), null) as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(absf(cur - spd) < 0.04)


func _rebuild_sound_chips() -> void:
	_clear_container(_sound_flow)
	var active_sound := _scene.sound_pack if _scene != null else DomainTypes.DEFAULT_SOUND_PACK_ID
	for sp in _catalog.sound_packs:
		if sp == null:
			continue
		var chip := ToyboxWidgets.ToyChip.make(sp.name, ToyboxTheme.ACCENT_GRAPE)
		chip.custom_minimum_size = Vector2(118.0, 38.0)
		chip.add_theme_font_size_override("font_size", 13)
		chip.set_active(sp.id == active_sound)
		var sid := sp.id
		chip.pressed.connect(func() -> void:
			_on_select_sound_pack(sid)
		)
		_sound_flow.add_child(chip)


func _sync_siren_controls() -> void:
	var active_siren := _scene.siren_mode if _scene != null else "smart"
	for mode_key in _siren_chips.keys():
		var chip := _siren_chips[mode_key] as ToyboxWidgets.ToyChip
		if chip != null:
			chip.set_active(str(mode_key) == active_siren)
	if _lights_toggle != null:
		_lights_toggle.set_pressed_silent(_scene.emergency_lights_enabled if _scene != null else true)


# ---------------------------------------------------------------------------
# Handlers
# ---------------------------------------------------------------------------

func _on_select_track_style(style_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"trackStyleId": style_id}, _catalog)
	_scene = next
	_syncing = true
	_rebuild_style_chips()
	_syncing = false
	scene_edited.emit(next, true)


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
	_syncing = true
	_rebuild_style_chips()
	if key == "elevationProfile":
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


func _on_select_fleet(fleet_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"fleetId": fleet_id}, _catalog)
	_scene = next
	_syncing = true
	_rebuild_fleet_chips()
	_syncing = false
	scene_edited.emit(next, true)


func _on_step_car_count(delta: int) -> void:
	if _syncing or _scene == null:
		return
	var next_count := clampi(_scene.car_count + delta, 1, _max_cars)
	if next_count == _scene.car_count:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"carCount": next_count}, _catalog)
	_scene = next
	_syncing = true
	_sync_car_count_stepper()
	_syncing = false
	scene_edited.emit(next, true)


func _on_select_physics_profile(profile_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.clone_scene(_scene)
	_strip_profile_tuning_overrides(next, _catalog)
	next = SceneLoader.update_scene_toy_box(next, {"physicsProfileId": profile_id}, _catalog)
	_scene = next
	_syncing = true
	_rebuild_profile_chips()
	_syncing = false
	scene_edited.emit(next, false)


func _on_select_speed(speed_val: float) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"simSpeed": speed_val}, _catalog)
	_scene = next
	_syncing = true
	_sync_speed_chips()
	_syncing = false
	scene_edited.emit(next, false)


func _on_select_sound_pack(sound_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"soundPackId": sound_id}, _catalog)
	_scene = next
	_syncing = true
	_rebuild_sound_chips()
	_syncing = false
	scene_edited.emit(next, false)


func _on_select_siren_mode(mode_id: String) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"sirenMode": mode_id}, _catalog)
	_scene = next
	_syncing = true
	_sync_siren_controls()
	_syncing = false
	scene_edited.emit(next, false)


func _on_toggle_emergency_lights(enabled: bool) -> void:
	if _syncing or _scene == null:
		return
	var next := SceneLoader.update_scene_toy_box(_scene, {"emergencyLightsEnabled": enabled}, _catalog)
	_scene = next
	scene_edited.emit(next, false)


static func _strip_profile_tuning_overrides(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData
) -> void:
	if scene == null or not scene.overrides.has("physics"):
		return
	var phys_v: Variant = scene.overrides["physics"]
	if not (phys_v is Dictionary):
		return
	var preserve := ["trackLanes", "simSpeed", "lightingMode"]
	var d := (phys_v as Dictionary).duplicate(true)
	for k in catalog.defaults.physics.keys():
		var ks := str(k)
		if (ks in SceneLoader.LOOK_THEME_VISUAL_KEYS) or (ks in preserve):
			continue
		d.erase(ks)
	for prof in catalog.physics_profiles:
		if prof == null:
			continue
		for k in prof.values.keys():
			d.erase(str(k))
	if d.is_empty():
		scene.overrides.erase("physics")
	else:
		scene.overrides["physics"] = d


static func _format_speed(val: float) -> String:
	if is_equal_approx(val, roundf(val)):
		return "%.1f" % val
	if absf(val * 10.0 - roundf(val * 10.0)) < 0.01:
		return "%.1f" % val
	return "%.2f" % val


static func _clear_container(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
