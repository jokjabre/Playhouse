class_name PerfProfilerOverlay extends Control
## Toggleable 10-foot Android TV Performance Profiler & Live A/B Diagnostic Bar.
## Hidden by default with zero runtime overhead when disabled. Lets TV users inspect
## FPS, frame-time percentiles, CPU/GPU breakdown, device hardware, and live A/B deltas
## (e.g., Auto baseline vs 0.35x GPU fillrate test or TV-Low) directly on the TV screen.

signal diagnostic_scale_changed(scale_override: float)
signal quality_mode_selected(quality_mode: String)
signal fps_cap_selected(fps_cap: int)
signal profiler_disabled()
signal controls_bar_closed()

const UI_REFRESH_INTERVAL_SEC: float = 0.25

const BTN_SCALE: int = 0
const BTN_QUALITY: int = 1
const BTN_PIN: int = 2
const BTN_RESET: int = 3
const BTN_FPS_CAP: int = 4
const BTN_WATCH: int = 5
const BTN_OFF: int = 6

const SCALE_PRESETS: PackedFloat32Array = [0.0, 0.35, 0.50, 0.67, 1.0]
const SCALE_LABELS: Array[String] = [
	"Scale: Auto",
	"Scale: 0.35x (GPU)",
	"Scale: 0.50x",
	"Scale: 0.67x (720p)",
	"Scale: 1.00x",
]

const QUALITY_PRESETS: Array[String] = ["auto", "ultra", "high", "medium", "tv-low"]
const QUALITY_LABELS: Array[String] = [
	"Qual: Auto",
	"Qual: Ultra GPU",
	"Qual: High",
	"Qual: Med",
	"Qual: TV-Low",
]

var _stats: PerfProfilerStats = PerfProfilerStats.new()
var _live_snap: PerfProfilerStats.Snapshot = PerfProfilerStats.Snapshot.new()

var _enabled: bool = false
var _controls_open: bool = false
var _refresh_accum: float = 0.0
var _scale_preset_idx: int = 0
var _quality_preset_idx: int = 0
var _focused_btn_idx: int = BTN_SCALE

var _device_summary: String = ""
var _renderer_name: String = ""
var _active_tier_name: String = RenderQualityProfile.TIER_HIGH
var _active_quality_mode: String = "auto"
var _active_msaa_text: String = "2x"
var _active_shadows_enabled: bool = true
var _active_3d_scale: float = 1.0
var _active_viewport_size: Vector2 = Vector2(1920.0, 1080.0)
var _active_scene_label: String = ""
var _active_physics_hz: float = 120.0
var _active_fps_cap: int = TvPerfScaler.FPS_CAP_OFF

var _card: PanelContainer = null
var _card_style: StyleBoxFlat = null
var _header_lbl: Label = null
var _fps_lbl: Label = null
var _cpu_lbl: Label = null
var _gpu_lbl: Label = null
var _dev_lbl: Label = null
var _delta_lbl: Label = null
var _controls_box: VBoxContainer = null
var _hint_lbl: Label = null
var _buttons: Array[Button] = []
var _nav_handlers: Dictionary[String, Callable] = {}


func _init() -> void:
	name = "PerfProfilerOverlay"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_cache_device_info()
	_build_layout()
	_nav_handlers = {
		"ui_left": Callable(self, &"_nav_left"),
		"ui_right": Callable(self, &"_nav_right"),
		"ui_accept": Callable(self, &"_nav_accept"),
		"ui_cancel": Callable(self, &"_nav_cancel"),
	}


func is_profiler_enabled() -> bool:
	return _enabled


func is_controls_open() -> bool:
	return _enabled and _controls_open


func get_stats() -> PerfProfilerStats:
	return _stats


func get_focused_button_index() -> int:
	return _focused_btn_idx


func get_diagnostic_scale_override() -> float:
	return SCALE_PRESETS[_scale_preset_idx]


func get_selected_quality_mode() -> String:
	return QUALITY_PRESETS[_quality_preset_idx]


func get_selected_fps_cap() -> int:
	return _active_fps_cap


func get_fps_text() -> String:
	return _fps_lbl.text if _fps_lbl != null else ""


func get_delta_text() -> String:
	return _delta_lbl.text if _delta_lbl != null else ""


func open_profiler(with_controls: bool = true) -> void:
	var was_enabled: bool = _enabled
	_enabled = true
	visible = true
	if not was_enabled:
		_stats.reset()
		_refresh_accum = UI_REFRESH_INTERVAL_SEC
	set_controls_open(with_controls)
	_refresh_labels()


func disable_profiler(reset_overrides: bool = true) -> void:
	_enabled = false
	_controls_open = false
	visible = false
	_release_controls_focus()
	if _card != null:
		_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _controls_box != null:
		_controls_box.visible = false
	if reset_overrides and _scale_preset_idx != 0:
		_scale_preset_idx = 0
		_sync_button_labels()
		diagnostic_scale_changed.emit(0.0)
	profiler_disabled.emit()


func set_controls_open(open_bar: bool) -> void:
	if not _enabled:
		_controls_open = false
		return
	_controls_open = open_bar
	if _controls_box != null:
		_controls_box.visible = _controls_open
	if _card != null:
		_card.mouse_filter = Control.MOUSE_FILTER_STOP if _controls_open else Control.MOUSE_FILTER_IGNORE
	if _card_style != null:
		_card_style.border_color = (
			Color(0.22, 0.78, 0.98, 0.90)
			if _controls_open
			else Color(0.24, 0.36, 0.52, 0.55)
		)
	if _controls_open:
		focus_button(_focused_btn_idx)
	else:
		_release_controls_focus()


func sync_runtime_state(
	quality_mode: String,
	profile: RenderQualityProfile,
	effective_scale: float,
	viewport_size: Vector2,
	scene_label: String = "",
	physics_hz: float = -1.0,
	fps_cap: int = -1
) -> void:
	_active_quality_mode = quality_mode if not quality_mode.is_empty() else "auto"
	var q_idx: int = QUALITY_PRESETS.find(_active_quality_mode)
	if q_idx >= 0:
		_quality_preset_idx = q_idx
	if profile != null:
		_active_tier_name = profile.tier_name
		_active_shadows_enabled = profile.shadows_enabled
		_active_msaa_text = _format_msaa(profile.msaa_3d)
		if physics_hz <= 0.0:
			_active_physics_hz = clampf(profile.physics_hz, 30.0, 240.0)
	if physics_hz > 0.0:
		_active_physics_hz = clampf(physics_hz, 30.0, 240.0)
	if fps_cap >= 0:
		_active_fps_cap = TvPerfScaler.normalize_fps_cap(fps_cap)
	_active_3d_scale = clampf(effective_scale, 0.1, 1.0)
	if viewport_size.x > 1.0 and viewport_size.y > 1.0:
		_active_viewport_size = viewport_size
	if not scene_label.is_empty():
		_active_scene_label = scene_label
	_sync_button_labels()


func record_frame_sample(
	frame_ms: float,
	physics_ms: float,
	visuals_ms: float,
	events_audio_ms: float,
	substeps: int,
	delta_sec: float
) -> void:
	if not _enabled:
		return
	_stats.record_sample(frame_ms, physics_ms, visuals_ms, events_audio_ms, substeps)
	_refresh_accum += maxf(0.0, delta_sec)
	if _refresh_accum >= UI_REFRESH_INTERVAL_SEC:
		_refresh_accum = 0.0
		_refresh_labels()


func force_refresh() -> void:
	if _enabled:
		_refresh_labels()


func focus_button(idx: int) -> int:
	if _buttons.is_empty():
		return 0
	_focused_btn_idx = clampi(idx, 0, _buttons.size() - 1)
	if is_inside_tree() and _controls_open:
		_buttons[_focused_btn_idx].grab_focus()
	return _focused_btn_idx


func handle_navigation_input(action: String) -> bool:
	if not _controls_open:
		return false
	var handler: Callable = _nav_handlers.get(action, Callable())
	if not handler.is_valid():
		return false
	return bool(handler.call())


func _nav_left() -> bool:
	focus_button((_focused_btn_idx - 1 + _buttons.size()) % _buttons.size())
	return true


func _nav_right() -> bool:
	focus_button((_focused_btn_idx + 1) % _buttons.size())
	return true


func _nav_accept() -> bool:
	_activate_button(_focused_btn_idx)
	return true


func _nav_cancel() -> bool:
	set_controls_open(false)
	controls_bar_closed.emit()
	return true


func _activate_button(idx: int) -> void:
	if idx == BTN_SCALE:
		_scale_preset_idx = (_scale_preset_idx + 1) % SCALE_PRESETS.size()
		_stats.reset()
		_sync_button_labels()
		diagnostic_scale_changed.emit(SCALE_PRESETS[_scale_preset_idx])
		_refresh_labels()
	elif idx == BTN_QUALITY:
		_quality_preset_idx = (_quality_preset_idx + 1) % QUALITY_PRESETS.size()
		_stats.reset()
		_sync_button_labels()
		quality_mode_selected.emit(QUALITY_PRESETS[_quality_preset_idx])
		_refresh_labels()
	elif idx == BTN_PIN:
		if _stats.has_baseline():
			_stats.clear_baseline()
		else:
			_refresh_live_snapshot()
			_stats.pin_baseline(_live_snap)
		_sync_button_labels()
		_refresh_labels()
	elif idx == BTN_RESET:
		_stats.reset()
		_refresh_labels()
	elif idx == BTN_FPS_CAP:
		if _active_fps_cap == TvPerfScaler.FPS_CAP_60:
			_active_fps_cap = TvPerfScaler.FPS_CAP_SMOOTH_30
		elif _active_fps_cap == TvPerfScaler.FPS_CAP_SMOOTH_30:
			_active_fps_cap = TvPerfScaler.FPS_CAP_OFF
		else:
			_active_fps_cap = TvPerfScaler.FPS_CAP_60
		_stats.reset()
		_sync_button_labels()
		fps_cap_selected.emit(_active_fps_cap)
		_refresh_labels()
	elif idx == BTN_WATCH:
		set_controls_open(false)
		controls_bar_closed.emit()
	elif idx == BTN_OFF:
		disable_profiler(true)


func _refresh_live_snapshot() -> void:
	var dc: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var tris: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)
	var tag: String = "%s/%s %.2fx" % [
		_active_quality_mode,
		_active_tier_name,
		_active_3d_scale,
	]
	_stats.compute_snapshot_into(_live_snap, dc, tris, _active_3d_scale, tag)


func _refresh_labels() -> void:
	_refresh_live_snapshot()

	if _header_lbl != null:
		var override_val: float = SCALE_PRESETS[_scale_preset_idx]
		var mode_tag: String = "3D SCALE OVERRIDE %.2fx" % override_val if override_val > 0.0 else "BASELINE / AUTO SCALE"
		var scene_suffix: String = "  ·  %s" % _active_scene_label if not _active_scene_label.is_empty() else ""
		_header_lbl.text = "PERF PROFILER  [%s]%s" % [mode_tag, scene_suffix]

	if _fps_lbl != null:
		if _live_snap.sample_count <= 0:
			_fps_lbl.text = "FPS  --.-  (collecting samples...)"
			_fps_lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.98))
		else:
			_fps_lbl.text = "FPS  %.1f  (1%%L %.1f)  |  Frame %.1f ms  (p99 %.1f | max %.1f)  |  Hitches %d (%d tot)  |  Up %s" % [
				_live_snap.avg_fps,
				_live_snap.low_1pct_fps,
				_live_snap.avg_frame_ms,
				_live_snap.p99_frame_ms,
				_live_snap.max_frame_ms,
				_live_snap.window_hitches,
				_live_snap.total_hitches,
				PerfProfilerStats.format_uptime(_live_snap.uptime_sec),
			]
			var fps_col := Color(0.24, 0.90, 0.48)
			var red_cut: float = 23.0 if _active_fps_cap == TvPerfScaler.FPS_CAP_SMOOTH_30 else 40.0
			var amber_cut: float = 28.0 if _active_fps_cap == TvPerfScaler.FPS_CAP_SMOOTH_30 else 54.0
			if _live_snap.avg_fps < red_cut:
				fps_col = Color(0.98, 0.38, 0.42)
			elif _live_snap.avg_fps < amber_cut:
				fps_col = Color(0.98, 0.76, 0.22)
			_fps_lbl.add_theme_color_override("font_color", fps_col)

	if _cpu_lbl != null:
		_cpu_lbl.text = "CPU  Sim %.2f ms (%.1f sub @%dHz)  |  Vis %.2f ms  |  Aud/Ev %.2f ms  |  Script %.2f ms" % [
			_live_snap.avg_physics_ms,
			_live_snap.avg_substeps,
			int(roundf(_active_physics_hz)),
			_live_snap.avg_visuals_ms,
			_live_snap.avg_events_audio_ms,
			_live_snap.avg_script_total_ms,
		]

	if _gpu_lbl != null:
		var ren_w: int = int(roundf(_active_viewport_size.x * _active_3d_scale))
		var ren_h: int = int(roundf(_active_viewport_size.y * _active_3d_scale))
		var tris_k: float = float(_live_snap.triangles) * 0.001
		var cap_tag: String = ""
		if _active_fps_cap == TvPerfScaler.FPS_CAP_SMOOTH_30:
			cap_tag = "  |  Cap 30"
		elif _active_fps_cap == TvPerfScaler.FPS_CAP_60:
			cap_tag = "  |  Cap 60"
		_gpu_lbl.text = "GPU  DC %d  |  Tris %.1fk  |  3D %dx%d (%.2fx)  |  %s [%s]  |  MSAA %s  |  Shdw %s%s" % [
			_live_snap.draw_calls,
			tris_k,
			ren_w,
			ren_h,
			_active_3d_scale,
			_active_tier_name,
			_active_quality_mode,
			_active_msaa_text,
			"On" if _active_shadows_enabled else "Off",
			cap_tag,
		]

	if _dev_lbl != null:
		var dev_text: String = "DEV  %s" % _device_summary
		var static_mem: int = OS.get_static_memory_usage()
		if static_mem > 0:
			dev_text += "  |  Mem %.1f MB" % (float(static_mem) / 1048576.0)
		var vram_bytes: int = RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_VIDEO_MEM_USED
		)
		if vram_bytes > 0:
			dev_text += "  |  VRAM %.1f MB" % (float(vram_bytes) / 1048576.0)
		_dev_lbl.text = dev_text

	if _delta_lbl != null:
		var delta_str: String = _stats.format_delta_summary(_live_snap)
		_delta_lbl.visible = not delta_str.is_empty()
		_delta_lbl.text = delta_str


func _sync_button_labels() -> void:
	if _buttons.size() <= BTN_OFF:
		return
	_buttons[BTN_SCALE].text = SCALE_LABELS[_scale_preset_idx]
	_buttons[BTN_QUALITY].text = QUALITY_LABELS[_quality_preset_idx]
	_buttons[BTN_PIN].text = "Clear Pin A" if _stats.has_baseline() else "Pin A"
	if _active_fps_cap == TvPerfScaler.FPS_CAP_SMOOTH_30:
		_buttons[BTN_FPS_CAP].text = "Cap: 30"
	elif _active_fps_cap == TvPerfScaler.FPS_CAP_60:
		_buttons[BTN_FPS_CAP].text = "Cap: 60"
	else:
		_buttons[BTN_FPS_CAP].text = "Cap: Off"


func _cache_device_info() -> void:
	var method: String = RenderingServer.get_current_rendering_method()
	if method.is_empty():
		method = str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "mobile"))
	_renderer_name = method
	var adapter: String = RenderingServer.get_video_adapter_name()
	if adapter.is_empty():
		adapter = "Unknown GPU"
	elif adapter.length() > 38:
		adapter = adapter.substr(0, 38) + "..."
	var cores: int = OS.get_processor_count()
	var abi := UpdateChecker.detect_device_abi()
	var abi_bits := UpdateChecker.format_abi_label(abi)
	if abi_bits.is_empty():
		abi_bits = "64-bit" if OS.has_feature("64") else ("32-bit" if OS.has_feature("32") else "")
	var arch_raw := Engine.get_architecture_name().strip_edges()
	var arch_label := ("%s (%s)" % [abi_bits, arch_raw]) if (not abi_bits.is_empty() and not arch_raw.is_empty()) else (abi_bits if not abi_bits.is_empty() else arch_raw)
	_device_summary = "%s  |  %s  |  %d cores%s" % [
		_renderer_name,
		adapter,
		cores,
		("  |  %s" % arch_label) if not arch_label.is_empty() else "",
	]


static func _format_msaa(msaa_mode: int) -> String:
	if msaa_mode == Viewport.MSAA_4X:
		return "4x"
	if msaa_mode == Viewport.MSAA_2X:
		return "2x"
	if msaa_mode == Viewport.MSAA_8X:
		return "8x"
	return "Off"


func _release_controls_focus() -> void:
	if not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var owner := vp.gui_get_focus_owner()
	if owner != null and owner in _buttons:
		owner.release_focus()


func _build_layout() -> void:
	_card = PanelContainer.new()
	_card.position = Vector2(44.0, 126.0)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = Color(0.03, 0.05, 0.10, 0.86)
	_card_style.border_color = Color(0.24, 0.36, 0.52, 0.55)
	_card_style.set_border_width_all(2)
	_card_style.set_corner_radius_all(16)
	_card_style.content_margin_left = 20
	_card_style.content_margin_right = 20
	_card_style.content_margin_top = 14
	_card_style.content_margin_bottom = 14
	_card.add_theme_stylebox_override("panel", _card_style)
	add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(vbox)

	_header_lbl = _make_stat_label("PERF PROFILER", 15, Color(0.42, 0.84, 1.0))
	vbox.add_child(_header_lbl)

	_fps_lbl = _make_stat_label("FPS  --.-", 21, Color(0.95, 0.98, 1.0))
	vbox.add_child(_fps_lbl)

	_cpu_lbl = _make_stat_label("CPU  --", 17, Color(0.86, 0.91, 0.98))
	vbox.add_child(_cpu_lbl)

	_gpu_lbl = _make_stat_label("GPU  --", 17, Color(0.82, 0.89, 0.96))
	vbox.add_child(_gpu_lbl)

	_dev_lbl = _make_stat_label("DEV  --", 15, Color(0.66, 0.75, 0.86))
	vbox.add_child(_dev_lbl)

	_delta_lbl = _make_stat_label("", 18, Color(0.32, 0.95, 0.78))
	_delta_lbl.visible = false
	vbox.add_child(_delta_lbl)

	_controls_box = VBoxContainer.new()
	_controls_box.add_theme_constant_override("separation", 8)
	_controls_box.visible = false
	vbox.add_child(_controls_box)

	var sep := HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls_box.add_child(sep)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	_controls_box.add_child(btn_row)

	var labels: Array[String] = [
		SCALE_LABELS[0],
		QUALITY_LABELS[0],
		"Pin A",
		"Reset",
		"Cap: 60",
		"Keep HUD",
		"Turn Off",
	]
	for i in range(labels.size()):
		var btn := _make_tool_button(labels[i], i)
		btn_row.add_child(btn)
		_buttons.append(btn)

	_hint_lbl = _make_stat_label(
		"Tip: Pin A on Auto, then switch Scale -> 0.35x (GPU) to test GPU vs CPU. Back = Keep HUD.",
		14,
		Color(0.64, 0.74, 0.86)
	)
	_controls_box.add_child(_hint_lbl)
	_wire_button_focus()


func _make_stat_label(initial_text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = initial_text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _make_tool_button(label_text: String, idx: int) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(132.0, 48.0)
	btn.focus_mode = Control.FOCUS_ALL
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))

	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.10, 0.16, 0.26, 0.96)
	normal.border_color = Color(0.28, 0.38, 0.54, 0.85)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	normal.content_margin_left = 12
	normal.content_margin_right = 12

	var focused := StyleBoxFlat.new()
	focused.bg_color = Color(0.14, 0.30, 0.48, 1.0)
	focused.border_color = Color(0.22, 0.78, 0.98, 1.0)
	focused.set_border_width_all(3)
	focused.set_corner_radius_all(10)
	focused.content_margin_left = 12
	focused.content_margin_right = 12

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", focused)
	btn.add_theme_stylebox_override("focus", focused)
	btn.add_theme_stylebox_override("pressed", focused)
	btn.pressed.connect(func() -> void:
		_focused_btn_idx = idx
		_activate_button(idx)
	)
	btn.focus_entered.connect(func() -> void:
		_focused_btn_idx = idx
	)
	return btn


func _wire_button_focus() -> void:
	for i in range(_buttons.size()):
		var btn := _buttons[i]
		if not btn.is_inside_tree():
			continue
		var prev_idx: int = (i - 1 + _buttons.size()) % _buttons.size()
		var next_idx: int = (i + 1) % _buttons.size()
		var self_path: NodePath = btn.get_path()
		btn.focus_neighbor_left = _buttons[prev_idx].get_path()
		btn.focus_neighbor_right = _buttons[next_idx].get_path()
		btn.focus_neighbor_top = self_path
		btn.focus_neighbor_bottom = self_path


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		_wire_button_focus()
