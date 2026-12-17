class_name ShowDirector extends RefCounted
## Top-level TV show lifecycle director coordinating active ShowPresetData, TrackCourseData,
## racers, 120 Hz FixedStep physics, CameraDirector/CameraModes, RunModeRegistry,
## FinishRegistry, and RemoteReceiver commands.

signal preset_loaded(preset: PresetTypes.ShowPresetData)
signal course_built(course: SimTypes.TrackCourseData, racers: Array)
signal round_finished(snapshot: SimTypes.RaceSnapshotData)
signal pause_changed(is_paused: bool)
signal lighting_changed(lighting_mode: String)
signal siren_changed(siren_mode: String, emergency_lights_enabled: bool)
signal camera_mode_changed(camera_mode: String)
signal siren_pulsed(duration_sec: float)
signal variety_changed(enabled: bool)
signal sound_pack_changed(sound_pack: String)
signal quality_mode_changed(quality_mode: String)
signal drive_mode_changed(drive_mode: String)
signal drive_camera_mode_changed(drive_camera_mode: String)
signal visuals_changed(physics_config: PresetTypes.PhysicsConfigData, lighting_mode: String)
signal player_car_changed(car: SimTypes.CarCustomizationData)
signal pack_nudged(kind: String)
signal endless_chunks_changed()
signal fanfare_requested(is_victory: bool)
signal confetti_requested(world_pos: Vector3)
signal remote_state_updated(room_state: PresetTypes.RemoteRoomStateData)

var builtin_catalog: PresetLoader.BuiltinCatalog = null
var active_preset: PresetTypes.ShowPresetData = null
var course: SimTypes.TrackCourseData = null
var racers: Array[SimTypes.RacerStateData] = []
var sorted_racers: Array[SimTypes.RacerStateData] = []

var fixed_step: FixedStep = FixedStep.new()
var sim_step: SimulationStep = SimulationStep.new()
var camera_director: CameraDirector = CameraDirector.new()
var camera_modes: CameraModes = CameraModes.new()
var camera_pose: CameraModes.CameraPose = CameraModes.CameraPose.new()

var run_mode_registry: RunModeRegistry = RunModeRegistry.new()
var finish_registry: FinishRegistry = FinishRegistry.new()
var remote_receiver: RemoteReceiver = null

var is_paused: bool = false
var auto_loop_rounds: bool = true
var round_index: int = 0
var endless_stage: int = 1
var current_seed: int = 104729
var race_time: float = 0.0
var tv_director_clock: float = 0.0
var siren_pulse_timer: float = 0.0
var quality_mode: String = DomainTypes.DEFAULT_QUALITY_MODE
var drive_mode: String = DomainTypes.DEFAULT_DRIVE_MODE
var drive_camera_mode: String = DomainTypes.DEFAULT_DRIVE_CAMERA_MODE
var use_drive_camera: bool = true
var player_car: SimTypes.CarCustomizationData = null
var last_race_snapshot: SimTypes.RaceSnapshotData = null

var _pointer_orbit_angle: float = 0.0
var _pointer_zoom_offset: float = 0.0
var _max_active_cars: int = 16

var _run_mode_handler: RunModeRegistry.RunModeHandler = null
var _finish_handler: FinishRegistry.FinishHandler = null
var _rng: DeterministicRng = DeterministicRng.new(7331)
var _grid_rng: DeterministicRng = DeterministicRng.new(104729)

## Pre-allocated hot-loop contexts (zero per-frame heap allocations).
var _sub_step_params: SimulationStep.SubStepParams = SimulationStep.SubStepParams.new()
var _cam_ctx: CameraModes.CameraFrameContext = CameraModes.CameraFrameContext.new()
var _cam_interp: CameraDirector.PoseInterpContext = CameraDirector.PoseInterpContext.new()
var _run_mode_ctx: RunModeRegistry.RunModeContext = RunModeRegistry.RunModeContext.new()
var _finish_ctx: FinishRegistry.FinishContext = FinishRegistry.FinishContext.new()
var _room_state_scratch: PresetTypes.RemoteRoomStateData = PresetTypes.RemoteRoomStateData.new()
var _manual_input: SimTypes.ControlInputData = SimTypes.ControlInputData.new()
var _command_handlers: Dictionary[String, Callable] = {}


func _init(p_seed: int = 7331) -> void:
	_rng = DeterministicRng.new(p_seed)
	_command_handlers = {
		"load-preset": Callable(self, &"_cmd_load_preset"),
		"next-show": Callable(self, &"_cmd_next_show"),
		"toggle-play": Callable(self, &"_cmd_toggle_play"),
		"shuffle-track": Callable(self, &"_cmd_shuffle_track"),
		"set-camera": Callable(self, &"_cmd_set_camera"),
		"set-siren": Callable(self, &"_cmd_set_siren"),
		"set-speed": Callable(self, &"_cmd_set_speed"),
		"set-lighting": Callable(self, &"_cmd_set_lighting"),
		"toggle-variety": Callable(self, &"_cmd_toggle_variety"),
		"pulse-siren": Callable(self, &"_cmd_pulse_siren"),
		"set-sound-pack": Callable(self, &"_cmd_set_sound_pack"),
		"set-quality": Callable(self, &"_cmd_set_quality"),
	}


func initialize(
	initial_preset: PresetTypes.ShowPresetData = null,
	p_remote_receiver: RemoteReceiver = null
) -> void:
	builtin_catalog = PresetLoader.load_catalog()
	attach_remote_receiver(p_remote_receiver)

	var start_preset: PresetTypes.ShowPresetData
	if initial_preset != null:
		start_preset = PresetLoader.sanitize_preset(initial_preset, builtin_catalog.factory_preset)
	elif not builtin_catalog.builtin_presets.is_empty():
		start_preset = PresetLoader.clone_preset(builtin_catalog.builtin_presets[0])
	else:
		start_preset = PresetLoader.clone_preset(builtin_catalog.factory_preset)

	load_preset(start_preset)
	if remote_receiver != null:
		remote_receiver.start(get_remote_room_state())


func attach_remote_receiver(p_remote_receiver: RemoteReceiver) -> void:
	if remote_receiver != null and remote_receiver.command_received.is_connected(_on_remote_command):
		remote_receiver.command_received.disconnect(_on_remote_command)
	remote_receiver = p_remote_receiver
	if remote_receiver != null:
		remote_receiver.command_received.connect(_on_remote_command)


func load_preset(preset_or_dict: Variant) -> void:
	var fallback := builtin_catalog.factory_preset if builtin_catalog != null else PresetLoader.get_default_factory_preset()
	if preset_or_dict is PresetTypes.ShowPresetData:
		active_preset = PresetLoader.sanitize_preset(preset_or_dict as PresetTypes.ShowPresetData, fallback)
	elif preset_or_dict is Dictionary:
		active_preset = PresetLoader.from_dict_sanitized(preset_or_dict as Dictionary, fallback)
	else:
		active_preset = PresetLoader.clone_preset(fallback)

	preset_loaded.emit(active_preset)
	lighting_changed.emit(active_preset.lighting_mode)
	siren_changed.emit(active_preset.siren_mode, active_preset.emergency_lights_enabled)
	camera_mode_changed.emit(active_preset.camera_mode)
	variety_changed.emit(active_preset.auto_variety)
	sound_pack_changed.emit(active_preset.sound_pack)

	reset_round()
	_publish_remote_state()


func reset_round(new_seed: Variant = null) -> void:
	if active_preset == null:
		active_preset = PresetLoader.get_default_factory_preset()

	if new_seed != null:
		current_seed = int(new_seed)
	elif active_preset.locked_seed != null:
		current_seed = int(active_preset.locked_seed)
	else:
		current_seed = _rng.next_int(1, 0x7FFFFFFF)

	course = TrackGenerator.resolve_course(
		active_preset.track_style_id,
		"random",
		current_seed,
		endless_stage,
		active_preset.physics.track_lanes,
		active_preset.custom_track
	)

	_grid_rng.set_state(current_seed)
	racers = StartingGrid.build_starting_grid(course, active_preset, _grid_rng, player_car, _max_active_cars)

	_run_mode_handler = run_mode_registry.get_handler_for_preset(active_preset)
	_run_mode_handler.prepare_grid(racers)
	_finish_handler = finish_registry.get_handler_for_preset(active_preset, course)

	_rebuild_sorted_and_interp_buffers()

	fixed_step.reset()
	sim_step.ensure_capacity(racers.size())
	sim_step.clear_events(racers.size())
	FixedStep.capture_racer_poses_into(racers, fixed_step.prev_poses_buf)
	_cam_interp.prev_poses = fixed_step.prev_poses_buf.data
	_cam_interp.interp_alpha = 1.0

	camera_director.reset()
	_run_mode_ctx.reset_round_timers()
	_run_mode_ctx.racers = racers
	_finish_ctx.reset_round_state()
	_finish_ctx.course = course
	_finish_ctx.racers = racers
	_finish_ctx.is_show_mode = _run_mode_handler.is_show_mode()
	_finish_ctx.endless_stage = endless_stage

	race_time = 0.0
	last_race_snapshot = null

	_sync_sub_step_params()
	_update_camera_frame(0.0, 16.0 / 9.0)
	course_built.emit(course, racers)


func shuffle_track() -> void:
	if active_preset == null:
		return
	active_preset.locked_seed = null
	endless_stage += 1
	round_index += 1
	reset_round(_rng.next_int(1, 0x7FFFFFFF))
	_publish_remote_state()


func next_show() -> void:
	if builtin_catalog == null:
		builtin_catalog = PresetLoader.load_catalog()
	if active_preset == null:
		active_preset = PresetLoader.clone_preset(builtin_catalog.factory_preset)

	round_index += 1
	endless_stage += 1

	var pool := builtin_catalog.builtin_presets
	var next_preset: PresetTypes.ShowPresetData
	if active_preset.auto_variety:
		next_preset = PresetLoader.pick_next_variety_show(active_preset, pool, round_index, _rng)
	else:
		next_preset = _pick_sequential_show(active_preset, pool)

	load_preset(next_preset)


func pause() -> void:
	if is_paused:
		return
	is_paused = true
	pause_changed.emit(true)
	_publish_remote_state()


func resume() -> void:
	if not is_paused:
		return
	is_paused = false
	pause_changed.emit(false)
	_publish_remote_state()


func toggle_play() -> bool:
	if is_paused:
		resume()
	else:
		pause()
	return is_paused


func set_camera_mode(mode: String) -> void:
	if active_preset == null or not (mode in DomainTypes.CAMERA_MODES):
		return
	if active_preset.camera_mode == mode:
		return
	active_preset.camera_mode = mode
	camera_mode_changed.emit(mode)
	_publish_remote_state()


func set_siren_mode(mode: String, lights_enabled: Variant = null) -> void:
	if active_preset == null:
		return
	var changed := false
	if mode in DomainTypes.SIREN_MODES and active_preset.siren_mode != mode:
		active_preset.siren_mode = mode
		changed = true
	if lights_enabled is bool and active_preset.emergency_lights_enabled != bool(lights_enabled):
		active_preset.emergency_lights_enabled = bool(lights_enabled)
		changed = true
	if changed:
		siren_changed.emit(active_preset.siren_mode, active_preset.emergency_lights_enabled)
		_publish_remote_state()


func set_sim_speed(speed: float) -> void:
	if active_preset == null or not is_finite(speed):
		return
	var clamped := clampf(speed, 0.35, 1.4)
	active_preset.sim_speed = clamped
	active_preset.physics.sim_speed = clamped
	_publish_remote_state()


func set_lighting_mode(mode: String) -> void:
	if active_preset == null or not (mode in DomainTypes.LIGHTING_MODES):
		return
	if active_preset.lighting_mode == mode:
		return
	active_preset.lighting_mode = mode
	active_preset.physics.lighting_mode = mode
	lighting_changed.emit(mode)
	_publish_remote_state()


func set_auto_variety(enabled: bool) -> void:
	if active_preset == null or active_preset.auto_variety == enabled:
		return
	active_preset.auto_variety = enabled
	variety_changed.emit(enabled)
	_publish_remote_state()


func set_sound_pack(pack_id: String) -> void:
	if active_preset == null:
		return
	var normalized := pack_id.strip_edges()
	if not (normalized in DomainTypes.SOUND_PACK_IDS):
		return
	if active_preset.sound_pack == normalized:
		return
	active_preset.sound_pack = normalized
	sound_pack_changed.emit(normalized)
	_publish_remote_state()


func cycle_sound_pack() -> String:
	var cur := active_preset.sound_pack if active_preset != null else DomainTypes.DEFAULT_SOUND_PACK_ID
	var idx := DomainTypes.SOUND_PACK_IDS.find(cur)
	var next_idx := (idx + 1) % DomainTypes.SOUND_PACK_IDS.size()
	var next_pack := DomainTypes.SOUND_PACK_IDS[next_idx]
	set_sound_pack(next_pack)
	return next_pack


func set_quality_mode(raw_mode: String) -> String:
	var canonical := TvPerfScaler.normalize_quality_mode(raw_mode)
	if canonical.is_empty():
		return quality_mode
	if quality_mode == canonical:
		return quality_mode
	quality_mode = canonical
	quality_mode_changed.emit(quality_mode)
	_publish_remote_state()
	return quality_mode


func set_drive_mode(raw_mode: String) -> String:
	var canonical := raw_mode.strip_edges().to_lower()
	if not (canonical in DomainTypes.DRIVE_MODES):
		return drive_mode
	if drive_mode == canonical:
		return drive_mode
	drive_mode = canonical
	_manual_input.reset_inputs()
	_manual_input.drive_mode = drive_mode
	drive_mode_changed.emit(drive_mode)
	return drive_mode


func is_manual_driving() -> bool:
	return drive_mode == "simple" or drive_mode == "expert"


func toggle_manual_drive() -> String:
	return set_drive_mode("auto" if is_manual_driving() else "simple")


func set_drive_camera_mode(raw_mode: String) -> String:
	var canonical := raw_mode.strip_edges().to_lower()
	if not (canonical in DomainTypes.DRIVE_CAMERA_MODES):
		return drive_camera_mode
	if drive_camera_mode == canonical:
		return drive_camera_mode
	drive_camera_mode = canonical
	drive_camera_mode_changed.emit(drive_camera_mode)
	return drive_camera_mode


func cycle_drive_camera_mode() -> String:
	var idx := DomainTypes.DRIVE_CAMERA_MODES.find(drive_camera_mode)
	var next_idx := (idx + 1) % DomainTypes.DRIVE_CAMERA_MODES.size()
	return set_drive_camera_mode(DomainTypes.DRIVE_CAMERA_MODES[next_idx])


func get_effective_camera_mode() -> String:
	if use_drive_camera and is_manual_driving():
		return "hood" if drive_camera_mode == "hood" else "chase"
	return active_preset.camera_mode if active_preset != null else "tv"


func get_effective_chase_variant() -> String:
	if use_drive_camera and is_manual_driving():
		if drive_camera_mode == "chase-far":
			return "far"
		if drive_camera_mode == "chase-close":
			return "close"
	return ""


func set_manual_input(
	steer: float,
	throttle: float = 0.0,
	brake: bool = false,
	air_pitch: float = 0.0
) -> void:
	_manual_input.drive_mode = drive_mode
	_manual_input.tuck = false
	if drive_mode == "auto":
		_manual_input.reset_inputs()
		return
	_manual_input.steer = clampf(steer, -1.0, 1.0) if is_finite(steer) else 0.0
	if drive_mode == "expert":
		_manual_input.throttle = clampf(throttle, 0.0, 1.0) if is_finite(throttle) else 0.0
		_manual_input.brake = brake
		_manual_input.air_pitch = clampf(air_pitch, -1.0, 1.0) if is_finite(air_pitch) else 0.0
	else:
		_manual_input.throttle = 0.0
		_manual_input.brake = false
		_manual_input.air_pitch = 0.0


func clear_manual_input() -> void:
	_manual_input.reset_inputs()
	_manual_input.drive_mode = drive_mode


func get_manual_input() -> SimTypes.ControlInputData:
	return _manual_input


func pulse_siren(duration_sec: float = 2.5) -> void:
	siren_pulse_timer = maxf(siren_pulse_timer, duration_sec)
	siren_pulsed.emit(duration_sec)


func is_siren_pulse_active() -> bool:
	return siren_pulse_timer > 0.0


func set_physics_config(raw_phys: Dictionary) -> bool:
	if active_preset == null or raw_phys.is_empty():
		return false
	var sanitized := PresetLoader._sanitize_physics(
		raw_phys,
		active_preset.physics,
		active_preset.sim_speed,
		active_preset.lighting_mode
	)
	active_preset.physics = sanitized
	visuals_changed.emit(active_preset.physics, active_preset.lighting_mode)
	return true


func set_player_car(car_or_dict: Variant) -> bool:
	if car_or_dict == null:
		player_car = null
		player_car_changed.emit(null)
		return true

	var next_car: SimTypes.CarCustomizationData = null
	if car_or_dict is SimTypes.CarCustomizationData:
		next_car = CarPresets.clone_customization(car_or_dict as SimTypes.CarCustomizationData)
	elif car_or_dict is Dictionary:
		next_car = _sanitize_player_car_dict(car_or_dict as Dictionary)
	else:
		return false

	player_car = next_car
	for r in racers:
		if r != null and r.is_player:
			r.customization = CarPresets.clone_customization(next_car)
			r.name = next_car.name
			r.spec = CarSpec.derive_car_physics_spec(
				r.customization,
				active_preset.physics if active_preset != null else null
			)
			break
	player_car_changed.emit(player_car)
	return true


func nudge_pack(kind: String) -> bool:
	var clean := kind.strip_edges().to_lower()
	if clean != "drop" and clean != "rail-kick" and clean != "speed-pulse":
		return false
	if racers.is_empty():
		return false

	var half_w: float = course.track_half_width if course != null else 3.5
	var nudged_any: bool = false
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null or r.waiting_to_start or r.hidden_for_respawn or r.in_ocean or r.finished:
			continue
		nudged_any = true
		if clean == "drop":
			r.normal_offset = maxf(r.normal_offset, 0.25) + 0.35
			r.normal_vel = maxf(r.normal_vel, 0.0) + 7.2
			r.airborne = true
			r.pitch_vel += 0.55 if (i % 2 == 0) else -0.45
			r.roll_vel += 0.9 if (i % 2 == 0) else -0.9
		elif clean == "rail-kick":
			var dir: float = 1.0 if (i % 2 == 0) else -1.0
			if absf(r.lateral) > half_w * 0.5:
				dir = -signf(r.lateral)
			r.lateral_vel += dir * 6.8
			r.yaw_vel += dir * 1.15
			r.roll_vel -= dir * 1.4
		elif clean == "speed-pulse":
			r.speed = clampf(r.speed + 11.5, 16.0, 58.0)
			r.kinetic_charge = minf(1.0, r.kinetic_charge + 0.4)
			r.just_boosted = true

	if nudged_any:
		pack_nudged.emit(clean)
	return nudged_any


func set_camera_pointer(orbit_angle: float, zoom_offset: float) -> void:
	if is_finite(orbit_angle):
		_pointer_orbit_angle = clampf(orbit_angle, -12.56637, 12.56637)
	if is_finite(zoom_offset):
		_pointer_zoom_offset = clampf(zoom_offset, -12.0, 18.0)


func get_camera_pointer_orbit() -> float:
	return _pointer_orbit_angle


func get_camera_pointer_zoom() -> float:
	return _pointer_zoom_offset


static func _sanitize_player_car_dict(d: Dictionary) -> SimTypes.CarCustomizationData:
	var base := CarPresets.default_player_car()
	var out := CarPresets.clone_customization(base)
	out.name = PresetLoader._to_clean_string(d.get("name", out.name), out.name, 32)
	if out.name.is_empty():
		out.name = base.name
	var raw_chassis: Variant = d.get("chassis", out.chassis)
	if raw_chassis is String and str(raw_chassis) in DomainTypes.CHASSIS_IDS:
		out.chassis = str(raw_chassis)
	out.paint_hex = PresetLoader._sanitize_hex(d.get("paintHex", d.get("paint_hex", out.paint_hex)), out.paint_hex)
	out.accent_hex = PresetLoader._sanitize_hex(d.get("accentHex", d.get("accent_hex", out.accent_hex)), out.accent_hex)
	var raw_livery: Variant = d.get("livery", out.livery)
	if raw_livery is String and str(raw_livery) in DomainTypes.LIVERY_IDS:
		out.livery = str(raw_livery)
	var raw_wheels: Variant = d.get("wheels", out.wheels)
	if raw_wheels is String and str(raw_wheels) in CarPresets.WHEEL_IDS:
		out.wheels = str(raw_wheels)
	out.window_tint_hex = PresetLoader._sanitize_hex(
		d.get("windowTintHex", d.get("window_tint_hex", out.window_tint_hex)),
		out.window_tint_hex
	)
	out.has_sunroof = PresetLoader._to_bool(d.get("hasSunroof", d.get("has_sunroof", out.has_sunroof)), out.has_sunroof)
	out.weight_bias = PresetLoader._to_float(d.get("weightBias", d.get("weight_bias", out.weight_bias)), out.weight_bias, 0.0, 1.0)
	out.grip_bias = PresetLoader._to_float(d.get("gripBias", d.get("grip_bias", out.grip_bias)), out.grip_bias, 0.0, 1.0)
	out.downforce_bias = PresetLoader._to_float(d.get("downforceBias", d.get("downforce_bias", out.downforce_bias)), out.downforce_bias, 0.0, 1.0)
	var raw_lb: Variant = d.get("lightbar", out.lightbar)
	if raw_lb is String and str(raw_lb) in DomainTypes.LIGHTBAR_KINDS:
		out.lightbar = str(raw_lb)
	var raw_sk: Variant = d.get("sirenKind", d.get("siren_kind", out.siren_kind))
	if raw_sk is String and str(raw_sk) in DomainTypes.SIREN_KINDS:
		out.siren_kind = str(raw_sk)
	return out


func step(frame_dt: float, aspect: float = 16.0 / 9.0) -> CameraModes.CameraPose:
	var safe_dt := maxf(0.0, frame_dt)
	if remote_receiver != null:
		remote_receiver.step(safe_dt)

	if siren_pulse_timer > 0.0:
		siren_pulse_timer = maxf(0.0, siren_pulse_timer - safe_dt)

	if not is_paused and active_preset != null and course != null:
		_step_active_simulation(safe_dt)

	_sort_racers_in_place()
	_update_camera_frame(safe_dt, aspect)
	return camera_pose


func get_step_events() -> PackedFloat32Array:
	return sim_step.state_buffer.events


func set_max_physics_substeps(max_steps: int) -> void:
	if fixed_step != null:
		fixed_step.set_max_steps_per_frame(max_steps)


func set_physics_hz(hz: float) -> void:
	if fixed_step != null:
		fixed_step.set_physics_hz(hz)


func get_physics_hz() -> float:
	return fixed_step.get_physics_hz() if fixed_step != null else 120.0


func set_max_active_cars(limit: int) -> void:
	_max_active_cars = clampi(limit, 1, 16)


func get_max_active_cars() -> int:
	return _max_active_cars


func set_pose_interpolation_enabled(enabled: bool) -> void:
	if fixed_step != null:
		var was_skipped: bool = fixed_step.skip_pose_capture
		fixed_step.set_pose_interpolation_enabled(enabled)
		if enabled and was_skipped and not racers.is_empty():
			FixedStep.capture_racer_poses_into(racers, fixed_step.prev_poses_buf)


func get_last_sub_steps_run() -> int:
	return fixed_step.last_steps_run


func get_interp_alpha() -> float:
	return fixed_step.last_alpha


func get_prev_poses() -> PackedFloat32Array:
	return fixed_step.prev_poses_buf.data


func get_active_show_car() -> SimTypes.RacerStateData:
	return _run_mode_ctx.active_show_car


func get_race_snapshot() -> SimTypes.RaceSnapshotData:
	if last_race_snapshot != null:
		return last_race_snapshot
	return StartingGrid.compute_standings(racers, course)


func get_remote_room_state(now_ms: int = -1) -> PresetTypes.RemoteRoomStateData:
	var s := _room_state_scratch
	s.room_code = remote_receiver.room_code if remote_receiver != null else ""
	if active_preset != null:
		s.active_preset_name = active_preset.name
		s.active_preset_id = active_preset.id
		s.fleet_id = active_preset.fleet_id
		s.camera_mode = active_preset.camera_mode
		s.siren_mode = active_preset.siren_mode
		s.emergency_lights_enabled = active_preset.emergency_lights_enabled
		s.lighting_mode = active_preset.lighting_mode
		s.sim_speed = active_preset.sim_speed
		s.auto_variety = active_preset.auto_variety
		s.sound_pack = active_preset.sound_pack
	s.graphics_quality = quality_mode
	s.is_paused = is_paused
	var t_ms := now_ms if now_ms >= 0 else FirebaseRestClient.current_epoch_ms()
	s.updated_at = float(t_ms)
	return s


func apply_remote_command(cmd: PresetTypes.RemoteCommandData) -> bool:
	if cmd == null or cmd.type.is_empty():
		return false
	var handler: Callable = _command_handlers.get(cmd.type, Callable())
	if not handler.is_valid():
		return false
	handler.call(cmd)
	return true


func _step_active_simulation(frame_dt: float) -> void:
	var sim_dt := SimulationStep.compute_sim_dt(frame_dt, active_preset.sim_speed)
	_sync_sub_step_params()

	var steps := sim_step.step_fixed(
		fixed_step,
		sim_dt,
		_sub_step_params,
		fixed_step.prev_poses_buf
	)
	race_time += float(steps) * fixed_step.fixed_dt
	tv_director_clock += frame_dt

	_run_mode_ctx.dt = sim_dt
	_run_mode_handler.step_pacing(_run_mode_ctx)

	if course.is_endless_demo:
		_step_endless_stream()

	_finish_ctx.dt = frame_dt
	_finish_ctx.active_show_car = _run_mode_ctx.active_show_car
	_finish_ctx.show_active_index = _run_mode_ctx.show_active_index
	_finish_ctx.is_show_mode = _run_mode_handler.is_show_mode()
	_finish_ctx.endless_stage = endless_stage
	_finish_handler.step_finish(_finish_ctx)

	if _finish_ctx.just_triggered_fanfare:
		fanfare_requested.emit(true)
	if _finish_ctx.just_triggered_confetti and course != null:
		var c := course.splash_zone.center
		confetti_requested.emit(Vector3(c.x, 4.2, c.z))

	if _finish_ctx.should_advance_show_car:
		_run_mode_ctx.show_active_index = mini(
			_run_mode_ctx.show_active_index + 1,
			maxi(0, racers.size() - 1)
		)
		_run_mode_ctx.show_car_elapsed = 0.0
		_run_mode_ctx.show_panning_to_next = true
		_run_mode_ctx.show_pan_elapsed = 0.0

	if _finish_ctx.should_complete_round:
		last_race_snapshot = StartingGrid.compute_standings(racers, course)
		round_finished.emit(last_race_snapshot)
		if auto_loop_rounds:
			if active_preset.auto_variety:
				next_show()
			else:
				endless_stage += 1
				round_index += 1
				reset_round()


func _step_endless_stream() -> void:
	if racers.is_empty():
		return
	var lead_s: float = racers[0].s
	for i in range(1, racers.size()):
		if racers[i].s > lead_s:
			lead_s = racers[i].s
	if lead_s > course.total_length - EndlessStream.STREAM_LOOKAHEAD_M:
		var emitted := EndlessStream.advance_endless_course(course, lead_s)
		var pruned := EndlessStream.get_last_pruned_chunk_ids(course)
		if not emitted.is_empty() or not pruned.is_empty():
			endless_chunks_changed.emit()


func _sync_sub_step_params() -> void:
	_sub_step_params.racers = racers
	_sub_step_params.course = course
	_sub_step_params.physics_config = active_preset.physics
	_manual_input.drive_mode = drive_mode
	_manual_input.tuck = false
	_sub_step_params.manual_drive = _manual_input
	_sub_step_params.auto_pilot = (drive_mode == "auto")
	_sub_step_params.drive_mode = drive_mode
	_sub_step_params.is_demo = false
	_sub_step_params.is_show_mode = _run_mode_handler.is_show_mode() if _run_mode_handler != null else false
	_sub_step_params.show_active_index = _run_mode_ctx.show_active_index
	_sub_step_params.race_time = race_time
	_sub_step_params.show_car_elapsed = _run_mode_ctx.show_car_elapsed


func _update_camera_frame(dt: float, aspect: float) -> void:
	_cam_interp.prev_poses = fixed_step.prev_poses_buf.data
	_cam_interp.interp_alpha = 1.0 if fixed_step.skip_pose_capture else fixed_step.last_alpha

	_cam_ctx.director = camera_director
	_cam_ctx.phase = "playing"
	_cam_ctx.camera_mode = get_effective_camera_mode()
	_cam_ctx.chase_variant = get_effective_chase_variant()
	_cam_ctx.custom_camera = active_preset.custom_camera if active_preset != null else null
	_cam_ctx.course = course
	_cam_ctx.racers = racers
	_cam_ctx.sorted_now = sorted_racers
	_cam_ctx.focus_car = _run_mode_ctx.focus_car
	_cam_ctx.active_show_car = _run_mode_ctx.active_show_car
	_cam_ctx.physics_config = active_preset.physics if active_preset != null else null
	_cam_ctx.tv_director_clock = tv_director_clock
	_cam_ctx.show_panning_to_next = _run_mode_ctx.show_panning_to_next
	_cam_ctx.aspect = aspect
	_cam_ctx.dt = dt
	_cam_ctx.interp = _cam_interp
	_cam_ctx.pointer_orbit_angle = _pointer_orbit_angle
	_cam_ctx.pointer_zoom_offset = _pointer_zoom_offset

	camera_modes.update_camera(_cam_ctx, camera_pose)


func _rebuild_sorted_and_interp_buffers() -> void:
	sorted_racers.resize(racers.size())
	_cam_interp.racer_index_by_id.clear()
	for i in range(racers.size()):
		var r := racers[i]
		sorted_racers[i] = r
		if r != null:
			_cam_interp.racer_index_by_id[r.id] = i
	_sort_racers_in_place()


func _sort_racers_in_place() -> void:
	var n: int = sorted_racers.size()
	for i in range(1, n):
		var key: SimTypes.RacerStateData = sorted_racers[i]
		var j: int = i - 1
		while j >= 0 and _is_ahead(key, sorted_racers[j]):
			sorted_racers[j + 1] = sorted_racers[j]
			j -= 1
		sorted_racers[j + 1] = key


static func _is_ahead(a: SimTypes.RacerStateData, b: SimTypes.RacerStateData) -> bool:
	if a == null:
		return false
	if b == null:
		return true
	if a.finished and b.finished:
		return a.finish_time < b.finish_time
	if a.finished != b.finished:
		return a.finished
	return a.s > b.s


func _pick_sequential_show(
	current: PresetTypes.ShowPresetData,
	pool: Array[PresetTypes.ShowPresetData]
) -> PresetTypes.ShowPresetData:
	if pool.is_empty():
		return PresetLoader.pick_next_variety_show(current, pool, round_index, _rng)
	var idx: int = -1
	for i in range(pool.size()):
		if pool[i] != null and pool[i].id == current.id:
			idx = i
			break
	var next_idx: int = (idx + 1) % pool.size()
	var cloned := PresetLoader.clone_preset(pool[next_idx])
	cloned.auto_variety = false
	if current.siren_mode == "off":
		cloned.siren_mode = "off"
	cloned.emergency_lights_enabled = current.emergency_lights_enabled
	return cloned


func _on_remote_command(cmd: PresetTypes.RemoteCommandData) -> void:
	apply_remote_command(cmd)


func _publish_remote_state() -> void:
	var state := get_remote_room_state()
	remote_state_updated.emit(state)
	if remote_receiver != null:
		remote_receiver.publish_state(state)


func _cmd_load_preset(cmd: PresetTypes.RemoteCommandData) -> void:
	var raw_preset: Variant = cmd.payload.get("preset", null)
	if raw_preset is Dictionary:
		load_preset(raw_preset as Dictionary)


func _cmd_next_show(_cmd: PresetTypes.RemoteCommandData) -> void:
	next_show()


func _cmd_toggle_play(_cmd: PresetTypes.RemoteCommandData) -> void:
	toggle_play()


func _cmd_shuffle_track(_cmd: PresetTypes.RemoteCommandData) -> void:
	shuffle_track()


func _cmd_set_camera(cmd: PresetTypes.RemoteCommandData) -> void:
	var mode_v: Variant = cmd.payload.get("cameraMode", cmd.payload.get("camera_mode", ""))
	if mode_v is String:
		set_camera_mode(mode_v as String)


func _cmd_set_siren(cmd: PresetTypes.RemoteCommandData) -> void:
	var mode_v: Variant = cmd.payload.get("sirenMode", cmd.payload.get("siren_mode", ""))
	var lights_v: Variant = cmd.payload.get("emergencyLightsEnabled", cmd.payload.get("emergency_lights_enabled", null))
	if mode_v is String:
		set_siren_mode(mode_v as String, lights_v)


func _cmd_set_speed(cmd: PresetTypes.RemoteCommandData) -> void:
	var speed_v: Variant = cmd.payload.get("simSpeed", cmd.payload.get("sim_speed", null))
	if speed_v is float or speed_v is int:
		set_sim_speed(float(speed_v))


func _cmd_set_lighting(cmd: PresetTypes.RemoteCommandData) -> void:
	var mode_v: Variant = cmd.payload.get("lightingMode", cmd.payload.get("lighting_mode", ""))
	if mode_v is String:
		set_lighting_mode(mode_v as String)


func _cmd_toggle_variety(cmd: PresetTypes.RemoteCommandData) -> void:
	var enabled_v: Variant = cmd.payload.get("enabled", null)
	if enabled_v is bool:
		set_auto_variety(bool(enabled_v))


func _cmd_pulse_siren(_cmd: PresetTypes.RemoteCommandData) -> void:
	pulse_siren()


func _cmd_set_sound_pack(cmd: PresetTypes.RemoteCommandData) -> void:
	var pack_v: Variant = cmd.payload.get("soundPack", cmd.payload.get("sound_pack", ""))
	if pack_v is String:
		set_sound_pack(pack_v as String)


func _cmd_set_quality(cmd: PresetTypes.RemoteCommandData) -> void:
	var quality_v: Variant = cmd.payload.get(
		"quality",
		cmd.payload.get("graphicsQuality", cmd.payload.get("graphics_quality", ""))
	)
	if quality_v is String:
		set_quality_mode(quality_v as String)
