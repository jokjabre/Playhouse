extends SceneTree
## Headless/Xvfb preview capture & performance audit script for Playhouse TV.
## Boots res://src/main.tscn, steps 60 frames per shot, logs draw calls and
## average simulation tick ms, and saves 5 PNGs under .temp/previews/.

const STEP_DT: float = 1.0 / 60.0
const WARMUP_FRAMES: int = 120
const FRAMES_PER_SHOT: int = 60

var _main: Node = null
var _audit_failed: bool = false
var _preview_dir: String = ""


func _initialize() -> void:
	call_deferred(&"_run_capture_sequence")


func _resolve_preview_dir() -> String:
	var env_dir: String = OS.get_environment("PLAYHOUSE_PREVIEW_DIR").strip_edges()
	if not env_dir.is_empty():
		return env_dir
	return ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join(".temp/previews")


func _run_capture_sequence() -> void:
	_preview_dir = _resolve_preview_dir()
	DirAccess.make_dir_recursive_absolute(_preview_dir)

	var main_scene := load("res://src/main.tscn") as PackedScene
	if main_scene == null:
		printerr("ERROR: Failed to load res://src/main.tscn")
		quit(1)
		return

	_main = main_scene.instantiate()
	root.add_child(_main)

	# Step simulation deterministically from this script instead of real-time _process delta.
	_main.set_process(false)
	var scaler: Variant = _main.call(&"get_perf_scaler")
	if scaler != null and scaler.has_method(&"set_enabled"):
		scaler.call(&"set_enabled", false)
	root.scaling_3d_scale = 1.0

	await process_frame
	await RenderingServer.frame_post_draw

	var shell: HostUiShell = _main.call(&"get_host_ui_shell") as HostUiShell

	# 1. Day Race (Rainbow Ocean Splash)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_main.call(&"load_scene_by_id", "builtin-tv-rainbow")
	await _step_and_capture("01_day_race.png", FRAMES_PER_SHOT, true)

	# 2. Sunset Emergency (Police Sunset Chase)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_main.call(&"load_scene_by_id", "builtin-police-sunset")
	await _step_and_capture("02_sunset_emergency.png", FRAMES_PER_SHOT, true)

	# 3. Night Lightbars (Night Patrol Lights)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_main.call(&"load_scene_by_id", "builtin-night-patrol")
	await _step_and_capture("03_night_lightbars.png", FRAMES_PER_SHOT, true)

	# 4. Toybox Deck UI over Day scene
	_main.call(&"load_scene_by_id", "builtin-tv-rainbow")
	_step_frames(90)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_TOYBOX_DECK)
	await _capture_current_view("04_preset_picker_ui.png", false)

	# 5. Settings Streaming & Pairing UI
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
		shell.open_surface(HostUiShell.SURFACE_SETTINGS, {"tab": "streaming"})
	await _capture_current_view("05_qr_pairing_ui.png", false)

	# 6. Kid's Bedroom Collector Shelf (Slice 4 world identity audit)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_main.call(&"load_scene_by_id", "builtin-bedroom-shelf")
	await _step_and_capture("06_bedroom_shelf.png", FRAMES_PER_SHOT, true)

	if _audit_failed:
		printerr("ERROR: Draw call audit failed (>= 120 draw calls on a 3D scene).")
		quit(1)
		return

	print("==> Preview capture completed successfully.")
	quit(0)


func _step_frames(frame_count: int) -> float:
	var t_start_usec: int = Time.get_ticks_usec()
	for _i in range(frame_count):
		_main.call(&"step_simulation_for_preview", STEP_DT)
	var elapsed_usec: int = Time.get_ticks_usec() - t_start_usec
	return (float(elapsed_usec) / 1000.0) / float(maxi(1, frame_count))


func _step_and_capture(file_name: String, frame_count: int, hide_hud_bar: bool) -> void:
	if hide_hud_bar:
		var shell: HostUiShell = _main.call(&"get_host_ui_shell") as HostUiShell
		var play_hud := shell.get_play_hud() if shell != null else null
		if play_hud != null:
			play_hud.set_controls_visible(false)

	_step_frames(WARMUP_FRAMES)
	var avg_step_ms: float = _step_frames(frame_count)
	await _capture_current_view(file_name, true, avg_step_ms)


func _capture_current_view(file_name: String, is_3d_audit: bool, avg_step_ms: float = -1.0) -> void:
	# Allow 2 render cycles so newly loaded MultiMeshes/UI controls settle cleanly.
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw

	var draw_calls: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
	)
	var primitives: int = RenderingServer.get_rendering_info(
		RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
	)

	var vp_tex := root.get_texture()
	if vp_tex == null:
		printerr("ERROR: Root viewport texture is null for %s" % file_name)
		quit(1)
		return

	var img := vp_tex.get_image()
	if img == null or img.is_empty():
		printerr("ERROR: Captured image is empty for %s" % file_name)
		quit(1)
		return

	var out_path: String = _preview_dir.path_join(file_name)
	var err := img.save_png(out_path)
	if err != OK:
		printerr("ERROR: Failed to save PNG %s (err=%d)" % [out_path, err])
		quit(1)
		return

	if avg_step_ms >= 0.0:
		print("[PREVIEW] %s | %dx%d | draw_calls=%d | primitives=%d | avg_step_ms=%.3f" % [
			file_name,
			img.get_width(),
			img.get_height(),
			draw_calls,
			primitives,
			avg_step_ms,
		])
	else:
		print("[PREVIEW] %s | %dx%d | draw_calls=%d | primitives=%d" % [
			file_name,
			img.get_width(),
			img.get_height(),
			draw_calls,
			primitives,
		])

	if is_3d_audit and draw_calls >= 120:
		_audit_failed = true
		printerr("WARNING: Draw calls (%d) >= 120 budget for %s!" % [draw_calls, file_name])
