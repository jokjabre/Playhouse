class_name EventRuleSet extends RefCounted
## Pure RefCounted base contract for event rule sets (race, show, circuit, pursuit, drift, etc.).
## Rules run inside the 120 Hz SimulationStep loop with zero per-tick heap allocations.


func get_id() -> String:
	return "race"


func get_required_topology() -> String:
	return "open-ended"


func is_show_mode() -> bool:
	return false


func configure_course_request(
	req: RuleTypes.CourseRequest,
	_preset: PresetTypes.ShowPresetData
) -> void:
	if req != null:
		req.topology = get_required_topology()


func prepare_grid(
	racers: Array,
	_course: SimTypes.TrackCourseData,
	_rule_config: Dictionary
) -> void:
	for i in range(racers.size()):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		r.waiting_to_start = false
		r.role_id = "racer"
		r.team_id = 0
		r.target_racer_index = -1
		r.lap = 0
		r.total_s = r.s
		r.rule_score = 0.0
		r.eliminated = false
		r.elimination_reason = ""
		r.spin_out_timer = 0.0
		r.drift_intensity = 0.0
		r.post_finish_mode = 0
		r.just_takedown_impact = 0.0
		r.just_completed_lap = false
		r.on_finish_spur = false
		r.spur_s = 0.0
		r.crossed_finish = false
		r.finish_slot_index = -1
		r.finish_phase_timer = 0.0
		r.finish_settled = false
		r.finish_free_body_active = false


func resolve_racer_modifiers(
	_racer: StartingGrid.GridRacerState,
	_ctx: RuleTypes.RuleTickContext,
	out_mod: RuleTypes.PhysicsModifierData
) -> void:
	out_mod.reset()


func step_fixed_rules(_ctx: RuleTypes.RuleTickContext) -> void:
	pass


func on_racer_collision(
	_a: StartingGrid.GridRacerState,
	_b: StartingGrid.GridRacerState,
	_impact_speed: float,
	_ctx: RuleTypes.RuleTickContext
) -> void:
	pass


func on_lap_completed(
	_racer: StartingGrid.GridRacerState,
	_new_lap: int,
	_ctx: RuleTypes.RuleTickContext
) -> void:
	pass


func on_racer_out_of_bounds(
	_racer: StartingGrid.GridRacerState,
	_ctx: RuleTypes.RuleTickContext
) -> void:
	pass


## Returns -1 if `a` ranks ahead of `b`, +1 if `b` ranks ahead of `a`, or 0 on tie.
func compare_standings(a: SimTypes.RacerStateData, b: SimTypes.RacerStateData) -> int:
	if a == null and b == null:
		return 0
	if a == null:
		return 1
	if b == null:
		return -1
	if a.finished and b.finished:
		if a.finish_time < b.finish_time:
			return -1
		if a.finish_time > b.finish_time:
			return 1
		return 0
	if a.finished != b.finished:
		return -1 if a.finished else 1
	var ga := a as StartingGrid.GridRacerState
	var gb := b as StartingGrid.GridRacerState
	if ga != null and gb != null:
		if ga.lap != gb.lap:
			return -1 if ga.lap > gb.lap else 1
		if ga.total_s > gb.total_s:
			return -1
		if ga.total_s < gb.total_s:
			return 1
	if a.s > b.s:
		return -1
	if a.s < b.s:
		return 1
	return 0


func select_focus_racer(ctx: RuleTypes.RuleTickContext) -> SimTypes.RacerStateData:
	if ctx == null or ctx.racers.is_empty():
		return null
	var best: SimTypes.RacerStateData = null
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as SimTypes.RacerStateData
		if r == null:
			continue
		if r.is_player:
			return r
		if best == null or compare_standings(r, best) < 0:
			best = r
	return best


func is_event_goal_reached(_ctx: RuleTypes.RuleTickContext) -> bool:
	return false
