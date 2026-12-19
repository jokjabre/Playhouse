class_name CameraBroadcastShots extends RefCounted
## Built-in gameplay camera compositions: auto, tv, chase, front, flyby, hood, and loop crane blending.
## Zero per-frame heap allocations.

var _auto_shot: CameraTypes.AutoShotTarget = CameraTypes.AutoShotTarget.new()
var _scratch_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _scratch_ahead_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _auto_shot_handlers: Dictionary = {}


func _init() -> void:
	_auto_shot_handlers = {
		0: Callable(self, &"_compute_auto_shot_tv"),
		1: Callable(self, &"_compute_auto_shot_chase"),
		2: Callable(self, &"_compute_auto_shot_front"),
		3: Callable(self, &"_compute_auto_shot_orbit"),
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
	var nx: float = loop_obj.normal_axis.x
	var nz: float = loop_obj.normal_axis.z
	var ltx: float = loop_obj.tangent_entry.x
	var ltz: float = loop_obj.tangent_entry.z
	var sweep_angle: float = (u_loop - 0.5) * 1.05
	var side_radius: float = (
		(11.6 + shared.width_lift * 0.9 + minf(2.4, shared.spread_pull * 0.3))
		* lerpf(1.0, 0.88, shared.mobile_portrait)
	)
	var side_comp: float = cos(sweep_angle) * side_radius
	var fwd_comp: float = sin(sweep_angle) * side_radius * 0.68
	var loop_h: float = 1.6 + sin(u_loop * PI) * 2.0 + shared.width_lift * 0.45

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
	out_shot.yaw = 0.22
	out_shot.dist = 6.2 + shared.width_lift * 0.35
	out_shot.height = 2.6 + shared.width_lift * 0.25
	out_shot.fov = 48.0 + shared.mobile_portrait * 6.0 + minf(4.0, shared.cam_focus_speed * 0.08)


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


## Built-in Mode 1: Auto Director (calm 8s shot holds cycling across 4 camera compositions).
func apply_auto_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "auto":
		return

	var dir := ctx.director
	var t: float = ctx.tv_director_clock
	var safe_dt: float = maxf(0.0, ctx.dt)
	var shot_duration: float = 8.0
	dir.action_shot_timer += safe_dt
	if dir.action_shot_timer >= shot_duration:
		var advance_shots: int = int(floor(dir.action_shot_timer / shot_duration))
		dir.action_shot_timer = fmod(dir.action_shot_timer, shot_duration)
		dir.action_shot_index = (dir.action_shot_index + advance_shots) % 4

	var shot_fn: Callable = _auto_shot_handlers.get(dir.action_shot_index, _auto_shot_handlers[0])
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

	var morph_alpha: float = 1.0 - exp(-1.6 * safe_dt)
	var d_yaw: float = atan2(
		sin(_auto_shot.yaw - dir.action_yaw_offset),
		cos(_auto_shot.yaw - dir.action_yaw_offset)
	)
	dir.action_yaw_offset += d_yaw * morph_alpha
	dir.action_dist = lerpf(dir.action_dist, _auto_shot.dist, morph_alpha)
	dir.action_height = lerpf(dir.action_height, _auto_shot.height, morph_alpha)
	dir.action_fov = lerpf(dir.action_fov, _auto_shot.fov, morph_alpha)

	pose.use_c1_director_rig = true
	pose.pos_damp = 4.8
	pose.look_damp = 6.2

	var cam_anchor := dir.compute_lead_compensated_point(pose.pos_damp, 1.45, 0.04)
	var look_anchor := dir.compute_lead_compensated_point(pose.look_damp, 1.55, 0.08)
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
	var look_fwd_shift: float = lerpf(1.2, 0.3, wb)
	pose.look = Vector3(
		look_anchor.x + shared.fwd_x * look_fwd_shift,
		look_anchor.y + 0.3,
		look_anchor.z + shared.fwd_z * look_fwd_shift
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
	pose.pos_damp = 4.2
	pose.look_damp = 6.0

	var cam_anchor := dir.compute_lead_compensated_point(pose.pos_damp, 1.45, 0.04)
	var look_anchor := dir.compute_lead_compensated_point(pose.look_damp, 1.55, 0.08)
	var wb: float = shared.water_blend
	var jb: float = dir.jump_blend

	var track_blend_y: float = lerpf(cam_anchor.y, smooth_track_y + 0.35, 0.28) if has_samples else cam_anchor.y
	var py: float = lerpf(track_blend_y, cam_anchor.y, wb)

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	var side_scale: float = lerpf(1.0, 0.7, shared.mobile_portrait) * loc_dist_scale
	var back_scale: float = lerpf(1.0, 1.18, shared.mobile_portrait) * loc_dist_scale
	var height_scale: float = lerpf(1.0, 1.06, shared.mobile_portrait) * loc_height_scale

	var side_dist: float = (9.5 + jb * 1.0 + shared.width_lift * 0.55 + shared.spread_pull * 0.32) * side_scale
	var back_dist: float = (6.5 - jb * 0.7 + shared.width_lift * 0.45 + shared.spread_pull * 0.36) * back_scale
	var height_lift: float = maxf(1.5, 8.5 - jb * 0.25 + shared.width_lift * 0.42 + shared.spread_pull * 0.28) * height_scale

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

	_apply_loop_crane_blend(ctx, pose, shared, look_anchor)


## Built-in Mode 3: Chase dynamic behind-car camera.
func apply_chase_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "chase":
		return

	var has_samples: bool = ctx.course != null and not ctx.course.samples.is_empty()
	var focus_pos := shared.cam_focus_pos
	var focus_fwd := shared.cam_focus_fwd
	var focus_up := shared.cam_focus_up
	var focus_vel := shared.cam_focus_vel
	var ahead_pos := focus_pos + focus_fwd * 14.0
	var smp_right := Vector3(-shared.fwd_z, 0.0, shared.fwd_x)

	if has_samples:
		var smp := TrackGeometry.sample_track_at_s_into(ctx.course, shared.cam_focus_s, _scratch_sample)
		var ahead_smp := TrackGeometry.sample_track_at_s_into(
			ctx.course,
			minf(ctx.course.total_length, shared.cam_focus_s + 14.0),
			_scratch_ahead_sample
		)
		ahead_pos = ahead_smp.pos
		smp_right = smp.right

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

	var loc_dist_scale: float = _get_dist_scale(ctx)
	var loc_height_scale: float = _get_height_scale(ctx)
	chase_back *= loc_dist_scale
	chase_height *= loc_height_scale

	pose.fov = base_fov + shared.mobile_portrait * 7.0 + minf(6.0, shared.cam_focus_speed * 0.16)
	var lead_pos := Vector3(
		focus_pos.x + focus_vel.x * (0.9 / pose.pos_damp),
		focus_pos.y + focus_vel.y * (0.6 / pose.pos_damp),
		focus_pos.z + focus_vel.z * (0.9 / pose.pos_damp)
	)

	var safe_track_chase_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		shared.cam_focus_s,
		lead_pos.y + chase_height,
		maxf(0.85, minf(clearance_cap, chase_height * 0.6))
	)
	var ocean_chase_y: float = maxf(2.2, lead_pos.y + chase_height)
	var chase_ahead_blend: float = lerpf(0.34, 0.0, shared.water_blend)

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
		1.8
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

	_apply_loop_crane_blend(ctx, pose, shared, look_anchor)


static func _compute_flyby_offsets(pattern: int, half_w: float, track_y: float) -> Vector2:
	if pattern == 2:
		return Vector2(-(half_w + 4.0), 6.2)
	if pattern == 1 and track_y > 4.5:
		return Vector2(-(half_w * 0.6 + 1.5), -2.2)
	if pattern == 3 and track_y > 4.8:
		return Vector2(0.6, -2.0)
	var side_sign: float = 1.0 if (pattern % 2 == 0) else -1.0
	return Vector2((half_w + 3.4) * side_sign, 2.6)


func _pick_next_flyby_anchor(ctx: CameraTypes.CameraFrameContext, cam_focus_s: float) -> void:
	var dir := ctx.director
	var total_len: float = ctx.course.total_length if ctx.course != null else 340.0
	var half_w: float = ctx.course.track_half_width if ctx.course != null else 3.5
	var remaining: float = maxf(0.0, total_len - cam_focus_s)
	var look_ahead: float = minf(remaining - 2.0, 30.0 + float(dir.flyby_cut_index % 3) * 6.0) if remaining > 12.0 else 0.0
	var anchor_s: float = clampf(cam_focus_s + look_ahead, 0.0, total_len)

	var smp_pos := Vector3(anchor_s, 4.0, 0.0)
	var smp_right := Vector3(0.0, 0.0, 1.0)
	if ctx.course != null and not ctx.course.samples.is_empty():
		var smp := TrackGeometry.sample_track_at_s_into(ctx.course, anchor_s, _scratch_sample)
		smp_pos = smp.pos
		smp_right = smp.right

	var pattern: int = dir.flyby_cut_index % 4
	var offsets := _compute_flyby_offsets(pattern, half_w, smp_pos.y)
	dir.flyby_anchor_s = anchor_s
	dir.flyby_anchor_pos = Vector3(
		smp_pos.x + smp_right.x * offsets.x,
		maxf(2.4, smp_pos.y + offsets.y),
		smp_pos.z + smp_right.z * offsets.x
	)
	dir.flyby_anchor_active = true
	dir.flyby_cut_index += 1


## Built-in Mode 5: Flyby stationary track-side pass-by hops ahead of the pack.
func apply_flyby_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "flyby":
		return

	var dir := ctx.director
	var focus_pos := shared.cam_focus_pos
	var focus_s: float = shared.cam_focus_s
	var dist_sq: float = (focus_pos - dir.flyby_anchor_pos).length_squared()

	var need_new_anchor: bool = (
		not dir.flyby_anchor_active
		or focus_s < dir.flyby_anchor_s - 80.0
		or focus_s > dir.flyby_anchor_s + 16.0
		or dist_sq > 68.0 * 68.0
	)
	if need_new_anchor:
		_pick_next_flyby_anchor(ctx, focus_s)
		pose.snap_cut = true

	var dist: float = (focus_pos - dir.flyby_anchor_pos).length()
	var close_blend: float = 1.0 - clampf((dist - 6.0) / 30.0, 0.0, 1.0)
	pose.use_c1_director_rig = true
	pose.pos_damp = 30.0
	pose.look_damp = 7.5
	pose.fov = lerpf(32.0, 50.0, close_blend) + shared.mobile_portrait * 6.0
	pose.cam = dir.flyby_anchor_pos
	pose.look = Vector3(focus_pos.x, focus_pos.y + 0.35, focus_pos.z)


## Built-in Mode 6: Hood/bumper first-person camera attached to the focus car.
func apply_hood_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "hood":
		return

	var focus_pos := shared.cam_focus_pos
	var focus_fwd := shared.cam_focus_fwd
	var focus_up := shared.cam_focus_up
	pose.pos_damp = 18.0
	pose.look_damp = 20.0
	pose.fov = 58.0 + shared.mobile_portrait * 6.0 + minf(9.0, shared.cam_focus_speed * 0.25)
	pose.cam = focus_pos + focus_fwd * 0.28 + focus_up * 0.72
	pose.look = focus_pos + focus_fwd * 9.0 + focus_up * 0.45
	pose.up = focus_up
