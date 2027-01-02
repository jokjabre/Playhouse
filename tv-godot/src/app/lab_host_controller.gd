class_name LabHostController extends RefCounted
## Thin host coordinator between main.gd, LabRunner, and LabOverlay.
## Keeps main.gd clean and handles CLI (--lab) / Web (?lab=1) launch parsing,
## inspection camera framing (follow / side / top), and live world rebuilds.

const MIN_CAM_PITCH: float = -0.10
const MAX_CAM_PITCH: float = 1.48
const MIN_CAM_DIST: float = 3.5
const MAX_CAM_DIST: float = 48.0
const ORBIT_SENSITIVITY: float = 0.0065
const BROADCAST_PAIR_JOIN_DIST: float = 12.5
const BROADCAST_PAIR_FULL_DIST: float = 14.0
const BROADCAST_PAIR_DROP_DIST: float = 22.0
const BROADCAST_PAIR_MAX_DY: float = 6.0
const BROADCAST_SOLO_DIST: float = 12.0

var runner: LabRunner = LabRunner.new()
var camera_mode: String = "follow"
var active_blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var course_camera_network: CourseCameraNetwork = null
var debug_overlay_enabled: bool = false
var _host_cam_director: CameraDirector = CameraDirector.new()
var _host_cam_modes: CameraModes = CameraModes.new()
var _host_cam_ctx: CameraTypes.CameraFrameContext = CameraTypes.CameraFrameContext.new()
var _host_cam_interp: CameraDirector.PoseInterpContext = CameraDirector.PoseInterpContext.new()
var locked_racer_idx: int = -1
var cam_yaw: float = 0.0
var cam_pitch: float = 0.36
var cam_distance: float = 11.5
var _cam_look: Vector3 = Vector3.ZERO
var _cam_initialized: bool = false
var _broadcast_yaw: float = 0.0
var _broadcast_yaw_offset: float = 0.0
var _broadcast_pitch_offset: float = 0.0
var _broadcast_dist_offset: float = 0.0
var _broadcast_pair_weight: float = 1.0
var _broadcast_pair_engaged: bool = true
var _broadcast_last_valid_yaw: float = 0.0
var _broadcast_has_valid_yaw: bool = false
var _broadcast_last_valid_look: Vector3 = Vector3.ZERO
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
	_broadcast_pair_weight = 1.0
	_broadcast_pair_engaged = true
	_broadcast_has_valid_yaw = false
	_host_cam_director.reset()
	_host_cam_modes._broadcast_director.reset()
	rebuild_camera_network()


func rebuild_camera_network() -> void:
	if runner != null and runner.course != null:
		course_camera_network = CourseCameraNetwork.build(runner.course, active_blueprint)
	else:
		course_camera_network = null


func is_host_camera_mode() -> bool:
	return camera_mode.begins_with("host-")


func toggle_debug_overlay(enabled: bool) -> void:
	debug_overlay_enabled = enabled


func set_camera_preset(mode: String) -> void:
	camera_mode = mode
	if is_host_camera_mode():
		_host_cam_director.reset()
		return
	var base_fwd: Vector3 = _get_reference_heading()
	var back_dir: Vector3 = Vector3(-base_fwd.x, 0.0, -base_fwd.z)
	if back_dir.length_squared() < 1e-5:
		back_dir = Vector3(0.0, 0.0, 1.0)
	else:
		back_dir = back_dir.normalized()
	var back_yaw: float = atan2(back_dir.x, back_dir.z)

	match mode:
		"broadcast":
			_broadcast_yaw = back_yaw + 0.34
			_broadcast_last_valid_yaw = _broadcast_yaw
			_broadcast_has_valid_yaw = true
			_broadcast_yaw_offset = 0.0
			_broadcast_pitch_offset = 0.0
			_broadcast_dist_offset = 0.0
			_broadcast_pair_weight = 1.0
			_broadcast_pair_engaged = true
			cam_yaw = _broadcast_yaw
			cam_pitch = 0.30
			cam_distance = 13.5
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
	if camera_mode == "broadcast":
		_broadcast_yaw_offset -= delta_x * ORBIT_SENSITIVITY
		_broadcast_pitch_offset = clampf(
			_broadcast_pitch_offset + delta_y * ORBIT_SENSITIVITY,
			MIN_CAM_PITCH - 0.30,
			MAX_CAM_PITCH - 0.30
		)
		return
	cam_yaw -= delta_x * ORBIT_SENSITIVITY
	cam_pitch = clampf(cam_pitch + delta_y * ORBIT_SENSITIVITY, MIN_CAM_PITCH, MAX_CAM_PITCH)


func zoom_by(wheel_steps: float) -> void:
	if camera_mode == "broadcast":
		_broadcast_dist_offset = clampf(_broadcast_dist_offset - wheel_steps * 1.15, -6.0, 20.0)
		return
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
		return _racer_display_name(r, locked_racer_idx)
	if camera_mode == "broadcast":
		if _broadcast_pair_weight >= 0.45:
			return "Pair"
		var primary := _find_primary_racer()
		if primary != null:
			return _racer_display_name(primary, 0)
	return "Midpoint"


func _racer_display_name(r: StartingGrid.GridRacerState, fallback_idx: int) -> String:
	if r != null and r.customization != null and not r.customization.name.is_empty():
		return r.customization.name
	if r != null and not r.id.is_empty():
		return r.id
	return "Car #%d" % (fallback_idx + 1)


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

	var clamped_dt: float = clampf(frame_dt, 0.0, 0.05)
	if is_host_camera_mode():
		return _compute_host_camera_pose(clamped_dt, _aspect)
	if camera_mode == "broadcast":
		return _compute_broadcast_pose(clamped_dt)

	var desired_look: Vector3 = _compute_focus_point() + Vector3.UP * 0.45
	if not _cam_initialized:
		_cam_look = desired_look
		_cam_initialized = true
	else:
		var alpha: float = 1.0 - exp(-clamped_dt * 10.0)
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


func _compute_host_camera_pose(clamped_dt: float, aspect: float) -> CameraModes.CameraPose:
	var mapped_mode: String = "auto"
	match camera_mode:
		"host-diorama":
			mapped_mode = "diorama"
		"host-top":
			mapped_mode = "top_down"
		"host-follow":
			mapped_mode = "chase"
		"host-onboard":
			mapped_mode = "onboard"
		_:
			mapped_mode = "auto"

	_host_cam_interp.prev_poses = runner.fixed_step.prev_poses_buf.data
	_host_cam_interp.interp_alpha = 1.0 if runner.fixed_step.skip_pose_capture else runner.fixed_step.last_alpha
	_host_cam_interp.racer_index_by_id.clear()
	for i in range(runner.racers.size()):
		var r := runner.racers[i] as StartingGrid.GridRacerState
		if r != null:
			_host_cam_interp.racer_index_by_id[r.id] = i

	_host_cam_ctx.director = _host_cam_director
	_host_cam_ctx.phase = "playing"
	_host_cam_ctx.camera_mode = mapped_mode
	_host_cam_ctx.chase_variant = ""
	_host_cam_ctx.course = runner.course
	_host_cam_ctx.racers = runner.racers
	_host_cam_ctx.sorted_now = runner.racers
	_host_cam_ctx.focus_car = runner.racers[locked_racer_idx] if (locked_racer_idx >= 0 and locked_racer_idx < runner.racers.size()) else null
	_host_cam_ctx.tv_director_clock = runner.race_time
	_host_cam_ctx.aspect = aspect
	_host_cam_ctx.dt = clamped_dt
	_host_cam_ctx.interp = _host_cam_interp
	_host_cam_ctx.location_hints = active_blueprint.camera_hints if active_blueprint != null else null
	_host_cam_ctx.course_camera_network = course_camera_network
	_host_cam_ctx.blueprint = active_blueprint
	_host_cam_ctx.locked_racer_id = (
		CameraDirector.read_id(runner.racers[locked_racer_idx])
		if (locked_racer_idx >= 0 and locked_racer_idx < runner.racers.size())
		else ""
	)
	_host_cam_ctx.race_time = runner.race_time
	_host_cam_ctx.camera_pacing_lane = "action"
	_host_cam_modes.update_camera(_host_cam_ctx, _pose_out)
	return _pose_out


func get_debug_status_line() -> String:
	if is_host_camera_mode():
		var bd := _host_cam_modes._broadcast_director
		return "Cam: %s | Shot: %s | Hold: %.1fs | Heat: %.2f" % [camera_mode, _host_cam_director.action_shot_id, bd.hold_timer, bd.story.story_heat]
	return "Cam: %s | Target: %s" % [camera_mode, get_camera_target_label()]


func _compute_broadcast_pose(clamped_dt: float) -> CameraModes.CameraPose:
	var primary := _find_primary_racer()
	var secondary := _find_secondary_racer(primary)
	var pair_sep: float = 0.0
	var target_weight: float = 0.0

	if locked_racer_idx >= 0 or secondary == null or primary == null or _is_racer_unavailable(secondary):
		_broadcast_pair_engaged = false
	else:
		var dy: float = absf(secondary.pos.y - primary.pos.y)
		pair_sep = primary.pos.distance_to(secondary.pos)
		if dy > BROADCAST_PAIR_MAX_DY or pair_sep > BROADCAST_PAIR_DROP_DIST:
			_broadcast_pair_engaged = false
		else:
			if not _broadcast_pair_engaged and pair_sep <= BROADCAST_PAIR_JOIN_DIST:
				_broadcast_pair_engaged = true
			if _broadcast_pair_engaged:
				var t: float = clampf(
					(pair_sep - BROADCAST_PAIR_FULL_DIST) / (BROADCAST_PAIR_DROP_DIST - BROADCAST_PAIR_FULL_DIST),
					0.0,
					1.0
				)
				target_weight = 1.0 - (t * t * (3.0 - 2.0 * t))
				if dy > 3.0:
					target_weight *= clampf(1.0 - (dy - 3.0) / (BROADCAST_PAIR_MAX_DY - 3.0), 0.0, 1.0)

	if not _cam_initialized:
		_broadcast_pair_weight = target_weight
	else:
		var weight_rate: float = 5.0 if target_weight < _broadcast_pair_weight else 2.4
		var w_alpha: float = 1.0 - exp(-clamped_dt * weight_rate)
		_broadcast_pair_weight = lerpf(_broadcast_pair_weight, target_weight, w_alpha)

	var desired_look: Vector3 = _broadcast_last_valid_look
	if primary != null and not _is_racer_unavailable(primary):
		var p_pos: Vector3 = _get_interp_racer_pos(runner.racers.find(primary), primary)
		var solo_look: Vector3 = p_pos
		if secondary != null and _broadcast_pair_weight > 0.001:
			var s_pos: Vector3 = _get_interp_racer_pos(runner.racers.find(secondary), secondary)
			var pair_mid: Vector3 = (p_pos + s_pos) * 0.5
			pair_mid.y = clampf(pair_mid.y, p_pos.y - 1.5, p_pos.y + 1.5)
			desired_look = solo_look.lerp(pair_mid, _broadcast_pair_weight) + Vector3.UP * 0.45
		else:
			desired_look = solo_look + Vector3.UP * 0.45
		_broadcast_last_valid_look = desired_look

	var target_yaw: float = _compute_broadcast_target_yaw(primary, secondary)
	if not _cam_initialized:
		_cam_look = desired_look
		_broadcast_yaw = target_yaw
		_cam_initialized = true
	else:
		var look_alpha: float = 1.0 - exp(-clamped_dt * 5.5)
		_cam_look = _cam_look.lerp(desired_look, look_alpha)
		var yaw_alpha: float = 1.0 - exp(-clamped_dt * 2.2)
		_broadcast_yaw = lerp_angle(_broadcast_yaw, target_yaw, yaw_alpha)

	var eff_yaw: float = _broadcast_yaw + _broadcast_yaw_offset
	var eff_pitch: float = clampf(0.30 + _broadcast_pitch_offset, MIN_CAM_PITCH, MAX_CAM_PITCH)
	var pair_dist: float = clampf(9.5 + pair_sep * 1.05, 10.0, 24.0)
	var target_dist: float = lerpf(BROADCAST_SOLO_DIST, pair_dist, _broadcast_pair_weight) + _broadcast_dist_offset
	var dist_alpha: float = 1.0 - exp(-clamped_dt * 3.0)
	cam_distance = lerpf(cam_distance, clampf(target_dist, MIN_CAM_DIST, MAX_CAM_DIST), dist_alpha)
	cam_yaw = eff_yaw
	cam_pitch = eff_pitch

	var cos_pitch: float = cos(eff_pitch)
	var offset := Vector3(
		sin(eff_yaw) * cos_pitch,
		sin(eff_pitch),
		cos(eff_yaw) * cos_pitch
	) * cam_distance

	_pose_out.position = _cam_look + offset
	_pose_out.look_at = _cam_look
	_pose_out.up = Vector3.UP
	_pose_out.fov = 50.0
	return _pose_out


func _compute_broadcast_target_yaw(
	primary: StartingGrid.GridRacerState,
	secondary: StartingGrid.GridRacerState
) -> float:
	var sum_fwd := Vector3.ZERO
	if _is_racer_stable_heading(primary):
		var pf := Vector3(primary.forward.x, 0.0, primary.forward.z)
		if pf.length_squared() > 1e-5:
			sum_fwd += pf.normalized() * 1.6
	if secondary != null and _broadcast_pair_weight > 0.01 and _is_racer_stable_heading(secondary):
		var sf := Vector3(secondary.forward.x, 0.0, secondary.forward.z)
		if sf.length_squared() > 1e-5:
			sum_fwd += sf.normalized() * _broadcast_pair_weight

	if sum_fwd.length_squared() > 1e-5:
		var back_dir: Vector3 = Vector3(-sum_fwd.x, 0.0, -sum_fwd.z).normalized()
		_broadcast_last_valid_yaw = atan2(back_dir.x, back_dir.z) + 0.34
		_broadcast_has_valid_yaw = true
	elif not _broadcast_has_valid_yaw:
		var ref_fwd: Vector3 = _get_reference_heading()
		var back_ref: Vector3 = Vector3(-ref_fwd.x, 0.0, -ref_fwd.z)
		back_ref = back_ref.normalized() if back_ref.length_squared() > 1e-5 else Vector3(0.0, 0.0, 1.0)
		_broadcast_last_valid_yaw = atan2(back_ref.x, back_ref.z) + 0.34
		_broadcast_has_valid_yaw = true
	return _broadcast_last_valid_yaw


func _find_primary_racer() -> StartingGrid.GridRacerState:
	var racers := runner.racers
	if locked_racer_idx >= 0 and locked_racer_idx < racers.size():
		var locked := racers[locked_racer_idx] as StartingGrid.GridRacerState
		if locked != null:
			return locked
	for item in racers:
		var r := item as StartingGrid.GridRacerState
		if r != null and r.role_id == "evader":
			return r
	for item in racers:
		var r := item as StartingGrid.GridRacerState
		if r != null:
			return r
	return null


func _find_secondary_racer(primary: StartingGrid.GridRacerState) -> StartingGrid.GridRacerState:
	for item in runner.racers:
		var r := item as StartingGrid.GridRacerState
		if r != null and r != primary:
			return r
	return null


func _is_racer_unavailable(r: StartingGrid.GridRacerState) -> bool:
	return r == null or r.in_ocean or r.respawning or r.hidden_for_respawn or r.eliminated


func _is_racer_stable_heading(r: StartingGrid.GridRacerState) -> bool:
	return (
		not _is_racer_unavailable(r)
		and not r.airborne
		and r.spin_out_timer <= 0.05
		and r.up.y > 0.45
		and r.speed > 2.0
	)


func _get_interp_racer_pos(idx: int, r: StartingGrid.GridRacerState) -> Vector3:
	if r == null:
		return Vector3.ZERO
	if runner == null or runner.fixed_step == null or idx < 0:
		return r.pos
	var alpha: float = runner.fixed_step.last_alpha
	if runner.fixed_step.skip_pose_capture or alpha < 0.0 or alpha >= 0.999:
		return r.pos
	var data: PackedFloat32Array = runner.fixed_step.prev_poses_buf.data
	var o: int = idx * FixedStep.POSE_STRIDE
	if o + 2 >= data.size():
		return r.pos
	return Vector3(
		lerpf(data[o], r.pos.x, alpha),
		lerpf(data[o + 1], r.pos.y, alpha),
		lerpf(data[o + 2], r.pos.z, alpha)
	)


func _compute_focus_point() -> Vector3:
	var racers := runner.racers
	if locked_racer_idx >= 0 and locked_racer_idx < racers.size():
		var locked := racers[locked_racer_idx] as StartingGrid.GridRacerState
		if locked != null:
			return _get_interp_racer_pos(locked_racer_idx, locked)
	var sum := Vector3.ZERO
	var count: int = 0
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r != null:
			sum += _get_interp_racer_pos(i, r)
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
