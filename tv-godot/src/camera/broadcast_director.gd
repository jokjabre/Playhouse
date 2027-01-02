class_name BroadcastDirector extends RefCounted
## Predictive TV Broadcast Director orchestrating the 6 shot grammars:
## 1. Pre-race Venue Establish (0.0..2.5s)
## 2. Location / Loop / Jump / Apex Tripod Stations (with early loop preemption)
## 3. Multi-Diorama Track-Anchored Overviews (best action / most cars)
## 4. High-Altitude Top View ("heli_top") for messy crashes & pileups
## 5. Broadcast Rail / Heli Follow
## 6. 1v1 Battle / Pursuit Close-Up (earned via story heat)

const ESTABLISH_SEC: float = 2.5

var story: BroadcastStoryTracker = BroadcastStoryTracker.new()
var active_station: CourseCameraNetwork.CameraStation = null
var active_grammar: String = "establish" # "establish" | "station" | "diorama" | "top_down" | "heli_top" | "follow" | "duel"
var hold_timer: float = 0.0
var last_cut_occurred: bool = false
var _last_round_clock: float = 0.0
var _shot_cycle_idx: int = 0


func reset() -> void:
	story.reset()
	active_station = null
	active_grammar = "establish"
	hold_timer = 0.0
	last_cut_occurred = false
	_last_round_clock = 0.0
	_shot_cycle_idx = 0


func apply(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	pose: CameraTypes.CameraTargetPose
) -> void:
	var dt: float = maxf(0.0, ctx.dt)
	last_cut_occurred = false
	var is_calm: bool = (ctx.camera_pacing_lane == "calm")
	var min_hold: float = 17.0 if is_calm else 13.0
	var max_hold: float = 26.0 if is_calm else 21.0

	if ctx.tv_director_clock + 0.5 < _last_round_clock:
		reset()
	_last_round_clock = ctx.tv_director_clock

	var pool: Array = ctx.sorted_now if not ctx.sorted_now.is_empty() else ctx.racers
	story.update(pool, ctx.course, ctx.locked_racer_id, ctx.exclude_finished_racers, dt)
	var focus_r: Variant = story.focus_racer if story.focus_racer != null else shared.cam_focus
	var dir := ctx.director
	dir.read_racer_kinematics(focus_r, ctx.course, ctx.interp)
	var focus_pos: Vector3 = dir._scratch_pos
	var has_rival: bool = story.rival_racer != null
	var rival_pos := focus_pos
	if has_rival:
		dir.read_racer_kinematics(story.rival_racer, ctx.course, ctx.interp)
		rival_pos = dir._scratch_pos

	var net := ctx.course_camera_network
	# 1. Pre-race Venue Establish (0..2.5s)
	if ctx.tv_director_clock < ESTABLISH_SEC and net != null and not net.establishing_stations.is_empty():
		var est := net.establishing_stations[0]
		if active_grammar != "establish":
			active_grammar = "establish"
			active_station = est
			hold_timer = 0.0
			pose.snap_cut = true
			last_cut_occurred = true
		CameraStationSolver.apply_station(est, ctx, focus_pos, rival_pos, has_rival, pose)
		dir.action_shot_id = "establish:" + est.id
		return

	hold_timer += dt
	var pred_s: float = story.predicted_s
	var focus_s: float = CameraDirector.read_s(focus_r)
	var cur_id: String = active_station.id if active_station != null else ""

	# 2. Early loop preemption: cut BEFORE cars enter the loop, never after they exit!
	var preempt_loop: CourseCameraNetwork.CameraStation = _find_approaching_loop_station(net, pool, focus_s, pred_s, ctx.exclude_finished_racers)
	if (
		preempt_loop != null
		and (active_grammar != "station" or active_station != preempt_loop)
		and hold_timer >= 2.0
	):
		active_grammar = "station"
		active_station = preempt_loop
		hold_timer = 0.0
		pose.snap_cut = true
		last_cut_occurred = true
		CameraStationSolver.apply_station(preempt_loop, ctx, focus_pos, rival_pos, has_rival, pose)
		dir.action_shot_id = preempt_loop.id
		return

	# 3. High-Altitude Top View for messy crashes / pileups / spread chaos
	if (
		story.chaos_level >= 0.65
		and not (active_grammar == "station" and active_station != null and active_station.kind == "loop")
		and active_grammar != "heli_top"
		and hold_timer >= 3.0
	):
		active_grammar = "heli_top"
		active_station = null
		hold_timer = 0.0
		pose.snap_cut = false # Smooth cinematic glide upward!
		last_cut_occurred = true

	var cur_loop_empty: bool = (
		active_grammar == "station"
		and active_station != null
		and active_station.kind == "loop"
		and hold_timer >= 2.5
		and not _any_car_in_station(active_station, net, pool, ctx.exclude_finished_racers)
	)
	var cur_valid: bool = (
		active_station != null
		and net != null
		and active_station.covers_s(focus_s, net.total_length, net.is_closed_loop)
	)
	var pred_st: CourseCameraNetwork.CameraStation = net.pick_best_station_for_s(pred_s, cur_id, is_calm) if net != null else null

	var should_switch: bool = false
	if active_grammar == "establish":
		should_switch = true
	elif cur_loop_empty:
		should_switch = true
	elif active_grammar == "heli_top":
		should_switch = (hold_timer >= 7.5 and story.chaos_level < 0.25) or hold_timer >= max_hold
	elif active_grammar == "station" and not cur_valid and hold_timer >= 4.5:
		should_switch = true
	elif hold_timer >= max_hold:
		should_switch = true
	elif hold_timer >= min_hold and pred_st != null and (pred_st.kind == "loop" or pred_st.kind == "landmark"):
		should_switch = true
	elif hold_timer >= min_hold and story.section_twisty_or_hazard and active_grammar == "follow":
		should_switch = true

	if should_switch:
		var prev_grammar: String = active_grammar
		var chosen_st: CourseCameraNetwork.CameraStation = null
		if pred_st != null and (pred_st.kind == "loop" or pred_st.kind == "landmark"):
			chosen_st = pred_st

		var slot: int = _shot_cycle_idx % 3
		if chosen_st != null:
			active_grammar = "station"
			active_station = chosen_st
			pose.snap_cut = true
		elif slot == 0 and net != null and not net.diorama_stations.is_empty():
			var d_st := net.pick_best_diorama_station(pool, ctx.course, focus_r, cur_id)
			active_grammar = "diorama"
			active_station = d_st
			dir.active_diorama_id = d_st.id if d_st != null else ""
			dir.active_diorama_hold = 0.0
			_shot_cycle_idx += 1
			var dist_to_d: float = dir.cam_pos.distance_to(d_st.pos) if d_st != null else 0.0
			pose.snap_cut = (prev_grammar == "establish" or dist_to_d > 55.0)
		elif (slot == 1 or story.section_twisty_or_hazard) and active_grammar != "top_down":
			active_grammar = "top_down"
			active_station = null
			_shot_cycle_idx += 1
			pose.snap_cut = false # Smooth cinematic glide overhead!
		elif not is_calm and story.duel_active:
			active_grammar = "duel"
			active_station = null
			_shot_cycle_idx += 1
			pose.snap_cut = (prev_grammar == "station")
		else:
			active_grammar = "follow"
			active_station = null
			_shot_cycle_idx += 1
			pose.snap_cut = (prev_grammar == "station")
		hold_timer = 0.0
		last_cut_occurred = true

	# 4. Apply chosen shot grammar
	if active_grammar == "station" and active_station != null:
		CameraStationSolver.apply_station(active_station, ctx, focus_pos, rival_pos, has_rival, pose)
		dir.action_shot_id = active_station.id
	elif active_grammar == "diorama":
		CameraDioramaSolver.apply_diorama(ctx, shared, pose, story.story_heat)
		dir.action_shot_id = "diorama:" + (dir.active_diorama_id if not dir.active_diorama_id.is_empty() else "auto")
	elif active_grammar == "top_down":
		CameraDioramaSolver.apply_top_down(ctx, shared, focus_pos, story.story_heat, pose)
		dir.action_shot_id = "top-down"
	elif active_grammar == "heli_top":
		CameraDioramaSolver.apply_heli_top(ctx, shared, story.chaos_pos, pose)
		dir.action_shot_id = "heli-top"
	elif active_grammar == "duel":
		CameraFollowSolver.apply_broadcast_follow(ctx, shared, pose, true)
		dir.action_shot_id = "duel-follow"
	else:
		CameraFollowSolver.apply_broadcast_follow(ctx, shared, pose, false)
		dir.action_shot_id = "rail-follow"


static func _find_approaching_loop_station(
	net: CourseCameraNetwork,
	racers: Array,
	focus_s: float,
	pred_s: float,
	exclude_finished: bool
) -> CourseCameraNetwork.CameraStation:
	if net == null:
		return null
	for st in net.stations:
		if st == null or st.kind != "loop":
			continue
		if st.covers_s(focus_s, net.total_length, net.is_closed_loop) or st.covers_s(pred_s, net.total_length, net.is_closed_loop):
			return st
		for r in racers:
			if r == null or CameraDirector.is_racer_camera_excluded(r, exclude_finished):
				continue
			if st.covers_s(CameraDirector.read_s(r), net.total_length, net.is_closed_loop):
				return st
	return null


static func _any_car_in_station(
	st: CourseCameraNetwork.CameraStation,
	net: CourseCameraNetwork,
	racers: Array,
	exclude_finished: bool
) -> bool:
	if st == null or net == null:
		return false
	for r in racers:
		if r == null or CameraDirector.is_racer_camera_excluded(r, exclude_finished):
			continue
		if st.covers_s(CameraDirector.read_s(r), net.total_length, net.is_closed_loop):
			return true
	return false
