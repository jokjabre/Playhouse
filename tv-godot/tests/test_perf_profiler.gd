extends RefCounted
## Headless unit and integration tests for Stage 0 toggleable TV Performance Profiler:
## PerfProfilerStats ring buffer & Pin Baseline A delta comparison, TvPerfScaler diagnostic
## 0.35x override & reset, PerfProfilerOverlay D-pad controls, and main.tscn integration.


func run_tests(assert_fn: Callable) -> void:
	_test_stats_ring_buffer_and_percentiles(assert_fn)
	_test_stats_pin_baseline_and_deltas(assert_fn)
	_test_scaler_diagnostic_scale_override(assert_fn)
	_test_profiler_overlay_controls(assert_fn)
	_test_main_scene_profiler_integration(assert_fn)


func _test_stats_ring_buffer_and_percentiles(assert_fn: Callable) -> void:
	var stats := PerfProfilerStats.new()
	var snap := PerfProfilerStats.Snapshot.new()

	stats.compute_snapshot_into(snap)
	assert_fn.call(snap.sample_count == 0 and snap.avg_fps == 0.0, "Empty PerfProfilerStats returns 0 samples and 0 FPS")

	# Record 100 smooth 60 FPS samples (16.67ms) + 2 hitch spikes (40ms, 50ms).
	for _i in range(100):
		stats.record_sample(16.6667, 2.0, 1.5, 0.5, 2)
	stats.record_sample(40.0, 4.0, 2.0, 1.0, 4)
	stats.record_sample(50.0, 5.0, 2.5, 1.0, 5)

	stats.compute_snapshot_into(snap, 32, 18000, 1.0, "auto/high 1.00x")
	assert_fn.call(snap.sample_count == 102, "Stats records exact sample count below ring capacity")
	assert_fn.call(snap.window_hitches == 2 and snap.total_hitches == 2, "Stats detects >=32ms hitch samples")
	assert_fn.call(is_equal_approx(snap.max_frame_ms, 50.0), "Max frame time reflects worst spike (50ms)")
	assert_fn.call(snap.p99_frame_ms >= 39.9 and snap.p99_frame_ms <= 50.1, "p99 frame time reflects top 1%% spikes (got %.2f)" % snap.p99_frame_ms)
	assert_fn.call(snap.avg_fps > 54.0 and snap.avg_fps < 61.0, "Avg FPS computes accurately from mean frame ms (got %.1f)" % snap.avg_fps)
	assert_fn.call(snap.low_1pct_fps > 19.0 and snap.low_1pct_fps <= 26.0, "1%% low FPS computes from p99 frame ms (got %.1f)" % snap.low_1pct_fps)
	assert_fn.call(snap.avg_physics_ms > 1.9 and snap.avg_visuals_ms > 1.4 and snap.avg_script_total_ms > 3.8, "CPU breakdown averages compute accurately")
	assert_fn.call(PerfProfilerStats.format_uptime(125.4) == "02:05", "Uptime formats cleanly as MM:SS")

	# Overflow ring buffer (>120 smooth frames) should evict old spikes from window_hitches while keeping total_hitches.
	for _j in range(PerfProfilerStats.CAPACITY):
		stats.record_sample(16.0, 1.0, 1.0, 0.2, 2)
	stats.compute_snapshot_into(snap)
	assert_fn.call(snap.sample_count == PerfProfilerStats.CAPACITY, "Ring buffer caps sample_count at CAPACITY")
	assert_fn.call(snap.window_hitches == 0 and snap.total_hitches == 2, "Window hitches clear after wraparound while total_hitches persists")
	assert_fn.call(is_equal_approx(snap.max_frame_ms, 16.0), "Wraparound evicts stale max spikes from window")

	stats.reset()
	assert_fn.call(stats.get_sample_count() == 0, "reset() empties sample ring buffer")


func _test_stats_pin_baseline_and_deltas(assert_fn: Callable) -> void:
	var stats := PerfProfilerStats.new()
	var base_snap := PerfProfilerStats.Snapshot.new()
	var live_snap := PerfProfilerStats.Snapshot.new()

	# Baseline A: ~33.3 FPS (30ms frames), 6ms CPU, 40 draw calls.
	for _i in range(20):
		stats.record_sample(30.0, 3.5, 2.0, 0.5, 3)
	stats.compute_snapshot_into(base_snap, 40, 22000, 1.0, "auto/high 1.00x")
	stats.pin_baseline(base_snap)
	assert_fn.call(stats.has_baseline(), "pin_baseline stores Baseline A snapshot")

	# Live B (e.g., 0.35x GPU test): ~50.0 FPS (20ms frames), 5ms CPU, 36 draw calls.
	stats.reset()
	for _j in range(20):
		stats.record_sample(20.0, 3.0, 1.5, 0.5, 2)
	stats.compute_snapshot_into(live_snap, 36, 22000, 0.35, "auto/high 0.35x")

	var delta_text: String = stats.format_delta_summary(live_snap)
	assert_fn.call(delta_text.contains("+16.7 FPS"), "Delta summary reports positive FPS gain (got: %s)" % delta_text)
	assert_fn.call(delta_text.contains("-10.0 ms"), "Delta summary reports frame-time reduction (got: %s)" % delta_text)
	assert_fn.call(delta_text.contains("DC -4"), "Delta summary reports draw call delta (got: %s)" % delta_text)

	stats.clear_baseline()
	assert_fn.call(not stats.has_baseline() and stats.format_delta_summary(live_snap).is_empty(), "clear_baseline clears A/B comparison readout")


func _test_scaler_diagnostic_scale_override(assert_fn: Callable) -> void:
	var scaler := TvPerfScaler.new()
	scaler.set_mobile_tv_mode(true)

	# Baseline unchanged when diagnostic override is 0.0.
	assert_fn.call(is_equal_approx(scaler.get_diagnostic_scale_override(), 0.0), "Diagnostic scale override defaults to 0.0 (disabled)")
	assert_fn.call(is_equal_approx(scaler.get_effective_viewport_scale(Vector2(1920.0, 1080.0)), 1.0), "1080p baseline scale stays 1.0 when override disabled")
	assert_fn.call(scaler.get_effective_viewport_scale(Vector2(3840.0, 2160.0)) <= 0.51, "4K baseline cap stays intact when override disabled")

	# Setting 0.35x GPU fillrate override bypasses MIN_EFFECTIVE_SCALE (0.45) and 4K cap cleanly.
	var applied: float = scaler.set_diagnostic_scale_override(0.35)
	assert_fn.call(is_equal_approx(applied, 0.35), "0.35x diagnostic override returns 0.35")
	assert_fn.call(is_equal_approx(scaler.get_effective_viewport_scale(Vector2(1920.0, 1080.0)), 0.35), "Effective scale honors 0.35x override on 1080p")
	assert_fn.call(is_equal_approx(scaler.get_effective_viewport_scale(Vector2(3840.0, 2160.0)), 0.35), "Effective scale honors 0.35x override on 4K")

	# Clearing override restores baseline immediately.
	scaler.set_diagnostic_scale_override(0.0)
	assert_fn.call(is_equal_approx(scaler.get_effective_viewport_scale(Vector2(1920.0, 1080.0)), 1.0), "Clearing diagnostic override restores 1080p baseline scale")
	scaler.free()


func _test_profiler_overlay_controls(assert_fn: Callable) -> void:
	var overlay := PerfProfilerOverlay.new()
	assert_fn.call(not overlay.is_profiler_enabled() and not overlay.visible, "PerfProfilerOverlay starts disabled and hidden by default")

	var emitted_scales: Array[float] = []
	var emitted_qualities: Array[String] = []
	overlay.diagnostic_scale_changed.connect(func(s: float) -> void:
		emitted_scales.append(s)
	)
	overlay.quality_mode_selected.connect(func(q: String) -> void:
		emitted_qualities.append(q)
	)

	overlay.open_profiler(true)
	assert_fn.call(overlay.is_profiler_enabled() and overlay.is_controls_open() and overlay.visible, "open_profiler(true) shows overlay and A/B bar")

	# Feed samples & pin Baseline A.
	for _i in range(10):
		overlay.record_frame_sample(25.0, 2.5, 1.5, 0.5, 2, 0.025)
	overlay.force_refresh()
	assert_fn.call(overlay.get_fps_text().contains("40.0"), "Profiler formats live FPS readout")

	# Cycle Scale (BTN_SCALE = 0): Auto -> 0.35x (GPU).
	assert_fn.call(overlay.get_focused_button_index() == PerfProfilerOverlay.BTN_SCALE, "Initial focus starts on Scale button")
	overlay.handle_navigation_input("ui_accept")
	assert_fn.call(is_equal_approx(overlay.get_diagnostic_scale_override(), 0.35), "Activating Scale cycles Auto -> 0.35x (GPU)")
	assert_fn.call(emitted_scales.size() == 1 and is_equal_approx(emitted_scales[0], 0.35), "Scale cycle emits diagnostic_scale_changed(0.35)")

	# Move right to Quality (BTN_QUALITY = 1) and cycle auto -> high.
	overlay.handle_navigation_input("ui_right")
	assert_fn.call(overlay.get_focused_button_index() == PerfProfilerOverlay.BTN_QUALITY, "ui_right moves focus to Quality button")
	overlay.handle_navigation_input("ui_accept")
	assert_fn.call(emitted_qualities.size() == 1 and emitted_qualities[0] == "high", "Activating Quality emits quality_mode_selected")

	# Move right to Pin A (BTN_PIN = 2), add samples, and pin.
	for _j in range(10):
		overlay.record_frame_sample(20.0, 2.0, 1.0, 0.5, 2, 0.020)
	overlay.handle_navigation_input("ui_right")
	overlay.handle_navigation_input("ui_accept")
	assert_fn.call(overlay.get_stats().has_baseline(), "Activating Pin A captures Baseline A")
	assert_fn.call(not overlay.get_delta_text().is_empty(), "Pinning Baseline A displays live delta row")

	# Back (ui_cancel) closes controls bar while keeping live HUD visible.
	overlay.handle_navigation_input("ui_cancel")
	assert_fn.call(overlay.is_profiler_enabled() and overlay.visible and not overlay.is_controls_open(), "ui_cancel keeps read-only live HUD visible while closing A/B bar")

	# Disabling profiler resets temporary scale override back to Auto (0.0).
	overlay.disable_profiler(true)
	assert_fn.call(not overlay.is_profiler_enabled() and not overlay.visible, "disable_profiler hides overlay")
	assert_fn.call(is_equal_approx(overlay.get_diagnostic_scale_override(), 0.0), "Disabling profiler resets diagnostic scale override to Auto")
	assert_fn.call(emitted_scales.size() == 2 and is_equal_approx(emitted_scales[1], 0.0), "Disabling profiler emits diagnostic_scale_changed(0.0)")
	overlay.free()


func _test_main_scene_profiler_integration(assert_fn: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var main_scene := load("res://src/main.tscn") as PackedScene
	assert_fn.call(main_scene != null, "res://src/main.tscn loads for profiler integration test")
	if main_scene == null:
		return

	var main := main_scene.instantiate()
	tree.root.add_child(main)
	if not main.is_node_ready():
		main._ready()

	var hud := main.call(&"get_presentation_hud") as PresentationHud
	var profiler := main.call(&"get_perf_profiler") as PerfProfilerOverlay
	var scaler := main.call(&"get_perf_scaler") as TvPerfScaler
	assert_fn.call(profiler != null and not profiler.is_profiler_enabled(), "Main scene boots with PerfProfilerOverlay disabled (baseline untouched)")
	assert_fn.call(hud != null and hud.get_bar_button(PresentationHud.BTN_PERF) != null, "PresentationHud exposes BTN_PERF button")
	assert_fn.call(hud.get_bar_button(PresentationHud.BTN_PERF).text == "Perf: Off", "BTN_PERF starts labeled Perf: Off")

	# Toggle profiler via HUD Perf button.
	hud.perf_toggle_requested.emit()
	assert_fn.call(profiler.is_profiler_enabled() and profiler.is_controls_open(), "HUD Perf toggle opens PerfProfilerOverlay + A/B controls")
	assert_fn.call(hud.get_bar_button(PresentationHud.BTN_PERF).text == "Perf: On", "BTN_PERF updates to Perf: On")

	# Step frames through main._process while profiling is enabled.
	for _i in range(4):
		main._process(1.0 / 60.0)
	assert_fn.call(profiler.get_stats().get_sample_count() == 4, "Main _process feeds frame samples to PerfProfilerOverlay when enabled")

	# Trigger 0.35x scale override via profiler and confirm TvPerfScaler receives it.
	profiler.handle_navigation_input("ui_accept")
	assert_fn.call(is_equal_approx(scaler.get_diagnostic_scale_override(), 0.35), "Profiler Scale button updates TvPerfScaler diagnostic override to 0.35x")

	# Press Back -> closes A/B bar, keeps live HUD visible.
	main.call(&"_handle_back_action")
	assert_fn.call(profiler.is_profiler_enabled() and not profiler.is_controls_open(), "Back closes profiler A/B bar while keeping live HUD visible")

	# Stable build features hide BTN_PERF, disable active profiler, and block hotkeys/toggles.
	main.call(&"apply_build_features", BuildFeatures.for_channel(BuildFeatures.CHANNEL_STABLE))
	var perf_btn := hud.get_bar_button(PresentationHud.BTN_PERF)
	assert_fn.call(not perf_btn.visible and perf_btn.focus_mode == Control.FOCUS_NONE, "Stable build hides BTN_PERF from HUD bar")
	assert_fn.call(not profiler.is_profiler_enabled() and not profiler.visible, "Switching to Stable features disables any active profiler")
	hud.perf_toggle_requested.emit()
	main.call(&"_hotkey_perf")
	assert_fn.call(not profiler.is_profiler_enabled(), "Perf toggle and F3 hotkey are ignored on Stable builds")

	# D-pad Right from Drive in Auto mode + Stable build clamps on Drive (skips hidden Cam and hidden Perf)
	var director := main.call(&"get_show_director") as ShowDirector
	director.set_drive_mode("auto")
	hud.show_controls(PresentationHud.BTN_DRIVE)
	hud.handle_navigation_input("ui_right")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_DRIVE, "Stable Auto mode keeps D-pad Right clamped on last visible button (Drive)")

	# Dev build features re-enable BTN_PERF cleanly.
	main.call(&"apply_build_features", BuildFeatures.for_channel(BuildFeatures.CHANNEL_DEV))
	assert_fn.call(perf_btn.visible and perf_btn.focus_mode == Control.FOCUS_ALL, "Dev build shows BTN_PERF in HUD bar")
	hud.perf_toggle_requested.emit()
	assert_fn.call(profiler.is_profiler_enabled(), "Dev build allows opening PerfProfilerOverlay")

	# Embedded mode disables profiler and clears temporary scale override.
	main.call(&"set_embedded_mode", true)
	assert_fn.call(not profiler.is_profiler_enabled() and not profiler.visible, "Embedded Web Studio mode disables PerfProfilerOverlay")
	assert_fn.call(is_equal_approx(scaler.get_diagnostic_scale_override(), 0.0), "Embedded mode resets temporary scale override back to Auto")

	# BuildFeatures resolution & override rules
	var stable_rt := BuildFeatures.from_runtime({"releaseChannel": "stable"}, "", "", 0)
	var dev_rt := BuildFeatures.from_runtime({"releaseChannel": "dev"}, "", "", 0)
	var release_default := BuildFeatures.from_runtime({}, "", "", 0)
	var debug_default := BuildFeatures.from_runtime({}, "", "", 1)
	var stable_override := BuildFeatures.from_runtime({"releaseChannel": "stable", "features": {"perfProfiler": true}}, "", "", 0)
	var env_override := BuildFeatures.from_runtime({"releaseChannel": "dev"}, "", "perf_profiler=false", 0)
	assert_fn.call(not stable_rt.is_enabled(BuildFeatures.PERF_PROFILER), "Stable runtime_config disables perf_profiler")
	assert_fn.call(dev_rt.is_enabled(BuildFeatures.PERF_PROFILER), "Dev runtime_config enables perf_profiler")
	assert_fn.call(not release_default.is_enabled(BuildFeatures.PERF_PROFILER), "Release build without channel defaults to stable (perf_profiler off)")
	assert_fn.call(debug_default.is_enabled(BuildFeatures.PERF_PROFILER), "Debug/editor build without channel defaults to dev (perf_profiler on)")
	assert_fn.call(stable_override.is_enabled(BuildFeatures.PERF_PROFILER), "runtime_config features override can explicitly enable perf_profiler on stable")
	assert_fn.call(not env_override.is_enabled(BuildFeatures.PERF_PROFILER), "PLAYHOUSE_FEATURE_FLAGS override can explicitly disable perf_profiler on dev")

	tree.root.remove_child(main)
	main.free()
