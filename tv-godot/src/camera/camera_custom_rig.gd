class_name CameraCustomRig extends RefCounted
## Composable custom camera rig solver (anchor + motion modes: follow, orbit, pass-by).
## Zero per-frame heap allocations.

var _rig_offset: CameraTypes.CustomRigOffset = CameraTypes.CustomRigOffset.new()
var _custom_anchor: CameraTypes.ResolvedCustomAnchor = CameraTypes.ResolvedCustomAnchor.new()
var _default_custom_rig: PresetTypes.CustomCameraRigData = PresetTypes.CustomCameraRigData.new()
var _scratch_sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()

var _anchor_handlers: Dictionary = {}
var _motion_handlers: Dictionary = {}


func _init() -> void:
	_anchor_handlers = {
		"pack": Callable(self, &"_resolve_anchor_pack"),
		"lead-car": Callable(self, &"_resolve_anchor_lead_car"),
		"player-car": Callable(self, &"_resolve_anchor_player_car"),
		"track-side": Callable(self, &"_resolve_anchor_track_side"),
	}
	_motion_handlers = {
		"follow": Callable(self, &"_apply_motion_follow"),
		"orbit": Callable(self, &"_apply_motion_orbit"),
		"pass-by": Callable(self, &"_apply_motion_pass_by"),
	}


static func write_offset(
	rig: PresetTypes.CustomCameraRigData,
	clock_sec: float,
	pointer_orbit_rad: float,
	zoom_offset: float,
	out: CameraTypes.CustomRigOffset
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


static func compute_offset(
	rig: PresetTypes.CustomCameraRigData,
	clock_sec: float,
	pointer_orbit_rad: float,
	zoom_offset: float,
	out: CameraTypes.CustomRigOffset = null
) -> CameraTypes.CustomRigOffset:
	var target: CameraTypes.CustomRigOffset = out if out != null else CameraTypes.CustomRigOffset.new()
	write_offset(rig, clock_sec, pointer_orbit_rad, zoom_offset, target)
	return target


func apply_custom_camera(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame
) -> void:
	if ctx.camera_mode != "custom":
		return

	var rig: PresetTypes.CustomCameraRigData = ctx.custom_camera if ctx.custom_camera != null else _default_custom_rig
	var anchor_fn: Callable = _anchor_handlers.get(rig.anchor, _anchor_handlers["pack"])
	anchor_fn.call(ctx, shared, rig, _custom_anchor)

	pose.use_c1_director_rig = true
	pose.fov = clampf(rig.fov, 28.0, 78.0)

	var motion_key: String = "pass-by" if (rig.motion == "pass-by" or _custom_anchor.stationary) else rig.motion
	var motion_fn: Callable = _motion_handlers.get(motion_key, _motion_handlers["follow"])
	motion_fn.call(ctx, pose, shared, rig, _custom_anchor)


func _resolve_stationary_track_side(
	ctx: CameraTypes.CameraFrameContext,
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


func _resolve_anchor_pack(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	_rig: PresetTypes.CustomCameraRigData,
	out: CameraTypes.ResolvedCustomAnchor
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


func _write_car_anchor(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	target_car: Variant,
	out: CameraTypes.ResolvedCustomAnchor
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


func _resolve_anchor_lead_car(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	_rig: PresetTypes.CustomCameraRigData,
	out: CameraTypes.ResolvedCustomAnchor
) -> void:
	var target_car: Variant = (
		CameraDirector.find_first_active_racer(ctx.sorted_now, ctx.exclude_finished_racers)
		if not ctx.sorted_now.is_empty()
		else shared.cam_focus
	)
	_write_car_anchor(ctx, shared, target_car, out)


func _resolve_anchor_player_car(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	_rig: PresetTypes.CustomCameraRigData,
	out: CameraTypes.ResolvedCustomAnchor
) -> void:
	var target_car: Variant = ctx.focus_car if ctx.focus_car != null else shared.cam_focus
	var pool: Array = ctx.racers if not ctx.racers.is_empty() else ctx.sorted_now
	for r in pool:
		if CameraDirector.read_is_player(r):
			if not ctx.exclude_finished_racers or not CameraDirector.is_racer_camera_excluded(r, true):
				target_car = r
			elif not ctx.sorted_now.is_empty():
				target_car = CameraDirector.find_first_active_racer(ctx.sorted_now, true)
			break
	_write_car_anchor(ctx, shared, target_car, out)


func _resolve_anchor_track_side(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	out: CameraTypes.ResolvedCustomAnchor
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


func _apply_motion_pass_by(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	_shared: CameraTypes.GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	anchor: CameraTypes.ResolvedCustomAnchor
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


func _apply_motion_orbit(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	anchor: CameraTypes.ResolvedCustomAnchor
) -> void:
	write_offset(rig, ctx.tv_director_clock, ctx.pointer_orbit_angle, ctx.pointer_zoom_offset, _rig_offset)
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


func _apply_motion_follow(
	ctx: CameraTypes.CameraFrameContext,
	pose: CameraTypes.CameraTargetPose,
	shared: CameraTypes.GameplaySharedFrame,
	rig: PresetTypes.CustomCameraRigData,
	anchor: CameraTypes.ResolvedCustomAnchor
) -> void:
	write_offset(rig, ctx.tv_director_clock, ctx.pointer_orbit_angle, ctx.pointer_zoom_offset, _rig_offset)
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
