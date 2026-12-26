class_name ResultsBanner extends Control
## Compact, buttonless, non-blocking Bright Toybox celebration card shown only
## when a race finishes (during the finale animation + brief read hold).
## Anchored top-right below the status strip so it never overlaps cars, corner pills,
## or the bottom action bar.

signal dismissed()

const MAX_SUMMARY_ROWS: int = 3

var _is_shown: bool = false

var _card: PanelContainer = null
var _course_label: Label = null
var _winner_label: Label = null
var _standings_box: VBoxContainer = null


func _init() -> void:
	name = "ResultsBanner"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	ToyboxTheme.apply_to_control(self)
	_build_layout()


func show_snapshot(snapshot: SimTypes.RaceSnapshotData) -> void:
	_populate_snapshot(snapshot)
	_is_shown = true
	visible = true


func dismiss() -> void:
	if not _is_shown and not visible:
		return
	_is_shown = false
	visible = false
	dismissed.emit()


func is_shown() -> bool:
	return _is_shown


func get_winner_text() -> String:
	return _winner_label.text if _winner_label != null else ""


func focus_primary_button() -> void:
	pass


func _populate_snapshot(snapshot: SimTypes.RaceSnapshotData) -> void:
	if _course_label != null:
		var cname := snapshot.course_name if (snapshot != null and not snapshot.course_name.is_empty()) else "Round Complete"
		_course_label.text = cname

	_clear_standings()
	if snapshot == null or snapshot.standings.is_empty():
		if _winner_label != null:
			_winner_label.text = "Finish!"
		return

	var winner: Dictionary = snapshot.standings[0]
	var winner_name := str(winner.get("name", "Winner"))
	if _winner_label != null:
		_winner_label.text = "%s Wins!" % winner_name

	var row_count := mini(MAX_SUMMARY_ROWS, snapshot.standings.size())
	for i in range(row_count):
		var entry: Dictionary = snapshot.standings[i]
		_add_standing_row(i + 1, entry, snapshot.scoring_mode)


func _clear_standings() -> void:
	if _standings_box == null:
		return
	for child in _standings_box.get_children():
		_standings_box.remove_child(child)
		child.queue_free()


func _add_standing_row(rank: int, entry: Dictionary, scoring_mode: String) -> void:
	var row_panel := PanelContainer.new()
	row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := ToyboxTheme.BG_SKY if rank == 1 else Color.WHITE
	var border := ToyboxTheme.ACCENT_SUN if rank == 1 else ToyboxTheme.INK_MUTED
	var sb := ToyboxTheme.make_panel_style(bg, border, 10, 2, 1)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	row_panel.add_theme_stylebox_override("panel", sb)
	_standings_box.add_child(row_panel)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 8)
	row_panel.add_child(hbox)

	var rank_lbl := Label.new()
	rank_lbl.text = "#%d" % rank
	rank_lbl.custom_minimum_size = Vector2(28.0, 0.0)
	rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eb_font := ToyboxTheme.get_font_extrabold()
	if eb_font != null:
		rank_lbl.add_theme_font_override("font", eb_font)
	rank_lbl.add_theme_font_size_override("font_size", 14)
	rank_lbl.add_theme_color_override("font_color", ToyboxTheme.ACCENT_TANGERINE if rank == 1 else ToyboxTheme.INK_MUTED)
	hbox.add_child(rank_lbl)

	var swatch := PanelContainer.new()
	swatch.custom_minimum_size = Vector2(12.0, 12.0)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sw_sb := StyleBoxFlat.new()
	sw_sb.bg_color = Color.html(str(entry.get("paintHex", "#29A8FF")))
	sw_sb.border_color = ToyboxTheme.BORDER_INK
	sw_sb.set_border_width_all(1)
	sw_sb.set_corner_radius_all(6)
	swatch.add_theme_stylebox_override("panel", sw_sb)
	hbox.add_child(swatch)

	var name_lbl := Label.new()
	name_lbl.text = str(entry.get("name", "Car"))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var b_font := ToyboxTheme.get_font_bold()
	if b_font != null:
		name_lbl.add_theme_font_override("font", b_font)
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	hbox.add_child(name_lbl)

	var metric_lbl := Label.new()
	metric_lbl.text = _format_entry_metric(entry, scoring_mode)
	metric_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_font := ToyboxTheme.get_font_semibold()
	if sb_font != null:
		metric_lbl.add_theme_font_override("font", sb_font)
	metric_lbl.add_theme_font_size_override("font_size", 13)
	metric_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	hbox.add_child(metric_lbl)


static func _format_entry_metric(entry: Dictionary, scoring_mode: String) -> String:
	if bool(entry.get("eliminated", false)):
		return "Eliminated"
	if entry.has("score") and scoring_mode != "race-order":
		return "%s pts" % str(entry.get("score", 0))
	if bool(entry.get("finished", false)):
		var finish_t := float(entry.get("finishTime", 0.0))
		if finish_t > 0.0:
			return "%.2fs" % finish_t
		return "Finished"
	var kmh := int(roundf(float(entry.get("topSpeedKmh", 0.0))))
	if kmh > 0:
		return "%d km/h" % kmh
	var pct := int(roundf(float(entry.get("progress", 0.0)) * 100.0))
	return "%d%%" % pct


func _build_layout() -> void:
	_card = PanelContainer.new()
	_card.anchor_left = 1.0
	_card.anchor_right = 1.0
	_card.anchor_top = 0.0
	_card.anchor_bottom = 0.0
	_card.offset_left = -358.0
	_card.offset_right = -18.0
	_card.offset_top = 74.0
	_card.custom_minimum_size = Vector2(340.0, 0.0)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_theme_stylebox_override(
		"panel",
		ToyboxTheme.make_panel_style(Color(ToyboxTheme.BG_CREAM, 0.94), ToyboxTheme.ACCENT_SUN, 18, 3, 5)
	)
	add_child(_card)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var header_row := HBoxContainer.new()
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_theme_constant_override("separation", 8)
	vbox.add_child(header_row)

	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge_sb := ToyboxTheme.make_panel_style(ToyboxTheme.ACCENT_SUN, ToyboxTheme.BORDER_INK, 10, 2, 1)
	badge_sb.content_margin_left = 8.0
	badge_sb.content_margin_right = 8.0
	badge_sb.content_margin_top = 2.0
	badge_sb.content_margin_bottom = 2.0
	badge.add_theme_stylebox_override("panel", badge_sb)
	header_row.add_child(badge)

	var badge_lbl := Label.new()
	badge_lbl.text = "FINISH"
	badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eb_font := ToyboxTheme.get_font_extrabold()
	if eb_font != null:
		badge_lbl.add_theme_font_override("font", eb_font)
	badge_lbl.add_theme_font_size_override("font_size", 11)
	badge_lbl.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	badge.add_child(badge_lbl)

	_course_label = Label.new()
	_course_label.text = "Show Finish"
	_course_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_course_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_course_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_font := ToyboxTheme.get_font_semibold()
	if sb_font != null:
		_course_label.add_theme_font_override("font", sb_font)
	_course_label.add_theme_font_size_override("font_size", 13)
	_course_label.add_theme_color_override("font_color", ToyboxTheme.INK_MUTED)
	header_row.add_child(_course_label)

	_winner_label = Label.new()
	_winner_label.text = "Winner!"
	_winner_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_winner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if eb_font != null:
		_winner_label.add_theme_font_override("font", eb_font)
	_winner_label.add_theme_font_size_override("font_size", 20)
	_winner_label.add_theme_color_override("font_color", ToyboxTheme.INK_DARK)
	vbox.add_child(_winner_label)

	_standings_box = VBoxContainer.new()
	_standings_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_standings_box.add_theme_constant_override("separation", 5)
	vbox.add_child(_standings_box)
