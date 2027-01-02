class_name CameraFollowSolver extends RefCounted
## Composed Follow / Heli-Follow, 1v1 Duel Follow, Manual Drive Chase, and Toy-Eye Onboard POV.


static func apply_broadcast_follow(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	pose: CameraTypes.CameraTargetPose,
	tight_duel: bool = false
) -> void:
	var dir := ctx.director
	var safe_dt: float = maxf(0.0, ctx.dt)
	var focus_pos := shared.cam_focus_pos
	var focus_fwd := shared.cam_focus_fwd
	var in_water: bool = CameraDirector.read_bool(shared.cam_focus, &"in_water", false)
	dir.update_chase_heading(ctx.course, shared.cam_focus_s, focus_fwd, safe_dt, in_water)
	var fx: float = dir.smooth_chase_fwd_x
	var fz: float = dir.smooth_chase_fwd_z
	var sx: float = -fz
	var sz: float = fx

	# Pick the open side in enclosed rooms instead of clamping straight into walls.
	var side_sign: float = 1.0
	if ctx.location_hints != null and not ctx.location_hints.allow_outside_bounds and ctx.location_hints.camera_bounds_aabb.has_volume():
		var b := ctx.location_hints.camera_bounds_aabb
		var plus_p := focus_pos + Vector3(sx * 6.5, 4.0, sz * 6.5)
		var minus_p := focus_pos - Vector3(sx * 6.5, 4.0, sz * 6.5)
		var c := b.get_center()
		if minus_p.distance_squared_to(c) < plus_p.distance_squared_to(c):
			side_sign = -1.0

	var back_d: float = (7.2 if tight_duel else 10.6) + shared.width_lift * 0.45
	var side_d: float = (2.6 if tight_duel else 4.8) * side_sign
	var h_d: float = (3.8 if tight_duel else 6.4) + shared.width_lift * 0.35

	pose.cam = Vector3(
		focus_pos.x - fx * back_d + sx * side_d,
		CameraDirector.compute_safe_camera_height(ctx.course, shared.cam_focus_s, focus_pos.y + h_d, 2.0),
		focus_pos.z - fz * back_d + sz * side_d
	)
	pose.look = Vector3(
		focus_pos.x + fx * (3.2 if tight_duel else 4.4),
		focus_pos.y + 0.55,
		focus_pos.z + fz * (3.2 if tight_duel else 4.4)
	)
	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, shared.cam_focus_s, safe_dt)
	var breathe_fov: float = sin(ctx.tv_director_clock * (TAU / 18.0)) * 2.2
	pose.fov = (46.0 if tight_duel else 44.0) + breathe_fov + shared.mobile_portrait * 6.0
	pose.up = Vector3.UP
	pose.use_c1_director_rig = true
	pose.pos_damp = 5.4 if tight_duel else 4.2
	pose.look_damp = 7.2 if tight_duel else 5.8


static func apply_hero_front(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	pose: CameraTypes.CameraTargetPose,
	rival_pos: Vector3,
	has_rival: bool
) -> void:
	var dir := ctx.director
	var safe_dt: float = maxf(0.0, ctx.dt)
	var focus_pos := shared.cam_focus_pos
	var focus_fwd := shared.cam_focus_fwd
	var in_water: bool = CameraDirector.read_bool(shared.cam_focus, &"in_water", false)
	dir.update_chase_heading(ctx.course, shared.cam_focus_s, focus_fwd, safe_dt, in_water)
	var fx: float = dir.smooth_chase_fwd_x
	var fz: float = dir.smooth_chase_fwd_z
	var sx: float = -fz
	var sz: float = fx

	var side_sign: float = 1.0
	if ctx.location_hints != null and not ctx.location_hints.allow_outside_bounds and ctx.location_hints.camera_bounds_aabb.has_volume():
		var b := ctx.location_hints.camera_bounds_aabb
		var plus_p := focus_pos + Vector3(sx * 5.0, 3.0, sz * 5.0)
		var minus_p := focus_pos - Vector3(sx * 5.0, 3.0, sz * 5.0)
		var c := b.get_center()
		if minus_p.distance_squared_to(c) < plus_p.distance_squared_to(c):
			side_sign = -1.0

	var ahead_d: float = 8.4 + shared.width_lift * 0.45
	var side_d: float = (3.2 + shared.width_lift * 0.25) * side_sign
	var h_d: float = 2.6 + shared.width_lift * 0.25
	var total_len: float = ctx.course.total_length if ctx.course != null else 340.0

	pose.cam = Vector3(
		focus_pos.x + fx * ahead_d + sx * side_d,
		CameraDirector.compute_safe_camera_height(ctx.course, minf(total_len, shared.cam_focus_s + 8.0), focus_pos.y + h_d, 2.0),
		focus_pos.z + fz * ahead_d + sz * side_d
	)
	var base_look := Vector3(focus_pos.x - fx * 1.4, focus_pos.y + 0.50, focus_pos.z - fz * 1.4)
	if has_rival and focus_pos.distance_squared_to(rival_pos) <= 20.0 * 20.0:
		pose.look = base_look.lerp(rival_pos + Vector3.UP * 0.50, 0.28)
	else:
		pose.look = base_look
	pose.cam = dir.resolve_opaque_track_occlusion(ctx.course, pose.cam, pose.look, shared.cam_focus_s, safe_dt)
	var breathe_fov: float = sin(ctx.tv_director_clock * (TAU / 18.0)) * 2.0
	pose.fov = clampf(42.5 + breathe_fov + shared.mobile_portrait * 6.0, 36.0, 54.0)
	pose.up = Vector3.UP
	pose.use_c1_director_rig = true
	pose.pos_damp = 5.2
	pose.look_damp = 7.4


static func apply_onboard_toy_eye(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	pose: CameraTypes.CameraTargetPose
) -> void:
	var focus_pos := shared.cam_focus_pos
	var focus_fwd := Vec3Math.safe_normalize(shared.cam_focus_fwd, Vector3(shared.fwd_x, 0.0, shared.fwd_z))
	var focus_up := Vec3Math.safe_normalize(shared.cam_focus_up, Vector3.UP)
	var eye_up := Vec3Math.safe_normalize(focus_up.lerp(Vector3.UP, 0.45), Vector3.UP)

	# Low roof/nose micro-scale perspective so loops, chutes, and bedroom furniture feel huge.
	pose.cam = focus_pos + eye_up * 0.72 + focus_fwd * 0.25
	pose.look = pose.cam + focus_fwd * 12.0 + eye_up * 0.15
	pose.up = eye_up
	pose.fov = clampf(62.0 + minf(8.0, shared.cam_focus_speed * 0.22), 54.0, 74.0)
	pose.use_c1_director_rig = false
	pose.pos_damp = 24.0
	pose.look_damp = 18.0
	pose.allow_low_cam_y = true
