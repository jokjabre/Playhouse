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

	func get_id() -> String:
		return "show"

	func get_required_topology() -> String:
		return "sprint"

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
	const DEFAULT_BUST_PIN_SEC: float = 1.8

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
		var heat := RuleTypes.get_heat_profile(ctx.pursuit_heat_level)
		if RuleTypes.is_pursuer_role(racer.role_id):
			# Keep Heat scaling hungry and tactical so cops stay tight behind evaders without running miles ahead.
			out_mod.speed_multiplier = maxf(out_mod.speed_multiplier, minf(heat.speed_bonus, 1.12))
			out_mod.pit_power_scale *= heat.pit_power
			out_mod.steer_authority_scale = maxf(out_mod.steer_authority_scale, heat.steer_boost)
			out_mod.max_yaw_offset = maxf(out_mod.max_yaw_offset, heat.block_yaw_cap)
			out_mod.rubber_band_scale *= heat.catchup_scale
			out_mod.straight_speed_bonus = maxf(out_mod.straight_speed_bonus, 1.04 + float(heat.level) * 0.015)
		elif racer.role_id == "evader":
			out_mod.steer_authority_scale = maxf(out_mod.steer_authority_scale, 1.14)
			out_mod.straight_speed_bonus = maxf(out_mod.straight_speed_bonus, 1.055)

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
		var max_evader_lead: float = 0.0
		var nearest_cop_s: float = INF
		var has_active_cop: bool = false
		var lead_evader_s: float = -INF
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r == null or r.eliminated or r.finished or r.waiting_to_start:
				continue
			if RuleTypes.is_pursuer_role(r.role_id):
				if not r.in_ocean and not r.respawning:
					has_active_cop = true
					nearest_cop_s = minf(nearest_cop_s, r.s)
			elif r.team_id == 0:
				lead_evader_s = maxf(lead_evader_s, r.s)
		if has_active_cop and lead_evader_s > -INF:
			max_evader_lead = maxf(0.0, lead_evader_s - nearest_cop_s)
		var next_heat: int = RuleTypes.resolve_auto_heat_level(ctx.race_time, max_evader_lead)
		ctx.pursuit_heat_level = maxi(ctx.pursuit_heat_level, next_heat)
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null:
				r.ai_heat_level = ctx.pursuit_heat_level

		var bust_pin_sec: float = DEFAULT_BUST_PIN_SEC
		if ctx.rule_config != null and ctx.rule_config.has("bustPinSec"):
			var raw_sec: Variant = ctx.rule_config.get("bustPinSec", DEFAULT_BUST_PIN_SEC)
			if raw_sec is int or raw_sec is float:
				bust_pin_sec = clampf(float(raw_sec), 1.0, 4.0)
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

