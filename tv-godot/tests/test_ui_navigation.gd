extends RefCounted
## Headless tests for QrMatrix, QrOverlay, PresentationHud, PresetPickerOverlay,
## TvPerfScaler, and ShowDirector D-pad Pause/Next/Preset transitions.


func run_tests(assert_fn: Callable) -> void:
	_test_qr_matrix(assert_fn)
	_test_qr_overlay(assert_fn)
	_test_presentation_hud_and_director(assert_fn)
	_test_touch_and_pointer_controls(assert_fn)
	_test_preset_picker_dpad_and_selection(assert_fn)
	_test_tv_perf_scaler(assert_fn)


func _test_qr_matrix(assert_fn: Callable) -> void:
	var url := "https://jokjabre.github.io/Playhouse/?remote=K7M9P2"
	var matrix: Array = QrMatrix.encode(url)
	var size: int = matrix.size()
	assert_fn.call(size >= 25 and (size - 21) % 4 == 0, "QR matrix size must be a valid QR version dimension (got %d)" % size)
	assert_fn.call(size == 33, "47-byte URL should encode as QR Version 4 (33x33), got %d" % size)

	var all_rows_square: bool = true
	for row in matrix:
		if not (row is Array) or (row as Array).size() != size:
			all_rows_square = false
			break
	assert_fn.call(all_rows_square, "QR matrix must be square")

	assert_fn.call(_has_finder_at(matrix, 0, 0), "Top-left finder pattern must be valid 7x7 ring/core")
	assert_fn.call(_has_finder_at(matrix, 0, size - 7), "Top-right finder pattern must be valid 7x7 ring/core")
	assert_fn.call(_has_finder_at(matrix, size - 7, 0), "Bottom-left finder pattern must be valid 7x7 ring/core")
	assert_fn.call(bool((matrix[size - 8] as Array)[8]), "QR dark module at (size-8, 8) must be true")

	var timing_ok: bool = true
	for i in range(8, size - 8):
		var expected: bool = (i % 2) == 0
		if bool((matrix[6] as Array)[i]) != expected or bool((matrix[i] as Array)[6]) != expected:
			timing_ok = false
			break
	assert_fn.call(timing_ok, "QR horizontal and vertical timing patterns must alternate")

	var img := QrMatrix.create_image(url, 3, 4)
	assert_fn.call(img.get_width() == (size + 6) * 4 and img.get_height() == (size + 6) * 4, "QrMatrix.create_image dimensions must include quiet zone")


func _has_finder_at(matrix: Array, r0: int, c0: int) -> bool:
	for dr in range(7):
		for dc in range(7):
			var dist: int = maxi(absi(dr - 3), absi(dc - 3))
			var expected: bool = dist != 2
			if bool((matrix[r0 + dr] as Array)[c0 + dc]) != expected:
				return false
	return true


func _test_qr_overlay(assert_fn: Callable) -> void:
	assert_fn.call(QrOverlay.format_room_code("k7m9p2") == "K7M-9P2", "Room code should format as K7M-9P2")
	assert_fn.call(QrOverlay.format_version_label("1.0.3") == "v1.0.3", "Semver version formats with leading v")
	assert_fn.call(QrOverlay.format_version_label("v1.0.3") == "v1.0.3", "v-prefixed version stays normalized")
	assert_fn.call(QrOverlay.format_version_label("tv-v2.1.4") == "v2.1.4", "tv-v tag prefix normalizes to v2.1.4")
	assert_fn.call(QrOverlay.format_version_label("") == "", "Empty version stays empty")

	var qr := QrOverlay.new()
	assert_fn.call(not qr.is_open(), "QrOverlay starts closed")
	assert_fn.call(not qr.get_version_text().is_empty(), "QrOverlay resolves non-empty default app version")

	qr.set_app_version("1.0.3")
	assert_fn.call(qr.get_version_text() == "v1.0.3", "QrOverlay updates version label cleanly")

	qr.open("K7M9P2", "https://jokjabre.github.io/Playhouse/?remote=K7M9P2", RemoteReceiver.STATUS_CONNECTED, true)
	assert_fn.call(qr.is_open(), "QrOverlay opens cleanly")
	assert_fn.call(qr.get_formatted_room_code() == "K7M-9P2", "QrOverlay displays formatted room code")
	assert_fn.call(qr.get_status_text() == "Phone Connected", "QrOverlay displays Phone Connected indicator when phone active")
	assert_fn.call(not qr.is_update_available(), "QrOverlay starts with no update banner")

	var upd := UpdateChecker.UpdateInfo.new()
	upd.available = true
	upd.current_version = "v1.0.3"
	upd.latest_version = "v1.0.4"
	upd.download_url = "https://github.com/JokJaBre/Playhouse/releases/download/tv-v1.0.4/playhouse-tv.apk"
	qr.set_update_info(upd)
	assert_fn.call(qr.is_update_available(), "QrOverlay exposes update available state")
	assert_fn.call(qr.get_version_text() == "v1.0.3 → v1.0.4", "QrOverlay version footer shows current -> latest")

	var requested_urls: Array[String] = []
	qr.update_download_requested.connect(func(url: String) -> void:
		requested_urls.append(url)
	)
	assert_fn.call(qr.handle_navigation_input("ui_right"), "ui_right moves focus to Download button")
	assert_fn.call(qr.get_focused_action() == QrOverlay.FOCUS_UPDATE, "Focused action switches to FOCUS_UPDATE")
	assert_fn.call(qr.handle_navigation_input("ui_accept"), "ui_accept triggers update download when Download is focused")
	assert_fn.call(requested_urls.size() == 1 and requested_urls[0] == upd.download_url, "update_download_requested emits APK download URL")

	var handled := qr.handle_navigation_input("ui_cancel")
	assert_fn.call(handled and not qr.is_open(), "ui_cancel closes QrOverlay")
	qr.free()


func _test_presentation_hud_and_director(assert_fn: Callable) -> void:
	var director := ShowDirector.new(42)
	director.initialize()

	var hud := PresentationHud.new()
	hud.pause_play_requested.connect(func() -> void:
		director.toggle_play()
		hud.set_paused(director.is_paused)
	)
	hud.next_requested.connect(func() -> void:
		director.next_show()
		hud.set_show_info(director.active_preset, director.is_paused)
	)

	hud.set_show_info(director.active_preset, director.is_paused)
	assert_fn.call(not hud.is_controls_visible(), "HUD control bar starts hidden for unobstructed 3D show")

	assert_fn.call(hud.handle_navigation_input("ui_down"), "ui_down should be handled by HUD")
	assert_fn.call(hud.is_controls_visible(), "ui_down reveals bottom control bar")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_PAUSE_PLAY, "Pause/Play button gets initial focus")

	hud.handle_navigation_input("ui_right")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_NEXT, "ui_right moves focus to Next Show")
	hud.handle_navigation_input("ui_right")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_PRESETS, "ui_right moves focus to Presets")
	hud.handle_navigation_input("ui_right")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_QR, "ui_right moves focus to QR Pair")
	hud.handle_navigation_input("ui_right")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_SOUND, "ui_right moves focus to Sound Pack")
	hud.set_sound_pack("real-cars")
	assert_fn.call(hud._buttons[PresentationHud.BTN_SOUND].text == "Sound: Real", "set_sound_pack updates Sound button text")
	hud.set_sound_pack("plastic-toy")
	hud.handle_navigation_input("ui_left")
	hud.handle_navigation_input("ui_left")
	hud.handle_navigation_input("ui_left")
	assert_fn.call(hud.get_focused_button_index() == PresentationHud.BTN_NEXT, "ui_left moves focus back to Next Show")

	var initial_id: String = director.active_preset.id
	assert_fn.call(not director.is_paused, "Director starts unpaused")
	hud.handle_navigation_input("tv_pause")
	assert_fn.call(director.is_paused, "tv_pause pauses ShowDirector")

	hud.handle_navigation_input("ui_accept")
	assert_fn.call(not director.is_paused, "ui_accept on focused Pause/Play resumes ShowDirector")

	hud.handle_navigation_input("tv_next")
	assert_fn.call(director.active_preset.id != initial_id, "tv_next advances ShowDirector to next show")

	hud.step_timers(PresentationHud.BAR_AUTO_HIDE_SEC + 0.1)
	assert_fn.call(not hud.is_controls_visible(), "Bottom control bar auto-hides after 5s of idle")
	hud.free()


func _test_touch_and_pointer_controls(assert_fn: Callable) -> void:
	# 1. PresentationHud QR pill tap & update badge visibility
	var hud := PresentationHud.new()
	var qr_taps: Array[int] = [0]
	hud.qr_requested.connect(func() -> void:
		qr_taps[0] += 1
	)
	var pill := hud.get_qr_pill()
	assert_fn.call(pill != null and pill.mouse_filter == Control.MOUSE_FILTER_STOP, "Top-right QR pill accepts pointer input")

	var tap := InputEventMouseButton.new()
	tap.button_index = MOUSE_BUTTON_LEFT
	tap.pressed = true
	pill.gui_input.emit(tap)
	assert_fn.call(qr_taps[0] == 1, "Tapping top-right QR pill emits qr_requested")

	hud.set_update_available("v2.0.0")
	assert_fn.call(hud._qr_update_tag != null and hud._qr_update_tag.visible, "QR pill shows UPDATE tag when update is available")
	hud.free()

	# 2. QrOverlay backdrop tap dismisses overlay
	var qr := QrOverlay.new()
	qr.open("K7M9P2", "https://jokjabre.github.io/Playhouse/?remote=K7M9P2")
	assert_fn.call(qr.is_open(), "QrOverlay opens before backdrop tap test")
	qr._on_backdrop_gui_input(tap)
	assert_fn.call(not qr.is_open(), "Tapping outside QrOverlay card closes overlay")
	qr.free()

	# 3. Main scene screen-tap toggles bottom HUD controls
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var main_scene := load("res://src/main.tscn") as PackedScene
	assert_fn.call(main_scene != null, "res://src/main.tscn loads for touch test")
	if main_scene == null:
		return
	var main := main_scene.instantiate()
	tree.root.add_child(main)
	if not main.is_node_ready():
		main._ready()

	var main_hud := main.call(&"get_presentation_hud") as PresentationHud
	assert_fn.call(main_hud != null and not main_hud.is_controls_visible(), "Main HUD controls start hidden")

	main._unhandled_input(tap)
	assert_fn.call(main_hud.is_controls_visible(), "First screen tap reveals bottom control bar")

	main._unhandled_input(tap)
	assert_fn.call(not main_hud.is_controls_visible(), "Second screen tap hides bottom control bar")

	main.call(&"set_embedded_mode", true)
	main._unhandled_input(tap)
	assert_fn.call(not main_hud.is_controls_visible(), "Screen tap ignored when embedded")

	tree.root.remove_child(main)
	main.free()


func _test_preset_picker_dpad_and_selection(assert_fn: Callable) -> void:
	var director := ShowDirector.new(99)
	director.initialize()
	var presets: Array[PresetTypes.ShowPresetData] = director.builtin_catalog.builtin_presets

	var picker := PresetPickerOverlay.new()
	picker.preset_chosen.connect(func(chosen: PresetTypes.ShowPresetData) -> void:
		director.load_preset(chosen)
	)

	picker.open(presets, director.active_preset.id)
	assert_fn.call(picker.is_open(), "PresetPickerOverlay opens")
	assert_fn.call(picker.get_card_count() == presets.size(), "PresetPickerOverlay builds a card for each built-in preset")
	assert_fn.call(picker.get_focused_index() == 0, "Active first preset card is initially focused")

	if presets.size() >= 4:
		picker.handle_navigation_input("ui_right")
		assert_fn.call(picker.get_focused_index() == 1, "ui_right moves focus to card 1")
		picker.handle_navigation_input("ui_down")
		assert_fn.call(picker.get_focused_index() == mini(4, presets.size() - 1), "ui_down moves focus down 1 row (3 columns)")
		picker.handle_navigation_input("ui_left")
		assert_fn.call(picker.get_focused_index() == mini(3, presets.size() - 1), "ui_left moves focus left 1 column")

		var expected_id: String = presets[picker.get_focused_index()].id
		picker.handle_navigation_input("ui_accept")
		assert_fn.call(not picker.is_open(), "Selecting a preset card closes PresetPickerOverlay")
		assert_fn.call(director.active_preset.id == expected_id, "Selecting a preset card loads that ShowPresetData into ShowDirector")

	picker.open(presets, director.active_preset.id)
	var before_cancel_id: String = director.active_preset.id
	picker.handle_navigation_input("ui_cancel")
	assert_fn.call(not picker.is_open(), "ui_cancel closes PresetPickerOverlay")
	assert_fn.call(director.active_preset.id == before_cancel_id, "ui_cancel does not change active preset")
	picker.free()


func _test_tv_perf_scaler(assert_fn: Callable) -> void:
	var scaler := TvPerfScaler.new()
	assert_fn.call(is_equal_approx(scaler.get_current_scale(), 1.0), "TvPerfScaler starts at 1.0 3D scale")

	# Warmup period (2.0s) should keep scale at 1.0 even on low FPS.
	for _i in range(4):
		scaler.step_fps_sample(40.0, 0.5)
	assert_fn.call(is_equal_approx(scaler.get_current_scale(), 1.0), "TvPerfScaler ignores low FPS during warmup")

	# Sustained <52 FPS should step down 1.0 -> 0.85 -> 0.75.
	for _i in range(12):
		scaler.step_fps_sample(42.0, 0.3)
	assert_fn.call(is_equal_approx(scaler.get_current_scale(), 0.85), "TvPerfScaler steps down to 0.85 after sustained <52 FPS")

	for _i in range(12):
		scaler.step_fps_sample(40.0, 0.3)
	assert_fn.call(is_equal_approx(scaler.get_current_scale(), 0.75), "TvPerfScaler steps down to 0.75 after continued <52 FPS")

	# Sustained >58 FPS should recover 0.75 -> 0.85 -> 1.0.
	for _i in range(20):
		scaler.step_fps_sample(60.0, 0.3)
	assert_fn.call(is_equal_approx(scaler.get_current_scale(), 0.85), "TvPerfScaler recovers to 0.85 after sustained >58 FPS")

	for _i in range(20):
		scaler.step_fps_sample(60.0, 0.3)
	assert_fn.call(is_equal_approx(scaler.get_current_scale(), 1.0), "TvPerfScaler recovers back to 1.0 after sustained >58 FPS")
	scaler.free()
