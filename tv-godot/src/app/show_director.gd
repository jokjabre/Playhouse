class_name ShowDirector extends RefCounted
## Top-level TV show lifecycle director coordinating active v6 SceneData, TrackCourseData,
## racers, 120 Hz FixedStep physics, CameraDirector/CameraModes, EventRuleRegistry,
## FinaleControllerRegistry, EnvelopeResolver, and RemoteReceiver commands.

signal scene_loaded(scene: SceneTypes.SceneData)
signal scene_combo_changed(stage_id: String, event_id: String, finale_id: String)
signal course_built(course: SimTypes.TrackCourseData, racers: Array)
signal finale_results_shown(snapshot: SimTypes.RaceSnapshotData)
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
signal respawn_style_changed(respawn_style: String)
signal focused_racer_changed(racer_id: String)
signal visuals_changed(visuals: SceneTypes.VisualsConfigData, track_config: Dictionary, lighting_mode: String)
signal garage_entered(car: SimTypes.CarCustomizationData, view_state: Dictionary)
signal garage_car_updated(car: SimTypes.CarCustomizationData)
signal garage_view_changed(view_state: Dictionary)
signal garage_siren_pulsed(siren_kind: String)
signal garage_exited()
signal pack_nudged(kind: String)
signal endless_chunks_changed()
signal fanfare_requested(is_victory: bool)
signal confetti_requested(world_pos: Vector3)
signal remote_state_updated(room_state: SceneTypes.RemoteRoomStateData)
signal mix_state_changed()
signal history_changed(can_prev: bool, can_forward: bool)
signal replay_pin_changed(pinned: bool)

var builtin_catalog: SceneLoader.BuiltinCatalog = null
var scene_catalog: SceneCatalogLoader.SceneCatalogData = null
var active_scene: SceneTypes.SceneData = null
var mix_recipe: SceneTypes.SceneData = null
var replay_pinned: bool = false
var course: SimTypes.TrackCourseData = null
var racers: Array[SimTypes.RacerStateData] = []
var sorted_racers: Array[SimTypes.RacerStateData] = []

const MAX_ROUND_HISTORY: int = 15
var _round_history: Array[Dictionary] = []
var _history_cursor: int = -1
var _skip_history_push: bool = false
var _loading_from_mix_roll: bool = false
var _user_packs_provider: Callable = Callable()

var fixed_step: FixedStep = FixedStep.new()
var sim_step: SimulationStep = SimulationStep.new()
var sim_v2: Wheel3DSimRunner = Wheel3DSimRunner.new()
var camera_director: CameraDirector = CameraDirector.new()
var camera_modes: CameraModes = CameraModes.new()
var camera_pose: CameraModes.CameraPose = CameraModes.CameraPose.new()

var finale_controller_registry: FinaleControllerRegistry = FinaleControllerRegistry.new()
var blueprint_registry: LocationBlueprintRegistry = LocationBlueprintRegistry.new()
var rule_registry: EventRuleRegistry = EventRuleRegistry.new()
var active_blueprint: LocationBlueprint.LocationSpatialBlueprint = null
var active_rule_set: EventRuleSet = null
var active_finale_controller: FinaleController = null
var active_finale_binding: String = FinaleTypes.BINDING_NATIVE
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
var respawn_style: String = DomainTypes.DEFAULT_RESPAWN_STYLE
var focused_racer_id: String = ""
var course_camera_network: CourseCameraNetwork = null
var chosen_camera_mode: String = ""
var use_drive_camera: bool = true
var last_race_snapshot: SimTypes.RaceSnapshotData = null
var sandbox_overrides: LabSandboxOverrides = null
var wheel3d_overrides: Dictionary = {}
var lab_time_scale: float = 1.0

const POST_FINALE_READ_HOLD_SEC: float = 2.6
const FINALE_BANNER_REFRESH_SEC: float = 0.4
var _finale_banner_emitted: bool = false
var _finale_banner_refresh_accum: float = 0.0
var _post_finale_hold_remaining: float = 0.0
var _pending_round_advance: bool = false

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
var _garage_transition_dir: String = "none"
var _garage_transition_nonce: int = 0
var _round_counter: int = 0

var _pointer_orbit_angle: float = 0.0
var _pointer_zoom_offset: float = 0.0
var _pause_camera_dirty: bool = false
var _max_active_cars: int = 16
var _ai_tick_divider: int = 2

var _rng: DeterministicRng = DeterministicRng.new(7331)
var _grid_rng: DeterministicRng = DeterministicRng.new(104729)

## Pre-allocated hot-loop contexts (zero per-frame heap allocations).
var _sub_step_params: SimulationStep.SubStepParams = SimulationStep.SubStepParams.new()
var _cam_ctx: CameraModes.CameraFrameContext = CameraModes.CameraFrameContext.new()
var _cam_interp: CameraDirector.PoseInterpContext = CameraDirector.PoseInterpContext.new()
var _rule_ctx: RuleTypes.RuleTickContext = RuleTypes.RuleTickContext.new()
var _finale_runtime_ctx: FinaleTypes.FinaleRuntimeContext = FinaleTypes.FinaleRuntimeContext.new()
var _room_state_scratch: SceneTypes.RemoteRoomStateData = SceneTypes.RemoteRoomStateData.new()
var _manual_input: SimTypes.ControlInputData = SimTypes.ControlInputData.new()
var _course_req: RuleTypes.CourseRequest = RuleTypes.CourseRequest.new()
var _supports_manual_drive: bool = true
var _default_player_group_team_id: int = 0
var _active_hud_tags: Array[String] = []
var _auto_camera_bias: CameraTypes.AutoCameraBias = CameraTypes.AutoCameraBias.new()
var _cached_has_clear_end_section: bool = false
var _cached_clear_end_ratio: float = 0.0
var _command_handlers: Dictionary[String, Callable] = {}


func _init(p_seed: int = 7331) -> void:
	_rng = DeterministicRng.new(p_seed)
	_command_handlers = {
		"load-scene": Callable(self, &"_cmd_load_scene"),
		"next-scene": Callable(self, &"_cmd_next_scene"),
		"prev-round": Callable(self, &"_cmd_prev_round"),
		"toggle-play": Callable(self, &"_cmd_toggle_play"),
		"shuffle-track": Callable(self, &"_cmd_shuffle_track"),
		"replay-track": Callable(self, &"_cmd_shuffle_track"),
		"toggle-replay-pin": Callable(self, &"_cmd_toggle_replay_pin"),
		"unlock-all-mix": Callable(self, &"_cmd_unlock_all_mix"),
		"set-camera": Callable(self, &"_cmd_set_camera"),
		"set-focus-racer": Callable(self, &"_cmd_set_focus_racer"),
		"set-siren": Callable(self, &"_cmd_set_siren"),
		"set-speed": Callable(self, &"_cmd_set_speed"),
		"set-lighting": Callable(self, &"_cmd_set_lighting"),
		"toggle-variety": Callable(self, &"_cmd_toggle_variety"),
		"pulse-siren": Callable(self, &"_cmd_pulse_siren"),
		"set-sound-pack": Callable(self, &"_cmd_set_sound_pack"),
		"set-quality": Callable(self, &"_cmd_set_quality"),
		"set-scene-combo": Callable(self, &"_cmd_set_scene_combo"),
	}


func set_user_packs_provider(provider: Callable) -> void:
	_user_packs_provider = provider


func initialize(
	initial_scene: SceneTypes.SceneData = null,
	p_remote_receiver: RemoteReceiver = null
) -> void:
	scene_catalog = SceneCatalogLoader.load_catalog()
	builtin_catalog = SceneLoader.load_catalog()
	attach_remote_receiver(p_remote_receiver)

	if initial_scene != null:
		var start_scene := SceneLoader.sanitize_scene(initial_scene, builtin_catalog.factory_scene, scene_catalog)
		load_scene(start_scene)
	elif not builtin_catalog.builtin_scenes.is_empty():
		load_scene(SceneLoader.clone_scene(builtin_catalog.builtin_scenes[0]))
	else:
		# Clean zero-preset boot: Everything Random Live Mix!
		var fresh_recipe := SceneLoader.clone_scene(builtin_catalog.factory_scene)
		fresh_recipe.id = "live-mix"
		fresh_recipe.name = "Live Mix"
		fresh_recipe.built_in = false
		fresh_recipe.locks = {}
		fresh_recipe.auto_variety = true
		fresh_recipe.overrides["autoVariety"] = true
		mix_recipe = fresh_recipe
		var rolled := SurpriseMix.roll_unlocked_mix(
			mix_recipe,
			mix_recipe,
			_rng,
			scene_catalog,
			_get_user_packs()
		)
		_loading_from_mix_roll = true
		load_scene(rolled)
		_loading_from_mix_roll = false
		mix_state_changed.emit()

	if remote_receiver != null:
		remote_receiver.start(get_remote_room_state())


func attach_remote_receiver(p_remote_receiver: RemoteReceiver) -> void:
	if remote_receiver != null and remote_receiver.command_received.is_connected(_on_remote_command):
		remote_receiver.command_received.disconnect(_on_remote_command)
	remote_receiver = p_remote_receiver
	if remote_receiver != null:
		remote_receiver.command_received.connect(_on_remote_command)


func load_scene(scene_or_dict: Variant) -> void:
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	var fallback := builtin_catalog.factory_scene if builtin_catalog != null else SceneLoader.get_default_factory_scene(scene_catalog)
	if scene_or_dict is SceneTypes.SceneData:
		active_scene = SceneLoader.sanitize_scene(scene_or_dict as SceneTypes.SceneData, fallback, scene_catalog)
	elif scene_or_dict is Dictionary:
		active_scene = SceneLoader.from_dict_sanitized(scene_or_dict as Dictionary, fallback, scene_catalog)
	else:
		active_scene = SceneLoader.clone_scene(fallback)

	_apply_preferred_camera_to_scene(active_scene)

	if not _loading_from_mix_roll:
		mix_recipe = SceneLoader.clone_scene(active_scene)
		if active_scene.id == "builtin-everything-random" or active_scene.auto_variety:
			var rolled := SurpriseMix.roll_unlocked_mix(
				mix_recipe,
				active_scene,
				_rng,
				scene_catalog,
				_get_user_packs()
			)
			_loading_from_mix_roll = true
			load_scene(rolled)
			_loading_from_mix_roll = false
			return

	scene_loaded.emit(active_scene)
	lighting_changed.emit(active_scene.lighting_mode)
	siren_changed.emit(active_scene.siren_mode, active_scene.emergency_lights_enabled)
	camera_mode_changed.emit(active_scene.camera_mode)
	variety_changed.emit(active_scene.auto_variety)
	sound_pack_changed.emit(active_scene.sound_pack)

	if not in_garage:
		reset_round()
	if not _loading_from_mix_roll:
		mix_state_changed.emit()
	_publish_remote_state()


func set_scene_combo(combo_dict: Dictionary) -> bool:
	if active_scene == null or combo_dict.is_empty():
		return false
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()

	var has_valid_key := false
	var changed := false
	var lighting_updated := false

	var raw_stage: Variant = SceneLoader._pick(combo_dict, "stageId", "stage_id", null)
	var explicit_stage: bool = false
	if raw_stage is String:
		var clean_stage := SceneLoader._to_clean_string(raw_stage, "", 32)
		if not clean_stage.is_empty() and scene_catalog.has_stage(clean_stage):
			has_valid_key = true
			explicit_stage = true
			if active_scene.stage_id != clean_stage:
				active_scene.stage_id = clean_stage
				changed = true

	var raw_lighting: Variant = SceneLoader._pick(combo_dict, "lighting", "lightingMode", null)
	if raw_lighting is String:
		var clean_lighting := SceneLoader._to_clean_string(raw_lighting, "", 16)
		if clean_lighting in DomainTypes.LIGHTING_MODES:
			has_valid_key = true
			if active_scene.lighting_mode != clean_lighting:
				active_scene = SceneLoader.apply_lighting_mode_theme(active_scene, clean_lighting, scene_catalog)
				changed = true
				lighting_updated = true

	var raw_event: Variant = SceneLoader._pick(combo_dict, "eventId", "event_id", null)
	var explicit_event: bool = false
	if raw_event is String:
		var clean_event := SceneLoader._to_clean_string(raw_event, "", 32)
		if not clean_event.is_empty() and scene_catalog.has_event(clean_event):
			has_valid_key = true
			explicit_event = true
			if active_scene.event_id != clean_event:
				active_scene.event_id = clean_event
				changed = true

	if explicit_stage and not explicit_event:
		var target_stage := scene_catalog.get_stage(active_scene.stage_id)
		var cur_event := scene_catalog.get_event(active_scene.event_id)
		if not EnvelopeResolver.is_stage_allowed_for_event(target_stage, cur_event, scene_catalog):
			var compatible_event := _pick_compatible_event_for_stage(target_stage)
			if compatible_event != null and active_scene.event_id != compatible_event.id:
				active_scene.event_id = compatible_event.id
				changed = true

	var raw_finale: Variant = SceneLoader._pick(combo_dict, "finaleId", "finale_id", null)
	if raw_finale is String:
		var clean_finale := SceneLoader._to_clean_string(raw_finale, "", 32)
		if not clean_finale.is_empty() and scene_catalog.has_finale(clean_finale):
			has_valid_key = true
			if active_scene.finale_id != clean_finale:
				active_scene.finale_id = clean_finale
				changed = true

	var raw_rule_cfg: Variant = SceneLoader._pick(combo_dict, "ruleConfig", "rule_config", null)
	if raw_rule_cfg is Dictionary:
		has_valid_key = true
		var next_rule_cfg := (raw_rule_cfg as Dictionary).duplicate(true)
		if active_scene.rule_config != next_rule_cfg:
			active_scene.rule_config = next_rule_cfg
			changed = true

	var raw_finale_cfg: Variant = SceneLoader._pick(combo_dict, "finaleConfig", "finale_config", null)
	if raw_finale_cfg is Dictionary:
		has_valid_key = true
		var next_finale_cfg := (raw_finale_cfg as Dictionary).duplicate(true)
		if active_scene.finale_config != next_finale_cfg:
			active_scene.finale_config = next_finale_cfg
			changed = true

	var raw_track_id: Variant = SceneLoader._pick(combo_dict, "trackId", "track_id", null)
	if raw_track_id is String:
		var clean_track := SceneLoader._to_clean_string(raw_track_id, "", 32)
		if not clean_track.is_empty() and scene_catalog.has_track_type(clean_track):
			has_valid_key = true
			if active_scene.track_type_id != clean_track:
				active_scene.track_type_id = clean_track
				var tt_meta := scene_catalog.get_track_type(clean_track)
				if tt_meta != null:
					active_scene.track_config = tt_meta.default_track_config.duplicate(true)
				changed = true

	var raw_track_style: Variant = SceneLoader._pick(combo_dict, "trackStyleId", "track_style_id", null)
	if raw_track_style is String:
		var clean_style := SceneLoader._to_clean_string(raw_track_style, "", 32)
		if not clean_style.is_empty() and (clean_style == "custom" or scene_catalog.has_track_style(clean_style)):
			has_valid_key = true
			if active_scene.track_style_id != clean_style:
				active_scene.track_style_id = clean_style
				changed = true

	var raw_elev: Variant = SceneLoader._pick(combo_dict, "elevation", "elevationProfile", null)
	if raw_elev is String:
		var clean_elev := SceneLoader._to_clean_string(raw_elev, "", 24)
		if not clean_elev.is_empty() and (clean_elev == "any" or scene_catalog.has_elevation(clean_elev)):
			has_valid_key = true
			if active_scene.elevation != clean_elev:
				active_scene.elevation = clean_elev
				if active_scene.custom_track != null:
					active_scene.custom_track.elevation_profile = clean_elev
				changed = true

	var raw_len: Variant = SceneLoader._pick(combo_dict, "length", "lengthBucketId", null)
	if raw_len is String:
		var clean_len := SceneLoader._to_clean_string(raw_len, "", 24)
		if not clean_len.is_empty() and scene_catalog.has_length_bucket(clean_len):
			has_valid_key = true
			if active_scene.length_bucket_id != clean_len:
				active_scene.length_bucket_id = clean_len
				var lb_meta := scene_catalog.get_length_bucket(clean_len)
				if lb_meta != null and active_scene.custom_track != null:
					active_scene.custom_track.length_meters = lb_meta.default_meters
				if active_scene.overrides.has("track") and active_scene.overrides["track"] is Dictionary:
					(active_scene.overrides["track"] as Dictionary).erase("lengthMeters")
				changed = true

	var raw_width: Variant = SceneLoader._pick(combo_dict, "width", "widthBucketId", null)
	if raw_width is String:
		var clean_width := SceneLoader._to_clean_string(raw_width, "", 24)
		if not clean_width.is_empty() and scene_catalog.has_width_bucket(clean_width):
			has_valid_key = true
			if active_scene.width_bucket_id != clean_width:
				active_scene.width_bucket_id = clean_width
				var wb_meta := scene_catalog.get_width_bucket(clean_width)
				if wb_meta != null and active_scene.custom_track != null:
					active_scene.custom_track.width_meters = wb_meta.default_meters
				if active_scene.overrides.has("track") and active_scene.overrides["track"] is Dictionary:
					(active_scene.overrides["track"] as Dictionary).erase("widthMeters")
				changed = true

	var raw_track_cfg: Variant = SceneLoader._pick(combo_dict, "trackConfig", "track_config", null)
	if raw_track_cfg is Dictionary:
		has_valid_key = true
		var merged_tc := active_scene.track_config.duplicate(true)
		var patch_tc := raw_track_cfg as Dictionary
		for k in patch_tc.keys():
			merged_tc[k] = patch_tc[k]
		if active_scene.track_config != merged_tc:
			active_scene.track_config = merged_tc
			changed = true

	if not has_valid_key or not changed:
		return false

	active_scene = SceneLoader.resolve_scene(active_scene, scene_catalog)
	if lighting_updated:
		lighting_changed.emit(active_scene.lighting_mode)
		visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)
	scene_combo_changed.emit(
		active_scene.stage_id,
		active_scene.event_id,
		active_scene.finale_id
	)
	if not in_garage:
		reset_round()
	_publish_remote_state()
	return true


func _pick_compatible_event_for_stage(stage_meta: SceneCatalogLoader.StageMeta) -> SceneCatalogLoader.EventMeta:
	if scene_catalog == null or stage_meta == null:
		return null
	var default_ev := scene_catalog.get_event(SceneCatalogLoader.DEFAULT_EVENT_ID)
	if default_ev != null and EnvelopeResolver.is_stage_allowed_for_event(stage_meta, default_ev, scene_catalog):
		return default_ev
	for ev in scene_catalog.events:
		if ev != null and EnvelopeResolver.is_stage_allowed_for_event(stage_meta, ev, scene_catalog):
			return ev
	return null


func get_active_finale_binding() -> String:
	if active_finale_controller != null:
		return active_finale_binding
	if active_scene == null:
		return SceneCatalogLoader.BINDING_NATIVE
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	var effective_finale := finale_controller_registry.resolve_finale_id(
		active_scene.finale_id,
		active_scene,
		course
	)
	return scene_catalog.resolve_finale_binding(active_scene.stage_id, effective_finale)


func get_active_finale_controller() -> FinaleController:
	return active_finale_controller


func get_active_finale_pad() -> LocationBlueprint.FinalePadSlot:
	return _finale_runtime_ctx.finale_pad


func reset_round(new_seed: Variant = null) -> void:
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	if active_scene == null:
		active_scene = SceneLoader.get_default_factory_scene(scene_catalog)

	if new_seed != null:
		current_seed = int(new_seed)
	elif active_scene.locked_seed != null:
		current_seed = int(active_scene.locked_seed)
	else:
		current_seed = _rng.next_int(1, 0x7FFFFFFF)

	_round_counter += 1
	_finale_banner_emitted = false
	_finale_banner_refresh_accum = 0.0
	_post_finale_hold_remaining = 0.0
	_pending_round_advance = false
	var grid_salt: int = (current_seed ^ (_round_counter * 0x9E3779B1)) & 0x7FFFFFFF
	_grid_rng.set_state(grid_salt)

	active_resolved_envelope = EnvelopeResolver.resolve_round_envelope(
		active_scene,
		scene_catalog,
		_max_active_cars,
		_grid_rng
	)

	var active_event_meta := scene_catalog.get_event(active_resolved_envelope.event_id)
	var active_stage_meta := scene_catalog.get_stage(active_resolved_envelope.stage_id)
	var active_track_type_meta := scene_catalog.get_track_type(active_resolved_envelope.track_type_id)
	var active_style_meta := scene_catalog.get_track_style(active_resolved_envelope.track_style_id)

	var bp_id := active_resolved_envelope.stage_id if blueprint_registry.has_blueprint(active_resolved_envelope.stage_id) else SceneCatalogLoader.DEFAULT_STAGE_ID
	active_blueprint = blueprint_registry.get_blueprint(bp_id)
	active_rule_set = rule_registry.get_rule_set(active_resolved_envelope.event_id, scene_catalog)

	var req_min_len: float = active_resolved_envelope.min_length
	var req_max_len: float = active_resolved_envelope.max_length
	var active_len_bucket := scene_catalog.get_length_bucket(active_resolved_envelope.length_bucket_id)
	if active_len_bucket != null:
		req_min_len = maxf(req_min_len, float(active_len_bucket.min_meters))
		req_max_len = minf(req_max_len, float(active_len_bucket.max_meters))
		if req_min_len > req_max_len:
			req_min_len = active_resolved_envelope.min_length
			req_max_len = active_resolved_envelope.max_length

	_course_req.reset()
	_course_req.topology = active_resolved_envelope.topology
	_course_req.min_length = req_min_len
	_course_req.max_length = req_max_len
	_course_req.min_width_meters = active_resolved_envelope.min_width_meters
	_course_req.max_width_meters = active_resolved_envelope.max_width_meters
	_course_req.preferred_width_meters = active_resolved_envelope.width_meters
	_course_req.elevation_profile = active_resolved_envelope.elevation_profile
	_course_req.resolved_style_id = active_resolved_envelope.track_style_id
	if active_rule_set != null:
		active_rule_set.configure_course_request(_course_req, active_scene)

	active_finale_controller = finale_controller_registry.get_controller(
		active_resolved_envelope.finale_id,
		active_scene,
		null
	)
	active_finale_binding = FinaleControllerRegistry.resolve_binding(active_finale_controller, active_blueprint)
	var finale_endcap: FinaleTypes.FinaleEndcapSpec = (
		active_finale_controller.get_endcap_spec(active_finale_binding)
		if active_finale_controller != null
		else null
	)

	var resolved_rail_h: float = (
		active_scene.custom_track.rail_height_meters
		if active_scene.custom_track != null
		else (active_track_type_meta.default_rail_height_meters if active_track_type_meta != null else 0.36)
	)
	var eff_topology: String = _course_req.topology
	var eff_width: float = active_resolved_envelope.width_meters
	var eff_min_len: float = _course_req.min_length
	var eff_max_len: float = _course_req.max_length
	var sb := sandbox_overrides
	if sb != null:
		if sb.closed_loop_override == 0:
			eff_topology = "sprint"
		elif sb.closed_loop_override == 1:
			eff_topology = "circuit"
		if sb.track_width > 0.0:
			eff_width = TrackGeometry.clamp_track_width(sb.track_width)
		if sb.length_m > 0.0:
			eff_min_len = sb.length_m
			eff_max_len = sb.length_m

	if sb != null and sb.track_source != "scene":
		var synth_len: float = sb.length_m if sb.length_m > 0.0 else clampf((eff_min_len + eff_max_len) * 0.5, 240.0, 1200.0)
		var synth_closed: bool = (eff_topology == "circuit")
		course = LabTrackBuilder.build(
			sb.track_source,
			synth_len,
			eff_width,
			current_seed,
			synth_closed,
			active_resolved_envelope.car_width_meters,
			active_blueprint
		)
		if course != null:
			course.location_id = active_resolved_envelope.stage_id
			course.track_type_id = active_resolved_envelope.track_type_id
			if sb.hazards_override == 1:
				TrackHazards.apply_hazards(
					course,
					10,
					2,
					current_seed,
					synth_closed,
					24.0,
					course.total_length - 18.0,
					-1.0,
					0.0,
					PackedStringArray([OilSlickHazard.KIND, BoosterGateHazard.KIND])
				)
	else:
		course = TrackGenerator.resolve_course(
			active_resolved_envelope.track_style_id,
			"random",
			current_seed,
			endless_stage,
			eff_width,
			active_scene.custom_track,
			active_blueprint,
			eff_topology,
			finale_endcap,
			eff_min_len,
			eff_max_len,
			_course_req.elevation_profile,
			active_resolved_envelope.track_type_id,
			resolved_rail_h,
			active_resolved_envelope.car_width_meters,
			active_resolved_envelope.finale_id
		)

	var is_custom_fleet := active_scene.fleet_id == "custom" and not active_scene.custom_fleet_slots.is_empty()
	var cast_alloc := active_resolved_envelope.cast_allocation
	if sb != null and sb.roster_preset != "scene":
		var sb_roster := LabPresets.build_roster(sb.roster_preset)
		racers = StartingGrid.create_starting_grid(
			course,
			sb_roster[0],
			sb_roster.size(),
			false,
			_grid_rng,
			sb_roster,
			active_scene.physics,
			false,
			0
		)
		if sb.roster_preset == "pursuit-1v1":
			active_rule_set = BuiltinRuleSets.PursuitRuleSet.new()
	elif cast_alloc != null and not cast_alloc.roster.is_empty():
		var target_count: int = clampi(mini(active_resolved_envelope.car_count, _max_active_cars), 1, 16)
		var driver_idx := 0
		if is_custom_fleet:
			var pinned_slot := CarSlotResolver.find_driver_slot_index(active_scene.custom_fleet_slots)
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
			active_scene.physics,
			true,
			driver_idx
		)
	else:
		racers = StartingGrid.build_starting_grid(course, active_scene, _grid_rng, null, _max_active_cars)

	if active_rule_set != null:
		active_rule_set.prepare_grid(racers, course, active_scene.rule_config)

	var show_mode := active_rule_set.is_show_mode() if active_rule_set != null else false
	if cast_alloc != null:
		for i in range(mini(racers.size(), cast_alloc.assignments.size())):
			var gr := racers[i] as StartingGrid.GridRacerState
			var asn := cast_alloc.assignments[i]
			if gr != null and asn != null:
				gr.team_id = asn.team_id
				if not show_mode and not asn.role_id.is_empty() and asn.role_id != "auto":
					gr.role_id = asn.role_id

	# Hydrate all declarative EventMeta bricks into _rule_ctx and StartingGrid formation/startState
	_hydrate_declarative_event_bricks(active_event_meta, cast_alloc, show_mode, is_custom_fleet)
	if sb != null:
		_apply_sandbox_post_grid_overrides(sb, show_mode)

	active_finale_controller = finale_controller_registry.get_controller(
		active_resolved_envelope.finale_id,
		active_scene,
		course
	)
	active_finale_binding = FinaleControllerRegistry.resolve_binding(active_finale_controller, active_blueprint)

	_rebuild_sorted_and_interp_buffers()

	fixed_step.reset()
	sim_step.reset_ai_cache()
	sim_step.ensure_capacity(racers.size())
	sim_step.clear_events(racers.size())
	var init_ev_id: String = active_resolved_envelope.event_id if active_resolved_envelope != null else (active_scene.event_id if active_scene != null else "")
	var init_ev_meta: SceneCatalogLoader.EventMeta = scene_catalog.get_event(init_ev_id) if (scene_catalog != null and not init_ev_id.is_empty()) else null
	sim_v2.blueprint = active_blueprint
	sim_v2.wrap_open_end = (sb != null and sb.closed_loop_override == 1 and course != null and not Wheel3DPhysics._is_geometrically_closed(course))
	sim_v2.reset_round(racers, course, active_scene, current_seed, resolve_pack_catch_up(active_scene, init_ev_meta))
	if not wheel3d_overrides.is_empty():
		sim_v2.apply_config_overrides(wheel3d_overrides)
	if not focused_racer_id.is_empty():
		var still_present: bool = false
		for r_chk in racers:
			if r_chk != null and r_chk.id == focused_racer_id:
				still_present = true
				break
		if not still_present:
			focused_racer_id = ""
			focused_racer_changed.emit("")
	course_camera_network = CourseCameraNetwork.build(course, active_blueprint)
	FixedStep.capture_racer_poses_into(racers, fixed_step.prev_poses_buf)
	_cam_interp.prev_poses = fixed_step.prev_poses_buf.data
	_cam_interp.interp_alpha = 1.0

	_auto_camera_bias.reset()
	if active_track_type_meta != null:
		_auto_camera_bias.multiply_from_dict(active_track_type_meta.auto_camera_bias)
	if active_style_meta != null:
		_auto_camera_bias.multiply_from_dict(active_style_meta.auto_camera_bias)
	if active_stage_meta != null:
		_auto_camera_bias.multiply_from_dict(active_stage_meta.auto_camera_bias)
	if active_event_meta != null:
		_auto_camera_bias.multiply_from_dict(active_event_meta.auto_camera_bias)

	var has_clear_trait: bool = active_track_type_meta != null and active_track_type_meta.traits.has("clear-end-section")
	var tc: Dictionary = active_scene.track_config if active_scene != null else {}
	var surf_mode: String = str(tc.get("surfaceMode", "hybrid-clear")).strip_edges().to_lower()
	if surf_mode == "full-solid":
		_cached_has_clear_end_section = false
		_cached_clear_end_ratio = 0.0
	elif surf_mode == "full-clear":
		_cached_has_clear_end_section = true
		_cached_clear_end_ratio = 1.0
	elif has_clear_trait:
		_cached_has_clear_end_section = true
		_cached_clear_end_ratio = clampf(float(tc.get("clearEndRatio", 0.30)), 0.15, 0.55)
	else:
		_cached_has_clear_end_section = false
		_cached_clear_end_ratio = 0.0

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

	camera_director.reset()

	_finale_runtime_ctx.reset_round_state()
	_finale_runtime_ctx.finale_pad = null
	_finale_runtime_ctx.course = course
	_finale_runtime_ctx.blueprint = active_blueprint
	_finale_runtime_ctx.binding = active_finale_binding
	_finale_runtime_ctx.finale_config = active_scene.finale_config if active_scene != null else {}
	_finale_runtime_ctx.physics_config = active_scene.physics if active_scene != null else null
	_finale_runtime_ctx.racers = racers
	_finale_runtime_ctx.is_show_mode = show_mode
	_finale_runtime_ctx.endless_stage = endless_stage
	_finale_runtime_ctx.finale_pad = FinaleController.resolve_finale_pad(_finale_runtime_ctx)
	if active_finale_controller != null:
		active_finale_controller.prepare_round(_finale_runtime_ctx)

	race_time = 0.0
	last_race_snapshot = null

	_sync_sub_step_params()
	_update_camera_frame(0.0, 16.0 / 9.0)
	_pause_camera_dirty = false
	if not _skip_history_push:
		_push_round_history(active_scene, current_seed)
	course_built.emit(course, racers)


static func _parse_brick_spec(raw: String, default_param: float = 0.0) -> Dictionary:
	var trimmed := raw.strip_edges()
	var colon_idx := trimmed.find(":")
	if colon_idx < 0:
		return {"mode": trimmed, "sub": "", "param": default_param}
	var mode_str := trimmed.substr(0, colon_idx).strip_edges()
	var rest := trimmed.substr(colon_idx + 1).strip_edges()
	var param_val := rest.to_float() if rest.is_valid_float() else default_param
	return {"mode": mode_str, "sub": rest, "param": param_val}


static func _find_cast_group_team_id(cast_groups: Array, group_id: String) -> int:
	if group_id.is_empty():
		return 0
	for i in range(cast_groups.size()):
		var g: Variant = cast_groups[i]
		if g is Dictionary and str((g as Dictionary).get("id", "")).strip_edges() == group_id:
			return i
	return 0


static func resolve_pack_catch_up(
	scene: SceneTypes.SceneData,
	event_meta: SceneCatalogLoader.EventMeta = null
) -> bool:
	if scene != null and scene.rule_config != null and scene.rule_config.has("packCatchUp"):
		var raw_v: Variant = scene.rule_config["packCatchUp"]
		if raw_v is bool:
			return bool(raw_v)
	if event_meta != null and event_meta.default_rule_config.has("packCatchUp"):
		return bool(event_meta.default_rule_config["packCatchUp"])
	return true


func _hydrate_declarative_event_bricks(
	event_meta: SceneCatalogLoader.EventMeta,
	cast_alloc: EnvelopeResolver.CastAllocationResult,
	show_mode: bool,
	is_custom_fleet: bool
) -> void:
	_rule_ctx.reset_declarative_rules()
	_rule_ctx.reset_round_timers()
	_rule_ctx.racers = racers
	_rule_ctx.course = course
	_rule_ctx.rule_config = active_scene.rule_config if active_scene != null else {}
	_rule_ctx.pack_catch_up = resolve_pack_catch_up(active_scene, event_meta)

	# Populate zero-GC per-team modifiers from CastAllocationResult (or EventMeta.cast_groups)
	if cast_alloc != null:
		var seen_teams: Dictionary = {}
		for asn in cast_alloc.assignments:
			if asn != null and not seen_teams.has(asn.team_id):
				seen_teams[asn.team_id] = true
				_rule_ctx.set_team_modifiers(asn.team_id, asn.modifiers)
	elif event_meta != null:
		for gi in range(event_meta.cast_groups.size()):
			var g: Variant = event_meta.cast_groups[gi]
			if g is Dictionary:
				var mods := PackedStringArray()
				var raw_m: Variant = (g as Dictionary).get("modifiers", [])
				if raw_m is Array:
					for m in raw_m as Array:
						mods.append(str(m))
				_rule_ctx.set_team_modifiers(gi, mods)

	if event_meta == null:
		return

	var cfg := _rule_ctx.rule_config

	# Formation & start state
	var placement_parsed := _parse_brick_spec(event_meta.placement, 12.0)
	var placement_mode: String = str(placement_parsed["mode"])
	if placement_mode.is_empty():
		placement_mode = "centered-grid"
	var head_start_m: float = float(cfg.get("headStartMeters", placement_parsed["param"]))
	if active_rule_set is BuiltinRuleSets.PursuitRuleSet:
		if cfg.has("placement"):
			placement_mode = str(cfg["placement"]).strip_edges().to_lower()
		else:
			placement_mode = "head-start" if (absi(course.seed if course != null else 12345) % 2) != 0 else "split-rows"
		if placement_mode.begins_with("head-start"):
			head_start_m = 18.0
	var start_state_parsed := _parse_brick_spec(event_meta.start_state, 14.0)
	var start_state_mode: String = str(start_state_parsed["mode"])
	if start_state_mode.is_empty():
		start_state_mode = "standing"
	var cruise_speed: float = float(cfg.get("rollingSpeed", start_state_parsed["param"] if start_state_mode == "rolling" else 14.0))
	var drop_height: float = float(cfg.get("dropHeight", start_state_parsed["param"] if start_state_mode == "drop-in" else 2.6))
	if show_mode:
		if active_rule_set is BuiltinRuleSets.ShowRuleSet:
			(active_rule_set as BuiltinRuleSets.ShowRuleSet).bind_context(_rule_ctx)
	elif placement_mode != "centered-grid" or start_state_mode != "standing":
		StartingGrid.apply_formation_and_start_state(
			racers,
			course,
			placement_mode,
			start_state_mode,
			head_start_m,
			0,
			cruise_speed,
			drop_height
		)

	# Takeoff scheduler
	var takeoff_parsed := _parse_brick_spec(event_meta.takeoff, 1.0)
	var takeoff_mode: String = str(takeoff_parsed["mode"])
	if takeoff_mode.is_empty():
		takeoff_mode = "simultaneous"
	_rule_ctx.takeoff_mode = takeoff_mode
	_rule_ctx.takeoff_param_sec = maxf(0.25, float(cfg.get("takeoffDelaySec", takeoff_parsed["param"])))
	if not show_mode:
		if takeoff_mode == "staggered":
			for i in range(racers.size()):
				var gr := racers[i] as StartingGrid.GridRacerState
				if gr != null:
					gr.waiting_to_start = (i > 0)
			_rule_ctx.takeoff_next_index = 1
		elif takeoff_mode == "waves":
			for i in range(racers.size()):
				var gr := racers[i] as StartingGrid.GridRacerState
				if gr != null:
					gr.waiting_to_start = (gr.team_id > 0)

	# Boundaries, OOB, Collisions
	_rule_ctx.boundary_mode = event_meta.boundaries if not event_meta.boundaries.is_empty() else "inherit"
	_rule_ctx.oob_mode = event_meta.oob if not event_meta.oob.is_empty() else "respawn"
	var col_mode := event_meta.collisions if not event_meta.collisions.is_empty() else "standard-bounce"
	_rule_ctx.collision_mode = col_mode
	_rule_ctx.ghost_collisions = (col_mode == "ghost")

	# Finish trigger & time limits / laps
	var trig_parsed := _parse_brick_spec(event_meta.finish_trigger, 0.0)
	var trig_mode: String = str(trig_parsed["mode"])
	if trig_mode.is_empty():
		trig_mode = "cross-line"
	_rule_ctx.finish_trigger = trig_mode
	if trig_mode == "n-laps":
		_rule_ctx.target_laps = BuiltinRuleSets.CircuitRuleSet.resolve_target_laps(cfg)
	elif trig_mode == "time-limit":
		var default_t := float(trig_parsed["param"]) if float(trig_parsed["param"]) > 0.0 else 45.0
		_rule_ctx.time_limit_sec = maxf(5.0, float(cfg.get("timeLimitSec", cfg.get("durationSec", default_t))))
	elif cfg.has("timeLimitSec") or cfg.has("durationSec"):
		var raw_t := float(cfg.get("timeLimitSec", cfg.get("durationSec", 0.0)))
		if raw_t > 0.0:
			_rule_ctx.time_limit_sec = raw_t

	# Periodic elimination
	var elim_parsed := _parse_brick_spec(event_meta.periodic_elimination, 8.0)
	var elim_mode: String = str(elim_parsed["mode"])
	_rule_ctx.periodic_elim_mode = elim_mode if not elim_mode.is_empty() else "none"
	_rule_ctx.periodic_elim_param_sec = maxf(1.0, float(cfg.get("eliminationIntervalSec", elim_parsed["param"])))
	_rule_ctx.periodic_elim_grace_sec = maxf(0.0, float(cfg.get("eliminationGraceSec", 4.0)))

	# Round end condition
	var end_parsed := _parse_brick_spec(event_meta.round_end, 0.0)
	var end_mode: String = str(end_parsed["mode"])
	_rule_ctx.round_end_mode = end_mode if not end_mode.is_empty() else "all-done"
	if end_mode == "group-resolved":
		_rule_ctx.target_group_team_id = _find_cast_group_team_id(event_meta.cast_groups, str(end_parsed["sub"]))

	# Scoring mode & metric
	var score_parsed := _parse_brick_spec(event_meta.scoring, 0.0)
	var score_mode: String = str(score_parsed["mode"])
	_rule_ctx.scoring_mode = score_mode if not score_mode.is_empty() else "race-order"
	_rule_ctx.score_metric = str(score_parsed["sub"])

	# Camera focus
	_rule_ctx.focus_mode = event_meta.camera_focus if not event_meta.camera_focus.is_empty() else "pack-or-player"

	# Default player group selection
	var desired_team := _default_player_group_team_id
	if cfg.has("defaultPlayerGroup") and cfg["defaultPlayerGroup"] is String:
		desired_team = _find_cast_group_team_id(event_meta.cast_groups, str(cfg["defaultPlayerGroup"]))
	if cast_alloc != null and not show_mode and not is_custom_fleet:
		_assign_default_player_group(desired_team)


func can_step_prev() -> bool:
	return _history_cursor > 0 and _round_history.size() > 1


func can_step_forward() -> bool:
	return _history_cursor >= 0 and _history_cursor < _round_history.size() - 1


func get_round_history_size() -> int:
	return _round_history.size()


func get_round_history_cursor() -> int:
	return _history_cursor


func prev_round() -> bool:
	if not can_step_prev():
		return false
	_history_cursor -= 1
	var entry: Dictionary = _round_history[_history_cursor]
	var snap_scene := entry.get("scene", null) as SceneTypes.SceneData
	var snap_seed: int = int(entry.get("seed", current_seed))
	if snap_scene == null:
		return false
	_restore_history_snapshot(snap_scene, snap_seed)
	history_changed.emit(can_step_prev(), can_step_forward())
	_publish_remote_state()
	return true


func replay_round() -> void:
	if active_scene == null:
		return
	active_scene.locked_seed = null
	active_scene.overrides.erase("lockedSeed")
	endless_stage += 1
	round_index += 1
	reset_round(_rng.next_int(1, 0x7FFFFFFF))
	_publish_remote_state()


func shuffle_track() -> void:
	replay_round()


func set_replay_pinned(pinned: bool) -> void:
	if replay_pinned == pinned:
		return
	replay_pinned = pinned
	replay_pin_changed.emit(replay_pinned)
	mix_state_changed.emit()
	_publish_remote_state()


func toggle_replay_pinned() -> bool:
	set_replay_pinned(not replay_pinned)
	return replay_pinned


func next_round() -> void:
	if can_step_forward():
		_history_cursor += 1
		var entry: Dictionary = _round_history[_history_cursor]
		var snap_scene := entry.get("scene", null) as SceneTypes.SceneData
		var snap_seed: int = int(entry.get("seed", current_seed))
		if snap_scene != null:
			_restore_history_snapshot(snap_scene, snap_seed)
			history_changed.emit(can_step_prev(), can_step_forward())
			_publish_remote_state()
			return

	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	if builtin_catalog == null:
		builtin_catalog = SceneLoader.load_catalog()
	if active_scene == null:
		active_scene = SceneLoader.clone_scene(builtin_catalog.factory_scene)
	_ensure_mix_recipe()

	if replay_pinned:
		replay_pinned = false
		replay_pin_changed.emit(false)

	round_index += 1
	endless_stage += 1

	var rolled := SurpriseMix.roll_unlocked_mix(
		mix_recipe,
		active_scene,
		_rng,
		scene_catalog,
		_get_user_packs()
	)
	_loading_from_mix_roll = true
	load_scene(rolled)
	_loading_from_mix_roll = false
	mix_state_changed.emit()


func next_scene() -> void:
	next_round()


func is_dim_locked(dim: String) -> bool:
	if mix_recipe == null:
		return false
	return bool(mix_recipe.locks.get(dim, false))


func get_locked_dims() -> PackedStringArray:
	var out := PackedStringArray()
	if mix_recipe == null:
		return out
	for dim in SurpriseMix.ALL_MIX_DIMS:
		if bool(mix_recipe.locks.get(dim, false)):
			out.append(dim)
	return out


func set_dim_locked(dim: String, locked: bool) -> bool:
	if not (dim in SurpriseMix.ALL_MIX_DIMS):
		return false
	_ensure_mix_recipe()
	var was_locked := bool(mix_recipe.locks.get(dim, false))
	if locked:
		mix_recipe.locks[dim] = true
		if active_scene != null:
			_sync_dim_from_active_to_recipe(dim)
	else:
		mix_recipe.locks.erase(dim)
		if dim == SurpriseMix.DIM_FLEET_CHASSIS and active_scene != null and not active_scene.fleet_chassis.is_empty():
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"fleetChassis": ""}, scene_catalog)
			active_scene = SceneLoader.update_scene_toy_box(active_scene, {"fleetChassis": ""}, scene_catalog)
			if not in_garage:
				reset_round()
		elif dim == SurpriseMix.DIM_FLEET_AI_ROLE and active_scene != null and active_scene.fleet_ai_role != "auto":
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"fleetAiRole": "auto"}, scene_catalog)
			active_scene = SceneLoader.update_scene_toy_box(active_scene, {"fleetAiRole": "auto"}, scene_catalog)
			if not in_garage:
				reset_round()
	if active_scene != null:
		active_scene.locks = mix_recipe.locks.duplicate(true)
	if was_locked != locked:
		mix_state_changed.emit()
		_publish_remote_state()
	return true


func unlock_all_mix() -> void:
	_ensure_mix_recipe()
	var had_locks := not mix_recipe.locks.is_empty()
	var had_overrides := (
		active_scene != null
		and (not active_scene.fleet_chassis.is_empty() or active_scene.fleet_ai_role != "auto")
	)
	mix_recipe.locks.clear()
	mix_recipe = SceneLoader.update_scene_toy_box(
		mix_recipe,
		{"fleetChassis": "", "fleetAiRole": "auto"},
		scene_catalog
	)
	if active_scene != null:
		active_scene.locks.clear()
		if had_overrides:
			active_scene = SceneLoader.update_scene_toy_box(
				active_scene,
				{"fleetChassis": "", "fleetAiRole": "auto"},
				scene_catalog
			)
	if replay_pinned:
		replay_pinned = false
		replay_pin_changed.emit(false)
	if had_overrides and not in_garage:
		reset_round()
	if had_locks or had_overrides:
		mix_state_changed.emit()
		_publish_remote_state()


func apply_mix_pick(dim: String, value: Variant, lock_dim: bool = true) -> bool:
	if not (dim in SurpriseMix.ALL_MIX_DIMS):
		return false
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	_ensure_mix_recipe()
	if active_scene == null:
		active_scene = SceneLoader.clone_scene(mix_recipe)

	if not lock_dim:
		return set_dim_locked(dim, false)

	mix_recipe.locks[dim] = true
	var needs_rebuild := _apply_dim_value_to_scene(mix_recipe, dim, value)
	var active_needs_rebuild := _apply_dim_value_to_scene(active_scene, dim, value)
	mix_recipe = SceneLoader.resolve_scene(mix_recipe, scene_catalog)
	active_scene = SceneLoader.resolve_scene(active_scene, scene_catalog)
	active_scene.locks = mix_recipe.locks.duplicate(true)

	# Emit focused change signals
	match dim:
		SurpriseMix.DIM_LIGHTING, SurpriseMix.DIM_LOOK_THEME:
			lighting_changed.emit(active_scene.lighting_mode)
			visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)
		SurpriseMix.DIM_SOUND_PACK:
			sound_pack_changed.emit(active_scene.sound_pack)
		SurpriseMix.DIM_CAMERA_MODE:
			chosen_camera_mode = active_scene.camera_mode
			use_drive_camera = false
			_pause_camera_dirty = true
			camera_mode_changed.emit(active_scene.camera_mode)
		SurpriseMix.DIM_STAGE, SurpriseMix.DIM_EVENT, SurpriseMix.DIM_FINALE:
			scene_combo_changed.emit(active_scene.stage_id, active_scene.event_id, active_scene.finale_id)

	if (needs_rebuild or active_needs_rebuild) and not in_garage:
		reset_round()
	mix_state_changed.emit()
	_publish_remote_state()
	return true


func apply_mix_scene_template(scene_or_dict: Variant) -> void:
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	var fallback := builtin_catalog.factory_scene if builtin_catalog != null else SceneLoader.get_default_factory_scene(scene_catalog)
	var template: SceneTypes.SceneData
	if scene_or_dict is SceneTypes.SceneData:
		template = SceneLoader.sanitize_scene(scene_or_dict as SceneTypes.SceneData, fallback, scene_catalog)
	elif scene_or_dict is Dictionary:
		template = SceneLoader.from_dict_sanitized(scene_or_dict as Dictionary, fallback, scene_catalog)
	else:
		return

	if replay_pinned:
		replay_pinned = false
		replay_pin_changed.emit(false)

	mix_recipe = SceneLoader.clone_scene(template)
	_apply_preferred_camera_to_scene(mix_recipe)
	var target_scene: SceneTypes.SceneData
	if template.auto_variety or template.id == "builtin-everything-random" or not mix_recipe.locks.is_empty():
		target_scene = SurpriseMix.roll_unlocked_mix(
			mix_recipe,
			active_scene if active_scene != null else mix_recipe,
			_rng,
			scene_catalog,
			_get_user_packs()
		)
	else:
		target_scene = SceneLoader.clone_scene(mix_recipe)
	_loading_from_mix_roll = true
	load_scene(target_scene)
	_loading_from_mix_roll = false
	mix_state_changed.emit()


func export_mix_recipe_for_save(custom_name: String = "") -> SceneTypes.SceneData:
	_ensure_mix_recipe()
	var base := SceneLoader.clone_scene(active_scene if active_scene != null else mix_recipe)
	base.built_in = false
	var clean_name := custom_name.strip_edges()
	if not clean_name.is_empty():
		base.name = clean_name
		base.id = ""
	if replay_pinned:
		var all_locks: Dictionary = {}
		for dim in SurpriseMix.CREATIVE_MIX_DIMS:
			all_locks[dim] = true
		if not base.fleet_chassis.is_empty():
			all_locks[SurpriseMix.DIM_FLEET_CHASSIS] = true
		if base.fleet_ai_role != "auto":
			all_locks[SurpriseMix.DIM_FLEET_AI_ROLE] = true
		base.locks = all_locks
	else:
		base.locks = mix_recipe.locks.duplicate(true)
	return base


func restore_mix_recipe(recipe_dict: Dictionary, pinned: bool = false) -> void:
	if recipe_dict.is_empty():
		return
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	var fallback := builtin_catalog.factory_scene if builtin_catalog != null else SceneLoader.get_default_factory_scene(scene_catalog)
	var restored := SceneLoader.from_dict_sanitized(recipe_dict, fallback, scene_catalog)
	mix_recipe = SceneLoader.clone_scene(restored)
	_apply_preferred_camera_to_scene(mix_recipe)
	replay_pinned = pinned
	var target: SceneTypes.SceneData
	if replay_pinned:
		target = SceneLoader.clone_scene(mix_recipe)
	else:
		target = SurpriseMix.roll_unlocked_mix(
			mix_recipe,
			mix_recipe,
			_rng,
			scene_catalog,
			_get_user_packs()
		)
	_loading_from_mix_roll = true
	load_scene(target)
	_loading_from_mix_roll = false
	replay_pin_changed.emit(replay_pinned)
	mix_state_changed.emit()


func _ensure_mix_recipe() -> void:
	if mix_recipe != null:
		return
	if active_scene != null:
		mix_recipe = SceneLoader.clone_scene(active_scene)
	elif builtin_catalog != null and builtin_catalog.factory_scene != null:
		mix_recipe = SceneLoader.clone_scene(builtin_catalog.factory_scene)
	else:
		mix_recipe = SceneLoader.get_default_factory_scene(scene_catalog)


func _get_user_packs() -> Array[Dictionary]:
	if _user_packs_provider.is_valid():
		var res: Variant = _user_packs_provider.call()
		if res is Array:
			var typed: Array[Dictionary] = []
			for item in res as Array:
				if item is Dictionary:
					typed.append(item as Dictionary)
			return typed
	return []


func _push_round_history(scene: SceneTypes.SceneData, seed_val: int) -> void:
	if scene == null:
		return
	if _history_cursor >= 0 and _history_cursor < _round_history.size() - 1:
		_round_history.resize(_history_cursor + 1)
	_round_history.append({
		"scene": SceneLoader.clone_scene(scene),
		"seed": seed_val,
	})
	while _round_history.size() > MAX_ROUND_HISTORY:
		_round_history.remove_at(0)
	_history_cursor = _round_history.size() - 1
	history_changed.emit(can_step_prev(), can_step_forward())


func _restore_history_snapshot(snap_scene: SceneTypes.SceneData, snap_seed: int) -> void:
	active_scene = SceneLoader.clone_scene(snap_scene)
	_apply_preferred_camera_to_scene(active_scene)
	scene_loaded.emit(active_scene)
	lighting_changed.emit(active_scene.lighting_mode)
	siren_changed.emit(active_scene.siren_mode, active_scene.emergency_lights_enabled)
	camera_mode_changed.emit(active_scene.camera_mode)
	variety_changed.emit(active_scene.auto_variety)
	sound_pack_changed.emit(active_scene.sound_pack)
	visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)
	if not in_garage:
		_skip_history_push = true
		reset_round(snap_seed)
		_skip_history_push = false


func _sync_dim_from_active_to_recipe(dim: String) -> void:
	if mix_recipe == null or active_scene == null:
		return
	match dim:
		SurpriseMix.DIM_STAGE:
			mix_recipe.stage_id = active_scene.stage_id
		SurpriseMix.DIM_LIGHTING:
			mix_recipe.lighting_mode = active_scene.lighting_mode
		SurpriseMix.DIM_LOOK_THEME:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"lookThemeId": active_scene.look_theme_id}, scene_catalog)
		SurpriseMix.DIM_EVENT:
			mix_recipe.event_id = active_scene.event_id
			mix_recipe.rule_config = active_scene.rule_config.duplicate(true)
		SurpriseMix.DIM_FINALE:
			mix_recipe.finale_id = active_scene.finale_id
			mix_recipe.finale_config = active_scene.finale_config.duplicate(true)
		SurpriseMix.DIM_TRACK_TYPE:
			mix_recipe.track_type_id = active_scene.track_type_id
			mix_recipe.track_config = active_scene.track_config.duplicate(true)
		SurpriseMix.DIM_TRACK_STYLE:
			mix_recipe.track_style_id = active_scene.track_style_id
		SurpriseMix.DIM_LENGTH:
			mix_recipe.length_bucket_id = active_scene.length_bucket_id
		SurpriseMix.DIM_WIDTH:
			mix_recipe.width_bucket_id = active_scene.width_bucket_id
		SurpriseMix.DIM_ELEVATION:
			mix_recipe.elevation = active_scene.elevation
		SurpriseMix.DIM_HAZARDS:
			if active_scene.custom_track != null:
				var ov_t: Dictionary = (mix_recipe.overrides.get("track", {}) as Dictionary).duplicate(true) if mix_recipe.overrides.get("track", null) is Dictionary else {}
				ov_t["hazards"] = active_scene.custom_track.hazards
				ov_t["narrowings"] = active_scene.custom_track.narrowings
				var dis_arr: Array[String] = []
				for d in active_scene.custom_track.disabled_hazards:
					dis_arr.append(d)
				ov_t["disabledHazards"] = dis_arr
				mix_recipe.overrides["track"] = ov_t
		SurpriseMix.DIM_FLEET:
			var fp: Dictionary = {"fleetId": active_scene.fleet_id}
			if active_scene.fleet_id == "custom":
				var sl_arr: Array = []
				for sl in active_scene.custom_fleet_slots:
					if sl != null:
						sl_arr.append(sl.to_dict())
				fp["customFleetSlots"] = sl_arr
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, fp, scene_catalog)
		SurpriseMix.DIM_CAR_COUNT:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"carCount": active_scene.car_count}, scene_catalog)
		SurpriseMix.DIM_CAR_SIZE:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"carSize": active_scene.car_size_bucket_id}, scene_catalog)
		SurpriseMix.DIM_FLEET_CHASSIS:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"fleetChassis": active_scene.fleet_chassis}, scene_catalog)
		SurpriseMix.DIM_FLEET_AI_ROLE:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"fleetAiRole": active_scene.fleet_ai_role}, scene_catalog)
		SurpriseMix.DIM_PHYSICS_PROFILE:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"physicsProfileId": active_scene.physics_profile_id}, scene_catalog)
		SurpriseMix.DIM_SOUND_PACK:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"soundPackId": active_scene.sound_pack}, scene_catalog)
		SurpriseMix.DIM_CAMERA_MODE:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"cameraMode": active_scene.camera_mode}, scene_catalog)
		SurpriseMix.DIM_SIM_SPEED:
			mix_recipe = SceneLoader.update_scene_toy_box(mix_recipe, {"simSpeed": active_scene.sim_speed}, scene_catalog)


func _apply_dim_value_to_scene(target: SceneTypes.SceneData, dim: String, value: Variant) -> bool:
	if target == null:
		return false
	match dim:
		SurpriseMix.DIM_STAGE:
			var sid := str(value).strip_edges()
			if scene_catalog.has_stage(sid):
				target.stage_id = sid
				var st_meta := scene_catalog.get_stage(sid)
				var ev_meta := scene_catalog.get_event(target.event_id)
				if not EnvelopeResolver.is_stage_allowed_for_event(st_meta, ev_meta, scene_catalog):
					var compat := _pick_compatible_event_for_stage(st_meta)
					if compat != null:
						target.event_id = compat.id
				return true
		SurpriseMix.DIM_LIGHTING:
			var lmode := str(value).strip_edges()
			if lmode in DomainTypes.LIGHTING_MODES:
				target.lighting_mode = lmode
				target.overrides.erase("visuals")
				if not bool(mix_recipe.locks.get(SurpriseMix.DIM_LOOK_THEME, false)):
					var theme := scene_catalog.get_default_look_theme_for_lighting(lmode)
					if theme != null:
						var tb := _ensure_toy_box_dict(target)
						tb["lookThemeId"] = theme.id
				return false
		SurpriseMix.DIM_LOOK_THEME:
			var lid := str(value).strip_edges()
			if scene_catalog.has_look_theme(lid):
				var tb := _ensure_toy_box_dict(target)
				tb["lookThemeId"] = lid
				target.overrides.erase("visuals")
				var lt_meta := scene_catalog.get_look_theme(lid)
				if lt_meta != null and not bool(mix_recipe.locks.get(SurpriseMix.DIM_LIGHTING, false)) and lt_meta.lighting_mode in DomainTypes.LIGHTING_MODES:
					target.lighting_mode = lt_meta.lighting_mode
				return false
		SurpriseMix.DIM_EVENT:
			var eid := str(value).strip_edges()
			if scene_catalog.has_event(eid):
				target.event_id = eid
				var em := scene_catalog.get_event(eid)
				if em != null:
					target.rule_config = em.default_rule_config.duplicate(true)
				return true
		SurpriseMix.DIM_FINALE:
			var fid := str(value).strip_edges()
			if scene_catalog.has_finale(fid):
				target.finale_id = fid
				var fm := scene_catalog.get_finale(fid)
				if fm != null:
					target.finale_config = fm.default_finale_config.duplicate(true)
				return true
		SurpriseMix.DIM_TRACK_TYPE:
			var tid := str(value).strip_edges()
			if scene_catalog.has_track_type(tid):
				target.track_type_id = tid
				var tt := scene_catalog.get_track_type(tid)
				if tt != null:
					target.track_config = tt.default_track_config.duplicate(true)
				return true
		SurpriseMix.DIM_TRACK_STYLE:
			var ts := str(value).strip_edges()
			if ts == "custom" or scene_catalog.has_track_style(ts):
				target.track_style_id = ts
				return true
		SurpriseMix.DIM_LENGTH:
			var lb := str(value).strip_edges()
			if scene_catalog.has_length_bucket(lb):
				target.length_bucket_id = lb
				if target.overrides.has("track") and target.overrides["track"] is Dictionary:
					(target.overrides["track"] as Dictionary).erase("lengthMeters")
				return true
		SurpriseMix.DIM_WIDTH:
			var wb := str(value).strip_edges()
			if scene_catalog.has_width_bucket(wb):
				target.width_bucket_id = wb
				if target.overrides.has("track") and target.overrides["track"] is Dictionary:
					(target.overrides["track"] as Dictionary).erase("widthMeters")
				return true
		SurpriseMix.DIM_ELEVATION:
			var el := str(value).strip_edges()
			if el == "any" or scene_catalog.has_elevation(el):
				target.elevation = el
				if target.custom_track != null:
					target.custom_track.elevation_profile = el
				var ov_tr: Dictionary = (target.overrides.get("track", {}) as Dictionary).duplicate(true) if target.overrides.get("track", null) is Dictionary else {}
				ov_tr["elevationProfile"] = el
				target.overrides["track"] = ov_tr
				return true
		SurpriseMix.DIM_HAZARDS:
			var ov_tr: Dictionary = (target.overrides.get("track", {}) as Dictionary).duplicate(true) if target.overrides.get("track", null) is Dictionary else {}
			if value is int or value is float:
				ov_tr["hazards"] = clampi(int(value), 0, 10)
			elif value is Dictionary:
				var hd := value as Dictionary
				if hd.has("hazards"):
					ov_tr["hazards"] = clampi(int(hd["hazards"]), 0, 10)
				if hd.has("narrowings"):
					ov_tr["narrowings"] = clampi(int(hd["narrowings"]), 0, 10)
				if hd.has("disabledHazards"):
					ov_tr["disabledHazards"] = hd["disabledHazards"]
			target.overrides["track"] = ov_tr
			return true
		SurpriseMix.DIM_FLEET:
			var tb := _ensure_toy_box_dict(target)
			target.overrides.erase("customFleetSlots")
			if value is String:
				var fl := str(value).strip_edges()
				if scene_catalog.has_fleet(fl):
					tb["fleetId"] = fl
					tb.erase("customFleetSlots")
					var fm := scene_catalog.get_fleet(fl)
					if fm != null and target.siren_mode != "off":
						tb["sirenMode"] = "smart" if fm.has_sirens else "off"
					return true
			elif value is Dictionary:
				var fd := value as Dictionary
				var fl := str(fd.get("fleetId", "custom")).strip_edges()
				tb["fleetId"] = fl
				if fd.has("customFleetSlots") and fd["customFleetSlots"] is Array:
					tb["customFleetSlots"] = (fd["customFleetSlots"] as Array).duplicate(true)
				if fd.has("carCount") and not bool(mix_recipe.locks.get(SurpriseMix.DIM_CAR_COUNT, false)):
					tb["carCount"] = clampi(int(fd["carCount"]), 1, 16)
				return true
		SurpriseMix.DIM_CAR_COUNT:
			var tb := _ensure_toy_box_dict(target)
			tb["carCount"] = clampi(int(value), 1, 16)
			return true
		SurpriseMix.DIM_CAR_SIZE:
			var sz := str(value).strip_edges()
			if scene_catalog.has_car_size_bucket(sz):
				var tb := _ensure_toy_box_dict(target)
				tb["carSize"] = sz
				target.overrides.erase("carWidthMeters")
				return true
		SurpriseMix.DIM_FLEET_CHASSIS:
			var ch := str(value).strip_edges()
			var tb := _ensure_toy_box_dict(target)
			if ch.is_empty():
				tb.erase("fleetChassis")
				return true
			if scene_catalog.has_chassis(ch):
				tb["fleetChassis"] = ch
				return true
		SurpriseMix.DIM_FLEET_AI_ROLE:
			var ar := str(value).strip_edges()
			var tb := _ensure_toy_box_dict(target)
			if ar.is_empty() or ar == "auto":
				tb.erase("fleetAiRole")
				return true
			if ar == "random" or scene_catalog.has_ai_role(ar):
				tb["fleetAiRole"] = ar
				return true
		SurpriseMix.DIM_PHYSICS_PROFILE:
			var pp := str(value).strip_edges()
			if scene_catalog.has_physics_profile(pp):
				var tb := _ensure_toy_box_dict(target)
				tb["physicsProfileId"] = pp
				target.overrides.erase("physics")
				return true
		SurpriseMix.DIM_SOUND_PACK:
			var sp := str(value).strip_edges()
			if scene_catalog.has_sound_pack(sp):
				var tb := _ensure_toy_box_dict(target)
				tb["soundPackId"] = sp
				return false
		SurpriseMix.DIM_CAMERA_MODE:
			var cm := str(value).strip_edges()
			if cm in DomainTypes.CAMERA_MODES:
				var tb := _ensure_toy_box_dict(target)
				tb["cameraMode"] = cm
				return false
		SurpriseMix.DIM_SIM_SPEED:
			var tb := _ensure_toy_box_dict(target)
			tb["simSpeed"] = SceneCatalogLoader.clamp_sim_speed(float(value), target.sim_speed)
			return false
	return false


static func _ensure_toy_box_dict(target: SceneTypes.SceneData) -> Dictionary:
	if target.toy_box is Dictionary:
		return target.toy_box as Dictionary
	var next_tb: Dictionary = {}
	if target.toy_box is String and not (target.toy_box as String).is_empty():
		next_tb["id"] = str(target.toy_box)
	target.toy_box = next_tb
	return next_tb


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


func get_preferred_camera_mode() -> String:
	return chosen_camera_mode if not chosen_camera_mode.is_empty() else "auto"


func _apply_preferred_camera_to_scene(scene: SceneTypes.SceneData) -> void:
	if scene == null:
		return
	var preferred: String = get_preferred_camera_mode()
	scene.camera_mode = preferred
	if scene.toy_box is Dictionary:
		(scene.toy_box as Dictionary)["cameraMode"] = preferred


func set_camera_mode(mode: String) -> void:
	if active_scene == null or not (mode in DomainTypes.CAMERA_MODES):
		return
	var chosen_changed := chosen_camera_mode != mode
	var mode_changed := active_scene.camera_mode != mode
	var was_drive_cam := use_drive_camera
	chosen_camera_mode = mode
	if not mode_changed and not was_drive_cam and not chosen_changed:
		return
	use_drive_camera = false
	active_scene.camera_mode = mode
	if active_scene.toy_box is Dictionary:
		(active_scene.toy_box as Dictionary)["cameraMode"] = mode
	if mix_recipe != null:
		mix_recipe.camera_mode = mode
		if mix_recipe.toy_box is Dictionary:
			(mix_recipe.toy_box as Dictionary)["cameraMode"] = mode
	if is_paused:
		camera_director.cam_initialized = false
		camera_director.initialized = false
	_pause_camera_dirty = true
	camera_mode_changed.emit(mode)
	_publish_remote_state()


func set_siren_mode(mode: String, lights_enabled: Variant = null) -> void:
	if active_scene == null:
		return
	var changed := false
	if mode in DomainTypes.SIREN_MODES and active_scene.siren_mode != mode:
		active_scene.siren_mode = mode
		changed = true
	if lights_enabled is bool and active_scene.emergency_lights_enabled != bool(lights_enabled):
		active_scene.emergency_lights_enabled = bool(lights_enabled)
		changed = true
	if changed:
		siren_changed.emit(active_scene.siren_mode, active_scene.emergency_lights_enabled)
		_publish_remote_state()


func set_sim_speed(speed: float) -> void:
	if active_scene == null or not is_finite(speed):
		return
	var clamped := SceneCatalogLoader.clamp_sim_speed(speed, active_scene.sim_speed)
	active_scene.sim_speed = clamped
	_publish_remote_state()


func set_lighting_mode(mode: String) -> void:
	if active_scene == null or not (mode in DomainTypes.LIGHTING_MODES):
		return
	if active_scene.lighting_mode == mode:
		return
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()
	active_scene = SceneLoader.apply_lighting_mode_theme(active_scene, mode, scene_catalog)
	lighting_changed.emit(active_scene.lighting_mode)
	visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)
	_publish_remote_state()


func set_auto_variety(enabled: bool) -> void:
	if active_scene == null or active_scene.auto_variety == enabled:
		return
	active_scene.auto_variety = enabled
	active_scene.overrides["autoVariety"] = enabled
	variety_changed.emit(enabled)
	_publish_remote_state()


func set_sound_pack(pack_id: String) -> void:
	if active_scene == null:
		return
	var normalized := pack_id.strip_edges()
	var cat := SceneCatalogLoader.load_catalog()
	var valid_packs: PackedStringArray = cat.get_sound_pack_ids() if cat != null else PackedStringArray([DomainTypes.DEFAULT_SOUND_PACK_ID])
	if not valid_packs.has(normalized):
		return
	if active_scene.sound_pack == normalized:
		return
	active_scene.sound_pack = normalized
	sound_pack_changed.emit(normalized)
	_publish_remote_state()


func cycle_sound_pack() -> String:
	var cat := SceneCatalogLoader.load_catalog()
	var packs: PackedStringArray = cat.get_sound_pack_ids() if cat != null else PackedStringArray([DomainTypes.DEFAULT_SOUND_PACK_ID])
	if packs.is_empty():
		return DomainTypes.DEFAULT_SOUND_PACK_ID
	var cur := active_scene.sound_pack if active_scene != null else DomainTypes.DEFAULT_SOUND_PACK_ID
	var idx: int = packs.find(cur)
	var next_idx: int = (idx + 1) % packs.size()
	var next_pack: String = packs[next_idx]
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
	var was_auto := (drive_mode == "auto")
	drive_mode = canonical
	if was_auto and is_manual_driving():
		use_drive_camera = true
	if is_paused:
		camera_director.cam_initialized = false
		camera_director.initialized = false
	_pause_camera_dirty = true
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
	var was_using_drive_cam := use_drive_camera
	if drive_camera_mode == canonical and (was_using_drive_cam or not is_manual_driving()):
		return drive_camera_mode
	drive_camera_mode = canonical
	use_drive_camera = true
	if is_paused:
		camera_director.cam_initialized = false
		camera_director.initialized = false
	_pause_camera_dirty = true
	drive_camera_mode_changed.emit(drive_camera_mode)
	return drive_camera_mode


func cycle_drive_camera_mode() -> String:
	var idx := DomainTypes.DRIVE_CAMERA_MODES.find(drive_camera_mode)
	var next_idx := (idx + 1) % DomainTypes.DRIVE_CAMERA_MODES.size()
	return set_drive_camera_mode(DomainTypes.DRIVE_CAMERA_MODES[next_idx])


func set_respawn_style(raw_style: String) -> String:
	var canonical := raw_style.strip_edges().to_lower()
	if not (canonical in DomainTypes.RESPAWN_STYLES):
		return respawn_style
	if respawn_style == canonical:
		return respawn_style
	respawn_style = canonical
	respawn_style_changed.emit(respawn_style)
	return respawn_style


func toggle_focused_racer(racer_id: String) -> String:
	var clean := racer_id.strip_edges()
	if clean.is_empty() or clean == focused_racer_id:
		return clear_focused_racer()
	focused_racer_id = clean
	focused_racer_changed.emit(focused_racer_id)
	_publish_remote_state()
	return focused_racer_id


func clear_focused_racer() -> String:
	if focused_racer_id.is_empty():
		return ""
	focused_racer_id = ""
	focused_racer_changed.emit("")
	_publish_remote_state()
	return ""


func get_effective_camera_mode() -> String:
	if use_drive_camera and is_manual_driving():
		return "chase"
	return active_scene.camera_mode if active_scene != null else "auto"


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
	if active_scene == null or raw_phys.is_empty():
		return false
	var merged := active_scene.physics.to_dict()
	for k in raw_phys.keys():
		merged[k] = raw_phys[k]
	var prev_prevent_fall: bool = active_scene.physics.prevent_fall_off_track
	var sanitized := PhysicsConfig.sanitize_dict(merged)
	active_scene.physics = sanitized
	if active_scene.overrides is Dictionary:
		var ov_phys: Dictionary = (active_scene.overrides.get("physics", {}) as Dictionary).duplicate(true) if active_scene.overrides.get("physics", null) is Dictionary else {}
		for k in raw_phys.keys():
			if k in ["gravity", "carWeight", "rollingResistance", "airDrag", "downforce", "crestGrip", "lateralDamping", "sideSlideScale", "edgeAvoidance", "bounceRestitution", "angularDamping", "flipPrevention", "railVaultThreshold", "preventFallOffTrack", "rubberBanding", "minCarSpeed"]:
				ov_phys[k] = sanitized.to_dict().get(k, raw_phys[k])
		active_scene.overrides["physics"] = ov_phys
	if sanitized.prevent_fall_off_track != prev_prevent_fall:
		visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)
	var w3d_patch: Dictionary = {}
	if raw_phys.has("gravity"):
		w3d_patch["gravity"] = sanitized.gravity
	if raw_phys.has("preventFallOffTrack"):
		w3d_patch["rail_contain"] = sanitized.prevent_fall_off_track
	if not w3d_patch.is_empty():
		set_wheel3d_overrides(w3d_patch)
	return true


func set_wheel3d_overrides(patch: Dictionary) -> void:
	if patch == null or patch.is_empty():
		return
	for k in patch.keys():
		wheel3d_overrides[String(k)] = patch[k]
	if sim_v2 != null:
		sim_v2.apply_config_overrides(wheel3d_overrides)
	if patch.has("rail_contain") and active_scene != null and active_scene.physics != null:
		var next_rc: bool = bool(patch["rail_contain"])
		if active_scene.physics.prevent_fall_off_track != next_rc:
			active_scene.physics.prevent_fall_off_track = next_rc
			visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)


func clear_wheel3d_overrides() -> void:
	wheel3d_overrides.clear()
	if sim_v2 != null:
		var saved_ocean_y: float = sim_v2.config.ocean_y
		var init_ev_id: String = active_resolved_envelope.event_id if active_resolved_envelope != null else (active_scene.event_id if active_scene != null else "")
		var init_ev_meta: SceneCatalogLoader.EventMeta = scene_catalog.get_event(init_ev_id) if (scene_catalog != null and not init_ev_id.is_empty()) else null
		var rebuilt := Wheel3DSimRunner.build_config_for_scene(active_scene, resolve_pack_catch_up(active_scene, init_ev_meta))
		rebuilt.ocean_y = saved_ocean_y
		sim_v2.config = rebuilt
		sim_v2.physics.config = rebuilt.clone()
		sim_v2.driver.evader_aggression = rebuilt.evader_aggression
		sim_v2.driver.cop_aggression = rebuilt.cop_aggression
		sim_v2.apply_config_overrides({})


func get_wheel3d_config() -> Wheel3DConfig:
	return sim_v2.config if sim_v2 != null else Wheel3DConfig.new()


func _apply_sandbox_post_grid_overrides(sb: LabSandboxOverrides, show_mode: bool) -> void:
	if sb == null or course == null or course.samples.is_empty() or racers.is_empty():
		return
	var use_custom_roster: bool = (sb.roster_preset != "scene")
	var start_spd: float = sb.start_speed if sb.start_speed >= 0.0 else (16.0 if use_custom_roster else -1.0)
	var base_s: float = clampf(38.0 if racers.size() > 4 else 26.0, 12.0, maxf(14.0, course.total_length * 0.25))
	var smp := SimTypes.TrackSampleData.new()
	var lat_offsets: Array[float] = [-1.6, 1.6, -1.6, 1.6]
	var row_offsets: Array[float] = [0.0, -4.5, -9.5, -14.0, -19.0, -23.5, -28.5, -33.0]
	var mixed_roles: Array[String] = [
		Wheel3DRoles.ROLE_RACER,
		Wheel3DRoles.ROLE_DRIFTER,
		Wheel3DRoles.ROLE_AGGRESSIVE,
		Wheel3DRoles.ROLE_BLOCKER,
		Wheel3DRoles.ROLE_BRAWLER,
		Wheel3DRoles.ROLE_RACER,
		Wheel3DRoles.ROLE_DRIFTER,
		Wheel3DRoles.ROLE_AGGRESSIVE,
	]
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if use_custom_roster:
			var s_i: float = clampf(base_s + row_offsets[i % row_offsets.size()], 6.0, maxf(8.0, course.total_length - 10.0))
			var lat_i: float = clampf(lat_offsets[i % lat_offsets.size()], -(course.track_half_width - 1.1), course.track_half_width - 1.1)
			if racers.size() == 2:
				lat_i = 0.7 if i == 0 else -0.7
				s_i = base_s if i == 0 else clampf(base_s - 6.5, 6.0, maxf(8.0, course.total_length - 10.0))
			TrackGeometry.sample_track_at_s_into(course, s_i, smp)
			r.s = s_i
			r.total_s = s_i
			r.lateral = lat_i
			r.lateral_vel = 0.0
			r.speed = maxf(0.0, start_spd)
			r.pos = smp.pos + smp.right * lat_i + smp.normal * 0.02
			r.forward = smp.tangent
			r.up = smp.normal
			r.right = smp.right
			r.vel = smp.tangent * maxf(0.0, start_spd)
			r.waiting_to_start = false
			r.airborne = false
			r.in_ocean = false
			r.respawning = false
			r.eliminated = false
			r.finished = false
			r.ai_heat_level = 4
			if sb.roster_preset == "pursuit-1v1":
				r.id = "evader-0" if i == 0 else "cop-0"
				r.role_id = "evader" if i == 0 else "pursuer"
				r.team_id = 0 if i == 0 else 1
			elif sb.roster_preset == "mixed-roles-8":
				r.id = "car-%d" % i
				r.role_id = mixed_roles[i % mixed_roles.size()]
				r.team_id = i
			else:
				r.id = "car-%d" % i
				var cid_name: String = r.customization.chassis if r.customization != null else ""
				r.role_id = Wheel3DRoles.pick_personality_for_chassis(cid_name, i, _grid_rng)
				r.team_id = i
		elif start_spd >= 0.0 and not show_mode:
			TrackGeometry.sample_track_at_s_into(course, clampf(r.s, 0.0, course.total_length), smp)
			r.waiting_to_start = false
			r.speed = start_spd
			r.vel = smp.tangent * start_spd
		if sb.oob_mode != "inherit":
			r.oob_mode = sb.oob_mode


func step_fixed_ticks(count: int, aspect: float = 16.0 / 9.0) -> int:
	if active_scene == null or course == null or racers.is_empty() or count <= 0:
		return 0
	_sync_sub_step_params()
	var dt: float = fixed_step.fixed_dt
	var ran: int = 0
	for i in range(count):
		if i == count - 1 and not fixed_step.skip_pose_capture:
			FixedStep.capture_racer_poses_into(racers, fixed_step.prev_poses_buf)
		race_time += dt
		tv_director_clock += dt
		sim_v2.step_single_sub_step(_sub_step_params, sim_step.state_buffer, dt, race_time, _rule_ctx.show_car_elapsed)
		_rule_ctx.dt = dt
		_rule_ctx.race_time = race_time
		if active_rule_set != null:
			active_rule_set.step_pacing(_rule_ctx)
		if course.is_endless():
			_step_endless_stream()
		ran += 1
	if ran > 0 and not fixed_step.skip_pose_capture:
		FixedStep.snap_discontinuous_poses_into(fixed_step.prev_poses_buf, racers)
	fixed_step.last_steps_run = ran
	fixed_step.last_alpha = 1.0
	_sort_racers_in_place()
	_update_camera_frame(0.0, aspect)
	return ran


func set_visuals_config(raw_visuals: Dictionary) -> bool:
	if active_scene == null or raw_visuals.is_empty():
		return false
	var base := active_scene.visuals if active_scene.visuals != null else SceneTypes.VisualsConfigData.new()
	var merged := base.to_dict()
	for k in raw_visuals.keys():
		merged[k] = raw_visuals[k]
	var sanitized := PhysicsConfig.sanitize_visuals_dict(merged)
	active_scene.visuals = sanitized
	var ov_vis: Dictionary = (active_scene.overrides.get("visuals", {}) as Dictionary).duplicate(true) if active_scene.overrides.get("visuals", null) is Dictionary else {}
	var clean_dict := sanitized.to_dict()
	for k in raw_visuals.keys():
		if clean_dict.has(k):
			ov_vis[k] = clean_dict[k]
	active_scene.overrides["visuals"] = ov_vis
	visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)
	return true


func set_track_config(raw_track: Dictionary, force_rebuild: bool = false) -> bool:
	if active_scene == null or raw_track.is_empty():
		return false
	if scene_catalog == null:
		scene_catalog = SceneCatalogLoader.load_catalog()

	var structural_changed := force_rebuild
	var visuals_dirty := false

	var structural_keys := ["id", "style", "length", "width", "elevation", "widthMeters", "lengthMeters", "railHeightMeters", "elevationProfile", "slopes", "straights", "hills", "jumps", "loops", "turns", "helixes", "narrowings", "hazards", "disabledHazards", "carWidthMeters"]
	for k in raw_track.keys():
		var ks := str(k)
		if ks in structural_keys:
			structural_changed = true
		else:
			visuals_dirty = true

	var next_track_cfg := active_scene.track_config.duplicate(true)
	var ov_track: Dictionary = (active_scene.overrides.get("track", {}) as Dictionary).duplicate(true) if active_scene.overrides.get("track", null) is Dictionary else {}
	var pillar_patch := {}

	for k in raw_track.keys():
		var ks := str(k)
		var v: Variant = raw_track[k]
		if ks in ["id", "style", "length", "width", "elevation"]:
			pillar_patch[ks] = v
		elif ks == "carWidthMeters":
			active_scene.overrides["carWidthMeters"] = TrackGeometry.clamp_car_width(float(v))
		elif ks in ["widthMeters", "lengthMeters", "railHeightMeters", "elevationProfile", "slopes", "straights", "hills", "jumps", "loops", "turns", "helixes", "narrowings", "hazards", "disabledHazards"]:
			ov_track[ks] = v
			if ks == "railHeightMeters":
				next_track_cfg["railHeightMeters"] = clampf(float(v), SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
		else:
			next_track_cfg[ks] = v

	active_scene.track_config = next_track_cfg
	if not ov_track.is_empty():
		active_scene.overrides["track"] = ov_track
	if not pillar_patch.is_empty():
		pillar_patch["trackConfig"] = next_track_cfg
		active_scene = SceneLoader.update_scene_track(active_scene, pillar_patch, scene_catalog)
	elif structural_changed:
		active_scene = SceneLoader.resolve_scene(active_scene, scene_catalog)

	if structural_changed:
		if not in_garage:
			reset_round()
		_publish_remote_state()
	elif visuals_dirty:
		visuals_changed.emit(active_scene.visuals, active_scene.track_config, active_scene.lighting_mode)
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
		"transitionDir": _garage_transition_dir,
		"transitionNonce": _garage_transition_nonce,
	}


func enter_garage(car_or_dict: Variant, view_dict: Dictionary = {}) -> bool:
	var car: SimTypes.CarCustomizationData = _resolve_garage_car_arg(car_or_dict)
	if car == null:
		return false

	# Abandon active race completely.
	racers.clear()
	sorted_racers.clear()
	course = null
	active_finale_controller = null
	_finale_runtime_ctx.reset_round_state()
	_rule_ctx.reset_round_timers()
	is_paused = false
	in_garage = true
	_garage_spin_angle = 0.0
	_garage_lighting = "night" if (active_scene != null and active_scene.lighting_mode == "night") else "day"
	_garage_camera_preset = "three-quarter"
	_garage_auto_spin = true
	_garage_lights_active = true
	var p_angles := CameraModes.get_garage_preset_angles("three-quarter")
	_garage_yaw = float(p_angles["yaw"])
	_garage_pitch = float(p_angles["pitch"])
	_garage_distance = float(p_angles["distance"])
	_garage_bias_x = 0.0
	_garage_bias_y = 0.0
	_garage_transition_dir = "none"
	_garage_transition_nonce = 0
	_apply_garage_view_dict(view_dict)
	_garage_transition_dir = "none"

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
		active_scene.physics if active_scene != null else null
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


func pulse_garage_siren(emergency_gear: String = "") -> bool:
	if not in_garage or _garage_racer == null:
		return false
	var raw_gear := emergency_gear.strip_edges()
	if raw_gear.is_empty():
		raw_gear = _garage_racer.customization.emergency_gear
	var cat := SceneCatalogLoader.load_catalog()
	var gear_meta := cat.get_emergency_gear(raw_gear) if (cat != null and cat.has_emergency_gear(raw_gear)) else null
	var kind: String = gear_meta.siren_kind if gear_meta != null else "none"
	if kind == "none" or kind.is_empty():
		return false
	garage_siren_pulsed.emit(kind)
	return true


func exit_garage() -> bool:
	if not in_garage:
		return false
	in_garage = false
	_garage_racer = null
	_garage_transition_dir = "none"
	_garage_transition_nonce = 0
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
		active_scene.physics if active_scene != null else null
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
	var raw_tdir: Variant = d.get("transitionDir", null)
	var has_valid_tdir := false
	var next_tdir := _garage_transition_dir
	if raw_tdir is String:
		var clean_tdir := str(raw_tdir).strip_edges().to_lower()
		if clean_tdir in ["prev", "next", "none"]:
			has_valid_tdir = true
			next_tdir = clean_tdir
	if d.has("transitionNonce"):
		var raw_nonce: Variant = d.get("transitionNonce")
		if (raw_nonce is int or raw_nonce is float) and is_finite(float(raw_nonce)):
			var next_nonce := int(raw_nonce)
			if next_nonce != _garage_transition_nonce:
				_garage_transition_nonce = next_nonce
				_garage_transition_dir = next_tdir if has_valid_tdir else "none"
				if next_nonce != 0 and (_garage_transition_dir == "prev" or _garage_transition_dir == "next"):
					changed = true
	elif has_valid_tdir and _garage_transition_dir != next_tdir:
		_garage_transition_dir = next_tdir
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
	var cat := SceneCatalogLoader.load_catalog()
	var base := CarPresets.default_player_car()
	var out := CarPresets.clone_customization(base)
	out.name = SceneLoader._to_clean_string(d.get("name", out.name), out.name, 32)
	if out.name.is_empty():
		out.name = base.name
	var raw_chassis: Variant = d.get("chassis", out.chassis)
	if raw_chassis is String and cat.has_chassis(str(raw_chassis)):
		out.chassis = str(raw_chassis)
	out.paint_hex = SceneLoader._sanitize_hex(d.get("paintHex", d.get("paint_hex", out.paint_hex)), out.paint_hex)
	out.accent_hex = SceneLoader._sanitize_hex(d.get("accentHex", d.get("accent_hex", out.accent_hex)), out.accent_hex)
	var raw_livery: Variant = d.get("livery", out.livery)
	if raw_livery is String and cat.has_livery(str(raw_livery)):
		out.livery = str(raw_livery)
	var raw_wheels: Variant = d.get("wheels", out.wheels)
	if raw_wheels is String and cat.has_wheel(str(raw_wheels)):
		out.wheels = str(raw_wheels)
	var raw_gear: Variant = d.get("emergencyGear", d.get("emergency_gear", ""))
	if raw_gear is String and cat.has_emergency_gear(str(raw_gear)):
		var gear_meta := cat.get_emergency_gear(str(raw_gear))
		out.emergency_gear = gear_meta.id
		out.lightbar = gear_meta.lightbar
		out.siren_kind = gear_meta.siren_kind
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

	if active_scene != null and course != null:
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


func set_ai_tick_divider(divider: int) -> void:
	_ai_tick_divider = clampi(divider, 1, 8)


func get_ai_tick_divider() -> int:
	return _ai_tick_divider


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


func get_race_snapshot() -> SimTypes.RaceSnapshotData:
	if last_race_snapshot != null:
		return last_race_snapshot
	var cmp := Callable(active_rule_set, &"compare_standings") if active_rule_set != null else Callable()
	var snap := StartingGrid.compute_standings(racers, course, cmp)
	snap.scoring_mode = _rule_ctx.scoring_mode
	return snap


func populate_hud_telemetry(out_payload: Dictionary, out_group_status: Dictionary) -> void:
	var event_id: String = active_resolved_envelope.event_id if active_resolved_envelope != null else SceneCatalogLoader.DEFAULT_EVENT_ID
	var lap_current: int = 1
	var is_lap_event: bool = _rule_ctx.finish_trigger == "n-laps"
	var lap_total: int = maxi(0, _rule_ctx.target_laps) if is_lap_event else 0
	var leader_score: float = 0.0
	var alive_count: int = 0
	var total_count: int = 0
	out_group_status.clear()

	var exclude_pursuers: bool = active_rule_set != null and active_rule_set.get_id() == "pursuit"
	if not exclude_pursuers:
		var saw_elim_target: bool = false
		var saw_respawn_pursuer: bool = false
		for r_chk in racers:
			if r_chk is StartingGrid.GridRacerState:
				var gc := r_chk as StartingGrid.GridRacerState
				if RuleTypes.is_pursuer_role(gc.role_id) and gc.oob_mode != "eliminate":
					saw_respawn_pursuer = true
				elif gc.oob_mode == "eliminate":
					saw_elim_target = true
		exclude_pursuers = saw_elim_target and saw_respawn_pursuer

	for r in racers:
		if r == null:
			continue
		if r is StartingGrid.GridRacerState:
			var gr := r as StartingGrid.GridRacerState
			var counted_in_left: bool = not (exclude_pursuers and RuleTypes.is_pursuer_role(gr.role_id) and gr.oob_mode != "eliminate")
			if counted_in_left:
				total_count += 1
				if not gr.eliminated:
					alive_count += 1
			if not gr.eliminated and gr.team_id > 0:
				var t_key := "Team %d" % gr.team_id
				out_group_status[t_key] = int(out_group_status.get(t_key, 0)) + 1
			var display_lap: int = gr.lap + 1
			if display_lap > lap_current:
				lap_current = display_lap
			if gr.rule_score > leader_score:
				leader_score = gr.rule_score
		else:
			total_count += 1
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


func get_remote_room_state(now_ms: int = -1) -> SceneTypes.RemoteRoomStateData:
	var s := _room_state_scratch
	s.room_code = remote_receiver.room_code if remote_receiver != null else ""
	if active_scene != null:
		s.active_scene_name = active_scene.name
		s.active_scene_id = active_scene.id
		s.stage_id = active_scene.stage_id
		s.track_id = active_scene.track_type_id
		s.event_id = active_scene.event_id
		s.finale_id = active_scene.finale_id
		s.fleet_id = active_scene.fleet_id
		s.camera_mode = get_effective_camera_mode()
		s.siren_mode = active_scene.siren_mode
		s.emergency_lights_enabled = active_scene.emergency_lights_enabled
		s.lighting_mode = active_scene.lighting_mode
		s.sim_speed = active_scene.sim_speed
		s.auto_variety = active_scene.auto_variety
		s.sound_pack = active_scene.sound_pack
	s.graphics_quality = quality_mode
	s.is_paused = is_paused
	s.can_prev = can_step_prev()
	s.replay_pinned = replay_pinned
	s.locked_dims = get_locked_dims()
	s.focused_racer_id = focused_racer_id
	var racer_list: Array = []
	var pool: Array = sorted_racers if not sorted_racers.is_empty() else racers
	for idx in range(mini(pool.size(), 12)):
		var r := pool[idx] as StartingGrid.GridRacerState
		if r == null:
			continue
		var r_name: String = r.customization.name if (r.customization != null and not r.customization.name.is_empty()) else r.name
		var r_col: String = r.customization.paint_hex if r.customization != null else "#E87A3E"
		racer_list.append({
			"id": r.id,
			"name": r_name.left(18),
			"colorHex": r_col,
			"position": idx + 1,
			"roleId": r.role_id,
		})
	s.racers = racer_list
	var t_ms := now_ms if now_ms >= 0 else FirebaseRestClient.current_epoch_ms()
	s.updated_at = float(t_ms)
	return s


func apply_remote_command(cmd: SceneTypes.RemoteCommandData) -> bool:
	if cmd == null or cmd.type.is_empty():
		return false
	var handler: Callable = _command_handlers.get(cmd.type, Callable())
	if not handler.is_valid():
		return false
	handler.call(cmd)
	return true


func _step_active_simulation(frame_dt: float) -> void:
	var scale_mult: float = clampf(lab_time_scale, 0.1, 2.5) if absf(lab_time_scale - 1.0) > 0.001 else 1.0
	var sim_dt := SimulationStep.compute_sim_dt(frame_dt * scale_mult, active_scene.sim_speed)
	_sync_sub_step_params()

	var steps := sim_v2.step_fixed(
		fixed_step,
		sim_dt,
		_sub_step_params,
		sim_step.state_buffer,
		fixed_step.prev_poses_buf
	)
	race_time += float(steps) * fixed_step.fixed_dt
	tv_director_clock += frame_dt * scale_mult

	_rule_ctx.dt = sim_dt
	_rule_ctx.race_time = race_time
	if active_rule_set != null:
		active_rule_set.step_pacing(_rule_ctx)

	if course.is_endless():
		_step_endless_stream()

	_finale_runtime_ctx.dt = frame_dt
	_finale_runtime_ctx.active_show_car = _rule_ctx.active_show_car
	_finale_runtime_ctx.show_active_index = _rule_ctx.show_active_index
	_finale_runtime_ctx.is_show_mode = active_rule_set.is_show_mode() if active_rule_set != null else false
	_finale_runtime_ctx.endless_stage = endless_stage
	_finale_runtime_ctx.race_time = race_time
	if active_finale_controller != null:
		active_finale_controller.step_round_completion(_finale_runtime_ctx)
	else:
		_finale_runtime_ctx.clear_step_outputs()

	# Also respect declarative non-all-done roundEnd triggers (timer-expires, last-standing, group-resolved, first-finishes)
	if (
		not _finale_runtime_ctx.should_complete_round
		and active_rule_set != null
		and _rule_ctx.round_end_mode != "all-done"
		and _rule_ctx.round_end_mode != "never"
		and active_rule_set.evaluate_round_end(_rule_ctx)
	):
		_finale_runtime_ctx.should_complete_round = true

	var show_celebration: bool = should_show_results_banner(active_scene)
	if show_celebration and _finale_runtime_ctx.just_triggered_fanfare:
		fanfare_requested.emit(true)
	if show_celebration and _finale_runtime_ctx.just_triggered_confetti and course != null:
		var confetti_pos: Vector3 = _finale_runtime_ctx.celebration_world_pos
		if confetti_pos == Vector3.ZERO:
			var c := course.splash_zone.center
			confetti_pos = Vector3(c.x, course.floor_y + 4.2, c.z)
		confetti_requested.emit(confetti_pos)

	if _finale_runtime_ctx.should_advance_show_car:
		_rule_ctx.show_active_index = BuiltinRuleSets.ShowRuleSet.find_next_waiting_index(
			racers,
			_rule_ctx.show_active_index
		)
		_rule_ctx.show_car_elapsed = 0.0
		_rule_ctx.show_panning_to_next = true
		_rule_ctx.show_pan_elapsed = 0.0
		_finale_runtime_ctx.camera_cue_active = false
		if not racers.is_empty():
			var next_car: SimTypes.RacerStateData = racers[_rule_ctx.show_active_index]
			_rule_ctx.active_show_car = next_car
			_rule_ctx.focus_car = next_car
		if active_rule_set is BuiltinRuleSets.ShowRuleSet:
			var prev_dt: float = _rule_ctx.dt
			_rule_ctx.dt = 0.0
			active_rule_set.step_pacing(_rule_ctx)
			_rule_ctx.dt = prev_dt
			FixedStep.capture_racer_poses_into(racers, fixed_step.prev_poses_buf)

	if _pending_round_advance:
		_post_finale_hold_remaining -= maxf(0.0, frame_dt)
		_finale_banner_refresh_accum += maxf(0.0, frame_dt)
		if _finale_banner_refresh_accum >= FINALE_BANNER_REFRESH_SEC:
			_finale_banner_refresh_accum = 0.0
			if show_celebration:
				var cmp_hold := Callable(active_rule_set, &"compare_standings") if active_rule_set != null else Callable()
				var hold_snap := StartingGrid.compute_standings(racers, course, cmp_hold)
				hold_snap.scoring_mode = _rule_ctx.scoring_mode
				last_race_snapshot = hold_snap
				finale_results_shown.emit(hold_snap)
		if _post_finale_hold_remaining <= 0.0:
			_pending_round_advance = false
			if replay_pinned or not active_scene.auto_variety:
				replay_round()
			else:
				next_round()
		return

	if show_celebration and _finale_runtime_ctx.finale_hold_timer > 0.0:
		if _finale_banner_emitted or _has_completed_finale_animation():
			_finale_banner_refresh_accum += maxf(0.0, frame_dt)
			if not _finale_banner_emitted or _finale_banner_refresh_accum >= FINALE_BANNER_REFRESH_SEC:
				_finale_banner_emitted = true
				_finale_banner_refresh_accum = 0.0
				var cmp_live := Callable(active_rule_set, &"compare_standings") if active_rule_set != null else Callable()
				var live_snap := StartingGrid.compute_standings(racers, course, cmp_live)
				live_snap.scoring_mode = _rule_ctx.scoring_mode
				last_race_snapshot = live_snap
				finale_results_shown.emit(live_snap)

	if _finale_runtime_ctx.should_complete_round:
		if sandbox_overrides != null and sandbox_overrides.disable_auto_round_advance:
			return
		var cmp := Callable(active_rule_set, &"compare_standings") if active_rule_set != null else Callable()
		last_race_snapshot = StartingGrid.compute_standings(racers, course, cmp)
		last_race_snapshot.scoring_mode = _rule_ctx.scoring_mode
		if show_celebration:
			_finale_banner_emitted = true
			finale_results_shown.emit(last_race_snapshot)
		round_finished.emit(last_race_snapshot)
		if auto_loop_rounds:
			_pending_round_advance = true
			_post_finale_hold_remaining = POST_FINALE_READ_HOLD_SEC
			_finale_banner_refresh_accum = 0.0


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
	_sub_step_params.physics_config = active_scene.physics
	_manual_input.drive_mode = drive_mode
	_manual_input.tuck = false
	_sub_step_params.manual_drive = _manual_input
	_sub_step_params.auto_pilot = (drive_mode == "auto")
	_sub_step_params.drive_mode = drive_mode
	_sub_step_params.is_demo = false
	_sub_step_params.ai_tick_divider = _ai_tick_divider
	_sub_step_params.is_show_mode = active_rule_set.is_show_mode() if active_rule_set != null else false
	_sub_step_params.show_active_index = _rule_ctx.show_active_index
	_sub_step_params.race_time = race_time
	_sub_step_params.show_car_elapsed = _rule_ctx.show_car_elapsed
	var ev_id: String = active_resolved_envelope.event_id if active_resolved_envelope != null else (active_scene.event_id if active_scene != null else "")
	var ev_meta: SceneCatalogLoader.EventMeta = scene_catalog.get_event(ev_id) if (scene_catalog != null and not ev_id.is_empty()) else null
	var eff_pack_catch_up: bool = resolve_pack_catch_up(active_scene, ev_meta)
	_rule_ctx.pack_catch_up = eff_pack_catch_up
	_sub_step_params.rule_set = active_rule_set
	_sub_step_params.rule_ctx = _rule_ctx
	_sub_step_params.rule_config = active_scene.rule_config if active_scene != null else {}
	_sub_step_params.pack_catch_up = eff_pack_catch_up
	_sub_step_params.finale_controller = active_finale_controller
	_sub_step_params.finale_ctx = _finale_runtime_ctx


static func should_show_results_banner(scene: SceneTypes.SceneData) -> bool:
	if scene == null:
		return false
	if scene.event_id == "endless":
		return false
	for raw_tag in scene.tags:
		var tag: String = str(raw_tag).strip_edges().to_lower()
		if tag == "chill" or tag == "calm":
			return false
	return true


func _has_completed_finale_animation() -> bool:
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if (r.crossed_finale or r.finished) and FinaleController.is_racer_finale_animation_done(r):
			return true
	return false


static func resolve_camera_pacing_lane(scene: SceneTypes.SceneData) -> String:
	if scene == null:
		return "action"
	if scene.event_id == "endless":
		return "calm"
	for raw_tag in scene.tags:
		var tag: String = str(raw_tag).strip_edges().to_lower()
		if tag == "chill" or tag == "calm":
			return "calm"
	return "action"


func _update_camera_frame(dt: float, aspect: float) -> void:
	_cam_interp.prev_poses = fixed_step.prev_poses_buf.data
	_cam_interp.interp_alpha = 1.0 if fixed_step.skip_pose_capture else fixed_step.last_alpha

	_cam_ctx.director = camera_director
	_cam_ctx.phase = "playing"
	_cam_ctx.camera_mode = get_effective_camera_mode()
	_cam_ctx.chase_variant = get_effective_chase_variant()
	_cam_ctx.focus_mode = _rule_ctx.focus_mode
	_cam_ctx.auto_camera_bias = _auto_camera_bias
	_cam_ctx.custom_camera = active_scene.custom_camera if active_scene != null else null
	_cam_ctx.course = course
	_cam_ctx.racers = racers
	_cam_ctx.sorted_now = sorted_racers
	_cam_ctx.focus_car = _rule_ctx.focus_car
	_cam_ctx.active_show_car = _rule_ctx.active_show_car
	_cam_ctx.physics_config = active_scene.physics if active_scene != null else null
	_cam_ctx.tv_director_clock = tv_director_clock
	_cam_ctx.show_panning_to_next = _rule_ctx.show_panning_to_next
	_cam_ctx.aspect = aspect
	_cam_ctx.dt = dt
	_cam_ctx.interp = _cam_interp
	_cam_ctx.pointer_orbit_angle = _pointer_orbit_angle
	_cam_ctx.pointer_zoom_offset = _pointer_zoom_offset
	_cam_ctx.location_hints = active_blueprint.camera_hints if active_blueprint != null else null
	_cam_ctx.finale_camera_cue_active = _finale_runtime_ctx.camera_cue_active
	_cam_ctx.finale_camera_pos = _finale_runtime_ctx.camera_cue_pos
	_cam_ctx.finale_camera_look = _finale_runtime_ctx.camera_cue_look
	_cam_ctx.finale_camera_fov = _finale_runtime_ctx.camera_cue_fov
	_cam_ctx.exclude_finished_racers = _finale_runtime_ctx.camera_exclude_finished_racers
	_cam_ctx.camera_pacing_lane = resolve_camera_pacing_lane(active_scene)
	_cam_ctx.has_clear_end_section = _cached_has_clear_end_section
	_cam_ctx.clear_end_ratio = _cached_clear_end_ratio
	_cam_ctx.finale_pad = _finale_runtime_ctx.finale_pad
	_cam_ctx.finale_binding = active_finale_binding
	_cam_ctx.finale_id = active_finale_controller.get_id() if active_finale_controller != null else ""
	_cam_ctx.showcase_seed = current_seed
	_cam_ctx.show_active_index = _rule_ctx.show_active_index
	_cam_ctx.show_launch_phase = _rule_ctx.show_launch_phase
	_cam_ctx.show_drop_elapsed = _rule_ctx.show_drop_elapsed
	_cam_ctx.course_camera_network = course_camera_network
	_cam_ctx.blueprint = active_blueprint
	_cam_ctx.locked_racer_id = focused_racer_id
	_cam_ctx.race_time = race_time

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
		return active_rule_set.compare_standings_for_mode(a, b, _rule_ctx.scoring_mode) < 0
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


func _pick_sequential_scene(
	current: SceneTypes.SceneData,
	pool: Array[SceneTypes.SceneData]
) -> SceneTypes.SceneData:
	if pool.is_empty():
		return SceneLoader.pick_next_variety_scene(current, pool, round_index, _rng)
	var idx: int = -1
	for i in range(pool.size()):
		if pool[i] != null and pool[i].id == current.id:
			idx = i
			break
	var next_idx: int = (idx + 1) % pool.size()
	var cloned := SceneLoader.clone_scene(pool[next_idx])
	cloned.auto_variety = false
	cloned.overrides["autoVariety"] = false
	if current.siren_mode == "off":
		cloned = SceneLoader.update_scene_toy_box(cloned, {"sirenMode": "off"}, scene_catalog)
	cloned = SceneLoader.update_scene_toy_box(
		cloned,
		{"emergencyLightsEnabled": current.emergency_lights_enabled},
		scene_catalog
	)
	return cloned


func _on_remote_command(cmd: SceneTypes.RemoteCommandData) -> void:
	apply_remote_command(cmd)


func _publish_remote_state() -> void:
	var state := get_remote_room_state()
	remote_state_updated.emit(state)
	if remote_receiver != null:
		remote_receiver.publish_state(state)


func _cmd_load_scene(cmd: SceneTypes.RemoteCommandData) -> void:
	var raw_scene: Variant = cmd.payload.get("scene", null)
	if raw_scene is Dictionary:
		load_scene(raw_scene as Dictionary)


func _cmd_next_scene(_cmd: SceneTypes.RemoteCommandData) -> void:
	next_round()


func _cmd_prev_round(_cmd: SceneTypes.RemoteCommandData) -> void:
	prev_round()


func _cmd_toggle_play(_cmd: SceneTypes.RemoteCommandData) -> void:
	toggle_play()


func _cmd_shuffle_track(_cmd: SceneTypes.RemoteCommandData) -> void:
	replay_round()


func _cmd_toggle_replay_pin(cmd: SceneTypes.RemoteCommandData) -> void:
	var pinned_v: Variant = cmd.payload.get("pinned", null) if cmd != null else null
	if pinned_v is bool:
		set_replay_pinned(bool(pinned_v))
	else:
		toggle_replay_pinned()


func _cmd_unlock_all_mix(_cmd: SceneTypes.RemoteCommandData) -> void:
	unlock_all_mix()


func _cmd_set_camera(cmd: SceneTypes.RemoteCommandData) -> void:
	var mode_v: Variant = cmd.payload.get("cameraMode", cmd.payload.get("camera_mode", ""))
	if mode_v is String:
		set_camera_mode(mode_v as String)


func _cmd_set_focus_racer(cmd: SceneTypes.RemoteCommandData) -> void:
	var rid_v: Variant = cmd.payload.get("racerId", cmd.payload.get("racer_id", ""))
	var rid: String = str(rid_v) if rid_v != null else ""
	if rid.strip_edges().is_empty():
		clear_focused_racer()
	else:
		toggle_focused_racer(rid)


func _cmd_set_siren(cmd: SceneTypes.RemoteCommandData) -> void:
	var mode_v: Variant = cmd.payload.get("sirenMode", cmd.payload.get("siren_mode", ""))
	var lights_v: Variant = cmd.payload.get("emergencyLightsEnabled", cmd.payload.get("emergency_lights_enabled", null))
	if mode_v is String:
		set_siren_mode(mode_v as String, lights_v)


func _cmd_set_speed(cmd: SceneTypes.RemoteCommandData) -> void:
	var speed_v: Variant = cmd.payload.get("simSpeed", cmd.payload.get("sim_speed", null))
	if speed_v is float or speed_v is int:
		set_sim_speed(float(speed_v))


func _cmd_set_lighting(cmd: SceneTypes.RemoteCommandData) -> void:
	var mode_v: Variant = cmd.payload.get("lightingMode", cmd.payload.get("lighting_mode", ""))
	if mode_v is String:
		set_lighting_mode(mode_v as String)


func _cmd_toggle_variety(cmd: SceneTypes.RemoteCommandData) -> void:
	var enabled_v: Variant = cmd.payload.get("enabled", null)
	if enabled_v is bool:
		set_auto_variety(bool(enabled_v))


func _cmd_pulse_siren(_cmd: SceneTypes.RemoteCommandData) -> void:
	pulse_siren()


func _cmd_set_sound_pack(cmd: SceneTypes.RemoteCommandData) -> void:
	var pack_v: Variant = cmd.payload.get("soundPack", cmd.payload.get("sound_pack", ""))
	if pack_v is String:
		set_sound_pack(pack_v as String)


func _cmd_set_quality(cmd: SceneTypes.RemoteCommandData) -> void:
	var quality_v: Variant = cmd.payload.get(
		"quality",
		cmd.payload.get("graphicsQuality", cmd.payload.get("graphics_quality", ""))
	)
	if quality_v is String:
		set_quality_mode(quality_v as String)


func _cmd_set_scene_combo(cmd: SceneTypes.RemoteCommandData) -> void:
	if cmd != null and cmd.payload is Dictionary:
		set_scene_combo(cmd.payload)
