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
	# 1. Actual untouched default boot experience with Play HUD visible
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_step_frames(WARMUP_FRAMES)
	_set_hud_visible(shell, true)
	await _save_viewport("01_play_hud_day.png", shell)

	if shell == null:
		return

	# 2-4. Toybox Deck key tabs (Scenes, Tracks, Car Packs)
	shell.open_surface(HostUiShell.SURFACE_TOYBOX_DECK)
	var deck := shell.get_mounted_panel(HostUiShell.SURFACE_TOYBOX_DECK) as ToyboxDeck
	if deck != null:
		deck.open_tab("scenes")
	await _save_viewport("02_deck_scenes.png", shell)

	if deck != null:
		deck.open_tab("tracks")
	await _save_viewport("03_deck_tracks.png", shell)

	if deck != null:
		deck.open_tab("packs")
	await _save_viewport("04_deck_packs.png", shell)

	# 5. Design Studio drawer (temporarily enabled for snapshot inspection)
	shell.open_surface(HostUiShell.SURFACE_PLAY)
	shell.notify_design_studio_enabled_changed(true)
	shell.open_surface(HostUiShell.SURFACE_DESIGN_STUDIO)
	await _save_viewport("05_design_studio.png", shell)
	shell.open_surface(HostUiShell.SURFACE_PLAY)
	shell.notify_design_studio_enabled_changed(false)

	# 6. Settings / Streaming & Remote Pairing modal
	shell.open_surface(HostUiShell.SURFACE_SETTINGS, {"tab": "streaming"})
	await _save_viewport("06_settings_pairing.png", shell)
	shell.open_surface(HostUiShell.SURFACE_PLAY)


func _capture_world_scenes(shell: HostUiShell) -> void:
	# 7. Over Sea — Sunset Stunts (loaded explicitly so it works even with 0 built-in presets)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_set_hud_visible(shell, false)
	_load_explicit_scene(shell, {
		"schemaVersion": 6,
		"id": "snapshot-over-sea-sunset",
		"name": "Over Sea Sunset Stunts",
		"stage": {"id": "over-sea", "lighting": "sunset"},
		"track": {"id": "toy-plastic", "style": "stunts", "length": "medium", "width": "wide", "elevation": "downhill", "trackConfig": {}},
		"event": {"id": "race", "ruleConfig": {}},
		"finale": {"id": "water-splash", "finaleConfig": {}},
		"toyBox": "police-stunt-squad",
	})
	_step_frames(WARMUP_FRAMES + SETTLE_FRAMES)
	await _save_viewport("07_scene_sunset_stunts.png", shell)

	# 8. Kid's Bedroom — Day Shelf Dash (loaded explicitly)
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
	_set_hud_visible(shell, false)
	_load_explicit_scene(shell, {
		"schemaVersion": 6,
		"id": "snapshot-bedroom-day",
		"name": "Kid's Bedroom Shelf",
		"stage": {"id": "kids-bedroom", "lighting": "day"},
		"track": {"id": "toy-plastic", "style": "mixed", "length": "medium", "width": "wide", "elevation": "downhill", "trackConfig": {}},
		"event": {"id": "race", "ruleConfig": {}},
		"finale": {"id": "shelf-slot", "finaleConfig": {}},
		"toyBox": "rainbow-classic",
	})
	_step_frames(WARMUP_FRAMES + SETTLE_FRAMES)
	await _save_viewport("08_scene_bedroom_shelf.png", shell)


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
	_load_explicit_scene(shell, {
		"schemaVersion": 6,
		"id": "snapshot-over-sea-day-race",
		"name": "Over Sea Day Race",
		"stage": {"id": "over-sea", "lighting": "day"},
		"track": {"id": "toy-plastic", "style": "mixed", "length": "medium", "width": "wide", "elevation": "downhill", "trackConfig": {}},
		"event": {"id": "race", "ruleConfig": {}},
		"finale": {"id": "water-splash", "finaleConfig": {}},
		"toyBox": "rainbow-classic",
	})
	_step_frames(30)

	for i in range(frame_count):
		_step_frames(step_ticks)
		var name_str := "frame_%03d.png" % i
		await _save_viewport_to(frames_dir.path_join(name_str), false, shell)

	print("[SNAPSHOT] Captured %d race frames (%d sim ticks/frame) in %s" % [
		frame_count,
		step_ticks,
		frames_dir,
	])


func _load_explicit_scene(shell: HostUiShell, scene_dict: Dictionary) -> void:
	var director := _get_director(shell)
	if director != null:
		director.load_scene(scene_dict)
		return
	var scene_id: String = str(scene_dict.get("id", ""))
	if not scene_id.is_empty():
		_main.call(&"load_scene_by_id", scene_id)


func _get_director(shell: HostUiShell) -> ShowDirector:
	if shell == null:
		return null
	var ctx: Dictionary = shell.get_runtime_context()
	return ctx.get("director", null) as ShowDirector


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


func _save_viewport(file_name: String, shell: HostUiShell = null) -> void:
	await _save_viewport_to(_out_dir.path_join(file_name), true, shell)


func _save_viewport_to(out_path: String, verbose: bool, shell: HostUiShell = null) -> void:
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
		var tag := ""
		var director := _get_director(shell)
		if director != null and director.active_scene != null:
			tag = " | stage=%s lighting=%s" % [
				director.active_scene.stage_id,
				director.active_scene.lighting_mode,
			]
		print("[SNAPSHOT] %s (%dx%d)%s" % [out_path.get_file(), img.get_width(), img.get_height(), tag])
