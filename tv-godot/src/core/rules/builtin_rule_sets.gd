class_name BuiltinRuleSets extends RefCounted
## Built-in EventRuleSet implementations for "race", "show", "circuit", and "endless".


class RaceRuleSet extends EventRuleSet:
	func get_id() -> String:
		return "race"

	func get_required_topology() -> String:
		return "sprint"

	func is_show_mode() -> bool:
		return false


class ShowRuleSet extends EventRuleSet:
	const PAN_ARRIVAL_SEC: float = 1.05
	const DROP_IN_HOVER_SEC: float = 0.85
	const DROP_IN_FALL_SEC: float = 0.35
	const DROP_IN_TOTAL_SEC: float = 1.20
	const DROP_IN_HEIGHT_M: float = 0.72
	const DROP_IN_LAUNCH_SPEED_MPS: float = 6.2
	const DROP_IN_FLAT_SPEED_MPS: float = 4.5

	var _bound_ctx: RuleTypes.RuleTickContext = null
	var _bound_racers: Array = []
	var _bound_course: SimTypes.TrackCourseData = null
	var _has_prepared: bool = false
	var _staging_mode: String = "centered-grid"
	var _start_state_mode: String = "standing"
	var _launch_trigger_mode: String = "auto"
	var _drop_height: float = DROP_IN_HEIGHT_M
	var _hover_idle_clock: float = 0.0
	var _sample_scratch: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var _waiting_indices_scratch: PackedInt32Array = PackedInt32Array()

	func get_id() -> String:
		return "show"

	func get_required_topology() -> String:
		return "sprint"

	func is_show_mode() -> bool:
		return true

	static func resolve_staging_mode(
		course: SimTypes.TrackCourseData,
		rule_config: Dictionary
	) -> String:
		if StartingGrid.should_use_side_lineup(course, rule_config):
			return "side-lineup"
		if rule_config != null and not rule_config.is_empty():
			var raw: String = str(rule_config.get("staging", rule_config.get("placement", ""))).strip_edges().to_lower()
			if not raw.is_empty():
				return raw
		return "centered-grid"

	static func resolve_start_state_mode(rule_config: Dictionary) -> String:
		if rule_config != null and not rule_config.is_empty():
			var raw: String = str(rule_config.get("startState", "")).strip_edges().to_lower()
			if not raw.is_empty():
				return raw
		return "standing"

	static func resolve_launch_trigger_mode(rule_config: Dictionary) -> String:
		if rule_config != null and not rule_config.is_empty():
			var raw: String = str(rule_config.get("launchTrigger", "")).strip_edges().to_lower()
			if raw == "manual" or raw == "auto":
				return raw
		return "auto"

	static func find_next_waiting_index(racers: Array, current_idx: int) -> int:
		var n: int = racers.size()
		if n == 0:
			return 0
		for step_off in range(1, n + 1):
			var cand_idx: int = (current_idx + step_off) % n
			var gr := racers[cand_idx] as StartingGrid.GridRacerState
			if gr != null and gr.waiting_to_start and not gr.finished and not gr.eliminated:
				return cand_idx
		return mini(current_idx + 1, maxi(0, n - 1))

	static func has_waiting_show_cars(racers: Array, exclude_idx: int = -1) -> bool:
		for i in range(racers.size()):
			if i == exclude_idx:
				continue
			var gr := racers[i] as StartingGrid.GridRacerState
			if gr != null and gr.waiting_to_start and not gr.finished and not gr.eliminated:
				return true
		return false

	func _sync_modes_from_config(
		course: SimTypes.TrackCourseData,
		rule_config: Dictionary
	) -> void:
		_staging_mode = resolve_staging_mode(course, rule_config)
		_start_state_mode = resolve_start_state_mode(rule_config)
		_launch_trigger_mode = resolve_launch_trigger_mode(rule_config)
		if rule_config != null and rule_config.has("dropHeight"):
			_drop_height = clampf(float(rule_config["dropHeight"]), 0.35, 3.0)
		else:
			_drop_height = DROP_IN_HEIGHT_M

	func _apply_awaiting_pose(
		gr: StartingGrid.GridRacerState,
		course: SimTypes.TrackCourseData,
		idle_t: float
	) -> void:
		if gr == null or course == null or course.samples.is_empty():
			return
		if _start_state_mode == "drop-in":
			var bob_h: float = _drop_height + sin(idle_t * 3.8) * 0.055
			StartingGrid.position_racer_at_launch_mouth(gr, course, bob_h, _sample_scratch)
			gr.waiting_to_start = true
			gr.show_launch_phase = StartingGrid.SHOW_LAUNCH_AWAITING
			gr.pitch_offset = -0.06 + sin(idle_t * 2.5) * 0.05
			gr.roll_offset = sin(idle_t * 3.2) * 0.09
			gr.yaw_offset = sin(idle_t * 1.9) * 0.12
		else:
			StartingGrid.position_racer_at_launch_mouth(gr, course, 0.04, _sample_scratch)
			gr.waiting_to_start = true
			gr.show_launch_phase = StartingGrid.SHOW_LAUNCH_AWAITING

	func _apply_drop_in_pose(
		gr: StartingGrid.GridRacerState,
		course: SimTypes.TrackCourseData,
		elapsed: float
	) -> void:
		if gr == null or course == null or course.samples.is_empty():
			return
		var t: float = clampf(elapsed, 0.0, DROP_IN_TOTAL_SEC)
		var height_m: float = _drop_height
		var pitch_rad: float = 0.0
		var roll_rad: float = 0.0
		var yaw_rad: float = 0.0
		if t <= DROP_IN_HOVER_SEC:
			var u: float = t / DROP_IN_HOVER_SEC
			height_m = _drop_height + sin(u * PI * 1.5) * 0.055
			# Playful hero tilt showcase ending with a subtle nose-down anticipation dive.
			var dive_u: float = clampf((u - 0.50) / 0.50, 0.0, 1.0)
			var dive_smooth: float = dive_u * dive_u * (3.0 - 2.0 * dive_u)
			pitch_rad = lerpf(-0.08, 0.14, dive_smooth)
			roll_rad = sin(u * PI * 2.0) * 0.11
			yaw_rad = sin(u * PI) * 0.14
		else:
			var v: float = clampf((t - DROP_IN_HOVER_SEC) / DROP_IN_FALL_SEC, 0.0, 1.0)
			var drop_ease: float = v * v
			height_m = lerpf(_drop_height, 0.04, drop_ease)
			var level_k: float = 1.0 - v
			pitch_rad = 0.14 * level_k
			roll_rad = 0.0
			yaw_rad = 0.0
		StartingGrid.position_racer_at_launch_mouth(gr, course, height_m, _sample_scratch)
		gr.waiting_to_start = true
		gr.show_launch_phase = StartingGrid.SHOW_LAUNCH_DROP_IN
		gr.show_drop_timer = t
		gr.pitch_offset = pitch_rad
		gr.roll_offset = roll_rad
		gr.yaw_offset = yaw_rad

	func _begin_drop_in(
		gr: StartingGrid.GridRacerState,
		course: SimTypes.TrackCourseData
	) -> void:
		if gr == null:
			return
		gr.waiting_to_start = true
		gr.show_launch_phase = StartingGrid.SHOW_LAUNCH_DROP_IN
		gr.show_drop_timer = 0.0
		_apply_drop_in_pose(gr, course, 0.0)

	func _finish_drop_in_and_release(
		gr: StartingGrid.GridRacerState,
		course: SimTypes.TrackCourseData,
		ctx: RuleTypes.RuleTickContext
	) -> void:
		if gr == null:
			return
		if course != null and not course.samples.is_empty():
			StartingGrid.position_racer_at_launch_mouth(gr, course, 0.04, _sample_scratch)
		StartingGrid.activate_show_car(gr)
		if course != null and not course.samples.is_empty():
			var launch_spd: float = (
				DROP_IN_LAUNCH_SPEED_MPS
				if (course.track_type_id == "water-chute" or _sample_scratch.tangent.y < -0.04)
				else DROP_IN_FLAT_SPEED_MPS
			)
			gr.speed = launch_spd
			gr.vel = _sample_scratch.tangent * launch_spd
		if ctx != null:
			ctx.show_car_elapsed = 0.0
			ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
			ctx.show_drop_elapsed = 0.0

	func _stage_car_for_awaiting(
		gr: StartingGrid.GridRacerState,
		course: SimTypes.TrackCourseData
	) -> void:
		if gr == null:
			return
		gr.waiting_to_start = true
		gr.show_launch_phase = StartingGrid.SHOW_LAUNCH_AWAITING
		gr.show_drop_timer = 0.0
		_hover_idle_clock = 0.0
		_apply_awaiting_pose(gr, course, 0.0)

	func prepare_grid(
		racers: Array,
		course: SimTypes.TrackCourseData,
		rule_config: Dictionary
	) -> void:
		super.prepare_grid(racers, course, rule_config)
		_bound_racers = racers
		_bound_course = course
		_has_prepared = true
		_hover_idle_clock = 0.0
		_sync_modes_from_config(course, rule_config)

		for i in range(racers.size()):
			var r := racers[i] as StartingGrid.GridRacerState
			if r == null:
				continue
			r.role_id = "show-solo"
			r.waiting_to_start = true
			r.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
			r.show_drop_timer = 0.0
			r.has_side_lineup_slot = false

		if _staging_mode == "side-lineup":
			StartingGrid.apply_side_lineup(racers, course)

		if racers.is_empty():
			return

		var r0 := racers[0] as StartingGrid.GridRacerState
		if _launch_trigger_mode == "manual":
			_stage_car_for_awaiting(r0, course)
		elif _start_state_mode == "drop-in":
			_begin_drop_in(r0, course)
		else:
			if r0 != null and _staging_mode == "side-lineup" and course != null and not course.samples.is_empty():
				StartingGrid.position_racer_at_launch_mouth(r0, course, 0.04, _sample_scratch)
			StartingGrid.activate_show_car(racers[0] as SimTypes.RacerStateData)

	func bind_context(ctx: RuleTypes.RuleTickContext) -> void:
		if ctx == null:
			return
		_bound_ctx = ctx
		if not ctx.racers.is_empty():
			_bound_racers = ctx.racers
		if ctx.course != null:
			_bound_course = ctx.course
		if not _has_prepared:
			_sync_modes_from_config(_bound_course, ctx.rule_config)
		ctx.show_staging_mode = _staging_mode
		ctx.show_launch_trigger = _launch_trigger_mode
		if ctx.racers.is_empty():
			ctx.active_show_car = null
			ctx.focus_car = null
			ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
			ctx.show_drop_elapsed = 0.0
			return
		var idx: int = clampi(ctx.show_active_index, 0, ctx.racers.size() - 1)
		ctx.show_active_index = idx
		var active := ctx.racers[idx] as SimTypes.RacerStateData
		ctx.active_show_car = active
		ctx.focus_car = active
		var gr := active as StartingGrid.GridRacerState
		ctx.show_launch_phase = gr.show_launch_phase if gr != null else StartingGrid.SHOW_LAUNCH_NONE
		ctx.show_drop_elapsed = gr.show_drop_timer if gr != null else 0.0

	func trigger_next_launch(ctx_override: RuleTypes.RuleTickContext = null) -> bool:
		var ctx := ctx_override if ctx_override != null else _bound_ctx
		var racers: Array = ctx.racers if (ctx != null and not ctx.racers.is_empty()) else _bound_racers
		var course: SimTypes.TrackCourseData = ctx.course if (ctx != null and ctx.course != null) else _bound_course
		if racers.is_empty():
			return false
		var idx: int = clampi(ctx.show_active_index if ctx != null else 0, 0, racers.size() - 1)
		var gr := racers[idx] as StartingGrid.GridRacerState
		if gr == null or not gr.waiting_to_start:
			return false
		if gr.show_launch_phase != StartingGrid.SHOW_LAUNCH_AWAITING:
			return false

		if ctx != null:
			ctx.show_panning_to_next = false
			ctx.show_pan_elapsed = 0.0
			ctx.show_car_elapsed = 0.0
			ctx.active_show_car = gr
			ctx.focus_car = gr

		if _start_state_mode == "drop-in":
			_begin_drop_in(gr, course)
			if ctx != null:
				ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_DROP_IN
				ctx.show_drop_elapsed = 0.0
		else:
			if gr.has_side_lineup_slot and course != null and not course.samples.is_empty():
				StartingGrid.position_racer_at_launch_mouth(gr, course, 0.04, _sample_scratch)
			StartingGrid.activate_show_car(gr)
			if ctx != null:
				ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
				ctx.show_drop_elapsed = 0.0
		return true

	func cycle_next_car(delta: int, ctx_override: RuleTypes.RuleTickContext = null) -> void:
		if delta == 0:
			return
		var ctx := ctx_override if ctx_override != null else _bound_ctx
		var racers: Array = ctx.racers if (ctx != null and not ctx.racers.is_empty()) else _bound_racers
		var course: SimTypes.TrackCourseData = ctx.course if (ctx != null and ctx.course != null) else _bound_course
		if racers.size() <= 1:
			return
		var cur_idx: int = clampi(ctx.show_active_index if ctx != null else 0, 0, racers.size() - 1)
		var cur_gr := racers[cur_idx] as StartingGrid.GridRacerState
		if cur_gr == null or not cur_gr.waiting_to_start:
			return
		if cur_gr.show_launch_phase != StartingGrid.SHOW_LAUNCH_AWAITING:
			return

		_waiting_indices_scratch.clear()
		var cur_pos: int = -1
		for i in range(racers.size()):
			var r := racers[i] as StartingGrid.GridRacerState
			if r == null or r.finished or r.eliminated or not r.waiting_to_start:
				continue
			if i == cur_idx:
				cur_pos = _waiting_indices_scratch.size()
			_waiting_indices_scratch.append(i)

		if _waiting_indices_scratch.size() <= 1 or cur_pos < 0:
			return

		var target_pos: int = posmod(cur_pos + delta, _waiting_indices_scratch.size())
		var next_idx: int = _waiting_indices_scratch[target_pos]
		if next_idx == cur_idx:
			return

		# Return current preview car cleanly to its side-lineup parking slot.
		if cur_gr.has_side_lineup_slot:
			StartingGrid.restore_racer_to_side_lineup(cur_gr)
		else:
			cur_gr.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
			cur_gr.show_drop_timer = 0.0
			cur_gr.pitch_offset = 0.0
			cur_gr.roll_offset = 0.0
			cur_gr.yaw_offset = 0.0

		var next_gr := racers[next_idx] as StartingGrid.GridRacerState
		_stage_car_for_awaiting(next_gr, course)

		if ctx != null:
			ctx.show_active_index = next_idx
			ctx.active_show_car = next_gr
			ctx.focus_car = next_gr
			ctx.show_car_elapsed = 0.0
			ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_AWAITING
			ctx.show_drop_elapsed = 0.0

	func step_pacing(ctx: RuleTypes.RuleTickContext) -> void:
		if ctx == null:
			return
		_bound_ctx = ctx
		if not ctx.racers.is_empty():
			_bound_racers = ctx.racers
		if ctx.course != null:
			_bound_course = ctx.course
		if not _has_prepared:
			_sync_modes_from_config(_bound_course, ctx.rule_config)

		var n: int = ctx.racers.size()
		if n == 0:
			ctx.active_show_car = null
			ctx.focus_car = null
			ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
			ctx.show_drop_elapsed = 0.0
			return

		var idx: int = clampi(ctx.show_active_index, 0, n - 1)
		ctx.show_active_index = idx
		var active := ctx.racers[idx] as SimTypes.RacerStateData
		var active_gr := active as StartingGrid.GridRacerState
		ctx.active_show_car = active
		ctx.focus_car = active
		ctx.show_staging_mode = _staging_mode
		ctx.show_launch_trigger = _launch_trigger_mode
		var safe_dt: float = maxf(0.0, ctx.dt)

		if ctx.show_panning_to_next:
			# Move next waiting car into the launch preview slot so the camera pans straight to the chute mouth.
			if (
				active_gr != null
				and active_gr.waiting_to_start
				and active_gr.show_launch_phase == StartingGrid.SHOW_LAUNCH_NONE
				and (_staging_mode == "side-lineup" or _start_state_mode == "drop-in" or _launch_trigger_mode == "manual")
			):
				_stage_car_for_awaiting(active_gr, _bound_course)
			elif active_gr != null and active_gr.show_launch_phase == StartingGrid.SHOW_LAUNCH_AWAITING:
				_hover_idle_clock += safe_dt
				if _start_state_mode == "drop-in":
					_apply_awaiting_pose(active_gr, _bound_course, _hover_idle_clock)

			ctx.show_pan_elapsed += safe_dt
			if ctx.show_pan_elapsed >= PAN_ARRIVAL_SEC:
				ctx.show_panning_to_next = false
				ctx.show_pan_elapsed = 0.0
				ctx.show_car_elapsed = 0.0
				if _launch_trigger_mode == "manual":
					if active_gr != null and active_gr.show_launch_phase != StartingGrid.SHOW_LAUNCH_AWAITING:
						_stage_car_for_awaiting(active_gr, _bound_course)
				elif _start_state_mode == "drop-in":
					_begin_drop_in(active_gr, _bound_course)
				else:
					if active_gr != null and active_gr.has_side_lineup_slot and _bound_course != null and not _bound_course.samples.is_empty():
						StartingGrid.position_racer_at_launch_mouth(active_gr, _bound_course, 0.04, _sample_scratch)
					StartingGrid.activate_show_car(active)
			ctx.show_launch_phase = active_gr.show_launch_phase if active_gr != null else StartingGrid.SHOW_LAUNCH_NONE
			ctx.show_drop_elapsed = active_gr.show_drop_timer if active_gr != null else 0.0
			return

		if active_gr != null and active_gr.waiting_to_start:
			if active_gr.show_launch_phase == StartingGrid.SHOW_LAUNCH_AWAITING:
				_hover_idle_clock += safe_dt
				if _start_state_mode == "drop-in":
					_apply_awaiting_pose(active_gr, _bound_course, _hover_idle_clock)
				ctx.show_car_elapsed = 0.0
				ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_AWAITING
				ctx.show_drop_elapsed = 0.0
				return
			elif active_gr.show_launch_phase == StartingGrid.SHOW_LAUNCH_DROP_IN:
				active_gr.show_drop_timer += safe_dt
				if active_gr.show_drop_timer >= DROP_IN_TOTAL_SEC:
					_finish_drop_in_and_release(active_gr, _bound_course, ctx)
				else:
					_apply_drop_in_pose(active_gr, _bound_course, active_gr.show_drop_timer)
					ctx.show_car_elapsed = 0.0
					ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_DROP_IN
					ctx.show_drop_elapsed = active_gr.show_drop_timer
				return

		ctx.show_launch_phase = StartingGrid.SHOW_LAUNCH_NONE
		ctx.show_drop_elapsed = 0.0
		ctx.show_car_elapsed += safe_dt

	func select_focus_racer(ctx: RuleTypes.RuleTickContext) -> SimTypes.RacerStateData:
		if ctx == null:
			return null
		if ctx.active_show_car != null:
			return ctx.active_show_car
		if not ctx.racers.is_empty():
			var idx: int = clampi(ctx.show_active_index, 0, ctx.racers.size() - 1)
			return ctx.racers[idx] as SimTypes.RacerStateData
		return null


class CircuitRuleSet extends EventRuleSet:
	const DEFAULT_LAPS: int = 3

	func get_id() -> String:
		return "circuit"

	func get_required_topology() -> String:
		return "circuit"

	func is_show_mode() -> bool:
		return false

	static func resolve_target_laps(rule_config: Dictionary) -> int:
		if rule_config == null or rule_config.is_empty():
			return DEFAULT_LAPS
		var raw: Variant = rule_config.get("laps", rule_config.get("targetLaps", DEFAULT_LAPS))
		if raw is int or raw is float:
			return clampi(int(round(float(raw))), 1, 20)
		return DEFAULT_LAPS

	func prepare_grid(
		racers: Array,
		course: SimTypes.TrackCourseData,
		rule_config: Dictionary
	) -> void:
		super.prepare_grid(racers, course, rule_config)
		for i in range(racers.size()):
			var r := racers[i] as StartingGrid.GridRacerState
			if r == null:
				continue
			r.role_id = "racer"
			r.lap = 0
			r.total_s = r.s
			r.on_finale_spur = false

	func step_fixed_rules(ctx: RuleTypes.RuleTickContext) -> void:
		if ctx == null:
			return
		ctx.target_laps = resolve_target_laps(ctx.rule_config)
		super.step_fixed_rules(ctx)

	func on_lap_completed(
		racer: StartingGrid.GridRacerState,
		new_lap: int,
		ctx: RuleTypes.RuleTickContext
	) -> void:
		if racer == null or ctx == null:
			return
		var target_laps: int = resolve_target_laps(ctx.rule_config)
		ctx.target_laps = target_laps
		if new_lap >= target_laps and not racer.finished:
			racer.finished = true
			racer.finish_time = ctx.race_time
			if ctx.course != null and ctx.course.finale_spur != null and ctx.course.spur_branch_s <= 1.0:
				racer.on_finale_spur = true
				racer.spur_s = maxf(0.0, racer.s - maxf(0.0, ctx.course.spur_branch_s))

	func is_event_goal_reached(ctx: RuleTypes.RuleTickContext) -> bool:
		if ctx == null or ctx.racers.is_empty():
			return false
		var target_laps: int = resolve_target_laps(ctx.rule_config)
		var active_any: bool = false
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r == null or r.eliminated:
				continue
			active_any = true
			if not r.finished and r.lap < target_laps:
				return false
		return active_any


class EndlessRuleSet extends EventRuleSet:
	func get_id() -> String:
		return "endless"

	func get_required_topology() -> String:
		return "endless"

	func is_show_mode() -> bool:
		return false

	func configure_course_request(
		req: RuleTypes.CourseRequest,
		_scene: SceneTypes.SceneData
	) -> void:
		if req != null:
			req.topology = "endless"
			req.build_finale_spur = false

	func is_event_goal_reached(_ctx: RuleTypes.RuleTickContext) -> bool:
		return false


class PursuitRuleSet extends EventRuleSet:
	const DEFAULT_BUST_PIN_SEC: float = 1.1

	func get_id() -> String:
		return "pursuit"

	func get_required_topology() -> String:
		return "sprint"

	func is_show_mode() -> bool:
		return false

	func prepare_grid(
		racers: Array,
		course: SimTypes.TrackCourseData,
		rule_config: Dictionary
	) -> void:
		super.prepare_grid(racers, course, rule_config)
		var n := racers.size()
		if n == 0:
			return

		var police_count := 0
		if n >= 2:
			police_count = maxi(1, int(floor(float(n) / 3.0)))
			if police_count >= n:
				police_count = n - 1
		var racer_count := n - police_count

		for i in range(n):
			var r := racers[i] as StartingGrid.GridRacerState
			if r == null:
				continue
			if i < racer_count:
				r.team_id = 0
				r.role_id = "evader"
				r.oob_mode = "eliminate"
			else:
				r.team_id = 1
				r.role_id = "pursuer"
				r.oob_mode = "respawn"

		var placement_override: String = ""
		if rule_config != null and rule_config.has("placement"):
			placement_override = str(rule_config.get("placement", "")).strip_edges().to_lower()
		var chosen_placement := "split-rows"
		var head_start_dist := 18.0
		if placement_override == "head-start" or placement_override.begins_with("head-start"):
			chosen_placement = "head-start"
		elif placement_override == "split-rows":
			chosen_placement = "split-rows"
		else:
			var seed_val: int = course.seed if course != null else 12345
			if (absi(seed_val) % 2) != 0:
				chosen_placement = "head-start"
			else:
				chosen_placement = "split-rows"

		if course != null and not course.samples.is_empty():
			StartingGrid.apply_formation_and_start_state(
				racers,
				course,
				chosen_placement,
				"rolling",
				head_start_dist,
				0
			)

	func resolve_racer_modifiers(
		racer: StartingGrid.GridRacerState,
		ctx: RuleTypes.RuleTickContext,
		out_mod: RuleTypes.PhysicsModifierData
	) -> void:
		super.resolve_racer_modifiers(racer, ctx, out_mod)
		if racer == null or ctx == null:
			return
		var heat := RuleTypes.get_heat_profile(4)
		if RuleTypes.is_pursuer_role(racer.role_id):
			var cop_agg: float = LabTuning.cop_aggression if LabTuning.active else 1.0
			var cop_spd: float = LabTuning.cop_speed_bonus if LabTuning.active else 1.0
			var cop_rb: float = LabTuning.cop_rubber_band if LabTuning.active else 1.0
			var cop_smash: float = LabTuning.cop_smash_force if LabTuning.active else 1.0
			out_mod.pit_power_scale *= heat.pit_power * cop_smash
			out_mod.steer_authority_scale = maxf(out_mod.steer_authority_scale, heat.steer_boost * cop_agg)
			out_mod.max_yaw_offset = maxf(out_mod.max_yaw_offset, heat.block_yaw_cap)
			out_mod.collision_impulse_scale *= 1.45 * cop_smash
			if racer.ai_maneuver_cooldown > 0.0:
				# Post-hit recovery: temporarily drop pursuit boosts and rubber-banding so the cop separates.
				out_mod.speed_multiplier = minf(out_mod.speed_multiplier, 0.90)
				out_mod.straight_speed_bonus = minf(out_mod.straight_speed_bonus, 0.92)
				out_mod.rubber_band_scale = 0.0
			elif racer.ai_maneuver == AiRolePursuer.MANEUVER_WAIT_PASS:
				# Waiting ahead of target: kill speed/catchup boosts so the cop drops back to its target
				# instead of racing ahead to the finish line.
				var wait_scale: float = LabTuning.cop_wait_brake if LabTuning.active else 1.0
				out_mod.speed_multiplier = minf(out_mod.speed_multiplier, lerpf(1.0, 0.55, clampf(wait_scale, 0.0, 1.5)))
				out_mod.straight_speed_bonus = lerpf(1.0, 0.80, clampf(wait_scale, 0.0, 1.5))
				out_mod.rubber_band_scale = 0.0
			elif racer.ai_maneuver == AiRolePursuer.MANEUVER_SIDE_RAM:
				# Alongside target: match pace cleanly while slamming sideways.
				out_mod.speed_multiplier = maxf(out_mod.speed_multiplier, 1.06 * cop_spd)
				out_mod.straight_speed_bonus = maxf(out_mod.straight_speed_bonus, 1.04 * cop_spd)
				out_mod.rubber_band_scale *= 0.85 * cop_rb
			else:
				# Chasing from behind: full pursuit speed, straightaway punch, and catchup.
				out_mod.speed_multiplier = maxf(out_mod.speed_multiplier, heat.speed_bonus * cop_spd)
				out_mod.rubber_band_scale *= heat.catchup_scale * cop_rb
				out_mod.straight_speed_bonus = maxf(out_mod.straight_speed_bonus, 1.25 * cop_spd)
		elif racer.role_id == "evader":
			var r_agg: float = LabTuning.racer_aggression if LabTuning.active else 1.0
			out_mod.steer_authority_scale = maxf(out_mod.steer_authority_scale, 1.12 * r_agg)
			out_mod.straight_speed_bonus = maxf(out_mod.straight_speed_bonus, 1.01)
			if LabTuning.active and LabTuning.racer_escape_boost > 0.001 and racer.chase_escape_boost_timer > 0.0:
				var boost_mult: float = 1.0 + clampf(0.24 * LabTuning.racer_escape_boost, 0.0, 0.38)
				out_mod.speed_multiplier = maxf(out_mod.speed_multiplier, boost_mult)
				out_mod.straight_speed_bonus = maxf(out_mod.straight_speed_bonus, boost_mult)

	func select_focus_racer(ctx: RuleTypes.RuleTickContext) -> SimTypes.RacerStateData:
		if ctx == null or ctx.racers.is_empty():
			return null
		var best_evader: StartingGrid.GridRacerState = null
		var best_score: float = INF
		var loop_len: float = ctx.course.total_length if (ctx.course != null and ctx.course.is_closed_loop) else 0.0
		for i in range(ctx.racers.size()):
			var ev := ctx.racers[i] as StartingGrid.GridRacerState
			if ev == null or ev.eliminated or ev.finished or ev.team_id != 0:
				continue
			if ev.in_ocean or ev.hidden_for_respawn or ev.respawning or ev.hazard_airborne or ev.loop_detached or ev.outside_barrier:
				continue
			var min_cop_dist: float = INF
			for j in range(ctx.racers.size()):
				var cop := ctx.racers[j] as StartingGrid.GridRacerState
				if cop == null or cop.eliminated or cop.finished or not RuleTypes.is_pursuer_role(cop.role_id):
					continue
				if cop.in_ocean or cop.hidden_for_respawn or cop.respawning or cop.hazard_airborne or cop.loop_detached or cop.outside_barrier:
					continue
				var ds: float = SpatialIndex.signed_s_delta(cop.s, ev.s, loop_len)
				# Slight preference when a pursuer is chasing from behind rather than far ahead.
				var weighted: float = absf(ds) + (6.0 if ds < -3.0 else 0.0)
				if weighted < min_cop_dist:
					min_cop_dist = weighted
			if min_cop_dist < best_score:
				best_score = min_cop_dist
				best_evader = ev
		if best_evader != null:
			return best_evader
		return super.select_focus_racer(ctx)

	func step_fixed_rules(ctx: RuleTypes.RuleTickContext) -> void:
		if ctx == null:
			return
		ctx.pursuit_heat_level = 4
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null:
				r.ai_heat_level = 4

		var disable_pin_bust: bool = ctx.rule_config != null and bool(ctx.rule_config.get("disablePinBust", false))
		if not disable_pin_bust:
			var bust_pin_sec: float = DEFAULT_BUST_PIN_SEC
			if ctx.rule_config != null and ctx.rule_config.has("bustPinSec"):
				var raw_sec: Variant = ctx.rule_config.get("bustPinSec", DEFAULT_BUST_PIN_SEC)
				if raw_sec is int or raw_sec is float:
					bust_pin_sec = clampf(float(raw_sec), 0.6, 4.0)
			step_timed_pin_bust(ctx, bust_pin_sec, 0, 1)
		super.step_fixed_rules(ctx)

	func is_event_goal_reached(ctx: RuleTypes.RuleTickContext) -> bool:
		if ctx == null or ctx.racers.is_empty():
			return false
		var racer_cars_found := false
		var all_racers_eliminated := true
		var n_racers := ctx.racers.size()
		for i in range(n_racers):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r == null or r.team_id != 0:
				continue
			racer_cars_found = true
			if r.finished:
				return true
			if not r.eliminated:
				all_racers_eliminated = false
		if racer_cars_found and all_racers_eliminated:
			return true
		return false

