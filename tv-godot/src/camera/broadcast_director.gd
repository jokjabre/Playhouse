class_name BroadcastDirector extends RefCounted
## Predictive, situational TV Broadcast Director orchestrating all 10 shot grammars:
## 1. Pre-race Venue Establish (0.0..2.5s)
## 2. Location / Loop / Jump / Apex Tripod Stations (with early loop preemption)
## 3. Multi-Diorama Track-Anchored Overviews (best action / most cars)
## 4. High Flat Top-Down View ("top_down") for twisty/hazard/dense packs
## 5. High-Altitude Crash Overview ("heli_top") for messy crashes & pileups
## 6. Broadcast Rail / Heli Follow ("follow")
## 7. 1v1 Battle / Pursuit Close-Up ("duel")
## 8. Hero Front Reverse 3/4 ("front") — huge bonus when a rival/cop chases behind
## 9. Onboard Toy-Eye POV ("onboard") — fast straights & downhill plunges
## 10. Trackside Flyby ("flyby") & Under-Track Glass ("under_track")
##
## Syncs GameplaySharedFrame directly to story.focus_racer so every angle change
## within a Story Chapter stays glued to the exact same protagonist car.

const ESTABLISH_SEC: float = 2.5

var story: BroadcastStoryTracker = BroadcastStoryTracker.new()
var scorer: BroadcastShotScorer = BroadcastShotScorer.new()
var active_station: CourseCameraNetwork.CameraStation = null
var active_grammar: String = "establish"
var hold_timer: float = 0.0
var last_cut_occurred: bool = false
var _last_round_clock: float = 0.0
var _chapter_shot_count: int = 0
var _last_chapter_focus_id: String = ""
var _sit: BroadcastShotScorer.Situation = BroadcastShotScorer.Situation.new()


func reset() -> void:
	story.reset()
	scorer.reset()
	active_station = null
	active_grammar = "establish"
	hold_timer = 0.0
	last_cut_occurred = false
	_last_round_clock = 0.0
	_chapter_shot_count = 0
	_last_chapter_focus_id = ""


func apply(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	pose: CameraTypes.CameraTargetPose,
	broadcast_shots: CameraBroadcastShots = null
) -> void:
	var dt: float = maxf(0.0, ctx.dt)
	last_cut_occurred = false
	var is_calm: bool = (ctx.camera_pacing_lane == "calm")

	if ctx.tv_director_clock + 0.5 < _last_round_clock:
		reset()
	_last_round_clock = ctx.tv_director_clock
	scorer.step_cooldowns(dt)

	var pool: Array = ctx.sorted_now if not ctx.sorted_now.is_empty() else ctx.racers
	story.update(pool, ctx.course, ctx.locked_racer_id, ctx.exclude_finished_racers, dt)
	if story.active_focus_id != _last_chapter_focus_id:
		_last_chapter_focus_id = story.active_focus_id
		_chapter_shot_count = 0

	var focus_r: Variant = story.focus_racer if story.focus_racer != null else shared.cam_focus
	var dir := ctx.director
	dir.read_racer_kinematics(focus_r, ctx.course, ctx.interp)
	var focus_pos: Vector3 = dir._scratch_pos
	# Sync GameplaySharedFrame to the Story Chapter protagonist so every angle follows it.
	if focus_r != null:
		shared.cam_focus = focus_r
		shared.cam_focus_pos = focus_pos
		shared.cam_focus_fwd = dir._scratch_fwd
		shared.cam_focus_up = dir._scratch_up
		shared.cam_focus_vel = dir._scratch_vel
		shared.cam_focus_s = CameraDirector.read_s(focus_r)
		shared.cam_focus_speed = CameraDirector.read_speed(focus_r)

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
	var focus_s: float = shared.cam_focus_s
	var cur_id: String = active_station.id if active_station != null else ""

	# 2. Early loop preemption: cut BEFORE cars enter the loop, never after they exit.
	var preempt_loop: CourseCameraNetwork.CameraStation = _find_approaching_loop_station(net, pool, focus_s, pred_s, ctx.exclude_finished_racers)
	if (
		preempt_loop != null
		and (active_grammar != "station" or active_station != preempt_loop)
		and hold_timer >= 2.0
	):
		scorer.mark_used(active_grammar)
		active_grammar = "station"
		active_station = preempt_loop
		hold_timer = 0.0
		_chapter_shot_count += 1
		pose.snap_cut = true
		last_cut_occurred = true
		CameraStationSolver.apply_station(preempt_loop, ctx, focus_pos, rival_pos, has_rival, pose)
		dir.action_shot_id = preempt_loop.id
		return

	# 3. High-Altitude Top View for messy crashes / pileups / spread chaos.
	if (
		story.chaos_level >= 0.65
		and not (active_grammar == "station" and active_station != null and active_station.kind == "loop")
		and active_grammar != "heli_top"
		and hold_timer >= 3.0
	):
		var prev_c: String = active_grammar
		scorer.mark_used(prev_c)
		active_grammar = "heli_top"
		active_station = null
		hold_timer = 0.0
		_chapter_shot_count += 1
		pose.snap_cut = BroadcastShotScorer.should_snap_cut(prev_c, "heli_top")
		last_cut_occurred = true

	var on_clear_section: bool = _is_on_clear_section(ctx, focus_s)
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
	var has_landmark: bool = (pred_st != null and (pred_st.kind == "loop" or pred_st.kind == "landmark"))
	var hold_bounds: Vector2 = BroadcastShotScorer.get_hold_bounds(active_grammar, is_calm)
	var min_hold: float = hold_bounds.x
	var max_hold: float = hold_bounds.y

	var unsafe_intimate: bool = (
		(active_grammar == "onboard" or active_grammar == "front")
		and hold_timer >= 1.5
		and (not story.protagonist_stable or story.near_loop_or_gap)
	)
	var left_clear_glass: bool = (active_grammar == "under_track" and hold_timer >= 1.5 and not on_clear_section)

	var should_switch: bool = false
	if active_grammar == "establish":
		should_switch = true
	elif cur_loop_empty or unsafe_intimate or left_clear_glass:
		should_switch = true
	elif active_grammar == "heli_top":
		should_switch = (hold_timer >= min_hold and story.chaos_level < 0.25) or hold_timer >= max_hold
	elif active_grammar == "station" and not cur_valid and hold_timer >= min_hold:
		should_switch = true
	elif hold_timer >= max_hold:
		should_switch = true
	elif hold_timer >= min_hold and has_landmark:
		should_switch = true
	elif hold_timer >= min_hold and story.section_twisty_or_hazard and active_grammar == "follow":
		should_switch = true
	elif hold_timer >= min_hold and on_clear_section and active_grammar != "under_track":
		should_switch = true

	if should_switch:
		var prev_grammar: String = active_grammar
		scorer.mark_used(prev_grammar)
		_sit.is_calm = is_calm
		_sit.has_diorama = (net != null and not net.diorama_stations.is_empty())
		_sit.story_heat = story.story_heat
		_sit.duel_active = story.duel_active
		_sit.rival_behind = story.rival_behind
		_sit.protagonist_stable = story.protagonist_stable
		_sit.protagonist_speed = story.protagonist_speed
		_sit.section_twisty_or_hazard = story.section_twisty_or_hazard
		_sit.straight_ahead = story.straight_ahead
		_sit.downhill_ahead = story.downhill_ahead
		_sit.near_loop_or_gap = story.near_loop_or_gap
		_sit.on_clear_section = on_clear_section
		_sit.has_landmark_station = has_landmark
		_sit.auto_bias = ctx.auto_camera_bias

		var next_grammar: String = scorer.pick_best_grammar(_sit, prev_grammar, _chapter_shot_count)
		# Guard against missing broadcast_shots helper when called standalone in minimal tests.
		if broadcast_shots == null and (next_grammar == "flyby" or next_grammar == "under_track"):
			next_grammar = "follow"

		active_grammar = next_grammar
		_chapter_shot_count += 1
		var dist_to_d: float = 0.0
		if active_grammar == "station" and has_landmark:
			active_station = pred_st
		elif active_grammar == "diorama" and net != null and not net.diorama_stations.is_empty():
			var d_st := net.pick_best_diorama_station(pool, ctx.course, focus_r, cur_id)
			active_station = d_st
			dir.active_diorama_id = d_st.id if d_st != null else ""
			dir.active_diorama_hold = 0.0
			dist_to_d = dir.cam_pos.distance_to(d_st.pos) if d_st != null else 0.0
		else:
			active_station = null
			if active_grammar == "flyby":
				dir.flyby_anchor_active = false
			elif active_grammar == "under_track":
				dir.showcase_under_track_active = false

		pose.snap_cut = BroadcastShotScorer.should_snap_cut(prev_grammar, active_grammar, dist_to_d)
		hold_timer = 0.0
		last_cut_occurred = true

	# 4. Dispatch chosen shot grammar.
	match active_grammar:
		"station":
			if active_station != null:
				CameraStationSolver.apply_station(active_station, ctx, focus_pos, rival_pos, has_rival, pose)
				dir.action_shot_id = active_station.id
			else:
				CameraFollowSolver.apply_broadcast_follow(ctx, shared, pose, false)
				dir.action_shot_id = "rail-follow"
		"diorama":
			CameraDioramaSolver.apply_diorama(ctx, shared, pose, story.story_heat)
			dir.action_shot_id = "diorama:" + (dir.active_diorama_id if not dir.active_diorama_id.is_empty() else "auto")
		"top_down":
			CameraDioramaSolver.apply_top_down(ctx, shared, focus_pos, story.story_heat, pose)
			dir.action_shot_id = "top-down"
		"heli_top":
			CameraDioramaSolver.apply_heli_top(ctx, shared, story.chaos_pos, pose)
			dir.action_shot_id = "heli-top"
		"duel":
			CameraFollowSolver.apply_broadcast_follow(ctx, shared, pose, true)
			dir.action_shot_id = "duel-follow"
		"front":
			CameraFollowSolver.apply_hero_front(ctx, shared, pose, rival_pos, has_rival)
			dir.action_shot_id = "hero-front"
		"onboard":
			CameraFollowSolver.apply_onboard_toy_eye(ctx, shared, pose)
			dir.action_shot_id = "onboard-pov"
		"flyby":
			if broadcast_shots != null:
				broadcast_shots.apply_flyby_shot(ctx, pose, shared)
				dir.action_shot_id = "track-flyby"
			else:
				CameraFollowSolver.apply_broadcast_follow(ctx, shared, pose, false)
				dir.action_shot_id = "rail-follow"
		"under_track":
			if broadcast_shots != null:
				broadcast_shots.apply_under_track_shot(ctx, pose, shared)
				dir.action_shot_id = "under-track"
			else:
				CameraFollowSolver.apply_broadcast_follow(ctx, shared, pose, false)
				dir.action_shot_id = "rail-follow"
		_:
			CameraFollowSolver.apply_broadcast_follow(ctx, shared, pose, false)
			dir.action_shot_id = "rail-follow"


static func _is_on_clear_section(ctx: CameraTypes.CameraFrameContext, focus_s: float) -> bool:
	if not CameraBroadcastShots._has_clear_end_section(ctx):
		return false
	if ctx.course == null or ctx.course.is_closed_loop:
		return false
	var split_s: float = CameraBroadcastShots._resolve_clear_split_s(ctx)
	return focus_s >= split_s and focus_s <= ctx.course.total_length - 6.0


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
