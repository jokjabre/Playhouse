extends SceneTree
## Automated headless/Xvfb snapshot capture for `.personas/` panel runs.
## Works identically inside Docker (`docker/godot-android/render-preview.sh`)
## and cloud sandboxes (`/tmp/localroot/xvfb-godot.sh` from `scripts/setup-cloud-env.sh`).
##
## Saves menu/UI + world screenshots and sampled race keyframes for MP4 assembly.

const STEP_DT: float = 1.0 / 60.0
const WARMUP_FRAMES: int = 90
const SETTLE_FRAMES: int = 45
const DEFAULT_RACE_FRAMES: int = 36
const DEFAULT_RACE_STEP_TICKS: int = 15

var _main: Node = null
var _out_dir: String = ""


func _initialize() -> void:
	call_deferred(&"_run_snapshot")


func _resolve_output_dir() -> String:
	var explicit_dir: String = OS.get_environment("PLAYHOUSE_SNAPSHOT_DIR").strip_edges()
	if not explicit_dir.is_empty():
		return explicit_dir
	var preview_dir: String = OS.get_environment("PLAYHOUSE_PREVIEW_DIR").strip_edges()
	if not preview_dir.is_empty():
		return preview_dir.path_join("persona-snapshot")
	return ProjectSettings.globalize_path("res://").trim_suffix("/").get_base_dir().path_join(".temp/previews/persona-snapshot")


func _env_int(name_key: String, fallback: int) -> int:
	var raw: String = OS.get_environment(name_key).strip_edges()
	if raw.is_valid_int():
		return maxi(0, raw.to_int())
	return fallback


func _run_snapshot() -> void:
	_out_dir = _resolve_output_dir()
	DirAccess.make_dir_recursive_absolute(_out_dir)

	var main_scene := load("res://src/main.tscn") as PackedScene
	if main_scene == null:
		printerr("ERROR: Failed to load res://src/main.tscn")
		quit(1)
		return

	_main = main_scene.instantiate()
	root.add_child(_main)
	_main.set_process(false)

	var scaler: Variant = _main.call(&"get_perf_scaler")
	if scaler != null and scaler.has_method(&"set_enabled"):
		scaler.call(&"set_enabled", false)
	root.scaling_3d_scale = 1.0

	await _settle_render()
	var shell := _main.call(&"get_host_ui_shell") as HostUiShell

	await _capture_ui_surfaces(shell)
	await _capture_world_scenes(shell)
	await _capture_race_frames(shell)

	print("==> Persona snapshot capture completed in %s" % _out_dir)
	quit(0)


func _capture_ui_surfaces(shell: HostUiShell) -> void:
	# 1. Default landing experience with Play HUD visible
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_main.call(&"load_scene_by_id", "builtin-tv-rainbow")
	_step_frames(WARMUP_FRAMES)
	_set_hud_visible(shell, true)
	await _save_viewport("01_play_hud_day.png")

	if shell == null:
		return

	# 2-4. Toybox Deck key tabs (Scenes, Tracks, Car Packs)
	shell.open_surface(HostUiShell.SURFACE_TOYBOX_DECK)
	var deck := shell.get_mounted_panel(HostUiShell.SURFACE_TOYBOX_DECK) as ToyboxDeck
	if deck != null:
		deck.open_tab("scenes")
	await _save_viewport("02_deck_scenes.png")

	if deck != null:
		deck.open_tab("tracks")
	await _save_viewport("03_deck_tracks.png")

	if deck != null:
		deck.open_tab("packs")
	await _save_viewport("04_deck_packs.png")

	# 5. Design Studio drawer (temporarily enabled for snapshot inspection)
	shell.open_surface(HostUiShell.SURFACE_PLAY)
	shell.notify_design_studio_enabled_changed(true)
	shell.open_surface(HostUiShell.SURFACE_DESIGN_STUDIO)
	await _save_viewport("05_design_studio.png")
	shell.open_surface(HostUiShell.SURFACE_PLAY)
	shell.notify_design_studio_enabled_changed(false)

	# 6. Settings / Streaming & Remote Pairing modal
	shell.open_surface(HostUiShell.SURFACE_SETTINGS, {"tab": "streaming"})
	await _save_viewport("06_settings_pairing.png")
	shell.open_surface(HostUiShell.SURFACE_PLAY)


func _capture_world_scenes(shell: HostUiShell) -> void:
	# 7. Sunset Stunts
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_set_hud_visible(shell, false)
	_main.call(&"load_scene_by_id", "builtin-police-sunset")
	_step_frames(WARMUP_FRAMES + SETTLE_FRAMES)
	await _save_viewport("07_scene_sunset_stunts.png")

	# 8. Kid's Bedroom (indoor enclosed stage)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_set_hud_visible(shell, false)
	_main.call(&"load_scene_by_id", "builtin-bedroom-shelf")
	_step_frames(WARMUP_FRAMES + SETTLE_FRAMES)
	await _save_viewport("08_scene_bedroom_shelf.png")


func _capture_race_frames(shell: HostUiShell) -> void:
	var frame_count: int = _env_int("PLAYHOUSE_RACE_FRAMES", DEFAULT_RACE_FRAMES)
	if frame_count <= 0:
		return
	var step_ticks: int = maxi(1, _env_int("PLAYHOUSE_RACE_STEP_TICKS", DEFAULT_RACE_STEP_TICKS))
	var frames_dir: String = _out_dir.path_join("race_frames")
	DirAccess.make_dir_recursive_absolute(frames_dir)

	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_set_hud_visible(shell, false)
	_main.call(&"load_scene_by_id", "builtin-tv-rainbow")
	_step_frames(30)

	for i in range(frame_count):
		_step_frames(step_ticks)
		var name_str := "frame_%03d.png" % i
		await _save_viewport_to(frames_dir.path_join(name_str), false)

	print("[SNAPSHOT] Captured %d race frames (%d sim ticks/frame) in %s" % [
		frame_count,
		step_ticks,
		frames_dir,
	])


func _set_hud_visible(shell: HostUiShell, visible_state: bool) -> void:
	if shell == null:
		return
	var play_hud := shell.get_play_hud()
	if play_hud != null:
		play_hud.set_controls_visible(visible_state)


func _step_frames(frame_count: int) -> void:
	for _i in range(frame_count):
		_main.call(&"step_simulation_for_preview", STEP_DT)


func _settle_render() -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw


func _save_viewport(file_name: String) -> void:
	await _save_viewport_to(_out_dir.path_join(file_name), true)


func _save_viewport_to(out_path: String, verbose: bool) -> void:
	await _settle_render()
	var vp_tex := root.get_texture()
	if vp_tex == null:
		printerr("ERROR: Root viewport texture is null for %s" % out_path)
		quit(1)
		return
	var img := vp_tex.get_image()
	if img == null or img.is_empty():
		printerr("ERROR: Captured image is empty for %s" % out_path)
		quit(1)
		return
	var err := img.save_png(out_path)
	if err != OK:
		printerr("ERROR: Failed to save PNG %s (err=%d)" % [out_path, err])
		quit(1)
		return
	if verbose:
		print("[SNAPSHOT] %s (%dx%d)" % [out_path.get_file(), img.get_width(), img.get_height()])
