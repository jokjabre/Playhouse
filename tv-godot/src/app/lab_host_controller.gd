class_name LabHostController extends RefCounted
## Thin host coordinator between main.gd, LabRunner, and LabOverlay.
## Keeps main.gd clean and handles CLI (--lab) / Web (?lab=1) launch parsing,
## inspection camera framing (follow / side / top), and live world rebuilds.

const MIN_CAM_PITCH: float = -0.10
const MAX_CAM_PITCH: float = 1.48
const MIN_CAM_DIST: float = 3.5
const MAX_CAM_DIST: float = 48.0
const ORBIT_SENSITIVITY: float = 0.0065

var runner: LabRunner = LabRunner.new()
var camera_mode: String = "follow"
var locked_racer_idx: int = -1
var cam_yaw: float = 0.0
var cam_pitch: float = 0.36
var cam_distance: float = 11.5
var _cam_look: Vector3 = Vector3.ZERO
var _cam_initialized: bool = false
var _hud_accum: float = 0.0
var _pose_out: CameraModes.CameraPose = CameraModes.CameraPose.new()


func is_active() -> bool:
	return runner != null and runner.active


static func should_boot_lab_scene() -> bool:
	var req := _collect_launch_request()
	return bool(req.get("enabled", false))


func parse_launch_request() -> Dictionary:
	return _collect_launch_request()


static func _collect_launch_request() -> Dictionary:
	var req := {"enabled": false, "scenario": LabRegistry.DEFAULT_SCENARIO_ID, "seed": 42, "params": {}}
	var args := OS.get_cmdline_user_args()
	var i: int = 0
	while i < args.size():
		var tok: String = str(args[i])
		if tok == "--lab":
			req["enabled"] = true
		elif tok == "--scenario" and i + 1 < args.size():
			req["scenario"] = str(args[i + 1])
			i += 1
		elif tok == "--scene" and i + 1 < args.size():
			(req["params"] as Dictionary)["base_scene"] = str(args[i + 1])
			i += 1
		elif tok == "--track" and i + 1 < args.size():
			(req["params"] as Dictionary)["track"] = str(args[i + 1])
			i += 1
		elif tok == "--preset" and i + 1 < args.size():
			(req["params"] as Dictionary)["physics_profile"] = str(args[i + 1])
			i += 1
		elif tok == "--seed" and i + 1 < args.size():
			req["seed"] = int(str(args[i + 1]))
			i += 1
		elif tok == "--param" and i + 1 < args.size():
			_parse_param_kv(str(args[i + 1]), req["params"] as Dictionary)
			i += 1
		i += 1

	if OS.has_feature("web"):
		var raw_search: Variant = JavaScriptBridge.eval("window.location.search", true)
		var search_str: String = str(raw_search) if raw_search != null else ""
		_parse_query_string(search_str, req)
	return req


func start(scenario_id: String = LabRegistry.DEFAULT_SCENARIO_ID, param_overrides: Dictionary = {}, seed_val: int = 42) -> bool:
	_cam_initialized = false
	locked_racer_idx = -1
	_hud_accum = 0.0
	runner.is_paused = false
	var ok := runner.start_scenario(scenario_id, param_overrides, seed_val)
	if ok:
		set_camera_preset(camera_mode)
	return ok


func stop() -> void:
	runner.stop()
	_cam_initialized = false
	locked_racer_idx = -1


func on_world_rebuilt() -> void:
	# Keep locked index valid if the roster size changed, and snap focus without spinning yaw/pitch.
	if locked_racer_idx >= runner.racers.size():
		locked_racer_idx = -1
	_cam_initialized = false


func set_camera_preset(mode: String) -> void:
	camera_mode = mode
	var base_fwd: Vector3 = _get_reference_heading()
	var back_dir: Vector3 = Vector3(-base_fwd.x, 0.0, -base_fwd.z)
	if back_dir.length_squared() < 1e-5:
		back_dir = Vector3(0.0, 0.0, 1.0)
	else:
		back_dir = back_dir.normalized()
	var back_yaw: float = atan2(back_dir.x, back_dir.z)

	match mode:
		"side":
			cam_yaw = back_yaw + PI * 0.5
			cam_pitch = 0.24
			cam_distance = 12.5
		"top":
			cam_yaw = back_yaw
			cam_pitch = 1.38
			cam_distance = 21.0
		_:
			# Slight 3/4 rear angle fixed in world space — never spins automatically
			cam_yaw = back_yaw + 0.14
			cam_pitch = 0.34
			cam_distance = 12.0


func orbit_by(delta_x: float, delta_y: float) -> void:
	cam_yaw -= delta_x * ORBIT_SENSITIVITY
	cam_pitch = clampf(cam_pitch + delta_y * ORBIT_SENSITIVITY, MIN_CAM_PITCH, MAX_CAM_PITCH)


func zoom_by(wheel_steps: float) -> void:
	var factor: float = pow(0.88, wheel_steps)
	cam_distance = clampf(cam_distance * factor, MIN_CAM_DIST, MAX_CAM_DIST)


func lock_on_racer(racer_idx: int) -> void:
	if racer_idx >= 0 and racer_idx < runner.racers.size():
		locked_racer_idx = racer_idx
	else:
		locked_racer_idx = -1


func get_camera_target_label() -> String:
	if locked_racer_idx >= 0 and locked_racer_idx < runner.racers.size():
		var r := runner.racers[locked_racer_idx] as StartingGrid.GridRacerState
		if r != null and r.customization != null and not r.customization.name.is_empty():
			return r.customization.name
		if r != null and not r.id.is_empty():
			return r.id
		return "Car #%d" % (locked_racer_idx + 1)
	return "Midpoint"


func pick_racer_at_ray(ray_origin: Vector3, ray_dir: Vector3) -> int:
	var racers := runner.racers
	if racers.is_empty():
		return -1
	var dir := Vec3Math.safe_normalize(ray_dir, Vector3.FORWARD)
	var car_scale: float = 1.0
	if runner.course != null:
		car_scale = TrackGeometry.car_scale_for_width(runner.course.car_width_meters)
	var hit_radius: float = maxf(2.0, 2.25 * car_scale)

	var best_idx: int = -1
	var best_t: float = INF
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var center: Vector3 = r.pos + r.up * (0.45 * car_scale)
		var to_center: Vector3 = center - ray_origin
		var proj: float = to_center.dot(dir)
		if proj < 0.0:
			continue
		var closest: Vector3 = ray_origin + dir * proj
		var dist_sq: float = closest.distance_squared_to(center)
		if dist_sq <= hit_radius * hit_radius and proj < best_t:
			best_t = proj
			best_idx = i
	return best_idx


func step_visual_frame(frame_dt: float, aspect: float = 16.0 / 9.0) -> CameraModes.CameraPose:
	if not is_active():
		return _pose_out
	runner.step_frame(frame_dt)
	return compute_camera_pose(frame_dt, aspect)


func compute_camera_pose(frame_dt: float, _aspect: float = 16.0 / 9.0) -> CameraModes.CameraPose:
	var racers := runner.racers
	if racers.is_empty():
		return _pose_out

	var desired_look: Vector3 = _compute_focus_point() + Vector3.UP * 0.45
	if not _cam_initialized:
		_cam_look = desired_look
		_cam_initialized = true
	else:
		var alpha: float = 1.0 - exp(-clampf(frame_dt, 0.0, 0.05) * 10.0)
		_cam_look = _cam_look.lerp(desired_look, alpha)

	var cos_pitch: float = cos(cam_pitch)
	var offset := Vector3(
		sin(cam_yaw) * cos_pitch,
		sin(cam_pitch),
		cos(cam_yaw) * cos_pitch
	) * cam_distance

	_pose_out.position = _cam_look + offset
	_pose_out.look_at = _cam_look
	_pose_out.up = Vector3.UP
	_pose_out.fov = 50.0
	return _pose_out


func _compute_focus_point() -> Vector3:
	var racers := runner.racers
	if locked_racer_idx >= 0 and locked_racer_idx < racers.size():
		var locked := racers[locked_racer_idx] as StartingGrid.GridRacerState
		if locked != null:
			return locked.pos
	var sum := Vector3.ZERO
	var count: int = 0
	for item in racers:
		var r := item as StartingGrid.GridRacerState
		if r != null:
			sum += r.pos
			count += 1
	return (sum / float(count)) if count > 0 else Vector3.ZERO


func _get_reference_heading() -> Vector3:
	var racers := runner.racers
	if not racers.is_empty():
		var r := racers[0] as StartingGrid.GridRacerState
		if r != null:
			var flat := Vector3(r.forward.x, 0.0, r.forward.z)
			if flat.length_squared() > 1e-5:
				return flat.normalized()
	return Vector3.FORWARD


func should_refresh_hud(delta: float) -> bool:
	_hud_accum += maxf(0.0, delta)
	if _hud_accum >= 0.08:
		_hud_accum = fmod(_hud_accum, 0.08)
		return true
	return false


static func _parse_query_string(raw: String, req: Dictionary) -> void:
	var clean := raw.strip_edges()
	if clean.begins_with("?"):
		clean = clean.substr(1)
	if clean.is_empty():
		return
	var params_dict: Dictionary = req["params"] as Dictionary
	for pair in clean.split("&", false):
		var eq := pair.find("=")
		var key := pair.substr(0, eq).to_lower() if eq >= 0 else pair.to_lower()
		var val := pair.substr(eq + 1).uri_decode() if eq >= 0 else "1"
		match key:
			"lab":
				req["enabled"] = val in ["1", "true", "yes", "on"]
			"scenario":
				req["scenario"] = val
			"scene":
				params_dict["base_scene"] = val
			"track":
				params_dict["track"] = val
			"preset":
				params_dict["physics_profile"] = val
			"seed":
				if val.is_valid_int():
					req["seed"] = int(val)
			"param":
				_parse_param_kv(val, params_dict)


static func _parse_param_kv(kv: String, out_params: Dictionary) -> void:
	var eq := kv.find("=")
	if eq <= 0:
		return
	var key := kv.substr(0, eq).strip_edges()
	var val_str := kv.substr(eq + 1).strip_edges()
	if val_str.to_lower() == "true":
		out_params[key] = true
	elif val_str.to_lower() == "false":
		out_params[key] = false
	elif val_str.is_valid_int():
		out_params[key] = int(val_str)
	elif val_str.is_valid_float():
		out_params[key] = float(val_str)
	else:
		out_params[key] = val_str
