class_name LabSession extends RefCounted
## Pure RefCounted sandbox coordinator wrapping ShowDirector.
## Shared identically by Visual Lab Mode (LabModeController inside main.gd)
## and Headless CLI / matrix sweeps (tests/run_lab.gd).

const INSPECTOR_CAMERAS: Array[String] = ["orbit", "side", "top"]
const MIN_CAM_PITCH: float = -0.10
const MAX_CAM_PITCH: float = 1.48
const MIN_CAM_DIST: float = 3.5
const MAX_CAM_DIST: float = 48.0
const ORBIT_SENSITIVITY: float = 0.0065

var director: ShowDirector = null
var overrides: LabSandboxOverrides = LabSandboxOverrides.new()
var active_fixture_id: String = LabPresets.DEFAULT_FIXTURE_ID
var active_base_scene_id: String = ""
var telemetry: LabTelemetryTap = LabTelemetryTap.new()
var log_buffer: LabLogBuffer = LabLogBuffer.new()

var camera_mode: String = "host-auto"
var locked_racer_id: String = ""
var cam_yaw: float = 0.35
var cam_pitch: float = 0.36
var cam_distance: float = 12.0
var _cam_look: Vector3 = Vector3.ZERO
var _cam_initialized: bool = false
var _pose_out: CameraModes.CameraPose = CameraModes.CameraPose.new()

var _prev_auto_loop: bool = true
var _prev_camera_mode: String = "auto"
var _prev_time_scale: float = 1.0
var _hud_accum: float = 0.0
var _attached: bool = false


func is_attached() -> bool:
	return _attached and director != null


func is_inspector_camera() -> bool:
	return camera_mode in INSPECTOR_CAMERAS


func attach_director(p_director: ShowDirector, preserve_current_run: bool = false) -> void:
	director = p_director
	if director == null:
		return
	_attached = true
	_prev_auto_loop = director.auto_loop_rounds
	_prev_camera_mode = director.get_preferred_camera_mode()
	_prev_time_scale = director.lab_time_scale
	director.auto_loop_rounds = false
	director.sandbox_overrides = overrides

	if preserve_current_run:
		overrides.reset()
		active_fixture_id = LabPresets.DEFAULT_FIXTURE_ID
		if director.active_scene != null:
			active_base_scene_id = director.active_scene.id
		camera_mode = _host_cam_to_lab_cam(director.get_preferred_camera_mode())
		locked_racer_id = director.focused_racer_id
		telemetry.reset()
		log_buffer.reset(active_fixture_id, director.current_seed, build_snapshot_payload())
		return

	telemetry.reset()
	log_buffer.reset(active_fixture_id, director.current_seed, build_snapshot_payload())


func detach_director() -> void:
	if director != null:
		director.auto_loop_rounds = _prev_auto_loop
		director.lab_time_scale = _prev_time_scale
		director.sandbox_overrides = null
		if is_inspector_camera():
			director.set_camera_mode(_prev_camera_mode)
	_attached = false
	_cam_initialized = false


func start_from_request(req: Dictionary) -> void:
	if director == null:
		return
	var fixture_id: String = LabPresets.normalize_fixture_id(str(req.get("fixture", LabPresets.DEFAULT_FIXTURE_ID)))
	var req_scene: String = str(req.get("scene", "")).strip_edges()
	var req_stage: String = str(req.get("stage", "")).strip_edges()
	var req_track: String = str(req.get("track", "")).strip_edges()
	var req_cam: String = str(req.get("cam", "")).strip_edges()
	var req_seed: int = int(req.get("seed", 42))
	var raw_params: Variant = req.get("params", {})
	var params: Dictionary = (raw_params as Dictionary).duplicate(true) if raw_params is Dictionary else {}

	if req_scene.is_empty() and params.has("base_scene"):
		req_scene = str(params["base_scene"]).strip_edges()
		params.erase("base_scene")
	if req_scene == "lab-default":
		req_scene = ""

	apply_fixture(fixture_id, req_seed, params, req_scene, req_stage, req_track)
	if not req_cam.is_empty():
		set_camera_mode(req_cam)


func apply_fixture(
	fixture_id: String,
	seed_override: Variant = null,
	extra_params: Dictionary = {},
	scene_id_override: String = "",
	stage_id_override: String = "",
	track_override: String = ""
) -> void:
	if director == null:
		return
	var fx := LabPresets.get_fixture(fixture_id)
	active_fixture_id = str(fx.get("id", LabPresets.DEFAULT_FIXTURE_ID))
	overrides.reset()
	var raw_ov: Variant = fx.get("overrides", {})
	if raw_ov is Dictionary:
		overrides.from_dict(raw_ov as Dictionary)

	var fx_w3d: Dictionary = {}
	var raw_w3d: Variant = fx.get("wheel3d", {})
	if raw_w3d is Dictionary:
		fx_w3d = (raw_w3d as Dictionary).duplicate(true)

	# Determine base SceneData
	var target_scene_id: String = scene_id_override
	var target_scene: SceneTypes.SceneData = _resolve_scene_data(target_scene_id)
	if target_scene == null:
		target_scene = SceneLoader.get_default_factory_scene(director.scene_catalog)
	target_scene = SceneLoader.clone_scene(target_scene)
	target_scene.auto_variety = false
	target_scene.overrides.erase("autoVariety")
	active_base_scene_id = target_scene.id

	var fx_stage: String = str(fx.get("stage_id", "")).strip_edges()
	if not stage_id_override.is_empty():
		target_scene.stage_id = stage_id_override
	elif not fx_stage.is_empty():
		target_scene.stage_id = fx_stage

	var fx_event: String = str(fx.get("event_id", "")).strip_edges()
	if not fx_event.is_empty():
		target_scene.event_id = fx_event

	if not track_override.is_empty():
		overrides.track_source = track_override.strip_edges().to_lower()

	# Apply extra param overrides (split cleanly between scene/sandbox/wheel3d)
	var extra_w3d: Dictionary = fx_w3d.duplicate(true)
	for k in extra_params.keys():
		var key: String = String(k)
		var val: Variant = extra_params[k]
		match key:
			"base_scene":
				var alt := _resolve_scene_data(str(val))
				if alt != null:
					target_scene = SceneLoader.clone_scene(alt)
					target_scene.auto_variety = false
					active_base_scene_id = target_scene.id
			"stage_id":
				target_scene.stage_id = str(val)
			"event_id":
				target_scene.event_id = str(val)
			"track_style_id":
				target_scene.track_style_id = str(val)
			"track_type_id":
				target_scene.track_type_id = str(val)
			"finale_id":
				target_scene.finale_id = str(val)
			"lighting_mode":
				if str(val) in DomainTypes.LIGHTING_MODES:
					target_scene = SceneLoader.apply_lighting_mode_theme(target_scene, str(val), director.scene_catalog)
			"respawn_style":
				director.set_respawn_style(str(val))
			"track", "track_source":
				overrides.track_source = str(val).strip_edges().to_lower()
			"closed_loop":
				overrides.closed_loop_override = 1 if bool(val) else 0
			"closed_loop_override":
				overrides.closed_loop_override = clampi(int(val), -1, 1)
			"track_width":
				var tw: float = float(val)
				overrides.track_width = 0.0 if tw <= 0.0 else clampf(tw, 3.5, 14.0)
			"length_m":
				var lm: float = float(val)
				overrides.length_m = 0.0 if lm <= 0.0 else clampf(lm, 240.0, 1200.0)
			"roster", "roster_preset":
				overrides.roster_preset = str(val).strip_edges().to_lower()
			"start_speed":
				var ss: float = float(val)
				overrides.start_speed = -1.0 if ss < 0.0 else clampf(ss, 0.0, 30.0)
			"oob_mode":
				overrides.oob_mode = str(val).strip_edges().to_lower()
			"respawn_mode":
				var rm: String = str(val).strip_edges().to_lower()
				overrides.oob_mode = "eliminate" if rm == "eliminate" else ("respawn" if rm == "always-respawn" else "inherit")
			"hazards":
				overrides.hazards_override = 1 if bool(val) else 0
			"hazards_override":
				overrides.hazards_override = clampi(int(val), -1, 1)
			"time_scale":
				director.lab_time_scale = clampf(float(val), 0.1, 2.5)
			_:
				extra_w3d[key] = val

	var next_seed: int = int(seed_override) if seed_override != null else director.current_seed
	var desired_stage: String = stage_id_override if not stage_id_override.is_empty() else fx_stage
	target_scene.locked_seed = next_seed
	target_scene.overrides["lockedSeed"] = next_seed
	director.sandbox_overrides = overrides
	director.auto_loop_rounds = false
	director.wheel3d_overrides.clear()
	director.load_scene(target_scene)
	if not desired_stage.is_empty() and director.active_scene != null and director.active_scene.stage_id != desired_stage:
		director.set_scene_combo({"stageId": desired_stage})
		director.reset_round(next_seed)
	if not extra_w3d.is_empty():
		director.set_wheel3d_overrides(extra_w3d)
	director.is_paused = false
	on_world_rebuilt()


func set_knob(key: String, value: Variant) -> bool:
	if director == null:
		return false
	match key:
		"base_scene":
			var target := _resolve_scene_data(str(value))
			if target != null:
				target = SceneLoader.clone_scene(target)
				target.auto_variety = false
				target.locked_seed = director.current_seed
				active_base_scene_id = target.id
				director.sandbox_overrides = overrides
				director.load_scene(target)
				on_world_rebuilt()
				return true
			return false
		"stage_id":
			director.set_scene_combo({"stageId": str(value)})
			on_world_rebuilt()
			return true
		"event_id":
			director.set_scene_combo({"eventId": str(value)})
			on_world_rebuilt()
			return true
		"track_style_id":
			director.set_scene_combo({"trackStyleId": str(value)})
			on_world_rebuilt()
			return true
		"track_type_id":
			director.set_scene_combo({"trackId": str(value)})
			on_world_rebuilt()
			return true
		"finale_id":
			director.set_scene_combo({"finaleId": str(value)})
			on_world_rebuilt()
			return true
		"lighting_mode":
			director.set_lighting_mode(str(value))
			return false
		"respawn_style":
			director.set_respawn_style(str(value))
			return false
		"track_source":
			overrides.track_source = str(value).strip_edges().to_lower()
			reset_world()
			return true
		"closed_loop_override":
			overrides.closed_loop_override = clampi(int(value), -1, 1)
			reset_world()
			return true
		"closed_loop":
			overrides.closed_loop_override = 1 if bool(value) else 0
			reset_world()
			return true
		"track_width":
			var tw: float = float(value)
			overrides.track_width = 0.0 if tw <= 0.0 else clampf(tw, 3.5, 14.0)
			reset_world()
			return true
		"length_m":
			var lm: float = float(value)
			overrides.length_m = 0.0 if lm <= 0.0 else clampf(lm, 240.0, 1200.0)
			reset_world()
			return true
		"roster_preset":
			overrides.roster_preset = str(value).strip_edges().to_lower()
			reset_world()
			return true
		"start_speed":
			var ss: float = float(value)
			overrides.start_speed = -1.0 if ss < 0.0 else clampf(ss, 0.0, 30.0)
			reset_world()
			return true
		"oob_mode":
			overrides.oob_mode = str(value).strip_edges().to_lower()
			reset_world()
			return true
		"hazards_override":
			overrides.hazards_override = clampi(int(value), -1, 1)
			reset_world()
			return true
		"time_scale":
			director.lab_time_scale = clampf(float(value), 0.1, 2.5)
			return false
		_:
			director.set_wheel3d_overrides({key: value})
			log_buffer.record_event(director.race_time, "param", {"key": key, "value": value})
			return false


func reset_world() -> void:
	if director == null:
		return
	director.sandbox_overrides = overrides
	director.reset_round(director.current_seed)
	on_world_rebuilt()


func reroll_seed() -> void:
	if director == null:
		return
	var rng := DeterministicRng.new(director.current_seed * 1664525 + 1013904223 + int(director.race_time * 1000.0))
	var next_seed: int = rng.next_int(1, 999999)
	director.sandbox_overrides = overrides
	director.reset_round(next_seed)
	on_world_rebuilt()


func reset_tuning() -> void:
	if director == null:
		return
	director.clear_wheel3d_overrides()
	log_buffer.record_event(director.race_time, "reset_tuning", {})


func on_world_rebuilt() -> void:
	_cam_initialized = false
	telemetry.reset()
	if director != null:
		telemetry.sample(director, 0.0)
		log_buffer.reset(active_fixture_id, director.current_seed, build_snapshot_payload())


func step_visual_frame(frame_dt: float, aspect: float = 16.0 / 9.0) -> CameraModes.CameraPose:
	if director == null:
		return _pose_out
	var pose: CameraModes.CameraPose = director.step(frame_dt, aspect)
	if not director.is_paused:
		telemetry.sample(director, frame_dt)
		var hits: int = director.sim_v2.physics.total_car_contacts if (director.sim_v2 != null and director.sim_v2.physics != null) else 0
		log_buffer.record_step(director.racers, director.race_time, frame_dt, hits)
	if is_inspector_camera():
		return _compute_inspector_pose(frame_dt)
	return pose


func step_fixed_ticks(ticks: int, aspect: float = 16.0 / 9.0) -> int:
	if director == null or ticks <= 0:
		return 0
	director.is_paused = true
	var ran: int = director.step_fixed_ticks(ticks, aspect)
	if ran > 0:
		telemetry.sample(director, float(ran) * director.fixed_step.fixed_dt)
		var hits: int = director.sim_v2.physics.total_car_contacts if (director.sim_v2 != null and director.sim_v2.physics != null) else 0
		log_buffer.record_step(director.racers, director.race_time, float(ran) * director.fixed_step.fixed_dt, hits)
	return ran


func run_headless(duration_sec: float, tick_dt: float = FixedStep.FIXED_STEP_DT) -> Dictionary:
	if director == null:
		return {}
	director.set_physics_hz(1.0 / maxf(0.001, tick_dt))
	var ticks: int = maxi(1, int(round(duration_sec / maxf(0.001, tick_dt))))
	for _i in range(ticks):
		director.step_fixed_ticks(1)
		telemetry.sample(director, tick_dt)
	return telemetry.summarize(director, active_fixture_id)


func set_camera_mode(mode: String) -> void:
	var clean := mode.strip_edges().to_lower()
	camera_mode = clean
	if is_inspector_camera():
		var base_fwd: Vector3 = _get_reference_heading()
		var back_dir := Vector3(-base_fwd.x, 0.0, -base_fwd.z)
		back_dir = back_dir.normalized() if back_dir.length_squared() > 1e-5 else Vector3(0.0, 0.0, 1.0)
		var back_yaw: float = atan2(back_dir.x, back_dir.z)
		match clean:
			"side":
				cam_yaw = back_yaw + PI * 0.5
				cam_pitch = 0.24
				cam_distance = 12.5
			"top":
				cam_yaw = back_yaw
				cam_pitch = 1.38
				cam_distance = 22.0
			_:
				cam_yaw = back_yaw + 0.14
				cam_pitch = 0.34
				cam_distance = 12.0
		_cam_initialized = false
		return

	if director != null:
		director.set_camera_mode(_lab_cam_to_host_cam(clean))


func orbit_by(dx: float, dy: float) -> void:
	if not is_inspector_camera():
		set_camera_mode("orbit")
	cam_yaw -= dx * ORBIT_SENSITIVITY
	cam_pitch = clampf(cam_pitch + dy * ORBIT_SENSITIVITY, MIN_CAM_PITCH, MAX_CAM_PITCH)


func zoom_by(wheel_steps: float) -> void:
	if not is_inspector_camera():
		set_camera_mode("orbit")
	cam_distance = clampf(cam_distance * pow(0.88, wheel_steps), MIN_CAM_DIST, MAX_CAM_DIST)


func focus_racer_id(rid: String) -> void:
	var clean := rid.strip_edges()
	if clean.is_empty() or clean == locked_racer_id:
		locked_racer_id = ""
		if director != null:
			director.clear_focused_racer()
		return
	locked_racer_id = clean
	if director != null:
		director.set_focused_racer(clean)


func pick_racer_at_ray(ray_origin: Vector3, ray_dir: Vector3) -> String:
	if director == null or director.racers.is_empty():
		return ""
	var dir := Vec3Math.safe_normalize(ray_dir, Vector3.FORWARD)
	var car_scale: float = TrackGeometry.car_scale_for_width(director.course.car_width_meters) if director.course != null else 1.0
	var hit_radius: float = maxf(2.0, 2.25 * car_scale)
	var best_id: String = ""
	var best_t: float = INF
	for i in range(director.racers.size()):
		var r := director.racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var center: Vector3 = r.pos + r.up * (0.45 * car_scale)
		var to_center: Vector3 = center - ray_origin
		var proj: float = to_center.dot(dir)
		if proj < 0.0:
			continue
		var closest: Vector3 = ray_origin + dir * proj
		if closest.distance_squared_to(center) <= hit_radius * hit_radius and proj < best_t:
			best_t = proj
			best_id = r.id
	return best_id


func get_camera_target_label() -> String:
	if not locked_racer_id.is_empty() and director != null:
		for r in director.racers:
			if r != null and r.id == locked_racer_id:
				if r.customization != null and not r.customization.name.is_empty():
					return r.customization.name
				return r.id
	if is_inspector_camera():
		return "Pack Mid"
	var shot_id: String = director.camera_director.action_shot_id if (director != null and director.camera_director != null) else ""
	return shot_id if not shot_id.is_empty() else camera_mode


func get_world_and_tuning_knobs() -> Array[Dictionary]:
	var cat: SceneCatalogLoader.SceneCatalogData = director.scene_catalog if director != null else SceneCatalogLoader.load_catalog()
	var builtins: Array = director.builtin_catalog.builtin_scenes if (director != null and director.builtin_catalog != null) else SceneLoader.load_builtin_scenes()
	var out: Array[Dictionary] = LabPresets.describe_world_knobs(cat, builtins)
	for k in Wheel3DConfig.describe_knobs():
		out.append(k)
	return out


func get_current_knob_values() -> Dictionary:
	var out: Dictionary = {}
	if director != null and director.active_scene != null:
		var sc := director.active_scene
		out["base_scene"] = active_base_scene_id if not active_base_scene_id.is_empty() else sc.id
		out["stage_id"] = sc.stage_id
		out["event_id"] = sc.event_id
		out["track_style_id"] = sc.track_style_id
		out["track_type_id"] = sc.track_type_id
		out["finale_id"] = sc.finale_id
		out["lighting_mode"] = sc.lighting_mode
		out["respawn_style"] = director.respawn_style
	out["track_source"] = overrides.track_source
	out["closed_loop_override"] = str(overrides.closed_loop_override)
	out["track_width"] = overrides.track_width
	out["length_m"] = overrides.length_m
	out["roster_preset"] = overrides.roster_preset
	out["start_speed"] = overrides.start_speed
	out["oob_mode"] = overrides.oob_mode
	out["hazards_override"] = str(overrides.hazards_override)
	if director != null:
		var w3d := director.get_wheel3d_config().to_dict()
		for k in w3d.keys():
			out[k] = w3d[k]
	return out


func build_snapshot_payload() -> Dictionary:
	var sc := director.active_scene if director != null else null
	return {
		"format": "playhouse-lab-preset-v2",
		"timestamp": Time.get_datetime_string_from_system(true),
		"fixture": active_fixture_id,
		"scene": sc.id if sc != null else "",
		"stage": sc.stage_id if sc != null else "",
		"seed": director.current_seed if director != null else 42,
		"camera": camera_mode,
		"overrides": overrides.to_dict(),
		"wheel3d": director.wheel3d_overrides.duplicate(true) if director != null else {},
	}


func import_snapshot_payload(payload: Dictionary) -> bool:
	if director == null or payload == null or payload.is_empty():
		return false
	var fx_id: String = LabPresets.normalize_fixture_id(str(payload.get("fixture", payload.get("scenario", active_fixture_id))))
	var seed_val: int = int(payload.get("seed", director.current_seed))
	var scene_id: String = str(payload.get("scene", ""))
	var stage_id: String = str(payload.get("stage", ""))
	var extra: Dictionary = {}
	var raw_ov: Variant = payload.get("overrides", {})
	if raw_ov is Dictionary:
		for k in (raw_ov as Dictionary).keys():
			extra[String(k)] = (raw_ov as Dictionary)[k]
	var raw_w3d: Variant = payload.get("wheel3d", {})
	if raw_w3d is Dictionary:
		for k in (raw_w3d as Dictionary).keys():
			extra[String(k)] = (raw_w3d as Dictionary)[k]
	var raw_params: Variant = payload.get("params", {})
	if raw_params is Dictionary:
		for k in (raw_params as Dictionary).keys():
			extra[String(k)] = (raw_params as Dictionary)[k]
	apply_fixture(fx_id, seed_val, extra, scene_id, stage_id)
	var cam_val: String = str(payload.get("camera", ""))
	if not cam_val.is_empty():
		set_camera_mode(cam_val)
	return true


func build_repro_cli() -> String:
	var parts: PackedStringArray = PackedStringArray([
		"./scripts/gis-godot.sh lab",
		"--fixture %s" % active_fixture_id,
		"--seed %d" % (director.current_seed if director != null else 42),
	])
	if director != null and director.active_scene != null and not director.active_scene.id.is_empty():
		parts.append("--scene %s" % director.active_scene.id)
	if overrides.track_source != "scene":
		parts.append("--track %s" % overrides.track_source)
	if overrides.closed_loop_override >= 0:
		parts.append("--param closed_loop=%s" % ("true" if overrides.closed_loop_override == 1 else "false"))
	if overrides.track_width > 0.0:
		parts.append("--param track_width=%.1f" % overrides.track_width)
	if overrides.length_m > 0.0:
		parts.append("--param length_m=%.0f" % overrides.length_m)
	if overrides.roster_preset != "scene":
		parts.append("--param roster=%s" % overrides.roster_preset)
	if overrides.start_speed >= 0.0:
		parts.append("--param start_speed=%.1f" % overrides.start_speed)
	if overrides.oob_mode != "inherit":
		parts.append("--param oob_mode=%s" % overrides.oob_mode)
	if director != null:
		for k in director.wheel3d_overrides.keys():
			parts.append("--param %s=%s" % [String(k), str(director.wheel3d_overrides[k])])
	return " ".join(parts)


func build_repro_web_query() -> String:
	var parts: PackedStringArray = PackedStringArray([
		"lab=1",
		"fixture=%s" % active_fixture_id.uri_encode(),
		"seed=%d" % (director.current_seed if director != null else 42),
	])
	if director != null and director.active_scene != null and not director.active_scene.id.is_empty():
		parts.append("scene=%s" % director.active_scene.id.uri_encode())
	if overrides.track_source != "scene":
		parts.append("track=%s" % overrides.track_source.uri_encode())
	if camera_mode != "host-auto":
		parts.append("cam=%s" % camera_mode.uri_encode())
	if overrides.closed_loop_override >= 0:
		parts.append("param=%s" % ("closed_loop=%s" % ("true" if overrides.closed_loop_override == 1 else "false")).uri_encode())
	if overrides.track_width > 0.0:
		parts.append("param=%s" % ("track_width=%.1f" % overrides.track_width).uri_encode())
	if overrides.length_m > 0.0:
		parts.append("param=%s" % ("length_m=%.0f" % overrides.length_m).uri_encode())
	if overrides.roster_preset != "scene":
		parts.append("param=%s" % ("roster=%s" % overrides.roster_preset).uri_encode())
	if overrides.start_speed >= 0.0:
		parts.append("param=%s" % ("start_speed=%.1f" % overrides.start_speed).uri_encode())
	if overrides.oob_mode != "inherit":
		parts.append("param=%s" % ("oob_mode=%s" % overrides.oob_mode).uri_encode())
	if director != null:
		for k in director.wheel3d_overrides.keys():
			parts.append("param=%s" % ("%s=%s" % [String(k), str(director.wheel3d_overrides[k])]).uri_encode())
	return "?" + "&".join(parts)


func build_log_payload() -> Dictionary:
	var summary := telemetry.summarize(director, active_fixture_id)
	return log_buffer.build_payload(
		active_fixture_id,
		director.current_seed if director != null else 42,
		build_snapshot_payload(),
		summary,
		build_repro_cli()
	)


func should_refresh_hud(delta: float) -> bool:
	_hud_accum += maxf(0.0, delta)
	if _hud_accum >= 0.08:
		_hud_accum = fmod(_hud_accum, 0.08)
		return true
	return false


func get_live_hud() -> Dictionary:
	var fx := LabPresets.get_fixture(active_fixture_id)
	return telemetry.format_live_hud(director, str(fx.get("title", "Lab")))


func _compute_inspector_pose(frame_dt: float) -> CameraModes.CameraPose:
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
	if director == null or director.racers.is_empty():
		return Vector3.ZERO
	if not locked_racer_id.is_empty():
		for r in director.racers:
			if r != null and r.id == locked_racer_id:
				return r.pos
	var sum := Vector3.ZERO
	var count: int = 0
	for r in director.racers:
		if r != null:
			sum += r.pos
			count += 1
	return (sum / float(count)) if count > 0 else Vector3.ZERO


func _get_reference_heading() -> Vector3:
	if director != null and not director.racers.is_empty():
		var r := director.racers[0] as StartingGrid.GridRacerState
		if r != null:
			var flat := Vector3(r.forward.x, 0.0, r.forward.z)
			if flat.length_squared() > 1e-5:
				return flat.normalized()
	return Vector3.FORWARD


func _resolve_scene_data(scene_id: String) -> SceneTypes.SceneData:
	var clean := scene_id.strip_edges()
	if clean.is_empty():
		if director != null and director.active_scene != null:
			return director.active_scene
		return SceneLoader.get_default_factory_scene(director.scene_catalog if director != null else null)
	var builtins: Array = director.builtin_catalog.builtin_scenes if (director != null and director.builtin_catalog != null) else SceneLoader.load_builtin_scenes()
	for sc in builtins:
		if sc != null and sc.id == clean:
			return SceneLoader.resolve_scene(sc, director.scene_catalog if director != null else null)
	return null


static func _lab_cam_to_host_cam(lab_cam: String) -> String:
	match lab_cam:
		"host-diorama", "diorama":
			return "diorama"
		"host-top", "top_down":
			return "top_down"
		"host-chase", "host-follow", "chase":
			return "chase"
		"host-onboard", "onboard":
			return "onboard"
		_:
			return "auto"


static func _host_cam_to_lab_cam(host_cam: String) -> String:
	match host_cam:
		"diorama":
			return "host-diorama"
		"top_down":
			return "host-top"
		"chase":
			return "host-chase"
		"onboard":
			return "host-onboard"
		_:
			return "host-auto"
