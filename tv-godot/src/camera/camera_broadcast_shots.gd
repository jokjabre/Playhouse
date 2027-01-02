class_name CameraBroadcastShots extends RefCounted
## Built-in gameplay camera compositions: auto, tv, chase, front, flyby, and loop crane blending.
## Zero per-frame heap allocations.

const AUTO_SHOT_IDS: Array[String] = ["tv", "chase", "front", "orbit", "flyby"]
const SHOT_TV: int = 0
const SHOT_CHASE: int = 1
const SHOT_FRONT: int = 2
const SHOT_ORBIT: int = 3
const SHOT_FLYBY: int = 4
const SWITCH_MARGIN_RATIO: float = 1.45

const BEAT_LAUNCH_REVEAL: String = "launch-reveal"
const BEAT_CHUTE_RIDE: String = "chute-ride"
const BEAT_UNDER_TRACK: String = "under-track"
const BEAT_FINALE_SIDE: String = "finale-side"
const SHOWCASE_LAUNCH_EXIT_S_M: float = 4.5
const SHOWCASE_FINALE_PRE_LIP_M: float = 5.5

var _auto_shot: CameraTypes.AutoShotTarget = CameraTypes.AutoShotTarget.new()
var _scratch_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _scratch_ahead_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _auto_weights: PackedFloat32Array = PackedFloat32Array()
var _auto_shot_handlers: Dictionary = {}

## Reusable lookahead feature flags (zero per-frame heap allocations).
var _feat_has_jump: bool = false
var _feat_has_loop: bool = false
var _feat_is_curvy: bool = false
var _feat_is_straight: bool = false
var _feat_is_start: bool = false
var _feat_is_finish_approach: bool = false

## Pack action signal outputs computed per auto-camera tick (zero allocations).
var _pack_battle_active: bool = false
var _pack_hazard_active: bool = false
var _pack_nearby_count: int = 0


func _init() -> void:
	_auto_weights.resize(AUTO_SHOT_IDS.size())
	_auto_shot_handlers = {
		SHOT_TV: Callable(self, &"_compute_auto_shot_tv"),
		SHOT_CHASE: Callable(self, &"_compute_auto_shot_chase"),
		SHOT_FRONT: Callable(self, &"_compute_auto_shot_front"),
		SHOT_ORBIT: Callable(self, &"_compute_auto_shot_orbit"),
	}


static func _get_dist_scale(ctx: CameraTypes.CameraFrameContext) -> float:
	if ctx != null and ctx.location_hints != null:
		return maxf(0.25, ctx.location_hints.distance_scale)
	return 1.0


static func _get_height_scale(ctx: CameraTypes.CameraFrameContext) -> float:
	if ctx != null and ctx.location_hints != null:
		return maxf(0.25, ctx.location_hints.height_scale)
	return 1.0


func _apply_loop_crane_blend(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame,
	look_anchor: Vector3
) -> void:
	if ctx.course == null or ctx.director == null:
		return
	var loop_bias: float = ctx.auto_camera_bias.loop_crane if ctx.auto_camera_bias != null else 1.0
	if loop_bias <= 0.001:
		return
	var lb: float = ctx.director.loop_blend
	var idx: int = ctx.director.last_loop_index
	if lb <= 0.005 or idx < 0 or idx >= ctx.course.loops.size():
		return

	var loop_obj: SimTypes.LoopPlacementData = ctx.course.loops[idx]
	var u_loop: float = clampf(
		(ctx.director.smooth_s - loop_obj.s_start) / maxf(1.0, loop_obj.s_end - loop_obj.s_start),
		0.0,
		1.0
	)
	# Always place loop-crane on the open visibility side of an opaque loop.
	var open_side_sign: float = -1.0 if loop_obj.lateral_shift > 0.05 else 1.0
	var nx: float = loop_obj.normal_axis.x * open_side_sign
	var nz: float = loop_obj.normal_axis.z * open_side_sign
	var ltx: float = loop_obj.tangent_entry.x
	var ltz: float = loop_obj.tangent_entry.z
	var sweep_angle: float = (u_loop - 0.5) * 1.05
	var side_radius: float = (
		(12.2 + shared.width_lift * 0.9 + minf(2.4, shared.spread_pull * 0.3))
		* lerpf(1.0, 0.88, shared.mobile_portrait)
	)
	var side_comp: float = cos(sweep_angle) * side_radius
	var fwd_comp: float = sin(sweep_angle) * side_radius * 0.68
	var loop_h: float = 2.8 + sin(u_loop * PI) * 2.2 + shared.width_lift * 0.45

	var loop_cam := Vector3(
		loop_obj.center.x + nx * side_comp + ltx * fwd_comp,
		loop_obj.center.y + loop_h,
		loop_obj.center.z + nz * side_comp + ltz * fwd_comp
	)
	var loop_look := Vector3(
		lerpf(loop_obj.center.x, look_anchor.x, 0.44),
		lerpf(loop_obj.center.y + 0.3, look_anchor.y, 0.44),
		lerpf(loop_obj.center.z, look_anchor.z, 0.44)
	)

	pose.cam = pose.cam.lerp(loop_cam, lb)
	pose.look = pose.look.lerp(loop_look, lb)
	var loop_fov: float = 46.0 + shared.mobile_portrait * 6.0 + minf(4.0, ctx.director.smooth_spread * 0.2)
	pose.fov = lerpf(pose.fov, loop_fov, lb)


func _compute_auto_shot_tv(
	_ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	out_shot: CameraTypes.AutoShotTarget
) -> void:
	out_shot.yaw = 0.88
	out_shot.dist = 11.4 + shared.width_lift * 0.5 + shared.spread_pull * 0.3
	out_shot.height = 7.8 + shared.width_lift * 0.4 + shared.spread_pull * 0.25
	out_shot.fov = 43.0 + shared.mobile_portrait * 8.0


func _compute_auto_shot_chase(
	_ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	out_shot: CameraTypes.AutoShotTarget
) -> void:
	var speed_t: float = clampf((shared.cam_focus_speed - 10.0) / 26.0, 0.0, 1.0)
	var boost_fx: float = CameraDirector.read_float(shared.cam_focus, &"booster_fx_timer", 0.0)
	var boost_t: float = clampf(boost_fx * 1.4, 0.0, 1.0)
	var span_pull: float = minf(2.0, shared.pack_span * 0.10)
	out_shot.yaw = 0.18
	out_shot.dist = 9.4 + shared.width_lift * 0.50 + span_pull + speed_t * 0.65 + boost_t * 0.45
	out_shot.height = 5.4 + shared.width_lift * 0.40 + span_pull * 0.40
	out_shot.fov = 48.0 + shared.mobile_portrait * 6.5 + speed_t * speed_t * 8.0 + boost_t * 3.8


func _compute_auto_shot_front(
	_ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	out_shot: CameraTypes.AutoShotTarget
) -> void:
	out_shot.yaw = PI - 0.42
	out_shot.dist = 9.8 + shared.width_lift * 0.35
	out_shot.height = 3.2 + shared.width_lift * 0.25
	out_shot.fov = 42.0 + shared.mobile_portrait * 6.0


func _compute_auto_shot_orbit(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	out_shot: CameraTypes.AutoShotTarget
) -> void:
	var t: float = ctx.tv_director_clock
	out_shot.yaw = t * 0.42 + ctx.pointer_orbit_angle
	out_shot.dist = 9.4 + shared.width_lift * 0.5
	out_shot.height = 4.6 + sin(t * 0.28) * 1.6
	out_shot.fov = 44.0 + shared.mobile_portrait * 6.0


static func _is_discrete_auto_shot(shot_idx: int) -> bool:
	return shot_idx == SHOT_FLYBY


func _sample_lookahead_features(
	ctx: CameraTypes.CameraFrameContext,
	focus_s: float
) -> void:
	_feat_has_jump = false
	_feat_has_loop = false
	_feat_is_curvy = false
	_feat_is_straight = false
	_feat_is_start = false
	_feat_is_finish_approach = false

	var course := ctx.course
	if course == null or course.samples.is_empty():
		_feat_is_straight = true
		return

	var total_len: float = maxf(1.0, course.total_length)
	_feat_is_start = (not course.is_endless()) and focus_s < 28.0
	_feat_is_finish_approach = (not course.is_endless()) and (not course.is_closed_loop) and (total_len - focus_s) < 32.0

	if ctx.director != null and ctx.director.jump_blend > 0.25:
		_feat_has_jump = true

	for i in range(course.loops.size()):
		var lp: SimTypes.LoopPlacementData = course.loops[i]
		if focus_s >= lp.s_start - 22.0 and focus_s <= lp.s_end + 10.0:
			_feat_has_loop = true
			break

	var peak_curv: float = 0.0
	var base_tan_x: float = 0.0
	var base_tan_z: float = 0.0
	var min_tan_dot: float = 1.0
	var prev_y: float = 0.0

	for step_i in range(6):
		var offset: float = float(step_i) * 7.5
		var probe_s: float = focus_s + offset
		if course.is_closed_loop:
			probe_s = fposmod(probe_s, total_len)
		else:
			probe_s = minf(total_len, probe_s)
		var smp := TrackGeometry.sample_track_at_s_into(course, probe_s, _scratch_ahead_sample)
		if smp.is_gap:
			_feat_has_jump = true
		if step_i == 0:
			var tlen: float = sqrt(smp.tangent.x * smp.tangent.x + smp.tangent.z * smp.tangent.z)
			if tlen > 1e-4:
				base_tan_x = smp.tangent.x / tlen
				base_tan_z = smp.tangent.z / tlen
			prev_y = smp.pos.y
		else:
			var tlen: float = sqrt(smp.tangent.x * smp.tangent.x + smp.tangent.z * smp.tangent.z)
			if tlen > 1e-4 and (base_tan_x != 0.0 or base_tan_z != 0.0):
				var dot_xz: float = (smp.tangent.x / tlen) * base_tan_x + (smp.tangent.z / tlen) * base_tan_z
				if dot_xz < min_tan_dot:
					min_tan_dot = dot_xz
			if absf(smp.pos.y - prev_y) > 4.2 and smp.tangent.y < -0.24:
				_feat_has_jump = true
			prev_y = smp.pos.y
		var abs_curv: float = absf(smp.curvature_normal)
		if abs_curv > peak_curv:
			peak_curv = abs_curv

	if peak_curv >= 0.042 or min_tan_dot <= 0.84:
		_feat_is_curvy = true
	elif peak_curv <= 0.02 and min_tan_dot >= 0.96 and not _feat_has_jump:
		_feat_is_straight = true


func _compute_mixed_auto_weights(ctx: CameraTypes.CameraFrameContext) -> void:
	# Base neutral weights: [tv, chase, front, orbit, flyby]
	_auto_weights[SHOT_TV] = 1.0
	_auto_weights[SHOT_CHASE] = 1.0
	_auto_weights[SHOT_FRONT] = 0.72
	_auto_weights[SHOT_ORBIT] = 0.85
	_auto_weights[SHOT_FLYBY] = 0.45

	if _feat_is_start:
		_auto_weights[SHOT_TV] += 1.65
	if _feat_has_jump:
		_auto_weights[SHOT_FLYBY] += 2.25
		_auto_weights[SHOT_ORBIT] += 0.35
	if _feat_is_curvy:
		_auto_weights[SHOT_CHASE] += 1.35
	if _feat_is_straight:
		_auto_weights[SHOT_ORBIT] += 1.25
		_auto_weights[SHOT_FRONT] += 1.05
	if _feat_is_finish_approach:
		_auto_weights[SHOT_TV] += 1.4
		_auto_weights[SHOT_FLYBY] += 0.8

	var lane: String = "calm" if ctx.camera_pacing_lane == "calm" else "action"
	if lane == "action":
		if _pack_battle_active:
			_auto_weights[SHOT_CHASE] += 0.35
			_auto_weights[SHOT_TV] += 0.25
		if _pack_hazard_active:
			_auto_weights[SHOT_FLYBY] += 0.45
			_auto_weights[SHOT_CHASE] += 0.25

	var bias := ctx.auto_camera_bias
	if bias != null:
		_auto_weights[SHOT_TV] *= bias.tv
		_auto_weights[SHOT_CHASE] *= bias.chase
		_auto_weights[SHOT_FRONT] *= bias.front
		_auto_weights[SHOT_FLYBY] *= bias.flyby
		_auto_weights[SHOT_ORBIT] *= bias.orbit

	if lane == "calm":
		_auto_weights[SHOT_FLYBY] = 0.0
		_auto_weights[SHOT_TV] *= 1.3
		_auto_weights[SHOT_ORBIT] *= 1.25
		_auto_weights[SHOT_FRONT] *= 0.65


func _pick_best_auto_shot(current_idx: int, force_switch: bool) -> int:
	var best_idx: int = current_idx
	var best_w: float = -1.0
	for i in range(AUTO_SHOT_IDS.size()):
		var w: float = _auto_weights[i]
		if force_switch and i == current_idx:
			w *= 0.28
		if w > best_w:
			best_w = w
			best_idx = i
	if best_w <= 0.0:
		return SHOT_TV
	return best_idx


func _apply_auto_cut_state(dir: CameraDirector, pose: CameraTypes.CameraTargetPose, next_idx: int, prev_idx: int, focus_s: float, ctx: CameraTypes.CameraFrameContext, cam_focus: Variant = null) -> void:
	var was_discrete: bool = _is_discrete_auto_shot(prev_idx)
	var is_discrete: bool = _is_discrete_auto_shot(next_idx)
	if was_discrete != is_discrete or (is_discrete and prev_idx != next_idx):
		pose.snap_cut = true
		dir.auto_last_cut_occurred = true
		if next_idx == SHOT_FLYBY:
			_pick_next_flyby_anchor(ctx, focus_s, cam_focus)


func _select_auto_director_shot(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> int:
	var dir := ctx.director
	var safe_dt: float = maxf(0.0, ctx.dt)
	dir.auto_last_cut_occurred = false

	_sample_lookahead_features(ctx, shared.cam_focus_s)
	_compute_mixed_auto_weights(ctx)

	var lane: String = "calm" if ctx.camera_pacing_lane == "calm" else "action"
	var min_hold: float = clampf(dir.auto_shot_min_hold_sec, 3.0, 22.0)
	var max_hold: float = maxf(min_hold, clampf(dir.auto_shot_max_hold_sec, 3.0, 30.0))
	if lane == "calm":
		min_hold = maxf(dir.auto_shot_min_hold_sec, 14.0)
		max_hold = maxf(min_hold, maxf(dir.auto_shot_max_hold_sec, 22.0))
	elif (_pack_hazard_active or (_pack_battle_active and not _feat_is_start)):
		min_hold = minf(min_hold, 4.2)
	var prev_idx: int = clampi(dir.action_shot_index, 0, AUTO_SHOT_IDS.size() - 1)

	if not dir.action_shot_started:
		dir.action_shot_started = true
		dir.action_shot_timer = 0.0
		var initial_idx: int = _pick_best_auto_shot(SHOT_TV, false)
		dir.action_shot_index = initial_idx
		dir.action_shot_id = AUTO_SHOT_IDS[initial_idx]
		if initial_idx == SHOT_FLYBY:
			_pick_next_flyby_anchor(ctx, shared.cam_focus_s, shared.cam_focus)
			pose.snap_cut = true
			dir.auto_last_cut_occurred = true
		return initial_idx

	if lane == "calm" and (prev_idx == SHOT_FLYBY or dir.action_shot_id == "flyby"):
		dir.action_shot_index = SHOT_TV
		dir.action_shot_id = AUTO_SHOT_IDS[SHOT_TV]
		dir.action_shot_timer = 0.0
		return SHOT_TV

	dir.action_shot_timer += safe_dt
	var chosen_idx: int = prev_idx
	if dir.action_shot_timer >= min_hold:
		var force_switch: bool = dir.action_shot_timer >= max_hold
		var candidate_idx: int = _pick_best_auto_shot(prev_idx, force_switch)
		var cur_w: float = maxf(0.001, _auto_weights[prev_idx])
		var cand_w: float = _auto_weights[candidate_idx]
		if candidate_idx != prev_idx and (force_switch or cand_w >= cur_w * SWITCH_MARGIN_RATIO):
			chosen_idx = candidate_idx
			dir.action_shot_timer = 0.0
			dir.action_shot_index = chosen_idx
			dir.action_shot_id = AUTO_SHOT_IDS[chosen_idx]
			_apply_auto_cut_state(dir, pose, chosen_idx, prev_idx, shared.cam_focus_s, ctx, shared.cam_focus)
		elif force_switch:
			dir.action_shot_timer = 0.0

	return chosen_idx


func _apply_auto_flyby_shot(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if _apply_flyby_shot(ctx, pose, shared):
		ctx.director.auto_last_cut_occurred = true


func _compute_pack_action_signals(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	_pack_battle_active = false
	_pack_hazard_active = false
	_pack_nearby_count = 0

	var scan_racers: Array = ctx.sorted_now if not ctx.sorted_now.is_empty() else ctx.racers
	if scan_racers.is_empty():
		return

	var loop_len: float = (
		ctx.course.total_length
		if (ctx.course != null and ctx.course.is_closed_loop and ctx.course.total_length > 1e-4)
		else 0.0
	)
	var focus_s: float = shared.cam_focus_s

	for i in range(scan_racers.size()):
		var c: Variant = scan_racers[i]
		if CameraDirector.is_racer_camera_excluded(c, ctx.exclude_finished_racers):
			continue
		var r_s: float = CameraDirector.read_s(c)
		var dist: float = (
			absf(SpatialIndex.signed_s_delta(focus_s, r_s, loop_len))
			if loop_len > 0.0
			else absf(focus_s - r_s)
		)
		if dist <= 7.5:
			_pack_nearby_count += 1
		if dist <= 18.0 and not _pack_hazard_active:
			if c is StartingGrid.GridRacerState:
				var gr := c as StartingGrid.GridRacerState
				if gr.sweeper_hit_fx > 0.2 or gr.slick_timer > 0.2 or gr.booster_fx_timer > 0.2:
					_pack_hazard_active = true
			elif (
				CameraDirector.read_float(c, &"sweeper_hit_fx", 0.0) > 0.2
				or CameraDirector.read_float(c, &"slick_timer", 0.0) > 0.2
				or CameraDirector.read_float(c, &"booster_fx_timer", 0.0) > 0.2
			):
				_pack_hazard_active = true

	_pack_battle_active = (_pack_nearby_count >= 2)


## Built-in Mode 1: Mixed Auto Director (feature-aware lookahead with Stage/Style/Event biases,
## 6.5-11.0s hold hysteresis, smooth continuous blends, and clean cuts for flyby).
func apply_auto_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "auto":
		return

	if _is_showcase_auto_active(ctx):
		_apply_showcase_auto_camera(ctx, pose, shared)
		return

	var dir := ctx.director
	var lane: String = "calm" if ctx.camera_pacing_lane == "calm" else "action"
	if dir.camera_pacing_lane != lane:
		dir.camera_pacing_lane = lane
		if lane == "calm":
			dir.auto_shot_min_hold_sec = 14.0
			dir.auto_shot_max_hold_sec = 22.0
		else:
			dir.auto_shot_min_hold_sec = 6.5
			dir.auto_shot_max_hold_sec = 11.0

	_compute_pack_action_signals(ctx, shared)

	var t: float = ctx.tv_director_clock
	var safe_dt: float = maxf(0.0, ctx.dt)
	var active_shot: int = _select_auto_director_shot(ctx, pose, shared)

	if active_shot == SHOT_FLYBY:
		_apply_auto_flyby_shot(ctx, pose, shared)
		return

	var shot_fn: Callable = _auto_shot_handlers.get(active_shot, _auto_shot_handlers[SHOT_TV])
	shot_fn.call(ctx, shared, _auto_shot)

	var jb: float = dir.jump_blend
	if jb > 0.005:
		_auto_shot.yaw = lerpf(_auto_shot.yaw, 1.05 + sin(t * 0.4) * 0.3, jb)
		_auto_shot.dist = lerpf(_auto_shot.dist, 9.6, jb)
		_auto_shot.height = lerpf(_auto_shot.height, 3.8, jb)
		_auto_shot.fov = lerpf(_auto_shot.fov, 44.0 + shared.mobile_portrait * 6.0, jb)

	var wb: float = shared.water_blend
	if wb > 0.005:
		_auto_shot.dist = lerpf(_auto_shot.dist, 10.8, wb)
		_auto_shot.height = lerpf(_auto_shot.height, 5.2, wb)

	var morph_rate: float = 0.62 if lane == "calm" else 1.15
	var snap_morph: bool = pose.snap_cut or not dir.cam_initialized
	var morph_alpha: float = 1.0 if snap_morph else (1.0 - exp(-morph_rate * safe_dt))
	var d_yaw: float = atan2(
		sin(_auto_shot.yaw - dir.action_yaw_offset),
		cos(_auto_shot.yaw - dir.action_yaw_offset)
	)
	dir.action_yaw_offset += d_yaw * morph_alpha
	dir.action_dist = lerpf(dir.action_dist, _auto_shot.dist, morph_alpha)
	dir.action_height = lerpf(dir.action_height, _auto_shot.height, morph_alpha)
	dir.action_fov = lerpf(dir.action_fov, _auto_shot.fov, morph_alpha)

	pose.use_c1_director_rig = true
	pose.pos_damp = 3.8 if lane == "calm" else 5.0
	pose.look_damp = 5.0 if lane == "calm" else 6.6

	var want_tail_blend: float = 1.0 if active_shot == SHOT_CHASE else 0.0
	var tail_blend_rate: float = 2.2 if lane == "action" else 1.2
	dir.auto_chase_tail_blend = (
		want_tail_blend
		if snap_morph
		else CameraDirector.damp_f(dir.auto_chase_tail_blend, want_tail_blend, tail_blend_rate, safe_dt)
	)

	var cam_anchor := dir.compute_lead_compensated_point(pose.pos_damp, 1.50, 0.04)
	var look_anchor := cam_anchor
	var tail_blend: float = dir.auto_chase_tail_blend
	if tail_blend > 0.005 and shared.pack_count >= 1:
		var tail_offset := shared.pack_tail_pos - dir.smooth_pos
		var tail_offset_len: float = tail_offset.length()
		if tail_offset_len > 16.0:
			tail_offset = tail_offset * (16.0 / tail_offset_len)
		cam_anchor += tail_offset * tail_blend
		if shared.pack_has_rivals_ahead:
			var pack_ahead := shared.pack_centroid_pos.lerp(shared.pack_front_pos, 0.38)
			var ahead_delta := pack_ahead - cam_anchor
			var ahead_len: float = ahead_delta.length()
			if ahead_len > 14.0:
				pack_ahead = cam_anchor + ahead_delta * (14.0 / ahead_len)
			look_anchor = look_anchor.lerp(pack_ahead, 0.55 * tail_blend * (1.0 - wb))

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	var dist: float = dir.action_dist * lerpf(1.0, 0.88, shared.mobile_portrait) * loc_dist_scale
	var back_comp: float = cos(dir.action_yaw_offset) * dist
	var side_comp: float = sin(dir.action_yaw_offset) * dist

	var scaled_action_h: float = dir.action_height * loc_height_scale
	var desired_y: float = cam_anchor.y + scaled_action_h
	var safe_track_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		dir.smooth_s,
		desired_y,
		maxf(0.85, minf(3.5, scaled_action_h * 0.5))
	)
	var ocean_y: float = maxf(2.4, desired_y)

	pose.fov = dir.action_fov + minf(4.0, dir.smooth_spread * 0.2)
	pose.cam = Vector3(
		cam_anchor.x - shared.fwd_x * back_comp + shared.side_x * side_comp,
		lerpf(safe_track_y, ocean_y, wb),
		cam_anchor.z - shared.fwd_z * back_comp + shared.side_z * side_comp
	)
	var look_fwd_shift: float = lerpf(lerpf(1.2, 3.6, tail_blend), 0.3, wb)
	pose.look = Vector3(
		look_anchor.x + shared.fwd_x * look_fwd_shift,
		look_anchor.y + lerpf(0.3, 0.55, tail_blend),
		look_anchor.z + shared.fwd_z * look_fwd_shift
	)
	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, dir.smooth_s, safe_dt)
	if tail_blend > 0.15 and dir.loop_blend < 0.35:
		pose.look = enforce_car_vertical_framing(
			pose.cam,
			pose.look,
			shared.pack_tail_pos + Vector3(0.0, 0.45, 0.0),
			pose.fov,
			0.56
		)

	_apply_loop_crane_blend(ctx, pose, shared, look_anchor)


## Built-in Mode 2: TV 3/4 elevated showcase angle scaled by track width and pack spread.
func apply_tv_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "tv":
		return

	var dir := ctx.director
	var has_samples: bool = ctx.course != null and not ctx.course.samples.is_empty()
	var smooth_track_y: float = dir.smooth_pos.y
	var smooth_ahead_y: float = dir.smooth_pos.y
	if has_samples:
		var smooth_track_smp := TrackGeometry.sample_track_at_s_into(ctx.course, dir.smooth_s, _scratch_sample)
		var smooth_ahead_smp := TrackGeometry.sample_track_at_s_into(
			ctx.course,
			minf(ctx.course.total_length, dir.smooth_s + 8.5),
			_scratch_ahead_sample
		)
		smooth_track_y = smooth_track_smp.pos.y
		smooth_ahead_y = smooth_ahead_smp.pos.y

	pose.use_c1_director_rig = true
	pose.pos_damp = 4.6
	pose.look_damp = 6.2

	var cam_anchor := dir.compute_lead_compensated_point(pose.pos_damp, 1.50, 0.04)
	var look_anchor := cam_anchor
	var wb: float = shared.water_blend
	var jb: float = dir.jump_blend
	var smooth_speed: float = dir.smooth_vel.length()
	var speed_pull: float = minf(2.4, maxf(0.0, smooth_speed - 20.0) * 0.14)

	var track_blend_y: float = lerpf(cam_anchor.y, smooth_track_y + 0.35, 0.28) if has_samples else cam_anchor.y
	var py: float = lerpf(track_blend_y, cam_anchor.y, wb)

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	var side_scale: float = lerpf(1.0, 0.7, shared.mobile_portrait) * loc_dist_scale
	var back_scale: float = lerpf(1.0, 1.18, shared.mobile_portrait) * loc_dist_scale
	var height_scale: float = lerpf(1.0, 1.06, shared.mobile_portrait) * loc_height_scale

	var side_dist: float = (9.5 + jb * 1.0 + shared.width_lift * 0.55 + shared.spread_pull * 0.32 + speed_pull * 0.55) * side_scale
	var back_dist: float = (6.8 - jb * 0.7 + shared.width_lift * 0.45 + shared.spread_pull * 0.36 + speed_pull * 0.75) * back_scale
	var height_lift: float = maxf(1.5, 8.5 - jb * 0.25 + shared.width_lift * 0.42 + shared.spread_pull * 0.28 + speed_pull * 0.3) * height_scale

	var safe_track_cam_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		dir.smooth_s,
		py + height_lift,
		3.6
	)
	var ocean_cam_y: float = maxf(2.4, py + height_lift)

	pose.cam = Vector3(
		cam_anchor.x + shared.side_x * side_dist - shared.fwd_x * back_dist,
		lerpf(safe_track_cam_y, ocean_cam_y, wb),
		cam_anchor.z + shared.side_z * side_dist - shared.fwd_z * back_dist
	)

	var track_look_fwd: float = lerpf(1.8, 1.25, shared.mobile_portrait)
	var look_fwd_shift: float = lerpf(track_look_fwd, 0.4, wb)
	var track_look_y: float = (lerpf(look_anchor.y, smooth_ahead_y, 0.18) if has_samples else look_anchor.y) + 0.15
	pose.look = Vector3(
		look_anchor.x + shared.fwd_x * look_fwd_shift,
		lerpf(track_look_y, look_anchor.y + 0.15, wb),
		look_anchor.z + shared.fwd_z * look_fwd_shift
	)
	pose.fov = 43.0 + shared.mobile_portrait * 8.0 + minf(4.5, dir.smooth_spread * 0.24)
	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, dir.smooth_s, maxf(0.0, ctx.dt))

	_apply_loop_crane_blend(ctx, pose, shared, look_anchor)


## Pure vertical frustum guard: guarantees `car_center` never drops below `max_down_frac`
## of vertical half-FOV below the optical axis (preventing bottom-edge car clipping on
## slopes, crests, wide tracks, room clamps, or overpass occlusion lifts). Zero allocations.
static func enforce_car_vertical_framing(
	cam_pos: Vector3,
	look_pos: Vector3,
	car_center: Vector3,
	fov_deg: float,
	max_down_frac: float = 0.56
) -> Vector3:
	var to_car: Vector3 = car_center - cam_pos
	var car_dist: float = to_car.length()
	if car_dist < 0.25:
		return look_pos
	var to_look: Vector3 = look_pos - cam_pos
	var look_dist: float = to_look.length()
	if look_dist < 0.25:
		return car_center

	var car_dir: Vector3 = to_car / car_dist
	var look_dir: Vector3 = to_look / look_dist
	var cam_right: Vector3 = look_dir.cross(Vector3.UP)
	if cam_right.length_squared() < 1e-6:
		return look_pos
	cam_right = cam_right.normalized()
	var cam_up: Vector3 = cam_right.cross(look_dir).normalized()

	var fwd_dot: float = car_dir.dot(look_dir)
	var up_dot: float = car_dir.dot(cam_up)
	var half_fov_rad: float = deg_to_rad(clampf(fov_deg, 28.0, 78.0) * 0.5)
	var max_drop_rad: float = half_fov_rad * clampf(max_down_frac, 0.2, 0.8)

	var drop_rad: float = atan2(-up_dot, maxf(0.05, fwd_dot))
	if drop_rad <= max_drop_rad:
		return look_pos

	var excess: float = minf(drop_rad - max_drop_rad, 0.72)
	var cos_e: float = cos(excess)
	var sin_e: float = sin(excess)
	var corrected_dir: Vector3 = (look_dir * cos_e - cam_up * sin_e).normalized()
	return cam_pos + corrected_dir * look_dist


## Built-in Mode 3: Chase dispatcher — routes manual drive variants to the tight arcade
## behind-car rig and standalone broadcast chase to the elevated panoramic pack-tail rig.
func apply_chase_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "chase":
		return
	if not ctx.chase_variant.is_empty():
		_apply_drive_chase_camera(ctx, pose, shared)
		return
	_apply_broadcast_chase_camera(ctx, pose, shared)


## Manual-drive close/far arcade chase camera (stays tightly behind the player car).
func _apply_drive_chase_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	var has_samples: bool = ctx.course != null and not ctx.course.samples.is_empty()
	var focus_pos := shared.cam_focus_pos
	var focus_fwd := shared.cam_focus_fwd
	var focus_up := shared.cam_focus_up
	var focus_vel := shared.cam_focus_vel
	var ahead_pos := focus_pos + focus_fwd * 14.0
	var smp_right := Vector3(-shared.fwd_z, 0.0, shared.fwd_x)
	var smp_normal := Vector3.UP

	if has_samples:
		var smp := TrackGeometry.sample_track_at_s_into(ctx.course, shared.cam_focus_s, _scratch_sample)
		var ahead_smp := TrackGeometry.sample_track_at_s_into(
			ctx.course,
			minf(ctx.course.total_length, shared.cam_focus_s + 14.0),
			_scratch_ahead_sample
		)
		ahead_pos = ahead_smp.pos
		smp_right = smp.right
		smp_normal = smp.normal

	pose.pos_damp = 7.5
	pose.look_damp = 10.0

	var chase_back: float = 4.2 + shared.width_lift * 0.42
	var chase_height: float = 3.4 + shared.width_lift * 0.35
	var base_fov: float = 46.0
	var clearance_cap: float = 2.4
	if ctx.chase_variant == "close":
		chase_back = 3.6 + shared.width_lift * 0.32
		chase_height = 2.4 + shared.width_lift * 0.22
		base_fov = 49.0
		clearance_cap = 1.9
	elif ctx.chase_variant == "far":
		chase_back = 7.4 + shared.width_lift * 0.55
		chase_height = 5.0 + shared.width_lift * 0.42
		base_fov = 45.0
		clearance_cap = 3.2

	var speed_t: float = clampf((shared.cam_focus_speed - 10.0) / 26.0, 0.0, 1.0)
	var boost_fx: float = CameraDirector.read_float(shared.cam_focus, &"booster_fx_timer", 0.0)
	var boost_t: float = clampf(boost_fx * 1.4, 0.0, 1.0)
	chase_back += speed_t * 0.65 + boost_t * 0.45

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	chase_back *= loc_dist_scale
	chase_height *= loc_height_scale

	pose.fov = base_fov + shared.mobile_portrait * 7.0 + speed_t * speed_t * 9.5 + boost_t * 4.5
	var lead_pos := Vector3(
		focus_pos.x + focus_vel.x * (0.9 / pose.pos_damp),
		focus_pos.y + focus_vel.y * (0.42 / pose.pos_damp),
		focus_pos.z + focus_vel.z * (0.9 / pose.pos_damp)
	)

	var safe_track_chase_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		shared.cam_focus_s,
		lead_pos.y + chase_height,
		maxf(1.35, minf(clearance_cap, chase_height * 0.65))
	)
	var ocean_chase_y: float = maxf(2.2, lead_pos.y + chase_height)
	var chase_ahead_blend: float = lerpf(0.32 + speed_t * 0.12, 0.0, shared.water_blend)

	pose.cam = Vector3(
		lead_pos.x - shared.fwd_x * chase_back,
		lerpf(safe_track_chase_y, ocean_chase_y, shared.water_blend),
		lead_pos.z - shared.fwd_z * chase_back
	)
	pose.look = Vector3(
		lerpf(lead_pos.x, ahead_pos.x, chase_ahead_blend),
		lerpf(lead_pos.y + 0.35, ahead_pos.y + 0.25, chase_ahead_blend),
		lerpf(lead_pos.z, ahead_pos.z, chase_ahead_blend)
	)
	pose.cam = ctx.director.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, shared.cam_focus_s, maxf(0.0, ctx.dt))

	var lb: float = ctx.director.loop_blend
	if lb > 0.005:
		var loop_cam := (
			focus_pos
			- focus_fwd * 3.6
			+ focus_up * 2.2
			+ smp_right * (3.8 + shared.width_lift * 0.5)
		)
		var loop_look := focus_pos + focus_fwd * 2.6 + focus_up * 0.3
		pose.cam = pose.cam.lerp(loop_cam, lb)
		pose.look = pose.look.lerp(loop_look, lb)
		pose.up = Vector3(
			lerpf(0.0, focus_up.x, 0.2 * lb),
			lerpf(1.0, focus_up.y, 0.2 * lb),
			lerpf(0.0, focus_up.z, 0.2 * lb)
		)
	elif has_samples and shared.water_blend < 0.85:
		var bank_w: float = 0.22 * (1.0 - shared.water_blend)
		var rolled_up := Vector3(
			smp_normal.x * bank_w,
			maxf(0.90, lerpf(1.0, smp_normal.y, bank_w)),
			smp_normal.z * bank_w
		)
		pose.up = rolled_up.normalized()


## High panoramic broadcast chase camera anchored on the rear of the densest battle pack,
## showcasing both the 3D world diorama and rivals battling ahead while guaranteeing full-car
## visibility in the lower third.
func _apply_broadcast_chase_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	var dir := ctx.director
	var safe_dt: float = maxf(0.0, ctx.dt)
	var has_samples: bool = ctx.course != null and not ctx.course.samples.is_empty()
	var focus_pos := shared.cam_focus_pos
	var focus_fwd := shared.cam_focus_fwd
	var focus_vel := shared.cam_focus_vel
	var focus_in_water: bool = CameraDirector.read_bool(shared.cam_focus, &"in_water", false)

	dir.update_chase_heading(ctx.course, shared.cam_focus_s, focus_fwd, safe_dt, focus_in_water)
	var cfwd_x: float = dir.smooth_chase_fwd_x
	var cfwd_z: float = dir.smooth_chase_fwd_z
	var cside_x: float = -cfwd_z
	var cside_z: float = cfwd_x

	var smp_normal := Vector3.UP
	var ahead_lane_pos := focus_pos + Vector3(cfwd_x * 8.5, 0.0, cfwd_z * 8.5)
	if has_samples:
		var smp := TrackGeometry.sample_track_at_s_into(ctx.course, shared.cam_focus_s, _scratch_sample)
		smp_normal = smp.normal
		var ahead_s: float = shared.cam_focus_s + 8.5
		if ctx.course.is_closed_loop and ctx.course.total_length > 1e-4:
			ahead_s = fposmod(ahead_s, ctx.course.total_length)
		else:
			ahead_s = minf(ctx.course.total_length, ahead_s)
		var ahead_smp := TrackGeometry.sample_track_at_s_into(ctx.course, ahead_s, _scratch_ahead_sample)
		var car_lat: float = CameraDirector.read_lateral(shared.cam_focus)
		ahead_lane_pos = TrackGeometry.world_point_on_track(ahead_smp, car_lat * 0.55, 0.0)

	pose.use_c1_director_rig = true
	pose.pos_damp = 5.6
	pose.look_damp = 7.4

	var speed_t: float = clampf((shared.cam_focus_speed - 10.0) / 26.0, 0.0, 1.0)
	var boost_fx: float = CameraDirector.read_float(shared.cam_focus, &"booster_fx_timer", 0.0)
	var boost_t: float = clampf(boost_fx * 1.4, 0.0, 1.0)
	var span_pull: float = minf(2.2, shared.pack_span * 0.11)
	var jb: float = dir.jump_blend
	var wb: float = shared.water_blend

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	var portrait_dist: float = lerpf(1.0, 0.92, shared.mobile_portrait)
	var portrait_height: float = lerpf(1.0, 1.05, shared.mobile_portrait)

	var chase_back: float = (
		9.2 + shared.width_lift * 0.55 + span_pull + speed_t * 0.85 + boost_t * 0.55 + jb * 0.8
	) * portrait_dist * loc_dist_scale
	var chase_height: float = (
		5.4 + shared.width_lift * 0.42 + span_pull * 0.45 + jb * 0.55
	) * portrait_height * loc_height_scale
	var side_offset: float = (
		1.15 + dir.smooth_chase_side_bias * 0.85
	) * lerpf(1.0, 0.65, shared.mobile_portrait) * loc_dist_scale

	pose.fov = (
		48.0
		+ shared.mobile_portrait * 6.5
		+ speed_t * speed_t * 8.5
		+ boost_t * 4.0
		+ minf(3.0, shared.pack_span * 0.14)
	)

	# Mild steady-state lead compensation (disabled on snap/first frame so camera never creeps forward).
	var anchor_pos := focus_pos
	if dir.cam_initialized:
		var vel_xz := Vector3(focus_vel.x, 0.0, focus_vel.z)
		var lead_xz := vel_xz * 0.12
		var lead_len: float = lead_xz.length()
		if lead_len > 3.0:
			lead_xz = lead_xz * (3.0 / lead_len)
		anchor_pos = Vector3(
			focus_pos.x + lead_xz.x,
			focus_pos.y + clampf(focus_vel.y * 0.04, -0.6, 0.6),
			focus_pos.z + lead_xz.z
		)

	var safe_track_chase_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		shared.cam_focus_s,
		anchor_pos.y + chase_height,
		maxf(1.8, minf(3.6, chase_height * 0.55))
	)
	var ocean_chase_y: float = maxf(2.6, anchor_pos.y + chase_height)

	pose.cam = Vector3(
		anchor_pos.x - cfwd_x * chase_back + cside_x * side_offset,
		lerpf(safe_track_chase_y, ocean_chase_y, wb),
		anchor_pos.z - cfwd_z * chase_back + cside_z * side_offset
	)

	var base_look := focus_pos.lerp(ahead_lane_pos, lerpf(0.50, 0.08, wb))
	if shared.pack_has_rivals_ahead and wb < 0.85:
		var pack_target := shared.pack_centroid_pos.lerp(shared.pack_front_pos, 0.45)
		var to_pack := pack_target - focus_pos
		var to_pack_len: float = to_pack.length()
		if to_pack_len > 14.0:
			pack_target = focus_pos + to_pack * (14.0 / to_pack_len)
		base_look = base_look.lerp(pack_target, 0.55 * (1.0 - wb))
	pose.look = Vector3(base_look.x, base_look.y + 0.55, base_look.z)

	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, shared.cam_focus_s, safe_dt)
	if dir.loop_blend < 0.35:
		pose.look = enforce_car_vertical_framing(
			pose.cam,
			pose.look,
			focus_pos + Vector3(0.0, 0.45, 0.0),
			pose.fov,
			0.56
		)

	_apply_loop_crane_blend(ctx, pose, shared, pose.look)

	if dir.loop_blend <= 0.005 and has_samples and wb < 0.85:
		var bank_w: float = 0.20 * (1.0 - wb)
		var rolled_up := Vector3(
			smp_normal.x * bank_w,
			maxf(0.90, lerpf(1.0, smp_normal.y, bank_w)),
			smp_normal.z * bank_w
		)
		pose.up = rolled_up.normalized()


## Built-in Mode 4: Front 3/4 reverse hero angle looking back at oncoming cars.
func apply_front_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "front":
		return

	var dir := ctx.director
	pose.use_c1_director_rig = true
	pose.pos_damp = 4.6
	pose.look_damp = 6.5

	var cam_anchor := dir.compute_lead_compensated_point(pose.pos_damp, 1.45, 0.05)
	var look_anchor := dir.compute_lead_compensated_point(pose.look_damp, 1.55, 0.08)
	var wb: float = shared.water_blend

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	var side_scale: float = lerpf(1.0, 0.72, shared.mobile_portrait) * loc_dist_scale
	var side_dist: float = (4.2 + shared.width_lift * 0.35 + shared.spread_pull * 0.22) * side_scale
	var back_dist: float = -(9.0 + shared.width_lift * 0.4 + shared.spread_pull * 0.3) * loc_dist_scale
	var height_lift: float = (3.2 + shared.width_lift * 0.28 + shared.spread_pull * 0.18) * loc_height_scale

	var total_len: float = ctx.course.total_length if ctx.course != null else 340.0
	var safe_track_cam_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		minf(total_len, dir.smooth_s + 8.0),
		cam_anchor.y + height_lift,
		2.3
	)
	var ocean_cam_y: float = maxf(2.2, cam_anchor.y + height_lift)

	pose.cam = Vector3(
		cam_anchor.x + shared.side_x * side_dist - shared.fwd_x * back_dist,
		lerpf(safe_track_cam_y, ocean_cam_y, wb),
		cam_anchor.z + shared.side_z * side_dist - shared.fwd_z * back_dist
	)

	var look_back_shift: float = lerpf(1.1, 0.3, wb)
	pose.look = Vector3(
		look_anchor.x - shared.fwd_x * look_back_shift,
		look_anchor.y + 0.3,
		look_anchor.z - shared.fwd_z * look_back_shift
	)
	pose.fov = 42.0 + shared.mobile_portrait * 7.0 + minf(4.0, dir.smooth_spread * 0.22)
	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, dir.smooth_s, maxf(0.0, ctx.dt))

	_apply_loop_crane_blend(ctx, pose, shared, look_anchor)


static func _compute_flyby_offsets(pattern: int, half_w: float, _track_y: float) -> Vector2:
	if pattern == 2:
		return Vector2(-(half_w + 4.0), 6.2)
	if pattern == 1:
		return Vector2(-(half_w + 3.2), 1.8)
	if pattern == 3:
		return Vector2(half_w + 2.8, 3.8)
	var side_sign: float = 1.0 if (pattern % 2 == 0) else -1.0
	return Vector2((half_w + 3.4) * side_sign, 2.6)


static func _is_on_finale_spur(ctx: CameraTypes.CameraFrameContext, cam_focus: Variant) -> bool:
	return (
		ctx != null
		and ctx.course != null
		and ctx.course.finale_spur != null
		and not ctx.course.finale_spur.samples.is_empty()
		and CameraDirector.read_bool(cam_focus, &"on_finale_spur", false)
	)


static func _is_flyby_terminal_focus(
	active_course: SimTypes.TrackCourseData,
	cam_focus: Variant,
	focus_s: float
) -> bool:
	if (
		CameraDirector.read_bool(cam_focus, &"crossed_finale", false)
		or CameraDirector.read_bool(cam_focus, &"in_water", false)
		or CameraDirector.read_bool(cam_focus, &"diving_to_ocean", false)
	):
		return true
	if (
		active_course != null
		and not active_course.is_closed_loop
		and not active_course.is_endless()
		and (active_course.total_length - focus_s) <= 16.0
	):
		return true
	return false


func _pick_next_flyby_anchor(
	ctx: CameraTypes.CameraFrameContext,
	cam_focus_s: float,
	cam_focus: Variant = null
) -> void:
	var dir := ctx.director
	var on_spur: bool = _is_on_finale_spur(ctx, cam_focus)
	var active_course: SimTypes.TrackCourseData = ctx.course.finale_spur if on_spur else ctx.course
	var active_s: float = CameraDirector.read_float(cam_focus, &"spur_s", cam_focus_s) if on_spur else cam_focus_s
	var total_len: float = active_course.total_length if active_course != null else 340.0
	var half_w: float = active_course.track_half_width if active_course != null else 3.5
	var is_terminal: bool = _is_flyby_terminal_focus(active_course, cam_focus, active_s)

	if is_terminal:
		var lip_pos := Vector3(total_len, 4.0, 0.0)
		var lip_tangent := Vector3(1.0, 0.0, 0.0)
		var lip_right := Vector3(0.0, 0.0, 1.0)
		if active_course != null and not active_course.samples.is_empty():
			var lip := TrackGeometry.sample_track_at_s_into(active_course, total_len, _scratch_sample)
			lip_pos = lip.pos
			lip_tangent = lip.tangent
			lip_right = lip.right
		var dist_scale: float = _get_dist_scale(ctx)
		var height_scale: float = _get_height_scale(ctx)
		var side_sign: float = 1.0 if (dir.flyby_cut_index % 2 == 0) else -1.0
		var fwd_off: float = clampf(9.0 * dist_scale, 5.0, 14.0)
		var side_off: float = side_sign * clampf((half_w + 5.2) * dist_scale, 4.5, 16.0)
		var lift_y: float = maxf(3.2, 5.4 * height_scale)
		var anchor_pt := lip_pos + lip_tangent * fwd_off + lip_right * side_off
		anchor_pt.y = maxf(2.4, anchor_pt.y + lift_y)
		dir.flyby_anchor_s = total_len
		dir.flyby_anchor_pos = anchor_pt
		dir.flyby_anchor_terminal = true
		dir.flyby_anchor_on_spur = on_spur
		dir.flyby_anchor_active = true
		dir.flyby_cut_index += 1
		return

	var remaining: float = maxf(0.0, total_len - active_s)
	var look_ahead: float = minf(remaining - 2.0, 30.0 + float(dir.flyby_cut_index % 3) * 6.0) if remaining > 12.0 else 0.0
	var anchor_s: float = clampf(active_s + look_ahead, 0.0, total_len)

	var smp_pos := Vector3(anchor_s, 4.0, 0.0)
	var smp_right := Vector3(0.0, 0.0, 1.0)
	if active_course != null and not active_course.samples.is_empty():
		var smp := TrackGeometry.sample_track_at_s_into(active_course, anchor_s, _scratch_sample)
		smp_pos = smp.pos
		smp_right = smp.right

	var pattern: int = dir.flyby_cut_index % 4
	var offsets := _compute_flyby_offsets(pattern, half_w, smp_pos.y)
	dir.flyby_anchor_s = anchor_s
	dir.flyby_anchor_pos = Vector3(
		smp_pos.x + smp_right.x * offsets.x,
		maxf(2.4, smp_pos.y + maxf(2.6, offsets.y + 0.8)),
		smp_pos.z + smp_right.z * offsets.x
	)
	dir.flyby_anchor_terminal = false
	dir.flyby_anchor_on_spur = on_spur
	dir.flyby_anchor_active = true
	dir.flyby_cut_index += 1


func _apply_flyby_shot(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> bool:
	var dir := ctx.director
	var cam_focus: Variant = shared.cam_focus
	var focus_pos := shared.cam_focus_pos
	var on_spur: bool = _is_on_finale_spur(ctx, cam_focus)
	var active_course: SimTypes.TrackCourseData = ctx.course.finale_spur if on_spur else ctx.course
	var active_s: float = CameraDirector.read_float(cam_focus, &"spur_s", shared.cam_focus_s) if on_spur else shared.cam_focus_s
	var is_terminal: bool = _is_flyby_terminal_focus(active_course, cam_focus, active_s)
	var dist_sq: float = (focus_pos - dir.flyby_anchor_pos).length_squared()

	var need_new_anchor: bool = false
	if not dir.flyby_anchor_active:
		need_new_anchor = true
	elif dir.flyby_anchor_terminal:
		if not is_terminal and not on_spur:
			need_new_anchor = true
	elif is_terminal or on_spur != dir.flyby_anchor_on_spur:
		need_new_anchor = true
	elif (
		active_s < dir.flyby_anchor_s - 80.0
		or active_s > dir.flyby_anchor_s + 16.0
		or dist_sq > 68.0 * 68.0
	):
		need_new_anchor = true

	if need_new_anchor:
		_pick_next_flyby_anchor(ctx, shared.cam_focus_s, cam_focus)
		pose.snap_cut = true

	var dist: float = (focus_pos - dir.flyby_anchor_pos).length()
	var close_blend: float = 1.0 - clampf((dist - 6.0) / 30.0, 0.0, 1.0)
	pose.use_c1_director_rig = true
	pose.pos_damp = 30.0
	pose.look_damp = 7.5
	pose.fov = lerpf(32.0, 50.0, close_blend) + shared.mobile_portrait * 6.0
	pose.look = Vector3(focus_pos.x, focus_pos.y + 0.35, focus_pos.z)
	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, dir.flyby_anchor_pos, pose.look, shared.cam_focus_s, maxf(0.0, ctx.dt))
	return need_new_anchor


## Built-in Mode 5: Flyby stationary track-side pass-by hops ahead of the pack.
func apply_flyby_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "flyby":
		return
	_apply_flyby_shot(ctx, pose, shared)


## Public unguarded flyby entry point for BroadcastDirector.
func apply_flyby_shot(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> bool:
	return _apply_flyby_shot(ctx, pose, shared)


## Built-in Reusable Shot: Low skyward under-track angle beneath transparent clear acrylic ramps.
func apply_under_track_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "under-track":
		return
	_apply_under_track_shot(ctx, pose, shared, false)


## Public unguarded under-track glass entry point for BroadcastDirector.
func apply_under_track_shot(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	_apply_under_track_shot(ctx, pose, shared, false)


## Built-in Reusable Shot: Eye-level lateral view through transparent adaptive plunge tank walls.
func apply_finale_side_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "finale-side":
		return
	_apply_finale_side_shot(ctx, pose, shared)


static func _has_clear_end_section(ctx: CameraTypes.CameraFrameContext) -> bool:
	if ctx == null or ctx.course == null:
		return false
	if ctx.clear_end_ratio <= 0.01:
		return false
	return ctx.has_clear_end_section or ctx.course.track_type_id == "water-chute"


static func _resolve_finale_pad(ctx: CameraTypes.CameraFrameContext) -> LocationBlueprint.FinalePadSlot:
	if ctx == null:
		return null
	if ctx.finale_pad != null:
		return ctx.finale_pad
	if ctx.course != null and ctx.course.finale_pad is LocationBlueprint.FinalePadSlot:
		return ctx.course.finale_pad as LocationBlueprint.FinalePadSlot
	return null


static func _has_adaptive_water_tank(ctx: CameraTypes.CameraFrameContext) -> bool:
	if ctx == null:
		return false
	if ctx.finale_binding != FinaleTypes.BINDING_ADAPTIVE:
		return false
	if ctx.finale_id != "" and ctx.finale_id != "water-splash":
		return false
	var pad := _resolve_finale_pad(ctx)
	return pad != null and pad.pad_bounds.has_volume()


static func _is_showcase_auto_active(ctx: CameraTypes.CameraFrameContext) -> bool:
	if ctx == null or ctx.active_show_car == null:
		return false
	if ctx.course == null or ctx.course.is_endless() or ctx.course.samples.is_empty():
		return false
	return _has_clear_end_section(ctx) or _has_adaptive_water_tank(ctx)


static func _resolve_clear_split_s(ctx: CameraTypes.CameraFrameContext) -> float:
	if ctx == null or ctx.course == null:
		return 0.0
	var total_len: float = maxf(1.0, ctx.course.total_length)
	if ctx.clear_end_ratio >= 0.99:
		return 0.0
	var ratio: float = clampf(ctx.clear_end_ratio, 0.15, 0.55)
	return total_len * (1.0 - ratio)


func _select_showcase_beat(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame
) -> String:
	var focus: Variant = ctx.active_show_car if ctx.active_show_car != null else shared.cam_focus
	var total_len: float = maxf(1.0, ctx.course.total_length)
	var focus_s: float = shared.cam_focus_s
	var has_clear: bool = _has_clear_end_section(ctx)
	var has_tank: bool = _has_adaptive_water_tank(ctx)

	var in_finale_state: bool = (
		CameraDirector.read_bool(focus, &"crossed_finale", false)
		or CameraDirector.read_bool(focus, &"diving_to_ocean", false)
		or CameraDirector.read_bool(focus, &"in_water", false)
	)
	if in_finale_state:
		return BEAT_FINALE_SIDE
	if has_tank and (total_len - focus_s) <= SHOWCASE_FINALE_PRE_LIP_M:
		return BEAT_FINALE_SIDE

	if ctx.show_launch_phase != StartingGrid.SHOW_LAUNCH_NONE:
		return BEAT_LAUNCH_REVEAL
	if focus_s < SHOWCASE_LAUNCH_EXIT_S_M:
		return BEAT_LAUNCH_REVEAL

	if has_clear:
		var clear_split_s: float = _resolve_clear_split_s(ctx)
		var clear_trigger_s: float = maxf(SHOWCASE_LAUNCH_EXIT_S_M + 1.5, clear_split_s - 2.0)
		if focus_s >= clear_trigger_s:
			return BEAT_UNDER_TRACK

	return BEAT_CHUTE_RIDE


func _apply_showcase_auto_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	var dir := ctx.director
	dir.auto_last_cut_occurred = false

	var car_changed: bool = dir.showcase_car_index != ctx.show_active_index
	if car_changed:
		dir.showcase_car_index = ctx.show_active_index
		dir.showcase_under_track_active = false
		dir.showcase_finale_side_active = false

	var prev_beat: String = dir.showcase_beat_id
	var next_beat: String = _select_showcase_beat(ctx, shared)
	var beat_changed: bool = (prev_beat != next_beat) or car_changed

	dir.showcase_beat_id = next_beat
	dir.action_shot_id = next_beat
	dir.action_shot_started = true

	if next_beat == BEAT_LAUNCH_REVEAL:
		_apply_showcase_launch_reveal(ctx, pose, shared)
	elif next_beat == BEAT_CHUTE_RIDE:
		_apply_showcase_chute_ride(ctx, pose, shared)
	elif next_beat == BEAT_UNDER_TRACK:
		_apply_under_track_shot(ctx, pose, shared, true)
	else:
		_apply_finale_side_shot(ctx, pose, shared)

	if beat_changed:
		pose.snap_cut = true
		dir.auto_last_cut_occurred = true


## Beat 1: Close-up 3/4 front-side framing of the launch mouth, hovering drop-in car,
## pouring watering-can spout, and colorful side-lineup waiting cars beside the chute.
func _apply_showcase_launch_reveal(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	var smp := TrackGeometry.sample_track_at_s_into(
		ctx.course,
		minf(ctx.course.total_length, StartingGrid.SHOW_LAUNCH_S_M),
		_scratch_sample
	)
	var fwd_xz := Vec3Math.safe_normalize(Vector3(smp.tangent.x, 0.0, smp.tangent.z), Vector3(1.0, 0.0, 0.0))
	var right_xz := Vector3(-fwd_xz.z, 0.0, fwd_xz.x)
	var dist_scale: float = _get_dist_scale(ctx)
	var height_scale: float = _get_height_scale(ctx)
	var portrait_pull: float = lerpf(1.0, 1.18, shared.mobile_portrait)

	var fwd_off: float = 5.4 * dist_scale * portrait_pull
	var side_off: float = 4.1 * dist_scale * portrait_pull
	var lift_y: float = maxf(2.1, 2.55 * height_scale)

	var mouth_pos := smp.pos
	pose.cam = mouth_pos + fwd_xz * fwd_off + right_xz * side_off + Vector3(0.0, lift_y, 0.0)
	var base_look := mouth_pos - fwd_xz * 0.65 + right_xz * 1.15 + Vector3(0.0, 0.35, 0.0)
	pose.look = base_look.lerp(shared.cam_focus_pos + Vector3(0.0, 0.25, 0.0), 0.35)
	pose.up = Vector3.UP
	pose.fov = 44.0 + shared.mobile_portrait * 7.0
	pose.use_c1_director_rig = false
	pose.pos_damp = 8.5
	pose.look_damp = 9.0


## Beat 2: Tight low side-tracking shot (+0.8m..1.6m above chute rim) racing alongside the car.
func _apply_showcase_chute_ride(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	var dir := ctx.director
	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	var side_sign: float = 1.0 if ((ctx.show_active_index % 2) == 0) else -1.0

	pose.use_c1_director_rig = true
	pose.pos_damp = 6.2
	pose.look_damp = 8.2

	var cam_anchor := dir.compute_lead_compensated_point(pose.pos_damp, 1.45, 0.04)
	var side_dist: float = (3.8 + shared.width_lift * 0.5) * lerpf(1.0, 0.88, shared.mobile_portrait) * loc_dist_scale
	var back_dist: float = (2.6 + shared.width_lift * 0.3) * loc_dist_scale
	# Trough rim sits ~0.55m above centerline; +1.35m..1.65m above anchor places camera +0.8m..1.1m above rim.
	var height_lift: float = clampf((1.45 + shared.width_lift * 0.18) * loc_height_scale, 1.25, 2.05)

	var desired_y: float = cam_anchor.y + height_lift
	var safe_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		dir.smooth_s,
		desired_y,
		1.15
	)

	pose.cam = Vector3(
		cam_anchor.x - shared.fwd_x * back_dist + shared.side_x * (side_dist * side_sign),
		safe_y,
		cam_anchor.z - shared.fwd_z * back_dist + shared.side_z * (side_dist * side_sign)
	)
	pose.look = Vector3(
		cam_anchor.x + shared.fwd_x * 2.2,
		cam_anchor.y + 0.25,
		cam_anchor.z + shared.fwd_z * 2.2
	)
	pose.up = Vector3.UP
	pose.fov = 46.0 + shared.mobile_portrait * 6.0 + minf(5.0, shared.cam_focus_speed * 0.14)
	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, dir.smooth_s, maxf(0.0, ctx.dt))


func _pick_under_track_anchor(
	ctx: CameraTypes.CameraFrameContext,
	clear_split_s: float,
	total_len: float,
	focus_s: float,
	is_showcase: bool
) -> void:
	var dir := ctx.director
	var h: int = (ctx.showcase_seed * 31 + ctx.show_active_index * 17 + 7) & 0x7FFFFFFF
	var u_along: float = 0.34 + float(h & 7) * (0.30 / 7.0)
	var lat_jitter: float = (float((h >> 3) & 7) / 7.0 - 0.5) * 1.10
	var height_jitter: float = (float((h >> 6) & 7) / 7.0 - 0.5) * 0.32

	var anchor_s: float = clampf(focus_s + 8.0, 2.0, maxf(2.0, total_len - 2.0))
	if is_showcase:
		var span_start: float = clampf(clear_split_s, 2.0, maxf(2.0, total_len - 4.0))
		var span_end: float = maxf(span_start + 1.0, total_len - 2.5)
		anchor_s = clampf(lerpf(span_start, span_end, u_along), 2.0, maxf(2.0, total_len - 2.0))

	var smp := TrackGeometry.sample_track_at_s_into(ctx.course, anchor_s, _scratch_sample)
	var min_y: float = ctx.location_hints.min_cam_y if ctx.location_hints != null else 0.55
	var desired_under_y: float = smp.pos.y - 1.65 + height_jitter
	var lat_off: float = lat_jitter
	var cam_y: float = desired_under_y

	if smp.pos.y >= min_y + 1.05:
		cam_y = clampf(desired_under_y, min_y, smp.pos.y - 0.85)
	else:
		# Track is close to ground/water minimum height: offset slightly outside channel edge so it never clips.
		cam_y = min_y
		var side_sign: float = 1.0 if ((h & 1) == 0) else -1.0
		lat_off = side_sign * (smp.half_width + 1.15)

	var right_xz := Vec3Math.safe_normalize(Vector3(smp.right.x, 0.0, smp.right.z), Vector3(0.0, 0.0, 1.0))
	dir.showcase_under_track_s = anchor_s
	dir.showcase_under_track_pos = Vector3(
		smp.pos.x + right_xz.x * lat_off,
		cam_y,
		smp.pos.z + right_xz.z * lat_off
	)
	dir.showcase_under_track_active = true


## Beat 3 (and standalone "under-track" mode): Low skyward shot underneath transparent clear acrylic ramp.
func _apply_under_track_shot(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame,
	is_showcase: bool
) -> void:
	var dir := ctx.director
	var total_len: float = ctx.course.total_length if ctx.course != null else 120.0
	var clear_split_s: float = _resolve_clear_split_s(ctx) if is_showcase else 0.0

	var need_anchor: bool = not dir.showcase_under_track_active
	if not is_showcase and not need_anchor:
		if absf(shared.cam_focus_s - dir.showcase_under_track_s) > 24.0:
			need_anchor = true
	if need_anchor:
		if ctx.course != null and not ctx.course.samples.is_empty():
			_pick_under_track_anchor(ctx, clear_split_s, total_len, shared.cam_focus_s, is_showcase)
		else:
			var min_y: float = ctx.location_hints.min_cam_y if ctx.location_hints != null else 0.55
			dir.showcase_under_track_s = shared.cam_focus_s
			dir.showcase_under_track_pos = Vector3(shared.cam_focus_pos.x, min_y, shared.cam_focus_pos.z + 1.2)
			dir.showcase_under_track_active = true
		pose.snap_cut = true

	var cam_pos := dir.showcase_under_track_pos
	var focus_pos := shared.cam_focus_pos
	var look_pos := Vector3(
		focus_pos.x,
		maxf(focus_pos.y + 0.35, cam_pos.y + 0.95),
		focus_pos.z
	)
	var look_dir := Vec3Math.safe_normalize(look_pos - cam_pos, Vector3(shared.fwd_x, 0.5, shared.fwd_z))
	var cam_up := Vector3.UP
	if absf(look_dir.y) > 0.92:
		cam_up = Vec3Math.safe_normalize(Vector3(shared.fwd_x, 0.0, shared.fwd_z), Vector3(1.0, 0.0, 0.0))

	pose.cam = cam_pos
	pose.look = look_pos
	pose.up = cam_up
	pose.fov = 54.0 + shared.mobile_portrait * 6.0
	pose.use_c1_director_rig = false
	pose.pos_damp = 24.0
	pose.look_damp = 10.5
	pose.allow_low_cam_y = true


## Beat 4 (and standalone "finale-side" mode): Eye-level lateral shot outside adaptive transparent tank wall.
func _apply_finale_side_shot(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	var dir := ctx.director
	var pad := _resolve_finale_pad(ctx)
	var min_y: float = ctx.location_hints.min_cam_y if ctx.location_hints != null else 0.55

	if pad != null and pad.pad_bounds.has_volume():
		var b: AABB = pad.pad_bounds
		var center: Vector3 = b.get_center()
		var water_y: float = WaterSplashFinale.compute_adaptive_water_y(pad)
		var floor_y: float = b.position.y + WaterPhysics.TANK_FLOOR_CLEARANCE_M
		var mid_water_y: float = maxf(min_y + 0.35, lerpf(floor_y, water_y, 0.56))

		var entry_fwd := Vector3(cos(pad.entry_yaw), 0.0, sin(pad.entry_yaw))
		var entry_right := Vector3(-entry_fwd.z, 0.0, entry_fwd.x)
		var side_sign: float = dir.showcase_finale_side_sign if absf(dir.showcase_finale_side_sign) > 0.5 else 1.0
		var half_side: float = absf(entry_right.x) * b.size.x * 0.5 + absf(entry_right.z) * b.size.z * 0.5
		var outside_margin: float = clampf(half_side * 1.12, 5.5, 11.5) * lerpf(1.0, 1.24, shared.mobile_portrait)

		var cam_pos := (
			Vector3(center.x, mid_water_y + 0.20, center.z)
			+ entry_right * (side_sign * (half_side + outside_margin))
			+ entry_fwd * (1.4 * side_sign)
		)
		var lo := b.position
		var hi := b.position + b.size
		var clamped_car := Vector3(
			clampf(shared.cam_focus_pos.x, lo.x, hi.x),
			clampf(shared.cam_focus_pos.y, floor_y, water_y + 1.5),
			clampf(shared.cam_focus_pos.z, lo.z, hi.z)
		)
		var tank_focus := Vector3(center.x, lerpf(floor_y + 0.55, water_y - 0.35, 0.48), center.z)

		pose.cam = cam_pos
		pose.look = tank_focus.lerp(clamped_car, 0.34)
		pose.up = Vector3.UP
		pose.fov = 44.0 + shared.mobile_portrait * 7.0
		pose.use_c1_director_rig = false
		pose.pos_damp = 14.0
		pose.look_damp = 6.5
		pose.allow_low_cam_y = true
		dir.showcase_finale_side_active = true
		return

	# Native open-water fallback when no bounded adaptive pad is present.
	var focus_pos := shared.cam_focus_pos
	var side_off: float = 10.5 * lerpf(1.0, 1.15, shared.mobile_portrait)
	var eye_y: float = maxf(maxf(2.4, min_y), focus_pos.y + 1.35)
	pose.cam = Vector3(
		focus_pos.x + shared.side_x * side_off + shared.fwd_x * 2.2,
		eye_y,
		focus_pos.z + shared.side_z * side_off + shared.fwd_z * 2.2
	)
	pose.look = Vector3(focus_pos.x, maxf(0.4, focus_pos.y + 0.25), focus_pos.z)
	pose.up = Vector3.UP
	pose.fov = 45.0 + shared.mobile_portrait * 7.0
	pose.use_c1_director_rig = false
	pose.pos_damp = 8.0
	pose.look_damp = 7.0
	pose.allow_low_cam_y = true
	dir.showcase_finale_side_active = true


## Built-in Mode 6: Elevated Fusion Horizon diorama camera.
## On enclosed stages (e.g. kids-bedroom), perches near the upper room corner inside
## camera_bounds_aabb so the whole miniature room and live race stay framed like the scene cards.
func apply_diorama_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "diorama":
		return
	var hints := ctx.location_hints
	if hints != null and not hints.allow_outside_bounds and hints.camera_bounds_aabb.has_volume():
		_apply_enclosed_diorama_camera(ctx, pose, shared, hints)
		return
	_apply_open_diorama_camera(ctx, pose, shared)


func _apply_enclosed_diorama_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame,
	hints: LocationBlueprint.LocationCameraHints
) -> void:
	const WALL_PAD: float = 1.5
	const CEIL_PAD: float = 0.4
	const HERO_AZIMUTH_RAD: float = 1.66

	var bounds := hints.camera_bounds_aabb
	var lo := Vector3(bounds.position.x + WALL_PAD, maxf(hints.min_cam_y, bounds.position.y), bounds.position.z + WALL_PAD)
	var hi_y: float = minf(hints.max_cam_y, bounds.position.y + bounds.size.y) - CEIL_PAD
	var hi := Vector3(
		bounds.position.x + bounds.size.x - WALL_PAD,
		maxf(lo.y + 1.0, hi_y),
		bounds.position.z + bounds.size.z - WALL_PAD
	)
	var room_span_x: float = maxf(2.0, hi.x - lo.x)
	var room_span_z: float = maxf(2.0, hi.z - lo.z)
	var room_center := Vector3(
		(lo.x + hi.x) * 0.5,
		lo.y + (hi.y - lo.y) * 0.16,
		(lo.z + hi.z) * 0.5
	)

	var pack_pos := shared.pack_centroid_pos if shared.pack_count >= 1 else shared.cam_focus_pos
	var pack_blend: float = 0.55 if ctx.exclude_finished_racers else 0.36
	var clamped_pack := Vector3(
		clampf(pack_pos.x, lo.x + room_span_x * 0.18, hi.x - room_span_x * 0.18),
		clampf(pack_pos.y + 0.5, lo.y, hi.y - 4.0),
		clampf(pack_pos.z, lo.z + room_span_z * 0.18, hi.z - room_span_z * 0.18)
	)
	var look_pt := room_center.lerp(clamped_pack, pack_blend)

	var drift: float = sin(ctx.tv_director_clock * 0.09) * 0.14
	var az: float = HERO_AZIMUTH_RAD + drift + ctx.pointer_orbit_angle
	var pitch_rad: float = deg_to_rad(ThumbnailFraming.FUSION_HORIZON_PITCH_DEG + 8.0)
	var cos_p: float = cos(pitch_rad)
	var cam_dir := Vector3(cos(az) * cos_p, sin(pitch_rad), sin(az) * cos_p).normalized()
	var desired_dist: float = maxf(24.0, Vector2(room_span_x, room_span_z).length() * 0.54)
	var raw_cam := look_pt + cam_dir * desired_dist
	var t_max: float = _ray_clamp_fraction_in_aabb(look_pt, raw_cam, lo, hi)
	var cam_pos := look_pt.lerp(raw_cam, t_max)

	var base_fov: float = ThumbnailFraming.FUSION_HORIZON_FOV_DEG + 12.0 + shared.mobile_portrait * 8.0
	var pull_widen: float = lerpf(0.0, 10.0, clampf(1.0 - t_max, 0.0, 1.0))

	pose.use_c1_director_rig = true
	pose.pos_damp = 2.6
	pose.look_damp = 3.2
	pose.cam = cam_pos
	pose.look = look_pt
	pose.up = Vector3.UP
	pose.fov = clampf(base_fov + pull_widen, 28.0, 62.0)


func _apply_open_diorama_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	var focus_pos := shared.pack_centroid_pos if shared.pack_count >= 1 else shared.cam_focus_pos
	var heading: float = atan2(shared.fwd_z, shared.fwd_x)
	var drift: float = sin(ctx.tv_director_clock * 0.08) * 0.14
	var az: float = heading + 2.35 + drift + ctx.pointer_orbit_angle
	var pitch_rad: float = deg_to_rad(ThumbnailFraming.FUSION_HORIZON_PITCH_DEG + 3.0)
	var cos_p: float = cos(pitch_rad)
	var cam_dir := Vector3(cos(az) * cos_p, sin(pitch_rad), sin(az) * cos_p).normalized()

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	var dist: float = (
		36.0
		+ shared.width_lift * 2.2
		+ minf(22.0, shared.pack_span * 0.85)
	) * lerpf(1.0, 1.12, shared.mobile_portrait) * loc_dist_scale
	var offset := cam_dir * dist
	offset.y *= loc_height_scale
	var desired_y: float = focus_pos.y + offset.y
	var safe_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		ctx.director.smooth_s if ctx.director != null else shared.cam_focus_s,
		desired_y,
		4.0
	)

	pose.use_c1_director_rig = true
	pose.pos_damp = 2.8
	pose.look_damp = 3.6
	pose.cam = Vector3(focus_pos.x + offset.x, lerpf(safe_y, maxf(4.0, desired_y), shared.water_blend), focus_pos.z + offset.z)
	pose.look = Vector3(focus_pos.x, focus_pos.y + 0.5, focus_pos.z)
	pose.up = Vector3.UP
	pose.fov = clampf(
		ThumbnailFraming.FUSION_HORIZON_FOV_DEG + 6.0 + shared.mobile_portrait * 8.0 + minf(5.0, shared.pack_span * 0.14),
		28.0,
		60.0
	)


static func _ray_clamp_fraction_in_aabb(
	origin: Vector3,
	target: Vector3,
	lo: Vector3,
	hi: Vector3
) -> float:
	var d := target - origin
	var t_max: float = 1.0
	if absf(d.x) > 0.001:
		if target.x > hi.x:
			t_max = minf(t_max, (hi.x - origin.x) / d.x)
		elif target.x < lo.x:
			t_max = minf(t_max, (lo.x - origin.x) / d.x)
	if absf(d.y) > 0.001:
		if target.y > hi.y:
			t_max = minf(t_max, (hi.y - origin.y) / d.y)
		elif target.y < lo.y:
			t_max = minf(t_max, (lo.y - origin.y) / d.y)
	if absf(d.z) > 0.001:
		if target.z > hi.z:
			t_max = minf(t_max, (hi.z - origin.z) / d.z)
		elif target.z < lo.z:
			t_max = minf(t_max, (lo.z - origin.z) / d.z)
	return clampf(t_max, 0.25, 1.0)

