extends SceneTree
## Generates canonical 480x270 Fusion Horizon (27° elevated diorama + tight track
## auto-fit) JPEG thumbnails for every built-in scene in builtin-scenes.json into
## tv-godot/assets/thumbnails/<scene-id>.jpg.
##
## Run via:
##   /tmp/localroot/xvfb-godot.sh --path tv-godot -s res://tests/capture_scene_thumbnails.gd
##   or inside Docker: ./docker/godot-android/render-preview.sh

const STEP_DT: float = 1.0 / 60.0
const SETTLE_FRAMES: int = 36
const THUMB_WIDTH: int = 480
const THUMB_HEIGHT: int = 270
const JPEG_QUALITY: float = 0.82

var _main: Node = null


func _initialize() -> void:
	call_deferred(&"_run_capture")


func _run_capture() -> void:
	var out_dir: String = ProjectSettings.globalize_path("res://assets/thumbnails")
	DirAccess.make_dir_recursive_absolute(out_dir)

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

	await process_frame
	await RenderingServer.frame_post_draw

	var shell: HostUiShell = _main.call(&"get_host_ui_shell") as HostUiShell
	if shell != null:
		shell.open_surface(HostUiShell.SURFACE_PLAY)
		shell.visible = false

	var director: ShowDirector = _main.call(&"get_show_director") as ShowDirector
	var cam: Camera3D = _main.get_node("WorldRoot/ShowCamera") as Camera3D
	var catalog: SceneLoader.BuiltinCatalog = director.builtin_catalog if director != null else SceneLoader.load_catalog()

	var scenes_to_capture: Array[SceneTypes.SceneData] = []
	if catalog != null:
		for sc in catalog.builtin_scenes:
			if sc != null and not sc.id.is_empty():
				scenes_to_capture.append(sc)

	for sc in scenes_to_capture:
		var ok := await _capture_one_scene(sc, director, cam, out_dir)
		if not ok:
			printerr("ERROR: Failed to capture thumbnail for %s" % sc.id)
			quit(1)
			return

	print("==> Captured %d built-in scene thumbnails into %s" % [scenes_to_capture.size(), out_dir])
	quit(0)


func _capture_one_scene(
	sc: SceneTypes.SceneData,
	director: ShowDirector,
	cam: Camera3D,
	out_dir: String
) -> bool:
	var t0 := Time.get_ticks_usec()
	_main.call(&"load_scene_by_id", sc.id)
	if director == null or director.course == null:
		return false

	var is_bedroom: bool = director.active_scene != null and director.active_scene.stage_id == "kids-bedroom"
	var hero := ThumbnailFraming.find_best_feature_window(director.course, is_bedroom)
	var s_start: float = float(hero["s_start"])
	var s_end: float = float(hero["s_end"])

	# Stage live racers into the hero cluster and run a short 0.6s settle for smoke/drift/lights
	var staged := ThumbnailFraming.build_staged_racers_for_window(director.course, director.racers, s_start, s_end)
	director.race_time = 6.0
	for i in range(mini(director.racers.size(), staged.size())):
		var dst := director.racers[i] as StartingGrid.GridRacerState
		var src := staged[i] as StartingGrid.GridRacerState
		if dst == null or src == null:
			continue
		dst.s = src.s
		dst.total_s = src.total_s
		dst.lateral = src.lateral
		dst.speed = src.speed
		dst.pos = src.pos
		dst.vel = src.vel
		dst.forward = src.forward
		dst.up = src.up
		dst.right = src.right
		dst.airborne = false
		dst.finished = false
		if "waiting_to_start" in dst:
			dst.set("waiting_to_start", false)
	FixedStep.capture_racer_poses_into(director.racers, director.fixed_step.prev_poses_buf)

	for _f in range(SETTLE_FRAMES):
		_main.call(&"step_simulation_for_preview", STEP_DT)

	var pts := ThumbnailFraming.collect_hero_points(director.course, director.racers, s_start, s_end)
	var pose := ThumbnailFraming.solve_fusion_horizon_camera(pts, is_bedroom)

	cam.look_at_from_position(pose.position, pose.look_at, Vector3.UP)
	cam.fov = clampf(pose.fov, 24.0, 78.0)
	var env: EnvironmentProvider = _main.call(&"get_environment_provider") as EnvironmentProvider
	if env != null:
		env.update_sun_target(pose.look_at)
		env.update_environment(0.0, pose.position)
		env.update_camera_occlusion(1.0, pose.position, pose.look_at)

	await process_frame
	await RenderingServer.frame_post_draw

	var vp_tex := root.get_texture()
	if vp_tex == null:
		return false
	var img := vp_tex.get_image()
	if img == null or img.is_empty():
		return false

	img.resize(THUMB_WIDTH, THUMB_HEIGHT, Image.INTERPOLATE_LANCZOS)
	var out_path := out_dir.path_join("%s.jpg" % sc.id)
	var err := img.save_jpg(out_path, JPEG_QUALITY)
	if err != OK:
		return false

	var file_kb: float = float(FileAccess.get_file_as_bytes(out_path).size()) / 1024.0
	var total_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("[THUMB] %-28s | %.1f KB | %.0f ms | window=[%.0f..%.0fm loops=%d jumps=%d haz=%d]" % [
		sc.id,
		file_kb,
		total_ms,
		s_start,
		s_end,
		int(hero["loops"]),
		int(hero["jumps"]),
		int(hero["hazards"]),
	])
	return true
