class_name CameraModes extends RefCounted
## Pure headless 7-mode broadcast camera solver facade.
## Delegates built-in shots to CameraBroadcastShots and custom rigs to CameraCustomRig.
## Zero Node/SceneTree/Camera3D dependencies and zero per-frame heap allocations.

const CameraPose = CameraTypes.CameraPose
const CustomRigOffset = CameraTypes.CustomRigOffset
const CameraFrameContext = CameraTypes.CameraFrameContext
const CameraTargetPose = CameraTypes.CameraTargetPose
const GameplaySharedFrame = CameraTypes.GameplaySharedFrame
const ResolvedCustomAnchor = CameraTypes.ResolvedCustomAnchor
const AutoShotTarget = CameraTypes.AutoShotTarget

const CHASE_PURSUER_MIN_HOLD_SEC: float = 6.0
const CHASE_PURSUER_SWITCH_MARGIN: float = 12.0

var last_focus_dist_to_active: float = 0.0
var last_cam_dist_to_target: float = 0.0
var last_look_dist_to_target: float = 0.0

## Stickiness state so chase-pair cameras stay anchored on the active police car.
var _active_chase_pursuer_id: String = ""
var _chase_pursuer_hold_timer: float = 0.0

## Pre-allocated scratch structures and collaborators (zero per-frame allocations).
var _pose: CameraPose = CameraPose.new()
var _target_pose: CameraTargetPose = CameraTargetPose.new()
var _shared: GameplaySharedFrame = GameplaySharedFrame.new()
var _solo_pool: Array = [null]
var _pair_pool: Array = [null, null]
var _broadcast_shots: CameraBroadcastShots = CameraBroadcastShots.new()
var _broadcast_director: BroadcastDirector = BroadcastDirector.new()
var _custom_rig: CameraCustomRig = CameraCustomRig.new()

## Typed handler registry (avoiding giant if/elif chains).
var _mode_handlers: Dictionary = {}


func _init() -> void:
	_mode_handlers = {
		"auto": Callable(self, &"apply_auto_camera"),
		"tv": Callable(self, &"apply_tv_camera"),
		"chase": Callable(self, &"apply_chase_camera"),
		"front": Callable(self, &"apply_front_camera"),
		"flyby": Callable(self, &"apply_flyby_camera"),
		"diorama": Callable(self, &"apply_diorama_camera"),
		"onboard": Callable(self, &"apply_onboard_camera"),
		"under-track": Callable(self, &"apply_under_track_camera"),
		"finale-side": Callable(self, &"apply_finale_side_camera"),
		"top_down": Callable(self, &"apply_top_down_camera"),
		"custom": Callable(self, &"apply_custom_camera"),
	}


static func write_custom_rig_offset(
	rig: SceneTypes.CustomCameraRigData,
	clock_sec: float,
	pointer_orbit_rad: float,
	zoom_offset: float,
	out: CustomRigOffset
) -> void:
	CameraCustomRig.write_offset(rig, clock_sec, pointer_orbit_rad, zoom_offset, out)


static func compute_custom_rig_offset(
	rig: SceneTypes.CustomCameraRigData,
	clock_sec: float,
	pointer_orbit_rad: float,
	zoom_offset: float,
	out: CustomRigOffset = null
) -> CustomRigOffset:
	return CameraCustomRig.compute_offset(rig, clock_sec, pointer_orbit_rad, zoom_offset, out)


static func init_title_camera_pose(title_center: Vector3, out_pose: CameraPose = null) -> CameraPose:
	var pose: CameraPose = out_pose if out_pose != null else CameraPose.new()
	pose.position = Vector3(title_center.x - 38.0, title_center.y + 34.0, title_center.z + 72.0)
	pose.look_at = Vector3(title_center.x - 18.0, title_center.y - 4.0, title_center.z)
	pose.up = Vector3.UP
	pose.fov = 44.0
	return pose


func apply_title_camera(ctx: CameraFrameContext, pose_out: CameraPose) -> bool:
	if ctx.phase != "title":
		return false

	var dir := ctx.director
	var ang: float = 0.72 + sin(ctx.title_orbit_time) * 0.22 + ctx.pointer_orbit_angle
	var dist: float = 82.0
	var target_cam := Vector3(
		ctx.title_center.x + cos(ang) * dist,
		ctx.title_center.y + 34.0 + sin(ctx.title_orbit_time * 0.7) * 3.0,
		ctx.title_center.z + sin(ang) * dist
	)
	var target_look := Vector3(ctx.title_center.x - 18.0, ctx.title_center.y - 6.0, ctx.title_center.z)
	_apply_static_showcase_pose(dir, target_cam, target_look, 44.0, 2.8, 4.0, ctx.dt, pose_out)
	return true


static func get_garage_preset_angles(preset_name: String) -> Dictionary:
	match preset_name:
		"side":
			return {"yaw": 1.57, "pitch": 0.18, "distance": 3.70}
		"top":
			return {"yaw": 0.35, "pitch": 1.24, "distance": 3.85}
		"rear":
			return {"yaw": -2.52, "pitch": 0.30, "distance": 3.55}
		_:
			return {"yaw": 0.62, "pitch": 0.30, "distance": 3.55}


func apply_garage_camera(ctx: CameraFrameContext, pose_out: CameraPose) -> bool:
	if ctx.phase != "garage":
		return false

	var dir := ctx.director
	var yaw: float = ctx.garage_yaw + ctx.pointer_orbit_angle
	var pitch: float = clampf(ctx.garage_pitch, 0.14, 1.35)
	var dist: float = clampf(ctx.garage_distance, 2.2, 6.8)
	var bias_x: float = clampf(ctx.garage_viewport_bias_x, -0.35, 0.35)
	var bias_y: float = clampf(ctx.garage_viewport_bias_y, -0.35, 0.35)

	var center := ctx.garage_position + Vector3(0.0, 0.24, 0.0)
	var horiz: float = cos(pitch) * dist
	var target_cam := Vector3(
		center.x + sin(yaw) * horiz,
		center.y + sin(pitch) * dist,
		center.z + cos(yaw) * horiz
	)
	var forward: Vector3 = (center - target_cam).normalized()
	var right: Vector3 = forward.cross(Vector3.UP)
	if right.length_squared() < 1e-6:
		right = Vector3(cos(yaw), 0.0, -sin(yaw))
	right = right.normalized()
	var cam_up: Vector3 = right.cross(forward).normalized()

	var target_look := center + right * (bias_x * dist * 0.55) - cam_up * (bias_y * dist * 0.45)
	_apply_static_showcase_pose(dir, target_cam, target_look, 36.0, 9.0, 6.0, ctx.dt, pose_out)
	return true


func _apply_static_showcase_pose(
	dir: CameraDirector,
	target_cam: Vector3,
	target_look: Vector3,
	target_fov: float,
	pos_damp: float,
	fov_damp: float,
	dt: float,
	pose_out: CameraPose
) -> void:
	if dir != null:
		var safe_dt: float = maxf(0.0, dt)
		if not dir.cam_initialized:
			dir.cam_pos = target_cam
			dir.mid_cam_pos = target_cam
			dir.look_pos = target_look
			dir.mid_look_pos = target_look
			dir.damp_up_and_fov(Vector3.UP, target_fov, pos_damp, fov_damp, safe_dt, true)
			dir.cam_initialized = true
		else:
			dir.cam_pos = CameraDirector.damp_v3(dir.cam_pos, target_cam, pos_damp, safe_dt)
			dir.look_pos = CameraDirector.damp_v3(dir.look_pos, target_look, pos_damp, safe_dt)
			dir.damp_up_and_fov(Vector3.UP, target_fov, pos_damp, fov_damp, safe_dt, false)
		pose_out.position = dir.cam_pos
		pose_out.look_at = dir.look_pos
		pose_out.up = dir.smooth_up
		pose_out.fov = dir.smooth_fov
	else:
		pose_out.position = target_cam
		pose_out.look_at = target_look
		pose_out.up = Vector3.UP
		pose_out.fov = target_fov

	last_focus_dist_to_active = 0.0
	last_cam_dist_to_target = pose_out.position.distance_to(target_cam)
	last_look_dist_to_target = pose_out.look_at.distance_to(target_look)


func apply_auto_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	if ctx.course_camera_network != null and not CameraBroadcastShots._is_showcase_auto_active(ctx):
		_broadcast_director.apply(ctx, shared, pose, _broadcast_shots)
		return
	_broadcast_shots.apply_auto_camera(ctx, pose, shared)


func apply_onboard_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	CameraFollowSolver.apply_onboard_toy_eye(ctx, shared, pose)


func apply_tv_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	_broadcast_shots.apply_tv_camera(ctx, pose, shared)


func apply_chase_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	_broadcast_shots.apply_chase_camera(ctx, pose, shared)


func apply_front_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	_broadcast_shots.apply_front_camera(ctx, pose, shared)


func apply_flyby_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	_broadcast_shots.apply_flyby_camera(ctx, pose, shared)


func apply_diorama_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	CameraDioramaSolver.apply_diorama(ctx, shared, pose)


func apply_top_down_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	CameraDioramaSolver.apply_top_down(ctx, shared, Vector3.ZERO, 0.35, pose)


func apply_under_track_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	_broadcast_shots.apply_under_track_camera(ctx, pose, shared)


func apply_finale_side_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	_broadcast_shots.apply_finale_side_camera(ctx, pose, shared)


func apply_custom_camera(ctx: CameraFrameContext, pose: CameraTargetPose, shared: GameplaySharedFrame) -> void:
	_custom_rig.apply_custom_camera(ctx, pose, shared)


func _apply_camera_rig_smoothing(ctx: CameraFrameContext, pose: CameraTargetPose) -> void:
	var dir := ctx.director
	var safe_dt: float = maxf(0.0, ctx.dt)

	if pose.use_c1_director_rig:
		if pose.snap_cut:
			dir.initialized = false
		dir.step_c1_rig(pose.cam, pose.look, pose.pos_damp, pose.look_damp, safe_dt)
		dir.damp_up_and_fov(pose.up, pose.fov, 3.8, 3.6, safe_dt, not dir.cam_initialized)
		dir.cam_initialized = true
		return

	if not dir.cam_initialized or pose.snap_cut:
		dir.cam_pos = pose.cam
		dir.mid_cam_pos = pose.cam
		dir.look_pos = pose.look
		dir.mid_look_pos = pose.look
		dir.damp_up_and_fov(pose.up, pose.fov, 4.5, 3.6, safe_dt, true)
		dir.initialized = true
		dir.cam_initialized = true
		return

	dir.cam_pos = CameraDirector.damp_v3(dir.cam_pos, pose.cam, pose.pos_damp, safe_dt)
	dir.look_pos = CameraDirector.damp_v3(dir.look_pos, pose.look, pose.look_damp, safe_dt)
	dir.mid_cam_pos = dir.cam_pos
	dir.mid_look_pos = dir.look_pos
	dir.damp_up_and_fov(pose.up, pose.fov, 4.5, 3.6, safe_dt, false)
	dir.initialized = true
	dir.cam_initialized = true


## Advances camera director state and returns the resolved CameraPose for main.gd to apply.
func update_camera(ctx: CameraFrameContext, out_pose: CameraPose = null) -> CameraPose:
	var pose_out: CameraPose = out_pose if out_pose != null else _pose

	if apply_title_camera(ctx, pose_out) or apply_garage_camera(ctx, pose_out):
		return pose_out

	if ctx.director == null:
		pose_out.position = Vector3(0.0, 6.0, 12.0)
		pose_out.look_at = Vector3.ZERO
		pose_out.up = Vector3.UP
		pose_out.fov = 46.0
		return pose_out

	var dir := ctx.director
	var sorted_pool: Array = ctx.sorted_now if not ctx.sorted_now.is_empty() else ctx.racers
	if sorted_pool.is_empty() and ctx.focus_car == null and ctx.active_show_car == null:
		pose_out.position = Vector3(0.0, 6.0, 12.0)
		pose_out.look_at = Vector3.ZERO
		pose_out.up = Vector3.UP
		pose_out.fov = 46.0
		return pose_out

	var focus_mode: String = ctx.focus_mode if not ctx.focus_mode.is_empty() else "pack-or-player"
	var resolved_focus: Variant = ctx.focus_car
	if not ctx.locked_racer_id.is_empty():
		var lock_pool: Array = sorted_pool if not sorted_pool.is_empty() else ctx.racers
		for cand in lock_pool:
			if cand != null and CameraDirector.read_id(cand) == ctx.locked_racer_id:
				resolved_focus = cand
				break
	if resolved_focus == null:
		resolved_focus = ctx.active_show_car if ctx.active_show_car != null else sorted_pool[0]
	if ctx.active_show_car == null and ctx.locked_racer_id.is_empty() and not sorted_pool.is_empty():
		if CameraDirector.is_racer_camera_excluded(resolved_focus, ctx.exclude_finished_racers):
			resolved_focus = CameraDirector.find_first_active_racer(sorted_pool, ctx.exclude_finished_racers)

	var rig_anchor: String = ctx.custom_camera.anchor if ctx.custom_camera != null else "pack"
	var is_broadcast_chase: bool = ctx.camera_mode == "chase" and ctx.chase_variant.is_empty()
	var is_pack_mode: bool = (
		ctx.camera_mode == "tv"
		or ctx.camera_mode == "auto"
		or ctx.camera_mode == "front"
		or ctx.camera_mode == "diorama"
		or is_broadcast_chase
		or (ctx.camera_mode == "custom" and (rig_anchor == "pack" or rig_anchor == "track-side"))
	)

	if not dir.initialized or focus_mode != "chase-pair":
		_active_chase_pursuer_id = ""
		_chase_pursuer_hold_timer = 0.0

	var camera_pool: Array = sorted_pool
	var override_focus_pool: bool = false
	var pair_anchor_mode: bool = false
	if ctx.active_show_car != null:
		_solo_pool[0] = ctx.active_show_car
		camera_pool = _solo_pool
		override_focus_pool = true
	elif focus_mode == "chase-pair" and _populate_chase_pair_pool(ctx, sorted_pool):
		camera_pool = _pair_pool
		resolved_focus = _pair_pool[0]
		override_focus_pool = true
		pair_anchor_mode = true
	elif (focus_mode == "bubble-last" or focus_mode == "action-leader") and resolved_focus != null:
		_solo_pool[0] = resolved_focus
		camera_pool = _solo_pool
		override_focus_pool = true
	elif not is_pack_mode and CameraDirector.read_is_player(resolved_focus):
		var active_lead: Variant = (
			CameraDirector.find_first_active_racer(sorted_pool, ctx.exclude_finished_racers)
			if not sorted_pool.is_empty()
			else null
		)
		var lead_s: float = CameraDirector.read_s(active_lead) if active_lead != null else 0.0
		if CameraDirector.read_s(resolved_focus) < lead_s - 2.0:
			_solo_pool[0] = resolved_focus
			camera_pool = _solo_pool

	var total_len: float = ctx.course.total_length if ctx.course != null else 340.0
	var pan_slide_speed: float = maxf(260.0, total_len * 1.55) if ctx.show_panning_to_next else (
		maxf(140.0, total_len * 0.65) if ctx.exclude_finished_racers else 85.0
	)
	var lead_group := dir.step_focus(
		ctx.course,
		camera_pool,
		ctx.dt,
		pan_slide_speed,
		ctx.show_panning_to_next,
		ctx.interp,
		ctx.exclude_finished_racers and ctx.active_show_car == null,
		pair_anchor_mode
	)

	var use_pack_tail_focus: bool = (not override_focus_pool) and is_broadcast_chase
	var use_lead_focus: bool = (not override_focus_pool) and (ctx.camera_mode == "tv" or ctx.camera_mode == "auto" or ctx.camera_mode == "front")
	var cam_focus: Variant = resolved_focus
	if use_pack_tail_focus:
		cam_focus = lead_group.tail_car if lead_group.tail_car != null else lead_group.lead_car
	elif use_lead_focus:
		cam_focus = lead_group.lead_car
	if cam_focus == null:
		cam_focus = lead_group.lead_car
	if (
		ctx.active_show_car == null
		and dir.cam_initialized
		and CameraDirector.is_racer_camera_excluded(cam_focus, ctx.exclude_finished_racers)
	):
		pose_out.position = dir.cam_pos
		pose_out.look_at = dir.look_pos
		pose_out.up = Vec3Math.safe_normalize(dir.smooth_up, Vector3.UP)
		pose_out.fov = clampf(dir.smooth_fov, 28.0, 78.0)
		return pose_out
	dir.read_racer_kinematics(cam_focus, ctx.course, ctx.interp)

	var is_endless: bool = ctx.course.is_endless() if ctx.course != null else false
	var any_in_water_or_diving: bool = false
	if not is_endless:
		if ctx.active_show_car != null:
			any_in_water_or_diving = (
				CameraDirector.read_bool(ctx.active_show_car, &"in_water", false)
				or CameraDirector.read_bool(ctx.active_show_car, &"diving_to_ocean", false)
			)
		elif ctx.exclude_finished_racers:
			any_in_water_or_diving = (
				CameraDirector.read_bool(cam_focus, &"in_water", false)
				or CameraDirector.read_bool(cam_focus, &"diving_to_ocean", false)
			)
		else:
			var scan_racers: Array = ctx.racers if not ctx.racers.is_empty() else sorted_pool
			for r in scan_racers:
				if r is StartingGrid.GridRacerState:
					var gr := r as StartingGrid.GridRacerState
					if gr.in_water or gr.diving_to_ocean:
						any_in_water_or_diving = true
						break
				elif CameraDirector.read_bool(r, &"in_water", false) or CameraDirector.read_bool(r, &"diving_to_ocean", false):
					any_in_water_or_diving = true
					break

	var safe_dt: float = maxf(0.0, ctx.dt)
	var wb_target: float = 1.0 if any_in_water_or_diving else 0.0
	dir.water_blend = lerpf(dir.water_blend, wb_target, 1.0 - exp(-3.4 * safe_dt))

	var aspect: float = ctx.aspect if ctx.aspect > 0.01 else 1.6
	var mobile_portrait: float = clampf((1.05 - aspect) / 0.58, 0.0, 1.0)
	var half_w: float = ctx.course.track_half_width if ctx.course != null else 3.5

	_shared.cam_focus = cam_focus
	_shared.cam_focus_pos = dir._scratch_pos
	_shared.cam_focus_fwd = dir._scratch_fwd
	_shared.cam_focus_up = dir._scratch_up
	_shared.cam_focus_vel = dir._scratch_vel
	_shared.cam_focus_s = CameraDirector.read_s(cam_focus)
	_shared.cam_focus_speed = CameraDirector.read_speed(cam_focus)
	_shared.mobile_portrait = mobile_portrait
	_shared.water_blend = dir.water_blend
	_shared.width_lift = minf(1.6, maxf(0.0, half_w - 1.4) * 0.34)
	_shared.spread_pull = minf(3.4, dir.smooth_spread * 0.28)
	_shared.fwd_x = dir.smooth_fwd_x
	_shared.fwd_z = dir.smooth_fwd_z
	_shared.side_x = -dir.smooth_fwd_z
	_shared.side_z = dir.smooth_fwd_x
	_shared.pack_centroid_pos = lead_group.pos
	_shared.pack_front_pos = lead_group.pack_front_pos
	_shared.pack_tail_pos = lead_group.tail_pos
	_shared.pack_span = lead_group.pack_span
	_shared.pack_count = lead_group.cluster_count
	_shared.pack_has_rivals_ahead = lead_group.pack_span > 1.25

	_target_pose.up = Vector3.UP
	_target_pose.fov = (
		46.0
		+ mobile_portrait * 6.0
		+ minf(6.0, _shared.cam_focus_speed * 0.16)
	)
	_target_pose.pos_damp = 5.5
	_target_pose.look_damp = 6.5
	_target_pose.use_c1_director_rig = false
	_target_pose.snap_cut = false
	_target_pose.allow_low_cam_y = false

	if ctx.finale_camera_cue_active:
		_target_pose.cam = ctx.finale_camera_pos
		_target_pose.look = ctx.finale_camera_look
		_target_pose.up = Vector3.UP
		_target_pose.fov = ctx.finale_camera_fov
		_target_pose.use_c1_director_rig = true
		_target_pose.pos_damp = 4.2
		_target_pose.look_damp = 5.5
		_target_pose.snap_cut = false
	else:
		var mode_fn: Callable = _mode_handlers.get(ctx.camera_mode, _mode_handlers["tv"])
		mode_fn.call(ctx, _target_pose, _shared)

	if ctx.show_panning_to_next and not _target_pose.snap_cut:
		_target_pose.pos_damp = maxf(_target_pose.pos_damp, 6.4)
		_target_pose.look_damp = maxf(_target_pose.look_damp, 7.6)

	var hints := ctx.location_hints
	var water_floor_min_y: float = 0.0
	if (
		not _target_pose.allow_low_cam_y
		and ctx.course != null
		and not ctx.course.is_endless()
		and ctx.course.splash_zone != null
		and ctx.course.splash_zone.water_level > -50.0
	):
		water_floor_min_y = ctx.course.splash_zone.water_level + 2.2
	var enclosed_deck_min_y: float = 0.0
	if (
		hints != null
		and not hints.allow_outside_bounds
		and not ctx.finale_camera_cue_active
		and not _target_pose.allow_low_cam_y
		and ctx.camera_mode != "custom"
	):
		enclosed_deck_min_y = _shared.cam_focus_pos.y + 1.8
	if hints != null:
		_target_pose.fov += hints.fov_offset_deg
		var min_y: float = maxf(maxf(hints.min_cam_y, water_floor_min_y), enclosed_deck_min_y)
		var max_y: float = maxf(min_y, hints.max_cam_y)
		if not is_endless:
			_target_pose.cam.y = clampf(_target_pose.cam.y, min_y, max_y)
		if not hints.allow_outside_bounds and hints.camera_bounds_aabb.has_volume():
			_target_pose.cam = _clamp_camera_to_aabb(_target_pose.cam, hints.camera_bounds_aabb, min_y, max_y)
	elif not is_endless:
		var fallback_min_y: float = 0.55 if _target_pose.allow_low_cam_y else maxf(2.2, water_floor_min_y)
		_target_pose.cam.y = maxf(fallback_min_y, _target_pose.cam.y)
	_target_pose.fov = clampf(_target_pose.fov, 28.0, 78.0)

	if not ctx.finale_camera_cue_active and dir.loop_blend < 0.35:
		if is_broadcast_chase:
			_target_pose.look = CameraBroadcastShots.enforce_car_vertical_framing(
				_target_pose.cam,
				_target_pose.look,
				_shared.cam_focus_pos + Vector3(0.0, 0.45, 0.0),
				_target_pose.fov,
				0.56
			)
		elif ctx.camera_mode == "auto" and dir.auto_chase_tail_blend > 0.15 and ctx.active_show_car == null:
			_target_pose.look = CameraBroadcastShots.enforce_car_vertical_framing(
				_target_pose.cam,
				_target_pose.look,
				_shared.pack_tail_pos + Vector3(0.0, 0.45, 0.0),
				_target_pose.fov,
				0.56
			)

	_apply_camera_rig_smoothing(ctx, _target_pose)

	pose_out.position = dir.cam_pos
	if hints != null:
		var post_min_y: float = maxf(maxf(hints.min_cam_y, water_floor_min_y), enclosed_deck_min_y)
		var post_max_y: float = maxf(post_min_y, hints.max_cam_y)
		if not is_endless:
			pose_out.position.y = clampf(pose_out.position.y, post_min_y, post_max_y)
		if not hints.allow_outside_bounds and hints.camera_bounds_aabb.has_volume():
			pose_out.position = _clamp_camera_to_aabb(pose_out.position, hints.camera_bounds_aabb, post_min_y, post_max_y)
	elif not is_endless:
		var post_fallback_min_y: float = 0.55 if _target_pose.allow_low_cam_y else maxf(2.2, water_floor_min_y)
		pose_out.position.y = maxf(post_fallback_min_y, pose_out.position.y)
	pose_out.look_at = dir.look_pos
	if (pose_out.look_at - pose_out.position).length_squared() < 1e-6:
		pose_out.look_at = pose_out.position + Vector3(_shared.fwd_x, 0.0, _shared.fwd_z)
	pose_out.up = Vec3Math.safe_normalize(dir.smooth_up, Vector3.UP)
	pose_out.fov = clampf(dir.smooth_fov, 28.0, 78.0)

	if _target_pose.use_c1_director_rig and ctx.active_show_car != null:
		dir.read_racer_kinematics(ctx.active_show_car, ctx.course, ctx.interp)
		last_focus_dist_to_active = dir.smooth_pos.distance_to(dir._scratch_pos)
	else:
		last_focus_dist_to_active = 0.0
	last_cam_dist_to_target = dir.cam_pos.distance_to(_target_pose.cam)
	last_look_dist_to_target = dir.look_pos.distance_to(_target_pose.look)

	return pose_out


func _populate_chase_pair_pool(ctx: CameraFrameContext, pool: Array) -> bool:
	var best_pursuer: Variant = null
	var best_target: Variant = null
	var best_dist: float = INF
	var sticky_pursuer: Variant = null
	var sticky_target: Variant = null
	var sticky_dist: float = INF
	var fallback_pursuer: Variant = null
	var loop_len: float = ctx.course.total_length if (ctx.course != null and ctx.course.is_closed_loop) else 0.0
	var excl_fin: bool = ctx.exclude_finished_racers
	_chase_pursuer_hold_timer += maxf(0.0, ctx.dt)

	for i in range(pool.size()):
		var p: Variant = pool[i]
		if CameraDirector.is_racer_camera_excluded(p, excl_fin):
			continue
		var p_role := _read_string_prop(p, &"role_id")
		if p_role != "pursuer" and p_role != "cop":
			continue
		if fallback_pursuer == null:
			fallback_pursuer = p
		var p_id := CameraDirector.read_id(p)
		var is_sticky: bool = not _active_chase_pursuer_id.is_empty() and p_id == _active_chase_pursuer_id
		if is_sticky and sticky_pursuer == null:
			sticky_pursuer = p
		var p_team: int = _read_int_prop(p, &"team_id", 0)
		var p_s: float = CameraDirector.read_s(p)
		for j in range(pool.size()):
			var t: Variant = pool[j]
			if t == p or CameraDirector.is_racer_camera_excluded(t, excl_fin):
				continue
			if _read_int_prop(t, &"team_id", 0) == p_team:
				continue
			var d: float = absf(SpatialIndex.signed_s_delta(p_s, CameraDirector.read_s(t), loop_len))
			if d < best_dist:
				best_dist = d
				best_pursuer = p
				best_target = t
			if is_sticky and d < sticky_dist:
				sticky_dist = d
				sticky_pursuer = p
				sticky_target = t

	# Hold the current police car through brief distance fluctuations so the camera stays easy to follow.
	var chosen_pursuer: Variant = best_pursuer
	var chosen_target: Variant = best_target
	if sticky_pursuer != null and sticky_target != null:
		var hold_active: bool = _chase_pursuer_hold_timer < CHASE_PURSUER_MIN_HOLD_SEC
		var within_margin: bool = sticky_dist <= best_dist + CHASE_PURSUER_SWITCH_MARGIN
		if hold_active or within_margin:
			chosen_pursuer = sticky_pursuer
			chosen_target = sticky_target

	if chosen_pursuer != null and chosen_target != null:
		var next_id := CameraDirector.read_id(chosen_pursuer)
		if next_id != _active_chase_pursuer_id:
			_active_chase_pursuer_id = next_id
			_chase_pursuer_hold_timer = 0.0
		_pair_pool[0] = chosen_pursuer
		_pair_pool[1] = chosen_target
		return true

	# Fallback: keep focusing on an active police car even if no opposing target is nearby.
	var solo_cop: Variant = sticky_pursuer if sticky_pursuer != null else fallback_pursuer
	if solo_cop != null:
		_active_chase_pursuer_id = CameraDirector.read_id(solo_cop)
		_pair_pool[0] = solo_cop
		_pair_pool[1] = solo_cop
		return true
	return false


static func _read_string_prop(obj: Variant, prop: StringName) -> String:
	if obj == null:
		return ""
	if obj is StartingGrid.GridRacerState:
		var gr := obj as StartingGrid.GridRacerState
		match prop:
			&"role_id": return gr.role_id
			&"id": return gr.id
			&"name": return gr.name
			&"oob_mode": return gr.oob_mode
			&"elimination_reason": return gr.elimination_reason
			_: return ""
	if obj is SimTypes.RacerStateData:
		var rd := obj as SimTypes.RacerStateData
		match prop:
			&"id": return rd.id
			&"name": return rd.name
			_: return ""
	if obj is Dictionary:
		return str((obj as Dictionary).get(String(prop), ""))
	if obj is Object:
		var v: Variant = (obj as Object).get(prop)
		return str(v) if v != null else ""
	return ""


static func _read_int_prop(obj: Variant, prop: StringName, fallback: int = 0) -> int:
	if obj == null:
		return fallback
	if obj is StartingGrid.GridRacerState:
		var gr := obj as StartingGrid.GridRacerState
		match prop:
			&"team_id": return gr.team_id
			&"target_racer_index": return gr.target_racer_index
			&"lap": return gr.lap
			&"post_finale_mode": return gr.post_finale_mode
			&"ai_heat_level": return gr.ai_heat_level
			&"checkpoint_index": return gr.checkpoint_index
			_: return fallback
	if obj is Dictionary:
		return int((obj as Dictionary).get(String(prop), fallback))
	if obj is Object:
		var v: Variant = (obj as Object).get(prop)
		return int(v) if v != null else fallback
	return fallback


static func _clamp_camera_to_aabb(pos: Vector3, bounds: AABB, min_y: float, max_y: float) -> Vector3:
	var lo: Vector3 = bounds.position
	var hi: Vector3 = bounds.position + bounds.size
	var lo_y: float = maxf(lo.y, min_y)
	var hi_y: float = minf(hi.y, max_y)
	if hi_y < lo_y:
		hi_y = lo_y
	return Vector3(
		clampf(pos.x, lo.x, hi.x),
		clampf(pos.y, lo_y, hi_y),
		clampf(pos.z, lo.z, hi.z)
	)


