class_name CameraModes extends RefCounted
## Pure headless 7-mode broadcast camera solver and composable custom rig.
## Zero Node/SceneTree/Camera3D dependencies and zero per-frame heap allocations.


class CameraPose extends RefCounted:
	var position: Vector3 = Vector3.ZERO
	var look_at: Vector3 = Vector3(0.0, 0.0, -1.0)
	var up: Vector3 = Vector3.UP
	var fov: float = 46.0

	func is_valid() -> bool:
		if not position.is_finite() or not look_at.is_finite() or not up.is_finite():
			return false
		if is_nan(fov) or is_inf(fov) or fov < 28.0 or fov > 78.0:
			return false
		if (look_at - position).length_squared() <= 1e-8:
			return false
		if up.length_squared() <= 1e-8:
			return false
		return true


class CustomRigOffset extends RefCounted:
	var local_side: float = 0.0
	var local_height: float = 0.0
	var local_back: float = 0.0


class CameraFrameContext extends RefCounted:
	var director: CameraDirector = null
	var phase: String = "playing"
	var camera_mode: String = "tv"
	var chase_variant: String = ""
	var custom_camera: PresetTypes.CustomCameraRigData = null
	var course: SimTypes.TrackCourseData = null
	var racers: Array = []
	var sorted_now: Array = []
	var focus_car: Variant = null
	var active_show_car: Variant = null
	var physics_config: PresetTypes.PhysicsConfigData = null
	var title_center: Vector3 = Vector3.ZERO
	var title_orbit_time: float = 0.0
	var garage_position: Vector3 = Vector3.ZERO
	var pointer_orbit_angle: float = 0.0
	var pointer_zoom_offset: float = 0.0
	var tv_director_clock: float = 0.0
	var trauma: float = 0.0
	var show_panning_to_next: bool = false
	var aspect: float = 16.0 / 9.0
	var dt: float = 1.0 / 60.0
	var interp: CameraDirector.PoseInterpContext = null


class CameraTargetPose extends RefCounted:
	var cam: Vector3 = Vector3.ZERO
	var look: Vector3 = Vector3.ZERO
	var up: Vector3 = Vector3.UP
	var fov: float = 46.0
	var pos_damp: float = 5.5
	var look_damp: float = 6.5
	var use_c1_director_rig: bool = false
	var snap_cut: bool = false


class GameplaySharedFrame extends RefCounted:
	var cam_focus: Variant = null
	var cam_focus_pos: Vector3 = Vector3.ZERO
	var cam_focus_fwd: Vector3 = Vector3(1.0, 0.0, 0.0)
	var cam_focus_up: Vector3 = Vector3.UP
	var cam_focus_vel: Vector3 = Vector3.ZERO
	var cam_focus_s: float = 0.0
	var cam_focus_speed: float = 0.0
	var cam_focus_in_booster: bool = false
	var mobile_portrait: float = 0.0
	var water_blend: float = 0.0
	var width_lift: float = 0.0
	var spread_pull: float = 0.0
	var fwd_x: float = 1.0
	var fwd_z: float = 0.0
	var side_x: float = 0.0
	var side_z: float = 1.0


class ResolvedCustomAnchor extends RefCounted:
	var pos: Vector3 = Vector3.ZERO
	var fwd_x: float = 1.0
	var fwd_z: float = 0.0
	var side_x: float = 0.0
	var side_z: float = 1.0
	var look_target: Vector3 = Vector3.ZERO
	var s: float = 0.0
	var stationary: bool = false
	var snap_cut: bool = false


class AutoShotTarget extends RefCounted:
	var yaw: float = 0.85
	var dist: float = 11.4
	var height: float = 7.6
	var fov: float = 44.0


var last_focus_dist_to_active: float = 0.0
var last_cam_dist_to_target: float = 0.0
var last_look_dist_to_target: float = 0.0

## Pre-allocated scratch structures (zero per-frame allocations).
var _pose: CameraPose = CameraPose.new()
var _target_pose: CameraTargetPose = CameraTargetPose.new()
var _shared: GameplaySharedFrame = GameplaySharedFrame.new()
var _rig_offset: CustomRigOffset = CustomRigOffset.new()
var _custom_anchor: ResolvedCustomAnchor = ResolvedCustomAnchor.new()
var _auto_shot: AutoShotTarget = AutoShotTarget.new()
var _default_custom_rig: PresetTypes.CustomCameraRigData = PresetTypes.CustomCameraRigData.new()
var _solo_pool: Array = [null]
var _scratch_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
var _scratch_ahead_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()

## Typed handler registries (avoiding giant if/elif chains).
var _mode_handlers: Dictionary = {}
var _auto_shot_handlers: Dictionary = {}
var _custom_anchor_handlers: Dictionary = {}
var _custom_motion_handlers: Dictionary = {}


func _init() -> void:
	_mode_handlers = {
		"auto": Callable(self, &"apply_auto_camera"),
		"tv": Callable(self, &"apply_tv_camera"),
		"chase": Callable(self, &"apply_chase_camera"),
		"front": Callable(self, &"apply_front_camera"),
		"flyby": Callable(self, &"apply_flyby_camera"),
		"hood": Callable(self, &"apply_hood_camera"),
		"custom": Callable(self, &"apply_custom_camera")
	}
	_auto_shot_handlers = {
		0: Callable(self, &"_compute_auto_shot_tv"),
		1: Callable(self, &"_compute_auto_shot_chase"),
		2: Callable(self, &"_compute_auto_shot_front"),
		3: Callable(self, &"_compute_auto_shot_orbit")
	}
	_custom_anchor_handlers = {
		"pack": Callable(self, &"_resolve_custom_anchor_pack"),
		"lead-car": Callable(self, &"_resolve_custom_anchor_lead_car"),
		"player-car": Callable(self, &"_resolve_custom_anchor_player_car"),
		"track-side": Callable(self, &"_resolve_custom_anchor_track_side")
	}
	_custom_motion_handlers = {
		"follow": Callable(self, &"_apply_custom_motion_follow"),
		"orbit": Callable(self, &"_apply_custom_motion_orbit"),
		"pass-by": Callable(self, &"_apply_custom_motion_pass_by")
	}


static func write_custom_rig_offset(
	rig: PresetTypes.CustomCameraRigData,
	clock_sec: float,
	pointer_orbit_rad: float,
	zoom_offset: float,
	out: CustomRigOffset
) -> void:
	var height: float = maxf(1.5, rig.height)
	if rig.motion == "orbit":
		var angle: float = clock_sec * rig.orbit_speed + pointer_orbit_rad
		var radius: float = maxf(3.5, sqrt(rig.side * rig.side + rig.back * rig.back) + zoom_offset)
		out.local_side = sin(angle) * radius
		out.local_height = height
		out.local_back = cos(angle) * radius
		return
	out.local_side = rig.side
	out.local_height = height
	out.local_back = rig.back + zoom_offset


## Pure math helper computing local camera offsets for CustomCameraRigData follow & orbit motions.
static func compute_custom_rig_offset(
	rig: PresetTypes.CustomCameraRigData,
	clock_sec: float,
	pointer_orbit_rad: float,
	zoom_offset: float,
	out: CustomRigOffset = null
) -> CustomRigOffset:
	var target: CustomRigOffset = out if out != null else CustomRigOffset.new()
	write_custom_rig_offset(rig, clock_sec, pointer_orbit_rad, zoom_offset, target)
	return target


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

	if dir != null:
		var safe_dt: float = maxf(0.0, ctx.dt)
		if not dir.cam_initialized:
			dir.cam_pos = target_cam
			dir.mid_cam_pos = target_cam
			dir.look_pos = target_look
			dir.mid_look_pos = target_look
			dir.damp_up_and_fov(Vector3.UP, 44.0, 2.8, 4.0, safe_dt, true)
			dir.cam_initialized = true
		else:
			dir.cam_pos = CameraDirector.damp_v3(dir.cam_pos, target_cam, 2.8, safe_dt)
			dir.look_pos = CameraDirector.damp_v3(dir.look_pos, target_look, 2.8, safe_dt)
			dir.damp_up_and_fov(Vector3.UP, 44.0, 2.8, 4.0, safe_dt, false)
		pose_out.position = dir.cam_pos
		pose_out.look_at = dir.look_pos
		pose_out.up = dir.smooth_up
		pose_out.fov = dir.smooth_fov
	else:
		pose_out.position = target_cam
		pose_out.look_at = target_look
		pose_out.up = Vector3.UP
		pose_out.fov = 44.0

	last_focus_dist_to_active = 0.0
	last_cam_dist_to_target = pose_out.position.distance_to(target_cam)
	last_look_dist_to_target = pose_out.look_at.distance_to(target_look)
	return true


func apply_garage_camera(ctx: CameraFrameContext, pose_out: CameraPose) -> bool:
	if ctx.phase != "garage":
		return false

	var dir := ctx.director
	var ang: float = 0.58 + ctx.pointer_orbit_angle
	var target_cam := Vector3(
		ctx.garage_position.x + cos(ang) * 3.9,
		ctx.garage_position.y + 1.55,
		ctx.garage_position.z + sin(ang) * 3.9
	)
	var target_look := Vector3(ctx.garage_position.x, ctx.garage_position.y + 0.18, ctx.garage_position.z)

	if dir != null:
		var safe_dt: float = maxf(0.0, ctx.dt)
		if not dir.cam_initialized:
			dir.cam_pos = target_cam
			dir.mid_cam_pos = target_cam
			dir.look_pos = target_look
			dir.mid_look_pos = target_look
			dir.damp_up_and_fov(Vector3.UP, 38.0, 7.0, 6.0, safe_dt, true)
			dir.cam_initialized = true
		else:
			dir.cam_pos = CameraDirector.damp_v3(dir.cam_pos, target_cam, 7.0, safe_dt)
			dir.look_pos = CameraDirector.damp_v3(dir.look_pos, target_look, 7.0, safe_dt)
			dir.damp_up_and_fov(Vector3.UP, 38.0, 7.0, 6.0, safe_dt, false)
		pose_out.position = dir.cam_pos
		pose_out.look_at = dir.look_pos
		pose_out.up = dir.smooth_up
		pose_out.fov = dir.smooth_fov
	else:
		pose_out.position = target_cam
		pose_out.look_at = target_look
		pose_out.up = Vector3.UP
		pose_out.fov = 38.0

	last_focus_dist_to_active = 0.0
	last_cam_dist_to_target = pose_out.position.distance_to(target_cam)
	last_look_dist_to_target = pose_out.look_at.distance_to(target_look)
	return true


func _apply_loop_crane_blend(
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame,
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
	_ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	out_shot: AutoShotTarget
) -> void:
	out_shot.yaw = 0.88
	out_shot.dist = 11.4 + shared.width_lift * 0.5 + shared.spread_pull * 0.3
	out_shot.height = 7.8 + shared.width_lift * 0.4 + shared.spread_pull * 0.25
	out_shot.fov = 43.0 + shared.mobile_portrait * 8.0


func _compute_auto_shot_chase(
	_ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	out_shot: AutoShotTarget
) -> void:
	out_shot.yaw = 0.22
	out_shot.dist = 6.2 + shared.width_lift * 0.35
	out_shot.height = 2.6 + shared.width_lift * 0.25
	out_shot.fov = 48.0 + shared.mobile_portrait * 6.0 + minf(4.0, shared.cam_focus_speed * 0.08)


func _compute_auto_shot_front(
	_ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	out_shot: AutoShotTarget
) -> void:
	out_shot.yaw = PI - 0.42
	out_shot.dist = 9.8 + shared.width_lift * 0.35
	out_shot.height = 3.2 + shared.width_lift * 0.25
	out_shot.fov = 42.0 + shared.mobile_portrait * 6.0


func _compute_auto_shot_orbit(
	ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	out_shot: AutoShotTarget
) -> void:
	var t: float = ctx.tv_director_clock
	out_shot.yaw = t * 0.42 + ctx.pointer_orbit_angle
	out_shot.dist = 9.4 + shared.width_lift * 0.5
	out_shot.height = 4.6 + sin(t * 0.28) * 1.6
	out_shot.fov = 44.0 + shared.mobile_portrait * 6.0


## Built-in Mode 1: Auto Director (calm 8s shot holds cycling across 4 camera compositions).
func apply_auto_camera(
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame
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
	var dist: float = dir.action_dist * lerpf(1.0, 0.88, shared.mobile_portrait)
	var back_comp: float = cos(dir.action_yaw_offset) * dist
	var side_comp: float = sin(dir.action_yaw_offset) * dist

	var desired_y: float = cam_anchor.y + dir.action_height
	var safe_track_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		dir.smooth_s,
		desired_y,
		maxf(0.85, minf(3.5, dir.action_height * 0.5))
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
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame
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

	var side_scale: float = lerpf(1.0, 0.7, shared.mobile_portrait)
	var back_scale: float = lerpf(1.0, 1.18, shared.mobile_portrait)
	var height_scale: float = lerpf(1.0, 1.06, shared.mobile_portrait)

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
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame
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
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame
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

	var side_scale: float = lerpf(1.0, 0.72, shared.mobile_portrait)
	var side_dist: float = (4.2 + shared.width_lift * 0.35 + shared.spread_pull * 0.22) * side_scale
	var back_dist: float = -(9.0 + shared.width_lift * 0.4 + shared.spread_pull * 0.3)
	var height_lift: float = 3.2 + shared.width_lift * 0.28 + shared.spread_pull * 0.18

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


func _pick_next_flyby_anchor(ctx: CameraFrameContext, cam_focus_s: float) -> void:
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
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame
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
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame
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


func _resolve_stationary_track_side(
	ctx: CameraFrameContext,
	ref_s: float,
	side_offset: float,
	height_offset: float
) -> bool:
	var dir := ctx.director
	var need_reanchor: bool = (
		not dir.custom_track_anchor_active
		or ref_s > dir.custom_track_anchor_s + 18.0
		or ref_s < dir.custom_track_anchor_s - 80.0
	)
	if not need_reanchor:
		return false

	var total_len: float = ctx.course.total_length if ctx.course != null else 340.0
	var half_w: float = ctx.course.track_half_width if ctx.course != null else 3.5
	var remaining: float = maxf(0.0, total_len - ref_s)
	var look_ahead: float = minf(remaining - 2.0, 26.0) if remaining > 14.0 else 0.0
	var anchor_s: float = clampf(ref_s + look_ahead, 0.0, total_len)

	var smp_pos := Vector3(anchor_s, 4.0, 0.0)
	var smp_right := Vector3(0.0, 0.0, 1.0)
	if ctx.course != null and not ctx.course.samples.is_empty():
		var smp := TrackGeometry.sample_track_at_s_into(ctx.course, anchor_s, _scratch_sample)
		smp_pos = smp.pos
		smp_right = smp.right

	var signed_side: float = (half_w + 3.5) if absf(side_offset) < 1.2 else side_offset
	dir.custom_track_anchor_s = anchor_s
	dir.custom_track_anchor_pos = Vector3(
		smp_pos.x + smp_right.x * signed_side,
		maxf(2.0, smp_pos.y + maxf(1.5, height_offset)),
		smp_pos.z + smp_right.z * signed_side
	)
	dir.custom_track_anchor_active = true
	return true


func _resolve_custom_anchor_pack(
	ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	_rig: PresetTypes.CustomCameraRigData,
	out: ResolvedCustomAnchor
) -> void:
	var cam_anchor := ctx.director.compute_lead_compensated_point(5.2, 1.45, 0.04)
	out.pos = cam_anchor
	out.fwd_x = shared.fwd_x
	out.fwd_z = shared.fwd_z
	out.side_x = shared.side_x
	out.side_z = shared.side_z
	out.look_target = cam_anchor
	out.s = ctx.director.smooth_s
	out.stationary = false
	out.snap_cut = false


func _write_car_custom_anchor(
	ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	target_car: Variant,
	out: ResolvedCustomAnchor
) -> void:
	ctx.director.read_racer_kinematics(target_car, ctx.course, ctx.interp)
	var car_pos := ctx.director._scratch_pos
	var car_fwd := ctx.director._scratch_fwd
	var h_len: float = sqrt(car_fwd.x * car_fwd.x + car_fwd.z * car_fwd.z)
	var fx: float = car_fwd.x / h_len if h_len > 0.15 else shared.fwd_x
	var fz: float = car_fwd.z / h_len if h_len > 0.15 else shared.fwd_z

	out.pos = car_pos
	out.fwd_x = fx
	out.fwd_z = fz
	out.side_x = -fz
	out.side_z = fx
	out.look_target = car_pos
	out.s = CameraDirector.read_s(target_car)
	out.stationary = false
	out.snap_cut = false


func _resolve_custom_anchor_lead_car(
	ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	_rig: PresetTypes.CustomCameraRigData,
	out: ResolvedCustomAnchor
) -> void:
	var target_car: Variant = ctx.sorted_now[0] if not ctx.sorted_now.is_empty() else shared.cam_focus
	_write_car_custom_anchor(ctx, shared, target_car, out)


func _resolve_custom_anchor_player_car(
	ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	_rig: PresetTypes.CustomCameraRigData,
	out: ResolvedCustomAnchor
) -> void:
	var target_car: Variant = ctx.focus_car if ctx.focus_car != null else shared.cam_focus
	var pool: Array = ctx.racers if not ctx.racers.is_empty() else ctx.sorted_now
	for r in pool:
		if CameraDirector.read_is_player(r):
			target_car = r
			break
	_write_car_custom_anchor(ctx, shared, target_car, out)


func _resolve_custom_anchor_track_side(
	ctx: CameraFrameContext,
	shared: GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	out: ResolvedCustomAnchor
) -> void:
	var dir := ctx.director
	var reanchored: bool = _resolve_stationary_track_side(ctx, dir.smooth_s, rig.side, rig.height)
	out.pos = dir.custom_track_anchor_pos
	out.fwd_x = shared.fwd_x
	out.fwd_z = shared.fwd_z
	out.side_x = shared.side_x
	out.side_z = shared.side_z
	out.look_target = dir.smooth_pos
	out.s = dir.smooth_s
	out.stationary = true
	out.snap_cut = reanchored


func _apply_custom_motion_pass_by(
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	_shared: GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	anchor: ResolvedCustomAnchor
) -> void:
	if not anchor.stationary:
		var reanchored: bool = _resolve_stationary_track_side(ctx, anchor.s, rig.side, rig.height)
		if reanchored:
			pose.snap_cut = true
		pose.cam = ctx.director.custom_track_anchor_pos
	else:
		pose.cam = anchor.pos
		if anchor.snap_cut:
			pose.snap_cut = true

	var dist: float = (anchor.look_target - pose.cam).length()
	var tele_blend: float = clampf((dist - 10.0) / 36.0, 0.0, 1.0)
	pose.pos_damp = 24.0
	pose.look_damp = 7.5
	pose.look = Vector3(
		anchor.look_target.x + anchor.fwd_x * rig.look_ahead * 0.25,
		anchor.look_target.y + 0.35,
		anchor.look_target.z + anchor.fwd_z * rig.look_ahead * 0.25
	)
	pose.fov = clampf(rig.fov - tele_blend * 10.0, 28.0, 78.0)


func _apply_custom_motion_orbit(
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	anchor: ResolvedCustomAnchor
) -> void:
	write_custom_rig_offset(rig, ctx.tv_director_clock, ctx.pointer_orbit_angle, ctx.pointer_zoom_offset, _rig_offset)
	pose.pos_damp = 6.2
	pose.look_damp = 7.2
	var desired_y: float = anchor.pos.y + _rig_offset.local_height
	var safe_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		anchor.s,
		desired_y,
		maxf(0.85, minf(2.8, _rig_offset.local_height * 0.45))
	)
	pose.cam = Vector3(
		anchor.pos.x + anchor.side_x * _rig_offset.local_side - anchor.fwd_x * _rig_offset.local_back,
		lerpf(safe_y, maxf(2.2, desired_y), shared.water_blend),
		anchor.pos.z + anchor.side_z * _rig_offset.local_side - anchor.fwd_z * _rig_offset.local_back
	)
	pose.look = Vector3(
		anchor.look_target.x + anchor.fwd_x * rig.look_ahead * 0.35,
		anchor.look_target.y + 0.35,
		anchor.look_target.z + anchor.fwd_z * rig.look_ahead * 0.35
	)


func _apply_custom_motion_follow(
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	anchor: ResolvedCustomAnchor
) -> void:
	write_custom_rig_offset(rig, ctx.tv_director_clock, ctx.pointer_orbit_angle, ctx.pointer_zoom_offset, _rig_offset)
	pose.pos_damp = 5.2
	pose.look_damp = 6.8
	var desired_y: float = anchor.pos.y + _rig_offset.local_height
	var safe_y: float = CameraDirector.compute_safe_camera_height(
		ctx.course,
		anchor.s,
		desired_y,
		maxf(0.85, minf(3.2, _rig_offset.local_height * 0.5))
	)
	pose.cam = Vector3(
		anchor.pos.x + anchor.side_x * _rig_offset.local_side - anchor.fwd_x * _rig_offset.local_back,
		lerpf(safe_y, maxf(2.2, desired_y), shared.water_blend),
		anchor.pos.z + anchor.side_z * _rig_offset.local_side - anchor.fwd_z * _rig_offset.local_back
	)
	pose.look = Vector3(
		anchor.look_target.x + anchor.fwd_x * rig.look_ahead,
		anchor.look_target.y + 0.35,
		anchor.look_target.z + anchor.fwd_z * rig.look_ahead
	)


## Mode 7: Composable Custom Rig driven by CustomCameraRigData (anchor + motion).
func apply_custom_camera(
	ctx: CameraFrameContext,
	pose: CameraTargetPose,
	shared: GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "custom":
		return

	var rig: PresetTypes.CustomCameraRigData = ctx.custom_camera if ctx.custom_camera != null else _default_custom_rig
	var anchor_fn: Callable = _custom_anchor_handlers.get(rig.anchor, _custom_anchor_handlers["pack"])
	anchor_fn.call(ctx, shared, rig, _custom_anchor)

	pose.use_c1_director_rig = true
	pose.fov = clampf(rig.fov, 28.0, 78.0)

	var motion_key: String = "pass-by" if (rig.motion == "pass-by" or _custom_anchor.stationary) else rig.motion
	var motion_fn: Callable = _custom_motion_handlers.get(motion_key, _custom_motion_handlers["follow"])
	motion_fn.call(ctx, pose, shared, rig, _custom_anchor)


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

	var resolved_focus: Variant = ctx.focus_car
	if resolved_focus == null:
		resolved_focus = ctx.active_show_car if ctx.active_show_car != null else sorted_pool[0]

	var rig_anchor: String = ctx.custom_camera.anchor if ctx.custom_camera != null else "pack"
	var is_pack_mode: bool = (
		ctx.camera_mode == "tv"
		or ctx.camera_mode == "auto"
		or ctx.camera_mode == "front"
		or (ctx.camera_mode == "custom" and (rig_anchor == "pack" or rig_anchor == "track-side"))
	)

	var camera_pool: Array = sorted_pool
	if ctx.active_show_car != null:
		_solo_pool[0] = ctx.active_show_car
		camera_pool = _solo_pool
	elif not is_pack_mode and CameraDirector.read_is_player(resolved_focus):
		var lead_s: float = CameraDirector.read_s(sorted_pool[0]) if not sorted_pool.is_empty() else 0.0
		if CameraDirector.read_s(resolved_focus) < lead_s - 2.0:
			_solo_pool[0] = resolved_focus
			camera_pool = _solo_pool

	var total_len: float = ctx.course.total_length if ctx.course != null else 340.0
	var pan_slide_speed: float = maxf(145.0, total_len * 0.9) if ctx.show_panning_to_next else 85.0
	var lead_group := dir.step_focus(
		ctx.course,
		camera_pool,
		ctx.dt,
		pan_slide_speed,
		ctx.show_panning_to_next,
		ctx.interp
	)

	var use_lead_focus: bool = ctx.camera_mode == "tv" or ctx.camera_mode == "auto" or ctx.camera_mode == "front"
	var cam_focus: Variant = lead_group.lead_car if use_lead_focus else resolved_focus
	if cam_focus == null:
		cam_focus = lead_group.lead_car
	dir.read_racer_kinematics(cam_focus, ctx.course, ctx.interp)

	var is_endless: bool = ctx.course.is_endless_demo if ctx.course != null else false
	var any_in_water_or_diving: bool = false
	if not is_endless:
		if ctx.active_show_car != null:
			any_in_water_or_diving = (
				CameraDirector.read_bool(ctx.active_show_car, &"in_water", false)
				or CameraDirector.read_bool(ctx.active_show_car, &"diving_to_ocean", false)
			)
		else:
			var scan_racers: Array = ctx.racers if not ctx.racers.is_empty() else sorted_pool
			for r in scan_racers:
				if CameraDirector.read_bool(r, &"in_water", false) or CameraDirector.read_bool(r, &"diving_to_ocean", false):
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
	_shared.cam_focus_in_booster = CameraDirector.read_bool(cam_focus, &"in_booster", false)
	_shared.mobile_portrait = mobile_portrait
	_shared.water_blend = dir.water_blend
	_shared.width_lift = minf(1.6, maxf(0.0, half_w - 1.4) * 0.34)
	_shared.spread_pull = minf(3.4, dir.smooth_spread * 0.28)
	_shared.fwd_x = dir.smooth_fwd_x
	_shared.fwd_z = dir.smooth_fwd_z
	_shared.side_x = -dir.smooth_fwd_z
	_shared.side_z = dir.smooth_fwd_x

	_target_pose.up = Vector3.UP
	_target_pose.fov = (
		46.0
		+ mobile_portrait * 6.0
		+ minf(6.0, _shared.cam_focus_speed * 0.16)
		+ (3.5 if _shared.cam_focus_in_booster else 0.0)
	)
	_target_pose.pos_damp = 5.5
	_target_pose.look_damp = 6.5
	_target_pose.use_c1_director_rig = false
	_target_pose.snap_cut = false

	var mode_fn: Callable = _mode_handlers.get(ctx.camera_mode, _mode_handlers["tv"])
	mode_fn.call(ctx, _target_pose, _shared)

	if ctx.show_panning_to_next and not _target_pose.use_c1_director_rig:
		_target_pose.pos_damp = 4.6
		_target_pose.look_damp = 5.6

	if not is_endless:
		_target_pose.cam.y = maxf(2.2, _target_pose.cam.y)
	_target_pose.fov = clampf(_target_pose.fov, 28.0, 78.0)

	_apply_camera_rig_smoothing(ctx, _target_pose)

	pose_out.position = dir.cam_pos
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
