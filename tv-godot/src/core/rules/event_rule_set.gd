class_name EventRuleSet extends RefCounted
## Pure RefCounted base contract for event rule sets (race, show, circuit, endless, etc.).
## Owns 120 Hz SimulationStep rules, takeoffs, interactions, periodic eliminations,
## scoring, round end, focus selection, and round pacing. Zero per-tick heap allocations.


var _event_id: String = "race"
var _required_topology: String = "sprint"
var _show_mode: bool = false


func configure_from_event_meta(meta: SceneCatalogLoader.EventMeta) -> void:
	if meta == null:
		return
	_event_id = meta.id
	_required_topology = meta.topology if not meta.topology.is_empty() else "sprint"
	_show_mode = (meta.takeoff == "one-by-one")


func get_id() -> String:
	return _event_id


func get_required_topology() -> String:
	return _required_topology


func is_show_mode() -> bool:
	return _show_mode


func configure_course_request(
	req: RuleTypes.CourseRequest,
	_scene: SceneTypes.SceneData
) -> void:
	if req != null:
		req.topology = get_required_topology()
		if req.topology == "endless":
			req.build_finale_spur = false


func prepare_grid(
	racers: Array,
	_course: SimTypes.TrackCourseData,
	_rule_config: Dictionary
) -> void:
	WaterPhysics.reset_backup_counter()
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
		r.post_finale_mode = 0
		r.just_takedown_impact = 0.0
		r.just_completed_lap = false
		r.on_finale_spur = false
		r.spur_s = 0.0
		r.crossed_finale = false
		r.finale_slot_index = -1
		r.finale_phase_timer = 0.0
		r.finale_settled = false
		r.finale_free_body_active = false
		r.bust_pin_timer = 0.0
		r.oob_mode = ""
		r.ai_maneuver = 0
		r.ai_maneuver_timer = 0.0
		r.ai_maneuver_cooldown = 0.0
		r.chase_telegraph_timer = 0.0
		r.chase_telegraph_side = 0.0
		r.chase_escape_boost_timer = 0.0
		r.chase_recovery_grace_timer = 0.0
		r.ai_overtake_side = 0
		r.ai_overtake_commit_timer = 0.0
		r.ai_heat_level = 4
		r.ai_backup_active = false
		r.ai_backup_delay = 0.0
		r.ai_backup_wave_slot = 0
		r.draft_slingshot_timer = 0.0
		r.prev_drafting = false
		r.booster_cooldown = 0.0
		r.booster_fx_timer = 0.0
		r.just_boosted = 0.0
		r.slick_timer = 0.0
		r.slick_cooldown = 0.0
		r.just_oil_slipped = 0.0
		r.sweeper_cooldown = 0.0
		r.just_sweeper_hit = 0.0
		r.sweeper_hit_fx = 0.0
		r.sweeper_hit_dir = 1.0
		r.overhang_side = 0
		r.overhang_timer = 0.0
		r.wall_scrub_timer = 0.0
		r.hazard_recovery_timer = 0.0


func step_takeoff_scheduler(ctx: RuleTypes.RuleTickContext) -> void:
	if ctx == null or ctx.racers.is_empty():
		return
	var mode: String = ctx.takeoff_mode
	if mode == "simultaneous":
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null and r.waiting_to_start:
				r.waiting_to_start = false
		return
	if mode == "staggered":
		var interval: float = maxf(0.25, ctx.takeoff_param_sec)
		ctx.takeoff_timer += maxf(0.0, ctx.dt)
		while ctx.takeoff_next_index < ctx.racers.size():
			var r := ctx.racers[ctx.takeoff_next_index] as StartingGrid.GridRacerState
			if r == null or not r.waiting_to_start:
				ctx.takeoff_next_index += 1
				continue
			if ctx.takeoff_next_index == 0 or ctx.takeoff_timer >= interval:
				r.waiting_to_start = false
				ctx.takeoff_timer = 0.0
				ctx.takeoff_next_index += 1
			else:
				break
		return
	if mode == "waves":
		var delay: float = maxf(0.25, ctx.takeoff_param_sec)
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r == null or not r.waiting_to_start:
				continue
			if r.team_id == 0 or ctx.race_time >= delay:
				r.waiting_to_start = false


func step_pacing(ctx: RuleTypes.RuleTickContext) -> void:
	if ctx == null:
		return
	step_takeoff_scheduler(ctx)
	ctx.active_show_car = null
	ctx.focus_car = select_focus_racer(ctx)


func resolve_racer_modifiers(
	racer: StartingGrid.GridRacerState,
	ctx: RuleTypes.RuleTickContext,
	out_mod: RuleTypes.PhysicsModifierData
) -> void:
	out_mod.reset()
	if ctx == null:
		return
	if ctx.boundary_mode == "walled":
		out_mod.allow_rail_vault = 0
	elif ctx.boundary_mode == "open-edges":
		out_mod.allow_rail_vault = 1
	if racer != null and racer.team_id >= 0 and racer.team_id < ctx.team_modifiers.size():
		var mods := ctx.team_modifiers[racer.team_id]
		var params := ctx.team_modifier_params[racer.team_id]
		var count := mods.size()
		for i in range(count):
			out_mod.apply_modifier_id(mods[i], params[i])
	var catch_up_enabled: bool = ctx.pack_catch_up
	if ctx.rule_config != null and ctx.rule_config.has("packCatchUp"):
		catch_up_enabled = bool(ctx.rule_config["packCatchUp"])
	if not catch_up_enabled:
		out_mod.rubber_band_scale = 0.0


func step_hazards(_ctx: RuleTypes.RuleTickContext) -> void:
	# Reserved no-op hook for future static/moving track hazards.
	pass


func step_scoring(ctx: RuleTypes.RuleTickContext) -> void:
	if ctx == null or ctx.scoring_mode != "score":
		return
	var metric: String = ctx.score_metric
	var dt: float = maxf(0.0, ctx.dt)
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null or r.eliminated or r.waiting_to_start:
			continue
		if metric == "drift":
			r.rule_score += absf(r.drift_intensity) * dt * 10.0
		elif metric == "airtime":
			if r.airborne and not r.in_ocean and not r.in_water:
				r.rule_score += dt * 10.0
		elif metric == "top-speed":
			if r.top_speed > r.rule_score:
				r.rule_score = r.top_speed


func step_periodic_eliminations(ctx: RuleTypes.RuleTickContext) -> void:
	if ctx == null or ctx.periodic_elim_mode == "none" or ctx.racers.size() < 2:
		return
	var mode: String = ctx.periodic_elim_mode
	if mode == "last-every":
		if ctx.race_time < ctx.periodic_elim_grace_sec:
			return
		var interval: float = maxf(1.0, ctx.periodic_elim_param_sec)
		ctx.elim_timer += maxf(0.0, ctx.dt)
		if ctx.elim_timer >= interval:
			ctx.elim_timer = 0.0
			_eliminate_trailing_active(ctx, "periodic")
		return
	if mode == "last-each-lap":
		var max_lap: int = 0
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null and not r.eliminated and r.lap > max_lap:
				max_lap = r.lap
		if max_lap > ctx.last_elim_lap:
			ctx.last_elim_lap = max_lap
			_eliminate_trailing_active(ctx, "last-each-lap")


func _eliminate_trailing_active(ctx: RuleTypes.RuleTickContext, reason: String) -> void:
	var active_count: int = 0
	var trailing: StartingGrid.GridRacerState = null
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null or r.eliminated or r.finished:
			continue
		active_count += 1
		if trailing == null or compare_standings(r, trailing) > 0:
			trailing = r
	if active_count >= 2 and trailing != null:
		trailing.eliminated = true
		trailing.elimination_reason = reason
		trailing.finish_time = ctx.race_time


func step_fixed_rules(ctx: RuleTypes.RuleTickContext) -> void:
	if ctx == null:
		return
	step_hazards(ctx)
	step_scoring(ctx)
	step_periodic_eliminations(ctx)
	if ctx.first_finisher_index < 0:
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null and r.finished:
				ctx.first_finisher_index = i
				break


## Zero-GC fixed-step timed-pin bust detection for opposing teams.
## Eliminates target_team_id cars when pinned against a wall or sandwiched between 2+ pursuers.
func step_timed_pin_bust(
	ctx: RuleTypes.RuleTickContext,
	bust_pin_sec: float,
	target_team_id: int = 0,
	pursuer_team_id: int = 1
) -> void:
	if ctx == null or ctx.course == null:
		return
	var n_racers := ctx.racers.size()
	if n_racers < 2:
		return
	var half_width := ctx.course.track_half_width
	var edge_threshold := half_width - 1.15
	var dt := maxf(0.0, ctx.dt)
	var safe_limit := maxf(0.1, bust_pin_sec)
	var is_loop := ctx.course.is_closed_loop
	var total_len := ctx.course.total_length
	var half_len := total_len * 0.5

	for i in range(n_racers):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null or r.team_id != target_team_id or r.eliminated or r.finished or r.waiting_to_start:
			continue

		var r_lat := r.lateral
		var r_s := r.s
		var is_near_edge := absf(r_lat) >= edge_threshold
		var has_near_edge_pursuer := false
		var has_left_pursuer := false
		var has_right_pursuer := false

		for j in range(n_racers):
			if i == j:
				continue
			var p := ctx.racers[j] as StartingGrid.GridRacerState
			if p == null or p.team_id != pursuer_team_id or p.eliminated or p.finished or p.waiting_to_start:
				continue

			var ds := absf(p.s - r_s)
			if is_loop and total_len > 0.0 and ds > half_len:
				ds = total_len - ds
			var d_lat := absf(p.lateral - r_lat)

			# Wall-pin condition: |ds| < 3.6, |d_lat| < 2.2
			if is_near_edge and not has_near_edge_pursuer:
				if ds < 3.6 and d_lat < 2.2:
					has_near_edge_pursuer = true

			# Sandwich condition: |ds| < 3.8 and |d_lat| < 2.5
			if ds < 3.8 and d_lat < 2.5:
				if p.lateral < r_lat:
					has_left_pursuer = true
				elif p.lateral > r_lat:
					has_right_pursuer = true

			if (is_near_edge and has_near_edge_pursuer) or (has_left_pursuer and has_right_pursuer):
				break

		var is_pinned := (is_near_edge and has_near_edge_pursuer) or (has_left_pursuer and has_right_pursuer)
		if is_pinned:
			r.bust_pin_timer += dt
			if r.spin_out_timer > 0.05 and is_near_edge and has_near_edge_pursuer:
				r.bust_pin_timer += dt * 1.35
			r.speed = maxf(6.0, r.speed * (1.0 - 0.85 * dt))
			if r.bust_pin_timer >= safe_limit - 0.0001:
				r.eliminated = true
				r.elimination_reason = "busted"
				r.finish_time = ctx.race_time
				r.just_takedown_impact = maxf(r.just_takedown_impact, 6.0)
		else:
			r.bust_pin_timer = maxf(0.0, r.bust_pin_timer - dt * 0.85)



func on_racer_collision(
	a: StartingGrid.GridRacerState,
	b: StartingGrid.GridRacerState,
	impact_speed: float,
	ctx: RuleTypes.RuleTickContext
) -> void:
	if ctx == null or a == null or b == null:
		return
	var mode: String = ctx.collision_mode
	if mode == "spinout-on-hit" and impact_speed >= 2.2:
		if a.speed <= b.speed:
			a.spin_out_timer = maxf(a.spin_out_timer, 1.1)
		else:
			b.spin_out_timer = maxf(b.spin_out_timer, 1.1)
	elif mode == "takedown-on-hit" and impact_speed >= 3.2:
		var victim: StartingGrid.GridRacerState = a if a.speed < b.speed else b
		var attacker: StartingGrid.GridRacerState = b if victim == a else a
		if not victim.eliminated and not victim.finished:
			victim.eliminated = true
			victim.elimination_reason = "takedown"
			victim.finish_time = ctx.race_time
			victim.just_takedown_impact = impact_speed
			attacker.just_takedown_impact = impact_speed
			if ctx.scoring_mode == "score" and ctx.score_metric == "takedowns":
				attacker.rule_score += 1.0


func on_lap_completed(
	racer: StartingGrid.GridRacerState,
	new_lap: int,
	ctx: RuleTypes.RuleTickContext
) -> void:
	if racer == null or ctx == null:
		return
	if ctx.finish_trigger == "n-laps" and new_lap >= ctx.target_laps and not racer.finished:
		racer.finished = true
		racer.finish_time = ctx.race_time
		if ctx.course != null and ctx.course.finale_spur != null and ctx.course.spur_branch_s <= 1.0:
			racer.on_finale_spur = true
			racer.spur_s = maxf(0.0, racer.s - maxf(0.0, ctx.course.spur_branch_s))


func on_racer_out_of_bounds(
	racer: StartingGrid.GridRacerState,
	ctx: RuleTypes.RuleTickContext
) -> void:
	if racer == null or ctx == null:
		return
	var eff_oob := racer.oob_mode if not racer.oob_mode.is_empty() else ctx.oob_mode
	if eff_oob == "eliminate" and not racer.eliminated and not racer.finished:
		racer.eliminated = true
		racer.elimination_reason = "busted" if racer.role_id == "evader" else "oob"
		racer.finish_time = ctx.race_time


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


func compare_standings_for_mode(
	a: SimTypes.RacerStateData,
	b: SimTypes.RacerStateData,
	scoring_mode: String
) -> int:
	var ga := a as StartingGrid.GridRacerState
	var gb := b as StartingGrid.GridRacerState
	if scoring_mode == "survival-order" and ga != null and gb != null:
		if ga.eliminated != gb.eliminated:
			return 1 if ga.eliminated else -1
		if ga.eliminated and gb.eliminated:
			if ga.finish_time > gb.finish_time:
				return -1
			if ga.finish_time < gb.finish_time:
				return 1
		return compare_standings(a, b)
	if scoring_mode == "score" and ga != null and gb != null:
		if not is_equal_approx(ga.rule_score, gb.rule_score):
			return -1 if ga.rule_score > gb.rule_score else 1
		return compare_standings(a, b)
	if scoring_mode == "group-outcome" and ga != null and gb != null:
		var a_ok: bool = not ga.eliminated
		var b_ok: bool = not gb.eliminated
		if a_ok != b_ok:
			return -1 if a_ok else 1
	return compare_standings(a, b)


func select_focus_racer(ctx: RuleTypes.RuleTickContext) -> SimTypes.RacerStateData:
	if ctx == null or ctx.racers.is_empty():
		return null
	var mode: String = ctx.focus_mode
	if mode == "active-solo":
		return ctx.active_show_car
	if mode == "chase-pair":
		return _select_chase_pair_focus(ctx)
	if mode == "bubble-last":
		return _select_bubble_last_focus(ctx)
	if mode == "action-leader":
		return _select_action_leader_focus(ctx)

	# Default: pack-or-player
	var best: SimTypes.RacerStateData = null
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null or r.eliminated:
			continue
		if r.in_ocean or r.hidden_for_respawn or r.respawning or r.hazard_airborne or r.loop_detached or r.outside_barrier:
			continue
		if r.is_player and not r.finished:
			return r
		if best == null or compare_standings(r, best) < 0:
			best = r
	return best if best != null else (ctx.racers[0] as SimTypes.RacerStateData)


func _select_chase_pair_focus(ctx: RuleTypes.RuleTickContext) -> SimTypes.RacerStateData:
	var best_pursuer: StartingGrid.GridRacerState = null
	var fallback_pursuer: StartingGrid.GridRacerState = null
	var best_dist: float = INF
	var loop_len: float = ctx.course.total_length if (ctx.course != null and ctx.course.is_closed_loop) else 0.0
	for i in range(ctx.racers.size()):
		var p := ctx.racers[i] as StartingGrid.GridRacerState
		if p == null or p.eliminated or p.finished or (p.role_id != "pursuer" and p.role_id != "cop"):
			continue
		if p.in_ocean or p.hidden_for_respawn or p.respawning or p.hazard_airborne or p.loop_detached or p.outside_barrier:
			continue
		if fallback_pursuer == null:
			fallback_pursuer = p
		for j in range(ctx.racers.size()):
			var t := ctx.racers[j] as StartingGrid.GridRacerState
			if t == null or t == p or t.eliminated or t.finished or t.team_id == p.team_id:
				continue
			if t.in_ocean or t.hidden_for_respawn or t.respawning or t.hazard_airborne or t.loop_detached or t.outside_barrier:
				continue
			var d: float = absf(SpatialIndex.signed_s_delta(p.s, t.s, loop_len))
			if d < best_dist:
				best_dist = d
				best_pursuer = p
	if best_pursuer != null:
		return best_pursuer
	if fallback_pursuer != null:
		return fallback_pursuer
	return _select_action_leader_focus(ctx)


func _select_bubble_last_focus(ctx: RuleTypes.RuleTickContext) -> SimTypes.RacerStateData:
	# Periodic brief glance at the leader (1.5s every 6.0s)
	if fmod(ctx.race_time, 6.0) >= 4.5:
		var leader: StartingGrid.GridRacerState = null
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r == null or r.eliminated or r.finished:
				continue
			if leader == null or compare_standings(r, leader) < 0:
				leader = r
		if leader != null:
			return leader
	var trailing: StartingGrid.GridRacerState = null
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null or r.eliminated or r.finished:
			continue
		if trailing == null or compare_standings(r, trailing) > 0:
			trailing = r
	return trailing if trailing != null else (ctx.racers[0] as SimTypes.RacerStateData)


func _select_action_leader_focus(ctx: RuleTypes.RuleTickContext) -> SimTypes.RacerStateData:
	var best: StartingGrid.GridRacerState = null
	var best_score: float = -INF
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null or r.eliminated or r.finished:
			continue
		var action_val: float = r.rule_score + (6.0 if r.airborne else 0.0) + absf(r.drift_intensity) * 4.0
		if best == null or action_val > best_score:
			best_score = action_val
			best = r
	return best if best != null else (ctx.racers[0] as SimTypes.RacerStateData)


func evaluate_round_end(ctx: RuleTypes.RuleTickContext) -> bool:
	if ctx == null or ctx.racers.is_empty():
		return false
	var mode: String = ctx.round_end_mode
	if mode == "never":
		return false
	if mode == "timer-expires":
		return ctx.time_limit_sec > 0.0 and ctx.race_time >= ctx.time_limit_sec
	if mode == "first-finishes":
		if ctx.first_finisher_index >= 0 and ctx.first_finisher_index < ctx.racers.size():
			var w := ctx.racers[ctx.first_finisher_index] as StartingGrid.GridRacerState
			if w != null and w.finished:
				# Never freeze other cars; wait until winner finale animation settles cleanly.
				return w.finale_settled or w.finale_free_body_active
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null and r.finished and (r.finale_settled or r.finale_free_body_active):
				return true
		return false
	if mode == "last-standing":
		var alive: int = 0
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r != null and not r.eliminated:
				alive += 1
		return alive <= 1
	if mode == "group-resolved":
		var found_group: bool = false
		for i in range(ctx.racers.size()):
			var r := ctx.racers[i] as StartingGrid.GridRacerState
			if r == null or r.team_id != ctx.target_group_team_id:
				continue
			found_group = true
			if not r.eliminated and not r.finished:
				return false
		return found_group
	# Default: all-done
	var any_active: bool = false
	for i in range(ctx.racers.size()):
		var r := ctx.racers[i] as StartingGrid.GridRacerState
		if r == null or r.eliminated:
			continue
		any_active = true
		if not r.finished:
			return false
	return any_active


func is_event_goal_reached(ctx: RuleTypes.RuleTickContext) -> bool:
	return evaluate_round_end(ctx)
