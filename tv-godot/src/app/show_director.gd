class_name ShowDirector extends RefCounted
## Top-level TV show lifecycle director coordinating active ShowPresetData, TrackCourseData,
## racers, 120 Hz FixedStep physics, CameraDirector/CameraModes, EventRuleRegistry,
## FinishControllerRegistry, EnvelopeResolver, and RemoteReceiver commands.

signal preset_loaded(preset: PresetTypes.ShowPresetData)
signal scene_combo_changed(location_id: String, race_type_id: String, finish_type_id: String)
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
signal garage_entered(car: SimTypes.CarCustomizationData, view_state: Dictionary)
signal garage_car_updated(car: SimTypes.CarCustomizationData)
signal garage_view_changed(view_state: Dictionary)
signal garage_siren_pulsed(siren_kind: String)
signal garage_exited()
signal pack_nudged(kind: String)
signal endless_chunks_changed()
signal fanfare_requested(is_victory: bool)
signal confetti_requested(world_pos: Vector3)
signal remote_state_updated(room_state: PresetTypes.RemoteRoomStateData)

var builtin_catalog: PresetLoader.BuiltinCatalog = null
var scene_catalog: SceneCatalogLoader.SceneCatalogData = null
var active_preset: PresetTypes.ShowPresetData = null
var course: SimTypes.TrackCourseData = null
var racers: Array[SimTypes.RacerStateData] = []
var sorted_racers: Array[SimTypes.RacerStateData] = []

var fixed_step: FixedStep = FixedStep.new()
var sim_step: SimulationStep = SimulationStep.new()
var camera_director: CameraDirector = CameraDirector.new()
var camera_modes: CameraModes = CameraModes.new()
var camera_pose: CameraModes.CameraPose = CameraModes.CameraPose.new()

var finish_controller_registry: FinishControllerRegistry = FinishControllerRegistry.new()
var blueprint_registry: LocationBlueprintRegistry = LocationBlueprintRegistry.new()
var rule_registry: EventRuleRegistry = EventRuleRegistry.new()
var active_blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var active_rule_set: EventRuleSet = null
var active_finish_controller: FinishController = null
var active_finish_binding: String = FinishTypes.BINDING_NATIVE
var active_resolved_envelope: EnvelopeResolver.ResolvedEnvelope = null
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
var last_race_snapshot: SimTypes.RaceSnapshotData = null

var in_garage: bool = false
var _garage_racer: StartingGrid.GridRacerState = null
var _garage_spin_angle: float = 0.0
var _garage_lighting: String = "day"
var _garage_camera_preset: String = "three-quarter"
var _garage_auto_spin: bool = true
var _garage_lights_active: bool = true
var _garage_yaw: float = 0.62
var _garage_pitch: float = 0.30
var _garage_distance: float = 3.55
var _garage_bias_x: float = 0.0
var _garage_bias_y: float = 0.0
var _round_counter: int = 0

var _pointer_orbit_angle: float = 0.0
var _pointer_zoom_offset: float = 0.0
var _pause_camera_dirty: bool = false
var _max_active_cars: int = 16

var _rng: DeterministicRng = DeterministicRng.new(7331)
var _grid_rng: DeterministicRng = DeterministicRng.new(104729)

## Pre-allocated hot-loop contexts (zero per-frame heap allocations).
var _sub_step_params: SimulationStep.SubStepParams = SimulationStep.SubStepParams.new()
var _cam_ctx: CameraModes.CameraFrameContext = CameraModes.CameraFrameContext.new()
var _cam_interp: CameraDirector.PoseInterpContext = CameraDirector.PoseInterpContext.new()
var _rule_ctx: RuleTypes.RuleTickContext = RuleTypes.RuleTickContext.new()
var _finish_runtime_ctx: FinishTypes.FinishRuntimeContext = FinishTypes.FinishRuntimeContext.new()
var _room_state_scratch: PresetTypes.RemoteRoomStateData = PresetTypes.RemoteRoomStateData.new()
var _manual_input: SimTypes.ControlInputData = SimTypes.ControlInputData.new()
var _course_req: RuleTypes.CourseRequest = RuleTypes.CourseRequest.new()
var _supports_manual_drive: bool = true
var _default_player_group_team_id: int = 0
var _active_hud_tags: Array[String] = []
var _auto_camera_bias: CameraTypes.AutoCameraBias = CameraTypes.AutoCameraBias.new()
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
		"set-scene-combo": Callable(self, &"_cmd_set_scene_combo"),
	}


func initialize(
	initial_preset: PresetTypes.ShowPresetData = null,
	p_remote_receiver: RemoteReceiver = null
) -> void:
	builtin_catalog = PresetLoader.load_catalog()
	scene_catalog = SceneCatalogLoader.load_catalog()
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

	if not in_garage:
		reset_round()
	_publish_remote_state()


func set_scene_combo(combo_dict: Dictionary) -> bool:
	if active_preset == null or combo_dict.is_empty():
		return false

	var has_valid_key := false
	var changed := false

	var raw_loc: Variant = PresetLoader._pick(combo_dict, "locationId", "location_id", null)
	if raw_loc is String:
		var clean_loc := PresetLoader._to_clean_string(raw_loc, "", 32)
		if not clean_loc.is_empty():
			has_valid_key = true
			if active_preset.location_id != clean_loc:
				active_preset.location_id = clean_loc
				changed = true

	var raw_race: Variant = PresetLoader._pick(combo_dict, "raceTypeId", "race_type_id", null)
	if raw_race is String:
		var clean_race := PresetLoader._to_clean_string(raw_race, "", 32)
		if not clean_race.is_empty():
			has_valid_key = true
			if active_preset.race_type_id != clean_race:
				active_preset.race_type_id = clean_race
				active_preset.start_mode = "show" if clean_race == "show" else "race"
				changed = true

	var raw_finish: Variant = PresetLoader._pick(combo_dict, "finishTypeId", "finish_type_id", null)
	if raw_finish is String:
		var clean_finish := PresetLoader._to_clean_string(raw_finish, "", 32)
		if not clean_finish.is_empty():
			has_valid_key = true
			if active_preset.finish_type_id != clean_finish:
				active_preset.finish_type_id = clean_finish
				changed = true

	var raw_rule_cfg: Variant = PresetLoader._pick(combo_dict, "ruleConfig", "rule_config", null)
	if raw_rule_cfg is Dictionary:
		has_valid_key = true
		var next_rule_cfg := (raw_rule_cfg as Dictionary).duplicate(true)
		if active_preset.rule_config != next_rule_cfg:
			active_preset.rule_config = next_rule_cfg
			changed = true

	var raw_finish_cfg: Variant = PresetLoader._pick(combo_dict, "finishConfig", "finish_config", null)
	if raw_finish_cfg is Dictionary:
		has_valid_key = true
		var next_finish_cfg := (raw_finish_cfg as Dictionary).duplicate(true)
		if active_preset.finish_config != next_finish_cfg:
			active_preset.finish_config = next_finish_cfg
			changed = true

	if not has_valid_key or not changed:
		return false

	scene_combo_changed.emit(
		active_preset.location_id,
		active_preset.race_type_id,
		active_preset.finish_type_id
	)
	if not in_garage:
		reset_round()
	_publish_remote_state()
	return true


func get_active_finish_binding() -> String:
	if active_finish_controller != null:
		return active_finish_binding
	if active_preset == null:
		return SceneCatalogLoader.BINDING_NATIVE
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	var effective_finish := finish_controller_registry.resolve_finish_id(
		active_preset.finish_type_id,
		active_preset,
		course
	)
	return scene_catalog.resolve_finish_binding(active_preset.location_id, effective_finish)


func get_active_finish_controller() -> FinishController:
	return active_finish_controller


func get_active_finish_pad() -> LocationBlueprint.FinishPadSlot:
	return _finish_runtime_ctx.finish_pad


func reset_round(new_seed: Variant = null) -> void:
	if active_preset == null:
		active_preset = PresetLoader.get_default_factory_preset()

	if new_seed != null:
		current_seed = int(new_seed)
	elif active_preset.locked_seed != null:
		current_seed = int(active_preset.locked_seed)
	else:
		current_seed = _rng.next_int(1, 0x7FFFFFFF)

	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()

	_round_counter += 1
	var grid_salt: int = (current_seed ^ (_round_counter * 0x9E3779B1)) & 0x7FFFFFFF
	_grid_rng.set_state(grid_salt)

	active_resolved_envelope = EnvelopeResolver.resolve_round_envelope(
		active_preset,
		scene_catalog,
		_max_active_cars,
		_grid_rng
	)

	var bp_id := active_preset.location_id if blueprint_registry.has_blueprint(active_preset.location_id) else active_resolved_envelope.stage_id
	active_blueprint = blueprint_registry.get_blueprint(bp_id)
	active_rule_set = rule_registry.get_rule_set(active_resolved_envelope.event_id, active_preset.start_mode)
	_course_req.reset()
	_course_req.min_length = active_resolved_envelope.min_length
	_course_req.max_length = active_resolved_envelope.max_length
	_course_req.min_lanes = active_resolved_envelope.min_lanes
	_course_req.max_lanes = active_resolved_envelope.max_lanes
	_course_req.preferred_lanes = active_resolved_envelope.track_lanes
	_course_req.elevation_profile = active_resolved_envelope.elevation_profile
	_course_req.resolved_style_id = active_resolved_envelope.track_style_id
	if active_rule_set != null:
		active_rule_set.configure_course_request(_course_req, active_preset)

	active_finish_controller = finish_controller_registry.get_controller(
		active_resolved_envelope.finish_id,
		active_preset,
		null
	)
	active_finish_binding = FinishControllerRegistry.resolve_binding(active_finish_controller, active_blueprint)
	var finish_endcap: FinishTypes.FinishEndcapSpec = (
		active_finish_controller.get_endcap_spec(active_finish_binding)
		if active_finish_controller != null
		else null
	)

	course = TrackGenerator.resolve_course(
		active_resolved_envelope.track_style_id,
		"random",
		current_seed,
		endless_stage,
		active_resolved_envelope.track_lanes,
		active_preset.custom_track,
		active_blueprint,
		_course_req.topology,
		finish_endcap,
		_course_req.min_length,
		_course_req.max_length,
		_course_req.elevation_profile
	)

	var is_custom_fleet := active_preset.fleet_id == "custom" and not active_preset.custom_fleet_slots.is_empty()
	var cast_alloc := active_resolved_envelope.cast_allocation
	if cast_alloc != null and not cast_alloc.roster.is_empty():
		var target_count: int = clampi(mini(active_resolved_envelope.car_count, _max_active_cars), 1, 16)
		var driver_idx := 0
		if is_custom_fleet:
			var pinned_slot := CarSlotResolver.find_driver_slot_index(active_preset.custom_fleet_slots)
			driver_idx = (pinned_slot % target_count) if pinned_slot >= 0 else _grid_rng.next_int(0, target_count - 1)
		else:
			driver_idx = _grid_rng.next_int(0, target_count - 1)
		racers = StartingGrid.create_starting_grid(
			course,
			cast_alloc.roster[driver_idx % cast_alloc.roster.size()],
			target_count,
			not is_custom_fleet,
			_grid_rng,
			cast_alloc.roster,
			active_preset.physics,
			true,
			driver_idx
		)
	else:
		racers = StartingGrid.build_starting_grid(course, active_preset, _grid_rng, null, _max_active_cars)

	if active_rule_set != null:
		active_rule_set.prepare_grid(racers, course, active_preset.rule_config)

	if cast_alloc != null and not active_rule_set.is_show_mode():
		for i in range(mini(racers.size(), cast_alloc.assignments.size())):
			var gr := racers[i] as StartingGrid.GridRacerState
			var asn := cast_alloc.assignments[i]
			if gr != null and asn != null:
				gr.role_id = asn.role_id
				gr.team_id = asn.team_id

	active_finish_controller = finish_controller_registry.get_controller(
		active_resolved_envelope.finish_id,
		active_preset,
		course
	)
	active_finish_binding = FinishControllerRegistry.resolve_binding(active_finish_controller, active_blueprint)

	_rebuild_sorted_and_interp_buffers()

	fixed_step.reset()
	sim_step.ensure_capacity(racers.size())
	sim_step.clear_events(racers.size())
	FixedStep.capture_racer_poses_into(racers, fixed_step.prev_poses_buf)
	_cam_interp.prev_poses = fixed_step.prev_poses_buf.data
	_cam_interp.interp_alpha = 1.0

	var active_event_meta := scene_catalog.get_event(active_resolved_envelope.event_id) if scene_catalog != null else null
	var active_stage_meta := scene_catalog.get_stage(active_resolved_envelope.stage_id) if scene_catalog != null else null
	var active_style_meta := scene_catalog.get_track_style(active_resolved_envelope.track_style_id) if scene_catalog != null else null

	_auto_camera_bias.reset()
	if active_style_meta != null:
		_auto_camera_bias.multiply_from_dict(active_style_meta.auto_camera_bias)
	if active_stage_meta != null:
		_auto_camera_bias.multiply_from_dict(active_stage_meta.auto_camera_bias)
	if active_event_meta != null:
		_auto_camera_bias.multiply_from_dict(active_event_meta.auto_camera_bias)

	_supports_manual_drive = active_event_meta.supports_manual_drive if active_event_meta != null else true
	_active_hud_tags.clear()
	if active_event_meta != null:
		for hud_tag in active_event_meta.hud:
			var clean_tag := str(hud_tag).strip_edges()
			if not clean_tag.is_empty():
				_active_hud_tags.append(clean_tag)
	if _active_hud_tags.is_empty():
		_active_hud_tags.append("standard")
	if not _supports_manual_drive and drive_mode != "auto":
		drive_mode = "auto"
		_manual_input.reset_inputs()
		_manual_input.drive_mode = "auto"
		drive_mode_changed.emit("auto")

	if cast_alloc != null and not active_rule_set.is_show_mode() and not is_custom_fleet:
		_assign_default_player_group(_default_player_group_team_id)

	camera_director.reset()
	_rule_ctx.reset_round_timers()
	_rule_ctx.racers = racers
	_rule_ctx.course = course
	_rule_ctx.rule_config = active_preset.rule_config if active_preset != null else {}
	_rule_ctx.finish_trigger = active_event_meta.finish_trigger if (active_event_meta != null and not active_event_meta.finish_trigger.is_empty()) else "cross-line"
	if _rule_ctx.finish_trigger == "n-laps" or _rule_ctx.finish_trigger == "laps":
		_rule_ctx.target_laps = BuiltinRuleSets.CircuitRuleSet.resolve_target_laps(_rule_ctx.rule_config)
	_rule_ctx.focus_mode = active_event_meta.camera_focus if (active_event_meta != null and not active_event_meta.camera_focus.is_empty()) else "pack-or-player"

	var show_mode := active_rule_set.is_show_mode() if active_rule_set != null else false
	_finish_runtime_ctx.reset_round_state()
	_finish_runtime_ctx.finish_pad = null
	_finish_runtime_ctx.course = course
	_finish_runtime_ctx.blueprint = active_blueprint
	_finish_runtime_ctx.binding = active_finish_binding
	_finish_runtime_ctx.finish_config = active_preset.finish_config if active_preset != null else {}
	_finish_runtime_ctx.physics_config = active_preset.physics if active_preset != null else null
	_finish_runtime_ctx.racers = racers
	_finish_runtime_ctx.is_show_mode = show_mode
	_finish_runtime_ctx.endless_stage = endless_stage
	_finish_runtime_ctx.finish_pad = FinishController.resolve_finish_pad(_finish_runtime_ctx)
	if active_finish_controller != null:
		active_finish_controller.prepare_round(_finish_runtime_ctx)

	race_time = 0.0
	last_race_snapshot = null

	_sync_sub_step_params()
	_update_camera_frame(0.0, 16.0 / 9.0)
	_pause_camera_dirty = false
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
	_pause_camera_dirty = true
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


func is_manual_drive_supported() -> bool:
	return _supports_manual_drive


func set_default_player_group(team_id: int) -> void:
	_default_player_group_team_id = maxi(0, team_id)


func _assign_default_player_group(target_team_id: int) -> void:
	var target_idx: int = -1
	for i in range(racers.size()):
		var gr := racers[i] as StartingGrid.GridRacerState
		if gr != null and gr.team_id == target_team_id:
			target_idx = i
			break
	if target_idx < 0:
		return
	for i in range(racers.size()):
		var gr := racers[i] as StartingGrid.GridRacerState
		if gr != null:
			gr.is_player = (i == target_idx)


func set_drive_mode(raw_mode: String) -> String:
	var canonical := raw_mode.strip_edges().to_lower()
	if not (canonical in DomainTypes.DRIVE_MODES):
		return drive_mode
	if canonical != "auto" and not _supports_manual_drive:
		canonical = "auto"
	if drive_mode == canonical:
		return drive_mode
	drive_mode = canonical
	_manual_input.reset_inputs()
	_manual_input.drive_mode = drive_mode
	drive_mode_changed.emit(drive_mode)
	return drive_mode


func is_manual_driving() -> bool:
	return _supports_manual_drive and (drive_mode == "simple" or drive_mode == "expert")


func toggle_manual_drive() -> String:
	if not _supports_manual_drive:
		return set_drive_mode("auto")
	return set_drive_mode("auto" if is_manual_driving() else "simple")


func set_drive_camera_mode(raw_mode: String) -> String:
	var canonical := raw_mode.strip_edges().to_lower()
	if not (canonical in DomainTypes.DRIVE_CAMERA_MODES):
		return drive_camera_mode
	if drive_camera_mode == canonical:
		return drive_camera_mode
	drive_camera_mode = canonical
	_pause_camera_dirty = true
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


func get_garage_racer() -> StartingGrid.GridRacerState:
	return _garage_racer


func get_garage_spin_angle() -> float:
	return _garage_spin_angle


func get_garage_view_state() -> Dictionary:
	return {
		"lightingMode": _garage_lighting,
		"cameraPreset": _garage_camera_preset,
		"autoSpin": _garage_auto_spin,
		"lightsActive": _garage_lights_active,
		"orbitYaw": _garage_yaw,
		"orbitPitch": _garage_pitch,
		"zoomDist": _garage_distance,
		"viewportBiasX": _garage_bias_x,
		"viewportBiasY": _garage_bias_y,
	}


func enter_garage(car_or_dict: Variant, view_dict: Dictionary = {}) -> bool:
	var car: SimTypes.CarCustomizationData = _resolve_garage_car_arg(car_or_dict)
	if car == null:
		return false

	# Abandon active race completely (D6).
	racers.clear()
	sorted_racers.clear()
	course = null
	active_finish_controller = null
	_finish_runtime_ctx.reset_round_state()
	_rule_ctx.reset_round_timers()
	is_paused = false
	in_garage = true
	_garage_spin_angle = 0.0
	_garage_lighting = "night" if (active_preset != null and active_preset.lighting_mode == "night") else "day"
	_garage_camera_preset = "three-quarter"
	_garage_auto_spin = true
	_garage_lights_active = true
	var p_angles := CameraModes.get_garage_preset_angles("three-quarter")
	_garage_yaw = float(p_angles["yaw"])
	_garage_pitch = float(p_angles["pitch"])
	_garage_distance = float(p_angles["distance"])
	_garage_bias_x = 0.0
	_garage_bias_y = 0.0
	_apply_garage_view_dict(view_dict)

	_garage_racer = _build_garage_racer(car)
	camera_director.reset()
	garage_entered.emit(_garage_racer.customization, get_garage_view_state())
	_publish_remote_state()
	return true


func update_garage_car(car_or_dict: Variant) -> bool:
	if not in_garage or _garage_racer == null:
		return false
	var car: SimTypes.CarCustomizationData = _resolve_garage_car_arg(car_or_dict)
	if car == null:
		return false
	_garage_racer.customization = car
	_garage_racer.name = car.name
	_garage_racer.spec = CarSpec.derive_car_physics_spec(
		car,
		active_preset.physics if active_preset != null else null
	)
	garage_car_updated.emit(_garage_racer.customization)
	return true


func set_garage_view(view_dict: Dictionary) -> bool:
	if not in_garage or view_dict.is_empty():
		return false
	var changed := _apply_garage_view_dict(view_dict)
	if changed:
		garage_view_changed.emit(get_garage_view_state())
	return changed


func pulse_garage_siren(siren_kind: String = "") -> bool:
	if not in_garage or _garage_racer == null:
		return false
	var kind := siren_kind.strip_edges()
	if kind.is_empty():
		kind = _garage_racer.customization.siren_kind
	if kind == "none" or not (kind in DomainTypes.SIREN_KINDS):
		return false
	garage_siren_pulsed.emit(kind)
	return true


func exit_garage() -> bool:
	if not in_garage:
		return false
	in_garage = false
	_garage_racer = null
	garage_exited.emit()
	reset_round()
	_publish_remote_state()
	return true


func _resolve_garage_car_arg(car_or_dict: Variant) -> SimTypes.CarCustomizationData:
	if car_or_dict is SimTypes.CarCustomizationData:
		return CarPresets.clone_customization(car_or_dict as SimTypes.CarCustomizationData)
	if car_or_dict is Dictionary:
		return _sanitize_car_dict(car_or_dict as Dictionary)
	return null


func _build_garage_racer(car: SimTypes.CarCustomizationData) -> StartingGrid.GridRacerState:
	var r := StartingGrid.GridRacerState.new()
	r.id = "garage-preview"
	r.name = car.name
	r.is_player = true
	r.customization = car
	r.spec = CarSpec.derive_car_physics_spec(
		car,
		active_preset.physics if active_preset != null else null
	)
	r.pos = Vector3.ZERO
	r.vel = Vector3.ZERO
	r.up = Vector3.UP
	var b := Basis(Vector3.UP, _garage_spin_angle)
	r.forward = b.z.normalized()
	r.right = -b.x.normalized()
	return r


func _apply_garage_view_dict(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	var changed := false
	var raw_light: Variant = d.get("lightingMode", null)
	if raw_light is String and (str(raw_light) == "day" or str(raw_light) == "night"):
		if _garage_lighting != str(raw_light):
			_garage_lighting = str(raw_light)
			changed = true
	var raw_preset: Variant = d.get("cameraPreset", null)
	if raw_preset is String and str(raw_preset) in ["three-quarter", "side", "top", "rear"]:
		_garage_camera_preset = str(raw_preset)
		var angles := CameraModes.get_garage_preset_angles(_garage_camera_preset)
		_garage_yaw = float(angles["yaw"])
		_garage_pitch = float(angles["pitch"])
		_garage_distance = float(angles["distance"])
		changed = true
	if d.has("autoSpin") and d.get("autoSpin") is bool:
		var next_spin := bool(d.get("autoSpin"))
		if _garage_auto_spin != next_spin:
			_garage_auto_spin = next_spin
			changed = true
	if d.has("lightsActive") and d.get("lightsActive") is bool:
		var next_lights := bool(d.get("lightsActive"))
		if _garage_lights_active != next_lights:
			_garage_lights_active = next_lights
			changed = true
	if d.has("orbitYaw") and is_finite(float(d.get("orbitYaw"))):
		_garage_yaw = float(d.get("orbitYaw"))
		changed = true
	if d.has("orbitPitch") and is_finite(float(d.get("orbitPitch"))):
		_garage_pitch = clampf(float(d.get("orbitPitch")), 0.14, 1.35)
		changed = true
	if d.has("zoomDist") and is_finite(float(d.get("zoomDist"))):
		_garage_distance = clampf(float(d.get("zoomDist")), 2.2, 6.8)
		changed = true
	if d.has("viewportBiasX") and is_finite(float(d.get("viewportBiasX"))):
		_garage_bias_x = clampf(float(d.get("viewportBiasX")), -0.35, 0.35)
		changed = true
	if d.has("viewportBiasY") and is_finite(float(d.get("viewportBiasY"))):
		_garage_bias_y = clampf(float(d.get("viewportBiasY")), -0.35, 0.35)
		changed = true
	return changed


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
	_pause_camera_dirty = true


func get_camera_pointer_orbit() -> float:
	return _pointer_orbit_angle


func get_camera_pointer_zoom() -> float:
	return _pointer_zoom_offset


static func _sanitize_car_dict(d: Dictionary) -> SimTypes.CarCustomizationData:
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

	if not is_paused and siren_pulse_timer > 0.0:
		siren_pulse_timer = maxf(0.0, siren_pulse_timer - safe_dt)

	if in_garage:
		if _garage_auto_spin:
			_garage_spin_angle = wrapf(_garage_spin_angle + safe_dt * 0.42, -TAU, TAU)
		if _garage_racer != null:
			var b := Basis(Vector3.UP, _garage_spin_angle)
			_garage_racer.pos = Vector3.ZERO
			_garage_racer.up = Vector3.UP
			_garage_racer.forward = b.z.normalized()
			_garage_racer.right = -b.x.normalized()
		_update_garage_camera_frame(safe_dt, aspect)
		return camera_pose

	if is_paused:
		if _pause_camera_dirty:
			_pause_camera_dirty = false
			_update_camera_frame(0.0, aspect)
		return camera_pose

	if active_preset != null and course != null:
		_step_active_simulation(safe_dt)

	_sort_racers_in_place()
	_update_camera_frame(safe_dt, aspect)
	return camera_pose


func _update_garage_camera_frame(dt: float, aspect: float) -> void:
	_cam_ctx.director = camera_director
	_cam_ctx.phase = "garage"
	_cam_ctx.garage_position = Vector3.ZERO
	_cam_ctx.garage_yaw = _garage_yaw
	_cam_ctx.garage_pitch = _garage_pitch
	_cam_ctx.garage_distance = _garage_distance
	_cam_ctx.garage_viewport_bias_x = _garage_bias_x
	_cam_ctx.garage_viewport_bias_y = _garage_bias_y
	_cam_ctx.pointer_orbit_angle = 0.0
	_cam_ctx.aspect = aspect
	_cam_ctx.dt = dt
	camera_modes.update_camera(_cam_ctx, camera_pose)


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
	return _rule_ctx.active_show_car


func get_active_blueprint() -> LocationBlueprint.LocationSpatialBlueprint:
	return active_blueprint


func get_sightline_focus_pos() -> Vector3:
	var focus: SimTypes.RacerStateData = _rule_ctx.active_show_car
	if focus == null:
		if _finish_runtime_ctx.camera_exclude_finished_racers and not sorted_racers.is_empty():
			focus = CameraDirector.find_first_active_racer(sorted_racers, true) as SimTypes.RacerStateData
		if focus == null:
			focus = _rule_ctx.focus_car
	if focus == null and not sorted_racers.is_empty():
		focus = sorted_racers[0]
	if focus != null:
		return focus.pos
	return camera_pose.look_at


func get_race_snapshot() -> SimTypes.RaceSnapshotData:
	if last_race_snapshot != null:
		return last_race_snapshot
	var cmp := Callable(active_rule_set, &"compare_standings") if active_rule_set != null else Callable()
	var snap := StartingGrid.compute_standings(racers, course, cmp)
	snap.scoring_mode = _rule_ctx.scoring_mode
	return snap


func populate_hud_telemetry(out_payload: Dictionary, out_group_status: Dictionary) -> void:
	var event_id: String = active_resolved_envelope.event_id if active_resolved_envelope != null else SceneCatalogLoader.DEFAULT_RACE_TYPE_ID
	var lap_current: int = 1
	var is_lap_event: bool = _rule_ctx.finish_trigger == "n-laps" or _rule_ctx.finish_trigger == "laps"
	var lap_total: int = maxi(0, _rule_ctx.target_laps) if is_lap_event else 0
	var leader_score: float = 0.0
	var alive_count: int = 0
	var total_count: int = racers.size()
	out_group_status.clear()

	for r in racers:
		if r == null:
			continue
		if r is StartingGrid.GridRacerState:
			var gr := r as StartingGrid.GridRacerState
			if not gr.eliminated:
				alive_count += 1
				if gr.team_id > 0:
					var t_key := "Team %d" % gr.team_id
					out_group_status[t_key] = int(out_group_status.get(t_key, 0)) + 1
			var display_lap: int = gr.lap + 1
			if display_lap > lap_current:
				lap_current = display_lap
			if gr.rule_score > leader_score:
				leader_score = gr.rule_score
		else:
			alive_count += 1

	if lap_total > 0:
		lap_current = clampi(lap_current, 1, lap_total)
	var countdown_sec: float = 0.0
	if _rule_ctx.time_limit_sec > 0.0:
		countdown_sec = maxf(0.0, _rule_ctx.time_limit_sec - race_time)

	out_payload["hud"] = _active_hud_tags
	out_payload["eventId"] = event_id
	out_payload["lapCurrent"] = lap_current
	out_payload["lapTotal"] = lap_total
	out_payload["countdownSec"] = snappedf(countdown_sec, 0.1)
	out_payload["leaderScore"] = snappedf(leader_score, 0.1)
	out_payload["aliveCount"] = alive_count
	out_payload["totalCount"] = total_count
	out_payload["groupStatus"] = out_group_status


func get_remote_room_state(now_ms: int = -1) -> PresetTypes.RemoteRoomStateData:
	var s := _room_state_scratch
	s.room_code = remote_receiver.room_code if remote_receiver != null else ""
	if active_preset != null:
		s.active_preset_name = active_preset.name
		s.active_preset_id = active_preset.id
		s.location_id = active_preset.location_id
		s.race_type_id = active_preset.race_type_id
		s.finish_type_id = active_preset.finish_type_id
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

	_rule_ctx.dt = sim_dt
	_rule_ctx.race_time = race_time
	if active_rule_set != null:
		active_rule_set.step_pacing(_rule_ctx)

	if course.is_endless_demo:
		_step_endless_stream()

	_finish_runtime_ctx.dt = frame_dt
	_finish_runtime_ctx.active_show_car = _rule_ctx.active_show_car
	_finish_runtime_ctx.show_active_index = _rule_ctx.show_active_index
	_finish_runtime_ctx.is_show_mode = active_rule_set.is_show_mode() if active_rule_set != null else false
	_finish_runtime_ctx.endless_stage = endless_stage
	_finish_runtime_ctx.race_time = race_time
	if active_finish_controller != null:
		active_finish_controller.step_round_completion(_finish_runtime_ctx)
	else:
		_finish_runtime_ctx.clear_step_outputs()

	if _finish_runtime_ctx.just_triggered_fanfare:
		fanfare_requested.emit(true)
	if _finish_runtime_ctx.just_triggered_confetti and course != null:
		var confetti_pos: Vector3 = _finish_runtime_ctx.celebration_world_pos
		if confetti_pos == Vector3.ZERO:
			var c := course.splash_zone.center
			confetti_pos = Vector3(c.x, course.floor_y + 4.2, c.z)
		confetti_requested.emit(confetti_pos)

	if _finish_runtime_ctx.should_advance_show_car:
		_rule_ctx.show_active_index = mini(
			_rule_ctx.show_active_index + 1,
			maxi(0, racers.size() - 1)
		)
		_rule_ctx.show_car_elapsed = 0.0
		_rule_ctx.show_panning_to_next = true
		_rule_ctx.show_pan_elapsed = 0.0
		_finish_runtime_ctx.camera_cue_active = false
		if not racers.is_empty():
			var next_car: SimTypes.RacerStateData = racers[_rule_ctx.show_active_index]
			_rule_ctx.active_show_car = next_car
			_rule_ctx.focus_car = next_car

	if _finish_runtime_ctx.should_complete_round:
		var cmp := Callable(active_rule_set, &"compare_standings") if active_rule_set != null else Callable()
		last_race_snapshot = StartingGrid.compute_standings(racers, course, cmp)
		last_race_snapshot.scoring_mode = _rule_ctx.scoring_mode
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
	_sub_step_params.is_show_mode = active_rule_set.is_show_mode() if active_rule_set != null else false
	_sub_step_params.show_active_index = _rule_ctx.show_active_index
	_sub_step_params.race_time = race_time
	_sub_step_params.show_car_elapsed = _rule_ctx.show_car_elapsed
	_sub_step_params.rule_set = active_rule_set
	_sub_step_params.rule_config = active_preset.rule_config if active_preset != null else {}
	_sub_step_params.finish_controller = active_finish_controller
	_sub_step_params.finish_ctx = _finish_runtime_ctx


func _update_camera_frame(dt: float, aspect: float) -> void:
	_cam_interp.prev_poses = fixed_step.prev_poses_buf.data
	_cam_interp.interp_alpha = 1.0 if fixed_step.skip_pose_capture else fixed_step.last_alpha

	_cam_ctx.director = camera_director
	_cam_ctx.phase = "playing"
	_cam_ctx.camera_mode = get_effective_camera_mode()
	_cam_ctx.chase_variant = get_effective_chase_variant()
	_cam_ctx.focus_mode = _rule_ctx.focus_mode
	_cam_ctx.auto_camera_bias = _auto_camera_bias
	_cam_ctx.custom_camera = active_preset.custom_camera if active_preset != null else null
	_cam_ctx.course = course
	_cam_ctx.racers = racers
	_cam_ctx.sorted_now = sorted_racers
	_cam_ctx.focus_car = _rule_ctx.focus_car
	_cam_ctx.active_show_car = _rule_ctx.active_show_car
	_cam_ctx.physics_config = active_preset.physics if active_preset != null else null
	_cam_ctx.tv_director_clock = tv_director_clock
	_cam_ctx.show_panning_to_next = _rule_ctx.show_panning_to_next
	_cam_ctx.aspect = aspect
	_cam_ctx.dt = dt
	_cam_ctx.interp = _cam_interp
	_cam_ctx.pointer_orbit_angle = _pointer_orbit_angle
	_cam_ctx.pointer_zoom_offset = _pointer_zoom_offset
	_cam_ctx.location_hints = active_blueprint.camera_hints if active_blueprint != null else null
	_cam_ctx.finish_camera_cue_active = _finish_runtime_ctx.camera_cue_active
	_cam_ctx.finish_camera_pos = _finish_runtime_ctx.camera_cue_pos
	_cam_ctx.finish_camera_look = _finish_runtime_ctx.camera_cue_look
	_cam_ctx.finish_camera_fov = _finish_runtime_ctx.camera_cue_fov
	_cam_ctx.exclude_finished_racers = _finish_runtime_ctx.camera_exclude_finished_racers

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
		while j >= 0 and _is_ahead_by_rule(key, sorted_racers[j]):
			sorted_racers[j + 1] = sorted_racers[j]
			j -= 1
		sorted_racers[j + 1] = key


func _is_ahead_by_rule(a: SimTypes.RacerStateData, b: SimTypes.RacerStateData) -> bool:
	if active_rule_set != null:
		return active_rule_set.compare_standings(a, b) < 0
	return _is_ahead(a, b)


static func _is_ahead(a: SimTypes.RacerStateData, b: SimTypes.RacerStateData) -> bool:
	if a == null:
		return false
	if b == null:
		return true
	if a.finished and b.finished:
		return a.finish_time < b.finish_time
	if a.finished != b.finished:
		return a.finished
	var ga := a as StartingGrid.GridRacerState
	var gb := b as StartingGrid.GridRacerState
	if ga != null and gb != null:
		if ga.lap != gb.lap:
			return ga.lap > gb.lap
		if ga.total_s != gb.total_s:
			return ga.total_s > gb.total_s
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


func _cmd_set_scene_combo(cmd: PresetTypes.RemoteCommandData) -> void:
	if cmd != null and cmd.payload is Dictionary:
		set_scene_combo(cmd.payload)
