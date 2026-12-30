class_name SceneThumbnailCapturer extends Node
## One-frame non-destructive Fusion Horizon thumbnail capturer for user-created
## and published scenes. Temporarily stages cloned cars into the densest track
## feature cluster, moves ShowCamera for 1 frame with HostUiShell hidden,
## encodes a 480x270 JPEG data URI, and restores live gameplay cleanly.

const THUMB_WIDTH: int = 480
const THUMB_HEIGHT: int = 270
const JPEG_QUALITY_PRIMARY: float = 0.82
const JPEG_QUALITY_FALLBACK: float = 0.68

var _main_node: Node = null
var _director: ShowDirector = null
var _camera: Camera3D = null
var _environment: EnvironmentProvider = null
var _car_renderer: CarMeshBuilder = null
var _host_shell: HostUiShell = null
var _capturing: bool = false


func bind_scene_runtime(
	main_node: Node,
	director: ShowDirector,
	camera: Camera3D,
	environment: EnvironmentProvider,
	car_renderer: CarMeshBuilder,
	host_shell: HostUiShell
) -> void:
	_main_node = main_node
	_director = director
	_camera = camera
	_environment = environment
	_car_renderer = car_renderer
	_host_shell = host_shell


func is_capturing() -> bool:
	return _capturing


func can_capture() -> bool:
	if _capturing or not is_inside_tree():
		return false
	if DisplayServer.get_name() == "headless":
		return false
	if _director == null or _director.course == null or _director.in_garage:
		return false
	if _camera == null:
		return false
	return true


## Captures a Fusion Horizon 480x270 JPEG data-URI from the active scene without
## mutating the running race simulation. Invokes on_done.call(image_data_uri: String).
func capture_current_scene_thumbnail(on_done: Callable) -> void:
	if not can_capture():
		_invoke_done(on_done, "")
		return

	_capturing = true
	call_deferred(&"_run_capture_async", on_done)


func _run_capture_async(on_done: Callable) -> void:
	var data_uri: String = ""
	var vp := get_viewport()
	if vp == null or _director == null or _director.course == null or _camera == null:
		_capturing = false
		_invoke_done(on_done, "")
		return

	# Snapshot live state so we restore without interrupting the race
	var was_main_processing: bool = _main_node != null and _main_node.is_processing()
	var prev_cam_transform: Transform3D = _camera.global_transform
	var prev_cam_fov: float = _camera.fov
	var prev_shell_visible: bool = _host_shell != null and _host_shell.visible

	if _main_node != null:
		_main_node.set_process(false)
	if _host_shell != null:
		_host_shell.visible = false

	var scene := _director.active_scene
	var is_bedroom: bool = scene != null and scene.stage_id == "kids-bedroom"
	var lighting_mode: String = scene.lighting_mode if scene != null else "day"
	var emergency_lights: bool = scene.emergency_lights_enabled if scene != null else true

	var hero := ThumbnailFraming.find_best_feature_window(_director.course, is_bedroom)
	var s_start: float = float(hero["s_start"])
	var s_end: float = float(hero["s_end"])
	var staged := ThumbnailFraming.build_staged_racers_for_window(_director.course, _director.racers, s_start, s_end)
	var pts := ThumbnailFraming.collect_hero_points(_director.course, staged, s_start, s_end)
	var pose := ThumbnailFraming.solve_fusion_horizon_camera(pts, is_bedroom)

	_apply_camera_and_env(pose)
	if _car_renderer != null and not staged.is_empty():
		_car_renderer.update_pack(
			staged,
			0.0,
			_director.race_time,
			PackedFloat32Array(),
			1.0,
			lighting_mode,
			emergency_lights
		)

	await get_tree().process_frame
	await RenderingServer.frame_post_draw

	var vp_tex := vp.get_texture()
	var captured_img: Image = vp_tex.get_image() if vp_tex != null else null

	# Restore live gameplay state immediately before CPU resize/encode
	_camera.global_transform = prev_cam_transform
	_camera.fov = prev_cam_fov
	var active_env := _get_active_environment()
	if active_env != null:
		var live_pose := _director.camera_pose
		if live_pose != null and live_pose.is_valid():
			active_env.update_sun_target(live_pose.look_at)
			active_env.update_environment(0.0, live_pose.position)
			active_env.update_camera_occlusion(1.0, live_pose.position, live_pose.look_at)
	if _car_renderer != null and not _director.racers.is_empty():
		_car_renderer.update_pack(
			_director.racers,
			0.0,
			_director.race_time,
			_director.get_prev_poses(),
			_director.get_interp_alpha(),
			lighting_mode,
			emergency_lights
		)
	if _host_shell != null:
		_host_shell.visible = prev_shell_visible
	if _main_node != null:
		_main_node.set_process(was_main_processing)

	if captured_img != null and not captured_img.is_empty():
		data_uri = encode_thumbnail_data_uri(captured_img)

	_capturing = false
	_invoke_done(on_done, data_uri)


func _get_active_environment() -> EnvironmentProvider:
	if _main_node != null and _main_node.has_method(&"get_environment_provider"):
		var env_v: Variant = _main_node.call(&"get_environment_provider")
		if env_v is EnvironmentProvider:
			return env_v as EnvironmentProvider
	return _environment


func _apply_camera_and_env(pose: CameraTypes.CameraPose) -> void:
	if _camera == null or pose == null or not pose.is_valid():
		return
	var up_vec: Vector3 = pose.up.normalized()
	var dir: Vector3 = (pose.look_at - pose.position).normalized()
	if absf(dir.dot(up_vec)) > 0.998:
		up_vec = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.FORWARD
	_camera.look_at_from_position(pose.position, pose.look_at, up_vec)
	_camera.fov = clampf(pose.fov, 24.0, 78.0)
	var active_env := _get_active_environment()
	if active_env != null:
		active_env.update_sun_target(pose.look_at)
		active_env.update_environment(0.0, pose.position)
		active_env.update_camera_occlusion(1.0, pose.position, pose.look_at)


## Resizes a viewport Image to 480x270 and encodes a compact JPEG data URI
## guaranteed to satisfy SceneLoader.MAX_THUMBNAIL_IMAGE_DATA_LEN.
static func encode_thumbnail_data_uri(src_img: Image) -> String:
	if src_img == null or src_img.is_empty():
		return ""
	var thumb := src_img.duplicate() as Image
	if thumb == null or thumb.is_empty():
		return ""
	if thumb.get_width() != THUMB_WIDTH or thumb.get_height() != THUMB_HEIGHT:
		thumb.resize(THUMB_WIDTH, THUMB_HEIGHT, Image.INTERPOLATE_LANCZOS)

	var jpg_buf: PackedByteArray = thumb.save_jpg_to_buffer(JPEG_QUALITY_PRIMARY)
	var data_uri := _bytes_to_jpeg_data_uri(jpg_buf)
	if not data_uri.is_empty() and data_uri.length() <= SceneLoader.MAX_THUMBNAIL_IMAGE_DATA_LEN:
		return data_uri

	jpg_buf = thumb.save_jpg_to_buffer(JPEG_QUALITY_FALLBACK)
	data_uri = _bytes_to_jpeg_data_uri(jpg_buf)
	if data_uri.length() <= SceneLoader.MAX_THUMBNAIL_IMAGE_DATA_LEN:
		return data_uri
	return ""


static func _bytes_to_jpeg_data_uri(buf: PackedByteArray) -> String:
	if buf.is_empty():
		return ""
	return "data:image/jpeg;base64," + Marshalls.raw_to_base64(buf)


static func _invoke_done(cb: Callable, data_uri: String) -> void:
	if cb.is_valid():
		cb.call(data_uri)
