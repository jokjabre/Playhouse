class_name BroadcastStoryTracker extends RefCounted
## Tracks the active broadcast Story Chapter (protagonist + local 2-3 car neighborhood),
## Wheel3D heading stability, story heat (duels, overtakes, pursuer closing, stunts),
## twisty/hazard section detection for flat top-down views, and predictive lookahead.

const CHAPTER_MIN_SEC: float = 25.0
const CHAPTER_MAX_SEC: float = 36.0
const LOOKAHEAD_SEC: float = 2.6
const RIVAL_FRAME_DIST_M: float = 18.0

var active_focus_id: String = ""
var chapter_timer: float = 0.0
var story_heat: float = 0.0 # 0..1
var duel_active: bool = false
var predicted_s: float = 0.0
var focus_racer: Variant = null
var rival_racer: Variant = null
var chaos_level: float = 0.0
var chaos_pos: Vector3 = Vector3.ZERO
var section_twisty_or_hazard: bool = false
var protagonist_stable: bool = true
var protagonist_speed: float = 0.0
var rival_behind: bool = false
var straight_ahead: bool = false
var downhill_ahead: bool = false
var near_loop_or_gap: bool = false
var _scan_smp: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()


func reset() -> void:
	active_focus_id = ""
	chapter_timer = 0.0
	story_heat = 0.0
	duel_active = false
	predicted_s = 0.0
	focus_racer = null
	rival_racer = null
	chaos_level = 0.0
	chaos_pos = Vector3.ZERO
	section_twisty_or_hazard = false
	protagonist_stable = true
	protagonist_speed = 0.0
	rival_behind = false
	straight_ahead = false
	downhill_ahead = false
	near_loop_or_gap = false


static func is_stable_heading(racer: Variant) -> bool:
	if racer == null:
		return false
	if racer is StartingGrid.GridRacerState:
		var gr := racer as StartingGrid.GridRacerState
		return (
			not gr.eliminated
			and not gr.off_track
			and not gr.airborne
			and gr.spin_out_timer <= 0.05
			and gr.up.y > 0.45
			and gr.speed > 2.0
		)
	return CameraDirector.read_speed(racer) > 2.0


func update(
	racers: Array,
	course: SimTypes.TrackCourseData,
	locked_racer_id: String,
	exclude_finished: bool,
	dt: float
) -> void:
	var safe_dt: float = maxf(0.0, dt)
	focus_racer = null
	rival_racer = null
	duel_active = false
	story_heat = 0.0
	section_twisty_or_hazard = false
	protagonist_stable = true
	protagonist_speed = 0.0
	rival_behind = false
	straight_ahead = false
	downhill_ahead = false
	near_loop_or_gap = false
	if racers.is_empty():
		return

	var prev_focus_id: String = active_focus_id

	# 1. Explicit D-pad car focus lock wins unconditionally when valid.
	if not locked_racer_id.is_empty():
		for r in racers:
			if r != null and CameraDirector.read_id(r) == locked_racer_id:
				focus_racer = r
				active_focus_id = locked_racer_id
				break

	# 2. Otherwise stay with the current Story Chapter protagonist (25-36s) so viewers learn its habits.
	if focus_racer == null:
		var current_r: Variant = null
		var best_r: Variant = null
		var best_score: float = -1.0
		var current_score: float = -1.0
		var loop_len: float = course.total_length if (course != null and course.is_closed_loop) else 0.0

		for i in range(racers.size()):
			var r: Variant = racers[i]
			if CameraDirector.is_racer_camera_excluded(r, exclude_finished):
				continue
			if r is StartingGrid.GridRacerState:
				var gr := r as StartingGrid.GridRacerState
				if gr.off_track and gr.respawn_phase != 2:
					continue
			var score: float = _score_racer_story(r, racers, loop_len, exclude_finished)
			if CameraDirector.read_id(r) == active_focus_id:
				current_r = r
				current_score = score
			if score > best_score:
				best_score = score
				best_r = r

		if current_r != null and best_r != current_r:
			var chapter_expired: bool = chapter_timer >= CHAPTER_MAX_SEC
			var chapter_ready_swap: bool = chapter_timer >= CHAPTER_MIN_SEC and best_score >= current_score + 0.65
			if chapter_expired or chapter_ready_swap:
				focus_racer = best_r
			else:
				focus_racer = current_r
		else:
			focus_racer = best_r if best_r != null else racers[0]
		active_focus_id = CameraDirector.read_id(focus_racer)

	if active_focus_id == prev_focus_id and not active_focus_id.is_empty():
		chapter_timer += safe_dt
	else:
		chapter_timer = 0.0

	# 3. Find closest nearby rival for duel/pack-spread framing.
	var f_s: float = CameraDirector.read_s(focus_racer)
	var f_spd: float = CameraDirector.read_speed(focus_racer)
	protagonist_speed = f_spd
	protagonist_stable = is_stable_heading(focus_racer)
	var l_len: float = course.total_length if (course != null and course.is_closed_loop) else 0.0
	var closest_d: float = INF
	for r in racers:
		if r == focus_racer or CameraDirector.is_racer_camera_excluded(r, exclude_finished):
			continue
		var d: float = absf(SpatialIndex.signed_s_delta(f_s, CameraDirector.read_s(r), l_len))
		if d < closest_d and d <= RIVAL_FRAME_DIST_M:
			closest_d = d
			rival_racer = r

	if rival_racer != null:
		duel_active = closest_d <= 8.5
		story_heat = clampf(1.0 - closest_d / RIVAL_FRAME_DIST_M, 0.2, 1.0)
		var behind_delta: float = SpatialIndex.signed_s_delta(CameraDirector.read_s(rival_racer), f_s, l_len)
		rival_behind = (behind_delta >= 0.5 and behind_delta <= RIVAL_FRAME_DIST_M)
	else:
		story_heat = 0.15
		rival_behind = false

	# 4. Predictive lookahead along course so BroadcastDirector cuts ~1s before stunts/landmarks.
	var total_len: float = course.total_length if course != null else 300.0
	var raw_pred: float = f_s + maxf(6.0, f_spd) * LOOKAHEAD_SEC
	predicted_s = fposmod(raw_pred, maxf(1.0, total_len)) if (course != null and course.is_closed_loop) else minf(total_len, raw_pred)

	# 5. Messy-crash / pileup chaos detection for High-Altitude Top View ("heli_top").
	var chaos_count: int = 0
	var severe_count: int = 0
	var c_sum := Vector3.ZERO
	for r in racers:
		if r == null or not (r is StartingGrid.GridRacerState):
			continue
		var gr := r as StartingGrid.GridRacerState
		if gr.eliminated:
			continue
		var is_severe: bool = gr.off_track or gr.respawn_phase == 2 or gr.in_ocean
		var is_chaotic: bool = (
			is_severe
			or (gr.airborne and gr.air_time > 0.25)
			or gr.spin_out_timer > 0.08
			or gr.up.y < 0.55
			or gr.wall_scrub > 0.5
		)
		if is_chaotic:
			chaos_count += 1
			if is_severe:
				severe_count += 1
			c_sum += gr.pos
	var target_chaos: float = 0.0
	if chaos_count >= 2:
		target_chaos = clampf(0.75 + float(chaos_count - 2) * 0.12, 0.75, 1.0)
	elif severe_count >= 1:
		target_chaos = 0.58
	if chaos_count > 0:
		chaos_pos = c_sum / float(chaos_count)
	var rate: float = 3.2 if target_chaos > chaos_level else 0.85
	chaos_level = move_toward(chaos_level, target_chaos, rate * safe_dt)

	# 6. Track geometry ahead scan: twisty/hazard, straight, downhill plunge, and loop/gap safety.
	var dense_nearby: int = 0
	for r in racers:
		if r == null or CameraDirector.is_racer_camera_excluded(r, exclude_finished):
			continue
		if absf(SpatialIndex.signed_s_delta(f_s, CameraDirector.read_s(r), l_len)) <= 16.0:
			dense_nearby += 1
	if dense_nearby >= 3:
		section_twisty_or_hazard = true

	if course != null and not course.samples.is_empty():
		var max_curv: float = 0.0
		var tan_y_sum: float = 0.0
		var tan_y_cnt: int = 0
		for step_k in range(5):
			var offset_m: float = -4.0 if step_k == 0 else float(step_k - 1) * 8.0
			var q_s: float = f_s + offset_m
			if course.is_closed_loop and total_len > 1e-4:
				q_s = fposmod(q_s, total_len)
			else:
				q_s = clampf(q_s, 0.0, total_len)
			TrackGeometry.sample_track_at_s_into(course, q_s, _scan_smp)
			if _scan_smp.is_loop or _scan_smp.is_gap:
				near_loop_or_gap = true
			if step_k >= 1:
				var abs_c: float = absf(_scan_smp.curvature_lateral)
				if abs_c > max_curv:
					max_curv = abs_c
				if abs_c > 0.028:
					section_twisty_or_hazard = true
				if offset_m <= 24.0:
					tan_y_sum += _scan_smp.tangent.y
					tan_y_cnt += 1
		straight_ahead = (not near_loop_or_gap and max_curv < 0.018)
		downhill_ahead = (tan_y_cnt > 0 and (tan_y_sum / float(tan_y_cnt)) < -0.10)
		if not section_twisty_or_hazard and not course.hazards.is_empty():
			for h in course.hazards:
				if h != null and h.s_end >= f_s - 4.0 and h.s_start <= f_s + 28.0:
					section_twisty_or_hazard = true
					break


static func _score_racer_story(
	r: Variant,
	racers: Array,
	loop_len: float,
	exclude_finished: bool
) -> float:
	var r_s: float = CameraDirector.read_s(r)
	var nearby: int = 0
	var tight: int = 0
	for other in racers:
		if other == r or CameraDirector.is_racer_camera_excluded(other, exclude_finished):
			continue
		var d: float = absf(SpatialIndex.signed_s_delta(r_s, CameraDirector.read_s(other), loop_len))
		if d <= 18.0:
			nearby += 1
		if d <= 7.0:
			tight += 1
	var score: float = float(nearby) * 0.6 + float(tight) * 1.15
	if r is StartingGrid.GridRacerState:
		var gr := r as StartingGrid.GridRacerState
		if gr.role_id == "pursuer" or gr.role_id == "cop":
			score += 0.35
		if gr.airborne:
			score += 0.45
	return score
