class_name BuiltinRuleSets extends RefCounted
## Built-in EventRuleSet implementations for "race", "show", "circuit", and "endless".


class RaceRuleSet extends EventRuleSet:
	func get_id() -> String:
		return "race"

	func get_required_topology() -> String:
		return "open-ended"

	func is_show_mode() -> bool:
		return false


class ShowRuleSet extends EventRuleSet:
	const PAN_ARRIVAL_SEC: float = 1.05

	func get_id() -> String:
		return "show"

	func get_required_topology() -> String:
		return "open-ended"

	func is_show_mode() -> bool:
		return true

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
			r.role_id = "show-solo"
			r.waiting_to_start = i > 0
		if not racers.is_empty():
			StartingGrid.activate_show_car(racers[0] as SimTypes.RacerStateData)

	func step_pacing(ctx: RuleTypes.RuleTickContext) -> void:
		if ctx == null:
			return
		var n: int = ctx.racers.size()
		if n == 0:
			ctx.active_show_car = null
			ctx.focus_car = null
			return

		var idx: int = clampi(ctx.show_active_index, 0, n - 1)
		ctx.show_active_index = idx
		var active := ctx.racers[idx] as SimTypes.RacerStateData
		ctx.active_show_car = active
		ctx.focus_car = active

		if ctx.show_panning_to_next:
			ctx.show_pan_elapsed += maxf(0.0, ctx.dt)
			if ctx.show_pan_elapsed >= PAN_ARRIVAL_SEC:
				ctx.show_panning_to_next = false
				ctx.show_pan_elapsed = 0.0
				ctx.show_car_elapsed = 0.0
				StartingGrid.activate_show_car(active)
			return

		ctx.show_car_elapsed += maxf(0.0, ctx.dt)

	func resolve_racer_modifiers(
		_racer: StartingGrid.GridRacerState,
		_ctx: RuleTypes.RuleTickContext,
		out_mod: RuleTypes.PhysicsModifierData
	) -> void:
		out_mod.reset()
		out_mod.rubber_band_scale = 0.0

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
		return "closed-circuit"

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
			r.on_finish_spur = false

	func step_fixed_rules(ctx: RuleTypes.RuleTickContext) -> void:
		if ctx == null:
			return
		ctx.target_laps = resolve_target_laps(ctx.rule_config)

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
			if ctx.course != null and ctx.course.finish_spur != null:
				racer.on_finish_spur = true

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
		_preset: PresetTypes.ShowPresetData
	) -> void:
		if req != null:
			req.topology = "endless"
			req.build_finish_spur = false

	func is_event_goal_reached(_ctx: RuleTypes.RuleTickContext) -> bool:
		return false
